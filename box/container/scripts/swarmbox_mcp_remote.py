"""The remote side of the box's MCP servers (docs/mcp.md): OAuth 2.1 for an MCP server, and the stdio bridge to a server that speaks
HTTP. Imported by swarmbox-mcp (swarmbox_mcp.py); the standard library only.

OAuth, as the MCP authorization specification asks of a client (2025-06-18 and 2025-11-25):

  * discovery: the protected resource metadata (RFC 9728), from the `resource_metadata` of a 401's WWW-Authenticate or from the
    well-known URIs of the server's URL; then the authorization server's metadata (RFC 8414, else OpenID Connect discovery). A server
    of the 2025-03-26 revision without either gets the default endpoints of its origin (/authorize, /token, /register).
  * the client: one the user configured (clientId, clientSecret), else one registered dynamically (RFC 7591) per redirect URI and kept.
  * the authorization code with PKCE S256 (refused when the server's metadata lists methods without S256), `state` against CSRF (one
    use, 10 minutes), `resource` (RFC 8707) on both the authorization and the token request, and `iss` (RFC 9207) checked when given.
  * tokens in a 0600 file per server; a refresh under an exclusive lock of that file, so that the sessions of every agent that share a
    server never spend one rotated refresh token twice; revocation (RFC 7009) at logout, best effort.

The bridge (`swarmbox-mcp run NAME` for a server with a `url`): JSON-RPC lines on standard input and output, the Streamable HTTP
transport to the server (POST per message, JSON or SSE answers, Mcp-Session-Id, MCP-Protocol-Version, the GET stream for what the server
sends by itself, a new session when the old one is gone, DELETE at the end), or the legacy HTTP+SSE transport (2024-11-05) when the
config says "transport": "sse" or the server refuses the first POST with 400/404/405. Every request carries the server's headers and its
access token; a 401 refreshes once and retries, then answers the request with an error that says how to connect the server again.
"""
import base64
import contextlib
import fcntl
import hashlib
import json
import os
import secrets
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

USER_AGENT = "SwarmBox-MCP/1"
CLIENT_NAME = "SwarmBox"
PENDING_TTL = 600            # seconds an authorization started and not finished stays valid
REFRESH_MARGIN = 60          # refresh an access token this many seconds before it expires
HTTP_TIMEOUT = 30            # seconds for a discovery or token request
NEEDS_LOGIN = -32001         # the JSON-RPC error code of a request the server refused for want of authorization
PROTOCOL_FALLBACK = "2025-03-26"


class AuthError(Exception):
    """an OAuth step that failed: its message says what, for a person"""


# ---- files -------------------------------------------------------------------------------------------------------------------------
def write_private(path, obj):
    """JSON into path, atomically, mode 0600 in a 0700 folder"""
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    tmp = "%s.%d.%s.tmp" % (path, os.getpid(), secrets.token_hex(4))
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(obj, f, indent=1, sort_keys=True)
            f.write("\n")
        os.replace(tmp, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise


def read_json(path, default=None):
    try:
        with open(path) as f:
            v = json.load(f)
    except (OSError, ValueError):
        return default
    return v


@contextlib.contextmanager
def locked(path):
    """an exclusive lock on path + '.lock' (across processes)"""
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    fd = os.open(path + ".lock", os.O_RDWR | os.O_CREAT, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        with contextlib.suppress(OSError):
            fcntl.flock(fd, fcntl.LOCK_UN)
        os.close(fd)


# ---- HTTP --------------------------------------------------------------------------------------------------------------------------
class Response:
    def __init__(self, status, headers, body):
        self.status, self.headers, self.body = status, headers, body

    def json(self):
        try:
            return json.loads(self.body.decode("utf-8"))
        except (ValueError, UnicodeDecodeError):
            return None


def http(method, url, body=None, headers=None, timeout=HTTP_TIMEOUT):
    """a whole request and answer; any status is an answer (no exception), a network failure raises AuthError"""
    req = urllib.request.Request(url, data=body, method=method, headers=dict({"User-Agent": USER_AGENT}, **(headers or {})))
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return Response(r.status, r.headers, r.read())
    except urllib.error.HTTPError as e:
        try:
            data = e.read()
        except OSError:
            data = b""
        return Response(e.code, e.headers, data)
    except (urllib.error.URLError, OSError, ValueError) as e:
        raise AuthError("cannot reach %s: %s" % (url, getattr(e, "reason", e)))


def post_form(url, fields, headers=None):
    return http("POST", url, urllib.parse.urlencode(fields).encode(),
                dict({"Content-Type": "application/x-www-form-urlencoded", "Accept": "application/json"}, **(headers or {})))


def parse_www_authenticate(value):
    """the parameters of a Bearer challenge: {'resource_metadata': ..., 'scope': ..., 'error': ...}"""
    out = {}
    if not value:
        return out
    v = value.strip()
    if v.lower().startswith("bearer"):
        v = v[6:]
    i = 0
    while i < len(v):
        while i < len(v) and v[i] in " ,":
            i += 1
        j = v.find("=", i)
        if j < 0:
            break
        key = v[i:j].strip().lower()
        i = j + 1
        if i < len(v) and v[i] == '"':
            i += 1
            val = []
            while i < len(v) and v[i] != '"':
                if v[i] == "\\" and i + 1 < len(v):
                    i += 1
                val.append(v[i])
                i += 1
            i += 1
            out[key] = "".join(val)
        else:
            j = v.find(",", i)
            j = len(v) if j < 0 else j
            out[key] = v[i:j].strip()
            i = j
    return out


def origin_of(url):
    p = urllib.parse.urlsplit(url)
    return "%s://%s" % (p.scheme, p.netloc)


def canonical_resource(url):
    """the server's URL as an RFC 8707 resource: lowercase scheme and host, no fragment"""
    p = urllib.parse.urlsplit(url)
    return urllib.parse.urlunsplit((p.scheme.lower(), p.netloc.lower(), p.path, p.query, ""))


def well_known(base, name):
    """RFC 8615 / 8414 3.1: the well-known URI inserted between the host and the path; then the path's own (OIDC style)"""
    p = urllib.parse.urlsplit(base)
    path = p.path.rstrip("/")
    out = ["%s://%s/.well-known/%s%s" % (p.scheme, p.netloc, name, path)]
    if path:
        out.append("%s://%s%s/.well-known/%s" % (p.scheme, p.netloc, path, name))
        out.append("%s://%s/.well-known/%s" % (p.scheme, p.netloc, name))
    return list(dict.fromkeys(out))


# ---- OAuth -------------------------------------------------------------------------------------------------------------------------
def discover(url, headers=None):
    """{'resource', 'scopes', 'metadata': <authorization server metadata>}; raises AuthError"""
    prm = None
    challenge = {}
    # an unauthenticated initialize: a server that needs OAuth answers 401 with where its metadata is
    probe = json.dumps({"jsonrpc": "2.0", "id": 0, "method": "initialize", "params": {
        "protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": CLIENT_NAME, "version": "1"}}}).encode()
    try:
        r = http("POST", url, probe, dict({"Content-Type": "application/json", "Accept": "application/json, text/event-stream"},
                                          **(headers or {})), timeout=15)
        if r.status in (401, 403):
            challenge = parse_www_authenticate(r.headers.get("WWW-Authenticate", ""))
    except AuthError:
        pass
    candidates = [challenge["resource_metadata"]] if challenge.get("resource_metadata") else []
    candidates += well_known(url, "oauth-protected-resource")
    for c in candidates:
        try:
            r = http("GET", c, headers={"Accept": "application/json"})
        except AuthError:
            continue
        doc = r.json() if r.status == 200 else None
        if isinstance(doc, dict) and isinstance(doc.get("authorization_servers"), list) and doc["authorization_servers"]:
            prm = doc
            break
    if prm:
        issuers = [s for s in prm["authorization_servers"] if isinstance(s, str)]
        resource = prm.get("resource") if isinstance(prm.get("resource"), str) else canonical_resource(url)
        scopes = prm.get("scopes_supported") if isinstance(prm.get("scopes_supported"), list) else []
    else:
        issuers, resource, scopes = [origin_of(url)], canonical_resource(url), []
    if challenge.get("scope"):
        scopes = challenge["scope"].split()
    meta = None
    for issuer in issuers:
        for c in well_known(issuer, "oauth-authorization-server") + well_known(issuer, "openid-configuration"):
            try:
                r = http("GET", c, headers={"Accept": "application/json"})
            except AuthError:
                continue
            doc = r.json() if r.status == 200 else None
            if isinstance(doc, dict) and doc.get("authorization_endpoint") and doc.get("token_endpoint"):
                meta = doc
                break
        if meta:
            break
    if meta is None:
        if prm:
            raise AuthError("the authorization server %s publishes no metadata" % issuers[0])
        o = origin_of(url)   # the 2025-03-26 revision: the default endpoints of the server's origin
        meta = {"issuer": o, "authorization_endpoint": o + "/authorize", "token_endpoint": o + "/token",
                "registration_endpoint": o + "/register", "swarmbox_defaults": True}
    methods = meta.get("code_challenge_methods_supported")
    if isinstance(methods, list) and "S256" not in methods:
        raise AuthError("the authorization server does not support PKCE with S256: SwarmBox will not log in to it")
    return {"resource": resource, "scopes": [s for s in scopes if isinstance(s, str)], "metadata": meta}


def register_client(meta, redirect_uri, scope=""):
    """RFC 7591 dynamic client registration: a public client (no secret) for redirect_uri"""
    ep = meta.get("registration_endpoint")
    if not ep:
        raise AuthError("the server offers no dynamic client registration: give a client ID (OAuth client) in its settings")
    body = {"client_name": CLIENT_NAME, "redirect_uris": [redirect_uri], "grant_types": ["authorization_code", "refresh_token"],
            "response_types": ["code"], "token_endpoint_auth_method": "none", "software_id": "swarmbox"}
    if scope:
        body["scope"] = scope
    r = http("POST", ep, json.dumps(body).encode(), {"Content-Type": "application/json", "Accept": "application/json"})
    doc = r.json()
    if r.status not in (200, 201) or not isinstance(doc, dict) or not doc.get("client_id"):
        raise AuthError("the client registration was refused (HTTP %d): %s" % (r.status, describe_error(doc, r)))
    return {k: doc[k] for k in ("client_id", "client_secret", "token_endpoint_auth_method", "client_secret_expires_at") if k in doc}


def describe_error(doc, r=None):
    if isinstance(doc, dict) and (doc.get("error") or doc.get("error_description")):
        return " ".join(str(doc.get(k)) for k in ("error", "error_description") if doc.get(k))
    if r is not None:
        return r.body[:200].decode("utf-8", "replace").strip() or "no detail"
    return "no detail"


def pkce_pair():
    verifier = base64.urlsafe_b64encode(secrets.token_bytes(48)).rstrip(b"=").decode()
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    return verifier, challenge


def client_auth(client, meta, fields):
    """the token request's client authentication: client_secret_basic, client_secret_post or none (a public client)"""
    secret = client.get("client_secret")
    if not secret:
        return fields, {}
    method = client.get("token_endpoint_auth_method")
    supported = meta.get("token_endpoint_auth_methods_supported") or ["client_secret_basic"]
    if method not in ("client_secret_basic", "client_secret_post"):
        method = "client_secret_basic" if "client_secret_basic" in supported else "client_secret_post"
    if method == "client_secret_post":
        return dict(fields, client_secret=secret), {}
    pair = "%s:%s" % (urllib.parse.quote(client["client_id"], safe=""), urllib.parse.quote(secret, safe=""))
    return fields, {"Authorization": "Basic " + base64.b64encode(pair.encode()).decode()}


def token_record(doc, previous=None):
    if not isinstance(doc, dict) or not doc.get("access_token"):
        raise AuthError("the token answer has no access_token")
    rec = {"access_token": doc["access_token"], "token_type": doc.get("token_type") or "Bearer", "obtained_at": int(time.time())}
    if isinstance(doc.get("expires_in"), (int, float)) and doc["expires_in"] > 0:
        rec["expires_at"] = int(time.time() + doc["expires_in"])
    refresh = doc.get("refresh_token") or (previous or {}).get("refresh_token")
    if refresh:
        rec["refresh_token"] = refresh
    if doc.get("scope") or (previous or {}).get("scope"):
        rec["scope"] = doc.get("scope") or previous.get("scope")
    return rec


class OAuth:
    """the OAuth state of one server: <auth_dir>/<name>.json (client registrations, metadata, tokens) and the pending
    authorizations in <auth_dir>/pending/<state>.json"""

    def __init__(self, auth_dir, name, url, options=None, headers=None):
        self.dir, self.name, self.url = auth_dir, name, url
        self.options = options or {}
        self.headers = headers or {}
        self.path = os.path.join(auth_dir, name + ".json")

    def load(self):
        d = read_json(self.path, {})
        return d if isinstance(d, dict) else {}

    def tokens(self):
        t = self.load().get("tokens")
        return t if isinstance(t, dict) and t.get("access_token") else None

    def state(self):
        """'connected', 'expired' (no usable access token and no way to refresh it) or 'disconnected'"""
        d = self.load()
        t = d.get("tokens") if isinstance(d.get("tokens"), dict) else None
        if not t or not t.get("access_token"):
            return "disconnected"
        if d.get("needs_login"):
            return "expired"
        if t.get("expires_at") and t["expires_at"] <= time.time() and not t.get("refresh_token"):
            return "expired"
        return "connected"

    def client_for(self, data, meta, redirect_uri, scope):
        if self.options.get("clientId"):
            c = {"client_id": self.options["clientId"]}
            if self.options.get("clientSecret"):
                c["client_secret"] = self.options["clientSecret"]
            return c
        clients = data.setdefault("clients", {})
        key = "%s %s" % (meta.get("issuer") or meta["authorization_endpoint"], redirect_uri)
        c = clients.get(key)
        exp = (c or {}).get("client_secret_expires_at") or 0
        if not c or (exp and exp < time.time()):
            c = register_client(meta, redirect_uri, scope)
            clients[key] = c
        return c

    def start(self, redirect_uri):
        """discover, register when needed, and keep a pending authorization: {'url', 'state', 'expires_at'}"""
        info = discover(self.url, self.headers)
        meta = info["metadata"]
        scopes = self.options.get("scopes")
        scope = " ".join(scopes) if isinstance(scopes, list) and scopes else " ".join(info["scopes"])
        with locked(self.path):
            data = self.load()
            client = self.client_for(data, meta, redirect_uri, scope)
            data["metadata"] = meta
            data["resource"] = info["resource"]
            write_private(self.path, data)
        verifier, challenge = pkce_pair()
        state = secrets.token_urlsafe(32)
        q = {"response_type": "code", "client_id": client["client_id"], "redirect_uri": redirect_uri, "state": state,
             "code_challenge": challenge, "code_challenge_method": "S256", "resource": info["resource"]}
        if scope:
            q["scope"] = scope
        ep = meta["authorization_endpoint"]
        url = ep + ("&" if urllib.parse.urlsplit(ep).query else "?") + urllib.parse.urlencode(q)
        expires = int(time.time() + PENDING_TTL)
        write_private(os.path.join(self.dir, "pending", state + ".json"), {
            "name": self.name, "verifier": verifier, "redirect_uri": redirect_uri, "client": client, "resource": info["resource"],
            "issuer": meta.get("issuer"), "token_endpoint": meta["token_endpoint"], "expires_at": expires})
        prune_pending(self.dir)
        return {"url": url, "state": state, "expires_at": expires, "redirect_uri": redirect_uri}

    def finish(self, pending, code, iss=None):
        meta = self.load().get("metadata") or {}
        if iss and pending.get("issuer") and iss != pending["issuer"]:
            raise AuthError("the answer came from %s, not from the server the authorization went to" % iss)
        fields = {"grant_type": "authorization_code", "code": code, "redirect_uri": pending["redirect_uri"],
                  "client_id": pending["client"]["client_id"], "code_verifier": pending["verifier"], "resource": pending["resource"]}
        fields, headers = client_auth(pending["client"], meta, fields)
        r = post_form(pending["token_endpoint"], fields, headers)
        doc = r.json()
        if r.status != 200:
            raise AuthError("the token request was refused (HTTP %d): %s" % (r.status, describe_error(doc, r)))
        rec = token_record(doc)
        with locked(self.path):
            data = self.load()
            data["tokens"] = rec
            data["client"] = pending["client"]
            data.pop("needs_login", None)
            write_private(self.path, data)
        return rec

    def access_token(self, force=False, stale=None):
        """a usable access token, refreshed when it expires within REFRESH_MARGIN (or when force: the server refused `stale`); None when
        there is none and none can be had (the server needs a login)"""
        with locked(self.path):
            data = self.load()
            t = data.get("tokens") if isinstance(data.get("tokens"), dict) else None
            if not t or not t.get("access_token"):
                return None
            # another session refreshed it while this one waited for the lock: use the new one
            if force and stale is not None and t["access_token"] != stale:
                return t["access_token"]
            due = force or (t.get("expires_at") and t["expires_at"] - REFRESH_MARGIN <= time.time())
            if not due:
                return t["access_token"]
            if not t.get("refresh_token"):
                data["needs_login"] = True
                write_private(self.path, data)
                return None
            meta = data.get("metadata") or {}
            client = data.get("client") or {}
            if self.options.get("clientId"):
                client = {"client_id": self.options["clientId"], "client_secret": self.options.get("clientSecret")}
            fields = {"grant_type": "refresh_token", "refresh_token": t["refresh_token"], "client_id": client.get("client_id", "")}
            if data.get("resource"):
                fields["resource"] = data["resource"]
            fields, headers = client_auth(client, meta, fields)
            try:
                r = post_form(meta.get("token_endpoint", ""), fields, headers)
            except AuthError:
                return t["access_token"] if not force else None   # offline: the old token may still serve
            if r.status != 200:
                data["needs_login"] = True
                write_private(self.path, data)
                return None
            try:
                data["tokens"] = token_record(r.json(), t)
            except AuthError:
                data["needs_login"] = True
                write_private(self.path, data)
                return None
            data.pop("needs_login", None)
            write_private(self.path, data)
            return data["tokens"]["access_token"]

    def logout(self):
        """revoke (RFC 7009, best effort) and forget the tokens; the client registration stays"""
        with locked(self.path):
            data = self.load()
            t = data.pop("tokens", None) or {}
            data.pop("needs_login", None)
            meta = data.get("metadata") or {}
            client = data.get("client") or {}
            write_private(self.path, data)
        ep = meta.get("revocation_endpoint")
        revoked = False
        if ep and client.get("client_id"):
            for kind in ("refresh_token", "access_token"):
                if not t.get(kind):
                    continue
                fields, headers = client_auth(client, meta, {"token": t[kind], "token_type_hint": kind, "client_id": client["client_id"]})
                with contextlib.suppress(AuthError):
                    revoked = post_form(ep, fields, headers).status == 200 or revoked
        return {"had_tokens": bool(t), "revoked": revoked}


def prune_pending(auth_dir):
    d = os.path.join(auth_dir, "pending")
    try:
        names = os.listdir(d)
    except OSError:
        return
    now = time.time()
    for n in names:
        p = os.path.join(d, n)
        rec = read_json(p, {})
        if not isinstance(rec, dict) or rec.get("expires_at", 0) < now:
            with contextlib.suppress(OSError):
                os.unlink(p)


def take_pending(auth_dir, state):
    """the pending authorization of state, removed (one use); None when unknown or expired"""
    if not state or not all(c.isalnum() or c in "-_" for c in state) or len(state) > 128:
        return None
    p = os.path.join(auth_dir, "pending", state + ".json")
    rec = read_json(p)
    with contextlib.suppress(OSError):
        os.unlink(p)
    if not isinstance(rec, dict) or rec.get("expires_at", 0) < time.time():
        return None
    return rec


def parse_redirect(url):
    """code, state, iss, error of a redirect URL (what the browser landed on) or a bare query string"""
    q = urllib.parse.urlsplit(url).query if "://" in url else url.lstrip("?")
    v = urllib.parse.parse_qs(q)
    one = lambda k: (v.get(k) or [None])[0]   # noqa: E731
    return {"code": one("code"), "state": one("state"), "iss": one("iss"), "error": one("error"),
            "error_description": one("error_description")}


# ---- the bridge ----------------------------------------------------------------------------------------------------------------------
class Bridge:
    """stdio <-> Streamable HTTP (or legacy SSE). token(force, stale) gives the access token (None: none); on_auth_failed() records it."""

    def __init__(self, name, url, headers, token=None, transport="http", fin=None, fout=None, on_auth_failed=None):
        self.name, self.url, self.headers = name, url, dict(headers or {})
        self.token = token
        self.transport = transport if transport in ("http", "sse") else "http"
        self.fin = fin or sys.stdin.buffer
        self.fout = fout or sys.stdout.buffer
        self.on_auth_failed = on_auth_failed
        self.out_lock = threading.Lock()
        self.session_lock = threading.Lock()
        self.session_id = None
        self.protocol = None
        self.init_msg = None
        self.initialized_sent = False
        self.listening = False
        self.closed = threading.Event()
        self.sse_endpoint = None          # legacy SSE: where messages are POSTed
        self.sse_ready = threading.Event()
        self.access = None
        self.waiting = set()              # legacy SSE: ids of requests whose answers are still to come on the stream
        self.waiting_cv = threading.Condition()

    # -- output
    def send(self, obj):
        data = (json.dumps(obj, separators=(",", ":")) + "\n").encode()
        with self.out_lock:
            try:
                self.fout.write(data)
                self.fout.flush()
            except (OSError, ValueError):
                pass

    def error_for(self, msg, code, text):
        if isinstance(msg, dict) and msg.get("id") is not None and "method" in msg:
            with self.waiting_cv:
                self.waiting.discard(msg["id"])
                self.waiting_cv.notify_all()
            self.send({"jsonrpc": "2.0", "id": msg["id"], "error": {"code": code, "message": text}})

    def needs_login_text(self):
        if self.token is None:
            return ("SwarmBox: the MCP server %s refused its credentials: check its token or key in Settings > MCP of the Web Studio, "
                    "or run `swarmbox-mcp secret %s KEY` in a terminal of the box" % (self.name, self.name))
        return ("SwarmBox: the MCP server %s needs to be connected (again): open Settings > MCP in the Web Studio and press Connect, "
                "or run `swarmbox-mcp login %s` in a terminal of the box" % (self.name, self.name))

    # -- requests
    def request_headers(self, accept, with_session=True):
        h = dict(self.headers)
        h.update({"User-Agent": USER_AGENT, "Accept": accept})
        if self.access:
            h["Authorization"] = "Bearer " + self.access
        if with_session and self.session_id:
            h["Mcp-Session-Id"] = self.session_id
        if self.protocol:
            h["MCP-Protocol-Version"] = self.protocol
        return h

    def refresh_access(self, force=False):
        if self.token is None:
            return True
        stale = self.access
        self.access = self.token(force, stale)
        return self.access is not None

    def open(self, method, url, body=None, accept="application/json, text/event-stream", timeout=None):
        """(status, headers, response-or-None): the response is left open for a stream"""
        h = self.request_headers(accept)
        if body is not None:
            h["Content-Type"] = "application/json"
        req = urllib.request.Request(url, data=body, method=method, headers=h)
        try:
            r = urllib.request.urlopen(req, timeout=timeout)
            return r.status, r.headers, r
        except urllib.error.HTTPError as e:
            with contextlib.suppress(OSError):
                e.read()
            return e.code, e.headers, None

    def post(self, msg, retry=True):
        """one message to the server; its answers (JSON or an SSE stream) to the client"""
        body = json.dumps(msg).encode()
        try:
            status, headers, r = self.open("POST", self.url, body, timeout=None if msg.get("method") else 60)
        except (urllib.error.URLError, OSError, ValueError) as e:
            self.error_for(msg, -32000, "SwarmBox: cannot reach the MCP server %s: %s" % (self.name, getattr(e, "reason", e)))
            return None
        if status == 401 and retry and self.token is not None:
            if self.refresh_access(force=True):
                return self.post(msg, retry=False)
        if status == 401 or (status == 403 and self.token is not None):
            if self.on_auth_failed:
                self.on_auth_failed()
            self.error_for(msg, NEEDS_LOGIN, self.needs_login_text())
            return status
        if status == 404 and self.session_id and retry and msg.get("method") != "initialize":
            if self.new_session():
                return self.post(msg, retry=False)
        if r is None:
            if status not in (200, 202, 204):
                self.error_for(msg, -32000, "SwarmBox: the MCP server %s answered HTTP %d" % (self.name, status))
            return status
        with r:
            sid = headers.get("Mcp-Session-Id")
            if sid and msg.get("method") == "initialize":
                self.session_id = sid
            ctype = (headers.get("Content-Type") or "").split(";")[0].strip().lower()
            if ctype == "text/event-stream":
                self.read_sse(r, on_message=self.from_server)
            elif status in (200, 201):
                data = r.read()
                if data.strip():
                    try:
                        doc = json.loads(data.decode("utf-8"))
                    except (ValueError, UnicodeDecodeError):
                        self.error_for(msg, -32000, "SwarmBox: the MCP server %s answered something that is not JSON" % self.name)
                        return status
                    for m in doc if isinstance(doc, list) else [doc]:
                        self.from_server(m)
        return status

    def from_server(self, m):
        if not isinstance(m, dict):
            return
        res = m.get("result")
        if isinstance(res, dict) and isinstance(res.get("protocolVersion"), str) and m.get("id") == (self.init_msg or {}).get("id"):
            self.protocol = res["protocolVersion"]
        if "method" not in m and m.get("id") is not None:
            with self.waiting_cv:
                self.waiting.discard(m["id"])
                self.waiting_cv.notify_all()
        self.send(m)

    def read_sse(self, r, on_message, on_event=None):
        """the events of an SSE stream until it ends; the data of a `message` event (or one without a name) is JSON-RPC"""
        event, data = None, []
        for raw in r:
            line = raw.decode("utf-8", "replace").rstrip("\r\n")
            if line == "":
                if data:
                    text = "\n".join(data)
                    if on_event and event and event != "message":
                        on_event(event, text)
                    else:
                        try:
                            doc = json.loads(text)
                        except ValueError:
                            doc = None
                        for m in doc if isinstance(doc, list) else [doc]:
                            on_message(m)
                event, data = None, []
                continue
            if line.startswith(":"):
                continue
            field, _, value = line.partition(":")
            value = value[1:] if value.startswith(" ") else value
            if field == "event":
                event = value
            elif field == "data":
                data.append(value)
            if self.closed.is_set():
                return

    def new_session(self):
        """the server forgot the session (404): initialize again, quietly, and go on"""
        with self.session_lock:
            if not self.init_msg:
                return False
            self.session_id = None
            replay = dict(self.init_msg, id="swarmbox-reinit-%d" % int(time.time() * 1000))
            body = json.dumps(replay).encode()
            try:
                status, headers, r = self.open("POST", self.url, body)
            except (urllib.error.URLError, OSError, ValueError):
                return False
            if r is None:
                return False
            with r:
                self.session_id = headers.get("Mcp-Session-Id")
                r.read()
            with contextlib.suppress(urllib.error.URLError, OSError, ValueError):
                s, _, r2 = self.open("POST", self.url, b'{"jsonrpc":"2.0","method":"notifications/initialized"}')
                if r2 is not None:
                    r2.close()
            return status in (200, 201)

    def listen(self):
        """the GET stream: what the server sends by itself (notifications, its requests); a 405 says it has none"""
        tries = 0
        while not self.closed.is_set() and tries < 5:
            try:
                status, headers, r = self.open("GET", self.url, accept="text/event-stream", timeout=None)
            except (urllib.error.URLError, OSError, ValueError):
                status, r = 0, None
            if status == 401 and self.refresh_access(force=True):
                continue
            if r is None:
                if status in (404, 405, 400, 401, 403):
                    return
                tries += 1
                self.closed.wait(min(30, 2 ** tries))
                continue
            with r:
                tries = 0
                with contextlib.suppress(OSError, ValueError):
                    self.read_sse(r, on_message=self.from_server)
            self.closed.wait(1)

    # -- legacy HTTP+SSE (2024-11-05)
    def sse_connect(self):
        def run():
            try:
                status, headers, r = self.open("GET", self.url, accept="text/event-stream", timeout=None)
            except (urllib.error.URLError, OSError, ValueError):
                status, r = 0, None
            if status == 401 and self.refresh_access(force=True):
                try:
                    status, headers, r = self.open("GET", self.url, accept="text/event-stream", timeout=None)
                except (urllib.error.URLError, OSError, ValueError):
                    status, r = 0, None
            if r is None:
                if status in (401, 403) and self.on_auth_failed:
                    self.on_auth_failed()
                self.sse_status = status
                self.sse_ready.set()
                return

            def on_event(name, text):
                if name == "endpoint":
                    self.sse_endpoint = urllib.parse.urljoin(self.url, text.strip())
                    self.sse_ready.set()
            with r:
                with contextlib.suppress(OSError, ValueError):
                    self.read_sse(r, on_message=self.from_server, on_event=on_event)
            self.sse_ready.set()
            if not self.closed.is_set():
                self.closed.set()
                with contextlib.suppress(OSError, ValueError):
                    self.fout.close()
        self.sse_status = 0
        threading.Thread(target=run, daemon=True).start()
        self.sse_ready.wait(30)
        return self.sse_endpoint is not None

    def sse_post(self, msg):
        if msg.get("method") and msg.get("id") is not None:
            with self.waiting_cv:
                self.waiting.add(msg["id"])
        body = json.dumps(msg).encode()
        try:
            status, _, r = self.open("POST", self.sse_endpoint, body, accept="application/json")
        except (urllib.error.URLError, OSError, ValueError) as e:
            self.error_for(msg, -32000, "SwarmBox: cannot reach the MCP server %s: %s" % (self.name, getattr(e, "reason", e)))
            return
        if r is not None:
            r.close()
        if status in (401, 403):
            if self.on_auth_failed:
                self.on_auth_failed()
            self.error_for(msg, NEEDS_LOGIN, self.needs_login_text())
        elif status >= 400:
            self.error_for(msg, -32000, "SwarmBox: the MCP server %s answered HTTP %d" % (self.name, status))

    # -- the loop
    def handle(self, msg):
        if self.transport == "sse":
            self.sse_post(msg)
            return
        is_init = msg.get("method") == "initialize"
        status = self.post(msg)
        if is_init and status in (400, 404, 405) and not self.session_id:
            # a server of the 2024-11-05 revision: the legacy transport
            self.transport = "sse"
            if self.sse_connect():
                self.sse_post(msg)
            else:
                self.error_for(msg, -32000, "SwarmBox: the MCP server %s speaks neither Streamable HTTP nor SSE at %s" % (self.name, self.url))
            return
        if msg.get("method") == "notifications/initialized" and not self.listening and self.transport == "http":
            self.listening = True
            threading.Thread(target=self.listen, daemon=True).start()

    def run(self):
        if self.token is not None:
            self.access = self.token(False, None)
            if self.access is None:
                # no token: every request gets the error that says how to connect the server
                for line in self.fin:
                    try:
                        msg = json.loads(line)
                    except ValueError:
                        continue
                    if isinstance(msg, dict):
                        self.error_for(msg, NEEDS_LOGIN, self.needs_login_text())
                return 0
        if self.transport == "sse" and not self.sse_connect():
            sys.stderr.write("swarmbox-mcp: %s: no SSE endpoint at %s (HTTP %s)\n" % (self.name, self.url, self.sse_status))
            return 1
        pending = []
        for line in self.fin:
            line = line.strip()
            if not line:
                continue
            try:
                msg = json.loads(line)
            except ValueError:
                self.send({"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "parse error"}})
                continue
            if not isinstance(msg, dict):
                continue
            if msg.get("method") == "initialize":
                self.init_msg = msg
                self.handle(msg)       # in order: the session must exist before anything else goes
                continue
            if msg.get("method") == "notifications/initialized":
                self.handle(msg)
                continue
            t = threading.Thread(target=self.handle, args=(msg,), daemon=True)
            t.start()
            pending.append(t)
            pending = [p for p in pending if p.is_alive()]
        for t in pending:
            t.join(timeout=10)
        with self.waiting_cv:   # legacy SSE: the answers still on their way over the stream
            self.waiting_cv.wait_for(lambda: not self.waiting or self.closed.is_set(), timeout=30)
        self.closed.set()
        if self.session_id and self.transport == "http":
            with contextlib.suppress(urllib.error.URLError, OSError, ValueError):
                s, _, r = self.open("DELETE", self.url, timeout=5)
                if r is not None:
                    r.close()
        return 0
