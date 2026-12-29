#!/usr/bin/env python3
"""Image smoke test.

Builds (or reuses) the image and checks it in throwaway containers: `serve` reaches readiness, `box:/tmp/swarmbox` is empty
after a stop and a start, the herdr Web Studio is served, `swarmbox-addon validate` passes on the shipped manifests, the claude shim,
index and addon-ports are there, `attach` runs a command with its exit code and herdr-core has a terminal, the image holds no agent,
the `swarmbox` script installs from the image (twice) and its up, reset and stop work against a real throwaway box, and (full mode
only) the nested Podman of docs/nested-podman.md: a nested container that publishes a port reached from the box, the engine settings,
`podman -c <box> ps` through the host socket, a `PORTS` publish reached in two hops, container-to-container networking, and the
`<box>-containers` volume keeping a nested image across `swarmbox reset`.

Two modes:
  reduced (default once opted in)  for the development box, which is itself a container: the throwaway box starts with the
      test-only switch SWARMBOX_TEST_NO_NESTED=1, so there is no nested Podman and `serve` is ready with warnings. Every
      result is tagged [reduced: development box, no nested Podman in the box] and is never the full result.
  full (SWARMBOX_SMOKE_FULL=1)     for CI or the owner's host: the box gets the nested-Podman flags, readiness must be
      `ok`, and the nested steps run. Results are tagged [full].
  SWARMBOX_TEST_SUBID_FIX=1 with the full mode is for the development box (the throwaway box is then the third level, as in
      tests/slow/test_nested_fuse_real.py): the boxes this file starts itself lower /etc/subuid and /etc/subgid inside first (the
      level above has fewer than 64535 sub-IDs left), and the boxes of the `swarmbox` script keep SWARMBOX_TEST_NO_NESTED=1, because
      a container in the host UTS namespace refuses the box's --hostname. So there `podman -c` and the two-hop publish run on a box
      this file starts with the flags the script gives (`-p 127.0.0.1:P:P` is what `PORTS P` becomes), and the reset step runs
      the script's own up and reset. Results are tagged [full, development box].

Opt-in: nothing runs unless SWARMBOX_IMAGE_BUILD=1 or SWARMBOX_SMOKE_FULL=1 is set; every step is then skipped with that reason.
SWARMBOX_SMOKE_ONLY=id,id runs only those steps (a development convenience).
SWARMBOX_IMAGE_TAG=<swarmbox-test-...> reuses an image (and does not remove it); otherwise dev/dev-build.sh builds one,
removed at the end. Containers, volumes, nested containers, nested networks and nested images are swarmbox-test-<...>, removed by
exact name (a nested one goes with its box and volume); workspaces are mktemp directories. Only the two-hop step publishes a port, on
127.0.0.1. The full mode pulls NESTED_IMAGE in the box (network).

It is a unittest file: every step is a test, so tests/slow/test_smoke_image.py is how the runner collects it (`sh tests/run.sh slow`;
the full run takes longer than the runner's 900 s default, so give `--timeout`). Besides unittest's own lines it prints one line per
step, "STEP <id> PASS|FAIL|SKIP <title> <tag or reason>", which the CI jobs grep for SKIP. Exit 1 when a step failed.

Run: SWARMBOX_IMAGE_BUILD=1 python3 tests/slow/smoke_image.py            (reduced)
     SWARMBOX_SMOKE_FULL=1 python3 tests/slow/smoke_image.py             (full: CI or the owner's host)
     SWARMBOX_SMOKE_FULL=1 SWARMBOX_TEST_SUBID_FIX=1 SWARMBOX_IMAGE_TAG=swarmbox-test-img-x python3 tests/slow/smoke_image.py
                                                                         (full, in the development box)
     python3 tests/slow/smoke_image.py --list
"""
import json
import os
import random
import shutil
import socket
import string
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "support"))
from waiting import wait_until  # noqa: E402
import contract  # noqa: E402
ROOT = os.path.dirname(os.path.dirname(HERE))

PREFIX = "swarmbox-test-"
REDUCED_TAG = "[reduced: development box, no nested Podman in the box]"
FULL_TAG = "[full]"
DEV_BOX_TAG = "[full, development box]"
NESTED_IMAGE = "docker.io/library/busybox:1.36"  # pulled by the nested Podman in full mode: sh, httpd and wget in a few MB
FULL = os.environ.get("SWARMBOX_SMOKE_FULL") == "1"
ENABLED = FULL or os.environ.get("SWARMBOX_IMAGE_BUILD") == "1"
DEV_BOX = FULL and os.environ.get("SWARMBOX_TEST_SUBID_FIX") == "1"
# the development box's second level has fewer than 64535 sub-IDs: newuidmap fails in the box unless they are lowered inside it
SUBIDS = "echo agent:1001:60000 > /etc/subuid; echo agent:1001:60000 > /etc/subgid"
SUBID_FIX = "sudo sh -c '%s'" % SUBIDS


def rnd():
    return "".join(random.choice(string.ascii_lowercase + string.digits) for _ in range(6))


def exact_name(name):
    """Every container, volume and image this file creates or removes must start with swarmbox-test-."""
    assert name.startswith(PREFIX) and len(name) > len(PREFIX), "refusing a name without the %s prefix: %r" % (PREFIX, name)
    return name


def podman(*args, timeout=180, **kw):
    return subprocess.run(["podman"] + list(args), capture_output=True, text=True, timeout=timeout, **kw)


def rm_exact(name):
    return podman(*["rm", "-f", "-t", "0", exact_name(name)])


def rmi_exact(name):
    return podman(*["rmi", exact_name(name)])


def vol_rm_exact(name):
    return podman(*["volume", "rm", exact_name(name)])


def wait_for(fn, seconds=60, step=0.3):
    return wait_until(fn, seconds, step)


class Step:
    def __init__(self, id, title, needs_full, fn):
        self.id, self.title, self.needs_full, self.fn = id, title, needs_full, fn


class Ctx:
    """The image, the full/reduced mode and everything created (so the cleanup removes it by exact name)."""

    def __init__(self, tag, full):
        self.tag, self.full = tag, full
        self.containers, self.volumes, self.dirs = [], [], []
        self.workspaces = {}   # box name -> its workspace folder (the host socket lives there)
        # the web server listens on a random high port of the throwaway box's OWN network namespace (loopback only, nothing published)
        self.port = random.randrange(20000, 40000)

    def box(self, *extra_env, init=False, ws=None, publish=None):
        """A throwaway box. ws: the workspace (default a new mktemp folder); publish: a port P published as `PORTS P` does
        (`-p 127.0.0.1:P:P`)."""
        name = exact_name("swarmbox-test-smoke-" + rnd())
        if ws is None:
            ws = tempfile.mkdtemp(prefix="smoke-ws-")
            self.dirs.append(ws)
        self.workspaces[name] = ws
        args = ["run", "-d", "--name", name, "--userns=keep-id:uid=1000,gid=1000", "-v", ws + ":/home/agent",
                "--tmpfs", "/tmp/swarmbox", "-e", "SWARMBOX_TEST_WEB_PORT=%d" % self.port, "-e", "SWARMBOX_TEST_WEB_IFACE=lo"]
        if self.full:
            vol = exact_name(name + "-containers")
            self.volumes.append(vol)
            # the mount point is made as the user, as `swarmbox up` does: one Podman makes is not the box's to write in, and serve
            # stops with "cannot create the SwarmBox folders"
            os.makedirs(os.path.join(ws, ".local", "share", "containers"), exist_ok=True)
            args += ["--pids-limit=16384", "--device", "/dev/net/tun", "--security-opt", "unmask=/proc/*",
                     "-v", vol + ":/home/agent/.local/share/containers"]
        else:
            args += ["-e", "SWARMBOX_TEST_NO_NESTED=1"]
        if publish:
            args += ["-p", "127.0.0.1:%d:%d" % (publish, publish)]
        for e in extra_env:
            args += ["-e", e]
        if init:
            args.append("--init")
        self.containers.append(name)
        if DEV_BOX:
            r = podman(*args, "--entrypoint", "bash", self.tag, "-c", SUBID_FIX + "; exec swarmbox-entrypoint serve")
        else:
            r = podman(*args, self.tag)
        assert r.returncode == 0, "podman run failed: " + r.stderr
        return name

    def sh(self, name, cmd):
        return podman("exec", name, "sh", "-c", cmd).stdout.strip()

    def ready(self, name, seconds=90):
        return wait_for(lambda: self.sh(name, "cat /tmp/swarmbox/ready 2>/dev/null"), seconds)

    def http(self, name, code=False):
        flags = "-o /dev/null -w '%{http_code}'" if code else ""
        return self.sh(name, "curl -s %s http://127.0.0.1:%d/" % (flags, self.port))

    def state(self, name):
        return podman("inspect", "--format", "{{.State.Status}} {{.State.ExitCode}}", name).stdout.strip()

    def logs(self, name):
        r = podman("logs", "--tail", "30", name)
        return r.stdout + r.stderr

    def cleanup(self):
        for n in self.containers:
            rm_exact(n)
        for v in self.volumes:
            vol_rm_exact(v)
        for d in self.dirs:
            shutil.rmtree(d, ignore_errors=True)
            if os.path.exists(d):   # a failed creation can leave folders that Podman made with other owners
                subprocess.run(["podman", "unshare", "rm", "-rf", d], capture_output=True)
        self.containers, self.volumes, self.dirs = [], [], []
        self.workspaces = {}

    def expected_marker_ok(self, marker):
        if self.full:
            assert marker == "ok", "readiness marker is %r, expected ok\n%s" % (marker, "")
        else:
            assert marker.startswith("warnings="), "readiness marker is %r, expected warnings=<n> (no nested Podman)" % marker


# ---------------------------------------------------------------- steps

def step_ready(ctx):
    name = ctx.box()
    marker = ctx.ready(name)
    assert marker, "no readiness marker\n" + ctx.logs(name)
    ctx.expected_marker_ok(marker)
    cmd = ctx.sh(name, "tr '\\0' ' ' < /proc/1/cmdline")
    assert "swarmbox-entrypoint" in cmd and "serve" in cmd, "PID 1 is %r" % cmd
    assert podman("exec", name, "hc", "server", "status", "--json").returncode == 0, "herdr-core is not answering"
    assert ctx.sh(name, "id -un; id -u").split() == ["agent", "1000"], "user is not agent 1000"
    assert wait_for(lambda: ctx.http(name, code=True) == "200", 30), \
        "the web server does not answer inside the box"   # the box's own network namespace, not this one


def step_tmpfs_restart(ctx):
    name = ctx.box()
    marker = ctx.ready(name)
    assert marker, "no readiness marker\n" + ctx.logs(name)
    ctx.sh(name, "echo x > /tmp/swarmbox/stale; echo y > /home/agent/keep.txt")
    t0 = time.time()
    r = podman("stop", "-t", "10", name, timeout=60)
    took = time.time() - t0
    assert r.returncode == 0, r.stderr
    assert took < 3.0, "podman stop -t 10 took %.2f s" % took
    assert ctx.state(name) == "exited 143", "state after stop: " + ctx.state(name)
    assert podman("start", name).returncode == 0
    assert ctx.ready(name), "no readiness marker after start\n" + ctx.logs(name)
    assert ctx.sh(name, "test -e /tmp/swarmbox/stale && echo STALE || echo gone") == "gone", "tmpfs was not emptied"
    assert ctx.sh(name, "cat /home/agent/keep.txt") == "y", "the workspace file did not survive"
    log = ctx.sh(name, "cat /home/agent/.local/state/swarmbox/serve.log")
    assert "received SIGTERM" in log, "serve.log has no SIGTERM line"


def step_page_built(ctx):
    """The image ships the Web Studio and the box serves it (no ttyd page any more)."""
    r = podman("run", "--rm", "--entrypoint", "sh", ctx.tag, "-c",
               "test -x /usr/local/share/swarmbox/herdr-web/server.mjs && test -s /usr/local/share/swarmbox/herdr-web/public/index.html && "
               "! command -v tmux && ! command -v ttyd && echo ok")
    assert r.stdout.strip().endswith("ok"), "the Web Studio is missing or tmux/ttyd are in the image: " + r.stdout + r.stderr
    name = ctx.box()
    assert ctx.ready(name), ctx.logs(name)
    assert wait_for(lambda: ctx.http(name, code=True) == "200", 30)
    assert "<title>SwarmBox</title>" in ctx.http(name), "the served page is not the Web Studio"


# The nine addons of the repository and the commands they provide (the order of the index is the sort of `link`).
ADDON_COMMANDS = {"claude": ["claude"], "antigravity": ["agy"], "opencode": ["opencode"],
                 "voice": ["swarmbox-voice"], "sysop": ["swarmbox-sysop"], "codex": ["codex"],
                 "local-models": ["swarmbox-models"], "grok": ["grok"], "copilot": ["copilot"], "t3": ["t3"]}
ALL_COMMANDS = [c for cmds in ADDON_COMMANDS.values() for c in cmds]


def step_addon_validate(ctx):
    r = podman("run", "--rm", "--entrypoint", "swarmbox-entrypoint", ctx.tag, "addon", "validate")
    out = r.stdout + r.stderr
    assert r.returncode == 0, "addon validate exited %d: %s" % (r.returncode, out)
    # its summary: "swarmbox-addon validate: <n> manifests checked, <k> with errors" (a stale "manifest(s)" here failed every run)
    assert "validate: %d manifests checked, 0 with errors" % len(ADDON_COMMANDS) in out, \
        "validate did not check all %d manifests without errors (the real validate): %s" % (len(ADDON_COMMANDS), out)


def step_box_commands(ctx):
    """The bus, the tabs and the stacks are commands of the box itself, not addons: executable files in the image that answer --help."""
    r = podman("run", "--rm", "--entrypoint", "bash", ctx.tag, "-c",
               "for c in swarmbox-bus swarmbox-tabs swarmbox-stack; do test -x /usr/local/bin/$c && echo \"EXEC:$c\"; /usr/local/bin/$c --help >/dev/null 2>&1 && echo \"HELP:$c\"; done; true")
    lines = r.stdout.split()
    for c in ("swarmbox-bus", "swarmbox-tabs", "swarmbox-stack"):
        assert "EXEC:" + c in lines, "/usr/local/bin/%s is missing or not executable in the image: %s %s" % (c, r.stdout, r.stderr)
        assert "HELP:" + c in lines, "%s --help does not work in the image: %s %s" % (c, r.stdout, r.stderr)


def step_addon_shim(ctx):
    """Every command of the seven addons is a shim (a link to swarmbox-shim) found on PATH, and nothing is installed."""
    r = podman("run", "--rm", "--entrypoint", "bash", ctx.tag, "-c",
               "test -x /usr/local/bin/swarmbox-shim && echo SHIM-EXEC; SWARMBOX_CMD=1 . /etc/swarmbox/bashrc.sh; "
               "for c in %s; do echo \"$c|$(readlink /usr/local/lib/swarmbox/shims/$c)|$(type -P $c)\"; done; "
               "ls -d ~/.local/share/swarmbox/addons/claude 2>&1; ls -A /opt/swarmbox/addons 2>&1 | wc -l; true" % " ".join(ALL_COMMANDS))
    lines = r.stdout.splitlines()
    assert lines[:1] == ["SHIM-EXEC"], "swarmbox-shim is not executable: " + r.stdout + r.stderr
    for c, line in zip(ALL_COMMANDS, lines[1:]):
        assert line == "%s|/usr/local/bin/swarmbox-shim|/usr/local/lib/swarmbox/shims/%s" % (c, c), "the shim of %s is wrong: %s" % (c, line)
    assert len(lines) == len(ALL_COMMANDS) + 3, "unexpected output: " + r.stdout
    assert "No such file" in lines[-2], "a claude addon directory exists before any call: " + r.stdout
    assert lines[-1].strip() == "0", "/opt/swarmbox/addons is not empty in a default build (WITH_ADDONS is empty): " + r.stdout


def step_addon_index_ports(ctx):
    r = podman("run", "--rm", "--entrypoint", "sh", ctx.tag, "-c",
               "cat /usr/local/lib/swarmbox/index; echo ---; cat /usr/local/share/swarmbox/host/addon-ports; echo ---; "
               "ls -l /usr/local/share/swarmbox/host/addon-ports")
    index, ports, listing = r.stdout.split("---\n")
    rows = [tuple(l.split()[:2]) for l in index.splitlines() if l.strip()]
    for addon, cmds in ADDON_COMMANDS.items():
        for c in cmds:
            assert (c, addon) in rows, "the index lacks the line '%s %s': %s %s" % (c, addon, r.stdout, r.stderr)
    assert sorted(c for c, _ in rows) == sorted(ALL_COMMANDS), "the index lists other commands: " + index
    assert "addon-ports" in listing, "addon-ports is missing: " + r.stdout + r.stderr
    assert ports.strip() == "", "addon-ports is not empty (no shipped addon declares PORTS): %r" % ports


def step_mcp_generated(ctx):
    """serve step 7 writes the box's mcp-servers.json from the registry: chrome-devtools runs the installed program (through swarmbox-mcp-lazy), never npx."""
    r = podman("run", "--rm", "--entrypoint", "bash", ctx.tag, "-c",
               "export HOME=$(mktemp -d); test -x \"$(command -v swarmbox-mcp-lazy)\" && swarmbox-mcp generate && cat \"$HOME/.local/share/swarmbox/mcp-servers.json\"")
    assert r.returncode == 0, "swarmbox-mcp exited %d: %s" % (r.returncode, r.stdout + r.stderr)
    import json
    doc = json.loads(r.stdout)
    servers = doc.get("mcpServers", doc)
    assert "chrome-devtools" in servers, "mcp-servers.json lacks chrome-devtools: " + r.stdout
    assert "npx" not in r.stdout, "mcp-servers.json runs npx: " + r.stdout
    cdp = servers["chrome-devtools"]
    # "lazy": true: the proxy runs the installed program at its first tool call; the browser is shared by default (docs/browser.md),
    # so that program runs through `swarmbox-browser mcp`, attached to the box's one Chromium
    assert (cdp["command"], cdp["args"][:4]) == ("swarmbox-mcp-lazy", ["swarmbox-browser", "mcp", "--", "chrome-devtools-mcp"]), \
        "unexpected command: " + r.stdout


def step_attach_session(ctx):
    name = ctx.box("SWARMBOX_WEB=0")
    assert ctx.ready(name), ctx.logs(name)
    assert podman("exec", name, "swarmbox-entrypoint", "attach", "false").returncode == 1
    assert podman("exec", name, "swarmbox-entrypoint", "attach", "true").returncode == 0
    # step 9 of serve opened the first terminal of herdr-core
    assert '"live"' in ctx.sh(name, "hc ls --json"), "herdr-core has no live terminal: " + ctx.sh(name, "hc ls --json")


def step_no_agent(ctx):
    """A default build holds no addon (bash, because dash has no `type -P`; the step used sh and found nothing at first): every command resolves to its shim and /opt/swarmbox/addons is empty."""
    r = podman("run", "--rm", "--entrypoint", "bash", ctx.tag, "-c",
               "for c in claude opencode agy codex grok copilot swarmbox-voice swarmbox-sysop swarmbox-models; do p=$(type -P $c) && echo \"FOUND:$c:$p\"; done; "
               "ls -A /opt/swarmbox/addons | wc -l; true")
    found = [l for l in r.stdout.splitlines() if l.startswith("FOUND:")]
    # the shims are on PATH (a link to swarmbox-shim each); none is a program
    bad = [l for l in found if not l.split(":", 2)[2] == "/usr/local/lib/swarmbox/shims/" + l.split(":")[1]]
    assert not bad, "the neutral image holds a program it should not: " + r.stdout
    assert len(found) == len(ALL_COMMANDS), "a shim is missing: " + r.stdout
    assert r.stdout.splitlines()[-1].strip() == "0", "/opt/swarmbox/addons is not empty: " + r.stdout


def nested_server(ctx, box, name, body, *run_args):
    """Start a nested busybox httpd (port 8080) named `name` that answers `body`; it goes with the box and its volume."""
    r = podman("exec", box, "podman", "run", "-d", "--name", exact_name(name), *run_args, NESTED_IMAGE, "sh", "-c",
               "echo %s > /tmp/index.html; exec httpd -f -p 8080 -h /tmp" % body, timeout=600)
    assert r.returncode == 0, "the nested server %s did not start: %s" % (name, r.stdout + r.stderr)


def step_power(ctx):
    """swarmbox power on a real box (docs/power.md): a settled box is quiet (the read a terminal gets as it starts is not a person, and
    its CPU is its own processes', not a host's cgroup), may sleep after the grace, and the handshake marks and unmarks it; typing into a
    tab, a hold and a busy CPU each keep it awake; a wake is typed into its tab by the gateway. Every answer is the power-v1 contract's."""
    name = ctx.box()
    assert ctx.ready(name), "no readiness marker\n" + ctx.logs(name)

    def power(*args):
        r = podman("exec", "-e", "SWARMBOX_POWER_EXPLAIN=1", "-e", "SWARMBOX_POWER_GRACE_S=3", name,
                   "swarmbox-entrypoint", "power", *args, "--json")
        assert r.returncode == 0, "power %s failed: %s %s" % (" ".join(args), r.stdout, r.stderr)
        answer = json.loads(r.stdout)
        schema = {"state": "state", "prepare": "prepare"}.get(args[0], "ack")
        assert contract.errors(schema, answer, "power-v1") == [], "%s: %s" % (args[0], contract.errors(schema, answer, "power-v1"))
        return answer

    quiet = wait_for(lambda: power("state")["blockers"] == [], 90, 2)
    assert quiet, "a settled box is not quiet: %s\n%s" % (power("state"), ctx.sh(name, "swarmbox-entrypoint power"))
    assert wait_for(lambda: power("state")["suspendable"], 30, 1), "a quiet box never became suspendable"
    assert power("prepare")["verdict"] == "go"
    assert ctx.sh(name, "test -e /tmp/swarmbox/power/suspending.json && echo marked") == "marked"
    power("resumed")
    assert ctx.sh(name, "test -e /tmp/swarmbox/power/suspending.json || echo unmarked") == "unmarked"
    assert power("state")["suspendable"] is False, "resumed did not start the grace over"

    tab = json.loads(podman("exec", name, "swarmbox-entrypoint", "tabs", "list").stdout)[0]["tab"]
    assert podman("exec", name, "swarmbox-entrypoint", "tabs", "send", tab, "--run", "true").returncode == 0
    assert wait_for(lambda: "human" in power("state")["blockers"], 15, 1), "typing into a tab is not a person"

    assert podman("exec", name, "swarmbox-entrypoint", "power", "hold", "10m", "smoke").returncode == 0
    assert "hold" in power("state")["blockers"]
    podman("exec", name, "swarmbox-entrypoint", "power", "release", "--all")

    r = podman("exec", name, "swarmbox-entrypoint", "power", "wake", "--in", "3s", "--tab", tab, "echo", "WAKE-DELIVERED")
    assert r.returncode == 0, "wake failed: %s %s" % (r.stdout, r.stderr)
    assert wait_for(lambda: "WAKE-DELIVERED\n" in podman("exec", name, "swarmbox-entrypoint", "tabs", "screen", tab).stdout.replace("\\n", "\n")
                    .split("echo WAKE-DELIVERED", 1)[-1], 40, 2), "the gateway did not type the wake into its tab"

    podman("exec", "-d", name, "sh", "-c", "timeout 30 sh -c 'while :; do :; done'")
    power("state")
    time.sleep(6)
    assert "job" in power("state")["blockers"], "a busy CPU does not keep the box awake"


def step_nested_podman(ctx):
    """A nested container publishes a port (`-p`, as docs/nested-podman.md shows) and the box reaches it on 127.0.0.1."""
    name = ctx.box()
    assert ctx.ready(name) == "ok", ctx.logs(name)
    port = random.randrange(20000, 40000)   # in the box's own network namespace, which holds nothing else
    nested_server(ctx, name, "swarmbox-test-nested-web", "nested-ok", "-p", "%d:8080" % port)
    got = wait_for(lambda: ctx.sh(name, "curl -s http://127.0.0.1:%d/" % port) == "nested-ok", 30)
    assert got, "the box does not reach the nested container's published port %d: %r" % (port, ctx.sh(name, "curl -sS http://127.0.0.1:%d/ 2>&1" % port))


def step_nested_cgroup(ctx):
    """The image's settings (cgroupfs, file logger) are the engine's; asked for the systemd manager, the nested Podman falls back to
    cgroupfs (the box has no systemd user session) and still runs the container."""
    name = ctx.box()
    assert ctx.ready(name) == "ok", ctx.logs(name)
    own = podman("exec", name, "podman", "info", "--format", "{{.Host.CgroupManager}} {{.Host.EventLogger}}")
    assert own.stdout.split() == ["cgroupfs", "file"], "the image's engine settings are %r" % own.stdout
    alt = podman("exec", name, "podman", "--cgroup-manager=systemd", "run", "--rm", NESTED_IMAGE, "echo", "systemd-ok", timeout=600)
    assert alt.returncode == 0 and alt.stdout.strip() == "systemd-ok", \
        "the systemd manager exited %d: %s" % (alt.returncode, (alt.stdout + alt.stderr)[-600:])
    assert "Falling back to --cgroup-manager=cgroupfs" in alt.stderr, "no fallback to cgroupfs was reported: " + alt.stderr[-600:]


def step_nested_network(ctx):
    """Container-to-container: a network made in the box, and one nested container reaches another by its name."""
    name = ctx.box()
    assert ctx.ready(name) == "ok", ctx.logs(name)
    net = exact_name("swarmbox-test-net")
    r = podman("exec", name, "podman", "network", "create", net)
    assert r.returncode == 0, "podman network create failed: " + r.stderr
    nested_server(ctx, name, "swarmbox-test-c2c-web", "c2c-ok", "--network", net)
    r = podman("exec", name, "podman", "run", "--rm", "--network", net, NESTED_IMAGE, "wget", "-qO-", "-T", "5",
               "http://swarmbox-test-c2c-web:8080/", timeout=600)
    assert r.returncode == 0 and r.stdout.strip() == "c2c-ok", \
        "a nested container does not reach another by name (exit %d): %s" % (r.returncode, (r.stdout + r.stderr)[-600:])


def full_box(ctx, hs, publish=None):
    """The box of a host side, with the nested Podman, and the host's Podman connection registered for it: `swarmbox up` (with PORTS
    when publish is given). In the development box (see DEV_BOX) the script cannot make that box, so this file starts it on the same
    workspace with the script's flags and runs the script's `connection` step, which registers the same connection."""
    if not DEV_BOX:
        r = hs.run("up", **({"SWARMBOX_PORTS": str(publish)} if publish else {}))
        assert r.returncode == 0, "up exited %d: %s" % (r.returncode, r.stderr[-800:])
        assert ctx.sh(hs.name, "cat /tmp/swarmbox/ready") == "ok", ctx.logs(hs.name)
        return hs.name
    name = ctx.box(ws=hs.ws, publish=publish)
    assert ctx.ready(name) == "ok", ctx.logs(name)
    r = hs.run("connection")
    assert r.returncode == 0, "the connection step exited %d: %s" % (r.returncode, r.stderr[-800:])
    return name


def step_host_connection(ctx):
    """`podman -c <box> ps` on the host lists a container that runs in the box, through the socket the box serves."""
    hs = HostSide(ctx)
    box = full_box(ctx, hs)
    nested_server(ctx, box, "swarmbox-test-ps", "ps-ok")
    names = lambda: hs_podman(hs, "-c", hs.name, "ps", "--format", "{{.Names}}")
    assert wait_for(lambda: "swarmbox-test-ps" in names().stdout.split(), 30), \
        "podman -c %s ps does not list the nested container: %s" % (hs.name, (names().stdout + names().stderr)[-600:])


def hs_podman(hs, *args):
    return subprocess.run(["podman", *args], env=hs.env(), capture_output=True, text=True, timeout=120)


def step_two_hop_publish(ctx):
    """A `PORTS` publish reached in two hops: the host's 127.0.0.1:P is the box's P, which a nested container publishes."""
    hs = HostSide(ctx)
    port = free_port()
    box = full_box(ctx, hs, publish=port)
    nested_server(ctx, box, "swarmbox-test-hop-web", "two-hop-ok", "-p", "%d:8080" % port)

    def get():
        try:
            with urllib.request.urlopen("http://127.0.0.1:%d/" % port, timeout=5) as resp:
                return resp.read().decode().strip()
        except OSError as e:
            return "error: %s" % e
    assert wait_for(lambda: get() == "two-hop-ok", 30), "the host does not reach the nested container on 127.0.0.1:%d: %s" % (port, get())


def step_reset_keeps_nested(ctx):
    """`swarmbox reset` replaces the box and keeps the <box>-containers volume: a nested image made before is still there after."""
    hs = HostSide(ctx)
    keep = "localhost/" + exact_name("swarmbox-test-keep")

    def in_box(cmd, timeout=600):
        if DEV_BOX:   # the sub-IDs of the development box (SUBID_FIX), as root: sudo's setgroups() fails in the script's box here; the new
            #           box after reset has the image's /etc again
            fix = podman("exec", "-u", "root", hs.name, "sh", "-c", SUBIDS)
            assert fix.returncode == 0, "the sub-ID fix failed: " + fix.stderr
            cmd = "podman system migrate && " + cmd
        return podman("exec", hs.name, "sh", "-c", cmd, timeout=timeout)
    r = hs.run("up")
    assert r.returncode == 0, "up exited %d: %s" % (r.returncode, r.stderr[-800:])
    r = in_box("podman pull -q %s && podman tag %s %s" % (NESTED_IMAGE, NESTED_IMAGE, keep))
    assert r.returncode == 0, "the nested image could not be made: " + (r.stdout + r.stderr)[-600:]
    cid = hs.cid()
    r = hs.run("reset")
    assert r.returncode == 0, "reset exited %d: %s" % (r.returncode, r.stderr[-800:])
    assert hs.cid() and hs.cid() != cid, "reset did not replace the box"
    r = in_box("podman image exists %s" % keep, timeout=120)
    assert r.returncode == 0, "the nested image %s is gone after reset: %s" % (keep, (r.stdout + r.stderr)[-600:])


def free_port():
    """A random high port that is free on 127.0.0.1 now (never a well-known one)."""
    for _ in range(100):
        port = random.randrange(20000, 40000)
        s = socket.socket()
        try:
            s.bind(("127.0.0.1", port))
        except OSError:
            continue
        finally:
            s.close()
        return port
    raise AssertionError("no free port found")


class HostSide:
    """The `swarmbox` script, installed from the image by its own installer, run against the real Podman for one throwaway box.

    Everything is in a mktemp folder: the script (SWARMBOX_BIN_DIR) and its support files (SWARMBOX_TEST_SUPPORT_DIR), HOME (so the
    config, the state folder and the lock are there, never the real ones), the workspace, and a `podman` wrapper that only records
    the arguments of each call and then runs the real Podman (so the number of calls of a command is measured, not assumed)."""

    def __init__(self, ctx, name=None, port=None):
        self.ctx = ctx
        self.root = tempfile.mkdtemp(prefix="smoke-up-")
        ctx.dirs.append(self.root)
        self.home = os.path.join(self.root, "home")
        self.ws = os.path.join(self.root, "ws")
        os.makedirs(self.home)
        os.makedirs(self.ws)
        self.bindir = os.path.join(self.root, "bin")
        os.makedirs(self.bindir)
        self.log = os.path.join(self.root, "podman-calls.log")
        open(self.log, "w").close()
        real = shutil.which("podman")
        with open(os.path.join(self.bindir, "podman"), "w") as f:
            f.write("#!/bin/sh\nprintf '%%s\\n' \"$*\" >> '%s'\nexec '%s' \"$@\"\n" % (self.log, real))
        os.chmod(os.path.join(self.bindir, "podman"), 0o755)
        self.name = exact_name(name or "swarmbox-test-3-" + rnd())
        self.port = port or free_port()
        ctx.containers.append(self.name)
        ctx.volumes.append(exact_name(self.name + "-containers"))
        ctx.volumes.append(exact_name(self.name + "-nix"))   # the stack store every new box gets
        self.helper = os.path.join(self.bindir, "swarmbox")
        r = self.install()
        assert r.returncode == 0, "the installer exited %d: %s" % (r.returncode, r.stderr[-800:])

    def install(self):
        """`podman run --rm IMAGE install --image IMAGE | sh`, the way a user runs it, into this host side's scratch folders.

        With SWARMBOX_NO_START=1: by default `swarmbox setup` (what the installer runs) ends with `up`, and a box started here would hold
        the WEB_PORT and the name the steps create the box on, under their own conditions (a busy port, a foreign container, counted
        calls). The start itself is tested in tests/fast/test_install.py (setup starts the box by default and respects --no-start)."""
        text = subprocess.run([os.path.join(self.bindir, "podman"), "run", "--rm", self.ctx.tag, "install", "--image", self.ctx.tag],
                              env=self.env(), capture_output=True, text=True, timeout=240)
        assert text.returncode == 0 and text.stdout.startswith("#!/bin/sh"), "install printed no installer: %s" % text.stderr[-800:]
        return subprocess.run(["sh"], input=text.stdout, env=self.env(SWARMBOX_NO_START="1"), capture_output=True, text=True,
                              timeout=240)

    def env(self, **extra):
        e = {k: v for k, v in os.environ.items() if not k.startswith(("SWARMBOX_", "XDG_"))}
        e["PATH"] = self.bindir + os.pathsep + e.get("PATH", "")
        # HOME and the XDG state and config folders are scratch ones (the helper's config, lock and state go there), but Podman's
        # own image store stays where it is: a store in a scratch folder would sit on overlayfs inside this box and fail
        e["XDG_DATA_HOME"] = os.environ.get("XDG_DATA_HOME") or os.path.join(os.path.expanduser("~"), ".local", "share")
        # the host connection of `up` is registered in this scratch folder, never in the real Podman configuration
        # CONTAINERS_CONF replaces /etc/containers/containers.conf (the development box's utsns=host lives there), so the scratch file
        # starts as a copy of it
        conf = os.path.join(self.root, "containers.conf")
        system = "/etc/containers/containers.conf"
        if os.path.exists(system) and not os.path.exists(conf):
            shutil.copy(system, conf)
        open(conf, "a").close()
        e["CONTAINERS_CONF"] = conf
        e["XDG_CONFIG_HOME"] = os.path.join(self.home, ".config")
        e["SWARMBOX_BIN_DIR"] = self.bindir
        e["SWARMBOX_TEST_SUPPORT_DIR"] = os.path.join(self.root, "support")
        e.update({"HOME": self.home, "SWARMBOX_NAME": self.name, "SWARMBOX_WORKSPACE": self.ws,
                  "SWARMBOX_WEB_PORT": str(self.port), "SWARMBOX_IMAGE": self.ctx.tag, "SWARMBOX_INIT": "auto"})
        if not self.ctx.full or DEV_BOX:
            # no /dev/net/tun and no unmask flags: a third nesting level cannot honour them; in the development box (DEV_BOX) the
            # --hostname of a full box is refused too (the level above runs in the host UTS namespace)
            e["SWARMBOX_TEST_NO_NESTED"] = "1"
        e.update(extra)
        return e

    def run(self, *args, timeout=240, **extra):
        return subprocess.run([self.helper, *args], env=self.env(**extra), capture_output=True, text=True, timeout=timeout,
                              input="")

    def calls(self):
        with open(self.log) as f:
            return [l.rstrip("\n") for l in f if l.strip()]

    def cid(self, name=None):
        return podman("container", "inspect", "--format", "{{.ID}}", name or self.name).stdout.strip()

    def fmt(self, template, name=None):
        return podman("container", "inspect", "--format", template, name or self.name).stdout.strip()


def step_install_script(ctx):
    """The installer of the image, twice: one executable file, the config, the PATH advice, the warning for an old function block,
    and the installed script answers `version`, `--help` and `config list` without touching a box."""
    hs = HostSide(ctx)   # installed once already
    first = open(hs.helper, "rb").read()
    assert os.stat(hs.helper).st_mode & 0o777 == 0o755, "mode of the installed script"
    names = sorted(os.listdir(hs.bindir))
    assert "swarmbox" in names and set(names) <= {"podman", "swarmbox", "sx"}, names   # sx, the short name, is written unless another sx exists
    with open(os.path.join(hs.home, ".bashrc"), "w") as f:
        f.write("# >>> swarmbox 2.0.0 >>>\nswarmbox() { :; }\n# <<< swarmbox 2.0.0 <<<\n")
    rc_before = open(os.path.join(hs.home, ".bashrc"), "rb").read()
    r = hs.install()
    assert r.returncode == 0, "the second install exited %d: %s" % (r.returncode, r.stderr[-800:])
    assert open(hs.helper, "rb").read() == first, "the second install changed the script"
    assert "old swarmbox shell function is still in:" in r.stderr and ".bashrc" in r.stderr, r.stderr
    assert open(os.path.join(hs.home, ".bashrc"), "rb").read() == rc_before, "an rc file was changed"
    for args, want in ((["version"], None), (["--help"], "usage: swarmbox"), (["config", "list"], "IMAGE=%s\t" % ctx.tag)):
        p = hs.run(*args)
        assert p.returncode == 0, "%s exited %d: %s" % (args, p.returncode, p.stderr[-400:])
        assert (p.stdout.strip() if want is None else want in p.stdout), (args, p.stdout[:200])
    assert not any(c.startswith(("start ", "rm ", "exec ")) for c in hs.calls()), "an install or a help touched a box: %r" % hs.calls()
    assert not any(hs.name in c.split() for c in hs.calls()), "an install without a start or a help looked at the box: %r" % hs.calls()
    assert podman("container", "exists", hs.name).returncode != 0, "a box was created"


def step_up_lifecycle(ctx):
    """The script's up, reset and stop against a real throwaway box."""
    hs = HostSide(ctx)
    marker = os.path.join(hs.ws, "survives-reset")
    # up creates the box and returns after readiness
    r = hs.run("up")
    assert r.returncode == 0, "up exited %d: %s" % (r.returncode, r.stderr[-800:])
    assert r.stdout == "", "up wrote to standard output: %r" % r.stdout
    assert hs.fmt("{{.State.Status}}") == "running", "box is not running"
    assert hs.fmt('{{index .Config.Labels "swarmbox.managed"}}') == "2", "swarmbox.managed label missing"
    ready = ctx.sh(hs.name, "cat /tmp/swarmbox/ready")
    assert ready == "ok" or ready.startswith("warnings="), "marker %r" % ready
    cid1 = hs.cid()
    assert cid1
    with open(marker, "w") as f:
        f.write("x")
    # a second up takes the fast path: the calls are recorded by the wrapper
    before = len(hs.calls())
    t0 = time.time()
    r = hs.run("up")
    fast = time.time() - t0
    assert r.returncode == 0, "second up exited %d: %s" % (r.returncode, r.stderr[-800:])
    made = hs.calls()[before:]
    plain = [c for c in made if not c.startswith("system connection ")]
    assert len(plain) <= 2, "the fast path made %d podman calls before the connection step: %r" % (len(plain), made)
    assert len(made) - len(plain) == 1, "the connection step of a registered box is one `list`: %r" % (made,)
    assert not any(c.startswith(("run ", "start ", "rm ")) for c in made), made
    assert hs.cid() == cid1, "the second up replaced the box"
    t0 = time.time()
    podman("exec", hs.name, "true")
    base = time.time() - t0
    print("UP fast path: %d podman call(s) %r, %.2f s; one `podman exec ... true` takes %.2f s [measured here, reduced: development box]"
          % (len(made), [c.split(" ")[0] + " " + c.split(" ")[1] for c in made], fast, base))
    # url never touches podman
    before = len(hs.calls())
    r = hs.run("url")
    assert r.returncode == 0 and r.stdout.strip() == "http://127.0.0.1:%d" % hs.port, r.stdout
    assert len(hs.calls()) == before, "url called podman"
    # reset replaces the box, keeps the volume and the workspace
    r = hs.run("reset")
    assert r.returncode == 0, "reset exited %d: %s" % (r.returncode, r.stderr[-800:])
    cid2 = hs.cid()
    assert cid2 and cid2 != cid1, "reset did not replace the container"
    for v in ("-containers", "-nix"):
        assert podman("volume", "inspect", hs.name + v).returncode == 0, "the volume %s is gone after reset" % (hs.name + v)
    assert os.path.exists(marker), "the workspace changed"
    assert ctx.sh(hs.name, "cat /tmp/swarmbox/ready"), "reset returned before the marker"
    # stop stops it; the next up starts the same container again and waits for the new marker
    r = hs.run("stop")
    assert r.returncode == 0, "stop exited %d: %s" % (r.returncode, r.stderr[-800:])
    assert hs.fmt("{{.State.Status}}") in ("exited", "stopped"), hs.fmt("{{.State.Status}}")
    r = hs.run("up")
    assert r.returncode == 0, "up after stop exited %d: %s" % (r.returncode, r.stderr[-800:])
    assert hs.fmt("{{.State.Status}}") == "running"
    assert hs.cid() == cid2, "up after stop made a new container"


def step_up_busy_port_and_foreign(ctx):
    """With the real Podman: a creation that fails on a busy port leaves nothing of its own and exits 7; a
    container that already has the box's name (not made by SwarmBox 2.0) is refused with exit 5 and is still there."""
    hs = HostSide(ctx)
    state = os.path.join(hs.home, ".local", "state", "swarmbox")
    # what the installer's setup left there (its `warden on` writes the warden's status.json, even where the warden cannot run)
    # is not the creation's: the step checks that up adds nothing to it
    before = sorted(os.walk(state)) if os.path.isdir(state) else []
    busy = socket.socket()
    busy.bind(("127.0.0.1", hs.port))   # the box's WEB_PORT is taken by the test
    busy.listen(1)
    try:
        r = hs.run("up")
    finally:
        busy.close()
    assert r.returncode == 7, "up with a busy port exited %d: %s" % (r.returncode, r.stderr[-800:])
    assert "could not create the box" in r.stderr and "already in use" in r.stderr, r.stderr[-800:]
    assert podman("container", "exists", hs.name).returncode != 0, "the partly created container was left behind"
    after = sorted(os.walk(state))
    assert after == before or (not before and after == [(state, [], [])]), "state files or the lock were left: %r" % (after,)
    # a foreign container with the box's name
    other = HostSide(ctx)
    c = podman("create", "--name", other.name, ctx.tag)
    assert c.returncode == 0, c.stderr
    r = other.run("up")
    assert r.returncode == 5, "up over a container without the managed label exited %d: %s" % (r.returncode, r.stderr[-800:])
    assert "SwarmBox did not make" in r.stderr, r.stderr[-800:]
    assert podman("container", "exists", other.name).returncode == 0, "the foreign container was removed"
    r = other.run("reset")
    assert r.returncode == 5, "reset exited %d" % r.returncode
    assert podman("container", "exists", other.name).returncode == 0, "reset removed the foreign container"


STEPS = [
    Step("ready", "serve reaches readiness (marker, PID 1, herdr-core, user agent, web server)", False, step_ready),
    Step("tmpfs-restart", "stop is prompt (exit 143), start empties box:/tmp/swarmbox, workspace survives", False, step_tmpfs_restart),
    Step("page-built", "the Web Studio is in the image (no tmux, no ttyd) and the box serves it", False, step_page_built),
    Step("addon-validate", "swarmbox-addon validate passes on the shipped manifests (the real validate)", False, step_addon_validate),
    Step("box-commands", "swarmbox-bus, swarmbox-tabs and swarmbox-stack are executable in the image and answer --help", False, step_box_commands),
    Step("addon-shim", "the shims of all seven addons are links to swarmbox-shim found on PATH; nothing is installed", False, step_addon_shim),
    Step("addon-index-ports", "the index lists the commands of all seven addons and addon-ports is empty", False, step_addon_index_ports),
    Step("mcp-generated", "swarmbox-mcp generates mcp-servers.json with chrome-devtools and no npx", False, step_mcp_generated),
    Step("attach-session", "attach gives the exit code of a command and herdr-core has the first terminal", False, step_attach_session),
    Step("no-agent", "a default build holds no agent, Go, Poetry or voice and /opt/swarmbox/addons is empty", False, step_no_agent),
    Step("install-script", "the image's installer writes one script and the config, twice, warns about an old function, edits no rc file", False, step_install_script),
    Step("up-lifecycle", "the script: up creates, a second up takes the fast path, reset replaces, stop and up again (3.7.2)", False, step_up_lifecycle),
    Step("up-busy-port", "up on a busy port exits 7 and leaves nothing; a foreign container with the name is refused with exit 5", False, step_up_busy_port_and_foreign),
    Step("power", "swarmbox power: a settled box is quiet and may sleep, the handshake, typing, a hold, a wake typed into its tab, a busy CPU", False, step_power),
    Step("nested-podman", "a nested container publishes a port and the box reaches it", True, step_nested_podman),
    Step("nested-cgroup", "the nested engine settings are cgroupfs and file; the systemd manager falls back to cgroupfs", True, step_nested_cgroup),
    Step("nested-network", "container-to-container: a nested network, one container reaches another by its name", True, step_nested_network),
    Step("host-connection", "podman -c <box> ps on the host lists a nested container through the host socket", True, step_host_connection),
    Step("two-hop-publish", "a PORTS publish is reached from the host in two hops", True, step_two_hop_publish),
    Step("reset-keeps-nested", "swarmbox reset keeps the <box>-containers volume: a nested image survives", True, step_reset_keeps_nested),
]


def skip_reason(step):
    """Why this step does not run here, or None."""
    if not ENABLED:
        return "opt-in: set SWARMBOX_IMAGE_BUILD=1 for the reduced run or SWARMBOX_SMOKE_FULL=1 for the full run"
    if not shutil.which("podman"):
        return "needs a real podman on the PATH"
    only = [x for x in os.environ.get("SWARMBOX_SMOKE_ONLY", "").split(",") if x]
    if only and step.id not in only:
        return "not in SWARMBOX_SMOKE_ONLY"
    if step.needs_full and not FULL:
        return "needs the third nesting level: set SWARMBOX_SMOKE_FULL=1 in CI or on the owner's host"
    return None


def say(line):
    print("\n" + line, flush=True)   # on a line of its own after unittest's "<test> ... "


class SmokeImage(unittest.TestCase):
    """One test per step of STEPS, in their order; the image is built (or reused) once for all of them."""
    ctx = None
    own_tag = None

    @classmethod
    def setUpClass(cls):
        if not ENABLED or not shutil.which("podman") or all(skip_reason(st) for st in STEPS):
            return
        tag = os.environ.get("SWARMBOX_IMAGE_TAG")
        if tag:
            exact_name(tag)
        else:
            tag = exact_name("swarmbox-test-img-" + rnd())
            r = subprocess.run(["sh", os.path.join(ROOT, "dev", "dev-build.sh"), "--tag", tag], capture_output=True, text=True)
            if r.returncode != 0:
                raise AssertionError("image build failed:\n" + r.stdout[-3000:] + r.stderr[-3000:])
            cls.own_tag = tag
        cls.ctx = Ctx(tag, FULL)

    @classmethod
    def tearDownClass(cls):
        if cls.ctx is not None:
            cls.ctx.cleanup()
        if cls.own_tag:
            rmi_exact(cls.own_tag)
        if ENABLED and not FULL:
            say("SMOKE reduced: the nested steps need SWARMBOX_SMOKE_FULL=1 (CI, the owner's host, or the development box with "
                "SWARMBOX_TEST_SUBID_FIX=1)")


def _step_test(step):
    def test(self):
        why = skip_reason(step)
        if why:
            say("STEP %s SKIP %s (%s)" % (step.id, step.title, why))
            self.skipTest(why)
        tag = DEV_BOX_TAG if DEV_BOX else FULL_TAG if FULL else REDUCED_TAG
        try:
            step.fn(self.ctx)
        except Exception as e:  # a failed assertion or a timeout: one line, then unittest reports it
            msg = (str(e) or type(e).__name__).strip().replace("\n", " | ")[:600]
            say("STEP %s FAIL %s: %s %s" % (step.id, step.title, msg, tag))
            raise
        else:
            say("STEP %s PASS %s %s" % (step.id, step.title, tag))
        finally:
            self.ctx.cleanup()
    test.__doc__ = step.title
    return test


for _i, _st in enumerate(STEPS, 1):
    setattr(SmokeImage, "test_%02d_%s" % (_i, _st.id.replace("-", "_")), _step_test(_st))


if __name__ == "__main__":
    if "--list" in sys.argv[1:]:
        for _st in STEPS:
            print("%s %s  %s" % (_st.id, "full-only" if _st.needs_full else "reduced-capable", _st.title))
        sys.exit(0)
    unittest.main(verbosity=2)
