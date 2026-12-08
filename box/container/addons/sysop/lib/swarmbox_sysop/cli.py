"""swarmbox-sysop: the command of the sysop addon.

  swarmbox-sysop serve [--log] [--dock] [--watch]   the resident service: reads goals from the bus and runs them, one at a time (prepare.sh starts it).
                                               --watch: it runs as a child of a watcher that starts it again when it dies (a kill, a crash), with a back-off and a
                                               stop after five crashes in a minute (watch.py); a second `serve --watch` tells the first to start it now
                                               --dock: start the UI helpers (the herdr agent bridge; skipped when SWARMBOX_MUX=none)
  swarmbox-sysop goal [--source S] [--client-id ID] [--wait] [--timeout N] TEXT...    publish a goal on the bus (topic goal); prints the goal id;
                                               TEXT `-` reads the text on stdin. --wait follows the goal to its end, at most --timeout seconds (default 600)
  swarmbox-sysop goal              with no text, on a terminal: asks for the goal on one line (the popup of Ctrl+A then g in herdr)
  swarmbox-sysop veto [--id ID] [--by WHO]     the veto key: refuses what waits (a countdown is vetoed, an approval is refused); with nothing
                                               waiting, stops the running goal
  swarmbox-sysop approve [--id ID] [--by WHO]  allow what waits
  swarmbox-sysop answer [--id ID] TEXT...      answer the question the running goal asks
  swarmbox-sysop status [--json] [-q]          the service and its goals
  swarmbox-sysop stop [GOAL_ID]                the stop key: ends the running goal (and drops the queue), or just GOAL_ID
  swarmbox-sysop automations [--all] [--json]  the schedules and triggers (--all: the ended ones too)
  swarmbox-sysop automation pause|resume|cancel|restore ID [--by phone]   pause, resume or cancel one of them; restore undoes a
                 cancel within 10 minutes
  swarmbox-sysop notes [list | show NAME | rm NAME]  the sysop's notes (notes.py)
  swarmbox-sysop mcp                           the MCP server of a goal (the brain's MCP config runs this; SWARMBOX_SYSOP_CONTEXT names the goal)
  swarmbox-sysop context [DIR] [--force] [--check]   write the repository digest of the commit of DIR (default: here) now, and print its file
                                               (what the service does by itself with sysop.autocontext 1; --force makes it again, as the
                                               Rewrite button of the Web Studio does; the panel shows the call; --check writes nothing)
  swarmbox-sysop summarize TAB                 ask the service for the summary of TAB now (summary.py; it answers at once with {"ok": true}
                                               and the summary lands in summaries.json); refused with sysop.summaries off
  swarmbox-sysop connect [start|code|cancel|status [--json]]   connect the brain to the user's account (connect.py): with no word, on a
                                               terminal, shows the link to authorize and asks for the code; start, code (read on stdin),
                                               cancel and status are the Web Studio's steps. Prints the session as JSON (status: the login too)
  swarmbox-sysop disconnect                    forget the login a connect saved (a token of the host stays)
  swarmbox-sysop agent                         interactive OSC 7501 agent bridge for herdr-core / herdr-app (hidden from normal tabs)
  swarmbox-sysop --self-test                   checks the install without a model
  swarmbox-sysop help | --help | -h            this help, on stdout

Settings: SWARMBOX_SYSOP_* (config.py).

Exit codes. Every command: 2 a usage error (an unknown command or option, a bad value: one line and `try: swarmbox-sysop --help`), 1 a sysop
folder that cannot be used, 130 interrupted.
  serve          0 at its end, also when another service already runs; with --watch 2 when the service refused its settings, 1 when it
                 could not be started
  goal           0 published (with --wait: done); 1 with --wait, failed, stopped or not ended in --timeout; 2 no text, too long, a bad
                 --source or --client-id, or a refused setting; and as swarmbox-bus: 3 nobody listens (the service is not running), 4 the
                 bus is not running, 5 too large, 6 bad request, 7 busy. Asked on a terminal: 1 empty (cancelled), 2 too long, 3 not sent
  veto, approve  0 done; 1 nothing waits, or the decision could not be written; 2 a bad --by; 8 that action no longer waits
  answer         0 answered; 1 no question waits, or the answer could not be written; 2 an empty answer
  status         0 the service runs, 1 it does not
  stop           0 the service took the stop; 1 it is not running, or has not taken it yet
  automations    0
  automation     0 done; 1 no such automation, or it cannot be changed so
  notes          0; 1 no such note, or a bad name
  context        0 written or already there (--check: printed); 1 not a repository, or the digest failed; 2 sysop.autocontext is off
  summarize      0 asked; 2 a bad tab or sysop.summaries off; 3 to 7 as goal
  connect        0 done (start: started or already running; code: taken; cancel: cancelled; status: printed); 1 no session waits for a
                 code, nothing to cancel, or (on a terminal) the connect failed; 2 a code that is not one, or a brain that cannot be connected
  disconnect     0 forgotten; 1 nothing was saved
  mcp, agent     0 at their end
  --self-test    0 ok, 1 a problem
"""
import argparse
import json
import os
import re
import signal
import sys
import time

from . import actions, agentwatch, autoname, brain, busclient, config, connect, digest, ipc, mcpserver, paths, policy, sentinel, service, sessions, state, summary, ui_host, watch

GOAL_WAIT_POLL = 0.2     # seconds between two looks of `goal --wait` at the state of its goal (the tests make it shorter)
EXIT = {"no_subscriber": 3, "bus_down": 4, "bus_closed": 4, "too_large": 5, "bad_topic": 6, "bad_request": 6, "bad_body": 6, "busy": 7}


def _cfg():
    """The settings for a command: the variables, with the valid choices of <state>/sysop/config.json over them (the app's)."""
    try:
        cfg = config.load(os.environ)
    except config.ConfigError as e:
        print("swarmbox-sysop: %s" % e, file=sys.stderr)
        raise SystemExit(2)
    return config.with_file(cfg, config.file_settings(os.path.join(paths.Paths().state, "config.json"))[0])


def _env_cfg():
    try:
        return config.load(os.environ)
    except config.ConfigError as e:
        print("swarmbox-sysop: %s" % e, file=sys.stderr)
        raise SystemExit(2)


LOG_MAX = 1 << 20      # serve.log is moved to serve.log.1 past this (one old file), at the start of the service and then every minute while it runs


def _open_log(pth):
    """serve.log, appended, mode 0600: its descriptor (the caller closes it)"""
    return os.open(pth.log, os.O_WRONLY | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW, 0o600)


def rotate_log(pth):
    """Past LOG_MAX move serve.log to serve.log.1 (the older one is replaced) and point standard output and error at a new serve.log. True when it rotated.
    For the daemon (--log): without this the log of a service that runs for months only grows."""
    try:
        if os.path.getsize(pth.log) <= LOG_MAX:
            return False
        os.replace(pth.log, pth.log + ".1")
        fd = _open_log(pth)
    except OSError:
        return False
    try:
        sys.stdout.flush()
        sys.stderr.flush()
    except (OSError, ValueError):
        pass
    os.dup2(fd, 1)
    os.dup2(fd, 2)
    os.close(fd)
    return True


def _daemonize(pth):
    """What `serve --log` does first: no inherited descriptors (the caller may hold a pipe or a lock), output to serve.log."""
    try:
        os.closerange(3, 256)
    except OSError:
        pass
    pth.make()
    try:
        if os.path.getsize(pth.log) > LOG_MAX:
            os.replace(pth.log, pth.log + ".1")
    except OSError:
        pass
    fd = _open_log(pth)
    null = os.open(os.devnull, os.O_RDONLY)
    os.dup2(null, 0)
    os.dup2(fd, 1)
    os.dup2(fd, 2)
    for x in (fd, null):
        if x > 2:
            os.close(x)


def cmd_watch(args, pth):
    """serve --watch: the watcher (watch.py) runs `serve` (the same options, without --watch) as a child and starts it again when it dies."""
    argv = [sys.executable, "-B", "-m", "swarmbox_sysop", "serve"] + (["--log"] if args.log else []) + (["--dock"] if args.dock else [])
    return watch.Watcher(pth, argv).run()


def cmd_serve(args):
    pth = paths.Paths()
    if args.log:
        _daemonize(pth)       # first: a refused setting is then written to serve.log, where the one who started the service in the background can read it
    if args.watch:
        return cmd_watch(args, pth)
    cfg = _env_cfg()    # the variables: the service lays config.json over them itself (refresh_autonomy)
    use_sentinel = os.environ.get("SWARMBOX_SYSOP_NO_SENTINEL") != "1" and not service.running(pth)
    svc = service.Service(cfg, pth, event_driven=use_sentinel)
    if args.log:
        svc.housekeeping = lambda: rotate_log(pth)
    ui = ui_host.start_ui(pth, cfg, log=svc.log, enabled=args.dock)
    sent = None
    if use_sentinel:
        sent = sentinel.Sentinel(svc.bus, pth, log=svc.log)
        sent.start()
    # the agents a restart stopped: said once after the tabs settle (agentwatch.py); not beside another service, whose watch it is
    agents = None
    if not service.running(pth) and os.environ.get("SWARMBOX_SYSOP_NO_AGENTWATCH") != "1":
        agents = agentwatch.AgentWatch(pth, svc.agents_interrupted, log=svc.log)
        agents.start()
    # autoname, autocontext and summaries: from the variables with config.json's choices over them (the app's, m-v1 1.14), started and
    # stopped again whenever the service sees that file change (Service.on_settings)
    running = {"namer": None, "summarizer": None, "context": None}

    def apply_features(eff, first=False):
        want_namer = args.dock and getattr(eff, "autoname", True) and os.environ.get("SWARMBOX_SYSOP_NO_AUTONAME") != "1"
        if want_namer and running["namer"] is None:
            running["namer"] = autoname.AutoNamer(svc.bus, pth, audit=svc.audit, is_busy=svc.any_busy, log=svc.log)
            running["namer"].start()
        elif not want_namer and running["namer"] is not None:
            running["namer"].stop()
            running["namer"] = None
        mode = getattr(eff, "summaries", "auto")
        if args.dock and mode != "off":
            if running["summarizer"] is None:
                running["summarizer"] = summary.Summarizer(svc.bus, pth, setting=mode, audit=svc.audit, log=svc.log)
                running["summarizer"].start()
            else:
                running["summarizer"].setting = mode
        elif running["summarizer"] is not None:
            running["summarizer"].stop()
            running["summarizer"] = None
        if not getattr(eff, "autocontext", True):
            if running["context"] is not None:
                running["context"].stop()
                running["context"] = None
            if digest.purge(pth):
                svc.log("autocontext is off: removed the repository digests")
        elif args.dock and running["context"] is None:
            running["context"] = digest.AutoContext(svc.bus, pth, log=svc.log, prefetch_dirs=digest.known_dirs)
            running["context"].start()
        if not first:
            svc.log("settings changed: autoname %s, autocontext %s, summaries %s"
                    % ("on" if running["namer"] else "off", "on" if running["context"] else "off", mode))

    apply_features(config.with_file(cfg, config.file_settings(os.path.join(pth.state, "config.json"))[0]), first=True)
    svc.on_settings = apply_features
    for sg in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sg, lambda *_: svc.shutdown())
    signal.signal(signal.SIGHUP, signal.SIG_IGN)
    rc = None
    try:
        rc = svc.run()
    finally:
        if sent is not None:
            sent.stop()
        if agents is not None:
            agents.stop()
        for feature in running.values():
            if feature is not None:
                feature.stop()
        ui.shutdown(unset=rc != 9)      # 9: another service is running and keeps the UI state
    if rc == 9:
        print("swarmbox-sysop: already running", file=sys.stderr)
        return 0
    return rc


def prompt_goal(bus, source="panel", inp=None, out=None, topic=None):
    """`goal` with no text on a terminal (the popup of Ctrl+A then g in herdr): ask for a goal on one line and publish it. 0 sent, 1 empty (cancel),
    2 too long, 3 not sent."""
    inp, out = inp or sys.stdin, out or sys.stderr
    out.write("Goal for the sysop (Enter sends it, empty cancels): ")
    out.flush()
    text = inp.readline().strip()
    if not text:
        return 1
    if len(text) > service.MAX_GOAL_TEXT:
        out.write("too long: %d characters, at most %d. Press Enter." % (len(text), service.MAX_GOAL_TEXT))
        inp.readline()
        return 2
    try:
        actions.publish_goal(bus, text, source=source, topic=topic)
    except (busclient.BusError, config.ConfigError) as e:
        out.write("the goal was not sent: %s. Press Enter." % busclient.words(e))
        out.flush()
        inp.readline()
        return 3
    return 0


def cmd_goal(args):
    text = " ".join(args.text)
    if not args.text:
        if not sys.stdin.isatty():
            print("swarmbox-sysop: goal: no text", file=sys.stderr)
            return 2
        return prompt_goal(busclient.Bus(), "panel")
    if text == "-":
        text = sys.stdin.read().rstrip("\n")
    if not text.strip():
        print("swarmbox-sysop: goal: no text", file=sys.stderr)
        return 2
    if len(text) > service.MAX_GOAL_TEXT:      # the bus has no ack: the service would drop it silently, so say it here
        print("swarmbox-sysop: goal: %d characters, at most %d" % (len(text), service.MAX_GOAL_TEXT), file=sys.stderr)
        return 2
    if not re.fullmatch(r"[a-z][a-z0-9_-]{0,31}", args.source):
        print("swarmbox-sysop: goal: --source is a short lowercase label (cli, panel, voice)", file=sys.stderr)
        return 2
    client_id = getattr(args, "client_id", None)
    if client_id is not None and not actions.CLIENT_ID_RE.fullmatch(client_id.strip()):
        print("swarmbox-sysop: goal: --client-id must be 1..128 characters of [A-Za-z0-9._:-]", file=sys.stderr)
        return 2
    sess = getattr(args, "session", None)
    if sess is not None:
        try:
            sess = sessions.normalize_id(sess)
        except sessions.SessionError as e:
            print("swarmbox-sysop: goal: %s" % e, file=sys.stderr)
            return 2
    try:
        gid, _ = actions.publish_goal(busclient.Bus(), text, source=args.source, client_id=client_id, session=sess)
    except config.ConfigError as e:
        print("swarmbox-sysop: %s" % e, file=sys.stderr)
        return 2
    except busclient.BusError as e:
        hint = {"no_subscriber": " (swarmbox-sysop status)", "bus_down": "; or run: swarmbox-bus restart",
                "busy": ": try again in a moment"}.get(e.code, "")
        print("swarmbox-sysop: the goal was not sent: %s%s" % (busclient.words(e), hint), file=sys.stderr)
        return EXIT.get(e.code, 1)
    print(gid)
    if not args.wait:
        return 0
    pth = paths.Paths()
    end = time.time() + args.timeout
    said = 0
    while time.time() < end:
        st = ipc.read_json(os.path.join(pth.goal_dir(gid), "state.json"))
        if isinstance(st, dict):
            for s in st.get("say", [])[said:]:
                print("say: %s" % state.clean(s.get("text")))
            said = len(st.get("say", []))
            if st.get("state") in state.TERMINAL:
                summary = st.get("summary") or st.get("error") or ""
                print("%s%s" % (st["state"], (": " + state.clean(summary)) if summary else ""))
                return 0 if st["state"] == "done" else 1
        time.sleep(GOAL_WAIT_POLL)
    print("swarmbox-sysop: goal %s did not end in %d s" % (gid, args.timeout), file=sys.stderr)
    return 1


CONNECT_WORDS = {"no_program": "the brain's program is not installed", "not_supported": "this brain cannot be connected from here",
                 "code_rejected": "the code was not accepted (it works once, for a short while): start again for a new link",
                 "expired": "the link expired: start again", "cancelled": "cancelled", "failed": "it did not work: start again"}


def cmd_connect(args):
    pth = paths.Paths()
    opts = brain.options(_cfg().brain)
    word = args.word or ""
    if word == "run":
        if not args.id:
            print("swarmbox-sysop: connect run: --id is missing", file=sys.stderr)
            return 2
        connect.run(pth, args.id, opts, dict(os.environ), log=lambda m: print(m, file=sys.stderr))
        return 0
    if word == "status":
        print(connect.as_json(pth, opts, os.environ))
        return 0
    if word in ("start", "") and not (opts.get("connect") or {}).get("cmd"):
        print("swarmbox-sysop: connect: the brain %s cannot be connected from here; %s" % (
            state.clean(_cfg().brain.split()[0]), brain.login_hint(_cfg().brain.split()[0], opts, True)), file=sys.stderr)
        return 2
    if word == "start":
        print(json.dumps(connect.public(connect.start(pth))))
        return 0
    if word == "code":
        try:
            ok = connect.give_code(pth, sys.stdin.read(connect.CODE_MAX + 2))
        except ValueError:
            print("swarmbox-sysop: connect code: that is not a code", file=sys.stderr)
            return 2
        if not ok:
            print("swarmbox-sysop: connect code: no connect waits for a code (swarmbox-sysop connect start)", file=sys.stderr)
            return 1
        print(json.dumps(connect.public(connect.session(pth))))
        return 0
    if word == "cancel":
        if not connect.cancel(pth):
            print("swarmbox-sysop: connect cancel: no connect is running", file=sys.stderr)
            return 1
        print(json.dumps(connect.public(connect.session(pth))))
        return 0
    # no word: the whole flow on a terminal
    if not sys.stdin.isatty():
        print("swarmbox-sysop: connect: on a terminal, or use start, code and status", file=sys.stderr)
        return 2
    s = connect.start(pth)
    try:
        while s and s.get("state") == "starting":
            time.sleep(0.2)
            s = connect.session(pth)
        if s and s.get("state") == "waiting":
            print("Open this link, authorize the sysop, and paste the code it shows:\n\n  %s\n" % s["url"])
            code = input("Code: ").strip()
            if not connect.give_code(pth, code):
                s = connect.session(pth)
            else:
                s = connect.session(pth)
                while s and s.get("state") in connect.ACTIVE:
                    time.sleep(0.2)
                    s = connect.session(pth)
    except (KeyboardInterrupt, EOFError, ValueError):
        connect.cancel(pth)
        print("\nswarmbox-sysop: connect: cancelled", file=sys.stderr)
        return 1
    if s and s.get("state") == "done":
        print("The sysop is connected: its brain logs in with its own token (valid for a year). swarmbox-sysop disconnect forgets it.")
        return 0
    print("swarmbox-sysop: connect: %s" % CONNECT_WORDS.get((s or {}).get("error"), CONNECT_WORDS["failed"]), file=sys.stderr)
    return 1


def cmd_disconnect(args):
    if not connect.forget():
        print("swarmbox-sysop: disconnect: no saved login", file=sys.stderr)
        return 1
    print("The sysop's saved login is forgotten.")
    return 0


def cmd_status(args):
    pth = paths.Paths()
    up = service.running(pth)
    st = ipc.read_json(pth.status) if up else None
    if args.json:
        print(json.dumps({"running": up, "status": st, "recent": service.recent_goals(pth, 5)}, indent=2))
    elif not args.quiet:
        if not up:
            crash = ipc.read_text(pth.crashloop)
            if crash:
                print("sysop: not running: %s. Start it again: swarmbox-addon prepare" % state.clean(crash.strip().rstrip(";.")))
            else:
                print("sysop: not running (the box starts it at boot and again after a crash; by hand: swarmbox-addon prepare)")
        else:
            st = st or {}
            s = st.get("settings", {})
            print("sysop: running (pid %s), bus %s, autonomy %s, countdown %gs, brain %s %s" % (
                st.get("pid", "?"), state.clean(st.get("bus", "?")), state.clean(s.get("autonomy")), s.get("countdown", 0), state.clean(s.get("brain")),
                state.clean(s.get("model"))))
            if s.get("sandbox"):
                print("sandbox: %s" % state.clean(s.get("sandbox")))
            print("current: %s" % (st.get("current") or "none"))
            print("queued: %d" % len(st.get("queue", [])))
        for g in service.recent_goals(pth, 3):
            print("  %-22s %-16s %-6s %s" % (state.clean(g.get("id")), state.clean(g.get("state")), state.clean(g.get("source")),
                                                   state.clean((g.get("text") or "")[:60]).replace("\n", " ")))
    return 0 if up else 1


def cmd_stop(args):
    sess = getattr(args, "session", None)
    if sess is not None:
        try:
            sess = sessions.normalize_id(sess)
        except sessions.SessionError as e:
            print("swarmbox-sysop: stop: %s" % e, file=sys.stderr)
            return 2
    res = actions.stop(paths.Paths(), goal_id=args.goal, session=sess, all=bool(getattr(args, "all", False)) and not args.goal)
    if res.ok:
        print("swarmbox-sysop: " + res.message)
    else:
        ui_host.notify(res.message)
    return res.rc


def cmd_veto(args):
    """Cancel: refuse what waits; with nothing waiting (and no --id), stop the goal that runs (one button for "no" and for "enough")."""
    by = getattr(args, "by", "key") or "key"
    if not actions.ACTOR_RE.fullmatch(by):
        print("swarmbox-sysop: veto: --by must be 1..64 characters of [A-Za-z0-9._:@-]", file=sys.stderr)
        return 2
    aid = getattr(args, "id", None)
    sess = getattr(args, "session", None)
    pth = paths.Paths()
    if aid is None:
        gid, p = actions.pending_of(pth, session=sess)
        if gid and not (p and actions.is_live(p)):
            args.goal = None
            return cmd_stop(args)
    res = actions.veto(pth, by=by, approval_id=aid, session=sess)
    ui_host.notify(res.message)
    return res.rc


def cmd_approve(args):
    by = getattr(args, "by", "key") or "key"
    if not actions.ACTOR_RE.fullmatch(by):
        print("swarmbox-sysop: approve: --by must be 1..64 characters of [A-Za-z0-9._:@-]", file=sys.stderr)
        return 2
    res = actions.approve(paths.Paths(), by=by, approval_id=getattr(args, "id", None), session=getattr(args, "session", None))
    ui_host.notify(res.message)
    return res.rc


def cmd_answer(args):
    res = actions.answer(paths.Paths(), " ".join(args.text), qid=args.id, by="cli", session=getattr(args, "session", None))
    print("swarmbox-sysop: " + res.message, file=sys.stdout if res.ok else sys.stderr)
    return res.rc


def cmd_sessions(args):
    pth = paths.Paths()
    act = args.action or "list"
    try:
        if act == "list":
            items = sessions.list_sessions(pth, include_archived=bool(args.all))
            if args.json:
                print(json.dumps(items, indent=2))
            else:
                for x in items:
                    flags = []
                    if x.get("scope") and x["scope"] != "all":
                        flags.append("scope=" + x["scope"])
                    if x.get("autonomy"):
                        flags.append("autonomy=" + x["autonomy"])
                    if x.get("archived"):
                        flags.append("archived")
                    print("%-18s %-20s %s" % (x["id"], x["name"], " ".join(flags)))
            return 0
        if act == "new":
            if not args.target:
                print("swarmbox-sysop: sessions new requires a name", file=sys.stderr)
                return 2
            entry = sessions.create(pth, args.target, scope=args.scope or "all", autonomy=args.autonomy)
            print(json.dumps(entry) if args.json else entry["id"])
            return 0
        if act == "update":
            if not args.target:
                print("swarmbox-sysop: sessions update requires a session id", file=sys.stderr)
                return 2
            kw = {}
            if args.name is not None:
                kw["name"] = args.name
            if args.scope is not None:
                kw["scope"] = args.scope
            if args.autonomy is not None:
                kw["autonomy"] = args.autonomy
            entry = sessions.update(pth, args.target, **kw)
            print(json.dumps(entry) if args.json else entry["id"])
            return 0
        if act in ("archive", "unarchive"):
            if not args.target:
                print("swarmbox-sysop: sessions %s requires a session id" % act, file=sys.stderr)
                return 2
            entry = sessions.archive(pth, args.target, archived=(act == "archive"))
            print(json.dumps(entry) if args.json else entry["id"])
            return 0
        if act == "clear":
            sid = args.target or sessions.DEFAULT_SESSION
            sessions.clear_conversation(pth, sid)
            print(json.dumps({"ok": True, "id": sessions.normalize_id(sid)}) if args.json else ("cleared " + sid))
            return 0
    except sessions.SessionError as e:
        print("swarmbox-sysop: %s" % e, file=sys.stderr)
        return 1
    return 2


def cmd_automations(args):
    from . import automations
    d = automations.load(paths.Paths())
    items = [x for x in d["items"] if args.all or x.get("state") != "ended"]
    if args.json:
        print(json.dumps(items, indent=1))
        return 0
    for x in items:
        print(automations.listing(x))
    if not items:
        print("no automations" if args.all else "no active automations (--all shows the ended ones)")
    return 0


def cmd_automation(args):
    res = actions.automation(paths.Paths(), args.id, args.action, by="the phone" if args.by == "phone" else "the user")
    print("swarmbox-sysop: " + res.message, file=sys.stdout if res.ok else sys.stderr)
    return res.rc


def cmd_notes(args):
    from . import notes
    pth = paths.Paths()
    try:
        if args.action == "show":
            sys.stdout.write(notes.read(pth, args.name))
        elif args.action == "rm":
            notes.delete(pth, args.name)
            print("swarmbox-sysop: removed %s" % args.name)
        else:
            print(notes.index(pth, limit=100000) or "no notes")
    except notes.NoteError as e:
        print("swarmbox-sysop: %s" % e, file=sys.stderr)
        return 1
    return 0


def cmd_context(args):
    """`context [DIR]`: the digest of the commit of DIR, made now (it waits for the model); prints the file. 0 written or already there,
    1 not a repository or the call failed, 2 sysop.autocontext is off (a digest would be used although it is off). `--check` writes
    nothing and prints how far the digest is from the commit of DIR (digest.assess) and whether a session started there waits."""
    if not _cfg().autocontext:
        print("swarmbox-sysop: sysop.autocontext is off (swarmbox config set sysop.autocontext 1, then swarmbox reset)", file=sys.stderr)
        return 2
    pth = paths.Paths()
    repo = digest.repo_of(os.path.abspath(args.dir))
    if repo is None:
        print("swarmbox-sysop: %s is not in a Git repository with a commit" % args.dir, file=sys.stderr)
        return 1
    if args.check:
        # what a session started in DIR now would get, without writing anything (the Web Studio's New agent box)
        a = digest.assess(repo, digest.Store(digest.digests_dir(pth)))
        print(json.dumps({"repo": repo["name"], "key": repo["key"], "commit": repo["head"], "base": a["base"], "at": a["at"],
                          "changes": len(a["changes"]) if a["changes"] is not None else None, "need": a["need"],
                          "wait": a["need"] in ("new", "behind")}))
        return 0
    ac = digest.AutoContext(None, pth.make())
    tab = args.tab or os.environ.get("SWARMBOX_SYSOP_CONTEXT_TAB", "")     # the Web Studio's Rewrite names the tab that asked
    what = ac.run_one(repo["top"], tab=tab if digest.TAB_RE.match(tab or "") else "", reason="manual" if args.force else None)
    if what in ("failed", "backoff"):
        print("swarmbox-sysop: the digest of %s failed (%s)" % (repo["name"], "tried again later" if what == "backoff" else
                                                               "see the sysop panel or serve.log"), file=sys.stderr)
        return 1
    if not ac.store.has(repo["head"]):
        print("swarmbox-sysop: no digest of %s" % repo["name"], file=sys.stderr)
        return 1
    print(ac.store.file(repo["head"]))
    if what != "have":
        print("swarmbox-sysop: %s the digest of %s at %s" % ({"made": "wrote", "carried": "carried forward"}.get(what, what), repo["name"],
                                                             repo["head"][:12]), file=sys.stderr)
    return 0


def cmd_summarize(args, bus=None):
    """`summarize TAB`: ask the running service for a summary of TAB now (trigger asked: gates 1, 2 and 5 of summary.py). It publishes
    on summary.ASK_TOPIC and returns at once: {"ok": true} (the summary comes in summaries.json), or {"ok": false, "err", "msg"}."""
    def fail(err, msg, rc):
        print(json.dumps({"ok": False, "err": err, "msg": msg}))
        return rc
    if not summary.TAB_RE.match(args.tab or ""):
        return fail("bad_tab", "a tab address such as t3", 2)
    if _cfg().summaries == "off":
        return fail("off", "sysop.summaries is off", 2)
    try:
        (bus or busclient.Bus()).pub(summary.ASK_TOPIC, {"tab": args.tab, "source": "cli"}, source="cli")
    except busclient.BusError as e:
        if e.code == "no_subscriber":
            return fail("not_running", "nobody makes summaries: the sysop is not running", EXIT[e.code])
        return fail(e.code, busclient.words(e), EXIT.get(e.code, 1))
    print(json.dumps({"ok": True}))
    return 0


def _cmd_agent(_args):
    from . import agent
    return agent.run_agent()


def self_test():
    problems = []
    try:
        cfg = config.load(os.environ)
        if cfg.brain != brain.AUTO:       # auto is resolved for each goal: a box without an agent that declares a brain is no broken install
            brain.parse_template(cfg.brain)
    except (config.ConfigError, brain.TemplateError) as e:
        problems.append(str(e))
    gated = policy.Policy(autonomy="auto")
    verdict = gated.assess_run({"tab": "@1", "cmd": "bash"}, "rm -rf ~")
    if verdict.level != "high" or gated.route(verdict).action != "approve":
        problems.append("the policy does not hold a high-risk command for approval (autonomy auto)")
    for p in problems:
        print("swarmbox-sysop: " + p, file=sys.stderr)
    print("swarmbox-sysop: self-test %s" % ("FAILED" if problems else "ok"), file=sys.stderr)
    return 1 if problems else 0


class _Parser(argparse.ArgumentParser):
    """A usage error is one line and where to read the help (the convention of tests/fast/test_cli_help.py), exit 2."""

    def error(self, message):
        m = re.match(r"argument \{[^}]*\}: invalid choice: '([^']*)'", message)
        if m:       # argparse would list every choice, the hidden ones too
            message = "unknown command '%s'" % m.group(1)
        sys.stderr.write("%s: %s\ntry: %s --help\n" % (self.prog, message, self.prog))
        raise SystemExit(2)


def _seconds(raw):
    """--timeout: a whole number of seconds above 0"""
    try:
        v = int(raw)
    except ValueError:
        raise argparse.ArgumentTypeError("a whole number of seconds expected, got %r" % raw)
    if v <= 0:
        raise argparse.ArgumentTypeError("more than 0 seconds expected, got %s" % raw)
    return v


VISIBLE = ("serve", "goal", "status", "stop", "veto", "approve", "answer", "sessions", "automations", "automation", "notes", "context", "summarize",
           "connect", "disconnect", "mcp", "agent")


def parser():
    ap = _Parser(prog="swarmbox-sysop", description=__doc__.split("\n")[0],
                 epilog="`swarmbox-sysop COMMAND --help` describes a command. Exit codes: 2 a usage error; the others are in the docstring of cli.py.")
    ap.add_argument("--self-test", action="store_true", help="check the install without a model")
    # the metavar lists the visible commands: mcp-proxy has no help line and is left out of it (help=SUPPRESS would print literally)
    sub = ap.add_subparsers(dest="cmd", metavar="{%s}" % ",".join(VISIBLE))
    s = sub.add_parser("serve", help="the resident service: reads goals from the bus and runs them, one at a time")
    s.add_argument("--log", action="store_true", help="detached mode: output to serve.log")
    s.add_argument("--dock", action="store_true", help="start the UI helpers (the herdr agent bridge)")
    s.add_argument("--watch", action="store_true", help="run the service as a child and start it again when it dies (what the box does)")
    s.set_defaults(fn=cmd_serve)
    g = sub.add_parser("goal", help="publish a goal for the sysop and print its id")
    g.add_argument("--source", default="cli", help="a short lowercase label of who asks: cli (default), panel, voice")
    g.add_argument("--client-id", default=None, help="the sender's own id of the goal (1..128 characters of [A-Za-z0-9._:-])")
    g.add_argument("--session", default=None, help="target sysop session id (default: default)")
    g.add_argument("--wait", action="store_true", help="follow the goal to its end: exit 0 done, 1 failed, stopped or past --timeout")
    g.add_argument("--timeout", type=_seconds, default=600, help="seconds --wait follows the goal (default 600)")
    g.add_argument("text", nargs="*", metavar="TEXT", help="the goal; - reads it from stdin; none, on a terminal, asks for it")
    g.set_defaults(fn=cmd_goal)
    t = sub.add_parser("status", help="the service and its goals (exit 1 when it is not running)")
    t.add_argument("--json", action="store_true", help="print it as JSON")
    t.add_argument("-q", "--quiet", action="store_true", help="print only the recent goals; the exit code says whether it runs")
    t.set_defaults(fn=cmd_status)
    p = sub.add_parser("stop", help="end the running goal (the queue keeps its place), or GOAL_ID only")
    p.add_argument("--session", default=None, help="stop only this sysop session")
    p.add_argument("--all", action="store_true", help="also drop the queued goals")
    p.add_argument("goal", nargs="?", default=None, metavar="GOAL_ID")
    p.set_defaults(fn=cmd_stop)
    for name, fn, what in (("veto", cmd_veto, "refuse what waits (with nothing waiting: stop the running goal)"), ("approve", cmd_approve, "allow what waits")):
        k = sub.add_parser(name, help=what)
        k.add_argument("--id", default=None, help="the approval it is for (default: the one that waits)")
        k.add_argument("--by", default="key", help="who decides, for the audit file (default key)")
        k.add_argument("--session", default=None, help="sysop session id (default: default)")
        k.set_defaults(fn=fn)
    an = sub.add_parser("answer", help="answer the question the running goal asks")
    an.add_argument("--id", default=None, help="the question it answers (default: the one that waits)")
    an.add_argument("--session", default=None, help="sysop session id (default: default)")
    an.add_argument("text", nargs="+", metavar="TEXT")
    an.set_defaults(fn=cmd_answer)
    se = sub.add_parser("sessions", help="manage parallel sysop sessions: list, new, update, archive, unarchive, clear")
    se.add_argument("action", nargs="?", choices=("list", "new", "update", "archive", "unarchive", "clear"), default="list")
    se.add_argument("target", nargs="?", default=None, help="session name (for new) or session id")
    se.add_argument("--name", default=None, help="new display name (for update)")
    se.add_argument("--scope", default=None, help="session scope: all or repo/path")
    se.add_argument("--autonomy", default=None, help="autonomy override (or inherit)")
    se.add_argument("--all", action="store_true", help="include archived sessions in list")
    se.add_argument("--json", action="store_true", help="print JSON output")
    se.set_defaults(fn=cmd_sessions)
    au = sub.add_parser("automations", help="list the schedules and triggers")
    au.add_argument("--all", action="store_true", help="the ended ones too")
    au.add_argument("--json", action="store_true", help="print them as JSON")
    au.set_defaults(fn=cmd_automations)
    a1 = sub.add_parser("automation", help="pause, resume or cancel one")
    a1.add_argument("action", choices=("pause", "resume", "cancel", "restore"))
    a1.add_argument("--by", choices=("user", "phone"), default="user", help="who asks: the Studio's user (default) or the phone app")
    a1.add_argument("id")
    a1.set_defaults(fn=cmd_automation)
    no = sub.add_parser("notes", help="the sysop's notes: list, show NAME, rm NAME")
    no.add_argument("action", nargs="?", choices=("list", "show", "rm"), default="list")
    no.add_argument("name", nargs="?")
    no.set_defaults(fn=cmd_notes)
    m = sub.add_parser("mcp", help="the MCP server of a goal (the brain's MCP config runs it)")
    m.add_argument("--socket", default=None, help=argparse.SUPPRESS)
    m.set_defaults(fn=lambda a: mcpserver.main(socket_path=a.socket))
    mp = sub.add_parser("mcp-proxy")         # internal: the brain's MCP config runs it; no help line, so it is not listed
    mp.add_argument("socket")
    mp.add_argument("--reconnect", action="store_true", help=argparse.SUPPRESS)
    mp.set_defaults(fn=lambda a: mcpserver.proxy(a.socket, reconnect=a.reconnect))
    c = sub.add_parser("context", help="write the repository digest of DIR's commit now and print its file")
    c.add_argument("dir", nargs="?", default=".", metavar="DIR", help="a folder of the repository (default: here)")
    c.add_argument("--force", action="store_true", help="make it again even when it is there")
    c.add_argument("--check", action="store_true", help="print, as JSON, how far the digest is from DIR's commit; write nothing")
    c.add_argument("--tab", default="", help=argparse.SUPPRESS)
    c.set_defaults(fn=cmd_context)
    sm = sub.add_parser("summarize", help="a summary of TAB now (it lands in summaries.json)")
    sm.add_argument("tab", metavar="TAB")
    sm.set_defaults(fn=cmd_summarize)
    cn = sub.add_parser("connect", help="connect the brain to your account: a link to authorize, then its code")
    cn.add_argument("word", nargs="?", choices=["start", "code", "cancel", "status", "run"], help="a step (the Web Studio's); none: the whole flow")
    cn.add_argument("--json", action="store_true", help=argparse.SUPPRESS)
    cn.add_argument("--id", default=None, help=argparse.SUPPRESS)
    cn.set_defaults(fn=cmd_connect)
    sub.add_parser("disconnect", help="forget the login a connect saved").set_defaults(fn=cmd_disconnect)
    sub.add_parser("agent", help="the OSC 7501 agent bridge of herdr (serve --dock starts it)").set_defaults(fn=_cmd_agent)
    return ap


def main(argv=None):
    argv = sys.argv[1:] if argv is None else list(argv)
    ap = parser()
    if argv == ["help"]:
        ap.print_help(sys.stdout)
        return 0
    args = ap.parse_args(argv)
    if args.self_test:
        return self_test()
    if not args.cmd:
        ap.print_help(sys.stderr)
        return 2
    try:
        return args.fn(args)
    except paths.SysopPathError as e:
        print("swarmbox-sysop: %s" % e, file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        return 130
