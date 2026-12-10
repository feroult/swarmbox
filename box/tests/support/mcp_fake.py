"""A fake remote MCP server with its OAuth authorization server, for the tests of swarmbox-mcp (docs/mcp.md). One ThreadingHTTPServer on
127.0.0.1, a random port; nothing leaves the machine.

  FakeRemote(oauth=True, sse=False, discovery="challenge")   a context manager; .url is the MCP endpoint (Streamable HTTP, /mcp),
                                                             .sse_url the legacy HTTP+SSE one (/sse, messages to /messages)
  .approve(auth_url)    what a browser and a person do: checks the authorization request and returns the redirect URL with a code
  .expire_sessions()    the server forgets every session (the next POST with an old Mcp-Session-Id gets 404)
  .revoke_access()      every access token stops working (a 401 on the next request); refresh tokens still work
  .log                  what it received: (method, path, headers, body) tuples

Authorization server: RFC 8414 metadata, RFC 7591 registration, the authorization code with PKCE S256 (checked), `resource`, refresh
tokens rotated at each use (a refresh token used twice is refused, as a strict server does), RFC 7009 revocation. The MCP endpoint
needs a valid access token when oauth is on; its 401 carries WWW-Authenticate with resource_metadata (discovery="challenge") or nothing
(discovery="well-known": the client must find /.well-known/oauth-protected-resource/mcp itself). tools/list answers as SSE when sse=True.
"""
import base64
import hashlib
import json
import queue
import secrets
import threading
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

TOOLS = [{"name": "echo", "description": "say it back", "inputSchema": {"type": "object"}},
         {"name": "add", "description": "add numbers", "inputSchema": {"type": "object"}}]


class FakeRemote:
    def __init__(self, oauth=True, sse=False, discovery="challenge", token_ttl=3600, header_required=None, dcr=True):
        self.oauth, self.sse, self.discovery, self.token_ttl = oauth, sse, discovery, token_ttl
        self.header_required = header_required   # (name, value) the MCP endpoint needs (an API key server)
        self.dcr = dcr
        self.clients, self.codes, self.access, self.refresh = {}, {}, {}, {}
        self.sessions = set()
        self.revoked = []
        self.log = []
        self.lock = threading.Lock()
        self.sse_queues = {}

    # -- lifecycle
    def __enter__(self):
        fake = self

        class H(Handler):
            pass
        H.fake = fake

        class Server(ThreadingHTTPServer):
            request_queue_size = 64   # every agent session of a test at once, on a loaded machine
        self.httpd = Server(("127.0.0.1", 0), H)
        self.httpd.daemon_threads = True
        self.base = "http://127.0.0.1:%d" % self.httpd.server_address[1]
        self.url = self.base + "/mcp"
        self.sse_url = self.base + "/sse"
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()
        return self

    def __exit__(self, *exc):
        for q in list(self.sse_queues.values()):
            q.put(None)
        self.httpd.shutdown()
        self.httpd.server_close()

    # -- what a test does
    def approve(self, auth_url):
        p = urllib.parse.urlsplit(auth_url)
        q = dict(urllib.parse.parse_qsl(p.query))
        assert p.path == "/authorize", auth_url
        assert q["response_type"] == "code" and q["code_challenge_method"] == "S256", q
        assert q["client_id"] in self.clients, "unknown client"
        assert q["redirect_uri"] in self.clients[q["client_id"]]["redirect_uris"], "redirect not registered"
        assert q["resource"] == self.url, q
        code = secrets.token_urlsafe(16)
        self.codes[code] = q
        sep = "&" if "?" in q["redirect_uri"] else "?"
        return q["redirect_uri"] + sep + urllib.parse.urlencode({"code": code, "state": q["state"], "iss": self.base})

    def expire_sessions(self):
        with self.lock:
            self.sessions.clear()

    def revoke_access(self):
        with self.lock:
            self.access.clear()

    def metadata(self):
        m = {"issuer": self.base, "authorization_endpoint": self.base + "/authorize", "token_endpoint": self.base + "/token",
             "revocation_endpoint": self.base + "/revoke", "code_challenge_methods_supported": ["S256"],
             "response_types_supported": ["code"], "grant_types_supported": ["authorization_code", "refresh_token"],
             "token_endpoint_auth_methods_supported": ["none"]}
        if self.dcr:
            m["registration_endpoint"] = self.base + "/register"
        return m

    def issue(self, client_id, scope="mcp"):
        a, r = secrets.token_urlsafe(16), secrets.token_urlsafe(16)
        with self.lock:
            self.access[a] = time.time() + self.token_ttl
            self.refresh[r] = client_id
        return {"access_token": a, "token_type": "Bearer", "expires_in": self.token_ttl, "refresh_token": r, "scope": scope}


class Handler(BaseHTTPRequestHandler):
    fake = None
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(n) if n else b""

    def answer(self, status, obj=None, headers=None, ctype="application/json"):
        data = b"" if obj is None else (obj if isinstance(obj, bytes) else json.dumps(obj).encode())
        self.send_response(status)
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        if data:
            self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def authorized(self):
        f = self.fake
        if f.header_required and self.headers.get(f.header_required[0]) != f.header_required[1]:
            return False
        if not f.oauth:
            return True
        h = self.headers.get("Authorization") or ""
        tok = h[7:] if h.startswith("Bearer ") else ""
        with f.lock:
            exp = f.access.get(tok)
        return bool(exp and exp > time.time())

    def challenge(self):
        hdr = {}
        if self.fake.discovery == "challenge":
            hdr["WWW-Authenticate"] = 'Bearer resource_metadata="%s/.well-known/oauth-protected-resource/mcp", scope="mcp"' % self.fake.base
        self.answer(401, {"error": "invalid_token"}, hdr)

    # -- GET
    def do_GET(self):
        f = self.fake
        f.log.append(("GET", self.path, dict(self.headers), b""))
        path = urllib.parse.urlsplit(self.path).path
        if path == "/.well-known/oauth-protected-resource/mcp":
            return self.answer(200, {"resource": f.url, "authorization_servers": [f.base], "scopes_supported": ["mcp"]})
        if path == "/.well-known/oauth-authorization-server":
            return self.answer(200, f.metadata())
        if path == "/mcp" and f.sse is not None:
            return self.answer(405)
        if path in ("/sse", "/mcp"):
            if not self.authorized():
                return self.challenge()
            sid = secrets.token_hex(8)
            q = queue.Queue()
            f.sse_queues[sid] = q
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-cache")
            self.end_headers()
            self.wfile.write(("event: endpoint\ndata: /messages?session=%s\n\n" % sid).encode())
            self.wfile.flush()
            while True:
                m = q.get()
                if m is None:
                    return
                try:
                    self.wfile.write(("event: message\ndata: %s\n\n" % json.dumps(m)).encode())
                    self.wfile.flush()
                except OSError:
                    return
        return self.answer(404)

    def do_DELETE(self):
        self.fake.log.append(("DELETE", self.path, dict(self.headers), b""))
        with self.fake.lock:
            self.fake.sessions.discard(self.headers.get("Mcp-Session-Id"))
        self.answer(200)

    # -- POST
    def do_POST(self):
        f = self.fake
        raw = self.body()
        f.log.append(("POST", self.path, dict(self.headers), raw))
        p = urllib.parse.urlsplit(self.path)
        if p.path == "/register":
            doc = json.loads(raw)
            cid = "client-" + secrets.token_hex(4)
            f.clients[cid] = doc
            return self.answer(201, dict(doc, client_id=cid))
        if p.path == "/token":
            form = dict(urllib.parse.parse_qsl(raw.decode()))
            if form.get("grant_type") == "authorization_code":
                q = f.codes.pop(form.get("code"), None)
                if not q:
                    return self.answer(400, {"error": "invalid_grant"})
                want = base64.urlsafe_b64encode(hashlib.sha256(form.get("code_verifier", "").encode()).digest()).rstrip(b"=").decode()
                if want != q["code_challenge"] or form.get("redirect_uri") != q["redirect_uri"] or form.get("resource") != f.url:
                    return self.answer(400, {"error": "invalid_grant", "error_description": "PKCE, redirect or resource mismatch"})
                return self.answer(200, f.issue(form["client_id"]))
            if form.get("grant_type") == "refresh_token":
                with f.lock:
                    owner = f.refresh.pop(form.get("refresh_token"), None)
                if not owner:
                    return self.answer(400, {"error": "invalid_grant"})
                return self.answer(200, f.issue(owner))
            return self.answer(400, {"error": "unsupported_grant_type"})
        if p.path == "/revoke":
            form = dict(urllib.parse.parse_qsl(raw.decode()))
            f.revoked.append(form.get("token"))
            with f.lock:
                f.access.pop(form.get("token"), None)
                f.refresh.pop(form.get("token"), None)
            return self.answer(200)
        if p.path == "/messages":
            if not self.authorized():
                return self.challenge()
            q = f.sse_queues.get(dict(urllib.parse.parse_qsl(p.query)).get("session"))
            if q is None:
                return self.answer(404)
            msg = json.loads(raw)
            reply = self.reply(msg)
            self.answer(202)
            if reply is not None:
                q.put(reply)
            return
        if p.path != "/mcp":
            return self.answer(404)
        if f.sse is None:   # a server of the old protocol only: refuses the Streamable HTTP POST
            return self.answer(405)
        if not self.authorized():
            return self.challenge()
        msg = json.loads(raw)
        sid = self.headers.get("Mcp-Session-Id")
        if msg.get("method") == "initialize":
            sid = secrets.token_hex(8)
            with f.lock:
                f.sessions.add(sid)
            return self.answer(200, self.reply(msg), {"Mcp-Session-Id": sid})
        with f.lock:
            known = sid in f.sessions
        if not known:
            return self.answer(404, {"jsonrpc": "2.0", "error": {"code": -32001, "message": "session not found"}})
        reply = self.reply(msg)
        if reply is None:
            return self.answer(202)
        if f.sse and msg.get("method") == "tools/list":
            note = {"jsonrpc": "2.0", "method": "notifications/message", "params": {"level": "info", "data": "listing"}}
            data = ("event: message\ndata: %s\n\nevent: message\ndata: %s\n\n" % (json.dumps(note), json.dumps(reply))).encode()
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
            return
        self.answer(200, reply)

    def reply(self, msg):
        if "id" not in msg or msg.get("method") is None:
            return None
        m = msg["method"]
        if m == "initialize":
            return {"jsonrpc": "2.0", "id": msg["id"], "result": {"protocolVersion": "2025-06-18", "capabilities": {"tools": {}},
                                                                   "serverInfo": {"name": "fake-remote", "version": "1.2.3"}}}
        if m == "tools/list":
            return {"jsonrpc": "2.0", "id": msg["id"], "result": {"tools": TOOLS}}
        if m == "tools/call":
            args = (msg.get("params") or {}).get("arguments") or {}
            return {"jsonrpc": "2.0", "id": msg["id"], "result": {"content": [{"type": "text", "text": json.dumps(args)}]}}
        if m == "ping":
            return {"jsonrpc": "2.0", "id": msg["id"], "result": {}}
        return {"jsonrpc": "2.0", "id": msg["id"], "error": {"code": -32601, "message": "method not found"}}
