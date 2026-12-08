#!/usr/bin/python3 -S
"""swarmbox-mcp-lazy COMMAND [ARG...]: a stdio MCP server that starts the real one (COMMAND) only when it is needed.

Every agent session starts every MCP server of the box at once, and most sessions never call a tool of most of them: chrome-devtools-mcp
alone holds ~110 MB per session while it waits. This stands in for it at ~5 MB:

  * The discovery requests of a session (`server/discover`, `initialize`, `tools/list` without a cursor) are answered from a cache, one
    answer per exact request (method and params: a new client version or protocol is a new entry); `ping` is answered here once the
    session is initialized, and the `initialized` notification is kept.
  * The first message it cannot answer (a `tools/call`, a request the cache does not have, anything else) starts COMMAND. When the session's
    `initialize` was answered here, it is sent to COMMAND first (its answer is dropped: the session has had one), then `initialized`; then
    that message and every line after it go through, both ways.
  * While COMMAND runs, its answers to those discovery requests fill the cache: the first session of a server, with no cache, runs it at
    once and teaches the next ones. An error is kept only when it is "method not found" (a request of a newer protocol).
  * The cache is one file per (COMMAND line, COMMAND's resolved file and its change time) in $XDG_CACHE_HOME/swarmbox/mcp-lazy (~/.cache):
    an update of the server is a new file.
  * The end of standard input closes COMMAND's input and waits for it (TERM after 5 s); COMMAND that ends ends this, with its status.

Registered by swarmbox-mcp for a server whose config.json says "lazy": true. The standard library only, without site (-S).
"""
import hashlib
import json
import os
import shutil
import signal
import subprocess
import sys
import threading

INIT_ID = "swarmbox-mcp-lazy-initialize"
DISCOVERY = ("server/discover", "initialize", "tools/list")
NOT_FOUND = -32601


def cache_path(argv):
    base = os.environ.get("XDG_CACHE_HOME") or ""
    if not base.startswith("/"):
        base = os.path.join(os.path.expanduser("~"), ".cache")
    exe = shutil.which(argv[0]) or argv[0]
    try:
        real = os.path.realpath(exe)
        mtime = os.stat(real).st_mtime_ns
    except OSError:
        real, mtime = exe, 0
    key = hashlib.sha256(json.dumps([argv, real, mtime]).encode()).hexdigest()[:32]
    return os.path.join(base, "swarmbox", "mcp-lazy", key + ".json")


def signature(msg):
    """the cache key of a discovery request, else None"""
    method = msg.get("method")
    if method not in DISCOVERY or msg.get("id") is None:
        return None
    params = msg.get("params") if isinstance(msg.get("params"), dict) else {}
    if method == "tools/list" and params.get("cursor"):
        return None
    return hashlib.sha256(json.dumps([method, params], sort_keys=True).encode()).hexdigest()[:32]


def read_cache(path):
    try:
        with open(path) as f:
            c = json.load(f)
    except (OSError, ValueError):
        return {}
    return c if isinstance(c, dict) else {}


class Lazy:
    def __init__(self, argv, fin, fout):
        self.argv, self.fin, self.fout = argv, fin, fout
        self.out_lock = threading.Lock()
        self.lock = threading.Lock()       # the cache and the requests to learn: the client's thread and the server's
        self.path = cache_path(argv)
        self.cache = read_cache(self.path)
        self.learn = {}                    # id of a discovery request sent to the server -> its signature
        self.proc = None
        self.init_req = None               # the session's initialize, when it was answered here (sent again to a server started later)
        self.initialized = False
        self.drop_id = None

    # ---- output to the client
    def send(self, obj):
        self.write((json.dumps(obj, separators=(",", ":")) + "\n").encode())

    def write(self, data):
        with self.out_lock:
            try:
                self.fout.write(data)
                self.fout.flush()
            except (OSError, ValueError):
                pass

    # ---- the real server
    def start(self):
        self.proc = subprocess.Popen(self.argv, stdin=subprocess.PIPE, stdout=subprocess.PIPE, bufsize=0)
        if self.init_req is not None:      # the session had its initialize from the cache: the server needs it too, before anything else
            self.drop_id = INIT_ID
        threading.Thread(target=self.pump, daemon=True).start()
        if self.init_req is not None:
            self.to_server(json.dumps(dict(self.init_req, id=INIT_ID)).encode())
            if self.initialized:
                self.to_server(b'{"jsonrpc":"2.0","method":"notifications/initialized"}')

    def to_server(self, line):
        try:
            self.proc.stdin.write(line if line.endswith(b"\n") else line + b"\n")
            self.proc.stdin.flush()
        except (OSError, ValueError):
            pass

    def keep(self, msg):
        """an answer of the server: into the cache when it answers a discovery request"""
        with self.lock:
            sig = self.learn.pop(msg.get("id"), None)
            if sig is None:
                return
            if isinstance(msg.get("result"), dict):
                entry = {"result": msg["result"]}
            elif isinstance(msg.get("error"), dict) and msg["error"].get("code") == NOT_FOUND:
                entry = {"error": msg["error"]}
            else:
                return
            self.cache[sig] = entry
            try:
                os.makedirs(os.path.dirname(self.path), mode=0o700, exist_ok=True)
                tmp = "%s.%d.tmp" % (self.path, os.getpid())
                with open(tmp, "w") as f:
                    json.dump(dict(read_cache(self.path), **self.cache), f)
                os.replace(tmp, self.path)
            except OSError:
                pass

    def pump(self):
        """the server's lines to the client, but the answer to a replayed initialize. When the server ends, this ends with its status,
        as the server alone would have."""
        for line in self.proc.stdout:
            if self.drop_id is not None or self.learn:
                try:
                    msg = json.loads(line)
                except ValueError:
                    msg = None
                if isinstance(msg, dict) and "method" not in msg:
                    if self.drop_id is not None and msg.get("id") == self.drop_id:
                        self.drop_id = None
                        continue
                    self.keep(msg)
            self.write(line)
        rc = self.proc.wait()
        os._exit(rc if rc >= 0 else 128 - rc)

    # ---- the client's lines
    def from_client(self, line):
        try:
            msg = json.loads(line)
        except ValueError:
            msg = None
        if not isinstance(msg, dict):
            msg = {}
        sig = signature(msg)
        if self.proc is None:
            method, rid = msg.get("method"), msg.get("id")
            with self.lock:
                hit = self.cache.get(sig) if sig else None
            if isinstance(hit, dict) and ("result" in hit or "error" in hit):
                if method == "initialize":
                    self.init_req = msg
                self.send(dict(hit, jsonrpc="2.0", id=rid))
                return
            if self.init_req is not None:
                if method == "notifications/initialized":
                    self.initialized = True
                    return
                if method == "ping" and rid is not None:
                    self.send({"jsonrpc": "2.0", "id": rid, "result": {}})
                    return
                if isinstance(method, str) and method.startswith("notifications/"):
                    return                 # nothing to cancel or report to a server that does not run
            self.start()
        if sig:
            with self.lock:
                self.learn[msg.get("id")] = sig
        self.to_server(line)

    def run(self):
        while True:
            line = self.fin.readline()
            if not line:
                break
            if line.strip():
                self.from_client(line)
        if self.proc is None:
            return 0
        try:
            self.proc.stdin.close()
        except OSError:
            pass
        try:
            rc = self.proc.wait(5)
        except subprocess.TimeoutExpired:
            self.proc.terminate()
            try:
                rc = self.proc.wait(5)
            except subprocess.TimeoutExpired:
                self.proc.kill()
                rc = self.proc.wait()
        return rc if rc >= 0 else 128 - rc


def main(argv):
    if argv[:1] in (["--help"], ["-h"], ["help"]):
        sys.stdout.write(__doc__)
        return 0
    if argv[:1] and argv[0].startswith("-"):
        sys.stderr.write("swarmbox-mcp-lazy: unknown option %s (see swarmbox-mcp-lazy --help)\n" % argv[0])
        return 2
    if not argv:
        sys.stderr.write("usage: swarmbox-mcp-lazy COMMAND [ARG...] (see swarmbox-mcp-lazy --help)\n")
        return 2
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)
    fin = open(sys.stdin.fileno(), "rb", closefd=False)
    fout = open(sys.stdout.fileno(), "wb", buffering=0, closefd=False)
    try:
        return Lazy(argv, fin, fout).run()
    except KeyboardInterrupt:
        return 130


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
