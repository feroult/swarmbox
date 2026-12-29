"""Links in the Studio's terminal under a finger, in headless Chromium at a phone's size: the worktree's blocks over a private
herdr-core (tests/support/studio_support.py, which says why nothing of it reaches the box it runs in).

An agent's tab prints what Claude Code prints: a Markdown link as an OSC 8 hyperlink in blue, a bare path, an https address, and its
input box. A tap on each one opens it, before and after a reload (herdr-core's replay drops where a hyperlink goes: the page takes it
from the agent's transcript), with an answer about a path that comes long after the finger lifted (a tunnel), and brings the keyboard
only on the input box. Each of them, and nothing else, is marked as a link.

Needs SWARMBOX_TEST_REAL=1 and hc, node, chromium, the Studio's node_modules. Run: SWARMBOX_TEST_REAL=1 python3 tests/slow/test_studio_links.py
"""
import json
import os
import re
import sys
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()
PANE = "document.querySelector('#terminal .term-pane.active')"
# the guided tour seen; new browser tabs noted instead of opened; every question about a path answered 400 ms late, as over a tunnel
INIT = """
try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); localStorage.setItem('swarmbox-herdr-auth-dismissed', '1'); } catch (_) {}
window.__opened = [];
window.open = (u) => { window.__opened.push(String(u)); return null; };
const realFetch = window.fetch;
window.fetch = async (...a) => {
  const r = await realFetch(...a);
  if (/files\\/stat|\\/links$/.test(String(a[0]))) await new Promise((ok) => setTimeout(ok, 400));
  return r;
};
"""


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class LinksUnderAFinger(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.stack = s = studio_support.StudioStack(tabs=("alpha",))
        try:
            s.start()
            cls.prepare()
        except BaseException:
            s.stop()
            raise
        cls.addClassCleanup(s.stop)

    @classmethod
    def prepare(cls):
        s = cls.stack
        home = s.env["HOME"]
        out = os.path.join(home, "far", "out")
        os.makedirs(out)
        for name in ("one.md", "two.md", "README.md", "plain.md"):
            with open(os.path.join(out, name), "w") as f:
                f.write("# the file %s\n" % name)
        # the tab's own folder has a README.md too: the link's is the other one
        with open(os.path.join(s.dir, "work", "README.md"), "w") as f:
            f.write("# the wrong file\n")

        def link(label, name):
            return "\x1b]8;id=%s;file://%s/%s\x07\x1b[94m%s\x1b[39m\x1b]8;;\x07" % (name, out, name, label)
        rows = ["Ready.", "  Watch: " + link("README.md", "README.md"), "  Then " + link("before", "one.md") + " and " + link("before", "two.md"),
                "  Path: " + out + "/plain.md", "  Site: https://example.com/x", "  only words here", "", "\u2500" * 50, "\u276f ", "\u2500" * 50]
        cls.rows = {"link": (1, 11), "first": (2, 8), "second": (2, 19), "path": (3, 14), "site": (4, 14), "words": (5, 9), "input": (8, 6)}
        cls.plain = [re.sub(r"\x1b\]8;[^\x07]*\x07|\x1b\[[0-9;]*m", "", r) for r in rows]
        with open(os.path.join(s.dir, "work", "show.txt"), "w") as f:
            f.write("\x1b[2J\x1b[H" + "\r\n".join(rows) + "\x1b[9;3H")
        ls = json.loads(s._hc("ls", "--json").stdout.decode())
        terms = ls.get("terminals", ls) if isinstance(ls, dict) else ls
        addr = terms[0].get("address") or terms[0]["id"]
        # the agent: a program in front of the shell (a label alone makes none), that prints when it is told to
        with open(os.path.join(s.dir, "work", "agent.sh"), "w") as f:
            f.write("touch ready\nread -r _\nstty size > size\ncat show.txt\nsleep 600\n")
        for args in (("send", addr, "bash agent.sh"), ("label", addr, "swarmbox.agent=claude")):
            r = s._hc(*args)
            if r.returncode:
                raise studio_support.StackError(r.stderr.decode())
            studio_support.wait_until(lambda: os.path.exists(os.path.join(s.dir, "work", "ready")), 10)
        proj = os.path.join(home, ".claude", "projects", "-w")
        os.makedirs(proj)
        answer = "[README.md](file://%s/README.md), [before](file://%s/one.md) and [before](file://%s/two.md)" % (out, out, out)
        with open(os.path.join(proj, "s.jsonl"), "w") as f:
            f.write(json.dumps({"type": "assistant", "message": {"content": [{"type": "text", "text": answer}]}}) + "\n")
        tabs = os.path.join(s.env["SB_RUN_DIR"], "tabs")
        os.makedirs(tabs, exist_ok=True)
        with open(os.path.join(tabs, addr + ".session.json"), "w") as f:
            json.dump({"transcript_path": os.path.join(proj, "s.jsonl")}, f)
        cls.address = addr

    def open_page(self):
        page = self.stack.browser.new_page(390, 844, True)
        self.addCleanup(page.close)
        page.add_init_script(INIT)
        page.navigate(self.stack.url + "/")
        page.wait_for("!!%s?.querySelector('.xterm-screen') && !%s.classList.contains('hydrating')" % (PANE, PANE), 20, "the terminal")
        time.sleep(1)
        return page

    def tap(self, page, what, hold=0.06):
        """Tap a cell; what it did: the file opened, the browser tabs opened, whether the keyboard's field has the focus."""
        row, col = self.rows[what]
        x, y = page.eval("(() => { const t = %s, r = t.querySelector('.xterm-screen').getBoundingClientRect();"
                         " const [rows, cols] = %s; return [r.x + r.width * (%d + .5) / cols, r.y + r.height * (%d + .5) / rows]; })()"
                         % (PANE, json.dumps(self.size), col, row))
        page.eval("document.activeElement?.blur?.(), window.__opened.length = 0, true")
        page.send("Input.dispatchTouchEvent", {"type": "touchStart", "touchPoints": [{"x": x, "y": y}]})
        time.sleep(hold)
        page.send("Input.dispatchTouchEvent", {"type": "touchEnd", "touchPoints": []})
        time.sleep(0.2)
        keyboard = page.eval("!!document.activeElement?.classList.contains('xterm-helper-textarea')")
        # what it opens can take a moment; a tap that opens nothing is given the time a late answer needs
        studio_support.wait_until(lambda: page.eval("window.__opened.length > 0 || (() => { const b ="
                                                    " document.getElementById('file-drawer-backdrop'); return !b.classList.contains('hidden')"
                                                    " && /the (wrong )?file/.test(b.innerText); })()"), 1.2, 0.1)
        got = page.eval("(() => { const b = document.getElementById('file-drawer-backdrop'), shown = !b.classList.contains('hidden');"
                        " const text = shown ? b.innerText : ''; if (shown) b.querySelector('[data-act=close]').click();"
                        " return { file: (text.match(/the (?:wrong )?file ?\\S*/) || [''])[0], opened: window.__opened.slice() }; })()")
        time.sleep(0.2)
        return dict(got, keyboard=keyboard)

    def marked(self, page):
        """The text under each mark, from its place on the screen."""
        rows, cols = self.size
        marks = page.eval("(() => { const s = %s.querySelector('.xterm-screen').getBoundingClientRect(); return"
                          " [...document.querySelectorAll('.term-pane.active .term-link-mark')].map((e) => { const r = e.getBoundingClientRect();"
                          " return [Math.round((r.y - s.y) / s.height * %d), Math.round((r.x - s.x) / s.width * %d),"
                          " Math.round(r.width / s.width * %d)]; }); })()" % (PANE, rows, cols, cols))
        return sorted(self.plain[y][x:x + w] for y, x, w in marks)

    def check(self, page):
        want = sorted(["README.md", "before", "before", self.plain[3][8:], "https://example.com/x"])
        studio_support.wait_until(lambda: self.marked(page) == want, 5, 0.2)
        self.assertEqual(self.marked(page), want)
        if os.environ.get("SWARMBOX_TEST_SHOTS"):
            page.screenshot(os.path.join(os.environ["SWARMBOX_TEST_SHOTS"], "links-%d.png" % time.time()))
        want = {
            "link": {"file": "the file README.md", "opened": [], "keyboard": False},
            "first": {"file": "the file one.md", "opened": [], "keyboard": False},
            "second": {"file": "the file two.md", "opened": [], "keyboard": False},
            "path": {"file": "the file plain.md", "opened": [], "keyboard": False},
            "site": {"file": "", "opened": ["https://example.com/x"], "keyboard": False},
            "words": {"file": "", "opened": [], "keyboard": False},
            "input": {"file": "", "opened": [], "keyboard": True},
        }
        self.assertEqual({k: self.tap(page, k) for k in want}, want)

    def test_a_tap_opens_a_link_live_and_after_a_reload_and_types_only_in_the_input_box(self):
        page = self.open_page()
        size = os.path.join(self.stack.dir, "work", "size")
        r = self.stack._hc("send", self.address, "go")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue(studio_support.wait_until(lambda: os.path.isfile(size) and os.path.getsize(size), 10), "the tab ran nothing")
        time.sleep(1)
        with open(size) as f:
            self.size = [int(n) for n in f.read().split()]
        with self.subTest("as the agent prints them"):
            self.check(page)
        page.close()
        with self.subTest("after a reload"):
            self.check(self.open_page())


if __name__ == "__main__":
    unittest.main()
