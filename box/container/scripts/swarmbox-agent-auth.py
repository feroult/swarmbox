#!/usr/bin/env python3
"""swarmbox-agent-auth: manage unified per-agent logins for tabs and Sysop."""
import json
import os
import sys

for _d in (os.path.dirname(os.path.abspath(__file__)), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_agent_auth.py")):
        if _d not in sys.path:
            sys.path.insert(0, _d)
        break

import swarmbox_agent_auth as auth  # noqa: E402
import swarmbox_agents  # noqa: E402


USAGE = """usage: swarmbox-agent-auth COMMAND [ARGS]

Manage unified per-agent logins for agent tabs and Sysop.

Commands:
  status                    Show login status for all agents as JSON
  start AGENT               Start a browser/device login session
  code AGENT                Send pasted OAuth code on stdin
  cancel AGENT              Cancel an active login session
  apikey AGENT [ENV_VAR]    Save an API key read from stdin
  disconnect AGENT          Remove saved credentials for AGENT
"""


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    cmd = args[0] if args else "status"
    if cmd in ("-h", "--help", "help"):
        sys.stdout.write(USAGE)
        return 0
    if cmd == "status" and len(args) == 1:
        print(json.dumps(auth.status_all()))
        return 0
    if cmd == "start" and len(args) >= 2:
        aid = args[1]
        s = auth.start(aid)
        print(json.dumps({"ok": True, "session": auth.public_session(s)}))
        return 0
    if cmd == "run" and len(args) >= 4 and args[2] == "--id":
        auth._run_pty(args[1], args[3])
        return 0
    if cmd == "code" and len(args) >= 2:
        aid = args[1]
        code = sys.stdin.read(auth.CODE_MAX + 1).strip()
        try:
            ok = auth.give_code(aid, code)
        except ValueError as e:
            sys.stderr.write("%s\n" % e)
            return 2
        if not ok:
            sys.stderr.write("not waiting for code\n")
            return 1
        print(json.dumps({"ok": True}))
        return 0
    if cmd == "cancel" and len(args) >= 2:
        auth.cancel(args[1])
        print(json.dumps({"ok": True}))
        return 0
    if cmd == "apikey" and len(args) >= 2:
        aid = args[1]
        var = args[2] if len(args) >= 3 else ""
        ag = swarmbox_agents.get(aid)
        if not ag:
            sys.stderr.write("unknown agent\n")
            return 2
        allowed = list((ag.get("secrets") or {}).get("env") or ())
        if not var:
            var = auth._primary_api_env(ag)
        if not var or (allowed and var not in allowed):
            sys.stderr.write("unsupported env var\n")
            return 2
        key = sys.stdin.read(4097).strip()
        try:
            auth.save(aid, var, key, via="apikey")
        except ValueError as e:
            sys.stderr.write("%s\n" % e)
            return 2
        print(json.dumps({"ok": True}))
        return 0
    if cmd == "custom" and len(args) >= 4:
        aid, url, model = args[1], args[2], args[3]
        key = sys.stdin.read(4097).strip()
        try:
            auth.save_custom_endpoint(aid, url, model, key)
        except ValueError as e:
            sys.stderr.write("%s\n" % e)
            return 2
        print(json.dumps({"ok": True}))
        return 0
    if cmd == "disconnect" and len(args) >= 2:
        auth.disconnect(args[1])
        print(json.dumps({"ok": True}))
        return 0
    sys.stderr.write("swarmbox-agent-auth: unknown command or option '%s'\ntry: swarmbox-agent-auth --help\n" % cmd)
    return 2


if __name__ == "__main__":
    sys.exit(main())
