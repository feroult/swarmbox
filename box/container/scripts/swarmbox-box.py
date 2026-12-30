#!/usr/bin/python3 -S
"""swarmbox-box: restart, reset, update or rebuild this box from inside it, through the host's warden (docs/warden-design.md). The
box cannot do these alone (its PID 1 ends with it); the warden on the host does them, and only when the
user turned it on there (`swarmbox warden on`).

  swarmbox-box status [--json] [--cached]   the warden, the image the box runs, what is pending, the checkout it was built from
  swarmbox-box restart                      stop and start this container (same image, same settings)
  swarmbox-box reset                        recreate the box with the host's settings (applies pending changes)
  swarmbox-box release                      go back to the published image of this version's series, then reset
  swarmbox-box check [--json] [--force|--cached]
                                            is a newer release out? Asks the official registry (anonymously, at most once every
                                            6 h; --force: now, --cached: never) and reads what changed from its changelog
  swarmbox-box update                       update to the newest release of the official registry, then reset (the host
                                            pulls it and refreshes its swarmbox command; the box comes back on the old one if the
                                            new one does not come up)
  swarmbox-box rebuild [--from PATH] [--no-cache]
                                            build the image from a SwarmBox checkout in the box (PATH, default: the checkout this
                                            image was built from, else the one around the current folder, else ~/swarmbox),
                                            hand it to the host, and switch the box to it; a dev
                                            option, on only after `swarmbox warden on --dev` on the host

The running sessions end on restart, reset, release, update and rebuild, and the agents that were at work come back. A rebuild builds while the box keeps
running; only the switch takes it down. When the box does not come up on the new image, the warden puts it back on the old one.

Exit codes: 0 ok (for restart, reset, release, update and rebuild, also when the connection drops after the warden accepted: the box is going
down); 1 the job failed or was rolled back, or the build failed; 2 usage; 3 no warden, or no dev option for a rebuild (the host command to run is printed); 4 the warden
is busy with another job, or a job ran less than a minute ago.

Progress goes to stderr, one line each (the Web Studio shows the last one); `status --json` and `check --json` print JSON on
stdout. `check` exits 1 when the registry could not be read (the JSON then says why, and keeps what the last good check found).

The channel: <host dir>/warden.sock, a unix socket the host's systemd holds, in a folder of the host mounted read-only
(/run/swarmbox-host). One line with the verb; for the rebuild (`load`) the image as an OCI archive follows, sent only after the warden's
first answer (`accepted`, or a refusal). The answer is JSON lines.
The host's state is <host dir>/status.json. The box is known to the host by the socket, never by what it sends.

Environment.  SWARMBOX_HOST_DIR (the host's folder, default /run/swarmbox-host), SWARMBOX_ORIGIN_FILE (default
/usr/local/share/swarmbox/ORIGIN), XDG_STATE_HOME (where the last check is kept: $XDG_STATE_HOME/swarmbox/update-check.json).
"""
# One file, standard library only. Test seams, left out of --help: SWARMBOX_BOX_PODMAN (the podman program, default podman),
# SWARMBOX_BOX_GIT (git), SWARMBOX_BOX_HELPER_DIR (the folder of VERSION and DEFAULTS, default /usr/local/share/swarmbox/host),
# SWARMBOX_BOX_REGISTRY (the registry's base URL, default https://<host of the repository>), SWARMBOX_BOX_NOTES (the base URL of
# the changelog, default https://raw.githubusercontent.com) and SWARMBOX_BOX_NOW (the time, in seconds since the epoch).
import datetime
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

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
VERBS = ("restart", "reset", "release", "update")
HOST_HINT = {
    "restart": "swarmbox restart",
    "reset": "swarmbox reset",
    "update": "swarmbox update --latest && swarmbox reset",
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
        st = subprocess.run([GIT, "--no-optional-locks", "-C", path, "status", "--porcelain"], capture_output=True, text=True, timeout=20)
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
        if verb in ("release", "update", "load") and "switch" not in phases:
            # the warden ended without recreating the box (already on that image): this line tells the Web Studio, which
            # otherwise waits for the box to come back (core/groups/box.mjs reads it)
            say("unchanged: %s" % (reply.lines[-1].get("message") or "nothing to do"))
        return 0
    if last in ("failed", "rolled-back"):
        return FAILED
    # accepted (or load, switch) and then the connection dropped: the box is going down, which is the point
    say("the box is going down for the switch; it comes back by itself (then: swarmbox box show).")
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
        "version": box_version(),
        "update": read_check(),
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
        up = g["update"] or {}
        print("version:  %s%s" % (g["version"] or "unknown", " (%s is out: swarmbox box update)" % up["latest"] if up.get("newer") else ""))
        if img.get("current"):
            print("image:    %s (%s)" % (img["current"], img.get("origin") or "?"))
        if img.get("previous"):
            print("previous: %s" % img["previous"])
        if img.get("host_script") == "differs":
            print("host:     the host script in this image differs from the installed one: run `swarmbox update --local` on the host")
        if (st.get("pending") or {}).get("reset"):
            print("pending:  settings changed on the host: swarmbox box reset applies them")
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


# ------------------------------------------------------------------------------------------------ check (a newer release?)

CHECK_EVERY = 6 * 3600       # a good check is reused this long
RETRY_AFTER = 3600           # a failed one is tried again after this
NET_TIMEOUT = 10
MAX_PAGES = 20               # of the registry's tag list (the Link header), 1000 tags each
MAX_NOTES = 12               # versions of the changelog kept (the newest first)
MAX_ITEMS = 40               # items kept of each version
SEMVER = re.compile(r"^(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?$")
STABLE = re.compile(r"^\d+\.\d+\.\d+$")
HEADING = re.compile(r"^## \[?(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)\]?(?:\s+-\s+(\d{4}-\d{2}-\d{2}))?")
KINDS = {"added": "added", "changed": "changed", "fixed": "fixed", "removed": "removed", "security": "security"}


def helper_dir():
    return os.environ.get("SWARMBOX_BOX_HELPER_DIR") or "/usr/local/share/swarmbox/host"


def now():
    try:
        return float(os.environ["SWARMBOX_BOX_NOW"])
    except (KeyError, ValueError):
        return time.time()


def iso(t):
    return datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def from_iso(text):
    try:
        return datetime.datetime.strptime(text, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=datetime.timezone.utc).timestamp()
    except (TypeError, ValueError):
        return None


def box_version():
    """The version of the image the box runs (its helper's VERSION), or None."""
    try:
        with open(os.path.join(helper_dir(), "VERSION"), encoding="utf-8") as f:
            v = f.read().strip()
    except OSError:
        return None
    return v or None


def official_repo():
    """The official repository of the release images (SWARMBOX_DEFAULT_IMAGE_REPO of DEFAULTS), or None."""
    try:
        with open(os.path.join(helper_dir(), "DEFAULTS"), encoding="utf-8") as f:
            for line in f:
                k, sep, v = line.strip().partition("=")
                if sep and k == "SWARMBOX_DEFAULT_IMAGE_REPO":
                    v = v.strip().strip("'\"")
                    return v if re.match(r"^[a-z0-9.-]+(:\d+)?/[a-z0-9._/-]+$", v) else None
    except OSError:
        pass
    return None


def ver_key(v):
    """A sort key of a version X.Y.Z[-pre]: a final release is newer than its prereleases (2.0.0 over 2.0.0-rc.1); None when v
    is no such version."""
    m = SEMVER.match(v or "")
    if not m:
        return None
    pre = m.group(4)
    if pre is None:
        tail = (1,)
    else:
        tail = (0,) + tuple((0, int(p), "") if p.isdigit() else (1, 0, p) for p in pre.split("."))
    return (int(m.group(1)), int(m.group(2)), int(m.group(3))) + tail


def newer(a, b):
    """Whether version a is newer than version b (False when either is no version)."""
    ka, kb = ver_key(a), ver_key(b)
    return bool(ka and kb and ka > kb)


def cache_path():
    base = os.environ.get("XDG_STATE_HOME") or ""
    if not base.startswith("/"):
        base = os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, "swarmbox", "update-check.json")


def read_cache():
    try:
        with open(cache_path(), encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) and data.get("schema") == 1 else None
    except (OSError, ValueError):
        return None


def write_cache(data):
    p = cache_path()
    try:
        os.makedirs(os.path.dirname(p), mode=0o700, exist_ok=True)
        fd, tmp = tempfile.mkstemp(prefix=".update-check.", dir=os.path.dirname(p))
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f)
        os.replace(tmp, p)
    except OSError:
        pass


def view(cache):
    """What `check` and `status` report: the last check, measured against the version the box runs now (after an update the
    newest release is no longer news, and the changelog keeps only the versions after this one)."""
    current = box_version()
    c = cache or {}
    latest = c.get("latest")
    notes = [n for n in (c.get("notes") or []) if isinstance(n, dict) and newer(n.get("version"), current)]
    return {
        "current": current,
        "latest": latest,
        "newer": newer(latest, current),
        "checked": c.get("checked"),
        "error": c.get("error"),
        "repo": c.get("repo") or official_repo(),
        "releases_url": c.get("releases_url"),
        "notes_url": c.get("notes_url") if newer(latest, current) else None,
        "notes": notes,
        "failed": failed_release(),
    }


def failed_release():
    """The release the warden's last update went for when the box did not come up on it (it runs the previous one again), else
    None: the page offers that release as one that failed here, not as news."""
    job = (read_status() or {}).get("job") or {}
    if job.get("verb") == "update" and job.get("phase") == "rolled-back" and isinstance(job.get("target"), str):
        return job["target"] or None
    return None


def read_check():
    """The last check as `status` shows it (never the network), or None when none was made."""
    c = read_cache()
    return view(c) if c else None


class Http:
    """GETs with the registry's anonymous token (the Docker registry's auth: a 401 names where to get one)."""

    def __init__(self):
        self.token = None

    def get(self, url, accept="application/json"):
        """(body bytes, headers) of url; raises OSError (urllib's errors are OSErrors) or ValueError."""
        for attempt in (1, 2):
            req = urllib.request.Request(url, headers={"Accept": accept, "User-Agent": "swarmbox-box"})
            if self.token:
                req.add_header("Authorization", "Bearer " + self.token)
            try:
                with urllib.request.urlopen(req, timeout=NET_TIMEOUT) as r:
                    return r.read(4 << 20), r.headers
            except urllib.error.HTTPError as e:
                if e.code == 401 and attempt == 1 and not self.token:
                    self.token = self.fetch_token(e.headers.get("WWW-Authenticate") or "")
                    continue
                raise
        raise OSError("the registry refused the anonymous token")

    def fetch_token(self, challenge):
        m = re.match(r"\s*Bearer\s+(.*)$", challenge, re.I)
        if not m:
            raise OSError("the registry asks for a login")
        params = dict(re.findall(r'(\w+)="([^"]*)"', m.group(1)))
        realm = params.pop("realm", "")
        if not realm.startswith(("https://", "http://")):
            raise OSError("the registry names no place for a token")
        url = realm + ("&" if "?" in realm else "?") + urllib.parse.urlencode(params)
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "swarmbox-box"}), timeout=NET_TIMEOUT) as r:
            data = json.loads(r.read(1 << 20).decode("utf-8"))
        tok = data.get("token") or data.get("access_token") if isinstance(data, dict) else None
        if not tok:
            raise OSError("the registry gave no token")
        return tok


def registry_tags(repo):
    """Every tag of repo (host/path) in its registry."""
    host, _, path = repo.partition("/")
    base = (os.environ.get("SWARMBOX_BOX_REGISTRY") or "https://" + host).rstrip("/")
    http = Http()
    url = "%s/v2/%s/tags/list?n=1000" % (base, path)
    tags = []
    for _ in range(MAX_PAGES):
        body, headers = http.get(url)
        data = json.loads(body.decode("utf-8"))
        tags += [t for t in (data.get("tags") or []) if isinstance(t, str)]
        nxt = re.search(r"<([^>]+)>\s*;\s*rel=\"?next\"?", headers.get("Link") or "")
        if not nxt:
            break
        url = urllib.parse.urljoin(base + "/", nxt.group(1))
    return tags


def github_of(repo):
    """The GitHub repository (owner/name) of a ghcr.io repository, or None."""
    host, _, path = repo.partition("/")
    return path if host == "ghcr.io" and path.count("/") == 1 else None


def parse_changelog(text):
    """[{"version", "date", "items": [{"kind", "text"}]}] of a Keep a Changelog file, in its order (the newest first)."""
    out, cur, item = [], None, None
    for line in text.splitlines():
        h = HEADING.match(line)
        if h:
            cur = {"version": h.group(1), "date": h.group(2), "items": []}
            out.append(cur)
            item = None
            continue
        if cur is None:
            continue
        if line.startswith("## "):
            cur, item = None, None
            continue
        if line.startswith("- "):
            text_ = line[2:].strip()
            kind = "other"
            word, sep, rest = text_.partition(":")
            if sep and word.strip().lower() in KINDS:
                kind, text_ = KINDS[word.strip().lower()], rest.strip()
            item = {"kind": kind, "text": text_}
            cur["items"].append(item)
        elif item is not None and line.startswith("  ") and line.strip():
            item["text"] += " " + line.strip()
        elif not line.strip():
            item = None
    for n in out:
        n["items"] = [{"kind": i["kind"], "text": i["text"] if len(i["text"]) <= 600 else i["text"][:599].rstrip() + "…"}
                      for i in n["items"][:MAX_ITEMS]]
    return out


def fetch_notes(repo, latest):
    """The changelog of the release `latest` (its CHANGELOG.md on GitHub), every version of it: [] when it cannot be read."""
    gh = github_of(repo)
    if not gh:
        return []
    base = (os.environ.get("SWARMBOX_BOX_NOTES") or "https://raw.githubusercontent.com").rstrip("/")
    try:
        body, _ = Http().get("%s/%s/v%s/box/CHANGELOG.md" % (base, gh, urllib.parse.quote(latest)), accept="text/plain")
        return parse_changelog(body.decode("utf-8", "replace"))
    except (OSError, ValueError):
        return []


def run_check():
    """Asks the registry now; the cache keeps the result (a failure keeps what the last good check found, with the error)."""
    old = read_cache() or {}
    repo = official_repo()
    t = now()
    data = {"schema": 1, "repo": repo, "attempted": iso(t), "checked": old.get("checked"), "latest": old.get("latest"),
            "releases_url": old.get("releases_url"), "notes_url": old.get("notes_url"), "notes": old.get("notes") or [],
            "error": None}
    try:
        if not repo:
            raise ValueError("the image names no official repository (DEFAULTS)")
        stable = [x for x in registry_tags(repo) if STABLE.match(x)]
        if not stable:
            raise ValueError("the registry lists no release of %s" % repo)
        latest = max(stable, key=ver_key)
        gh = github_of(repo)
        data.update(checked=iso(t), latest=latest,
                    releases_url="https://github.com/%s/releases" % gh if gh else None,
                    notes_url="https://github.com/%s/releases/tag/v%s" % (gh, latest) if gh else None)
        if latest != old.get("latest") or not old.get("notes"):
            notes = fetch_notes(repo, latest)
            data["notes"] = notes[:MAX_NOTES] if notes else []
    except (OSError, ValueError, UnicodeDecodeError) as e:
        reason = getattr(e, "reason", None) or e
        data["error"] = "cannot read %s: %s" % (repo or "the registry", reason)
    write_cache(data)
    return data


def due(cache):
    """Whether the last check is old enough to ask again (a failed one sooner)."""
    if not cache:
        return True
    last = from_iso(cache.get("attempted") or "")
    if last is None or cache.get("repo") != official_repo():
        return True
    age = now() - last
    return age < 0 or age >= (RETRY_AFTER if cache.get("error") else CHECK_EVERY)


def cmd_check(a):
    known = ("--json", "--force", "--cached")
    bad = [x for x in a if x not in known]
    if bad:
        return usage_error("check: unknown option '%s'" % bad[0])
    if "--force" in a and "--cached" in a:
        return usage_error("check: --force and --cached do not go together")
    cache = read_cache()
    if "--force" in a or ("--cached" not in a and due(cache)):
        cache = run_check()
    v = view(cache)
    if "--json" in a:
        print(json.dumps(v))
    elif not cache:
        print("no check yet: swarmbox box check")
    else:
        if v["error"]:
            say(v["error"])
        if v["newer"]:
            print("SwarmBox %s is out (this box runs %s): swarmbox box update" % (v["latest"], v["current"] or "an unknown version"))
            for n in v["notes"]:
                print("\n%s%s" % (n["version"], " (%s)" % n["date"] if n.get("date") else ""))
                for i in n["items"]:
                    print("  - %s%s" % ("" if i["kind"] == "other" else i["kind"].capitalize() + ": ", i["text"]))
        elif v["latest"]:
            print("SwarmBox %s is the newest release%s" % (v["latest"], "" if v["current"] == v["latest"] else " (this box runs %s)" % (v["current"] or "an unknown version")))
    return FAILED if cache and cache.get("error") and "--cached" not in a else 0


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
    # a checkout knows how it is built, the image that runs may be older: its own script does the rebuild
    own = os.path.join(ctx, "container", "scripts", "swarmbox-box.py")
    if os.path.isfile(own) and os.path.realpath(own) != os.path.realpath(__file__):
        sys.stdout.flush()
        try:
            os.execv(sys.executable, [sys.executable, "-S", own, "rebuild", "--from", path] + (["--no-cache"] if no_cache else []))
        except OSError as e:
            say("cannot run %s: %s" % (own, e))
            return FAILED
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
        web = os.path.join(os.path.dirname(ctx), "web")
        if os.path.isdir(web):   # the Web Studio beside the box; a checkout from before that has it in the context
            cmd += ["--build-context", "web=" + web]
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
    if a[:1] in (["-h"], ["--help"]) and cmd in ("status", "check", "rebuild") + tuple(VERBS):
        print(sub_help(cmd))
        return 0
    if cmd == "status":
        return cmd_status(a)
    if cmd == "check":
        return cmd_check(a)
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
