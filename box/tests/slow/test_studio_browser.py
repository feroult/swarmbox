"""A browser smoke test of the Web Studio: the worktree's blocks over a private herdr-core, in headless Chromium, at a desk and a
phone size. It catches what no fast test sees: an exception at boot, a missing tab list, a dead Settings section, a shortcut that opens
nothing, a page that does not render.

The stack (tests/support/studio_support.py) shares nothing with the box it runs in: its own HOME, XDG_*, SB_RUN_DIR, a
fake for every swarmbox-* program (the sysop included), no HC_* variable. Like every test that starts a real herdr-core or a browser it
needs SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh sets it; on a development box: SWARMBOX_TEST_REAL=1 python3 tests/slow/test_studio_browser.py)
and skips with a reason when hc, node, chromium or the Studio's node_modules are missing. Screenshots are taken only when a check fails,
into $SWARMBOX_TEST_SHOTS or a kept temporary folder named in the failure.
"""
import contextlib
import json
import os
import subprocess
import sys
import tempfile
import time
import unittest
import unittest.mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402
from holding_proxy import HoldingProxy  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()
TABS = ("alpha", "beta")
DESK = (1280, 860, False)
PHONE = (390, 844, True)
# The Studio asks the voice what it can do; this stack runs no voice addon, so that one probe is refused by design.
EXPECTED = ("/voice/v1",)


def js(value):
    return json.dumps(value)


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class StudioInTheBrowser(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.stack = studio_support.StudioStack(tabs=TABS)
        try:
            cls.stack.start()
        except BaseException:
            cls.stack.stop()
            raise
        cls.addClassCleanup(cls.stack.stop)

    def open(self, size, path="/", init=None, base=None):
        width, height, mobile = size
        page = self.stack.browser.new_page(width, height, mobile)
        self.addCleanup(page.close)
        # a first visit would start the guided tour over the page; this browser has "seen" it
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); } catch (_) {}")
        page.add_init_script("{ const R = WebSocket; window.__heard = 0; window.WebSocket = class extends R { constructor(u, p) { super(u, p);"
                             " this.addEventListener('message', () => { window.__heard = performance.now(); }); } }; }")
        if init:
            page.add_init_script(init)
        page.navigate((base or self.stack.url) + path)
        if path == "/":
            # settled: the tab list came over /box/v1/listen and the active tab's terminal is mounted (a tap before that can be undone)
            page.wait_for("(() => { const t = document.getElementById('sidebar-tabs')?.textContent || '';"
                          " return %s.every((n) => t.includes(n)) && !!document.querySelector('#terminal .xterm'); })()"
                          % js(list(TABS)), 20, "the Studio to list its tabs and mount a terminal")
        return page

    def freeze(self, page):
        """The box stops answering. What it said while the page opened is in first: a word of it that comes later would pass for an answer."""
        page.wait_for("!performance.getEntriesByType('resource').some((r) => performance.now() - r.responseEnd < 500) && performance.now() - window.__heard > 500", 15, "a quiet page")
        self.stack.freeze()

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

    def assert_no_errors(self, page):
        errors = [e for e in page.errors if not any(x in e for x in EXPECTED)]
        self.assertEqual(errors, [], "the page reported errors")

    def blur(self, page):
        # the desk focuses the terminal, which keeps Ctrl+K for the shell (kill-line): the shortcuts are tried from the page itself
        page.eval("document.activeElement && document.activeElement.blur && document.activeElement.blur(), true")

    def wait_tabs(self, page, container):
        page.wait_for("(() => { const t = document.getElementById(%s)?.innerText || ''; return %s.every((n) => t.includes(n)); })()"
                      % (js(container), js(list(TABS))), 15, "the tabs %s in #%s" % (", ".join(TABS), container))

    def check_settings(self, page):
        page.eval("document.querySelector('[data-open-settings]').click(), true")
        page.wait_for("document.getElementById('settings-overlay').classList.contains('open')", 5, "the Settings dialog")
        sections = page.eval("[...document.querySelectorAll('#settings-nav .snav-item[data-section]')].map((b) => b.dataset.section)")
        self.assertGreaterEqual(len(sections), 5, sections)
        for section in sections:
            with self.subTest(section=section):
                page.eval("document.querySelector('#settings-nav .snav-item[data-section=%s]').click(), true" % js(section))
                page.wait_for(
                    "(() => { const b = document.querySelector('#settings-nav .snav-item[data-section=%s]');"
                    " const h = document.getElementById('settings-title'); const body = document.getElementById('settings-body');"
                    " return b.classList.contains('active') && h.textContent.trim() === b.textContent.trim()"
                    " && body.innerText.trim().length > 0; })()" % js(section), 5, "the %s section with its heading" % section)
        page.key("Escape")
        page.wait_for("!document.getElementById('settings-overlay').classList.contains('open')", 5, "Esc closing Settings")

    def check_settings_outside(self, page):
        # a window over the Studio: a press inside it released outside (a text selected) leaves it open, a click outside closes it
        def mouse(kind, x, y):
            page.send("Input.dispatchMouseEvent", {"type": kind, "x": x, "y": y, "button": "left", "clickCount": 1})
        is_open = "document.getElementById('settings-overlay').classList.contains('open')"
        page.eval("document.querySelector('[data-open-settings]').click(), true")
        page.wait_for(is_open + " && document.getElementById('settings-dialog').getAnimations().length === 0", 5, "the Settings window")
        box = page.eval("(() => { const r = document.getElementById('settings-find').getBoundingClientRect();"
                        " return {x: r.x + 20, y: r.y + r.height / 2}; })()")
        mouse("mousePressed", box["x"], box["y"])
        mouse("mouseReleased", 8, 8)
        self.assertTrue(page.eval(is_open), "a drag that ends outside closed Settings")
        mouse("mousePressed", 8, 8)
        mouse("mouseReleased", 8, 8)
        page.wait_for("!" + is_open, 5, "a click outside closing Settings")

    def check_settings_focus(self, page):
        # opened from the keyboard on its toolbar button: the focus moves in, 20 Shift+Tabs from its first control (it has more than 20
        # after it, so going back is what would leave it) stay inside, Esc gives it back to the button
        page.eval("(window.__opener = [...document.querySelectorAll('[data-open-settings]')].find((b) => b.offsetParent)).focus(), true")
        page.key("Enter")
        page.wait_for("document.getElementById('settings-dialog').contains(document.activeElement)", 5, "the focus moving into Settings")
        outside = []
        for _ in range(20):
            page.key("Tab", "shift")
            out = page.eval("(() => { const a = document.activeElement; return document.getElementById('settings-dialog').contains(a)"
                            " ? '' : (a.id || a.className || a.tagName); })()")
            if out:
                outside.append(out)
        self.assertEqual(outside, [], "Shift+Tab left the Settings dialog")
        page.key("Escape")
        page.wait_for("document.activeElement === window.__opener && document.getElementById('settings-overlay').inert", 5,
                      "Esc giving the focus back to the Settings button, the dialog inert")

    def check_panel(self, page, key, name, heading_ready):
        self.blur(page)
        page.key(key, "alt")
        page.wait_for("(() => { const f = document.getElementById('page-panel-frame');"
                      " return !document.getElementById('page-panel-backdrop').classList.contains('hidden')"
                      " && f.getAttribute('src') === %s && f.contentDocument?.readyState === 'complete'"
                      " && (%s)(f.contentDocument); })()" % (js("/%s?embed=1" % name), heading_ready), 10,
                      "Alt+%s opening the %s panel" % (key.upper(), name))
        page.key("Escape")
        page.wait_for("document.getElementById('page-panel-backdrop').classList.contains('hidden')", 5, "Esc closing the panel")

    def test_desk_sidebar_settings_palette_and_panels(self):
        page = self.open(DESK)
        with self.step(page, "sidebar"):
            self.wait_tabs(page, "sidebar-tabs")
        with self.step(page, "boot-stopped"):
            # the splash is gone after its fade, and the stage loader (same emblem) is idle: no boot loop runs for the session
            page.wait_for("!document.getElementById('sb-boot') && !document.getAnimations().some((a) => /^sb-boot-/.test(a.animationName))",
                          5, "the boot splash removed after its fade and no boot loop running")
        with self.step(page, "settings-focus"):
            self.check_settings_focus(page)
        with self.step(page, "settings"):
            self.check_settings(page)
            self.check_settings_outside(page)
        with self.step(page, "palette"):
            self.blur(page)
            page.key("k", "ctrl")
            page.wait_for("!!document.querySelector('.cmdk .cmdk-input') && document.activeElement?.classList.contains('cmdk-input')",
                          5, "Ctrl+K opening the command palette")
            page.key("Escape")
            page.wait_for("!document.querySelector('.cmdk')?.offsetParent", 5, "Esc closing the palette")
        with self.step(page, "usage-panel"):
            self.check_panel(page, "u", "usage", USAGE_READY)
        with self.step(page, "previews-panel"):
            self.check_panel(page, "p", "previews", PREVIEWS_READY)
        with self.step(page, "errors"):
            self.assert_no_errors(page)

    def test_desk_keyboard_only(self):
        # from the top of the page, as a person who has not clicked anywhere: the skip link, the sidebar's buttons, then the tab list
        # as ONE stop (the selected row); ↓ and Enter switch tab; 40 Tabs never land on a hidden element or a cached terminal
        page = self.open(DESK)
        with self.step(page, "keyboard"):
            # the desk gives the focus to the terminal once it has its screen: only then is nothing going to take it back
            page.wait_for("!!document.querySelector('.term-pane.active:not(.hydrating)')"
                          " && !!document.activeElement.closest('.term-pane.active')", 10, "the terminal settled, with the focus")
            page.eval(FROM_THE_TOP)
            walk = []
            for _ in range(40):
                page.key("Tab")
                walk.append(page.eval(FOCUSED))
            self.assertEqual(walk[0]["id"], "skip-to-terminal", walk[:3])
            rows = [i for i, f in enumerate(walk) if f["row"]]
            # skip link, About, Collapse sidebar, Search, the list's menu, New agent, New terminal tab: the list is the 8th stop, and one stop for
            # all its rows
            self.assertTrue(rows and rows[0] < 8, walk[:9])
            self.assertEqual(len(rows), 1, [walk[i] for i in rows])
            hidden = [f for f in walk if f["hidden"]]
            self.assertEqual(hidden, [], "Tab landed on a hidden element")
            page.eval(FROM_THE_TOP)
            for _ in range(rows[0] + 1):
                page.key("Tab")
            page.key("ArrowDown")
            page.key("Enter")
            page.wait_for("document.getElementById('term-ctx-title').textContent === %s"
                          " && document.getElementById('term-toast').textContent.includes(%s)"
                          " && !!document.activeElement.closest('.term-pane.active')" % (js(TABS[1]), js(TABS[1])), 5,
                          "↓ + Enter opening %s, announced, with the focus in its terminal" % TABS[1])
            # back to the first tab (the other cases expect it), from its row: Home + Enter
            page.eval("document.querySelector('#sidebar-tabs [data-row-for][tabindex=\"0\"]').focus(), true")
            page.key("Home")
            page.key("Enter")
            page.wait_for("document.getElementById('term-ctx-title').textContent === %s" % js(TABS[0]), 5, "Home + Enter")
        with self.step(page, "errors"):
            self.assert_no_errors(page)

    def test_desk_choices_and_the_new_agent_search_in_the_accessibility_tree(self):
        # what a screen reader gets (CDP Accessibility.getFullAXTree): Settings › Box's four choices are lists or groups of buttons
        # named by their rows, one button pressed in each group; the New agent search is a combobox whose active descendant is the highlighted row
        page = self.open(DESK)

        def ax():
            nodes = page.send("Accessibility.getFullAXTree")["nodes"]
            role = lambda n: (n.get("role") or {}).get("value")  # noqa: E731
            name = lambda n: (n.get("name") or {}).get("value") or ""  # noqa: E731
            prop = lambda n, k: next((p["value"] for p in n.get("properties") or [] if p["name"] == k), None)  # noqa: E731
            return nodes, role, name, prop

        with self.step(page, "choices"):
            page.eval("document.querySelector('[data-open-settings]').click(), true")
            page.eval("document.querySelector('#settings-nav .snav-item[data-section=\"box\"]').click(), true")
            ids = "['s-seg-boot-mode', 's-seg-ui-language', 's-seg-agent-language', 's-seg-worktree-mode']"
            page.wait_for(ids + ".every((id) => document.getElementById(id + '-choice'))", 5, "Settings › Box's choices")
            nodes, role, name, prop = ax()
            # a few short values are segments (a group of pressed buttons), the others a list
            named = {name(n) for n in nodes if role(n) in ("combobox", "group")}
            for title in page.eval(ids + ".map((id) => document.getElementById(id).textContent)"):
                self.assertIn(title, named)
            segs = page.eval("[...document.querySelectorAll('#settings-body .s-seg')].map((g) => g.querySelectorAll('[aria-pressed=\"true\"]').length)")
            self.assertTrue(segs and set(segs) == {1}, segs)
            page.key("Escape")
            page.wait_for("!document.getElementById('settings-overlay').classList.contains('open')", 5, "Esc closing Settings")
        with self.step(page, "combobox"):
            page.eval("document.getElementById('btn-new-agent').click(), true")
            page.wait_for("document.activeElement?.classList.contains('nag-input')", 5, "the New agent search, focused")
            page.key("ArrowDown")
            nodes, role, name, prop = ax()
            box = next(n for n in nodes if role(n) == "combobox" and name(n) == page.eval("document.activeElement.getAttribute('aria-label')"))
            active = ((prop(box, "activedescendant") or {}).get("relatedNodes") or [{}])[0].get("backendDOMNodeId")
            selected = [n for n in nodes if role(n) == "option" and (prop(n, "selected") or {}).get("value") is True]
            self.assertEqual(len(selected), 1, selected)
            self.assertEqual(active, selected[0].get("backendDOMNodeId"))
            listbox = next(n for n in nodes if role(n) == "listbox" and name(n))
            self.assertTrue(name(listbox))
            page.key("Escape")
        with self.step(page, "errors"):
            self.assert_no_errors(page)

    def test_desk_a_dropped_terminal_is_a_polite_status_in_the_accessibility_tree(self):
        # the server's terminal socket drops and stays down (every new one closes at once, without reaching the server) while the box
        # answers: that terminal's own notice is a status named by its words, and the connection card stays out of it
        drop = ("(() => { const Real = window.WebSocket; window.__sockets = [];"
                " window.WebSocket = class extends Real { constructor(url, p) {"
                "  if (window.__ptyDown && String(url).includes('/terminal')) {"
                "   const fake = { url: String(url), readyState: 0, send() {}, close() {} };"
                "   setTimeout(() => { fake.readyState = 3; if (fake.onclose) fake.onclose({}); }, 20); return fake; }"
                "  super(url, p); window.__sockets.push(this); } }; })()")
        page = self.open(DESK, init=drop)
        with self.step(page, "offline-status"):
            page.eval("window.__ptyDown = true; for (const s of window.__sockets) if (s.url.includes('/terminal')) s.close(); true")
            page.wait_for("document.getElementById('term-wrap').classList.contains('term-offline')"
                          " && !document.getElementById('conn-alone').hidden", 10, "the terminal's own notice")
            self.assertRegex(page.eval("document.getElementById('conn-alone').innerText"), "(Reconnecting to|Reconectando a) (alpha|beta)")
            self.assertEqual(page.eval("document.getElementById('conn-card').dataset.state"), "none")
            nodes = page.send("Accessibility.getFullAXTree")["nodes"]
            self.assertTrue([n for n in nodes if (n.get("role") or {}).get("value") == "status"])
            self.assertIsNone(page.eval("document.getElementById('term-stage-loader').getAttribute('aria-hidden')"))
        with self.step(page, "errors"):
            self.assert_no_errors(page)

    def test_a_box_that_does_not_answer_is_told_once_over_the_open_settings(self):
        # the server is frozen (its sockets stay open and silent), as behind a proxy that holds them: whatever the size, one card over the
        # dialog, whole on the screen, its button in the reach of the pointer and of Tab; it ends when the box answers
        top = ("(() => { const c = document.getElementById('conn-card'), r = c.getBoundingClientRect(), b = document.getElementById('conn-retry')"
               ".getBoundingClientRect(); const at = (x, y) => c.contains(document.elementFromPoint(x, y));"
               " return r.left >= 0 && r.right <= innerWidth && at(r.x + 20, r.y + r.height / 2) && at(b.x + b.width / 2, b.y + b.height / 2); })()")
        for size in (DESK, PHONE):
            with self.subTest(size=size):
                # __ahead moves the page's clock, for the steps that come after 10 s
                page = self.open(size, init="{ const n = Date.now.bind(Date); window.__ahead = 0; Date.now = () => n() + window.__ahead; }")
                page.eval("document.getElementById('btn-sidebar-settings').click(), true")
                page.wait_for("!!document.querySelector('.settings-overlay.open')", 5, "Settings")
                self.freeze(page)
                try:
                    with self.step(page, "card"):
                        page.eval("window.dispatchEvent(new Event('focus')), true")
                        page.wait_for("document.getElementById('conn-card').dataset.state === 'waiting'", 5, "the card")
                        page.eval("window.__ahead += 10000; import('/app/connection.js').then((m) => m.syncConnection()).then(() => true)")
                        page.wait_for("document.getElementById('conn-card').dataset.state === 'retry'", 5, "Retry now")
                        self.assertTrue(page.eval(top), "the card is under the dialog, or cut")
                        self.assertLess(page.eval("(() => { const r = document.getElementById('conn-card').getBoundingClientRect();"
                                                  " return Math.abs(r.x + r.width / 2 - innerWidth / 2) + Math.abs(r.y + r.height / 2 - innerHeight / 2); })()"), 4,
                                        "the card is not in the middle")
                        close = "[...document.querySelectorAll('.settings-dialog button')].filter((b) => /close|back/.test(b.id) && b.offsetParent)"
                        self.assertEqual(page.eval("%s.map((b) => { const r = b.getBoundingClientRect(); return b.contains("
                                                   "document.elementFromPoint(r.x + r.width / 2, r.bottom - 3)); })" % close), [True],
                                         "the card covers the way out of Settings")
                        self.assertTrue(page.eval("document.getElementById('conn-alone').hidden"), "a second notice in the terminal")
                        for _ in range(80):
                            page.key("Tab")
                            if page.eval("document.activeElement.id") == "conn-retry":
                                break
                        self.assertEqual(page.eval("document.activeElement.id"), "conn-retry")
                finally:
                    self.stack.thaw()
                with self.step(page, "back"):
                    page.wait_for("['back', 'none'].includes(document.getElementById('conn-card').dataset.state)", 10, "the box answering")
                    page.wait_for("!!document.activeElement.closest('.settings-overlay')", 5, "the focus back in Settings")
                    self.assert_no_errors(page)

    def open_held(self, size):
        """The Studio behind a proxy that can keep connections open and silent: (page, proxy)."""
        proxy = HoldingProxy(int(self.stack.url.rsplit(":", 1)[1]))
        self.addCleanup(proxy.close)
        init = ("{ const R = WebSocket; window.__ws = []; window.WebSocket = class extends R { constructor(u, p) { super(u, p); window.__ws.push(this); } };"
                " window.__cards = []; window.__hidden = false;"
                " Object.defineProperty(document, 'visibilityState', { get: () => (window.__hidden ? 'hidden' : 'visible') });"
                " document.addEventListener('DOMContentLoaded', () => new MutationObserver(() => {"
                "  const c = document.getElementById('conn-card')?.dataset.state, a = document.getElementById('conn-alone');"
                "  for (const w of [c, a && !a.hidden ? 'alone' : 'none']) if (w && w !== 'none' && window.__cards.at(-1) !== w) window.__cards.push(w);"
                " }).observe(document.body, { subtree: true, attributes: true, childList: true })); }")
        page = self.open(size, init=init, base=proxy.url)
        page.wait_for("window.__ws.filter((w) => w.readyState === 1).length >= 2 && !document.querySelector('.term-pane.active.hydrating')", 10, "the sockets")
        return page, proxy

    LIVE = ("window.__ws.some((w) => w.url.includes('/terminal') && w.readyState === 1 && w !== window.__dead)"
            " && !document.querySelector('.term-pane.active.hydrating')"
            " && !document.getElementById('term-wrap').classList.contains('term-offline')")

    def test_a_switch_whose_new_terminal_socket_hangs_connects_by_itself(self):
        page, proxy = self.open_held(PHONE)
        with self.step(page, "hung-switch"):
            proxy.hold = "/terminal"
            page.eval("window.__dead = window.__ws.find((w) => w.url.includes('/terminal')); document.querySelector('#sidebar-tabs .tab-item:not(.active)').click(), true")
            page.wait_for("window.__ws.at(-1).url.includes('/terminal') && window.__ws.at(-1) !== window.__dead", 5, "the switch")
            proxy.hold = None
            page.wait_for(self.LIVE, 10, "the terminal, on another socket")
            self.assertNotIn("waiting", page.eval("window.__cards"), "the box answered all along")

    def test_open_sockets_that_died_in_silence_are_both_replaced(self):
        page, proxy = self.open_held(DESK)
        with self.step(page, "dead-sockets"):
            before = proxy.opened("/terminal")
            page.eval("window.__dead = window.__ws.find((w) => w.url.includes('/terminal')), true")
            proxy.freeze("/box/v1/")
            page.eval("window.dispatchEvent(new Event('focus')), true")
            page.wait_for(self.LIVE, 15, "the terminal, on another socket")
            self.assertEqual(proxy.opened("/terminal"), before + 1)
            page.wait_for("document.getElementById('conn-card').dataset.state === 'none'", 8, "the card gone")

    def test_phone_opened_again_after_its_sockets_were_cut_says_nothing(self):
        page, _ = self.open_held(PHONE)
        with self.step(page, "return"):
            page.eval("window.__hidden = true; document.dispatchEvent(new Event('visibilitychange'));"
                      " window.__dead = window.__ws.find((w) => w.url.includes('/terminal')); for (const w of window.__ws) w.close(); true")
            time.sleep(4)   # past the grace of a page in view
            page.eval("window.__hidden = false; document.dispatchEvent(new Event('visibilitychange')), true")
            page.wait_for(self.LIVE, 6, "the terminal back")
            self.assertEqual(page.eval("window.__cards"), [])

    def test_a_change_made_while_the_box_is_away_waits_and_is_saved_once(self):
        # the quiet-agents choice of Settings, clicked with the server frozen: the card names what waits; Cancel leaves the box as it was;
        # the same click left alone is saved when the box answers, and Settings says so
        fold = "document.querySelector('#s-seg-fold-idle-choice')"
        chosen = fold + ".selectedOptions[0].textContent"
        saved = "fetch('/box/v1/clients/kept?client=studio').then((r) => r.json()).then((d) => d.state.value?.prefs.fold_after_min ?? null)"
        for size in (DESK, PHONE):
            with self.subTest(size=size):
                # __ahead moves the page's clock: a box heard from in the last 5 s is asked at once, with no wait
                page = self.open(size, init="{ const n = Date.now.bind(Date); window.__ahead = 0; Date.now = () => n() + window.__ahead;"
                                            " const f = window.fetch; window.__patches = 0; window.fetch = (u, i) => {"
                                            " if (u === '/box/v1/clients/actions' && JSON.parse(i.body).args.value.prefs.fold_after_min !== window.__was) window.__patches += 1; return f(u, i); }; }")
                page.eval("document.getElementById('btn-sidebar-settings').click(), true")
                page.wait_for("!!document.querySelector('.settings-overlay.open')", 5, "Settings")
                page.eval("document.querySelector('.snav-item[data-section=box]').click(), true")
                page.wait_for("!!%s" % fold, 5, "the choice")
                before = page.eval("(async () => (window.__was = %s.value * 1, %s))()" % (fold, saved))
                other = "((s) => { s.value = [...s.options].find((o) => !o.selected).value; s.dispatchEvent(new Event('change')); return true; })(%s)" % fold
                self.freeze(page)
                page.eval("new Promise((ok) => setTimeout(() => { window.__ahead += 6000; ok(true); }, 300))")   # what was on its way is in
                try:
                    with self.step(page, "wait"):
                        page.eval(other)
                        page.wait_for("!document.getElementById('conn-cancel').hidden", 5, "Cancel on the card")
                        self.assertIn("Settings", page.eval("document.getElementById('conn-hint').textContent"))
                        self.assertEqual(page.eval("document.getElementById('settings-feedback').dataset.tone"), "busy")
                        self.assertTrue(page.eval("%s.classList.contains('is-pending')" % fold), "the choice pressed does not show")
                        # the page draws with the choice in, so taking it back is a new picture: none of them is a word of the box
                        page.eval("import('/app/feed.js').then((m) => { const f = m.theFeed(); f.knows([...f.facts.sessions.values()][0]); return true; })")
                        self.assertGreater(page.eval("document.querySelector('#conn-card .conn-words').getBoundingClientRect().width"), 200, "the words squeezed")
                    with self.step(page, "cancel"):
                        page.eval("document.getElementById('conn-cancel').click(), true")
                        page.wait_for("document.getElementById('settings-feedback').dataset.tone === 'warn'", 5, "the cancelled change told")
                        # the page has drawn the choice back by now, which is no word of the box
                        page.eval("new Promise((ok) => setTimeout(() => ok(true), 300))")
                        page.eval(other)
                        page.wait_for("!document.getElementById('conn-cancel').hidden", 5, "the second change on hold")
                        self.assertEqual(page.eval("window.__patches"), 0, "sent to a box that does not answer")
                finally:
                    self.stack.thaw()
                with self.step(page, "saved"):
                    page.wait_for("window.__patches === 1 && document.getElementById('settings-feedback').dataset.tone === 'ok'", 15, "the change saved")
                    self.assertNotEqual(page.eval(saved), before)
                    self.assertTrue(page.eval(chosen))
                    page.wait_for("document.getElementById('conn-card').dataset.state === 'none'", 5, "the card gone")
                    self.assert_no_errors(page)

    def test_the_studios_other_pages_have_the_one_card_in_the_panel_and_in_a_tab_of_their_own(self):
        # in the panel the Studio around the page speaks, over it; alone, the page has the same card; both end when the box answers
        for where in ("panel", "tab"):
            with self.subTest(where=where):
                page = self.open(DESK)
                frame = "document.getElementById('page-panel-frame')"
                if where == "panel":
                    page.eval("document.querySelector('[data-panel=previews]').click(), true")
                    page.wait_for("/checked/.test(%s.contentDocument?.querySelector('#meta')?.textContent)" % frame, 10, "the previews in the panel")
                else:
                    page.navigate(self.stack.url + "/previews")
                    page.wait_for("/checked/.test(document.querySelector('#meta')?.textContent) && !!document.getElementById('conn-card')", 10, "the previews")
                self.freeze(page)
                try:
                    with self.step(page, where):
                        page.eval(("%s.contentDocument" % frame if where == "panel" else "document") + ".dispatchEvent(new Event('visibilitychange')), true")
                        page.wait_for("document.getElementById('conn-card').dataset.state === 'waiting'", 10, "the card")
                        self.assertEqual(page.eval("(() => { const r = document.getElementById('conn-card').getBoundingClientRect();"
                                                   " return document.elementFromPoint(r.x + 20, r.y + r.height / 2).closest('.conn-card')?.id; })()"), "conn-card")
                        if where == "panel":
                            self.assertEqual(page.eval("%s.contentDocument.querySelectorAll('.conn-card').length" % frame), 0, "a second card in the panel")
                finally:
                    self.stack.thaw()
                with self.step(page, where + "-back"):
                    page.wait_for("document.getElementById('conn-card').dataset.state === 'none'", 15, "the card gone")
                    self.assert_no_errors(page)

    def test_phone_a_key_of_the_row_is_not_kept_for_a_box_that_is_away(self):
        page = self.open(PHONE, init="{ const f = window.fetch; window.__keys = 0; window.fetch = (u, i) => {"
                                     " if (String(u).endsWith('/screens/actions') && i.body.includes('\"keys\"')) window.__keys += 1; return f(u, i); }; }")
        self.freeze(page)
        try:
            with self.step(page, "away"):
                page.eval("window.dispatchEvent(new Event('focus')), true")
                page.wait_for("document.getElementById('conn-card').dataset.state === 'waiting'", 5, "the card")
                page.eval("document.querySelector('button[data-key]').click(), true")
                page.wait_for("/typing|digita/i.test(document.getElementById('conn-hint').textContent)", 3, "the card says that the key waits for nothing")
        finally:
            self.stack.thaw()
        page.wait_for("document.getElementById('conn-card').dataset.state === 'none'", 15, "the card gone")
        self.assertEqual(page.eval("window.__keys"), 0)

    def test_phone_sessions_sheet_and_settings(self):
        page = self.open(PHONE)
        with self.step(page, "sessions-sheet"):
            page.wait_for("document.getElementById('sidebar').getBoundingClientRect().right <= 0"
                          " || getComputedStyle(document.getElementById('sidebar')).visibility === 'hidden'"
                          " || !document.getElementById('sidebar').offsetParent", 10, "the sidebar out of the phone's view")
            # a tap, again if something of the page's start closed the sheet meanwhile (as a person would tap again)
            page.wait_for("document.getElementById('app').dataset.mobileSessions === '1'"
                          " || (document.getElementById('btn-mobile-switcher').click(), false)", 5, "the Sessions sheet opening")
            self.wait_tabs(page, "sessions-sheet-body")
            page.eval("document.getElementById('btn-sessions-close').click(), true")
            page.wait_for("document.getElementById('app').dataset.mobileSessions === '0'", 5, "the Sessions sheet closing")
        with self.step(page, "settings"):
            self.check_settings(page)
        with self.step(page, "errors"):
            self.assert_no_errors(page)

    def test_the_usage_and_previews_pages_render(self):
        for path, ready in (("/usage", USAGE_READY), ("/previews", PREVIEWS_READY)):
            with self.subTest(page=path):
                page = self.open(DESK, path)
                with self.step(page, path.strip("/")):
                    page.wait_for("(%s)(document)" % ready, 10, "%s rendered" % path)
                    self.assert_no_errors(page)

    def test_the_sysop_view_switch_is_a_40_px_target_on_a_phone_and_the_events_chips_hold_one_row(self):
        # the Events view of a running sysop, drawn from a snapshot in each language (the stack's fake sysop is down); measured as laid out
        measure = """(async () => {
          const I = await import('/app/i18n.js');
          const ev = await import('/app/sysop-events.js');
          const { state } = await import('/app/state.js');
          const out = {};
          for (const loc of ['en-US', 'pt-BR']) {
            I.setLocale(loc);
            I.applyI18n(document);
            state.sysopPanel = null;
            state.lastSysopSnap = { up: true, bus: 'connected', settings: {}, events: [], notes: [], automations: [] };
            ev.showSysopEvents();
            const bar = document.querySelector('#sysop-events .sysop-ev-filters');
            const chips = [...bar.querySelectorAll('.sysop-ev-chip')].map((c) => c.getBoundingClientRect());
            const tabs = [...document.querySelectorAll('.sysop-tab')].map((t) => t.getBoundingClientRect());
            out[loc] = { chipTops: [...new Set(chips.map((r) => Math.round(r.top)))].length, fits: bar.scrollWidth <= bar.clientWidth,
              tabH: Math.min(...tabs.map((r) => Math.round(r.height))), tabW: [...new Set(tabs.map((r) => Math.round(r.width)))].length };
          }
          return out;
        })()"""
        for name, size in (("desk", DESK), ("phone", (360, 780, True))):
            page = self.open(size)
            with self.step(page, name):
                got = page.eval(measure)
                for loc, m in got.items():
                    self.assertEqual(m["chipTops"], 1, "%s %s: the chips on one row" % (name, loc))
                    if name == "desk":
                        self.assertTrue(m["fits"], "%s %s: every chip in view at 1280" % (name, loc))
                    else:
                        self.assertGreaterEqual(m["tabH"], 40, "%s %s: Chat / Now / Events are 40 px tall" % (name, loc))
                        self.assertEqual(m["tabW"], 1, "%s %s: one width per segment" % (name, loc))
                self.assert_no_errors(page)

    # real input (G67): CDP mouse, key and touch events, never click() or a scripted focus, so the browser decides where the focus goes
    def mouse(self, page, at):
        x, y = page.center(at)
        for kind in ("mousePressed", "mouseReleased"):
            page.send("Input.dispatchMouseEvent", {"type": kind, "x": x, "y": y, "button": "left", "clickCount": 1})

    def test_a_page_typed_in_keeps_its_tab_when_another_page_wakes_or_switches(self):
        # __cut: the page's new sockets fail, the terminal's until the events socket has spoken (the order that a phone's wake can have)
        init = ("{ const R = WebSocket; window.__ws = []; window.__cut = false; window.WebSocket = class extends R { constructor(u, p) {"
                " super(window.__cut === true || (window.__cut && String(u).includes('/terminal')) ? 'ws://127.0.0.1:9/' : u, p); window.__ws.push(this);"
                " if (String(u).includes('/box/v1/listen')) this.addEventListener('message', () => { if (window.__cut === 'pty') window.__cut = false; }); } }; }")
        shown = "document.getElementById('term-ctx-title').textContent"
        row = "[...document.querySelectorAll('#sidebar-tabs .tab-item')].find((r) => r.textContent.startsWith(%s))"
        other = self.open(DESK, init=init)
        desk = self.open(DESK)

        def go(page, name):
            page.eval("%s.click(), true" % (row % js(name)))
            page.wait_for("%s === %s" % (shown, js(name)), 5, "the switch to %s" % name)

        def type_key():
            desk.send("Input.dispatchKeyEvent", {"type": "keyDown", "key": "1", "text": "1"})
            desk.send("Input.dispatchKeyEvent", {"type": "keyUp", "key": "1"})

        def marker():
            with open(os.path.join(self.stack.env["SB_RUN_DIR"], "herdr-active-tab"), encoding="utf-8") as fh:
                return fh.read().strip()

        with self.step(desk, "wake"):
            time.sleep(1.5)   # past the grace after a page's own first tab
            go(other, "beta")
            desk.wait_for("%s === 'beta'" % shown, 5, "an idle page following")
            other.eval("window.__cut = true; for (const w of window.__ws) w.close(); true")
            go(desk, "alpha")
            time.sleep(1.5)   # past the grace after this page's own switch
            alpha = marker()
            # the events socket comes back first, now, not when its retry timer (slow in a page behind another) says so
            other.eval("window.__cut = 'pty'; import('/app/state.js').then(({ actions }) => actions.connectEvents()).then(() => true)")
            other.wait_for("window.__cut === false && window.__ws.some((w) => w.url.includes('/terminal') && w.readyState === 1)", 20, "the other page back")
            time.sleep(1)
            self.assertEqual(marker(), alpha, "a page that woke made its tab the active one")
            self.assertEqual(desk.eval(shown), "alpha")
        with self.step(desk, "typing"):
            desk.eval("document.querySelector('.term-pane.active .xterm-helper-textarea').focus(), true")
            type_key()
            go(other, "alpha")
            go(other, "beta")
            self.assertTrue(studio_support.wait_until(lambda: marker() != alpha, studio_support.PATIENCE_S), "the other page's switch written down")
            time.sleep(1.5)
            self.assertEqual(desk.eval(shown), "alpha", "another page's switch took the terminal from under the keys")
            beta = marker()
            go(other, "alpha")
            # written down and told to this page: a program's word before that would be written over, or be no change
            self.assertTrue(studio_support.wait_until(lambda: marker() == alpha, studio_support.PATIENCE_S), "the switch back written down")
            desk.wait_for("import('/app/state.js').then((m) => m.state.lastServerActive === m.state.activeId)", 5, "alpha in front for this page too")
            time.sleep(1.5)
            # a program of the box (swarmbox-tabs focus) is followed, typing or not
            with open(os.path.join(self.stack.env["SB_RUN_DIR"], "herdr-active-tab"), "w", encoding="utf-8") as fh:
                fh.write(beta)
            desk.wait_for("%s === 'beta'" % shown, 15, "the page following a program of the box")
            go(desk, "alpha")
            self.assert_no_errors(desk)

    def test_desk_a_press_on_a_tab_from_a_text_field_gives_its_terminal_the_keys(self):
        page = self.open(DESK)
        beta = "[...document.querySelectorAll('#sidebar-tabs .tab-item')].find((r) => r.textContent.startsWith('beta'))"
        with self.step(page, "focus"):
            # this stack's sysop is not installed, so its composer stays disabled: a text field in the panel stands for it (the same guard
            # keeps the keys in any text field), focused by a real press
            page.eval("(() => { const f = document.createElement('textarea'); f.id = 'typing'; f.style.cssText = 'position:fixed;right:20px;"
                      "bottom:20px;width:200px;height:40px;z-index:9999'; document.body.appendChild(f); return true; })()")
            self.mouse(page, "document.getElementById('typing')")
            page.wait_for("document.activeElement === document.getElementById('typing')", 5, "the text field taking the focus")
            self.mouse(page, beta)
            page.wait_for("!!document.activeElement.closest('.term-pane.active')", 2, "the beta terminal taking the keys at once", strict=True)
            page.send("Input.dispatchKeyEvent", {"type": "keyDown", "key": "1", "text": "1"})
            page.send("Input.dispatchKeyEvent", {"type": "keyUp", "key": "1"})
            self.assertEqual(page.eval("document.getElementById('typing').value"), "", "the key went to the text field")
            # back to the first tab (the other cases expect it)
            self.mouse(page, beta.replace("'beta'", "'alpha'"))
            page.wait_for("document.getElementById('term-ctx-title').textContent === %s" % js(TABS[0]), 5, "back on alpha")
            self.assert_no_errors(page)

    def test_phone_the_page_never_scrolls_under_the_sheets(self):
        # the closed Sessions sheet waits below the screen inside #app: a focus or scrollIntoView there used to scroll #app (a black band)
        page = self.open((360, 780, True))
        with self.step(page, "scroll"):
            x, y = page.eval("(() => { const r = document.getElementById('btn-mobile-sysop').getBoundingClientRect();"
                             " return [r.x + r.width / 2, r.y + r.height / 2]; })()")
            page.send("Input.dispatchTouchEvent", {"type": "touchStart", "touchPoints": [{"x": x, "y": y}]})
            page.send("Input.dispatchTouchEvent", {"type": "touchEnd", "touchPoints": []})
            page.wait_for("document.getElementById('app').dataset.mobileSysop === '1'", 5, "the sysop sheet opening on a tap")
            for y0, y1 in ((650, 150), (150, 650)):
                page.send("Input.dispatchTouchEvent", {"type": "touchStart", "touchPoints": [{"x": 180, "y": y0}]})
                for i in range(1, 9):
                    page.send("Input.dispatchTouchEvent", {"type": "touchMove", "touchPoints": [{"x": 180, "y": y0 + (y1 - y0) * i / 8}]})
                page.send("Input.dispatchTouchEvent", {"type": "touchEnd", "touchPoints": []})
            page.eval("document.querySelector('#sessions-sheet button').scrollIntoView(), true")
            self.assertEqual(page.eval("[document.getElementById('app').scrollTop, document.scrollingElement.scrollTop]"), [0, 0])
            self.assert_no_errors(page)

    # The phone's keyboard, as iOS and Android's Chrome give it: the visual viewport shrinks, the layout does not. The page's
    # clipboard is a stand-in (a headless browser has none to grant), and every resize the page sends its PTY is counted.
    PHONE_KB = r"""(() => {
      const vv = new EventTarget();
      let kb = 0;
      const at = (v) => ({ get: () => v() });
      Object.defineProperties(vv, { height: at(() => window.innerHeight - kb), width: at(() => window.innerWidth), offsetTop: at(() => 0),
        offsetLeft: at(() => 0), pageTop: at(() => 0), pageLeft: at(() => 0), scale: at(() => 1) });
      Object.defineProperty(window, 'visualViewport', { get: () => vv, configurable: true });
      window.__keyboard = (px) => { kb = px; vv.dispatchEvent(new Event('resize')); };
      window.__resizes = 0;
      const send = WebSocket.prototype.send;
      WebSocket.prototype.send = function (d) { if (typeof d === 'string' && d.includes('"type":"resize"')) window.__resizes += 1; return send.call(this, d); };
      window.__copied = null;
      const clip = { writeText: async (t) => { window.__copied = t; },
        read: async () => [{ types: ['text/plain'], getType: async () => new Blob(['echo pasted-ok'], { type: 'text/plain' }) }] };
      Object.defineProperty(navigator, 'clipboard', { get: () => clip, configurable: true });
    })()"""
    SELECT_ROWS = "[...document.querySelectorAll('.term-select .ts-row')].map((r) => r.textContent)"

    CURSOR = ("import('/app/state.js').then((m) => { const b = m.state.tabSessions.get(m.state.activeId).term.buffer.active;"
              " return [b.baseY + b.cursorY, b.getLine(b.baseY + b.cursorY).translateToString(true)]; })")

    def fresh_line(self, page):
        """^C (the key row's) drops what an earlier test left half typed in this shell, and the prompt after it is there: what is typed
        before the shell has taken the ^C is dropped with it."""
        page.wait_for("!!document.querySelector('#terminal .term-pane.active:not(.hydrating)')", 10, "the terminal")
        page.wait_for(self.CURSOR + ".then(([, line]) => line.length > 0)", 10, "the shell's line")
        was = page.eval(self.CURSOR)[0]
        page.eval("document.querySelector('#touch-keys [data-key=\"ctrl+c\"]').click(), true")
        page.wait_for(self.CURSOR + ".then(([row, line]) => row > %d && /[$] *$/.test(line))" % was, 10, "a new prompt")

    def long_press(self, page, x, y):
        page.send("Input.dispatchTouchEvent", {"type": "touchStart", "touchPoints": [{"x": x, "y": y}]})
        time.sleep(0.8)
        page.send("Input.dispatchTouchEvent", {"type": "touchEnd", "touchPoints": []})
        page.wait_for("!!document.querySelector('.term-select')", 5, "a long press opening the selection view")

    def test_phone_the_keyboard_goes_over_the_terminal_and_paste_and_selection_work(self):
        page = self.open(PHONE, init=self.PHONE_KB)
        with self.step(page, "keyboard"):
            self.fresh_line(page)
            page.eval("document.querySelector('#terminal .term-pane.active .xterm-helper-textarea').focus(), true")
            page.send("Input.insertText", {"text": "clear; seq 1 200"})
            page.key("Enter")
            before = page.eval("window.__resizes")
            page.eval("window.__keyboard(330), true")
            page.wait_for("document.getElementById('app').dataset.kbFreeze === '1'", 5, "the terminal keeping its size under the keyboard")
            # the prompt at the bottom stays in view: the terminal slid up by what the keyboard covers
            got = page.wait_for("(() => { const r = document.querySelector('#terminal .xterm-screen').getBoundingClientRect();"
                                " const w = document.getElementById('term-wrap').getBoundingClientRect();"
                                " return r.top < w.top - 100 && r.bottom <= w.bottom + 2 && r.bottom > w.bottom - 40; })()", 5,
                                "the terminal sliding up to the room the keyboard leaves")
            self.assertTrue(got)
        with self.step(page, "paste"):
            page.eval("document.querySelector('#touch-keys [data-act=paste]').click(), true")
            time.sleep(0.5)     # the clipboard is read asynchronously: an Enter at once can reach the shell before the text
            page.key("Enter")
            page.eval("window.__keyboard(0), true")
            page.wait_for("document.getElementById('app').dataset.kbFreeze === '0' && !document.getElementById('terminal').style.transform",
                          5, "the terminal back in place")
            time.sleep(0.5)
            # neither the keyboard coming nor going resized the PTY
            self.assertEqual(page.eval("window.__resizes"), before)
        with self.step(page, "long press"):
            x, y = page.eval("(() => { const r = document.getElementById('term-wrap').getBoundingClientRect();"
                             " return [r.x + r.width / 2, r.y + r.height / 2]; })()")
            self.long_press(page, x, y)
            rows = page.eval(self.SELECT_ROWS)
            self.assertIn("200", rows)
            self.assertIn("pasted-ok", rows)
            # the press opened no keyboard
            self.assertFalse(page.eval("!!document.activeElement?.classList.contains('xterm-helper-textarea')"))
            # the bar says the mode and offers the way out; Copy comes with a selection
            bar = ("(() => { const b = document.querySelector('.term-select-bar'); return { has: b.dataset.has, buttons:"
                   " [...b.querySelectorAll('button')].filter((x) => x.offsetWidth).map((x) => x.textContent) }; })()")
            self.assertEqual(page.eval(bar), {"has": "0", "buttons": ["Cancel"]})
            # the first row can be scrolled out from under the bar
            self.assertTrue(page.eval("(() => { const v = document.querySelector('.term-select-rows'), was = v.scrollTop; v.scrollTop = 0;"
                                      " const free = v.firstChild.getBoundingClientRect().top"
                                      " >= document.querySelector('.term-select-bar').getBoundingClientRect().bottom;"
                                      " v.scrollTop = was; return free; })()"))
        with self.step(page, "copy"):
            got = page.eval("""new Promise((ok) => {
              const rows = [...document.querySelectorAll('.term-select .ts-row')];
              const a = rows.find((r) => r.textContent === '198'), b = rows.find((r) => r.textContent === '199');
              const r = document.createRange(); r.setStart(a.firstChild, 0); r.setEnd(b.firstChild, 3);
              getSelection().removeAllRanges(); getSelection().addRange(r);
              setTimeout(() => { const title = document.querySelector('.term-select-title').textContent;
                document.querySelector('.term-select-copy').click();
                ok({ title, copied: window.__copied, open: !!document.querySelector('.term-select') }); }, 100);
            })""")
            self.assertEqual(got, {"title": "2 lines", "copied": "198\n199", "open": False})
        with self.step(page, "tap back"):
            # the view looks like the terminal: a plain tap on it goes back to the terminal, its keyboard up
            self.long_press(page, x, y)
            page.send("Input.dispatchTouchEvent", {"type": "touchStart", "touchPoints": [{"x": x, "y": y}]})
            page.send("Input.dispatchTouchEvent", {"type": "touchEnd", "touchPoints": []})
            page.wait_for("!document.querySelector('.term-select')"
                          " && !!document.activeElement?.classList.contains('xterm-helper-textarea')", 5,
                          "a tap closing the view and focusing the terminal")
            self.assert_no_errors(page)

    def test_phone_a_held_backspace_deletes_from_the_terminal_s_line_on_ios(self):
        # the real textarea and xterm.js, told it is an iPhone: every repeat deletes a character of the filler and one of the line
        ios = ("Object.defineProperty(navigator, 'userAgent', { get: () => 'Mozilla/5.0 (iPhone; CPU iPhone OS 19_0 like Mac OS X)' });"
               " window.__dels = 0; const send = WebSocket.prototype.send; WebSocket.prototype.send = function (d) {"
               " if (d instanceof Uint8Array) window.__dels += d.filter((b) => b === 127).length;"
               " return send.call(this, d); };")
        page = self.open(PHONE, init=ios)
        area = "document.querySelector('#terminal .term-pane.active .xterm-helper-textarea')"
        with self.step(page, "hold backspace"):
            self.fresh_line(page)
            page.eval(area + ".focus(), true")
            page.send("Input.insertText", {"text": "echo held-okXXXXX"})
            back = {"key": "Backspace", "code": "Backspace", "windowsVirtualKeyCode": 8, "nativeVirtualKeyCode": 8}
            for i in range(5):
                page.send("Input.dispatchKeyEvent", dict(back, type="rawKeyDown", autoRepeat=i > 0))
            page.send("Input.dispatchKeyEvent", dict(back, type="keyUp"))
            self.assertEqual(page.eval("window.__dels"), 5)
            self.assertGreater(page.eval(area + ".value.length"), 0)
            page.key("Enter")
            time.sleep(0.5)
            self.assertGreater(page.eval(area + ".value.length"), 0, "filled again after Enter emptied it")
            x, y = page.eval("(() => { const r = document.getElementById('term-wrap').getBoundingClientRect();"
                             " return [r.x + r.width / 2, r.y + r.height / 2]; })()")
            self.long_press(page, x, y)
            self.assertIn("held-ok", page.eval(self.SELECT_ROWS))
            self.assert_no_errors(page)

    # The selection view against the room the terminal has: its bar whole inside it and on top of everything, the view no taller than
    # it, and its last row over the terminal's last row (off: by how much it is not, in steps of 3 px).
    SELECT_FRAME = """(() => {
      const box = (s) => document.querySelector(s).getBoundingClientRect();
      const w = box('#term-wrap'), b = box('.term-select-bar'), v = box('.term-select');
      const rows = document.querySelectorAll('.term-select .ts-row'), last = rows[rows.length - 1].getBoundingClientRect();
      const hit = (x, y) => !!document.elementFromPoint(x, y)?.closest('.term-select-bar');
      return { slid: !!document.getElementById('terminal').style.transform,
        whole: b.top >= w.top && b.bottom <= w.bottom && b.left >= w.left && b.right <= w.right,
        shown: hit(b.left + b.width / 2, b.top + 2) && hit(b.left + b.width / 2, b.bottom - 2),
        fits: v.top >= w.top - 1 && v.bottom <= w.bottom + 1,
        off: Math.round((last.bottom - box('#terminal .term-pane.active .xterm-screen').bottom) / 3) }; })()"""

    def test_a_terminal_that_is_cleared_follows_what_comes_next(self):
        # xterm hears of the scrollbar that `clear` moved a frame later, with new lines there already: it is not somebody who scrolled back
        page = self.open(DESK)
        places = page.eval("""import('/app/state.js').then(async (m) => {
          const s = m.state.tabSessions.get(m.state.activeId), t = s.term, b = t.buffer.active, vp = document.querySelector('.term-pane.active .xterm-viewport');
          const frame = () => new Promise((ok) => requestAnimationFrame(ok)), wrote = (x) => new Promise((ok) => t.write(x, ok));
          const lines = (w) => Array.from({ length: 200 }, (_, i) => w + i + '\\r\\n').join('');
          const out = [];
          for (let n = 0; n < 10; n += 1) {
            await wrote(lines('a'));
            while (vp.scrollHeight < 2 * vp.clientHeight) await frame();
            await frame();
            await wrote('\\x1b[H\\x1b[2J\\x1b[3J');
            while (vp.scrollHeight > vp.clientHeight + 2) await frame();
            await wrote(lines('b'));
            for (let i = 0; i < 4; i += 1) await frame();
            out.push(b.baseY - b.viewportY);
          }
          t.scrollLines(-20);   // somebody does scroll back: it stays there
          for (let i = 0; i < 4; i += 1) await frame();
          await wrote('more\\r\\n');
          for (let i = 0; i < 4; i += 1) await frame();
          return [out, b.baseY - b.viewportY]; })""", timeout=30)
        self.assertEqual(places, [[0] * 10, 21])

    def check_selection_over_a_slid_terminal(self, up, down):
        page = self.open(PHONE, init=self.PHONE_KB)
        want = {"slid": True, "whole": True, "shown": True, "fits": True, "off": 0}
        with self.step(page, "slid"):
            self.fresh_line(page)
            page.eval("document.querySelector('#terminal .term-pane.active .xterm-helper-textarea').focus(), true")
            page.send("Input.insertText", {"text": "clear; seq 1 200"})
            page.key("Enter")
            page.wait_for("import('/app/state.js').then((m) => { const b = m.state.tabSessions.get(m.state.activeId).term.buffer.active;"
                          " return b.getLine(b.baseY + b.cursorY - 1)?.translateToString(true) === '200' && b.viewportY === b.baseY; })", 10, "all the lines, at their end")
            page.eval(up + ", true")
            page.wait_for("document.getElementById('app').dataset.kbFreeze === '1'"
                          " && !!document.getElementById('terminal').style.transform", 5, "the terminal slid up")
            time.sleep(0.4)     # the slide's transition
            x, y = page.eval("(() => { const r = document.getElementById('term-wrap').getBoundingClientRect();"
                             " return [r.x + r.width / 2, r.y + r.height / 2]; })()")
            self.long_press(page, x, y)
            studio_support.wait_until(lambda: page.eval(self.SELECT_FRAME) == want, 5)     # the bar's entrance
            self.assertEqual(page.eval(self.SELECT_FRAME), want, page.eval("import('/app/state.js').then((m) => { const b = m.state.tabSessions.get(m.state.activeId).term.buffer.active,"
                             " r = document.querySelector('.term-select-rows'); return { lines: b.length, top: b.viewportY, base: b.baseY, rows: r.children.length, scrolled: r.scrollTop, of: r.scrollHeight, high: r.clientHeight }; })"))
        with self.step(page, "back"):
            # the terminal goes back down under the open view (a phone lowers its keyboard after the press): the bar stays whole
            page.eval(down + ", true")
            page.wait_for("document.getElementById('app').dataset.kbFreeze === '0'", 5, "the terminal back in place")
            studio_support.wait_until(lambda: page.eval(self.SELECT_FRAME) == dict(want, slid=False), 5)
            self.assertEqual(page.eval(self.SELECT_FRAME), dict(want, slid=False))
            self.assert_no_errors(page)

    def test_phone_the_selection_bar_is_whole_over_the_pinned_row_of_keys(self):
        pin = "document.getElementById('btn-mobile-keys').click()"
        self.check_selection_over_a_slid_terminal(pin, pin)

    def test_phone_the_selection_bar_is_whole_with_the_keyboard_up(self):
        self.check_selection_over_a_slid_terminal("window.__keyboard(330)", "window.__keyboard(0)")

    # a list made short enough to scroll (two tabs or a few commands would fit): its selected row inside it, the page where it was
    IN_VIEW = """((r, list) => { const l = document.querySelector(list); if (!l || !r) return null;
      const a = l.getBoundingClientRect(), b = r.getBoundingClientRect();
      return { inside: b.top >= a.top - 1 && b.bottom <= a.bottom + 1, scrolled: l.scrollTop > 0,
        page: [document.getElementById('app').scrollTop, document.scrollingElement.scrollTop] }; })(%s, %s)"""
    ROWS = "[...document.querySelectorAll('#sessions-sheet-body [data-row-for]')]"

    def short(self, page, sel, px):
        page.eval("(() => { const l = document.querySelector(%s); l.style.maxHeight = l.style.height = '%dpx'; l.style.flex = 'none';"
                  " return true; })()" % (js(sel), px))

    def test_phone_the_keys_bring_the_last_tab_into_the_sheet_and_never_scroll_the_page(self):
        # G70: the tab list's ↑↓/Home/End used scrollIntoView, which also scrolls #app and the page (the black band of G67)
        page = self.open((360, 780, True))
        with self.step(page, "sheet"):
            page.wait_for("document.getElementById('app').dataset.mobileSessions === '1'"
                          " || (document.getElementById('btn-mobile-switcher').click(), false)", 5, "the Sessions sheet opening")
            self.wait_tabs(page, "sessions-sheet-body")
            self.short(page, "#sessions-sheet-body", 72)
            # without G67's overflow: clip on #app (its second guard), as a browser that ignored it: the keys alone must not scroll it
            page.eval("document.getElementById('app').style.overflow = 'auto', true")
            page.eval("document.querySelector('#sessions-sheet-body [data-row-for]').focus(), true")
            page.key("End")
            page.wait_for("document.activeElement === %s.pop()" % self.ROWS, 5, "End moving to the last tab")
            got = page.eval(self.IN_VIEW % ("document.activeElement", js("#sessions-sheet-body")))
            self.assertEqual(got, {"inside": True, "scrolled": True, "page": [0, 0]})
            page.key("Home")
            page.wait_for("document.activeElement === %s[0]" % self.ROWS, 5, "Home moving to the first tab")
            got = page.eval(self.IN_VIEW % ("document.activeElement", js("#sessions-sheet-body")))
            self.assertEqual((got["inside"], got["page"]), (True, [0, 0]))
            self.assert_no_errors(page)

    def test_desk_the_palette_and_the_new_agent_list_keep_the_selection_in_view(self):
        page = self.open(DESK)
        with self.step(page, "palette"):
            self.blur(page)
            page.key("k", "ctrl")
            page.wait_for("document.activeElement?.classList.contains('cmdk-input')", 5, "Ctrl+K opening the command palette")
            self.short(page, ".cmdk-list", 80)
            page.key("ArrowUp")  # from the first row to the last
            got = page.eval(self.IN_VIEW % ("document.querySelector('.cmdk-list .cmdk-row.is-sel')", js(".cmdk-list")))
            self.assertEqual(got, {"inside": True, "scrolled": True, "page": [0, 0]})
            page.key("Escape")
        with self.step(page, "new-agent"):
            page.eval("document.getElementById('btn-new-agent').click(), true")
            page.wait_for("document.activeElement?.classList.contains('nag-input')"
                          " && document.querySelectorAll('.nag-list .nag-row').length > 1", 5, "the New agent search, with its rows")
            self.short(page, ".nag-list", 80)
            page.key("ArrowUp")
            got = page.eval(self.IN_VIEW % ("document.querySelector('.nag-list .nag-row.is-sel')", js(".nag-list")))
            self.assertEqual(got, {"inside": True, "scrolled": True, "page": [0, 0]})
            page.key("Escape")
            self.assert_no_errors(page)

    def test_on_a_phone_a_schedules_row_keeps_its_range_and_count_whole_and_the_reply_gives_way(self):
        # G58: the sysop sheet open at 360 px in pt-BR, a long-named schedule's rows drawn from a snapshot (the stack's fake sysop is down);
        # run 280 notified the user, the one thing that makes a run news (G72)
        measure = """(async () => {
          const I = await import('/app/i18n.js');
          const chat = await import('/app/sysop-chat.js');
          I.setLocale('pt-BR');
          I.applyI18n(document);
          if (document.getElementById('app').dataset.mobileSysop !== '1') document.getElementById('btn-mobile-sysop').click();
          await new Promise((r) => setTimeout(r, 400));
          const now = Date.now();
          const run = (n, extra = {}) => ({ id: 'r' + n, source: 'schedule', automation: 'a1', automation_name: 'Verificação de saúde do box',
            run: n, every: 120, prompt: 'x', state: 'done', running: false, quiet: true, started: now - (310 - n) * 120000,
            ended: now - (310 - n) * 120000 + 4000, actions: [], notes: [], reply: '', ...extra });
          const ask = { id: 'u1', source: 'web', prompt: 'como está o beta?', state: 'done', running: false, started: now - 90 * 120000,
            ended: now - 90 * 120000, actions: [], notes: [], reply: 'Tudo certo.' };
          const turns = [run(250, { quiet: false, reply: 'pulso ok, todas as abas ociosas e sem erros na tela' }), run(251, { quiet: false,
            reply: 'pulso ok, todas as abas ociosas e sem erros na tela', same_as_prev: true }), ask, run(261), run(279, { folded: 17 }),
            run(280, { quiet: false, reply: 'alpha fez merge do g07',
            actions: [{ fn: 'notify', ok: true, outcome: 'ok', ts: now, label: 'notified you' }] }), run(281), run(300, { folded: 18 })];
          chat.renderSysopFeed({ up: true, bus: 'connected', settings: {}, turns });
          await new Promise((r) => setTimeout(r, 200));
          const whole = (el) => !!el && el.getBoundingClientRect().width > 0 && el.scrollWidth <= Math.ceil(el.getBoundingClientRect().width);
          return [...document.querySelectorAll('#sysop-feed .run-group .run-line')].map((line) => {
            const words = [...line.querySelectorAll('.run-word')];
            const nums = words.find((w) => !w.classList.contains('run-said') && !w.classList.contains('run-last'));
            const said = line.querySelector('.run-said');
            const r = line.getBoundingClientRect();
            return { text: line.textContent, nums: whole(nums), count: said.classList.contains('is-count') ? whole(said) : null,
              saidCut: said.scrollWidth > said.clientWidth, oneLine: r.height < 48, inside: r.right <= window.innerWidth };
          });
        })()"""
        page = self.open((360, 780, True))
        with self.step(page, "row-360-pt"):
            rows = page.eval(measure)
            self.assertEqual(len(rows), 2, rows)
            for row in rows:
                self.assertTrue(row["nums"] and row["oneLine"] and row["inside"], row)
            self.assertTrue(rows[0]["saidCut"], rows[0])          # the long reply gave way, the range stayed whole
            self.assertTrue(rows[1]["count"], rows[1])            # "1 mudança" whole
            self.assertIn("execuções 261–300", rows[1]["text"])
            self.assert_no_errors(page)


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class TheMergeFlow(unittest.TestCase):
    def setUp(self):
        self.stack = studio_support.StudioStack(tabs=("alpha",))
        try:
            self.stack.start()
        except BaseException:
            self.stack.stop()
            raise
        self.addCleanup(self.stack.stop)
        # an agent tab runs `bash -lic claude`: /etc/profile would put the box's real swarmbox-addon and claude back on PATH, so the
        # stack's login profile restores its own (where swarmbox-addon is the fake and claude is not found: the tab stays a shell)
        with open(os.path.join(self.stack.env["HOME"], ".bash_profile"), "w") as f:
            f.write("export PATH=%s\n" % self.stack.env["PATH"])
        self.repo = os.path.join(self.stack.dir, "work", "proj")
        os.makedirs(self.repo)
        self.git(self.repo, "init", "-q", "-b", "main")
        self.commit(self.repo, "README", "hello\n")

    def git(self, cwd, *args):
        env = dict(self.stack.env, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
        return subprocess.run(["git"] + list(args), cwd=cwd, env=env, check=True, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE).stdout.decode().strip()

    def commit(self, cwd, name, text):
        with open(os.path.join(cwd, name), "w") as f:
            f.write(text)
        self.git(cwd, "add", name)
        self.git(cwd, "commit", "-q", "-m", "add " + name)

    def test_merge_from_the_card_says_what_happened_and_keeps_the_focus(self):
        # a second agent in the repository itself, so the merged card has a neighbour to give the focus to
        self.stack.open("claude", self.repo)
        tab = self.stack.open("claude", self.repo, apart=True)
        st = tab["worktree"]
        self.commit(st["path"], "feature.txt", "work\n")   # one commit to merge, before the page reads the status
        main_before = self.git(self.repo, "rev-parse", "main")

        page = self.stack.browser.new_page(*DESK)
        self.addCleanup(page.close)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1');"
                             " localStorage.setItem('swarmbox.mergePrefs.v1', JSON.stringify({afterMerge: 'none'})); } catch (_) {}")
        page.navigate(self.stack.url + "/")
        card = "document.querySelector('.agent-card[data-row-for=%s]')" % js(tab["tab"])
        page.wait_for("!!%s?.getAttribute('aria-label')?.includes('Review and merge')" % card, 20, "the card's next step: Review and merge")
        # its name in reading order: the tab's name first (not the avatar), the next step before the agent
        name, label = page.eval("[%s.getAttribute('aria-label'), %s.querySelector('.agent-card-name-text').textContent]" % (card, card))
        self.assertTrue(name.startswith("%s, idle, 1 commit not merged into main yet, Next: Review and merge, " % label), name)
        page.eval("%s.querySelector('.agent-card-more').click(), document.querySelector('.card-ctx-menu .is-wt').click(), true" % card)
        btn = "[...document.querySelectorAll('#studio-popover .win-foot [data-main]')].find((b) => b.offsetParent)"
        page.wait_for("!!(%s)" % btn, 10, "the worktree popover with its merge button")
        self.assertEqual(page.eval("(%s).getAttribute('aria-label')" % btn), "Merge into main")
        # one more commit: the window reads the state again by itself, and the focus stays on the switch it was on
        page.eval("document.querySelector('#studio-popover .s-switch').focus(), window.oldWin = document.querySelector('#studio-popover .win'), true")
        self.commit(st["path"], "more.txt", "more\n")
        page.wait_for("document.querySelector('#studio-popover .win-hint').textContent === '2 commits ahead'", 15, "the second commit in the window")
        self.assertTrue(page.eval("!window.oldWin.isConnected && document.activeElement.matches('#studio-popover .s-switch')"))
        page.eval("(%s).focus(), (%s).click(), true" % (btn, btn))
        toast = "Merged %s into main · worktree removed" % st["branch"]
        page.wait_for("document.getElementById('term-toast').textContent === %s && !%s" % (js(toast), card), 20,
                      "the toast %r and the card gone" % toast)
        page.wait_for("!!document.activeElement.closest('.agent-card')", 5, "the focus on the card left")
        self.assertNotEqual(self.git(self.repo, "rev-parse", "main"), main_before, "main moved")


# The sequential focus starts at the top of the page: a focusable node at the start of the body takes the focus and goes away
FROM_THE_TOP = ("(() => { document.activeElement && document.activeElement.blur && document.activeElement.blur();"
                " const s = document.createElement('div'); s.tabIndex = -1; document.body.prepend(s); s.focus(); s.remove(); return true; })()")
# The focused element: its id, whether it is a session row, and whether a person could not see it (no box, hidden, inert, aria-hidden,
# or inside a terminal that is not the one shown)
FOCUSED = ("(() => { const a = document.activeElement; const r = a.getBoundingClientRect();"
           " const hidden = a === document.body || !a.getClientRects().length || getComputedStyle(a).visibility === 'hidden'"
           " || !!a.closest('[inert], [aria-hidden=\"true\"]') || (!!a.closest('.term-pane') && !a.closest('.term-pane.active'));"
           " return { id: a.id, cls: String(a.className).slice(0, 40), row: !!a.dataset.rowFor, hidden: hidden, w: r.width }; })()")
# A page is rendered when its heading is there and its data came: the usage note under the tables (written only with data), the
# previews' list of detected ports (an empty-state hint at least), and no error message instead.
USAGE_READY = ("(d) => !!d.querySelector('h1') && !d.querySelector('.u-error') && !!d.getElementById('u-note')?.textContent.trim()")
PREVIEWS_READY = ("(d) => !!d.querySelector('h1') && d.getElementById('detected')?.childElementCount > 0"
                  " && !d.getElementById('meta').classList.contains('error')")

@unittest.skipUnless(REAL, "starts a real herdr-core: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class AFailedStart(unittest.TestCase):
    def test_leaves_no_process_of_the_stack_behind(self):
        # the core is up and the first tab's shell runs when the second, invalid tab name makes `hc run` fail
        made = []
        real_tmpdir = studio_support.short_tmpdir
        stack = studio_support.StudioStack(tabs=("alpha", "Not a valid name!"))
        with unittest.mock.patch.object(studio_support, "short_tmpdir", lambda: made.append(real_tmpdir()) or made[-1]):
            with self.assertRaisesRegex(studio_support.StackError, "hc run Not a valid name! failed"):
                stack.start()
        self.assertIsNotNone(stack.core_pid, "the core had started")
        self.assertEqual(studio_support.pids_with(made[0]), [], "no process with the stack folder in its environ survives")
        self.assertFalse(os.path.exists(made[0]), "the stack folder is removed")


if __name__ == "__main__":
    unittest.main()
