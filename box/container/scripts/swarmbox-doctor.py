#!/usr/bin/env python3
"""swarmbox-doctor: check the box and print a pass / warn / fail report, one suggested fix per problem.

usage: swarmbox-doctor [--json] [--no-color]

Checks: nested Podman, workspace disk, memory, the box's health file, the gateway (its port), the Web Studio and the bus (how often
their supervisor restarted them in the last hour, from its markers in gateway.log, web-terminal.log and bus.log), addons (swarmbox addon check), agents
(swarmbox-agents), stacks (swarmbox stack check --json), worktrees (swarmbox-worktree scan: orphan folders) and previews (the
registry's ports that nothing listens on) and usage (swarmbox-usage --check: an agent whose transcripts its adapter no longer
reads). Read-only: it changes nothing; the fixes are commands for you to run.

Exit status: 0 when no check failed (warnings allowed), 1 when one did, 2 on a usage error; -h, --help and help print this and
exit 0. `swarmbox doctor` on the host runs its own checks (Podman, /dev/net/tun, the box's container) and then this command in the box.

Test hooks: SWARMBOX_TEST_MEMINFO replaces /proc/meminfo, SWARMBOX_TEST_DISK_PATH the folder whose free space is checked.
"""
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import time

PASS, WARN, FAIL = "pass", "warn", "fail"
GB = 1 << 30
MB = 1 << 20
DISK_WARN, DISK_FAIL = 10 * GB, 2 * GB
MEM_WARN, MEM_FAIL = 1 * GB, 256 * MB
PODMAN_MIN = (4, 3)
WEB_PORT_DEFAULT = 7681
TIMEOUT = 30
RESTARTS_WARN = 3           # restarts in the last hour that make a service's check a warning
LOG_TAIL = 256 * 1024       # the end of a log that is read for the markers (the trimmer keeps the logs under 4 MiB)
# the marker the box's supervisor writes in a service's log when it exits (supervise_one in entrypoint.sh)
MARK_RE = re.compile(r"^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d) supervisor\[\d+\]: (\S+) exited \(code \S+, signal \S+\) after \d+ s; "
                     r"restart \d+ in the last hour(?:; last error: (.*))?$")


def check(name, status, detail, fix=""):
    return {"check": name, "status": status, "detail": detail, "fix": fix if status != PASS else ""}


def run(argv, timeout=TIMEOUT):
    """(exit code, stdout, stderr); 127 when the program is missing, 124 on timeout."""
    try:
        p = subprocess.run(argv, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)
        return p.returncode, p.stdout, p.stderr
    except FileNotFoundError:
        return 127, "", "%s: not found" % argv[0]
    except subprocess.TimeoutExpired:
        return 124, "", "%s: timed out after %ds" % (argv[0], timeout)


def state_dir():
    xdg = os.environ.get("XDG_STATE_HOME", "")
    base = xdg.rstrip("/") if xdg.startswith("/") else os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, "swarmbox")


def web_port():
    try:
        port = int(os.environ.get("SWARMBOX_WEB_PORT") or WEB_PORT_DEFAULT)
        return port if 1 <= port <= 65535 else WEB_PORT_DEFAULT
    except ValueError:
        return WEB_PORT_DEFAULT


def listening(port):
    for family, addr in ((socket.AF_INET, "127.0.0.1"), (socket.AF_INET6, "::1")):
        try:
            with socket.socket(family, socket.SOCK_STREAM) as s:
                s.settimeout(0.5)
                if s.connect_ex((addr, port)) == 0:
                    return True
        except OSError:
            continue
    return False


def plural(n, one, other=None):
    """"1 port", "3 ports": the count and its noun (other defaults to one + "s")."""
    return "%d %s" % (n, one if n == 1 else (other or one + "s"))


def human(n):
    return "%.1f GB" % (n / GB) if n >= GB else "%d MB" % (n // MB)


# ---------------------------------------------------------------- graders (pure: what a number means)

def grade_disk(free):
    if free < DISK_FAIL:
        return FAIL
    return WARN if free < DISK_WARN else PASS


def grade_memory(available):
    if available < MEM_FAIL:
        return FAIL
    return WARN if available < MEM_WARN else PASS


def parse_podman_version(text):
    m = re.search(r"(\d+)\.(\d+)", text or "")
    return (int(m.group(1)), int(m.group(2))) if m else None


def parse_meminfo(text):
    """{key: bytes} of /proc/meminfo (its values are in kB)."""
    out = {}
    for line in text.splitlines():
        m = re.match(r"^(\w+):\s+(\d+)\s*kB", line)
        if m:
            out[m.group(1)] = int(m.group(2)) * 1024
    return out


def parse_addon_table(text):
    """{addon: (state, detail)} of `swarmbox addon check` (a header, then NAME STATE DETAIL in columns; a state may hold a space)."""
    out = {}
    for line in text.splitlines()[1:]:
        m = re.match(r"^(\S+)\s+(ok|missing|needs reinstall|update pending|broken)\b\s*(.*)$", line)
        if m:
            out[m.group(1)] = (m.group(2), m.group(3).strip())
    return out


# ---------------------------------------------------------------- the checks

def check_podman():
    rc, out, err = run(["podman", "--version"])
    if rc != 0:
        return check("nested podman", FAIL, "podman is not installed in the box", "the image is incomplete: `swarmbox update` on the host")
    v = parse_podman_version(out)
    if v is None:
        return check("nested podman", WARN, "could not read the version (%r)" % out.strip(), "run `podman --version` to see why")
    if v < PODMAN_MIN:
        return check("nested podman", FAIL, "Podman %d.%d, %d.%d or newer is needed" % (v + PODMAN_MIN),
                     "`swarmbox update` on the host")
    rc, out, err = run(["podman", "info", "--format", "{{.Host.OCIRuntime.Name}} {{.Store.GraphDriverName}}"])
    if rc != 0:
        last = (err.strip().splitlines() or ["podman info failed"])[-1]
        return check("nested podman", FAIL, "Podman %d.%d installed, but `podman info` fails: %s" % (v + (last,)),
                     "nested Podman needs /dev/net/tun on the host and the box's create flags: `swarmbox reset` on the host")
    return check("nested podman", PASS, "Podman %d.%d, containers work (%s)" % (v + (" / ".join(out.split()) or "?",)))


def check_disk():
    path = os.environ.get("SWARMBOX_TEST_DISK_PATH") or os.path.expanduser("~")
    try:
        free = shutil.disk_usage(path).free
    except OSError as e:
        return check("disk", WARN, "cannot read the free space of %s: %s" % (path, e.strerror), "check that the workspace is mounted")
    return check("disk", grade_disk(free), "%s free in the workspace (%s)" % (human(free), path),
                 "free space: `swarmbox stack gc`, unused images (`podman images`), old worktrees and build folders")


def check_memory():
    path = os.environ.get("SWARMBOX_TEST_MEMINFO") or "/proc/meminfo"
    try:
        with open(path) as f:
            info = parse_meminfo(f.read())
    except OSError:
        return check("memory", WARN, "cannot read %s" % path, "run `free -h` to see the memory the box has")
    if "MemAvailable" not in info:
        return check("memory", WARN, "no MemAvailable in %s" % path, "run `free -h` to see the memory the box has")
    avail, total = info["MemAvailable"], info.get("MemTotal", 0)
    return check("memory", grade_memory(avail), "%s available of %s" % (human(avail), human(total)),
                 "close idle agents and previews; on WSL2 raise `memory=` in %UserProfile%\\.wslconfig")


def check_health():
    path = os.path.join(state_dir(), "health")
    try:
        with open(path) as f:
            lines = [ln.strip() for ln in f if ln.strip()]
    except OSError:
        lines = []
    if not lines:
        return check("box health", PASS, "no problems reported at start")
    return check("box health", WARN, "; ".join(lines), "see %s/serve.log, then `swarmbox restart` on the host" % state_dir())


def recent_restarts(path, name, now=None):
    """(restarts of NAME in the last hour, the last error its newest marker names or ""), from the supervisor's markers in the log."""
    now = time.time() if now is None else now
    try:
        with open(path, "rb") as f:
            f.seek(0, os.SEEK_END)
            f.seek(max(0, f.tell() - LOG_TAIL))
            text = f.read().decode("utf-8", "replace")
    except OSError:
        return 0, ""
    count, last = 0, ""
    for line in text.splitlines():
        m = MARK_RE.match(line)
        if not m or m.group(2) != name:
            continue
        try:
            when = time.mktime(time.strptime(m.group(1), "%Y-%m-%dT%H:%M:%S"))   # local time, as the supervisor writes it
        except ValueError:
            continue
        if 0 <= now - when < 3600:
            count += 1
            last = m.group(3) or last
    return count, last


def restart_warning(name, log, what, now=""):
    """A warning when the supervisor restarted NAME RESTARTS_WARN times or more in the last hour, else None. NOW: how it is now."""
    path = os.path.join(state_dir(), log)
    count, last = recent_restarts(path, name)
    if count < RESTARTS_WARN:
        return None
    return check(what, WARN, "%srestarted %d times in the last hour%s" % (now + ", but " if now else "", count,
                                                                           "; last error: %s" % last if last else ""),
                 "`tail -n 50 %s` shows why it exits" % path)


def check_web():
    if os.environ.get("SWARMBOX_WEB", "1") == "0":
        return check("web studio", PASS, "off (WEB=0)")
    return restart_warning("web", "web-terminal.log", "web studio") or check("web studio", PASS, "no restarts in the last hour")


def check_gateway():
    if os.environ.get("SWARMBOX_WEB", "1") == "0":
        return check("gateway", PASS, "off (WEB=0)")
    port = web_port()
    if not listening(port):
        return check("gateway", FAIL, "nothing listens on port %d" % port, "`swarmbox restart` on the host")
    now = "listening on port %d" % port
    return restart_warning("gateway", "gateway.log", "gateway", now) or check("gateway", PASS, now)


def check_bus():
    return restart_warning("bus", "bus.log", "bus") or check("bus", PASS, "no restarts in the last hour")


def check_addons():
    rc, out, err = run(["swarmbox-addon", "doctor"])
    table = parse_addon_table(out)
    if not table:
        return check("addons", WARN, "`swarmbox addon check` gave no report (exit %d)" % rc, "run `swarmbox addon check` to see why")
    bad = {n: s for n, s in table.items() if s[0] not in ("ok", "missing")}
    ok = sorted(n for n, s in table.items() if s[0] == "ok")
    if bad:
        detail = ", ".join("%s: %s" % (n, s[0]) for n, s in sorted(bad.items()))
        return check("addons", WARN, detail, "`swarmbox addon repair`")
    return check("addons", PASS, "%d installed and ok%s" % (len(ok), " (%s)" % ", ".join(ok) if ok else ""))


def check_agents():
    rc, out, err = run(["swarmbox-agents", "list", "--json"])
    try:
        agents = json.loads(out) if rc == 0 else None
    except ValueError:
        agents = None
    if not isinstance(agents, list):
        return check("agents", WARN, "`swarmbox agent list` failed", "run `swarmbox agent list` to see why")
    installed = sorted(a.get("id", "?") for a in agents if isinstance(a, dict) and a.get("installed"))
    rc, out, err = run(["swarmbox-agents", "default"])
    default = out.strip() if rc == 0 else ""
    if not installed:
        declared = sorted({a.get("addon") or a.get("id") for a in agents if isinstance(a, dict)} - {None})
        return check("agents", WARN, "no agent is installed (%d declared)" % len(agents),
                     "`swarmbox addon install NAME`%s" % (" (one of: %s)" % ", ".join(declared) if declared else ""))
    if default and default not in installed:
        return check("agents", WARN, "the default agent '%s' is not installed yet (installed: %s)" % (default, ", ".join(installed)),
                     "it installs on first use, or now: `swarmbox addon install %s`" % default)
    return check("agents", PASS, "installed: %s%s" % (", ".join(installed), "; default: %s" % default if default else ""))


def check_stacks():
    rc, out, err = run(["swarmbox-stack", "doctor", "--json"], timeout=60)
    try:
        data = json.loads(out)
    except ValueError:
        return check("stacks", WARN, "`swarmbox stack check` gave no report (exit %d)" % rc, "run `swarmbox stack check`")
    checks = data.get("checks") or []
    fails = [c for c in checks if c.get("status") == "fail"]
    warns = [c for c in checks if c.get("status") == "warn"]
    for status, group in ((FAIL, fails), (WARN, warns)):
        if group:
            first = group[0]
            more = " (+%d more)" % (len(group) - 1) if len(group) > 1 else ""
            return check("stacks", status, "%s: %s%s" % (first.get("check"), first.get("detail"), more),
                         first.get("fix") or "`swarmbox stack check`")
    return check("stacks", PASS, "ready" if data.get("state") == "ready" else "not set up yet (Nix installs on first use)")


def check_worktrees():
    rc, out, err = run(["swarmbox-worktree", "scan"])
    try:
        data = json.loads(out)
    except ValueError:
        return check("worktrees", WARN, "`swarmbox-worktree scan` failed (exit %d)" % rc, "run `swarmbox-worktree scan`")
    trees, orphans = data.get("worktrees") or [], data.get("orphans") or []
    if orphans:
        return check("worktrees", WARN, "%s git no longer knows: %s" % (plural(len(orphans), "stale folder"), ", ".join(orphans)),
                     "`swarmbox-worktree remove-orphan %s`%s" % (orphans[0], " (one per folder)" if len(orphans) > 1 else ""))
    return check("worktrees", PASS, "%s, no stale folders" % plural(len(trees), "worktree"))


def check_previews():
    try:
        with open(os.path.join(state_dir(), "core", "previews.json")) as f:
            ports = (json.load(f) or {}).get("ports") or {}
    except (OSError, ValueError, AttributeError):
        ports = {}
    ports = sorted(int(p) for p in ports if str(p).isdigit())
    if not ports:
        return check("previews", PASS, "none shared")
    down = [p for p in ports if not listening(p)]
    if down:
        return check("previews", WARN, "%d of %s %s nothing listening: %s" % (len(down), plural(len(ports), "shared port"), "has" if len(down) == 1 else "have",
                                                  ", ".join(map(str, down))),
                     "start the server again, or stop sharing it: `swarmbox preview stop %d`%s" % (
                         down[0], " (one per port; `swarmbox preview stop --down` for all of them)" if len(down) > 1 else ""))
    return check("previews", PASS, "%d shared, all listening" % len(ports))


def check_usage():
    """Whether every agent's usage adapter still reads its transcripts (swarmbox-usage --check, from the ledger's last read: the Web
    Studio reads every hour), so a newer agent that changed its format does not leave the Usage panel short without a word."""
    rc, out, err = run(["swarmbox-usage", "--check", "--no-ingest", "--json"], timeout=60)
    if rc == 127:
        return check("usage", PASS, "this image has no swarmbox-usage")
    try:
        agents = (json.loads(out) or {}).get("agents") or []
    except (ValueError, AttributeError):
        return check("usage", WARN, "`swarmbox-usage --check` gave no report (exit %d)" % rc, "run `swarmbox-usage --check`")
    bad = [a for a in agents if not a.get("ok")]
    if bad:
        return check("usage", WARN, "the usage of %s is not read: %s" % (
            ", ".join(a.get("label") or a.get("agent") for a in bad),
            "; ".join("%s changed this week gave no request" % plural(a.get("recent_sources", 0), "transcript") for a in bad[:1])),
            "a newer version of the agent may have changed its format: update the box, or report it")
    counted = ["%s %d" % (a.get("label") or a.get("agent"), a.get("records", 0)) for a in agents if a.get("records")]
    return check("usage", PASS, "requests in the ledger: %s" % (", ".join(counted) or "none yet"))


CHECKS = (check_podman, check_disk, check_memory, check_health, check_gateway, check_web, check_bus, check_addons, check_agents, check_stacks,
          check_worktrees, check_previews, check_usage)


def run_checks(checks=CHECKS):
    out = []
    for fn in checks:
        try:
            out.append(fn())
        except Exception as e:  # one broken check must not hide the others
            out.append(check(fn.__name__.replace("check_", ""), WARN, "the check itself failed: %s" % e, "report it"))
    return out


# ---------------------------------------------------------------- the report

COLORS = {PASS: "32", WARN: "33", FAIL: "31"}


def render(results, color=False, title="box"):
    def paint(s, status):
        return "\033[%sm%s\033[0m" % (COLORS[status], s) if color else s

    lines = ["SwarmBox doctor: %s" % title]
    width = max([len(r["check"]) for r in results] + [10])
    for r in results:
        tag = paint(r["status"].upper().ljust(4), r["status"])
        lines.append("  %s  %s  %s" % (tag, r["check"].ljust(width), r["detail"]))
        if r["fix"]:
            lines.append("        %s  fix: %s" % (" " * width, r["fix"]))
    n = {s: sum(1 for r in results if r["status"] == s) for s in (PASS, WARN, FAIL)}
    lines.append("%d pass, %d warn, %d fail" % (n[PASS], n[WARN], n[FAIL]))
    return "\n".join(lines) + "\n"


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if any(a in ("-h", "--help", "help") for a in argv):
        sys.stdout.write(__doc__.split("\nTest hooks:")[0].rstrip() + "\n")
        return 0
    unknown = [a for a in argv if a not in ("--json", "--no-color")]
    if unknown:
        sys.stderr.write("usage: swarmbox-doctor [--json] [--no-color]\n")
        return 2
    results = run_checks()
    failed = any(r["status"] == FAIL for r in results)
    if "--json" in argv:
        print(json.dumps({"ok": not failed, "checks": results}, indent=2))
    else:
        color = "--no-color" not in argv and sys.stdout.isatty() and not os.environ.get("NO_COLOR")
        sys.stdout.write(render(results, color=color))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
