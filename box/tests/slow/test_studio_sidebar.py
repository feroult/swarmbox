"""The agent list in the user's order, in the browser (docs/sidebar-order.md, web/app/sidebar-layout.js, tabs.js).

Agents in three git repositories, each a fake `claude` that reports the state the test writes to a file (OSC 7501). The page is driven
through Chromium's own input events: a project dragged by its tile and a card moved with Alt+↑ keep their place after a reload and on
the server; closing the first agent moves no group and its repository comes back to the same place; a project's tile opens
its menu, and a collapsed project is one line; an agent is one line that keeps its places on hover; the tide: the density (All, Tide,
Focus), a quiet agent sleeps in its place after the minutes, nothing changes while the pointer is on the list, with Focus the dock wakes
its project (with Undo) and Alt+W wakes every one; the list by state; a card the user reads for a moment starts its clock again; an agent that asks for the user is listed in the Inbox and Alt+J goes
to it, ✓✓ marks the new answers read; a quiet agent's card shows the first line of its last answer, and a press on it opens the tab;
Alt+1 opens the first card on screen. On a phone, the drawer shows who sleeps (z on an idle agent, zZz on a doze and in the dock) and
slides what the tide moves, what it moved while closed once it opens.

The tide runs on minutes: the page's clock is moved forward (Date.now plus window.__shift) instead of waiting.

The stack (tests/support/studio_support.py) shares nothing with the box it runs in. Needs SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh sets
it); skips when hc, node, chromium or node_modules are missing. Screenshots of a failed step go to $SWARMBOX_TEST_SHOTS or a kept
temporary folder named in the failure.
"""
import contextlib
import base64
import json
import os
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()
DESK = (1280, 900, False)
KEYS = {"j": ("KeyJ", 74), "w": ("KeyW", 87), "1": ("Digit1", 49), "z": ("KeyZ", 90), "ArrowLeft": ("ArrowLeft", 37), "ArrowRight": ("ArrowRight", 39)}
CHOICES = {"fold_after_min": 15, "density": "tide", "group_by": "project"}   # those of a new box
GROUPS = "[...document.querySelectorAll('#sidebar-agents > .repo-group')].map((g) => g.dataset.groupName)"


def js(value):
    return json.dumps(value)


def jsl(value):
    """a list as the string JSON.stringify makes of it, as a JS string literal"""
    return json.dumps(json.dumps(value, separators=(",", ":")))


class AgentListCase(unittest.TestCase):
    """The stack, its repositories and fake agents, and the ways to drive a page; no test of its own."""
    HOVER = True

    @classmethod
    def setUpClass(cls):
        cls.stack = studio_support.StudioStack(tabs=("sh",), hover=cls.HOVER)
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
        return cls.stack.open("claude", cls.repos[repo])["tab"]

    @classmethod
    def state(cls, tab, value):
        with open(os.path.join(cls.states, tab), "w") as f:
            f.write(value)

    def setUp(self):
        self.pages = []
        self.addCleanup(self.as_it_was)   # once the pages are closed

    def as_it_was(self):
        """The agents quiet and the list's own choices for the next test, also when this one stopped halfway: one failure is one failure."""
        for tab in os.listdir(self.states):
            self.state(tab, "idle")
        kept = self.stack.layout()
        if kept and (kept["prefs"] != CHOICES or kept["collapsed"]):
            self.stack.choose(collapsed=[], **CHOICES)

    def open(self):
        page = self.stack.browser.new_page(*DESK)
        self.addCleanup(page.close)
        self.pages.append(page)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); } catch (_) {}")
        # the tide's clock, moved forward by the test (window.__shift, ms)
        page.add_init_script("(() => { const real = Date.now.bind(Date); window.__shift = 0; Date.now = () => real() + window.__shift; })()")
        self.load(page)
        return page

    def load(self, page):
        page.navigate(self.stack.url + "/")
        page.wait_for("document.querySelectorAll('#sidebar-agents > .repo-group').length >= 3", 20, "the repository groups")

    def served(self, page, key):
        """the server names this tab as the open one: until then the page keeps to its own switch, but only for 1.2 s of its clock, which
        a test moves by minutes"""
        page.wait_for("import('/app/state.js').then((m) => m.state.lastServerActive === %s && m.state.activeId === %s)"
                      % (js(self.tabs[key]), js(self.tabs[key])), 10, "%s open for the server too" % key)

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
        return page.center(expr)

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

    @staticmethod
    def row_of(tab):
        return "document.querySelector('#sidebar-agents .agent-card[data-row-for=\"%s\"]')" % tab

    def group(self, name):
        return "[...document.querySelectorAll('#sidebar-agents > .repo-group')].find((g) => g.dataset.groupName === %s)" % js(name)

    @contextlib.contextmanager
    def step(self, page, name):
        """Run one check; when it fails, keep a screenshot of the page and name it in the failure."""
        try:
            yield
        except (AssertionError, studio_support.StackError) as e:
            folder = os.environ.get("SWARMBOX_TEST_SHOTS") or os.environ.get("SWARMBOX_TEST_FAILED_SHOTS") or tempfile.mkdtemp(prefix="swarmbox-test-studio-shots-")
            shot = os.path.join(folder, "%s-%s.png" % (self.id().rsplit(".", 1)[-1], name))
            try:
                page.screenshot(shot)
                where = "screenshot: %s" % shot
            except (studio_support.StackError, OSError) as err:
                where = "no screenshot (%s)" % err
            raise AssertionError("%s: %s (%s)" % (name, e, where)) from None
        if os.environ.get("SWARMBOX_TEST_SHOTS"):
            with contextlib.suppress(AssertionError, studio_support.StackError):
                self.settle(page)
            page.screenshot(os.path.join(os.environ["SWARMBOX_TEST_SHOTS"], "sidebar-%s.png" % name))

    def settle(self, page):
        """the list's slides done (what the tide moved slides into place): a place measured now is where it stays"""
        page.wait_for("document.getAnimations().filter((a) => !(a instanceof CSSAnimation) && !(a instanceof CSSTransition)"
                      " && a.playState === 'running' && a.effect && a.effect.target"
                      " && a.effect.target.closest && a.effect.target.closest('#sidebar-agents') && a.effect.getKeyframes()"
                      ".some((k) => k.transform)).length === 0", 5, "the list still")

    def away(self, page):
        """the mouse off the agent list (over the terminal): the tide catches up a moment later"""
        self.mouse(page, "mouseMoved", 900, 500, 0)

    def card_key(self, key):
        return self.stack.session_at(self.tabs[key])

    def status_of(self, key):
        t = next((s for s in self.stack.screens() if s["tab"] == self.tabs[key]), None)
        return ((t or {}).get("status") or {}).get("state")

    def tearDown(self):
        for page in self.pages:
            self.assertEqual([e for e in page.errors if "/voice/v1" not in e], [], "the page had no errors")


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class TheAgentList(AgentListCase):
    def test_1_the_order_is_the_users_and_closing_an_agent_moves_nothing(self):
        page = self.open()
        with self.step(page, "first-order"):
            self.assertEqual(page.eval(GROUPS), ["alpha", "beta", "gamma"])
            accent = page.eval("getComputedStyle(%s).getPropertyValue('--rg-accent')" % self.group("beta"))
        with self.step(page, "drag-group"):
            # gamma's tile, pressed and moved above alpha's
            x, y = self.center(page, "%s.querySelector('.proj-tile')" % self.group("gamma"))
            _, top = self.center(page, "%s.querySelector('.proj-tile')" % self.group("alpha"))
            self.mouse(page, "mousePressed", x, y)
            for i in range(1, 13):
                self.mouse(page, "mouseMoved", x, y + (top - 20 - y) * i / 12)
            self.mouse(page, "mouseReleased", x, top - 20, 0)
            page.wait_for("JSON.stringify(%s) === %s" % (GROUPS, jsl(["gamma", "alpha", "beta"])), 5, "gamma on top")
            studio_support.wait_until(lambda: self.stack.layout()["groups"][0].endswith("/gamma"), 5)
            self.assertTrue(self.stack.layout()["groups"][0].endswith("/gamma"))
            self.assertFalse(page.eval("%s.classList.contains('is-collapsed')" % self.group("gamma")), "a drag is no click")
            self.assertTrue(page.eval("!document.querySelector('.card-ctx-menu')"), "nor opens the menu of the project")
        with self.step(page, "move-card"):
            page.eval("%s.focus()" % self.card("g2"))
            self.press(page, "ArrowUp", "alt")
            page.wait_for("%s.querySelector('.agent-card') === %s" % (self.group("gamma"), self.card("g2")), 5, "g2 first in gamma")
            g2 = self.card_key("g2")
            self.assertTrue(studio_support.wait_until(lambda: any(v[:1] == [g2] for v in self.stack.layout()["cards"].values()), studio_support.PATIENCE_S),
                            "the server has the move")
        with self.step(page, "reload-keeps"):
            self.load(page)
            self.assertEqual(page.eval(GROUPS), ["gamma", "alpha", "beta"])
            self.assertTrue(page.eval("%s.querySelector('.agent-card') === %s" % (self.group("gamma"), self.card("g2"))))
        with self.step(page, "alt-1-follows-the-screen"):
            page.eval("document.querySelector('.term-pane.active .xterm-helper-textarea')?.focus()")
            self.press(page, "1", "alt")
            page.wait_for("%s.classList.contains('active')" % self.card("g2"), 5, "Alt+1 opens the first card on screen")
        with self.step(page, "close-keeps-places"):
            self.stack.do(self.tabs["a1"], "close")
            page.wait_for("JSON.stringify(%s) === %s" % (GROUPS, jsl(["gamma", "beta"])), 10, "alpha gone, the others in place")
            self.assertEqual(page.eval("getComputedStyle(%s).getPropertyValue('--rg-accent')" % self.group("beta")), accent)
            self.tabs["a1"] = self.open_agent("alpha")
            page.wait_for("JSON.stringify(%s) === %s" % (GROUPS, jsl(["gamma", "alpha", "beta"])), 10, "alpha back in its place")

    def test_2_projects_collapse_and_quiet_agents_sleep(self):
        page = self.open()
        with self.step(page, "collapse"):
            # its tile opens the menu of the project, and leaves the open tab alone
            opened = page.eval("document.querySelector('#sidebar-agents .agent-card.active')?.dataset.rowFor || ''")
            tile = "%s.querySelector('.proj-tile')" % self.group("gamma")
            self.click(page, tile)
            page.wait_for("!!document.querySelector('.card-ctx-menu')", 5, "the menu of the project")
            self.assertEqual(page.eval("document.querySelector('.card-ctx-head').textContent"), "gamma")
            self.assertEqual(page.eval("document.querySelector('#sidebar-agents .agent-card.active')?.dataset.rowFor || ''"), opened)
            page.eval("import('/app/state.js').then((m) => { m.state.summaries = { ...m.state.summaries, x: { text: 'y' } }; }).then(() => import('/app/tabs.js')).then((m) => { m.renderTabs(true); return true; })")
            self.click(page, tile)
            page.wait_for("!document.querySelector('.card-ctx-menu')", 5, "a second press closes it, after a redraw of the list too")
            self.click(page, tile)
            page.eval("[...document.querySelectorAll('.card-ctx-item')].find((b) => b.textContent.startsWith('Collapse the project')).click()")
            page.wait_for("%s.classList.contains('is-collapsed')" % self.group("gamma"), 5, "gamma collapsed")
            self.assertEqual(page.eval("%s.querySelectorAll('.agent-card').length" % self.group("gamma")), 0)
            self.load(page)
            self.assertTrue(page.eval("%s.classList.contains('is-collapsed')" % self.group("gamma")), "kept after a reload")
            self.click(page, "%s.querySelector('.repo-group-title')" % self.group("gamma"))
            page.wait_for("!%s.classList.contains('is-collapsed')" % self.group("gamma"), 5, "a click on its line opens it")
        with self.step(page, "collapse-by-keyboard"):
            page.eval("%s.focus()" % self.card("g2"))
            self.press(page, "ArrowLeft")
            fold = "%s.querySelector('.repo-group-fold')" % self.group("gamma")
            page.wait_for("!!(%s) && document.activeElement === %s" % (fold, fold), 5, "← on an agent collapses its project, the focus on its line")
            self.press(page, "ArrowRight")
            page.wait_for("!%s.classList.contains('is-collapsed') && %s.contains(document.activeElement)" % (self.group("gamma"), self.group("gamma")), 5,
                          "→ opens it, the focus on its first agent")
        with self.step(page, "a-row-holds-still-on-hover"):
            self.click(page, "%s.querySelector('.agent-card-name')" % self.card("b1"))
            page.wait_for("%s.classList.contains('active')" % self.card("b1"), 5, "b1 open")
            card = self.card("b1")
            box = "((e) => { const r = e.getBoundingClientRect(); return [Math.round(r.left), Math.round(r.top), r.height]; })"
            places = "[%s(%s), %s(%s.querySelector('.agent-card-name')), %s(%s.querySelector('.pixel-stage'))]" % (box, card, box, card, box, card)
            self.away(page)
            rest = page.eval(places)
            self.assertEqual(rest[0][2], 36, "one line")
            x, y = self.center(page, "%s.querySelector('.agent-card-name')" % card)
            self.mouse(page, "mouseMoved", x, y, 0)
            page.wait_for("getComputedStyle(%s.querySelector('.agent-card-top-acts')).opacity === '1'" % card, 5, "⋯ and ✕ on hover")
            self.assertEqual(page.eval(places), rest, "the row, its name and its avatar do not move on hover")
            self.assertEqual(page.eval("[...%s.querySelector('.agent-card-top-acts').children].map((b) => b.className)" % card),
                             ["agent-card-more", "agent-card-close"])
        with self.step(page, "the-scrollbar-shows-while-it-scrolls"):
            thumb = "getComputedStyle(document.querySelector('.sidebar-body'), '::-webkit-scrollbar-thumb').backgroundColor"
            self.assertEqual(page.eval(thumb), "rgba(0, 0, 0, 0)")
            page.eval("document.querySelector('.sidebar-body').dispatchEvent(new Event('scroll')), true")
            self.assertNotEqual(page.eval(thumb), "rgba(0, 0, 0, 0)")
            page.wait_for("%s === 'rgba(0, 0, 0, 0)'" % thumb, 5, "gone a moment later")
        gamma_dock = "%s.querySelectorAll('.repo-dock-face').length" % self.group("gamma")
        gamma_doze = "%s.querySelectorAll('.agent-card.is-folded[data-tide=auto]').length" % self.group("gamma")
        asleep = "document.querySelectorAll('#sidebar-agents .repo-dock-face, #sidebar-agents .agent-card.is-folded[data-tide=auto]').length"

        def show(what):
            """one choice of the list's menu, beside the search"""
            self.click(page, "document.getElementById('btn-list-view')")
            page.wait_for("!!document.querySelector('.card-ctx-item[data-density]')", 5, "the menu of the list")
            page.eval("document.querySelector('.card-ctx-item[%s]').click()" % what)
        with self.step(page, "density"):
            # b1 is the open tab; the others are quiet
            self.assertTrue(page.eval("%s.classList.contains('active')" % self.card("b1")))
            show("data-density=focus")
            page.wait_for("%s === 2" % gamma_dock, 5, "Focus: gamma's quiet agents in its dock")
            self.assertTrue(page.eval("!!%s" % self.card("b1")), "the open tab stays a card")
            self.assertTrue(page.eval("!!document.querySelector('.tide-wake-all')"), "sleepers in two repositories: wake all")
            self.assertTrue(studio_support.wait_until(lambda: self.stack.layout()["prefs"]["density"] == "focus", studio_support.PATIENCE_S),
                            "kept by the server")
            show("data-density=all")
            page.wait_for("%s === 0" % asleep, 5, "All: every card whole")
            show("data-density=tide")
            self.assertTrue(studio_support.wait_until(lambda: self.stack.layout()["prefs"]["density"] == "tide", studio_support.PATIENCE_S))
        with self.step(page, "nothing-changes-under-the-pointer"):
            self.stack.choose(fold_after_min=5)
            page.wait_for("import('/app/state.js').then((m) => m.state.layout.prefs.fold_after_min === 5)", 5, "the page has the new minutes")
            x, y = self.center(page, "%s.querySelector('.agent-card-name')" % self.card("b1"))
            self.mouse(page, "mouseMoved", x, y, 0)
            page.eval("window.__shift = 17 * 60000")
            self.state(self.tabs["a1"], "working")  # a redraw while the pointer is on the list
            page.wait_for("%s.dataset.axis === 'working'" % self.card("a1"), 10, "the list was drawn again")
            self.assertEqual(page.eval(gamma_doze), 0, "still awake: the tide waits while the pointer is on the list")
            top = "%s.getBoundingClientRect().top" % self.card("g2")
            was = page.eval(top)
            self.away(page)
            page.wait_for("%s === 2" % gamma_doze, 5, "the pointer gone, gamma's two quiet agents sleep, dimmed")
            self.assertEqual(page.eval(gamma_dock), 0)
            self.assertAlmostEqual(page.eval(top), was, delta=0.5, msg="each in its place")
            self.assertTrue(page.eval("!!%s.querySelector('.tide-zzz')" % self.card("g1")))
            # a1's turn ends: its answer is new (the Inbox counts it, in the foot); read, it is quiet too
            self.state(self.tabs["a1"], "idle")
            page.wait_for("!!document.querySelector('.attn-badge[data-kind=ready]')", 10, "a1's answer in the Inbox")
            self.click(page, "document.querySelector('#sidebar-inbox [data-attn-toggle]')")
            self.hover_click(page, "document.querySelector('.attn-read-all')")
            page.wait_for("!!document.querySelector('.attn-foot[data-empty]')", 5, "read: nothing waits")
            self.press(page, "Escape")
            page.wait_for("!document.querySelector('.attn-pop')", 5, "Esc closes the list")
        with self.step(page, "the-menu-of-a-project-wakes-it"):
            self.click(page, "%s.querySelector('.proj-tile')" % self.group("gamma"))
            page.eval("[...document.querySelectorAll('.card-ctx-item')].find((b) => b.textContent === 'Wake the quiet ones2').click()")
            page.wait_for("%s === 0" % gamma_doze, 5, "gamma's agents awake")
            page.eval("%s.focus()" % self.card("g1"))
            self.press(page, "z", "ctrl")
            page.wait_for("%s === 2" % gamma_doze, 5, "Ctrl+Z: asleep again")
            page.eval("document.activeElement.blur()")
            show("data-density=focus")
            page.wait_for("%s === 2" % gamma_dock, 5, "Focus: in the dock")
        with self.step(page, "the-dock-wakes-its-repository"):
            wake = "%s.querySelector('.repo-dock-wake')" % self.group("gamma")
            self.settle(page)
            txt = "getComputedStyle((%s).querySelector('.repo-dock-wake-txt')).opacity" % wake
            x, y = self.center(page, "%s.querySelector('.repo-dock-faces')" % self.group("gamma"))
            self.mouse(page, "mouseMoved", x, y, 0)
            face = "%s.querySelector('.repo-dock-face')" % self.group("gamma")
            self.assertEqual(page.eval("[getComputedStyle(%s).opacity, %s]" % (face, txt)), ["1", "0"],
                             "a face is whole, and the faces do not turn the sleep sign into wake")
            x, y = self.center(page, wake)
            self.mouse(page, "mouseMoved", x, y, 0)
            page.wait_for("%s === '1'" % txt, 5, "wake 2 on the sign's hover")
            self.assertEqual(page.eval("(%s).querySelector('.repo-dock-wake-txt').textContent" % wake), "wake 2 ↑")
            self.hover_click(page, wake)
            page.wait_for("%s === 0 && %s === 0" % (gamma_dock, gamma_doze), 5, "gamma's agents are cards again")
            self.press(page, "z", "ctrl")
            page.wait_for("%s === 2" % gamma_dock, 5, "Ctrl+Z puts them back in the dock")
        with self.step(page, "alt-w-wakes-every-one"):
            self.away(page)
            page.wait_for("!!document.querySelector('.tide-wake-all')", 10, "sleepers in alpha and gamma")
            page.eval("document.querySelector('.term-pane.active .xterm-helper-textarea')?.focus()")
            self.press(page, "w", "alt")
            page.wait_for("%s === 0" % asleep, 5, "Alt+W: every agent is a card again")
            self.assertTrue(page.eval("!document.querySelector('.tide-wake-all')"))
            show("data-density=tide")
        with self.step(page, "by-state"):
            sections = "[...document.querySelectorAll('#sidebar-agents .state-group')].map((g) => [g.dataset.section, g.querySelectorAll('.agent-card').length])"
            show("data-group-by=state")
            page.wait_for("JSON.stringify(%s) === '[[\"quiet\",4]]'" % sections, 5, "every agent is quiet")
            self.assertTrue(studio_support.wait_until(lambda: self.stack.layout()["prefs"]["group_by"] == "state", studio_support.PATIENCE_S), "kept by the server")
            x, y = self.center(page, "%s.querySelector('.agent-card-name')" % self.card("b1"))
            self.mouse(page, "mouseMoved", x, y, 0)
            self.state(self.tabs["g2"], "blocked")
            page.wait_for("%s.dataset.axis === 'blocked'" % self.card("g2"), 10, "g2 asks")
            self.assertEqual(page.eval(sections), [["quiet", 4]], "it stays where it is while the pointer is on the list")
            self.away(page)
            page.wait_for("JSON.stringify(%s) === '[[\"needs\",1],[\"quiet\",3]]'" % sections, 5, "then it goes up")
            self.state(self.tabs["g2"], "idle")
            page.wait_for("%s.dataset.axis !== 'blocked'" % self.card("g2"), 10, "answered")
            self.click(page, "%s.querySelector('.agent-card-name')" % self.card("g2"))
            page.wait_for("%s.classList.contains('active')" % self.card("g2"), 5, "its answer read")
            self.served(page, "g2")
        with self.step(page, "by-project-again"):
            show("data-group-by=project")
            page.wait_for("%s.length === 0 && document.querySelectorAll('#sidebar-agents .repo-group > .repo-group-head').length === 3" % sections, 5, "a line for each project")
            self.assertEqual(page.eval("document.querySelectorAll('#sidebar-agents .agent-card .proj-tile').length"), 0, "no tile on the lines of the agents")
            self.away(page)
            shown = "getComputedStyle(%s.querySelector('.repo-group-add')).opacity" % self.group("gamma")
            self.assertEqual(page.eval(shown), "0", "no plus at rest")
            head = "%s.querySelector('.repo-group-title')" % self.group("gamma")
            in_gamma = "%s.querySelectorAll('.agent-card').length" % self.group("gamma")
            self.click(page, head)
            page.wait_for("%s === 0" % in_gamma, 5, "a press on its line collapses the project")
            self.mouse(page, "mouseMoved", *self.center(page, head), 0)
            page.wait_for("%s === '1'" % shown, 5, "the plus with the pointer on its line")
            self.click(page, head)
            page.wait_for("%s === 2" % in_gamma, 5, "and opens it")
            self.click(page, "%s.querySelector('.agent-card-name')" % self.card("b1"))
            page.wait_for("%s.classList.contains('active')" % self.card("b1"), 5, "b1 the open tab again")
            self.served(page, "b1")
            self.away(page)
        with self.step(page, "a-card-read-starts-its-clock-again"):
            # woken at minute 17 (5 minutes a round); at minute 21 the user reads g1 for a moment; at minute 23 g2 dozes, g1 does not
            g1 = self.card_key("g1")
            seen = lambda: self.stack.layout()["seen"].get(g1, 0)  # noqa: E731
            page.eval("window.__shift = 21 * 60000")
            self.settle(page)
            x, y = self.center(page, self.card("g1"))
            self.mouse(page, "mouseMoved", x, y, 0)
            at = page.eval("Date.now()")
            self.assertTrue(studio_support.wait_until(lambda: seen() >= at, studio_support.PATIENCE_S), "read for a moment: g1 is seen now, on the server")
            page.wait_for("%s.querySelector('.tide-moon').dataset.left === '100'" % self.card("g1"), 5,
                          "its fuse full again")
            self.away(page)
            page.eval("window.__shift = 23 * 60000")
            page.wait_for("%s === 1" % gamma_doze, 25, "g2 dozes")
            self.assertFalse(page.eval("%s.classList.contains('is-folded')" % self.card("g1")), "g1, read, stays a card")
        with self.step(page, "another-page-goes-by-the-same-clocks"):
            other = self.open()
            other.eval("window.__shift = 23 * 60000")
            self.away(other)
            other.wait_for("%s === 1" % gamma_doze, 25, "another page: g2 dozes, g1 read on the first one does not")
            self.assertFalse(other.eval("%s.classList.contains('is-folded')" % self.card("g1")))
        self.stack.choose(fold_after_min=15, density="tide")

    def test_3_what_waits_on_you_and_the_last_answer(self):
        page = self.open()
        with self.step(page, "for-you"):
            self.click(page, "%s.querySelector('.agent-card-name')" % self.card("b1"))
            page.wait_for("%s.classList.contains('active')" % self.card("b1"), 5, "b1 open")
            first_card = "document.querySelector('#sidebar-agents .agent-card').getBoundingClientRect().top"
            self.away(page)
            page.wait_for("!!document.querySelector('.attn-foot[data-empty]') && !document.querySelector('.attn-badge')", 5, "nothing waits: no count")
            calm = page.eval(first_card)
            self.state(self.tabs["g1"], "blocked")
            page.wait_for("document.querySelector('.attn-badge[data-kind=needs]')?.textContent === '1'", 10, "g1 asks: the Inbox counts it")
            self.assertEqual(page.eval(first_card), calm, "what waits moves no card")
            # its button opens the list over the cards; a row opens its tab and closes the list
            self.click(page, "document.querySelector('#sidebar-inbox [data-attn-toggle]')")
            page.wait_for("document.querySelector('.attn-row[data-kind=needs]')?.dataset.attnFor === %s" % js(self.tabs["g1"]), 5,
                          "g1 in the Inbox's list")
            self.assertEqual(page.eval(first_card), calm, "the list is over the cards: it pushes none")
            self.click(page, "document.querySelector('.attn-row[data-kind=needs]')")
            page.wait_for("%s.classList.contains('active')" % self.card("g1"), 5, "a row opens its tab")
            self.assertTrue(page.eval("!document.querySelector('.attn-pop')"), "and the list closes")
            self.click(page, "%s.querySelector('.agent-card-name')" % self.card("b1"))
            page.wait_for("%s.classList.contains('active')" % self.card("b1"), 5, "b1 open again")
            page.eval("document.querySelector('.term-pane.active .xterm-helper-textarea')?.focus()")
            self.press(page, "j", "alt")
            page.wait_for("%s.classList.contains('active')" % self.card("g1"), 5, "Alt+J opens it")
            self.state(self.tabs["g1"], "working")
            page.wait_for("!!document.querySelector('.attn-foot[data-empty]')", 10, "nothing waits")
            self.assertEqual(page.eval(first_card), calm, "and the cards are where they were")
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
            self.assertTrue(studio_support.wait_until(lambda: self.status_of("b1") == "working", studio_support.PATIENCE_S), "b1 works")
            page.wait_for("%s.dataset.axis === 'working'" % self.card("b1"), 10, "b1's card works")
            card_h = "%s.getBoundingClientRect().height" % self.card("b1")
            working_h = page.eval(card_h)
            self.state(self.tabs["b1"], "done")
            page.wait_for("%s.dataset.axis === 'done'" % self.card("b1"), 15, "b1's answer")
            self.assertEqual(page.eval(card_h), working_h, "the card keeps its height")
            self.assertNotIn(answer.split("\n")[0], page.eval("%s.textContent" % self.card("b1")), "the answer is in its tab, not on its card")
            self.away(page)
            page.wait_for("!!document.querySelector('.attn-badge')", 15, "the Inbox's count")
            self.click(page, "document.querySelector('#sidebar-inbox [data-attn-toggle]')")
            page.wait_for("!!document.querySelector('.attn-row')", 5, "the Inbox's list open")
            self.assertIn(self.tabs["b1"], [r.get("attnFor") for r in page.eval(
                "[...document.querySelectorAll('.attn-row')].map((r) => ({ attnFor: r.dataset.attnFor }))")], "a new answer is listed")
            self.assertEqual(page.eval("document.querySelector('.attn-row[data-kind=ready] .attn-l2')?.textContent"), answer.split("\n")[0],
                             "the Inbox says the answer's first line")
            self.hover_click(page, "document.querySelector('.attn-read-all')")
            page.wait_for("!document.querySelector('.attn-badge[data-kind=ready]')", 5, "✓✓ marks it read")
            self.press(page, "z", "ctrl")
            page.wait_for("!!document.querySelector('.attn-badge[data-kind=ready]')", 5, "Ctrl+Z gives it back")

    def test_4_on_a_phone_the_menu_of_a_tile_moves_its_project(self):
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
            page.eval("document.querySelectorAll('.ms-group[data-group]')[%s].querySelector('.proj-tile').click()"
                      % (page.eval("%s.length" % rows) - 1))
            page.wait_for("!!document.querySelector('.card-ctx-menu')", 5, "the project's menu")
            page.eval("[...document.querySelectorAll('.card-ctx-menu .card-ctx-item')].find((b) => b.textContent === %s).click()"
                      % js("Move to the top"))
            page.wait_for("%s[0] === %s" % (rows, js(last)), 5, "the repository on top")
            self.assertTrue(studio_support.wait_until(
                lambda: self.stack.layout()["groups"][0].endswith("/" + last), studio_support.PATIENCE_S), "kept by the server")

    def test_6_a_terminal_that_opens_leaves_the_keys_in_the_list(self):
        page = self.stack.browser.new_page(*DESK)
        self.addCleanup(page.close)
        self.pages.append(page)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); } catch (_) {}")
        # what the terminals' sockets say waits for window.__go()
        page.add_init_script(
            "(() => { const set = Object.getOwnPropertyDescriptor(WebSocket.prototype, 'onmessage').set; let held = [];"
            " window.__socks = []; window.__hold = true; window.__go = () => { window.__hold = false; const h = held; held = []; h.forEach((f) => f()); };"
            " Object.defineProperty(WebSocket.prototype, 'onmessage', { configurable: true, set(fn) {"
            " if (!this.url.includes('/terminal?')) return set.call(this, fn); window.__socks.push(this);"
            " set.call(this, (e) => { if (window.__hold) held.push(() => fn(e)); else fn(e); }); } }); })()")
        opening = "!!document.querySelector('.term-pane.active.hydrating')"
        there = "document.activeElement === %s"
        keys = "!!document.activeElement.closest('.term-pane.active')"

        def opened():
            page.eval("window.__go()")
            page.wait_for("!!document.querySelector('.term-pane.active') && !(%s)" % opening, 10, "the terminal open")

        self.load(page)
        with self.step(page, "keys-first-load"):
            page.wait_for("window.__socks.length > 0 && %s" % opening, 10, "the terminal still opening")
            page.eval("%s.focus()" % self.card("g2"))
            opened()
            self.assertTrue(page.eval(there % self.card("g2")), "the page loaded: the row the user went to keeps the keys")
        with self.step(page, "keys-reconnect"):
            page.eval("(() => { window.__hold = true; window.__n = window.__socks.length; window.__socks.at(-1).close(); })()")
            page.wait_for("window.__socks.length > window.__n && %s" % opening, 15, "the terminal connects again")
            opened()
            self.assertTrue(page.eval(there % self.card("g2")), "a reconnect does not take them either")
        with self.step(page, "keys-picked"):
            # a tab the user opens has them, from a row too: with Enter, and with Alt and its number
            other = next(k for k in ("g1", "b1") if not page.eval("%s.classList.contains('active')" % self.card(k)))
            page.eval("%s.focus()" % self.card(other))
            self.press(page, "Enter")
            opened()
            page.wait_for("%s.classList.contains('active') && %s" % (self.card(other), keys), 5, "Enter: the terminal has the keys")
            n = page.eval("[...document.querySelectorAll('#sidebar-agents .agent-card')].findIndex((c) => !c.classList.contains('active')) + 1")
            page.eval("%s.focus()" % self.card(other))
            page.eval("document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: '%d', code: 'Digit%d', altKey: true, bubbles: true, cancelable: true })), true" % (n, n))
            opened()
            page.wait_for("!%s.classList.contains('active') && %s" % (self.card(other), keys), 5, "Alt and a number: the terminal has the keys")

    def test_7_the_ones_at_work(self):
        page = self.open()
        cards = "[...document.querySelectorAll('#sidebar-agents .agent-card')]"
        acts = "((c) => getComputedStyle(c.querySelector('.agent-card-top-acts')).opacity)"

        def is_now(key, state):
            self.state(self.tabs[key], state)
            page.wait_for("%s.dataset.axis === %s" % (self.card(key), js(state)), 10, "%s %s" % (key, state))
        with self.step(page, "at-work"):
            for key in ("a1", "b1", "g1", "g2"):   # whatever the tests before left
                self.state(self.tabs[key], "idle")
                page.wait_for("!['working', 'blocked'].includes(%s.dataset.axis)" % self.card(key), 10, "%s quiet" % key)
            for key in ("a1", "b1", "g1"):
                is_now(key, "working")
            self.away(page)
            for i, (key, ago) in enumerate((("a1", 4), ("b1", 59 * 60 + 5), ("g1", 23 * 3600))):
                page.eval("(() => { %s.querySelector('.agent-elapsed').dataset.since = String(Date.now() - %d); })()" % (self.card(key), ago * 1000))
            page.wait_for("%s.querySelector('.agent-elapsed').textContent === '59m'" % self.card("b1"), 5, "the times drawn")
            light = page.eval("%s.filter((c) => c.dataset.axis === 'working').map((c) => [c.querySelector('.px-body'), c.querySelector('.agent-axis-run')].map((e) => getComputedStyle(e).animationName).join())" % cards)
            self.assertEqual(light, ["agent-jump,sb-spin"] * 3, "the avatar jumps and the ring turns")
        with self.step(page, "the-avatars-in-one-column"):
            x = page.eval("%s.map((c) => c.querySelector('.pixel-stage').getBoundingClientRect().left)" % cards)
            self.assertLess(max(x) - min(x), 0.6, "one under the other: %s" % x)
        with self.step(page, "the-drawings-in-the-middle-of-the-line"):
            for ui in ("100", "115", "125", "140"):   # an odd height in an even line, or a drawing larger than its box, is off the middle
                page.eval("document.documentElement.dataset.ui = %s" % js(ui))
                off = page.eval("((c) => { const mid = (e) => { const r = e.getBoundingClientRect(); return r.top + r.height / 2; };"
                                " const at = (s) => mid(c.querySelector(s)) - mid(c);"
                                " return [at('.agent-card-where'), at('.pixel-stage'), at('.pixel-stage svg') + 1]; })(%s)" % self.card("b1"))
                self.assertLess(max(map(abs, off)), 0.1, "git, avatar and its drawing (one up) at %s: %s" % (ui, off))
                sizes = page.eval("['.agent-card-where', '.pixel-stage svg'].map((s) => %s.querySelector(s).getBoundingClientRect().height %% 2)" % self.card("b1"))
                self.assertLess(max(min(a, 2 - a) for a in sizes), 0.1, "even heights at %s: %s" % (ui, sizes))
            page.eval("delete document.documentElement.dataset.ui")
        with self.step(page, "a-command-in-the-background"):
            self.state(self.tabs["g2"], "working:msg=" + base64.b64encode(b"2 shells still running").decode())
            page.wait_for("!!%s.querySelector('.agent-axis-shell')" % self.card("g2"), 10, "a prompt in a ring")
            got = page.eval("((c, w) => { const box = (e) => e.getBoundingClientRect(), mid = (e) => box(e).left + box(e).width / 2, s = c.querySelector('.agent-axis-shell');"
                            " return [c.querySelector('.agent-axis-a').textContent, mid(s) - mid(w.querySelector('.agent-axis-run')), box(s).top + box(s).height / 2 - box(c).top - box(c).height / 2, !!c.querySelector('.px-body')]; })(%s, %s)"
                            % (self.card("g2"), self.card("a1")))
            self.assertEqual([got[0], got[3]], ["2", False], "how many, and its avatar is still")
            self.assertLess(max(abs(got[1]), abs(got[2])), 1.01, "under the rings of the others, in the middle of its line: %s" % got)
        with self.step(page, "by-time"):
            order = "[...document.querySelectorAll('#sidebar-agents .state-group[data-section=working] .agent-card')].map((c) => c.dataset.rowFor)"
            page.eval("import('/app/sidebar-layout.js').then((m) => { m.setPrefs({ group_by: 'state' }); return true; })")
            t = self.tabs
            page.wait_for("JSON.stringify(%s) === %s" % (order, jsl([t["g1"], t["b1"], t["a1"], t["g2"]])), 5, "the last to begin is on top, the one with only a command last")
            self.state(t["g2"], "idle")
            is_now("b1", "blocked")
            page.wait_for("document.querySelectorAll('#sidebar-agents .state-group[data-section=needs] .agent-card').length === 1", 5, "b1 waits for the user")
            is_now("b1", "working")
            page.wait_for("JSON.stringify(%s) === %s" % (order, jsl([t["b1"], t["g1"], t["a1"]])), 5, "back at work, it is the first")
            page.eval("import('/app/sidebar-layout.js').then((m) => { m.setPrefs({ group_by: 'project' }); return true; })")
            page.wait_for("!document.querySelector('#sidebar-agents .state-group')", 5, "the projects again")
        with self.step(page, "a-close-marks-no-other"):
            self.click(page, "%s.querySelector('.agent-card-name')" % self.card("a1"))
            page.wait_for("!!document.activeElement.closest('.term-pane.active')", 10, "the terminal has the keys")
            last = page.eval("%s.at(-1).dataset.rowFor" % cards)
            gone = self.tabs["g2"] = self.open_agent("gamma") if last not in (self.tabs["g1"], self.tabs["g2"]) else last
            row = "document.querySelector('#sidebar-agents .agent-card[data-row-for=%s]')" % js(gone)
            page.wait_for("!!%s" % row, 10, "the one to close")
            self.click(page, "%s.querySelector('.agent-card-name')" % self.card("a1"))
            page.wait_for("%s.classList.contains('active')" % self.card("a1"), 5, "an agent at work is the open tab")
            self.hover_click(page, "%s.querySelector('.agent-card-close')" % row)
            page.wait_for("!%s" % row, 10, "closed")
            self.assertEqual(page.eval("%s.filter((c) => !c.matches(':hover') && %s(c) === '1').length" % (cards, acts)), 0, "no other line looks as under the pointer")
            self.assertTrue(page.eval("!!document.activeElement.closest('.term-pane.active')"), "the keys go to the terminal")
        for key in ("a1", "b1", "g1"):
            self.state(self.tabs[key], "idle")

    def test_8_opening_and_closing_wait_for_nothing(self):
        page = self.open()
        rows = "[...document.querySelectorAll('#sidebar-agents .agent-card')]"
        coming = "document.querySelector('#sidebar-agents .agent-card[data-coming]')"
        loader = "document.querySelector('#term-stage-loader').classList.contains('visible')"
        page.wait_for("import('/app/state.js').then((m) => m.state.bootDismissed)", 15, "the page is open: the stage has its own loader")
        was = len(self.stack.screens())
        first = page.eval("%s[0]" % GROUPS)  # the others are under it, and make room
        gone = self.open_agent("beta")
        page.wait_for("!!%s" % self.row_of(gone), 10, "one more agent in beta")
        with self.step(page, "the box answers nothing"):
            self.stack.freeze()
            try:
                page.eval("%s.querySelector('.agent-card-close').click()" % self.row_of(gone))
                page.wait_for("!%s" % self.row_of(gone), 2, "the closed one is gone before the box closed it")
                page.wait_for("!document.getElementById('sidebar-agents').getAnimations({ subtree: true }).some((a) => a.effect.getTiming().duration === 280)", 5, "the others took its room")
                # a redraw while the row comes in and the others make room: each goes on from where it was
                moved = page.eval("""import('/app/state.js').then(async (m) => {
                  const frame = () => new Promise((r) => requestAnimationFrame(r)), row = () => %s, next = () => %s.at(-1);
                  window.__opening = m.actions.spawnTab('agent', { agent: 'claude', cwd: %s, worktree_choice: 'same' });
                  while (!row()) await frame();
                  await frame(); await frame();
                  const list = document.getElementById('sidebar-agents'), at = () => [Number(getComputedStyle(row()).opacity), next().getBoundingClientRect().top];
                  for (const a of list.getAnimations({ subtree: true })) if (a.effect.getTiming().duration === 280) a.currentTime = 60;
                  const was = [row(), ...at()];
                  m.state.summaries = { ...m.state.summaries, redraw: 1 };
                  m.actions.renderTabs();
                  const is = [row(), ...at()];
                  for (const a of list.getAnimations({ subtree: true })) if (a.effect.getTiming().duration === 280) a.finish();
                  return { redrawn: was[0] !== is[0], was: was.slice(1), is: is.slice(1), end: at(), words: row().querySelector('.agent-card-right').textContent };
                })""" % (coming, rows, js(self.repos[first])))
                self.assertTrue(moved["redrawn"] and moved["was"][0] < 0.9 and moved["was"][1] < moved["end"][1] - 1, "a redraw in the middle: %s" % moved)
                self.assertLess(max(abs(x - y) for x, y in zip(moved["was"], moved["is"])), 0.05, "nothing jumps: %s" % moved)
                page.wait_for("%s?.classList.contains('active') && %s" % (coming, loader), 2, "the new one has its row and the stage")
                self.assertTrue(page.eval("%s.contains(%s)" % (self.group(first), coming)), "in its project")
                page.eval("%s.click()" % self.card("a1"))
                page.wait_for("%s.classList.contains('active') && !%s.classList.contains('active')" % (self.card("a1"), coming), 2, "another tab can be opened meanwhile")
            finally:
                self.stack.thaw()
        with self.step(page, "the box did it"):
            page.wait_for("!%s && %s.length === %d" % (coming, rows, len(self.tabs) + 1), 15, "the agent took the place of its row")
            self.assertTrue(page.eval("%s.classList.contains('active')" % self.card("a1")), "and the person stays where they went")
            new = page.eval("%s.map((r) => r.dataset.rowFor).find((a) => !%s.includes(a))" % (rows, js(list(self.tabs.values()))))
            self.assertEqual(page.eval("%s.querySelector('.agent-card-right').textContent" % self.row_of(new)), moved["words"], "the same words as while it was coming")
            page.eval("window.__opening.then(() => true)", timeout=studio_support.PATIENCE_S)   # closed before the box answers, its opening is refused
            page.eval("%s.querySelector('.agent-card-close').click()" % self.row_of(new))
            self.assertTrue(studio_support.wait_until(lambda: len(self.stack.screens()) == was, studio_support.PATIENCE_S), "the box closed both")

    def test_9_the_git_of_every_project_is_in_the_foot(self):
        repo, env = self.repos["alpha"], self.stack.env
        up = os.path.join(self.stack.dir, "alpha-origin.git")
        git = lambda *a: subprocess.run(["git", "-C", repo, "-c", "user.name=t", "-c", "user.email=t@t", *a], check=True, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)  # noqa: E731
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", up], check=True, env=env)
        git("commit", "-q", "--allow-empty", "-m", "one")
        git("remote", "add", "origin", up)
        git("push", "-q", "-u", "origin", "main")
        git("commit", "-q", "--allow-empty", "-m", "two")
        page = self.open()
        foot = "document.getElementById('sidebar-inbox')"
        with self.step(page, "git-in-the-foot"):
            row = "%s.querySelector('[data-git-for=%s]')" % (foot, js("repo:" + repo))
            window = "document.querySelector('.wt-win')"
            push = "[...document.querySelectorAll('.wt-win .wt-acts button')].find((b) => b.textContent === 'Push')"
            page.wait_for("%s.querySelector('.git-badge')?.textContent === '1'" % foot, 30, "one project waits")
            self.assertTrue(page.eval("!document.querySelector('.proj-git')"), "no line has the sign of its project")
            self.click(page, "%s.querySelector('[data-git-toggle]')" % foot)
            page.wait_for("%s?.querySelector('.git-says').textContent === '1 to push'" % row, 5, "what waits in it")
            box = page.eval("((r, s) => [r.left, r.right, r.top, s.right])(%s.querySelector('.git-pop').getBoundingClientRect(), document.querySelector('.sidebar').getBoundingClientRect())" % foot)
            self.assertTrue(box[0] >= 0 and box[1] <= box[3] and box[2] >= 0, "the panel is over the list: %s" % box)
        with self.step(page, "git-esc-and-the-inbox"):
            self.press(page, "Escape")
            page.wait_for("!%s.querySelector('.git-pop') && document.activeElement.dataset.gitToggle === '1'" % foot, 5, "Esc closes it and gives the focus back")
            page.key("Enter")
            page.wait_for("!!%s.querySelector('.git-pop')" % foot, 5, "opened with the keyboard")
            self.click(page, "%s.querySelector('[data-attn-toggle]')" % foot)
            page.wait_for("!%s.querySelector('.git-pop')" % foot, 5, "the Inbox takes its place")
            self.click(page, "%s.querySelector('[data-git-toggle]')" % foot)
            page.wait_for("!!%s.querySelector('.git-pop') && !%s.querySelector('.attn-pop')" % (foot, foot), 5, "and it the Inbox's")
        with self.step(page, "git-of-the-project"):
            sign = "%s.querySelector('.repo-group-git')" % self.group("alpha")
            self.assertEqual(page.eval("%s.textContent" % sign), "1", "its line says the commit to push")
            gap = page.eval("%s.querySelector('.dock-badge').getBoundingClientRect().left - %s.querySelector('.repo-group-title').getBoundingClientRect().right" % (sign, self.group("alpha")))
            self.assertTrue(0 < gap < 30, "beside the name of the project: %s" % gap)
            self.click(page, sign)
            page.wait_for("!!%s" % push, 10, "the window of the project, which pushes it")
            title = page.eval("%s.querySelector('.win-title').textContent" % window)
            self.press(page, "Escape")
            page.wait_for("!%s" % window, 5, "Esc closes it")
            self.click(page, "%s.querySelector('[data-git-toggle]')" % foot)
            page.wait_for("!!%s.querySelector('.git-pop')" % foot, 5, "the panel again")
        with self.step(page, "git-push"):
            self.click(page, row)
            page.wait_for("!!%s && !%s.querySelector('.git-pop')" % (push, foot), 10, "its row opens the same window, in place of the panel")
            self.assertEqual(page.eval("%s.querySelector('.win-title').textContent" % window), title)
            hook = os.path.join(repo, ".git", "hooks", "pre-push")
            os.makedirs(os.path.dirname(hook), exist_ok=True)
            with open(hook, "w") as f:
                f.write("#!/bin/sh\nfor i in 1 2 3 4; do echo line $i; sleep 1; done\n")
            os.chmod(hook, 0o755)
            self.click(page, push)
            page.wait_for("!!document.querySelector('.wt-push .s-spin')", 10, "the ring of the push")
            # how far the ring is from the clock of the page, in each frame: the same in all, though the ring is drawn again each second
            got = page.eval("""new Promise((done) => {
              const rings = new Set(), off = [], end = performance.now() + 2500;
              const look = () => {
                const ring = document.querySelector('.wt-push .s-spin');
                const turn = ring && ring.getAnimations({ subtree: true })[0];
                if (turn) { rings.add(ring); const ms = turn.effect.getComputedTiming().duration; off.push(Math.abs((turn.currentTime - document.timeline.currentTime) % ms)); }
                if (performance.now() < end) requestAnimationFrame(look); else done([rings.size, off.length, Math.max(...off)]);
              };
              look();
            })""")
            self.assertTrue(got[0] > 1 and got[2] < 1, "the ring does not start again: %s" % got)
            page.wait_for("!%s.querySelector('.git-badge')" % foot, 30, "pushed: nothing waits")
            sent = lambda: subprocess.check_output(["git", "-C", up, "log", "-1", "--format=%s", "main"], env=env, text=True).strip() == "two"  # noqa: E731
            self.assertTrue(studio_support.wait_until(sent, studio_support.PATIENCE_S), "the commit is in the upstream")

    def test_5_a_name_being_written_stays_while_another_agent_changes(self):
        page = self.open()
        with self.step(page, "rename"):
            card, field = self.card("b1"), "%s.querySelector('.inline-rename-input')" % self.card("b1")
            x, y = self.center(page, "%s.querySelector('.agent-card-name')" % card)
            self.mouse(page, "mouseMoved", x, y, 0)
            old = page.eval("%s.querySelector('.agent-card-name-text').textContent" % card)
            page.eval("%s.querySelector('.agent-card-name').dispatchEvent(new MouseEvent('dblclick', { bubbles: true })), true" % card)
            page.wait_for("!!(%s) && document.activeElement === %s" % (field, field), 5, "the field, with the focus")
            page.send("Input.insertText", {"text": "half"})
            page.eval("window.__field = %s, true" % field)
            self.state(self.tabs["a1"], "working")
            page.wait_for("import('/app/state.js').then((m) => m.state.terminals.find((t) => t.address === %s).status.state === 'working')" % js(self.tabs["a1"]), 10, "a1 works")
            page.eval("new Promise((r) => setTimeout(r, 200))")
            self.assertTrue(page.eval("document.activeElement === window.__field && window.__field.value === 'half'"), "the field, its words and the focus")
            page.send("Input.insertText", {"text": " done"})
            # from Enter on, no frame shows the old name, nor the card's buttons gone from under the pointer
            page.eval("""(() => { window.__seen = []; const look = () => { const c = %s; window.__seen.push([c.querySelector('.agent-card-name-text')?.textContent || '',
              getComputedStyle(c.querySelector('.agent-card-top-acts')).opacity]); if (window.__seen.length < 40) requestAnimationFrame(look); };
              window.__field.addEventListener('keydown', () => requestAnimationFrame(look)); })()""" % card)
            page.key("Enter")
            page.wait_for("window.__seen.length === 40", 10)
            self.assertEqual(page.eval("[...new Set(window.__seen.map(String))]"), ["half done,1"])
            page.wait_for("%s.dataset.axis === 'working'" % self.card("a1"), 5, "what changed meanwhile is drawn")
            self.assertNotEqual(old, "half done")


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class TheTideOnAPhone(AgentListCase):
    """The phone's drawer (a touch screen: nothing hovers) works as the sidebar does: the tide, and a held line for its menu."""
    HOVER = False
    # the clock is moved forward by the test, the tide's 20 s tick comes twice a second, and the slides of the drawer are noted
    INIT = ("(() => { const now = Date.now.bind(Date), every = window.setInterval.bind(window), go = Element.prototype.animate;"
            " window.__shift = 0; Date.now = () => now() + window.__shift;"
            " window.setInterval = (fn, ms, ...a) => every(fn, ms === 20000 ? 500 : ms, ...a);"
            " window.__slides = []; Element.prototype.animate = function (k, o) {"
            " if (this.closest('#sessions-sheet')) window.__slides.push({ row: this.dataset.rowFor || '', face: this.dataset.dockFor || '',"
            " from: k[0] }); return go.call(this, k, o); }; })()")

    def row(self, key):
        return "document.querySelector('#sessions-sheet .ms-row[data-row-for=%s]')" % js(self.tabs[key])

    def minutes(self, page, n):
        page.eval("window.__slides = []; window.__shift = %d" % (n * 60000))

    def test_the_drawer_shows_who_sleeps_and_slides_what_focus_docks(self):
        for key in ("a1", "b1", "g2"):
            self.state(self.tabs[key], "idle")
        self.state(self.tabs["g1"], "working")
        page = self.stack.browser.new_page(390, 844, True)
        self.addCleanup(page.close)
        self.pages.append(page)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); } catch (_) {}")
        page.add_init_script(self.INIT)
        page.navigate(self.stack.url + "/")
        page.wait_for("document.querySelectorAll('.ms-group[data-group]').length >= 3", 20, "the drawer's groups")
        self.assertTrue(page.eval("matchMedia('(hover: none)').matches"), "a touch screen")
        # the tab on screen never goes down the tide: g2, so that a1 and b1 do
        page.eval("%s.click()" % self.row("g2"))
        page.wait_for("%s.classList.contains('active')" % self.row("g2"), 10, "g2 on screen")
        name = "getComputedStyle(%s).animationName"
        opened = "document.getElementById('app').dataset.mobileSessions === '1'"
        toggle = "document.getElementById('btn-mobile-switcher').click()"
        fuse = "Number((%s).querySelector('.tide-moon').dataset.left)" % self.row("a1")
        with self.step(page, "phone-awake"):
            page.eval(toggle)
            page.wait_for(opened, 5, "the drawer open")
            page.wait_for("%s.dataset.axis === 'working' && %s.dataset.axis === 'idle'" % (self.row("g1"), self.row("a1")), 10, "their states")
            self.assertEqual(page.eval(name % ("%s.querySelector('.px-body')" % self.row("g1"))), "agent-jump", "the avatar of a line at work")
            self.assertTrue(page.eval("!%s.querySelector('.pixel-zz')" % self.row("a1")), "borderless mascot has no floating z")
            self.assertTrue(page.eval("!%s.querySelector('.px-body, .agent-axis-run')" % self.row("a1")), "a quiet line is still")
            self.minutes(page, 8)
            page.wait_for("%s < 60" % fuse, 5, "its fuse empties with the clock")
        with self.step(page, "phone-doze"):
            places = "JSON.stringify([...document.querySelectorAll('#sessions-sheet .ms-row')].map((r) => [r.dataset.rowFor, r.offsetTop, r.offsetHeight]))"
            whole = page.eval(places)
            self.minutes(page, 16)
            page.wait_for("%s.classList.contains('is-folded')" % self.row("a1"), 5, "it dozes, the drawer open")
            self.assertEqual(page.eval(places), whole, "dimmed in its place: no line moves")
            self.assertEqual(page.eval(name % ("%s.querySelector('.tide-zzz i')" % self.row("a1"))), "tide-drift", "zZz on its line")
        with self.step(page, "phone-dock"):
            page.eval("window.__slides = []")
            self.stack.choose(density="focus")
            face = "document.querySelector('#sessions-sheet .repo-dock-face[data-dock-for=%s]')" % js(self.tabs["a1"])
            page.wait_for("!!%s" % face, 5, "it goes to the dock")
            self.assertTrue(page.eval("window.__slides.some((x) => x.face === %s)" % js(self.tabs["a1"])), "its face slides there")
            wake = "%s.closest('.repo-dock').querySelector('.repo-dock-wake')" % face
            self.assertEqual(page.eval("[...%s.children].map((x) => getComputedStyle(x).opacity)" % wake), ["1", "1"],
                             "the sleep sign and the words that wake it, both there without a hover")
            page.wait_for("%s.getBoundingClientRect().height > 0" % wake, 5)
            page.eval("%s.click()" % wake)
            page.wait_for("!!%s && !%s.classList.contains('is-folded')" % (self.row("a1"), self.row("a1")), 5, "a press wakes it")
        with self.step(page, "phone-closed"):
            # the tide moves with the drawer closed: opened, every row starts from the place it had and then slides
            page.eval("document.querySelectorAll('.tide-wake-all, #sessions-sheet .repo-dock-wake').forEach((b) => b.click())")
            page.wait_for("!!%s && !%s.classList.contains('is-folded')" % (self.row("b1"), self.row("b1")), 5, "b1 awake too")
            page.eval(toggle)
            page.wait_for("!(%s)" % opened, 5, "the drawer closed")
            page.wait_for("document.getElementById('sessions-sheet').getAnimations({ subtree: true })"
                          ".every((a) => a instanceof CSSAnimation)", 5, "at rest")
            tops = "[%s].map((r) => Math.round(r.getBoundingClientRect().top))" % ", ".join(self.row(k) for k in ("g1", "g2"))
            before = page.eval(tops)
            self.minutes(page, 46 + 16)
            page.wait_for("!%s" % self.row("a1"), 5, "a1 docks out of sight")
            self.assertEqual(page.eval("window.__slides.length"), 0, "nothing slides unseen")
            self.assertNotEqual(page.eval(tops), before)
            self.assertEqual(page.eval("(() => { %s; return %s; })()" % (toggle, tops)), before, "opened: from the places they had")
            page.wait_for("JSON.stringify(%s) !== %s" % (tops, jsl(before)), 5, "then the tide goes out in sight")

    def test_a_held_line_opens_its_menu_and_a_tap_opens_its_tab(self):
        page = self.stack.browser.new_page(390, 844, True)
        self.addCleanup(page.close)
        self.pages.append(page)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); } catch (_) {}")
        page.navigate(self.stack.url + "/")
        page.wait_for("!!%s && !!%s" % (self.row("a1"), self.row("b1")), 20, "the drawer's lines")
        opened = "document.getElementById('app').dataset.mobileSessions === '1'"

        def finger(target, held=0.0, meanwhile=""):
            x, y = self.center(page, target)
            page.send("Input.dispatchTouchEvent", {"type": "touchStart", "touchPoints": [{"x": x, "y": y}]})
            if meanwhile:
                page.wait_for(meanwhile, held, "what shows while it is held")
            if held:
                page.wait_for("!!document.querySelector('.card-ctx-menu.is-sheet')", held, "the menu, the finger still down")
            page.send("Input.dispatchTouchEvent", {"type": "touchEnd", "touchPoints": []})

        page.eval("%s.click()" % self.row("a1"))
        page.wait_for("%s.classList.contains('active')" % self.row("a1"), 10, "a1 on screen")
        page.eval("document.getElementById('btn-mobile-switcher').click()")
        page.wait_for(opened, 5, "the drawer open")
        page.wait_for("document.getElementById('sessions-sheet').getAnimations().length === 0 && %s.getBoundingClientRect().left >= 0" % self.row("b1"), 5, "at rest")
        with self.step(page, "phone-held"):
            self.assertEqual(page.eval("getComputedStyle(%s.querySelector('.agent-card-top-acts')).opacity" % self.row("a1")), "0", "no dots on the line of the open tab")
            finger("%s.querySelector('.agent-card-name')" % self.row("b1"), held=3)
            page.eval("new Promise((r) => setTimeout(r, 200))")
            self.assertTrue(page.eval("!!document.querySelector('.card-ctx-menu') && %s && %s.classList.contains('active')" % (opened, self.row("a1"))),
                            "lifting the finger leaves the menu, the drawer and the tab as they are")
        with self.step(page, "phone-tap"):
            page.key("Escape")
            page.wait_for("!document.querySelector('.card-ctx-menu')", 5, "the menu closed")
            finger("%s.querySelector('.agent-card-name')" % self.row("b1"))
            page.wait_for("%s.classList.contains('active') && !(%s)" % (self.row("b1"), opened), 10, "its tab, the drawer closed")
        with self.step(page, "phone-held-project"):
            page.send("Emulation.setDeviceMetricsOverride", {"width": 390, "height": 620, "deviceScaleFactor": 2, "mobile": True})   # the menu covers the last line
            page.eval("document.getElementById('btn-mobile-switcher').click()")
            page.wait_for("%s && document.getElementById('sessions-sheet').getAnimations().length === 0 && %s.getBoundingClientRect().left >= 0" % (opened, self.row("b1")), 5, "at rest")
            heads = "[...document.querySelectorAll('#sessions-sheet .repo-group-head')]"
            last, menu = heads + ".at(-1)", "document.querySelector('.card-ctx-menu.is-sheet')"
            lit = "%s.dataset.menuOpen === '1'" % last
            # one whose menu covers the end of the list: it moves up
            page.eval("(() => { const b = document.getElementById('sessions-sheet-body'); b.scrollTop = b.scrollHeight; window.__top = b.scrollTop; })()")
            finger(last + ".querySelector('.repo-group-title')", held=3, meanwhile="%s.getAnimations({ subtree: true }).some((a) => a.animationName === 'head-fill' && a.currentTime > 200)" % last)
            page.wait_for("%s && %s.getBoundingClientRect().bottom < innerHeight - %s.offsetHeight" % (lit, last, menu), 5, "lit, and over its menu")
            self.assertTrue(page.eval("%s.getAttribute('data-head-for') === %s.closest('.repo-group').dataset.group && !%s.closest('.is-collapsed')" % ((last,) * 3)), "lifting the finger collapses nothing")
            page.eval("import('/app/tabs.js').then((m) => { m.renderTabs(true); return true; })")
            page.wait_for(lit, 5, "a redraw leaves it lit")
            page.eval("new Promise((r) => setTimeout(r, 400))")   # the click of the lifted finger is over, and the list at rest
        with self.step(page, "phone-lit-project-closes"):
            self.assertEqual(page.eval("[%s, document.getElementById('btn-mobile-switcher')].map((e) => { const r = e.getBoundingClientRect(); return document.elementFromPoint(r.left + r.width / 2, Math.max(2, r.top + r.height / 2)).className; })" % last),
                             ["card-ctx-shade has-line"] * 2, "the shade takes a press on the line, and on what is dark")
            finger(last)
            page.wait_for("!%s && !%s.dataset.menuOpen && document.getElementById('sessions-sheet-body').scrollTop === window.__top" % (menu, last), 5, "closed, the list where it was")
            finger(last + ".querySelector('.proj-tile')", held=3)
            page.wait_for(lit, 5, "its tile held is the line held")
            page.eval("new Promise((r) => setTimeout(r, 200))")
            page.key("Escape")
            page.wait_for("!" + menu, 5, "the menu closed")
            finger(last + ".querySelector('.repo-group-title')")
            page.wait_for("!!%s.closest('.is-collapsed')" % last, 5, "a tap collapses it")
            finger(last + ".querySelector('.repo-group-title')")
            page.wait_for("!%s.closest('.is-collapsed')" % last, 5, "and opens it, as the other tests have it")
            page.eval("new Promise((r) => setTimeout(r, 300))")   # saved on the server


if __name__ == "__main__":
    unittest.main()
