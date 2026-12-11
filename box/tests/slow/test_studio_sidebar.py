"""The agent list in the user's order, in the browser (docs/sidebar-order.md, public/app/sidebar-layout.js, tabs.js).

Agents in three git repositories, each a fake `claude` that reports the state the test writes to a file (OSC 7501). The page is driven
through Chromium's own input events: a group dragged by its header and a card moved with Alt+↑ keep their place after a reload and on
the server; closing the first agent moves no group and its repository comes back to the same place; a group collapses to one line; a
card folds and opens again when its tab is opened; a repository's quiet agents fold at once from its head (its icon on hover, its ⋯
menu), and its git signs stay clickable when those actions show on hover; an agent that asks for the user is listed under "For you" and Alt+J goes
to it; a quiet agent's card shows the first line of its last answer, and a press on it opens the tab; Alt+1 opens the first card on
screen.

The stack (tests/support/studio_support.py) shares nothing with the box it runs in. Needs SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh sets
it); skips when hc, node, chromium or node_modules are missing. Screenshots of a failed step go to $SWARMBOX_TEST_SHOTS or a kept
temporary folder named in the failure.
"""
import contextlib
import json
import os
import subprocess
import sys
import tempfile
import unittest
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()
DESK = (1280, 900, False)
KEYS = {"j": ("KeyJ", 74), "1": ("Digit1", 49), "z": ("KeyZ", 90), "ArrowLeft": ("ArrowLeft", 37), "ArrowRight": ("ArrowRight", 39)}
GROUPS = "[...document.querySelectorAll('#sidebar-agents > .repo-group')].map((g) => g.dataset.groupName)"


def js(value):
    return json.dumps(value)


def jsl(value):
    """a list as the string JSON.stringify makes of it, as a JS string literal"""
    return json.dumps(json.dumps(value, separators=(",", ":")))


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class TheAgentList(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.stack = studio_support.StudioStack(tabs=("sh",), hover=True)
        try:
            cls.stack.start()
        except BaseException:
            cls.stack.stop()
            raise
        cls.addClassCleanup(cls.stack.stop)
        home = cls.stack.env["HOME"]
        cls.states = os.path.join(cls.stack.dir, "states")
        os.makedirs(cls.states)
        # the agent: reports the state written to states/<its tab> whenever it changes
        fake = os.path.join(cls.stack.dir, "bin", "claude")
        with open(fake, "w") as f:
            f.write("#!/bin/bash\nf=%s/$HC_TERMINAL_ID\nlast=\nwhile :; do s=$(cat \"$f\" 2>/dev/null || echo idle)\n"
                    "  if [ \"$s\" != \"$last\" ]; then printf '\\033]7501;state=%%s:app=claude-code\\007' \"$s\"; last=$s; fi\n"
                    "  sleep 0.2\ndone\n" % cls.states)
        os.chmod(fake, 0o755)
        with open(os.path.join(home, ".bash_profile"), "w") as f:
            f.write("export PATH=%s\n" % cls.stack.env["PATH"])
        cls.repos = {}
        for name in ("alpha", "beta", "gamma"):
            repo = os.path.join(cls.stack.dir, "work", name)
            os.makedirs(repo)
            subprocess.run(["git", "init", "-q", "-b", "main", repo], check=True, env=cls.stack.env)
            cls.repos[name] = repo
        cls.tabs = {}
        for key, repo in (("a1", "alpha"), ("b1", "beta"), ("g1", "gamma"), ("g2", "gamma")):
            cls.tabs[key] = cls.open_agent(repo)

    @classmethod
    def open_agent(cls, repo):
        before = {t["address"] for t in cls.api("GET", "/api/tabs")["terminals"]}
        cls.api("POST", "/api/tabs", {"preset": "agent", "agent": "claude", "cwd": cls.repos[repo], "worktree_choice": "same",
                                      "context": False})
        tab = studio_support.wait_until(lambda: next((t["address"] for t in cls.api("GET", "/api/tabs")["terminals"]
                                                      if t["address"] not in before), None), 15)
        if not tab:
            raise AssertionError("no agent tab in %s" % repo)
        return tab

    @classmethod
    def api(cls, method, path, body=None):
        req = urllib.request.Request(cls.stack.url + path, method=method, data=json.dumps(body).encode() if body is not None else None,
                                     headers={"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read().decode() or "null")

    @classmethod
    def state(cls, tab, value):
        with open(os.path.join(cls.states, tab), "w") as f:
            f.write(value)

    def setUp(self):
        self.pages = []

    def open(self):
        page = self.stack.browser.new_page(*DESK)
        self.addCleanup(page.close)
        self.pages.append(page)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); } catch (_) {}")
        self.load(page)
        return page

    def load(self, page):
        page.navigate(self.stack.url + "/")
        page.wait_for("document.querySelectorAll('#sidebar-agents > .repo-group').length >= 3", 20, "the repository groups")

    def press(self, page, key, *mods):
        if key in page.KEYS:
            page.key(key, *mods)
            return
        code, vk = KEYS[key]
        m = sum(page.MODS[x] for x in mods)
        base = {"key": key, "code": code, "windowsVirtualKeyCode": vk, "nativeVirtualKeyCode": vk, "modifiers": m}
        page.send("Input.dispatchKeyEvent", dict(base, type="rawKeyDown"))
        page.send("Input.dispatchKeyEvent", dict(base, type="keyUp"))

    def mouse(self, page, kind, x, y, buttons=1):
        page.send("Input.dispatchMouseEvent", {"type": kind, "x": x, "y": y, "button": "left", "buttons": buttons, "clickCount": 1})

    def center(self, page, expr):
        r = page.eval("(() => { const r = (%s).getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2]; })()" % expr)
        return r[0], r[1]

    def click(self, page, expr):
        x, y = self.center(page, expr)
        self.mouse(page, "mousePressed", x, y)
        self.mouse(page, "mouseReleased", x, y, 0)

    def hover_click(self, page, expr):
        """a mouse's click on what shows on hover: it moves there first (a redraw leaves :hover as it was until the mouse moves)"""
        x, y = self.center(page, expr)
        self.mouse(page, "mouseMoved", x - 3, y, 0)
        self.mouse(page, "mouseMoved", x, y, 0)
        self.click(page, expr)

    def card(self, key):
        return "document.querySelector('#sidebar-agents .agent-card[data-row-for=%s]')" % js(self.tabs[key])

    def group(self, name):
        return "[...document.querySelectorAll('#sidebar-agents > .repo-group')].find((g) => g.dataset.groupName === %s)" % js(name)

    @contextlib.contextmanager
    def step(self, page, name):
        """Run one check; when it fails, keep a screenshot of the page and name it in the failure."""
        try:
            yield
        except (AssertionError, studio_support.StackError) as e:
            folder = os.environ.get("SWARMBOX_TEST_SHOTS") or tempfile.mkdtemp(prefix="swarmbox-test-studio-shots-")
            shot = os.path.join(folder, "%s-%s.png" % (self.id().rsplit(".", 1)[-1], name))
            try:
                page.screenshot(shot)
                where = "screenshot: %s" % shot
            except (studio_support.StackError, OSError) as err:
                where = "no screenshot (%s)" % err
            raise AssertionError("%s: %s (%s)" % (name, e, where)) from None
        if os.environ.get("SWARMBOX_TEST_SHOTS"):
            page.screenshot(os.path.join(os.environ["SWARMBOX_TEST_SHOTS"], "sidebar-%s.png" % name))

    def test_1_the_order_is_the_users_and_closing_an_agent_moves_nothing(self):
        page = self.open()
        with self.step(page, "first-order"):
            self.assertEqual(page.eval(GROUPS), ["alpha", "beta", "gamma"])
            accent = page.eval("getComputedStyle(%s).getPropertyValue('--rg-accent')" % self.group("beta"))
        with self.step(page, "drag-group"):
            # gamma's header, pressed and moved above alpha's
            x, y = self.center(page, "%s.querySelector('.repo-group-title')" % self.group("gamma"))
            _, top = self.center(page, "%s.querySelector('.repo-group-title')" % self.group("alpha"))
            self.mouse(page, "mousePressed", x, y)
            for i in range(1, 13):
                self.mouse(page, "mouseMoved", x, y + (top - 20 - y) * i / 12)
            self.mouse(page, "mouseReleased", x, top - 20, 0)
            page.wait_for("JSON.stringify(%s) === %s" % (GROUPS, jsl(["gamma", "alpha", "beta"])), 5, "gamma on top")
            studio_support.wait_until(lambda: self.api("GET", "/api/layout")["layout"]["groups"][0].endswith("/gamma"), 5)
            self.assertTrue(self.api("GET", "/api/layout")["layout"]["groups"][0].endswith("/gamma"))
            self.assertFalse(page.eval("%s.classList.contains('is-collapsed')" % self.group("gamma")), "a drag is no click")
        with self.step(page, "move-card"):
            page.eval("%s.focus()" % self.card("g2"))
            self.press(page, "ArrowUp", "alt")
            page.wait_for("%s.querySelector('.agent-card') === %s" % (self.group("gamma"), self.card("g2")), 5, "g2 first in gamma")
        with self.step(page, "reload-keeps"):
            self.load(page)
            self.assertEqual(page.eval(GROUPS), ["gamma", "alpha", "beta"])
            self.assertTrue(page.eval("%s.querySelector('.agent-card') === %s" % (self.group("gamma"), self.card("g2"))))
        with self.step(page, "alt-1-follows-the-screen"):
            page.eval("document.querySelector('.term-pane.active .xterm-helper-textarea')?.focus()")
            self.press(page, "1", "alt")
            page.wait_for("%s.classList.contains('active')" % self.card("g2"), 5, "Alt+1 opens the first card on screen")
        with self.step(page, "close-keeps-places"):
            self.api("DELETE", "/api/tabs/%s" % self.tabs["a1"])
            page.wait_for("JSON.stringify(%s) === %s" % (GROUPS, jsl(["gamma", "beta"])), 10, "alpha gone, the others in place")
            self.assertEqual(page.eval("getComputedStyle(%s).getPropertyValue('--rg-accent')" % self.group("beta")), accent)
            self.tabs["a1"] = self.open_agent("alpha")
            page.wait_for("JSON.stringify(%s) === %s" % (GROUPS, jsl(["gamma", "alpha", "beta"])), 10, "alpha back in its place")

    def test_2_groups_collapse_and_cards_fold(self):
        page = self.open()
        with self.step(page, "collapse"):
            self.click(page, "%s.querySelector('.repo-group-fold')" % self.group("gamma"))
            page.wait_for("%s.classList.contains('is-collapsed')" % self.group("gamma"), 5, "gamma collapsed")
            self.assertEqual(page.eval("%s.querySelectorAll('.agent-card').length" % self.group("gamma")), 0)
            self.assertEqual(page.eval("%s.querySelectorAll('.repo-group-faces .px-mini').length" % self.group("gamma")), 2)
            self.load(page)
            self.assertTrue(page.eval("%s.classList.contains('is-collapsed')" % self.group("gamma")), "kept after a reload")
            self.click(page, "%s.querySelector('.repo-group-sum')" % self.group("gamma"))
            page.wait_for("!%s.classList.contains('is-collapsed')" % self.group("gamma"), 5, "gamma open again")
        with self.step(page, "fold-card"):
            page.eval("%s.focus()" % self.card("b1"))
            self.press(page, "ArrowLeft")
            page.wait_for("%s.classList.contains('is-folded')" % self.card("b1"), 5, "b1 folded")
            want = {self.card_key("b1"): True}
            studio_support.wait_until(lambda: self.api("GET", "/api/layout")["layout"]["folded"] == want, 5)
            self.assertEqual(self.api("GET", "/api/layout")["layout"]["folded"], want, "the fold is kept by the server")
            self.assertLess(page.eval("%s.getBoundingClientRect().height" % self.card("b1")), 48)
            self.press(page, "z", "ctrl")
            page.wait_for("!%s.classList.contains('is-folded')" % self.card("b1"), 5, "Ctrl+Z opens it again")
            self.click(page, "%s.querySelector('.agent-card-fold')" % self.card("b1"))
            page.wait_for("%s.classList.contains('is-folded')" % self.card("b1"), 5, "its button folds it")
            self.click(page, "%s.querySelector('.agent-card-name')" % self.card("b1"))
            page.wait_for("%s.classList.contains('active') && !%s.classList.contains('is-folded')" % (self.card("b1"), self.card("b1")),
                          5, "opening its tab opens the card")
        head = "%s.querySelector('.repo-group-head')" % self.group("gamma")
        folded = "[...%s.querySelectorAll('.agent-card.is-folded')].length" % self.group("gamma")
        with self.step(page, "git-signs-stay-clickable-on-hover"):
            # a sign as the repository's git status draws it (this stack runs no git scan): it must stay where it is, under the
            # pointer, when the actions come
            page.eval("(() => { const b = document.createElement('button'); b.type = 'button'; b.className = 'repo-main-pill is-dirty';"
                      " b.textContent = '●1'; b.onclick = () => { window.__signClicked = true; };"
                      " %s.querySelector('.repo-group-sig').appendChild(b); })()" % head)
            sign = "%s.querySelector('.repo-group-sig .repo-main-pill')" % head
            hov = "getComputedStyle(%s.querySelector('.repo-group-hov')).display" % head
            self.mouse(page, "mouseMoved", 5, 5, 0)
            page.wait_for("%s === 'none'" % hov, 5, "no actions at rest")
            before = page.eval("(%s).getBoundingClientRect().left" % sign)
            x, y = self.center(page, "%s.querySelector('.repo-group-title')" % head)
            self.mouse(page, "mouseMoved", x, y, 0)
            page.wait_for("%s === 'flex'" % hov, 5, "the actions on hover")
            self.assertLessEqual(page.eval("%s.querySelector('.repo-group-hov').getBoundingClientRect().right" % head),
                                 page.eval("(%s).getBoundingClientRect().left" % sign), "before the signs")
            self.assertEqual(page.eval("(%s).getBoundingClientRect().left" % sign), before, "the sign does not move under the pointer")
            self.hover_click(page, sign)
            self.assertTrue(page.eval("window.__signClicked === true"), "a click on a sign reaches it on hover")
            self.assertEqual(page.eval("%s.querySelector('.repo-fold-quiet').title" % head), "Fold 2 quiet agents")
        with self.step(page, "fold-the-quiet-ones"):
            self.hover_click(page, "%s.querySelector('.repo-fold-quiet')" % head)
            page.wait_for("%s === 2" % folded, 5, "gamma's two quiet agents folded")
            self.assertFalse(page.eval("%s.classList.contains('is-folded')" % self.card("b1")), "another repository is untouched")
            self.press(page, "z", "ctrl")
            page.wait_for("%s === 0" % folded, 5, "Ctrl+Z opens both")
            self.hover_click(page, "%s.querySelector('.repo-more-btn')" % head)
            page.wait_for("!!document.querySelector('.card-ctx-menu')", 5, "gamma's menu")
            page.eval("[...document.querySelectorAll('.card-ctx-menu .card-ctx-item')].find((b) => b.textContent.startsWith('Fold the quiet ones')).click()")
            page.wait_for("%s === 2" % folded, 5, "folded from the menu")
            self.hover_click(page, "%s.querySelector('.repo-more-btn')" % head)
            page.wait_for("!!document.querySelector('.card-ctx-menu')", 5, "gamma's menu again")
            self.assertTrue(page.eval("[...document.querySelectorAll('.card-ctx-menu .card-ctx-item')].find((b) => b.textContent.startsWith('Fold the quiet ones')).disabled"),
                            "nothing left to fold")
            page.eval("[...document.querySelectorAll('.card-ctx-menu .card-ctx-item')].find((b) => b.textContent.startsWith('Unfold every agent')).click()")
            page.wait_for("%s === 0" % folded, 5, "unfolded from the menu")
            self.assertTrue(studio_support.wait_until(lambda: self.api("GET", "/api/layout")["layout"]["folded"] == {}, 5), "and on the server")

    def card_key(self, key):
        t = next(t for t in self.api("GET", "/api/tabs")["terminals"] if t["address"] == self.tabs[key])
        return "%s@%s" % (t["address"], t.get("created_ms") or 0)

    def test_3_what_waits_on_you_and_the_last_answer(self):
        page = self.open()
        with self.step(page, "for-you"):
            self.click(page, "%s.querySelector('.agent-card-name')" % self.card("b1"))
            page.wait_for("%s.classList.contains('active')" % self.card("b1"), 5, "b1 open")
            self.state(self.tabs["g1"], "blocked")
            page.wait_for("document.querySelector('.attn-row[data-kind=needs]')?.dataset.attnFor === %s" % js(self.tabs["g1"]), 10,
                          "g1 under For you")
            page.eval("document.querySelector('.term-pane.active .xterm-helper-textarea')?.focus()")
            self.press(page, "j", "alt")
            page.wait_for("%s.classList.contains('active')" % self.card("g1"), 5, "Alt+J opens it")
            self.state(self.tabs["g1"], "working")
            page.wait_for("!document.querySelector('.attn-list')", 10, "nothing waits")
        with self.step(page, "last-answer"):
            proj = os.path.join(self.stack.env["HOME"], ".claude", "projects", "-beta")
            os.makedirs(proj, exist_ok=True)
            transcript = os.path.join(proj, "s.jsonl")
            answer = "Done: the parser is fixed.\nAll 42 tests pass; the fix is in parse.py."
            with open(transcript, "w") as f:
                f.write(json.dumps({"type": "user", "message": {"role": "user", "content": "fix the parser"}}) + "\n")
                f.write(json.dumps({"type": "assistant", "message": {"content": [{"type": "text", "text": answer}]}}) + "\n")
            tabs_dir = os.path.join(self.stack.env["SB_RUN_DIR"], "tabs")
            os.makedirs(tabs_dir, exist_ok=True)
            with open(os.path.join(tabs_dir, "%s.session.json" % self.tabs["b1"]), "w") as f:
                json.dump({"transcript_path": transcript}, f)
            self.state(self.tabs["b1"], "working")
            self.assertTrue(studio_support.wait_until(lambda: self.status_of("b1") == "working", 10), "b1 works")
            self.state(self.tabs["b1"], "done")
            reply = "%s.querySelector('.agent-card-reply')" % self.card("b1")
            page.wait_for("(%s)?.textContent === %s" % (reply, js(answer.split("\n")[0])), 15, "the answer's first line on b1's card")
            self.assertEqual(page.eval("getComputedStyle(%s).whiteSpace" % reply), "nowrap")
            self.assertIn(self.tabs["b1"], [r.get("attnFor") for r in page.eval(
                "[...document.querySelectorAll('.attn-row')].map((r) => ({ attnFor: r.dataset.attnFor }))")], "a new answer is listed")
            self.click(page, reply)
            page.wait_for("%s.classList.contains('active')" % self.card("b1"), 5, "a press on the answer opens the tab")

    def test_4_on_a_phone_a_rows_menu_moves_it_and_its_repository(self):
        page = self.stack.browser.new_page(390, 844, True)
        self.addCleanup(page.close)
        self.pages.append(page)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); } catch (_) {}")
        page.navigate(self.stack.url + "/")
        page.wait_for("!!document.getElementById('btn-mobile-switcher')", 20, "the phone's switcher")
        rows = "[...document.querySelectorAll('.ms-group[data-group]')].map((g) => g.dataset.groupName)"
        with self.step(page, "phone-sheet"):
            page.eval("document.getElementById('btn-mobile-switcher').click()")
            page.wait_for("%s.length >= 3" % rows, 10, "the sheet's groups")
            title = "document.getElementById('sessions-sheet-title')"
            page.wait_for("document.activeElement === %s" % title, 5, "the sheet's heading takes the focus (a screen reader reads it)")
            self.assertEqual(page.eval("getComputedStyle(%s).outlineStyle" % title), "none", "with no ring: it is no control")
            last = page.eval("%s.at(-1)" % rows)
            page.eval("document.querySelectorAll('.ms-group[data-group]')[%s].querySelector('.ms-row .ms-act-btn').click()"
                      % (page.eval("%s.length" % rows) - 1))
            page.wait_for("!!document.querySelector('.card-ctx-menu')", 5, "the row's menu")
            page.eval("[...document.querySelectorAll('.card-ctx-menu .card-ctx-item')].find((b) => b.textContent === %s).click()"
                      % js("Move %s to the top" % last))
            page.wait_for("%s[0] === %s" % (rows, js(last)), 5, "the repository on top")
            self.assertTrue(studio_support.wait_until(
                lambda: self.api("GET", "/api/layout")["layout"]["groups"][0].endswith("/" + last), 5), "kept by the server")
        row = "document.querySelector('.ms-row[data-row-for=%s]')" % js(self.tabs["b1"])
        with self.step(page, "phone-answer-line"):
            page.wait_for("!!(%s)?.querySelector('.agent-card-reply')" % row, 10, "b1's answer on its row")
            self.assertEqual(page.eval("(%s).querySelector('.agent-card-reply').textContent" % row), "Done: the parser is fixed.")
            self.assertTrue(page.eval("!document.querySelector('.reply-sheet')"), "no sheet of its own")
            page.eval("(%s).querySelector('.agent-card-reply').click()" % row)
            self.assertTrue(studio_support.wait_until(lambda: page.eval(
                "!!document.querySelector('.agent-card.active[data-row-for=%s]')" % js(self.tabs["b1"])), 5), "a press on it opens b1")

    def status_of(self, key):
        t = next((t for t in self.api("GET", "/api/tabs")["terminals"] if t["address"] == self.tabs[key]), None)
        return ((t or {}).get("status") or {}).get("state")

    def tearDown(self):
        for page in self.pages:
            self.assertEqual([e for e in page.errors if "/voice/health" not in e], [], "the page had no errors")


if __name__ == "__main__":
    unittest.main()
