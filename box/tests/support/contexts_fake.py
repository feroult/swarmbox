"""A bots service that only answers what an agent reads first (bots-v1, `contexts`), on the socket where the box has it, for the tests of who starts
agents. Every request and every answer is held to the contract."""
import http.server
import json
import os
import re
import socketserver
import threading
import time

import contract


class _Server(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True


class Contexts:
    """`text`: commit -> the file there is for it, or None. `do`: what happens at an ask: None (what `text` says), wait (the text of the commit is
    written in a moment), behind (the same, with the one before there), and waitforever, behindforever. `asked`, `began`: what it was told."""

    def __init__(self, run_dir, file_of, by="Bot"):
        self.file_of, self.by, self.do, self.asked, self.began, self.looks = file_of, by, None, [], [], 0
        self.done, self.wrong = None, []
        path = os.path.join(run_dir, "bots", "bots.sock")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        fake = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def address_string(self):
                return "box"

            def log_message(self, *a):
                pass

            def do_GET(self):
                self.say(fake.context(re.fullmatch(r"/v1/contexts\?commit=([0-9a-f]{40})", self.path).group(1)), "context")

            def do_POST(self):
                body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                shape, kept, answer = {"/v1/contexts": ("context-ask", fake.asked, fake.ask), "/v1/contexts/began": ("context-began", fake.began, fake.end)}[self.path]
                fake.wrong += contract.errors(shape, body, "bots-v1")
                kept.append({k: v for k, v in body.items() if k != "request"})
                self.say(*answer(body))

            def say(self, obj, shape):
                fake.wrong += contract.errors(shape, obj, "bots-v1")
                data = json.dumps(obj).encode()
                self.send_response(200)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)

        self.server = _Server(path, Handler)
        self.thread = threading.Thread(target=self.server.serve_forever, kwargs={"poll_interval": 0.01}, daemon=True)
        self.thread.start()

    def stop(self):
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(5)
        assert not self.wrong, self.wrong

    def write(self, commit, text):
        path = self.file_of(commit)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as f:
            f.write(text)

    def ask(self, body):
        if self.do in ("behind", "behindforever"):
            self.write(body["commit"], "carried for %s\n" % body["commit"])
        if self.do in ("wait", "behind"):
            self.done = time.monotonic() + 0.08
        return self.context(body["commit"]), "context"

    def context(self, commit):
        self.looks += 1
        writing = self.do is not None
        if self.done and time.monotonic() >= self.done:
            self.write(commit, "written for %s\n" % commit)
            writing = False
        path = self.file_of(commit)
        there = os.path.exists(path)
        return {"state": "writing" if writing else "ready" if there else "none", "by": self.by, "file": {"root": "box", "path": path[1:]} if there else None,
                "repository": "calc", "reason": None if not writing else "behind" if self.do.startswith("behind") else "new"}

    def end(self, body):
        return {"request_id": body["request"]["id"], "thread_id": None, "turn_id": None, "cursor": None, "repeated": False}, "done"
