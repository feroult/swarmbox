"""The agent list in the user's order, in the browser (docs/sidebar-order.md, web/app/sidebar-layout.js, tabs.js).

Agents in three git repositories, each a fake `claude` that reports the state the test writes to a file (OSC 7501). The page is driven
through Chromium's own input events: a group dragged by its header and a card moved with Alt+↑ keep their place after a reload and on
the server; closing the first agent moves no group and its repository comes back to the same place; a group collapses to one line; a
card folds and opens again when its tab is opened; a repository's head keeps its height and its places on hover (⋯ fades in, + stays in
the corner, a git sign stays clickable); the tide: the density (All, Tide, Focus), a quiet card dozes after the minutes, then goes to
its repository's dock, nothing changes while the pointer is on the list, the dock wakes its repository (with Undo) and Alt+W wakes every
one, a card the user reads for a moment starts its clock again; an agent that asks for the user is listed in the Inbox and Alt+J goes
to it, ✓✓ marks the new answers read; a quiet agent's card shows the first line of its last answer, and a press on it opens the tab;
Alt+1 opens the first card on screen. On a phone, the drawer shows who sleeps (z on an idle agent, zZz on a doze and in the dock) and
slides what the tide moves, what it moved while closed once it opens.

The tide runs on minutes: the page's clock is moved forward (Date.now plus window.__shift) instead of waiting.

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

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()
DESK = (1280, 900, False)
KEYS = {"j": ("KeyJ", 74), "w": ("KeyW", 87), "1": ("Digit1", 49), "z": ("KeyZ", 90), "ArrowLeft": ("ArrowLeft", 37), "ArrowRight": ("ArrowRight", 39)}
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
            # gamma's header, pressed and moved above alpha's
            x, y = self.center(page, "%s.querySelector('.repo-group-title')" % self.group("gamma"))
            _, top = self.center(page, "%s.querySelector('.repo-group-title')" % self.group("alpha"))
            self.mouse(page, "mousePressed", x, y)
            for i in range(1, 13):
                self.mouse(page, "mouseMoved", x, y + (top - 20 - y) * i / 12)
            self.mouse(page, "mouseReleased", x, top - 20, 0)
            page.wait_for("JSON.stringify(%s) === %s" % (GROUPS, jsl(["gamma", "alpha", "beta"])), 5, "gamma on top")
            studio_support.wait_until(lambda: self.stack.layout()["groups"][0].endswith("/gamma"), 5)
            self.assertTrue(self.stack.layout()["groups"][0].endswith("/gamma"))
            self.assertFalse(page.eval("%s.classList.contains('is-collapsed')" % self.group("gamma")), "a drag is no click")
        with self.step(page, "move-card"):
            page.eval("%s.focus()" % self.card("g2"))
            self.press(page, "ArrowUp", "alt")
            page.wait_for("%s.querySelector('.agent-card') === %s" % (self.group("gamma"), self.card("g2")), 5, "g2 first in gamma")
            g2 = self.card_key("g2")
            self.assertTrue(studio_support.wait_until(lambda: any(v[:1] == [g2] for v in self.stack.layout()["cards"].values()), 5),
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
            # a click on its head, on the name or beside it, folds it too; the chevron shows then, with the pointer away
            for where in ("%s.querySelector('.repo-group-title')", "%s.querySelector('.repo-group-head')"):
                self.click(page, where % self.group("gamma"))
                page.wait_for("%s.classList.contains('is-collapsed')" % self.group("gamma"), 5, "a click on the head folds the group")
                self.away(page)
                page.wait_for("getComputedStyle(%s.querySelector('.repo-group-fold')).opacity === '1'" % self.group("gamma"), 5, "its chevron stays")
                self.click(page, where % self.group("gamma"))
                page.wait_for("!%s.classList.contains('is-collapsed')" % self.group("gamma"), 5, "and opens it")
        with self.step(page, "fold-card"):
            page.eval("%s.focus()" % self.card("b1"))
            self.press(page, "ArrowLeft")
            page.wait_for("%s.classList.contains('is-folded')" % self.card("b1"), 5, "b1 folded")
            want = {self.card_key("b1"): True}
            studio_support.wait_until(lambda: self.stack.layout()["folded"] == want, 5)
            self.assertEqual(self.stack.layout()["folded"], want, "the fold is kept by the server")
            self.assertLess(page.eval("%s.getBoundingClientRect().height" % self.card("b1")), 48)
            self.press(page, "z", "ctrl")
            page.wait_for("!%s.classList.contains('is-folded')" % self.card("b1"), 5, "Ctrl+Z opens it again")
            self.hover_click(page, "%s.querySelector('.agent-card-fold')" % self.card("b1"))
            page.wait_for("%s.classList.contains('is-folded')" % self.card("b1"), 5, "its ⌄ folds it")
            # folded: ⌃ ⋯ ✕ in its line, ⌃ opens it again
            self.assertEqual(page.eval("[...%s.querySelector('.agent-card-top-acts').children].map((b) => b.className)" % self.card("b1")),
                             ["agent-card-fold", "agent-card-more", "agent-card-close"])
            self.hover_click(page, "%s.querySelector('.agent-card-fold')" % self.card("b1"))
            page.wait_for("!%s.classList.contains('is-folded')" % self.card("b1"), 5, "its ⌃ opens it")
            self.hover_click(page, "%s.querySelector('.agent-card-fold')" % self.card("b1"))
            page.wait_for("%s.classList.contains('is-folded')" % self.card("b1"), 5, "folded again")
            self.click(page, "%s.querySelector('.agent-card-name')" % self.card("b1"))
            page.wait_for("%s.classList.contains('active') && !%s.classList.contains('is-folded')" % (self.card("b1"), self.card("b1")),
                          5, "opening its tab opens the card")
        head = "%s.querySelector('.repo-group-head')" % self.group("gamma")
        with self.step(page, "the-head-holds-still-on-hover"):
            # a sign as the repository's git status draws it (this stack runs no git scan): it stays where it is, under the pointer. A redraw of
            # the list does not know of it: it is put back in the same task
            page.eval("(() => { const put = () => { const sig = %s?.querySelector('.repo-group-sig'); if (!sig || sig.querySelector('.repo-main-pill')) return;"
                      " const b = document.createElement('button'); b.type = 'button'; b.className = 'repo-main-pill is-dirty';"
                      " b.textContent = '●1'; b.onclick = () => { window.__signClicked = true; }; sig.appendChild(b); }; put();"
                      " new MutationObserver(put).observe(document.getElementById('sidebar-agents'), { childList: true, subtree: true }); })()" % head)
            sign = "%s.querySelector('.repo-group-sig .repo-main-pill')" % head
            add = "%s.querySelector('.repo-add-btn')" % head
            more = "%s.querySelector('.repo-more-btn')" % head
            places = "[(%s).getBoundingClientRect().height, (%s).getBoundingClientRect().left, (%s).getBoundingClientRect().left]" % (
                head, sign, add)
            self.away(page)
            rest = page.eval(places)
            self.assertEqual(page.eval("getComputedStyle(%s).opacity" % more), "0", "⋯ hides at rest and fades in on hover")
            self.assertEqual(page.eval("[(%s).getBoundingClientRect().width, (%s).getBoundingClientRect().width]" % (more, add)), [22, 22])
            self.assertEqual(page.eval("(%s).getBoundingClientRect().left - (%s).getBoundingClientRect().right" % (add, more)), 1)
            x, y = self.center(page, "%s.querySelector('.repo-group-title')" % head)
            self.mouse(page, "mouseMoved", x, y, 0)
            page.wait_for("getComputedStyle(%s).opacity === '1'" % more, 5, "⋯ fades in on hover")
            self.assertEqual(page.eval(places), rest, "the head's height, the sign and + do not move on hover")
            self.assertLessEqual(rest[0], 56, "two lines at most")
            self.assertLessEqual(page.eval("(%s).getBoundingClientRect().right" % head) - page.eval("(%s).getBoundingClientRect().right" % add), 14,
                                 "+ is in the corner")
            self.hover_click(page, sign)
            self.assertTrue(page.eval("window.__signClicked === true"), "a click on a sign reaches it on hover")
        with self.step(page, "the-card-corner-holds-still-on-hover"):
            card = self.card("b1")
            box = "((e) => { const r = e.getBoundingClientRect(); return [Math.round(r.left), Math.round(r.top), r.width, r.height]; })"
            corner = "[%s(%s), %s(%s.querySelector('.agent-card-name')), %s(%s.querySelector('.agent-card-line'))]" % (
                box, card, box, card, box, card)
            self.away(page)
            rest = page.eval(corner)
            self.assertIsNone(page.eval("%s.querySelector('.agent-card-alt')" % card), "no Alt+N shortcut noise on cards")
            x, y = self.center(page, "%s.querySelector('.agent-card-name')" % card)
            self.mouse(page, "mouseMoved", x, y, 0)
            page.wait_for("getComputedStyle(%s.querySelector('.agent-card-top-acts')).opacity === '1'" % card, 5, "fold/more/close on Row 1 hover")
            self.assertEqual(page.eval(corner), rest, "the card, its name and its subtitle do not move on hover")
            fold, more, close = page.eval("['.agent-card-fold', '.agent-card-more', '.agent-card-close'].map((q) => %s(%s.querySelector(q)))"
                                          % (box, card))
            self.assertEqual([b[2:] for b in (fold, more, close)], [[20, 20]] * 3, "one size of mini button")
            self.assertEqual(fold[1], more[1], "fold and more vertically aligned on Row 1")
            self.assertEqual(more[1], close[1], "more and close vertically aligned on Row 1")
            self.assertEqual(more[0] - (fold[0] + 20), 1, "fold and more 1px apart")
            self.assertEqual(close[0] - (more[0] + 20), 1, "more and close 1px apart")
            edge = page.eval("%s(%s)" % (box, card))
            self.assertEqual(edge[0] + edge[2] - (close[0] + 20), 5, "✕ flush right with Row 1 column")
        with self.step(page, "a-card-has-two-lines-whatever-it-says"):
            card = self.card("a1")
            self.assertEqual(page.eval("getComputedStyle(%s).borderTopWidth" % card), "0px")
            line = "%s.querySelector('.agent-card-line')" % card
            measure = "[%s, %s].map((e) => e.getBoundingClientRect().height)" % (card, line)
            rest = page.eval(measure)
            page.eval("(() => { const m = %s.querySelector('.agent-card-msg'); m.hidden = false; m.textContent = 'reading '.repeat(40); })()" % line)
            self.assertEqual(page.eval(measure), rest)
        with self.step(page, "the-context-cools-with-age"):
            colour = ("(async (ago, st) => { const m = await import('/app/sysop-context.js'); const b = m.makeRepoCtxPill({ key: 'k', repo: 'gamma',"
                      " state: st, at: Date.now() - ago }); %s.querySelector('.repo-group-sig').appendChild(b);"
                      " const out = [b.dataset.age || '', getComputedStyle(b.querySelector('svg')).color]; b.remove(); return out; })" % head)
            fresh, aging, stale, failed = (page.eval("%s(%d, %s)" % (colour, ago, js(st))) for ago, st in (
                (10 * 60000, "ready"), (5 * 3600000, "ready"), (3 * 86400000, "ready"), (0, "failed")))
            self.assertEqual([fresh[0], aging[0], stale[0], failed[0]], ["fresh", "aging", "stale", ""])
            self.assertEqual(len({fresh[1], aging[1], stale[1], failed[1]}), 4, "each state its own colour")
        gamma_dock = "%s.querySelectorAll('.repo-dock-face').length" % self.group("gamma")
        gamma_doze = "%s.querySelectorAll('.agent-card.is-folded[data-tide=auto]').length" % self.group("gamma")
        asleep = "document.querySelectorAll('#sidebar-agents .repo-dock-face, #sidebar-agents .agent-card.is-folded[data-tide=auto]').length"
        density = "document.querySelector('.tide-seg button[data-density=%s]')"
        with self.step(page, "density"):
            # b1 is the open tab; the others are quiet
            self.assertTrue(page.eval("%s.classList.contains('active')" % self.card("b1")))
            self.click(page, density % "focus")
            page.wait_for("%s === 2" % gamma_dock, 5, "Focus: gamma's quiet agents in its dock")
            self.assertTrue(page.eval("!!%s" % self.card("b1")), "the open tab stays a card")
            self.assertTrue(page.eval("!!document.querySelector('.tide-wake-all')"), "sleepers in two repositories: wake all")
            self.assertTrue(studio_support.wait_until(lambda: self.stack.layout()["prefs"]["density"] == "focus", 5),
                            "kept by the server")
            self.click(page, density % "all")
            page.wait_for("%s === 0" % asleep, 5, "All: every card whole")
            self.click(page, density % "tide")
            self.assertTrue(studio_support.wait_until(lambda: self.stack.layout()["prefs"]["density"] == "tide", 5))
        with self.step(page, "a-quiet-card-dozes"):
            self.stack.choose(fold_after_min=5)
            page.wait_for("(%s).title.includes(' 5 min')" % (density % "tide"), 5, "the page has the new minutes")
            page.eval("window.__shift = 7 * 60000")
            self.away(page)
            page.wait_for("%s === 2" % gamma_doze, 5, "gamma's two quiet agents doze after 5 minutes")
            self.assertLess(page.eval("%s.getBoundingClientRect().height" % self.card("g1")), 48)
        with self.step(page, "nothing-changes-under-the-pointer"):
            x, y = self.center(page, "%s.querySelector('.repo-group-title')" % head)
            self.mouse(page, "mouseMoved", x, y, 0)
            page.eval("window.__shift = 17 * 60000")
            self.state(self.tabs["a1"], "working")  # a redraw while the pointer is on the list
            page.wait_for("%s.dataset.axis === 'working'" % self.card("a1"), 10, "the list was drawn again")
            self.assertEqual(page.eval(gamma_doze), 2, "still dozing: the tide waits while the pointer is on the list")
            self.assertEqual(page.eval(gamma_dock), 0)
            self.away(page)
            page.wait_for("%s === 2" % gamma_dock, 5, "the pointer gone, they go to the dock")
            # a1's turn ends: its answer is new (the Inbox counts it, in the foot); read, it is quiet too
            self.state(self.tabs["a1"], "idle")
            page.wait_for("!!document.querySelector('.attn-badge[data-kind=ready]')", 10, "a1's answer in the Inbox")
            self.click(page, "document.querySelector('#sidebar-inbox [data-attn-toggle]')")
            self.hover_click(page, "document.querySelector('.attn-read-all')")
            page.wait_for("!!document.querySelector('.attn-foot[data-empty]')", 5, "read: nothing waits")
            self.press(page, "Escape")
            page.wait_for("!document.querySelector('.attn-pop')", 5, "Esc closes the list")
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
        with self.step(page, "a-card-read-starts-its-clock-again"):
            # woken at minute 17 (5 minutes a round); at minute 21 the user reads g1 for a moment; at minute 23 g2 dozes, g1 does not
            g1 = self.card_key("g1")
            seen = lambda: self.stack.layout()["seen"].get(g1, 0)  # noqa: E731
            page.eval("window.__shift = 21 * 60000")
            self.settle(page)
            x, y = self.center(page, self.card("g1"))
            self.mouse(page, "mouseMoved", x, y, 0)
            at = page.eval("Date.now()")
            self.assertTrue(studio_support.wait_until(lambda: seen() >= at, 5), "read for a moment: g1 is seen now, on the server")
            page.wait_for("%s.querySelector('.tide-ring').dataset.left === '100'" % self.card("g1"), 5,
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
            self.assertTrue(studio_support.wait_until(lambda: self.status_of("b1") == "working", 10), "b1 works")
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
                lambda: self.stack.layout()["groups"][0].endswith("/" + last), 5), "kept by the server")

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
    """The phone's drawer (a touch screen: nothing hovers) shows the tide as the sidebar does: what sleeps, and what moves."""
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

    def test_the_drawer_shows_who_sleeps_and_slides_what_the_tide_moves(self):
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
        fuse = "Number((%s).querySelector('.tide-ring').dataset.left)" % self.row("a1")
        with self.step(page, "phone-awake"):
            page.eval(toggle)
            page.wait_for(opened, 5, "the drawer open")
            page.wait_for("%s.dataset.axis === 'working' && %s.dataset.axis === 'idle'" % (self.row("g1"), self.row("a1")), 10, "their states")
            self.assertEqual(page.eval(name % ("%s.querySelector('.t3-spinner')" % self.row("g1"))), "sb-spin", "working row spins T3 spinner")
            self.assertTrue(page.eval("!%s.querySelector('.pixel-zz')" % self.row("a1")), "borderless mascot has no floating z")
            self.assertTrue(page.eval("!%s.querySelector('.t3-spinner')" % self.row("a1")), "idle row has no spinner")
            self.minutes(page, 8)
            page.wait_for("%s < 60" % fuse, 5, "its fuse empties with the clock")
        with self.step(page, "phone-doze"):
            whole = page.eval("%s.offsetHeight" % self.row("a1"))
            self.minutes(page, 16)
            page.wait_for("%s.classList.contains('is-dozing')" % self.row("a1"), 5, "it dozes, the drawer open")
            slide = page.eval("window.__slides.find((x) => x.row === %s)" % js(self.tabs["a1"]))
            self.assertEqual(slide["from"].get("height"), "%dpx" % whole, "it shrinks from a whole row")
            self.assertEqual(page.eval(name % ("%s.querySelector('.tide-zzz i')" % self.row("a1"))), "tide-drift", "zZz on its line")
        with self.step(page, "phone-dock"):
            self.minutes(page, 46)
            face = "document.querySelector('#sessions-sheet .repo-dock-face[data-dock-for=%s]')" % js(self.tabs["a1"])
            page.wait_for("!!%s" % face, 5, "it goes to the dock")
            self.assertTrue(page.eval("window.__slides.some((x) => x.face === %s)" % js(self.tabs["a1"])), "its face slides there")
            wake = "%s.closest('.repo-dock').querySelector('.repo-dock-wake')" % face
            self.assertEqual(page.eval("[...%s.children].map((x) => getComputedStyle(x).opacity)" % wake), ["1", "1"],
                             "the sleep sign and the words that wake it, both there without a hover")
            page.wait_for("%s.getBoundingClientRect().height > 0" % wake, 5)
            page.eval("%s.click()" % wake)
            page.wait_for("!!%s && !%s.classList.contains('is-dozing')" % (self.row("a1"), self.row("a1")), 5, "a press wakes it")
        with self.step(page, "phone-closed"):
            # the tide moves with the drawer closed: opened, every row starts from the place it had and then slides
            page.eval("document.querySelectorAll('.tide-wake-all, #sessions-sheet .repo-dock-wake').forEach((b) => b.click())")
            page.wait_for("!!%s && !%s.classList.contains('is-dozing')" % (self.row("b1"), self.row("b1")), 5, "b1 awake too")
            page.eval(toggle)
            page.wait_for("!(%s)" % opened, 5, "the drawer closed")
            page.wait_for("document.getElementById('sessions-sheet').getAnimations({ subtree: true })"
                          ".every((a) => a instanceof CSSAnimation)", 5, "at rest")
            tops = "[%s].map((r) => Math.round(r.getBoundingClientRect().top))" % ", ".join(self.row(k) for k in ("a1", "b1", "g1", "g2"))
            before = page.eval(tops)
            self.minutes(page, 46 + 16)
            page.wait_for("%s.classList.contains('is-dozing')" % self.row("a1"), 5, "a1 dozes out of sight")
            self.assertEqual(page.eval("window.__slides.length"), 0, "nothing slides unseen")
            self.assertNotEqual(page.eval(tops), before)
            self.assertEqual(page.eval("(() => { %s; return %s; })()" % (toggle, tops)), before, "opened: from the places they had")
            page.wait_for("JSON.stringify(%s) !== %s" % (tops, jsl(before)), 5, "then the tide goes out in sight")


if __name__ == "__main__":
    unittest.main()
