"""For the tests of a block with an API of its own (container/api) as the box runs it: its launcher under its name, and HTTP on its socket."""
import http.client
import os
import shutil
import socket
import tempfile

from helpers import ROOT

AUTHOR = {"client": "cli", "device": None, "actor": None}


class Unix(http.client.HTTPConnection):
    def __init__(self, path):
        http.client.HTTPConnection.__init__(self, "box", timeout=20)
        self.path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(20)
        self.sock.connect(self.path)


def launcher(test, name):
    """swarmbox-NAME as the image has it: the one launcher of the blocks under that name."""
    d = tempfile.mkdtemp(prefix="sbl-", dir="/tmp")
    test.addCleanup(shutil.rmtree, d, True)
    os.symlink(os.path.join(ROOT, "container", "scripts", "swarmbox-block.sh"), os.path.join(d, "swarmbox-" + name))
    return os.path.join(d, "swarmbox-" + name)
