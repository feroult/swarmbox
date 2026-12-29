"""The core of the box (docs/core.md) for a program in Python: box-v1 over its socket. Standard library only. Who imports it is a client: a program the
core itself runs never asks the core."""
import datetime
import http.client
import json
import os
import secrets
import socket
import urllib.parse

LETTERS = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"


class CoreError(Exception):
    """A refusal of the core in its own words, or `unavailable` when it does not answer."""

    def __init__(self, code, message, status=503, fields=None):
        super().__init__("%s: %s" % (code, message))
        self.code, self.message, self.status, self.fields = code, message, status, fields or {}


class _Connection(http.client.HTTPConnection):
    def __init__(self, path, timeout):
        super().__init__("box", timeout=timeout)
        self.path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(self.timeout)
        self.sock.connect(self.path)


class Core:
    """`part`: the API that is asked, the core, the bots service or the gateway: they speak the same way."""

    def __init__(self, env=None, client="cli", timeout=30.0, part="core"):
        e = os.environ if env is None else env
        where, self.name = {"core": ("core/box.sock", "the core of the box"), "bots": ("bots/bots.sock", "the bots service"), "gateway": ("gateway/gateway.sock", "the gateway of the box")}[part]
        self.path = (part == "core" and e.get("SWARMBOX_TEST_CORE_SOCKET")) or os.path.join(e.get("SB_RUN_DIR") or "/tmp/swarmbox", where)
        self.client, self.timeout = client, timeout

    def request(self):
        """The name of a change and who asks for it: asked again under the same name it is done once."""
        return {"id": "req_" + "".join(LETTERS[b & 31] for b in secrets.token_bytes(26)), "author": {"client": self.client, "device": None, "actor": None}}

    def call(self, method, where, body=None, timeout=None):
        conn = _Connection(self.path, timeout or self.timeout)
        try:
            data = None if body is None else json.dumps(dict({"request": self.request()}, **body)).encode("utf-8")
            conn.request(method, "/v1" + where, body=data, headers={"Content-Type": "application/json"} if data else {})
            res = conn.getresponse()
            status, obj = res.status, json.loads(res.read().decode("utf-8", "replace"))
        except (OSError, http.client.HTTPException, ValueError) as e:
            raise CoreError("unavailable", "%s does not answer (%s)" % (self.name, e or type(e).__name__))
        finally:
            conn.close()
        if status >= 300:
            err = obj.get("error") if isinstance(obj, dict) else None
            err = err if isinstance(err, dict) else {}
            raise CoreError(str(err.get("code") or "unavailable"), str(err.get("message") or "HTTP %d" % status), status, err.get("fields"))
        return obj

    def sessions(self):
        return self.snapshot()[0]

    def snapshot(self):
        """(the sessions, the place in the journal they were taken at: the events after it are what they do not know)."""
        out, page = [], None
        while True:
            o = self.call("GET", "/sessions" + ("?page=" + urllib.parse.quote(page, safe="") if page else ""))
            out += o["sessions"]
            page = o["next"]
            if not page:
                return out, o["cursor"]

    def act(self, session, action):
        return self.call("POST", "/sessions/%s/actions" % session, {"action": action})["session"]


def seconds_of(timestamp):
    """The seconds since 1970 of a time of the contract."""
    return datetime.datetime.fromisoformat(timestamp.replace("Z", "+00:00")).timestamp()


def place_path(place, home):
    """A place of the contract as a path."""
    root = home if place["root"] == "home" else "/"
    return os.path.normpath(os.path.join(root, place["path"]))


def place_of(path, home):
    """A path (absolute, from ~ or from the home folder) as a place of the contract."""
    home = os.path.normpath(home)
    full = os.path.normpath(os.path.join(home, path[2:] if path.startswith("~/") else "" if path == "~" else path))
    root, name = (home, "home") if full == home or full.startswith(home.rstrip("/") + "/") else ("/", "box")
    rel = os.path.relpath(full, root)
    return {"root": name, "path": "" if rel == "." else rel}
