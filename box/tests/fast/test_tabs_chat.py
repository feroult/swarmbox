"""swarmbox-tabs with the conversations of the Chat (docs/chat-mode.md): a chat is listed, read, prompted and answered with the commands of a
tab, under the same guards. The command as a process, a fake hc for the terminals, and the real engine with the fake agent.

Run: python3 tests/fast/test_tabs_chat.py
"""
import contextlib
import io
import json
import os
import shutil
import subprocess
import sys
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from chat_support import chat_world  # noqa: E402
from tabs_support import TABS_PATH, FakeHc, InProcessHc, load_module  # noqa: E402


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Chats(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls._mod = load_module()
        cls._real_subprocess = cls._mod.subprocess
        cls._shared_cleanups = []

        class _Holder:
            def addCleanup(self, fn, *a, **kw):
                cls._shared_cleanups.append((fn, a, kw))

            def assertEqual(self, a, b, msg=None):
                if a != b:
                    raise AssertionError(msg or f"{a!r} != {b!r}")

        cls._shared_dir, cls._shared_env = chat_world(_Holder(), SWARMBOX_TEST_FAKE_SLOW_MS="0", SWARMBOX_TEST_FAKE_TOUR_MS="0")

    @classmethod
    def tearDownClass(cls):
        for fn, a, kw in reversed(cls._shared_cleanups):
            fn(*a, **kw)

    def setUp(self):
        self.ft = FakeHc()
        self.addCleanup(self.ft.close)
        self.ft.term("t1", "shell")
        self.ft.save()
        self._shim = InProcessHc(self.ft.bin)
        self._opened_shared = []

    def world(self, **extra):
        if not extra:
            self.dir, self.env = self._shared_dir, self._shared_env
            self.addCleanup(self._close_shared_chats)
            return
        self.dir, self.env = chat_world(self, SWARMBOX_TEST_FAKE_SLOW_MS="0", SWARMBOX_TEST_FAKE_TOUR_MS="0", **extra)

    def _close_shared_chats(self):
        for tab in reversed(self._opened_shared):
            if self.row(tab) is not None:
                self.tabs("close", tab)
        self._opened_shared.clear()

    def tabs(self, *args, stdin=None):
        extra = {k: v for k, v in self.env.items() if k != "PATH"}
        env = self.ft.env(**extra)
        mod = self._mod
        out = io.StringIO()
        saved_env = dict(os.environ)
        saved_stdin = sys.stdin
        mod.subprocess = type("subprocess", (), {
            "run": staticmethod(self._shim.run),
            "Popen": subprocess.Popen,
            "TimeoutExpired": subprocess.TimeoutExpired,
            "DEVNULL": subprocess.DEVNULL,
            "PIPE": subprocess.PIPE,
        })
        try:
            os.environ.clear()
            os.environ.update(env)
            if stdin is not None:
                sys.stdin = io.StringIO(stdin)
            with contextlib.redirect_stdout(out):
                mod.main(list(args))
        finally:
            mod.subprocess = self._real_subprocess
            sys.stdin = saved_stdin
            os.environ.clear()
            os.environ.update(saved_env)
        text = out.getvalue()
        return json.loads(text) if text.strip() else None

    def open(self, *more):
        r = self.tabs("open", "--agent", "demo", "--cwd", self.dir + "/work", "--chat", *more)
        self.assertTrue(r.get("ok"), r)
        if getattr(self, "dir", None) == self._shared_dir:
            self._opened_shared.append(r["tab"])
        return r["tab"]

    def until(self, test, what):
        end = time.monotonic() + 15
        while time.monotonic() < end:
            v = test()
            if v:
                return v
            time.sleep(0.01)
        self.fail("waited for " + what)

    def row(self, tab):
        return next((t for t in self.tabs("list") if t["tab"] == tab), None)

    def state(self, tab, want):
        return self.until(lambda: [r for r in [self.row(tab)] if r and r["status"]["state"] == want], "%s in %s" % (want, tab))[0]

    def test_a_chat_is_listed_prompted_and_read_as_a_tab(self):
        self.world()
        tab = self.open("--title", "The api", "--focus")
        self.assertIn(tab, [t["tab"] for t in self.tabs("list")])      # as a process: test_tabs.py, and what the engine runs below
        self.assertEqual(self.tabs("active")["tab"], tab)
        self.assertEqual(self.tabs("send", tab, "--run", "hello there"), {"ok": True, "tab": tab, "pane": tab, "submitted": True, "verified": True})
        row = self.state(tab, "done")
        self.assertEqual([row["kind"], row["title"], row["agent"], row["dir"], row["index"]], ["chat", "The api", "demo", self.dir + "/work", 2])
        self.assertNotIn("kind", self.row("t1"))
        text = self.tabs("screen", "The api")["text"]
        self.assertIn("> hello there", text)
        self.assertIn("You said: hello there", text)
        # its secrets are taken out like those of a screen
        self.tabs("send", tab, "--run", "the key is sk-" + "a1B2c3D4e5F6g7H8i9J0")
        self.until(lambda: "the key" in self.tabs("screen", tab)["text"], "the message")
        self.assertNotIn("a1B2c3D4e5F6g7H8i9J0", self.tabs("screen", tab)["text"])
        asked = self.tabs("requests", tab)["requests"]
        self.assertEqual([len(asked), asked[0]], [2, "hello there"])
        self.assertNotIn("a1B2c3D4e5F6g7H8i9J0", asked[1])
        self.assertEqual(self.tabs("requests", "t1")["err"], "unsupported")

        self.assertEqual(self.tabs("rename", tab, "Backend")["old_title"], "The api")
        self.assertEqual(self.row(tab)["past_titles"], ["The api"])
        chats = sys.modules["swarmbox_chats"].ChatBackend(self.env["SB_RUN_DIR"], 5, str)
        chats.call("POST", "chats/%s/labels" % tab, {"labels": {"swarmbox.parked": "1"}})
        self.assertIsNone(self.row(tab), "one that is parked is in no tab")
        chats.call("POST", "chats/%s/labels" % tab, {"labels": {"swarmbox.parked": ""}})
        self.assertTrue(self.tabs("close", "Backend")["ok"])
        self.assertIsNone(self.row(tab))

    def test_the_guards_of_a_tab(self):
        self.world()
        tab = self.open()
        self.assertEqual(self.tabs("send", tab, "--run", "/clear")["err"], "slash_refused")
        self.assertEqual(self.tabs("send", tab, "--input", "half a word")["err"], "unsupported")
        self.tabs("send", tab, "--run", "slower")
        self.state(tab, "working")
        self.until(lambda: "1 " in self.tabs("screen", tab)["text"], "slower output")
        self.assertEqual(self.tabs("send", tab, "--run", "and this")["err"], "busy_tab")
        self.assertFalse(self.tabs("send", tab, "--input", "{Esc}")["submitted"])
        self.state(tab, "done")
        self.assertNotIn("the end", self.tabs("screen", tab)["text"])

    def test_an_open_request_is_shown_with_its_options_and_answered(self):
        self.world()
        tab = self.open()
        self.tabs("send", tab, "--run", "ask")
        self.assertIn("make it", self.state(tab, "blocked")["status"]["msg"])
        text = self.tabs("screen", tab)["text"]
        self.assertIn("1. Allow", text)
        self.assertIn("2. Deny", text)
        self.assertEqual(self.tabs("send", tab, "--run", "go on")["err"], "dialog_open")
        self.assertEqual(self.tabs("answer", tab, "7")["err"], "bad_body")
        self.assertTrue(self.tabs("send", tab, "--input", "1{Enter}")["submitted"])
        self.state(tab, "done")
        self.assertIn("It is made.", self.tabs("screen", tab)["text"])
        self.assertEqual(self.tabs("answer", tab, "1")["err"], "bad_body")

        self.tabs("send", tab, "--run", "ask")
        self.state(tab, "blocked")
        self.assertTrue(self.tabs("answer", tab, "no")["ok"])
        self.state(tab, "done")
        self.assertIn("As you wish.", self.tabs("screen", tab)["text"])

        self.tabs("send", tab, "--run", "form")
        self.assertEqual(self.state(tab, "blocked")["status"]["msg"], "Which color?")
        self.assertTrue(self.tabs("answer", tab, "purple, or so")["ok"])
        self.state(tab, "done")
        self.assertIn("purple, or so", self.tabs("screen", tab)["text"])

    def test_a_chat_in_a_terminal_is_its_tab(self):
        """the whole way: the engine opens the terminal with this command, the chat's address leads to it, and the tab says whose it is"""
        self.world(REAL_TABS="1", SWARMBOX_CHAT_TABS_CMD=TABS_PATH, FAKE_HC_STATE=self.ft.state_path, SB_TABS_BIN=self.ft.bin)
        tab = self.open()
        self.tabs("send", tab, "--run", "alpha")
        self.state(tab, "done")
        self.tabs("rename", tab, "Alpha", "--source", "auto")
        import http.client
        import socket
        c = http.client.HTTPConnection("chat")
        c.sock = socket.socket(socket.AF_UNIX)
        c.sock.connect(self.dir + "/run/chat/engine.sock")
        c.request("POST", "/v1/chats/%s/terminal" % tab, body="{}")
        res = json.loads(c.getresponse().read())
        c.close()
        term = self.ft.t(res["tab"])
        self.assertEqual([term["labels"]["swarmbox.chat"], term["cwd"]], [tab, self.dir + "/work"])
        # a name the namer gave is still one it may change
        self.assertEqual([term["labels"]["swarmbox.title"], term["labels"]["swarmbox.title_source"]], ["Alpha", "auto"])
        self.assertRegex(term["argv"][-1], r"^SWARMBOX_WORKTREE_GUARD=0 \S+fake_agent\.mjs --resume s-\d+; exec /bin/bash -l$")
        self.assertEqual([t["tab"] for t in self.tabs("list")], ["t1", res["tab"]])
        self.assertEqual(self.tabs("focus", tab)["tab"], res["tab"])

    def test_no_engine_changes_nothing_for_the_terminals(self):
        self.env = {}
        self.assertEqual([t["tab"] for t in self.tabs("list")], ["t1"])
        self.assertEqual(self.tabs("open", "--agent", "claude", "--chat")["err"], "unsupported")
        os.makedirs(self.ft.dir + "/chat")
        open(self.ft.dir + "/chat/engine.sock", "w").close()       # what an engine that was killed leaves
        self.assertEqual([t["tab"] for t in self.tabs("list")], ["t1"])
        self.assertEqual(self.tabs("screen", "c1")["err"], "backend_error")


if __name__ == "__main__":
    unittest.main(verbosity=2)
