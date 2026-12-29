"""A TCP proxy that keeps chosen connections open and silent, as a tunnel or a phone's network that lost them does: no answer, no close."""
import re
import select
import socket
import threading


class HoldingProxy:
    """hold: a pattern; a new connection whose path matches it is accepted and never answered (None: none is)."""

    def __init__(self, upstream_port):
        self.upstream_port = upstream_port
        self.hold = None
        self.conns = []
        self._stop = threading.Event()
        self._listener = socket.create_server(("127.0.0.1", 0), backlog=64)
        self._listener.settimeout(0.2)
        self.url = "http://127.0.0.1:%d" % self._listener.getsockname()[1]
        self._threads = [threading.Thread(target=self._accept, daemon=True)]
        self._threads[0].start()

    def close(self):
        self._stop.set()
        for t in list(self._threads):
            t.join(5)
        self._listener.close()

    def freeze(self, pattern):
        """The open connections whose path matches carry nothing from now on."""
        for c in self.conns:
            if re.search(pattern, c["path"]):
                c["silent"] = True

    def opened(self, pattern):
        """How many connections were made to a path that matches."""
        return sum(1 for c in self.conns if re.search(pattern, c["path"]))

    def _accept(self):
        while not self._stop.is_set():
            try:
                client, _ = self._listener.accept()
            except socket.timeout:
                continue
            t = threading.Thread(target=self._serve, args=(client,), daemon=True)
            self._threads.append(t)
            t.start()

    def _serve(self, client):
        with client:
            client.settimeout(5)
            head = b""
            try:
                while b"\r\n\r\n" not in head:
                    data = client.recv(65536)
                    if not data:
                        return
                    head += data
            except OSError:
                return
            path = head.split(b" ")[1].decode("latin-1")
            conn = {"path": path, "silent": bool(self.hold and re.search(self.hold, path))}
            self.conns.append(conn)
            if b"upgrade: websocket" not in head.lower():   # one request a connection, so each is judged by its own path
                head = re.sub(rb"(?i)\r\nconnection: [^\r]*", b"", head).replace(b"\r\n\r\n", b"\r\nConnection: close\r\n\r\n", 1)
            with socket.create_connection(("127.0.0.1", self.upstream_port), timeout=5) as up:
                if not conn["silent"]:
                    up.sendall(head)
                while not self._stop.is_set():
                    if conn["silent"]:
                        self._stop.wait(0.1)
                        continue
                    ready, _, _ = select.select([client, up], [], [], 0.1)
                    if conn["silent"]:
                        continue
                    for s in ready:
                        try:
                            data = s.recv(65536)
                            if not data:
                                return
                            (up if s is client else client).sendall(data)
                        except OSError:
                            return
