#!/usr/bin/python3 -S
"""swarmbox-box: restart, reset or rebuild this box from inside it, through the host's warden (docs/warden-design.md). The
box cannot do these alone (its PID 1 ends with it); the warden on the host does them, and only when the
user turned it on there (`swarmbox warden on`).

  swarmbox-box status [--json] [--cached]   the warden, the image the box runs, what is pending, the checkout it was built from
  swarmbox-box restart                      stop and start this container (same image, same settings)
  swarmbox-box reset                        recreate the box with the host's settings (applies pending changes)
  swarmbox-box release                      go back to the published image of this version's series, then reset
  swarmbox-box rebuild [--from PATH] [--no-cache]
                                            build the image from a SwarmBox checkout in the box (PATH, default: the checkout this
                                            image was built from, else the one around the current folder, else ~/swarmbox),
                                            hand it to the host, and switch the box to it; a dev
                                            option, on only after `swarmbox warden on --dev` on the host

The running sessions end on restart, reset, release and rebuild, and the pinned tabs come back. A rebuild builds while the box keeps
running; only the switch takes it down. When the box does not come up on the new image, the warden puts it back on the old one.

Exit codes: 0 ok (for restart, reset, release and rebuild, also when the connection drops after the warden accepted: the box is going
down); 1 the job failed or was rolled back, or the build failed; 2 usage; 3 no warden, or no dev option for a rebuild (the host command to run is printed); 4 the warden
is busy with another job, or a job ran less than a minute ago.

Progress goes to stderr, one line each (the Web Studio shows the last one); `status --json` prints JSON on stdout.

The channel: <host dir>/warden.sock, a unix socket the host's systemd holds, in a folder of the host mounted read-only
(/run/swarmbox-host). One line with the verb; for the rebuild (`load`) the image as an OCI archive follows, sent only after the warden's
first answer (`accepted`, or a refusal). The answer is JSON lines.
The host's state is <host dir>/status.json. The box is known to the host by the socket, never by what it sends.

Environment.  SWARMBOX_HOST_DIR (the host's folder, default /run/swarmbox-host), SWARMBOX_ORIGIN_FILE (default
/usr/local/share/swarmbox/ORIGIN).
"""
# One file, standard library only. Test seams, left out of --help: SWARMBOX_BOX_PODMAN (the podman program, default podman) and
# SWARMBOX_BOX_GIT (git).
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading

USAGE_EXIT = 2
NO_WARDEN = 3
BUSY = 4
FAILED = 1

HOST_DIR = os.environ.get("SWARMBOX_HOST_DIR") or "/run/swarmbox-host"
ORIGIN_FILE = os.environ.get("SWARMBOX_ORIGIN_FILE") or "/usr/local/share/swarmbox/ORIGIN"
PODMAN = os.environ.get("SWARMBOX_BOX_PODMAN") or "podman"
GIT = os.environ.get("SWARMBOX_BOX_GIT") or "git"
BUILD_TAG = "localhost/swarmbox-box-build:latest"
APT_LINE = "RUN mkdir -p /etc/apt/apt.conf.d && echo 'APT::Sandbox::User \"root\";' > /etc/apt/apt.conf.d/99swarmbox-dev-sandbox"
CHUNK = 1 << 16
FIRST_WAIT = 60
VERBS = ("restart", "reset", "release")
HOST_HINT = {
    "restart": "swarmbox restart",
    "reset": "swarmbox reset",
}
TERMINAL = ("done", "failed", "rolled-back")


def say(msg):
    print("swarmbox-box: " + msg, file=sys.stderr, flush=True)


def usage_error(msg):
    say(msg)
    print("try: swarmbox-box --help", file=sys.stderr)
    return USAGE_EXIT


def commands():
    """The command list of the help: the paragraph of the lines that start with `  swarmbox-box`."""
    return next(p for p in __doc__.split("\n\n") if p.startswith("  swarmbox-box "))


def sub_help(sub):
    """The lines of the command list about SUB: its line and the lines that continue it."""
    out, on = [], False
    for line in commands().splitlines():
        if line.startswith("  swarmbox-box "):
            on = line.split()[1] == sub
        if on:
            out.append(line)
    return "\n".join(out)


def sock_path():
    return os.path.join(HOST_DIR, "warden.sock")


def read_status():
    """The host's status.json as a dict, or None when it is missing or not JSON."""
    try:
        with open(os.path.join(HOST_DIR, "status.json"), encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else None
    except (OSError, ValueError):
        return None


def read_origin():
    """The ORIGIN file of this image ({"path", "commit"}), or None: an image not built in a box."""
    try:
        with open(ORIGIN_FILE, encoding="utf-8") as f:
            text = f.read()
    except OSError:
        return None
    out = {}
    for line in text.splitlines():
        k, sep, v = line.partition("=")
        if sep and k in ("path", "commit"):
            out[k] = v
    return out if out.get("path") else None


def git_state(path):
    """{"head", "dirty"} of the checkout at PATH (git in the box, the box's own business), or None."""
    try:
        head = subprocess.run([GIT, "-C", path, "rev-parse", "HEAD"], capture_output=True, text=True, timeout=10)
        if head.returncode != 0:
            return None
        st = subprocess.run([GIT, "-C", path, "status", "--porcelain"], capture_output=True, text=True, timeout=20)
        return {"head": head.stdout.strip(), "dirty": bool(st.stdout.strip()) if st.returncode == 0 else None}
    except (OSError, subprocess.TimeoutExpired):
        return None


def commit_of(path):
    g = git_state(path)
    if not g:
        return ""
    return g["head"] + ("-dirty" if g["dirty"] else "")


class NoWarden(Exception):
    pass


def connect():
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        s.connect(sock_path())
    except (FileNotFoundError, ConnectionRefusedError, NotADirectoryError) as e:
        s.close()
        raise NoWarden(str(e))
    except OSError as e:
        s.close()
        raise NoWarden(str(e))
    return s


def no_warden(verb):
    hint = HOST_HINT.get(verb)
    st = read_status() or {}
    if st.get("warden") == "unsupported":
        say("the warden is not supported on this host%s." % (": " + st["reason"] if st.get("reason") else ""))
    else:
        say("the warden of the host does not answer, so the box cannot %s itself." % ("rebuild" if verb == "load" else verb))
    if hint:
        say("on the host, run: %s" % hint)
    say("to do it from the box, run `swarmbox warden on` on the host (docs/warden-design.md).")
    return NO_WARDEN


def dev_off():
    say("rebuilding the box from inside is a dev option of the warden, and it is off.")
    say("on the host, run: swarmbox warden on --dev")
    return NO_WARDEN


class Reply:
    """Reads the JSON lines of the warden from a socket, in a thread (the rebuild writes while the host answers)."""

    def __init__(self, s, echo=True):
        self.s = s
        self.echo = echo
        self.lines = []
        self.error = None
        self.phases = []
        self.done = threading.Event()
        self.first = threading.Event()   # the first line came (or the connection ended)
        self.t = threading.Thread(target=self.run, daemon=True)
        self.t.start()

    def run(self):
        buf = b""
        try:
            while True:
                try:
                    d = self.s.recv(CHUNK)
                except OSError:
                    break
                if not d:
                    break
                buf += d
                while b"\n" in buf:
                    line, buf = buf.split(b"\n", 1)
                    self.take(line)
            if buf.strip():
                self.take(buf)
        finally:
            self.first.set()
            self.done.set()

    def take(self, raw):
        try:
            msg = json.loads(raw.decode("utf-8", "replace"))
        except ValueError:
            return
        if not isinstance(msg, dict):
            return
        self.lines.append(msg)
        self.first.set()
        if msg.get("error"):
            self.error = msg
            if self.echo:
                say("refused (%s): %s" % (msg.get("error"), msg.get("message") or ""))
            return
        phase = str(msg.get("phase") or "")
        if phase:
            self.phases.append(phase)
        if self.echo:
            text = msg.get("message") or ""
            pct = msg.get("pct")
            say("%s%s%s" % (phase, " %s%%" % pct if isinstance(pct, (int, float)) else "", ": " + text if text else ""))

    def wait(self, timeout=None):
        self.done.wait(timeout)


def outcome(verb, reply):
    """The exit code of a job, from what the warden answered."""
    err = reply.error
    if err:
        code = str(err.get("error") or "")
        if code in ("busy", "rate-limited"):
            return BUSY
        if code == "unsupported":
            return NO_WARDEN
        if code == "dev-off":
            return dev_off()
        return FAILED
    phases = reply.phases
    if not phases:
        say("the warden closed the connection without an answer.")
        return FAILED
    last = phases[-1]
    if last == "done":
        return 0
    if last in ("failed", "rolled-back"):
        return FAILED
    # accepted (or load, switch) and then the connection dropped: the box is going down, which is the point
    say("the box is going down for the switch; it comes back by itself (then: swarmbox-box status).")
    return 0


def run_verb(verb):
    try:
        s = connect()
    except NoWarden:
        return no_warden(verb)
    with s:
        s.sendall((verb + "\n").encode())
        try:
            s.shutdown(socket.SHUT_WR)
        except OSError:
            pass
        r = Reply(s)
        r.wait()
    return outcome(verb, r)


# ------------------------------------------------------------------------------------------------ status

def gather(cached):
    """What `status` prints: the host's status (refreshed by the warden unless cached), whether the warden answers, the origin."""
    reachable = None
    if not cached:
        try:
            s = connect()
        except NoWarden:
            reachable = False
        else:
            with s:
                s.sendall(b"status\n")
                try:
                    s.shutdown(socket.SHUT_WR)
                except OSError:
                    pass
                r = Reply(s, echo=False)
                r.wait(30)
            reachable = True
    origin = read_origin()
    checkout = None
    if origin:
        path = origin["path"]
        exists = os.path.isdir(path)
        checkout = {"path": path, "exists": exists}
        if exists:
            g = git_state(path)
            if g:
                checkout.update(g)
                built = origin.get("commit", "")
                checkout["differs"] = (g["head"] + ("-dirty" if g["dirty"] else "")) != built
    return {
        "reachable": reachable,
        "socket": os.path.exists(sock_path()),
        "status": read_status(),
        "origin": origin,
        "checkout": checkout,
    }


def cmd_status(a):
    js = "--json" in a
    cached = "--cached" in a
    if any(x not in ("--json", "--cached") for x in a):
        return usage_error("status: unknown option '%s'" % next(x for x in a if x not in ("--json", "--cached")))
    g = gather(cached)
    if js:
        print(json.dumps(g))
    else:
        st = g["status"] or {}
        img = st.get("image") or {}
        w = st.get("warden") or ("unreachable" if g["reachable"] is False else "unknown")
        if w == "on" and st.get("dev"):
            w = "on (dev)"
        if g["reachable"] is False and w.startswith("on"):
            w += " (not answering)"
        print("warden:   %s%s" % (w, " (%s)" % st["reason"] if st.get("reason") else ""))
        if img.get("current"):
            print("image:    %s (%s)" % (img["current"], img.get("origin") or "?"))
        if img.get("previous"):
            print("previous: %s" % img["previous"])
        if img.get("host_script") == "differs":
            print("host:     the host script in this image differs from the installed one: run `swarmbox update --local` on the host")
        if (st.get("pending") or {}).get("reset"):
            print("pending:  settings changed on the host: swarmbox-box reset applies them")
        o = g["origin"]
        if o:
            print("built:    from %s at %s" % (o["path"], o.get("commit") or "?"))
            c = g["checkout"] or {}
            if not c.get("exists"):
                print("checkout: %s is gone" % o["path"])
            elif c.get("differs"):
                print("checkout: HEAD is now %s%s (rebuild to use it)" % (c.get("head", "")[:12], " with changes" if c.get("dirty") else ""))
        job = st.get("job")
        if isinstance(job, dict) and job.get("verb"):
            print("last job: %s, %s%s" % (job.get("verb"), job.get("phase") or "?", ": " + job["message"] if job.get("message") else ""))
    if g["reachable"] is False:
        return NO_WARDEN
    return 0


# ------------------------------------------------------------------------------------------------ rebuild

def default_checkout():
    """Where a rebuild without --from builds: the checkout this image was built from, else the checkout holding the current
    folder, else ~/swarmbox; None when none of them is a SwarmBox checkout."""
    o = read_origin()
    if o:
        return o["path"]
    here = os.getcwd()
    while True:
        if os.path.isdir(os.path.join(here, ".git")) or os.path.isfile(os.path.join(here, ".git")):
            if find_context(here):
                return here
        up = os.path.dirname(here)
        if up == here:
            break
        here = up
    home = os.path.expanduser("~/swarmbox")
    return home if find_context(home) else None


def find_context(path):
    """The build context of a SwarmBox checkout at PATH: PATH/box (the repository) or PATH itself (its box/ folder); None if neither."""
    for ctx in (os.path.join(path, "box"), path):
        if os.path.isfile(os.path.join(ctx, "Dockerfile")) and os.path.isfile(os.path.join(ctx, "container", "host", "VERSION")):
            return ctx
    return None


def scratch_containerfile(src, dest):
    """The Dockerfile of the checkout with the apt sandbox line after the first FROM (apt in a nested rootless build needs it),
    removed again at the end so the image matches a host build, and ORIGIN written, as root; the last USER comes back."""
    with open(src, encoding="utf-8") as f:
        lines = f.read().splitlines()
    out, done, last_user = [], False, None
    for line in lines:
        out.append(line)
        s = line.strip()
        if not done and s.upper().startswith("FROM "):
            out.append(APT_LINE)
            done = True
        if s.upper().startswith("USER "):
            last_user = s.split(None, 1)[1]
    if not done:
        raise ValueError("no FROM line in " + src)
    out += [
        "",
        "# swarmbox-box rebuild: the apt line above goes, and the origin of this image is written",
        "USER root",
        "ARG SWARMBOX_ORIGIN_PATH=\"\"",
        "ARG SWARMBOX_ORIGIN_COMMIT=\"\"",
        "RUN rm -f /etc/apt/apt.conf.d/99swarmbox-dev-sandbox && "
        "printf 'path=%s\\ncommit=%s\\n' \"$SWARMBOX_ORIGIN_PATH\" \"$SWARMBOX_ORIGIN_COMMIT\" > /usr/local/share/swarmbox/ORIGIN && "
        "chmod 644 /usr/local/share/swarmbox/ORIGIN",
    ]
    if last_user:
        out.append("USER " + last_user)
    with open(dest, "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")


def cmd_rebuild(a):
    path, no_cache = None, False
    i = 0
    while i < len(a):
        if a[i] == "--from" and i + 1 < len(a):
            path = a[i + 1]
            i += 2
        elif a[i].startswith("--from="):
            path = a[i][len("--from="):]
            i += 1
        elif a[i] == "--no-cache":
            no_cache = True
            i += 1
        else:
            return usage_error("rebuild: --from needs a path" if a[i] == "--from" else "rebuild: unknown option '%s'" % a[i])
    if path is None:
        path = default_checkout()
        if path is None:
            return usage_error("no SwarmBox checkout here, in ~/swarmbox, or recorded in the image: rebuild --from PATH")
    path = os.path.abspath(os.path.expanduser(path))
    if "\n" in path or "\r" in path:
        return usage_error("a path with a line break cannot be recorded")
    ctx = find_context(path)
    if not ctx:
        say("%s is not a SwarmBox checkout (no box/Dockerfile with box/container/host/VERSION)." % path)
        return USAGE_EXIT
    # before minutes of building: is there a warden, and is it free?
    if not os.path.exists(sock_path()):
        return no_warden("load")
    st = read_status() or {}
    if st.get("dev") is False:   # a host from before the dev option says nothing, and its warden decides
        return dev_off()
    job = st.get("job")
    if isinstance(job, dict) and job.get("phase") in ("accepted", "load", "switch"):
        say("the warden is busy with %s; try again when it ends." % (job.get("verb") or "a job"))
        return BUSY
    commit = commit_of(path)
    tmp = tempfile.mkdtemp(prefix="swarmbox-box-build.")
    try:
        cf = os.path.join(tmp, "Containerfile")
        try:
            scratch_containerfile(os.path.join(ctx, "Dockerfile"), cf)
        except (OSError, ValueError) as e:
            say("cannot prepare the build: %s" % e)
            return FAILED
        say("building %s at %s (the box keeps running)" % (path, commit or "an unknown commit"))
        cmd = [PODMAN, "build", "--build-arg", "SWARMBOX_COMMIT=" + commit, "--build-arg", "SWARMBOX_ORIGIN_PATH=" + path,
               "--build-arg", "SWARMBOX_ORIGIN_COMMIT=" + commit, "-f", cf, "-t", BUILD_TAG]
        if no_cache:
            cmd.append("--no-cache")
        cmd.append(ctx)
        try:
            p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        except OSError as e:
            say("cannot run %s: %s" % (PODMAN, e))
            return FAILED
        for line in p.stdout:
            sys.stderr.write(line.decode("utf-8", "replace"))
            sys.stderr.flush()
        if p.wait() != 0:
            say("the build failed (exit %d); nothing changed." % p.returncode)
            return FAILED
    finally:
        shutil.rmtree(tmp, True)
    return send_image()


def send_image():
    """Stream `podman save` of the built image into the warden after the `load` line, while reading its answer."""
    try:
        s = connect()
    except NoWarden:
        return no_warden("load")
    with s:
        say("handing the image to the host")
        s.sendall(b"load\n")
        r = Reply(s)
        # the warden answers `accepted` (or a refusal) before it reads the archive: never stream 2 GB into a refusal
        r.first.wait(FIRST_WAIT)
        if r.error or r.done.is_set() or not r.phases:
            if not r.done.is_set() and not r.lines:
                say("the warden did not answer within %d s." % FIRST_WAIT)
                return FAILED
            r.wait(5)
            return outcome("load", r)
        try:
            p = subprocess.Popen([PODMAN, "save", "--format", "oci-archive", BUILD_TAG], stdout=subprocess.PIPE)
        except OSError as e:
            say("cannot run %s save: %s" % (PODMAN, e))
            return FAILED
        broken = False
        while True:
            d = p.stdout.read(CHUNK)
            if not d:
                break
            try:
                s.sendall(d)
            except OSError:
                broken = True   # the warden stopped reading: a refusal, read below
                break
        if broken:
            p.kill()
        rc = p.wait()
        if not broken and rc != 0:
            say("podman save failed (exit %d)" % rc)
            s.close()
            return FAILED
        try:
            s.shutdown(socket.SHUT_WR)
        except OSError:
            pass
        r.wait()
    return outcome("load", r)


def main(argv):
    if not argv:
        print(commands(), file=sys.stderr)
        print("try: swarmbox-box --help", file=sys.stderr)
        return USAGE_EXIT
    cmd, a = argv[0], argv[1:]
    if cmd in ("-h", "--help", "help"):
        print(__doc__)
        return 0
    if a[:1] in (["-h"], ["--help"]) and cmd in ("status", "rebuild") + tuple(VERBS):
        print(sub_help(cmd))
        return 0
    if cmd == "status":
        return cmd_status(a)
    if cmd in VERBS:
        return run_verb(cmd) if not a else usage_error("%s: unexpected argument '%s'" % (cmd, a[0]))
    if cmd == "rebuild":
        return cmd_rebuild(a)
    return usage_error("unknown command '%s'" % cmd)


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except KeyboardInterrupt:
        sys.exit(130)
