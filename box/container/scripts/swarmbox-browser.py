#!/usr/bin/python3 -S
"""swarmbox-browser: the box's shared headless Chromium (docs/browser.md), started when it is first used and stopped when idle.

  swarmbox-browser status [--json]        is it running, its port, connections, pages and memory
  swarmbox-browser start                  start it if it is not running; print its DevTools address (http://127.0.0.1:<port>)
  swarmbox-browser stop                   stop it (the next use starts it again)
  swarmbox-browser mode [isolated|shared] show or set the mode, then give every agent the new MCP list (swarmbox-mcp sync)
  swarmbox-browser set idle-minutes N     stop it after N minutes without a connection (0 never, at most 1440); a running one too
  swarmbox-browser set profile fresh|kept a new profile at every start, or one that keeps cookies and logins (from the next start)
  swarmbox-browser mcp COMMAND [ARG...]   start it if needed, then run COMMAND (the chrome-devtools MCP server, in shared mode),
                                          journaling each tool call and its answer in activity.jsonl (the Web Studio shows them)
  swarmbox-browser serve                  the supervisor itself, in the foreground (start runs it in the background)

Modes. shared (the default): one Chromium for the whole box, which the agents' MCP servers attach to (--browserUrl) and which a
person can watch (its DevTools port, 127.0.0.1 only; the Browser page of the Web Studio); the agents see each other's tabs.
isolated: every agent session that calls a browser tool starts its own Chromium, which nobody can watch.

Lazy. Nothing runs until something needs the browser: an agent's first browser tool call (swarmbox-mcp-lazy starts `swarmbox-browser
mcp ...` only then), `start`, or a viewer. The supervisor counts the open connections to the DevTools port (each MCP server and each
viewer holds one websocket) and stops Chromium after idleMinutes with none.

Settings: $XDG_CONFIG_HOME/swarmbox/browser.json, {"mode": "isolated"|"shared", "idleMinutes": 10, "port": 9222, "profile": "fresh"|"kept"}; idleMinutes 0 never
stops it. A remote browser (SWARMBOX_BROWSER_URL, the BROWSER_URL setting of the box) wins over both modes.
Runtime files: /tmp/swarmbox/browser/ (lock, serve.pid, the profile of this run, chromium.log, activity.jsonl: one JSON line per
tool call of an agent and one per answer, with its terminal id, folder, tool, arguments cut at 300 characters, status and time). The profile is new at every start, unless "profile": "kept"
(then $XDG_DATA_HOME/swarmbox/browser/profile keeps cookies and logins).

The standard library only, without site (-S): the supervisor lives as long as Chromium, at ~5 MB.
Test-only variables: SWARMBOX_TEST_RUN_DIR (replaces /tmp/swarmbox), SWARMBOX_TEST_CHROMIUM (the program), SWARMBOX_TEST_BROWSER_POLL
(seconds between two counts, default 5).
"""
import fcntl
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request

DEFAULTS = {"mode": "shared", "idleMinutes": 10, "port": 9222, "profile": "fresh"}
PROFILES = ("fresh", "kept")
MODES = ("isolated", "shared")
START_TIMEOUT = 20.0
KILL_AFTER = 5.0
JOURNAL_MAX = 2 * 1024 * 1024     # bytes: then activity.jsonl becomes activity.jsonl.1 (one old file kept)
ARG_MAX = 300                     # characters of a string argument kept in the journal


def say(msg):
    try:
        sys.stderr.write("swarmbox-browser: %s\n" % msg)
        sys.stderr.flush()
    except (OSError, ValueError):
        pass


# ---- settings and paths ------------------------------------------------------------------------------------------------------------
def config_path():
    xdg = os.environ.get("XDG_CONFIG_HOME", "")
    base = xdg.rstrip("/") if xdg.startswith("/") else os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, "swarmbox", "browser.json")


def settings():
    """the settings, every field checked (a bad value is the default's)"""
    out = dict(DEFAULTS)
    try:
        with open(config_path()) as f:
            v = json.load(f)
    except (OSError, ValueError):
        v = {}
    if not isinstance(v, dict):
        v = {}
    if v.get("mode") in MODES:
        out["mode"] = v["mode"]
    m = v.get("idleMinutes")
    if isinstance(m, (int, float)) and not isinstance(m, bool) and m >= 0:
        out["idleMinutes"] = m
    p = v.get("port")
    if isinstance(p, int) and not isinstance(p, bool) and 1024 <= p <= 65535:
        out["port"] = p
    if v.get("profile") in PROFILES:
        out["profile"] = v["profile"]
    return out


def kept_profile():
    """the profile kept between starts (cookies, logins), when the setting asks for one: under XDG_DATA_HOME, 0700"""
    xdg = os.environ.get("XDG_DATA_HOME", "")
    base = xdg.rstrip("/") if xdg.startswith("/") else os.path.join(os.path.expanduser("~"), ".local", "share")
    return os.path.join(base, "swarmbox", "browser", "profile")


def languages():
    """Accept-Language for the browser: the language of the browser that opened the Studio last (language.json's `detected`), else
    the Studio's own; a box in Brazil that asks for English pages looks less like a person"""
    try:
        with open(os.path.join(os.path.dirname(config_path()), "language.json")) as f:
            v = json.load(f)
    except (OSError, ValueError):
        v = {}
    v = v if isinstance(v, dict) else {}
    for loc in (v.get("detected"), v.get("ui")):
        if isinstance(loc, str) and len(loc) == 5 and loc[2] == "-" and loc[:2].isalpha() and loc[3:].isalpha():
            lang = loc[:2].lower()
            return ",".join(dict.fromkeys([loc, lang, "en-US", "en"]))
    return "en-US,en"


def save_settings(changes):
    path = config_path()
    try:
        with open(path) as f:
            cur = json.load(f)
    except (OSError, ValueError):
        cur = {}
    if not isinstance(cur, dict):
        cur = {}
    cur.update(changes)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".browser.json.")
    with os.fdopen(fd, "w") as f:
        json.dump(cur, f, indent=2)
        f.write("\n")
    os.replace(tmp, path)


def run_dir():
    return os.path.join(os.environ.get("SWARMBOX_TEST_RUN_DIR") or "/tmp/swarmbox", "browser")


def chromium():
    return os.environ.get("SWARMBOX_TEST_CHROMIUM") or "/usr/bin/chromium"


def url(port):
    return "http://127.0.0.1:%d" % port


# ---- probes ------------------------------------------------------------------------------------------------------------------------
def get_json(port, path, timeout=1.0):
    try:
        with urllib.request.urlopen(url(port) + path, timeout=timeout) as r:
            return json.loads(r.read().decode("utf-8", "replace"))
    except (OSError, ValueError, urllib.error.URLError):
        return None


def alive(port):
    v = get_json(port, "/json/version")
    return isinstance(v, dict) and "Browser" in v


def connections(port):
    """the established connections whose local end is 127.0.0.1:<port> (each client of the DevTools port, seen from Chromium's side)"""
    n = 0
    want = ":%04X" % port
    for name in ("/proc/net/tcp", "/proc/net/tcp6"):
        try:
            with open(name) as f:
                next(f, None)
                for line in f:
                    parts = line.split()
                    if len(parts) > 3 and parts[3] == "01" and parts[1].endswith(want):
                        n += 1
        except OSError:
            pass
    return n


def proc_kb(pid):
    """a process's proportional memory (Pss: a shared page counts once in all), in KB; its resident memory if smaps_rollup is missing"""
    try:
        with open("/proc/%s/smaps_rollup" % pid) as f:
            for line in f:
                if line.startswith("Pss:"):
                    return int(line.split()[1])
    except (OSError, ValueError, IndexError):
        pass
    with open("/proc/%s/statm" % pid) as f:
        return int(f.read().split()[1]) * (os.sysconf("SC_PAGE_SIZE") // 1024)


def group_rss_kb(pgid):
    """the memory of every process of the group, in KB (Chromium is a group: browser, zygote, renderers, GPU, utility)"""
    total = 0
    try:
        pids = [p for p in os.listdir("/proc") if p.isdigit()]
    except OSError:
        return 0
    for p in pids:
        try:
            with open("/proc/%s/stat" % p) as f:
                st = f.read()
            fields = st[st.rindex(")") + 2:].split()
            if int(fields[2]) != pgid:
                continue
            total += proc_kb(p)
        except (OSError, ValueError, IndexError):
            continue
    return total


def read_pid(name):
    try:
        with open(os.path.join(run_dir(), name)) as f:
            pid = int(f.read().strip())
        os.kill(pid, 0)
        return pid
    except (OSError, ValueError):
        return None


# ---- start, stop -------------------------------------------------------------------------------------------------------------------
def ensure(port=None):
    """start the supervisor unless the browser answers; True when it answers. One start at a time: the lock holds the others."""
    port = port or settings()["port"]
    if alive(port):
        return True
    os.makedirs(run_dir(), mode=0o700, exist_ok=True)
    with open(os.path.join(run_dir(), "lock"), "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if alive(port):
            return True
        log = open(os.path.join(run_dir(), "chromium.log"), "wb")   # this run only: Chromium is verbose
        try:
            subprocess.Popen([sys.executable, "-S", os.path.abspath(__file__), "serve"], stdin=subprocess.DEVNULL, stdout=log,
                             stderr=log, start_new_session=True, close_fds=True)
        finally:
            log.close()
        deadline = time.time() + START_TIMEOUT
        while time.time() < deadline:
            if alive(port):
                return True
            time.sleep(0.1)
    say("Chromium did not answer on %s within %d s (see %s)" % (url(port), START_TIMEOUT, os.path.join(run_dir(), "chromium.log")))
    return False


def stop():
    pid = read_pid("serve.pid")
    if pid is None:
        return False
    os.kill(pid, signal.SIGTERM)
    deadline = time.time() + KILL_AFTER + 2
    while time.time() < deadline and read_pid("serve.pid") == pid:
        time.sleep(0.1)
    return True


def kill_group(proc):
    if proc.poll() is not None:
        return
    try:
        os.killpg(proc.pid, signal.SIGTERM)
    except OSError:
        return
    try:
        proc.wait(KILL_AFTER)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            pass
        proc.wait()


class Stop(Exception):
    pass


def user_agent():
    """Chromium's own user agent without "Headless": sites such as x.com answer 403 to HeadlessChrome; None if the version is unknown"""
    try:
        out = subprocess.run([chromium(), "--version"], capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.TimeoutExpired):
        return None
    major = next((w.split(".")[0] for w in out.split() if w[:1].isdigit() and "." in w), "")
    if not major.isdigit():
        return None
    return "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/%s.0.0.0 Safari/537.36" % major


def serve():
    """Chromium in its own process group, watched: it ends when Chromium ends, on SIGTERM, or after idleMinutes without a client"""
    cfg = settings()
    port = cfg["port"]
    idle = float(cfg["idleMinutes"]) * 60
    poll = float(os.environ.get("SWARMBOX_TEST_BROWSER_POLL") or 5)
    d = run_dir()
    os.makedirs(d, mode=0o700, exist_ok=True)
    kept = cfg["profile"] == "kept"
    if kept:
        profile = kept_profile()
        os.makedirs(profile, mode=0o700, exist_ok=True)
    else:
        profile = tempfile.mkdtemp(prefix="profile-", dir=d)
    pidfile = os.path.join(d, "serve.pid")
    marker = os.path.join(d, "running-profile")   # the profile this run uses: status says when the setting asks for another

    def on_signal(signum, frame):
        raise Stop()

    for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(s, on_signal)
    proc = None
    try:
        with open(pidfile, "w") as f:
            f.write("%d\n" % os.getpid())
        with open(marker, "w") as f:
            f.write(cfg["profile"] + "\n")
        # what a page's scripts see should look like a desktop: a 1920x1080 screen (headless reports 800x600, smaller than its own
        # window), WebGL by software (SwiftShader; none at all is rare in a person's browser) and the person's languages
        argv = [chromium(), "--headless", "--no-sandbox", "--disable-setuid-sandbox", "--disable-dev-shm-usage",
                "--enable-unsafe-swiftshader", "--window-size=1920,1080", "--screen-info={0,0 1920x1080}",
                "--accept-lang=" + languages(), "--no-first-run", "--no-default-browser-check", "--remote-debugging-address=127.0.0.1",
                "--remote-debugging-port=%d" % port, "--user-data-dir=" + profile]
        ua = user_agent()
        if ua:
            argv.append("--user-agent=" + ua)
        argv.append("about:blank")
        proc = subprocess.Popen(argv, stdin=subprocess.DEVNULL, start_new_session=True)
        with open(os.path.join(d, "chromium.pid"), "w") as f:
            f.write("%d\n" % proc.pid)
        say("started Chromium (pid %d) on %s, idle stop after %s min" % (proc.pid, url(port), cfg["idleMinutes"]))
        quiet_since = time.time()
        while proc.poll() is None:
            time.sleep(poll)
            minutes = settings()["idleMinutes"]   # read again: Settings > Browser changes it while Chromium runs
            idle = float(minutes) * 60
            if connections(port):
                quiet_since = time.time()
            elif idle > 0 and time.time() - quiet_since >= idle:
                say("no client for %s min: stopping" % minutes)
                break
        else:
            say("Chromium ended (status %s)" % proc.returncode)
    except Stop:
        say("stopping")
    finally:
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        if proc is not None:
            kill_group(proc)
        for name in ("chromium.pid", "running-profile", "serve.pid"):
            try:
                os.unlink(os.path.join(d, name))
            except OSError:
                pass
        if not kept:
            shutil.rmtree(profile, ignore_errors=True)
    return 0


# ---- the journal of the agents' browser tool calls ---------------------------------------------------------------------------------
def journal_path():
    return os.path.join(run_dir(), "activity.jsonl")


def short(v):
    """an argument for the journal: strings cut at ARG_MAX characters, containers walked, the rest as it is"""
    if isinstance(v, str):
        return v if len(v) <= ARG_MAX else v[:ARG_MAX] + "\u2026"
    if isinstance(v, dict):
        return {str(k): short(x) for k, x in list(v.items())[:20]}
    if isinstance(v, list):
        return [short(x) for x in v[:20]]
    return v


class Journal:
    """one JSON line per event, appended with one write (O_APPEND), the file private to the user (0600)"""

    def __init__(self):
        self.lock = threading.Lock()
        self.who = {"term": os.environ.get("HC_TERMINAL_ID", ""), "cwd": os.getcwd(), "pid": os.getpid()}

    def write(self, entry):
        entry = dict(self.who, at=int(time.time() * 1000), **entry)
        line = (json.dumps(entry, ensure_ascii=False) + "\n").encode("utf-8", "replace")
        path = journal_path()
        with self.lock:
            try:
                os.makedirs(run_dir(), mode=0o700, exist_ok=True)
                try:
                    if os.path.getsize(path) > JOURNAL_MAX:
                        os.replace(path, path + ".1")
                except OSError:
                    pass
                fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
                try:
                    os.write(fd, line)
                finally:
                    os.close(fd)
            except OSError:
                pass


def result_text(msg):
    """the first line of the first text of a tools/call answer, for the journal"""
    res = msg.get("result") if isinstance(msg.get("result"), dict) else {}
    for c in res.get("content") or []:
        if isinstance(c, dict) and c.get("type") == "text" and isinstance(c.get("text"), str):
            return c["text"].strip().split("\n")[0][:200]
    err = msg.get("error")
    return str(err.get("message", ""))[:200] if isinstance(err, dict) else ""


def relay(argv):
    """run the MCP server COMMAND, copying its stdin and stdout line by line, and journal every tools/call and its answer"""
    try:
        child = subprocess.Popen(argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE, bufsize=0)
    except OSError as e:
        say("cannot run %s: %s" % (argv[0], e.strerror))
        return 1
    journal = Journal()
    calls = {}       # request id -> (tool, start time)
    lock = threading.Lock()

    def watch_in(line):
        try:
            msg = json.loads(line)
        except ValueError:
            return
        if not isinstance(msg, dict) or msg.get("method") != "tools/call" or "id" not in msg:
            return
        params = msg.get("params") if isinstance(msg.get("params"), dict) else {}
        tool = str(params.get("name") or "")
        with lock:
            calls[json.dumps(msg["id"])] = (tool, time.time())
        journal.write({"kind": "call", "id": msg["id"], "tool": tool, "args": short(params.get("arguments") or {})})

    def watch_out(line):
        if not calls:
            return
        try:
            msg = json.loads(line)
        except ValueError:
            return
        if not isinstance(msg, dict) or "id" not in msg or "method" in msg:
            return
        with lock:
            started = calls.pop(json.dumps(msg["id"]), None)
        if started is None:
            return
        res = msg.get("result") if isinstance(msg.get("result"), dict) else {}
        ok = "error" not in msg and not res.get("isError")
        journal.write({"kind": "result", "id": msg["id"], "tool": started[0], "ok": ok,
                       "ms": int((time.time() - started[1]) * 1000), "text": result_text(msg)})

    def pump_out():
        out = sys.stdout.buffer
        for line in iter(child.stdout.readline, b""):
            try:
                out.write(line)
                out.flush()
            except (OSError, ValueError):
                break
            watch_out(line)

    t = threading.Thread(target=pump_out, daemon=True)
    t.start()

    def on_signal(signum, frame):
        if child.poll() is None:
            child.send_signal(signum)

    def pump_in():
        # the end of standard input closes the server's; the server's end ends this command (the thread is a daemon)
        try:
            for line in iter(sys.stdin.buffer.readline, b""):
                watch_in(line)
                child.stdin.write(line)
                child.stdin.flush()
        except (OSError, ValueError):
            pass
        try:
            child.stdin.close()
        except OSError:
            pass

    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(sig, on_signal)
    threading.Thread(target=pump_in, daemon=True).start()
    code = child.wait()
    t.join(2)
    return code


# ---- the commands ------------------------------------------------------------------------------------------------------------------
def status():
    cfg = settings()
    port = cfg["port"]
    up = alive(port)
    cpid = read_pid("chromium.pid")
    pages = get_json(port, "/json/list") if up else None
    pages = [p for p in pages if isinstance(p, dict) and p.get("type") == "page"] if isinstance(pages, list) else []
    running_profile = ""
    if up:
        try:
            with open(os.path.join(run_dir(), "running-profile")) as f:
                running_profile = f.read().strip()
        except OSError:
            pass
    return {"mode": cfg["mode"], "idleMinutes": cfg["idleMinutes"], "profile": cfg["profile"], "runningProfile": running_profile,
            "port": port, "url": url(port), "running": up,
            "pid": cpid, "supervised": read_pid("serve.pid") is not None, "connections": connections(port) if up else 0,
            "pages": [{"title": p.get("title") or "", "url": p.get("url") or ""} for p in pages],
            "rssKB": group_rss_kb(cpid) if cpid else 0,
            "remote": os.environ.get("SWARMBOX_BROWSER_URL", ""), "journal": journal_path()}


def print_status(st):
    print("mode:        %s%s" % (st["mode"], " (a remote browser is set: %s)" % st["remote"] if st["remote"] else ""))
    if not st["running"]:
        print("running:     no (starts at its first use)")
        return
    print("running:     yes, %s%s" % (st["url"], "" if st["supervised"] else " (not started by swarmbox-browser)"))
    print("connections: %d" % st["connections"])
    if st["rssKB"]:
        print("memory:      %d MB" % (st["rssKB"] // 1024))
    print("idle stop:   %s" % ("never" if not st["idleMinutes"] else "after %s min without a connection" % st["idleMinutes"]))
    print("pages:       %d" % len(st["pages"]))
    for p in st["pages"]:
        print("  %s  %s" % (p["url"], p["title"]))


def set_mode(mode):
    save_settings({"mode": mode})
    if mode == "isolated":
        stop()
    try:
        r = subprocess.run(["swarmbox-mcp", "sync"], capture_output=True, text=True, timeout=120)
        ok = r.returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        ok = False
    print("mode: %s" % mode)
    if ok:
        print("the agents get it in their next session (a running session keeps its browser)")
    else:
        say("the mode is saved, but `swarmbox-mcp sync` failed: run it to give the agents the new list")
    return 0


IDLE_MAX = 1440   # minutes: a day


def set_setting(key, value):
    """`set idle-minutes N` or `set profile fresh|kept`: 0 when saved, 2 for a key or value that is not one"""
    if key == "idle-minutes":
        try:
            n = int(value)
        except ValueError:
            n = -1
        if not 0 <= n <= IDLE_MAX:
            say("idle-minutes is a whole number from 0 (never stop) to %d, not %r" % (IDLE_MAX, value))
            return 2
        save_settings({"idleMinutes": n})
        print("idle stop: %s" % ("never" if not n else "after %d min without a connection" % n))
        return 0
    if key == "profile":
        if value not in PROFILES:
            say("a profile is fresh or kept, not %r" % value)
            return 2
        save_settings({"profile": value})
        print("profile: %s%s" % (value, " (from the next start: stop the browser to use it now)" if alive(settings()["port"]) else ""))
        return 0
    say("unknown setting %r: idle-minutes or profile; try: swarmbox-browser --help" % key)
    return 2


USAGE = __doc__.split("\n\n")[1]


def main(argv):
    if not argv:
        sys.stderr.write(USAGE + "\n")
        return 2
    if argv[0] in ("-h", "--help", "help"):
        print(__doc__)
        return 0
    cmd, rest = argv[0], argv[1:]
    if cmd != "mcp" and rest[:1] and rest[0] in ("-h", "--help"):
        print(__doc__)
        return 0
    if cmd == "status":
        st = status()
        if "--json" in rest:
            print(json.dumps(st))
        else:
            print_status(st)
        return 0
    if cmd == "start":
        port = settings()["port"]
        if not ensure(port):
            return 1
        print(url(port))
        return 0
    if cmd == "stop":
        if not stop():
            print("not running" if not alive(settings()["port"]) else "running, but not started by swarmbox-browser: not stopped")
        return 0
    if cmd == "mode":
        if not rest:
            print(settings()["mode"])
            return 0
        if rest[0] not in MODES:
            say("a mode is isolated or shared, not %r; try: swarmbox-browser --help" % rest[0])
            return 2
        return set_mode(rest[0])
    if cmd == "set":
        if len(rest) != 2:
            say("set needs a KEY and a VALUE; try: swarmbox-browser --help")
            return 2
        return set_setting(rest[0], rest[1])
    if cmd == "mcp":
        if rest[:1] == ["--"]:
            rest = rest[1:]
        if not rest:
            say("mcp needs a COMMAND; try: swarmbox-browser --help")
            return 2
        ensure()   # if it fails the server still answers; its tool calls say the browser cannot be reached
        return relay(rest)
    if cmd == "serve":
        return serve()
    say("unknown command %r; try: swarmbox-browser --help" % cmd)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
