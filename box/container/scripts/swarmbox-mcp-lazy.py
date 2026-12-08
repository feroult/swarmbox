#!/usr/bin/python3 -S
"""swarmbox-mcp-lazy COMMAND [ARG...]: a stdio MCP server that starts the real one (COMMAND) only when it is needed.

Every agent session starts every MCP server of the box at once, and most sessions never call a tool of most of them: chrome-devtools-mcp
alone holds ~110 MB per session while it waits. This stands in for it at ~5 MB:

  * The first session (no cache) runs COMMAND at once and passes every line through both ways; on the way it keeps the server's answers to
    `initialize` and to the first `tools/list` (no cursor) in the cache.
  * A later session gets those two answers from the cache, `ping` answered here, and the `initialized` notification kept. The first message
    it cannot answer (a `tools/call`, anything else) starts COMMAND: the session's own `initialize` is sent to it first (its answer is
    dropped: the session has had one), then `initialized`, then that message and every line after it, both ways, as in the first session.
  * The cache is one file per (COMMAND line, the protocol version the client asks for, COMMAND's resolved file and its change time) in
    $XDG_CACHE_HOME/swarmbox/mcp-lazy (~/.cache): an update of the server makes a new key, so a new first session.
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
LOCAL = ("initialize", "tools/list", "ping")


def cache_dir():
    base = os.environ.get("XDG_CACHE_HOME") or ""
    if not base.startswith("/"):
        base = os.path.join(os.path.expanduser("~"), ".cache")
    return os.path.join(base, "swarmbox", "mcp-lazy")


def cache_key(argv, protocol):
    exe = shutil.which(argv[0]) or argv[0]
    try:
        real = os.path.realpath(exe)
        mtime = os.stat(real).st_mtime_ns
    except OSError:
        real, mtime = exe, 0
    raw = json.dumps([argv, protocol, real, mtime])
    return hashlib.sha256(raw.encode()).hexdigest()[:32]


def read_cache(path):
    try:
        with open(path) as f:
            c = json.load(f)
    except (OSError, ValueError):
        return None
    if isinstance(c, dict) and isinstance(c.get("initialize"), dict) and isinstance(c.get("tools"), dict):
        return c
    return None


def write_cache(path, data):
    try:
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        tmp = "%s.%d.tmp" % (path, os.getpid())
        with open(tmp, "w") as f:
            json.dump(data, f)
        os.replace(tmp, path)
    except OSError:
        pass


class Lazy:
    def __init__(self, argv, fin, fout):
        self.argv, self.fin, self.fout = argv, fin, fout
        self.out_lock = threading.Lock()
        self.proc = None
        self.reader = None
        self.init_req = None           # the client's initialize request (a dict), sent again to a server started later
        self.initialized = False       # the client sent notifications/initialized
        self.cache_path = None
        self.cache = None
        self.learn = {}                # first session: the id of the client's initialize and tools/list -> the cache key to fill
        self.learned = {}
        self.learn_lock = threading.Lock()
        self.learning = False          # the first session, until the cache is written
        self.drop_id = None            # the answer to drop: our initialize of a server started late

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
        self.reader = threading.Thread(target=self.pump, daemon=True)
        self.reader.start()

    def to_server(self, line):
        try:
            self.proc.stdin.write(line if line.endswith(b"\n") else line + b"\n")
            self.proc.stdin.flush()
        except (OSError, ValueError):
            pass

    def pump(self):
        """the server's lines to the client; the answer to our own initialize is dropped, the answers the cache wants are kept. When the
        server ends, this ends with its status, as the server alone would have."""
        for line in self.proc.stdout:
            msg = None
            if self.drop_id is not None or self.learning:
                try:
                    msg = json.loads(line)
                except ValueError:
                    msg = None
            if isinstance(msg, dict) and "method" not in msg:
                rid = msg.get("id")
                if self.drop_id is not None and rid == self.drop_id:
                    self.drop_id = None
                    continue
                with self.learn_lock:
                    if rid in self.learn and isinstance(msg.get("result"), dict):
                        self.learned[self.learn.pop(rid)] = msg["result"]
                        if "initialize" in self.learned and "tools" in self.learned and self.cache_path:
                            write_cache(self.cache_path, dict(self.learned))
                            self.learn.clear()
                            self.learning = False
            self.write(line)
        rc = self.proc.wait()
        os._exit(rc if rc >= 0 else 128 - rc)

    def wake(self):
        """start the server for a session that had the cached answers: its initialize, then initialized, before anything else"""
        self.start()
        req = dict(self.init_req, id=INIT_ID)
        self.drop_id = INIT_ID
        self.to_server(json.dumps(req).encode())
        if self.initialized:
            self.to_server(b'{"jsonrpc":"2.0","method":"notifications/initialized"}')

    # ---- the client's lines
    def from_client(self, line):
        if self.proc is not None:
            self.to_server(line)
            return
        try:
            msg = json.loads(line)
        except ValueError:
            msg = None
        method = msg.get("method") if isinstance(msg, dict) else None
        rid = msg.get("id") if isinstance(msg, dict) else None
        if method == "initialize" and self.init_req is None:
            self.init_req = msg
            params = msg.get("params") if isinstance(msg.get("params"), dict) else {}
            self.cache_path = os.path.join(cache_dir(), cache_key(self.argv, params.get("protocolVersion")) + ".json")
            self.cache = read_cache(self.cache_path)
            if self.cache is None:               # the first session: the real server, now, and the answers it gives are kept
                with self.learn_lock:
                    self.learn[rid] = "initialize"
                    self.learning = True
                self.start()
                self.to_server(line)
                return
            self.send({"jsonrpc": "2.0", "id": rid, "result": self.cache["initialize"]})
            return
        if self.cache is not None:
            if method == "notifications/initialized":
                self.initialized = True
                return
            if method == "tools/list" and not (msg.get("params") or {}).get("cursor"):
                self.send({"jsonrpc": "2.0", "id": rid, "result": self.cache["tools"]})
                return
            if method == "ping" and rid is not None:
                self.send({"jsonrpc": "2.0", "id": rid, "result": {}})
                return
            if method and method.startswith("notifications/"):
                return                            # nothing to cancel or report to a server that does not run
            self.wake()
            self.to_server(line)
            return
        self.to_server(line)                      # before initialize: the server decides (and is started for it)

    def learn_tools(self, line):
        """first session: the id of the first tools/list without a cursor, so that its answer goes to the cache"""
        try:
            msg = json.loads(line)
        except ValueError:
            return
        if isinstance(msg, dict) and msg.get("method") == "tools/list" and not (msg.get("params") or {}).get("cursor"):
            with self.learn_lock:
                if self.learning and "tools" not in self.learn.values() and "tools" not in self.learned:
                    self.learn[msg.get("id")] = "tools"

    def run(self):
        while True:
            line = self.fin.readline()
            if not line:
                break
            if not line.strip():
                continue
            if self.learning:
                self.learn_tools(line)
            if self.proc is None and self.init_req is None and self.cache is None:
                try:
                    first = json.loads(line)
                except ValueError:
                    first = None
                if not (isinstance(first, dict) and first.get("method") == "initialize"):
                    self.start()                  # not an MCP session as expected: the real server answers it
            self.from_client(line)
        return self.end()

    def end(self):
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
