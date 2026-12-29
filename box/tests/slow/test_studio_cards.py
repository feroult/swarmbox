"""The agent card in the browser: a real worktree stepping through the work axis (~/cards-taxonomy.md, public/app/card-status.js), and
the keyboard flow of the session list (Alt+A, Alt+1..3, the arrows between rows, the worktree popover from the card).

The stack (tests/support/studio_support.py) shares nothing with the box it runs in, with real_worktree=True: the worktree's own
swarmbox-worktree.py, its worktrees under the stack's SB_DATA_DIR. The agent tab runs `bash -lic claude`, and claude is not on the stack's
PATH: the tab stays a shell, an idle agent, so its card's next step comes from its work. The card reads a worktree status when it first
shows and then once a minute; each step reloads the page (a first sight) and waits for the redraw that follows the read, polling the
DOM every 0.1 s. Needs SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh sets it); skips when hc, node, chromium or node_modules are missing.
Screenshots of a failed step go to $SWARMBOX_TEST_SHOTS or a kept temporary folder named in the failure.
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
TABS = ("alpha", "beta")
DESK = (1280, 860, False)
# The Studio asks the voice what it can do; this stack runs no voice addon, so that one probe is refused by design.
# No voice addon here; and a path cut short on the screen is asked for before the whole one is drawn
EXPECTED = ("/voice/v1", "/api/files/stat")
# The keys this file presses beyond the stack's Page.KEYS: (code, virtual key code)
KEYS = {"a": ("KeyA", 65), "1": ("Digit1", 49), "2": ("Digit2", 50), "3": ("Digit3", 51), "ArrowUp": ("ArrowUp", 38)}
POPOVER_OPEN = "!document.getElementById('studio-popover-backdrop').classList.contains('hidden')"
IN_TERMINAL = "!!document.activeElement.closest('.term-pane.active')"


def js(value):
    return json.dumps(value)


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class TheAgentCard(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.stack = studio_support.StudioStack(tabs=TABS, real_worktree=True)
        try:
            cls.stack.start()
        except BaseException:
            cls.stack.stop()
            raise
        cls.addClassCleanup(cls.stack.stop)
        # /etc/profile would put the box's real claude back on PATH: the stack's login profile restores its own
        with open(os.path.join(cls.stack.env["HOME"], ".bash_profile"), "w") as f:
            f.write("export PATH=%s\n" % cls.stack.env["PATH"])
        cls.repo = os.path.join(cls.stack.dir, "work", "proj")
        os.makedirs(cls.repo)
        cls.git(cls.repo, "init", "-q", "-b", "main")
        cls.commit(cls.repo, "README", "hello\n")
        cls.api("POST", "/api/tabs", {"preset": "agent", "agent": "claude", "cwd": cls.repo, "worktree_choice": "new"})
        cls.tab = studio_support.wait_until(lambda: next((t for t in cls.api("GET", "/api/tabs")["terminals"]
                                                          if (t.get("labels") or {}).get("swarmbox.worktree")), None), 15)
        if not cls.tab:
            raise AssertionError("no worktree tab")
        cls.wt = cls.tab["labels"]["swarmbox.worktree"]

    @classmethod
    def git(cls, cwd, *args):
        env = dict(cls.stack.env, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
        return subprocess.run(["git"] + list(args), cwd=cwd, env=env, check=True, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE).stdout.decode().strip()

    @classmethod
    def write(cls, cwd, name, text):
        with open(os.path.join(cwd, name), "w") as f:
            f.write(text)

    @classmethod
    def commit(cls, cwd, name, text):
        cls.write(cwd, name, text)
        cls.git(cwd, "add", name)
        cls.git(cwd, "commit", "-q", "-m", "change " + name)

    @classmethod
    def api(cls, method, path, body=None):
        req = urllib.request.Request(cls.stack.url + path, method=method, data=json.dumps(body).encode() if body is not None else None,
                                     headers={"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read().decode() or "null")

    def open(self):
        page = self.stack.browser.new_page(*DESK)
        self.addCleanup(page.close)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); } catch (_) {}")
        self.load(page)
        return page

    def load(self, page):
        page.navigate(self.stack.url + "/")
        page.wait_for("!!document.querySelector('.term-pane.active:not(.hydrating)') && %s" % IN_TERMINAL, 20,
                      "the Studio settled, with the focus in the terminal")

    def press(self, page, key, *mods):
        if key in page.KEYS:
            page.key(key, *mods)
            return
        code, vk = KEYS[key]
        m = sum(page.MODS[x] for x in mods)
        base = {"key": key, "code": code, "windowsVirtualKeyCode": vk, "nativeVirtualKeyCode": vk, "modifiers": m}
        page.send("Input.dispatchKeyEvent", dict(base, type="rawKeyDown"))
        page.send("Input.dispatchKeyEvent", dict(base, type="keyUp"))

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

    @property
    def card(self):
        return "document.querySelector('.agent-card[data-row-for=%s]')" % js(self.tab["address"])

    def expect_card(self, page, work, glyph, count, step, words):
        """After a reload: the work segment of the card's state pill (data-work, glyph, count or base) and its next step (key and English words)."""
        self.load(page)
        page.wait_for("%s?.querySelector('.work-chip')?.dataset.work === %s" % (self.card, js(work)), 15, "the chip %s" % work)
        got = page.eval("(() => { const c = %s; const ch = c.querySelector('.work-chip'); const s = c.querySelector('.next-step');"
                        " return [ch.querySelector('.work-chip-glyph').textContent, ch.querySelector('.work-chip-text')?.textContent || '',"
                        " s && s.dataset.step, s && s.textContent]; })()" % self.card)
        self.assertEqual(got, [glyph, count, step, words])

    def test_a_worktree_steps_through_the_work_axis(self):
        page = self.open()
        with self.step(page, "clean"):
            # a new worktree: clean, nothing ahead, one honest value "✓ main"
            self.expect_card(page, "merged", "✓", "main", "close", "Safe to close")
        with self.step(page, "dirty"):
            self.write(self.wt, "feature.txt", "work\n")
            self.expect_card(page, "dirty", "●", "1", "commit", "Commit or discard")
        with self.step(page, "unmerged"):
            self.git(self.wt, "add", "feature.txt")
            self.git(self.wt, "commit", "-q", "-m", "feature")
            self.expect_card(page, "unmerged", "↑", "1", "merge", "Review and merge")
        with self.step(page, "conflict"):
            self.commit(self.repo, "feature.txt", "main's own\n")
            self.expect_card(page, "conflict", "⚠", "1", "resolve", "Resolve the conflicts")
        with self.step(page, "merged"):
            # the worktree takes main in (its own side wins), then the CLI merges it
            self.git(self.wt, "merge", "-q", "-X", "ours", "-m", "take main", "main")
            r = subprocess.run(["python3", os.path.join(studio_support.SCRIPTS, "swarmbox-worktree.py"), "merge", self.wt],
                               env=self.stack.env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=60)
            self.assertEqual(r.returncode, 0, r.stdout.decode() + r.stderr.decode())
            self.assertEqual(self.git(self.repo, "show", "main:feature.txt"), "work")
            self.expect_card(page, "merged", "✓", "main", "close", "Safe to close")
        with self.step(page, "errors"):
            self.assertEqual([e for e in page.errors if not any(x in e for x in EXPECTED)], [])

    def test_the_keyboard_flow(self):
        page = self.open()
        with self.step(page, "new-agent"):
            # Alt+A from the terminal opens New agent with the focus inside; Esc closes it and gives the focus back to the terminal
            page.eval("window.__opener = document.activeElement, true")
            self.press(page, "a", "alt")
            page.wait_for("%s && !!document.querySelector('#studio-popover .nag')"
                          " && document.getElementById('studio-popover').contains(document.activeElement)" % POPOVER_OPEN, 10,
                          "Alt+A opening New agent, with the focus in it")
            page.key("Escape")
            page.wait_for("!(%s) && document.activeElement === window.__opener" % POPOVER_OPEN, 5,
                          "Esc closing New agent, the focus back on its opener")
        with self.step(page, "alt-digits"):
            seen = []
            for n in ("1", "2", "3"):
                self.press(page, n, "alt")
                title = page.wait_for("(() => { const t = document.getElementById('term-ctx-title').textContent;"
                                      " return t !== %s && %s && t; })()" % (js(seen[-1] if seen else ""), IN_TERMINAL), 5,
                                      "Alt+%s switching tab, the focus in its terminal" % n)
                seen.append(title)
            self.assertEqual(len(set(seen)), 3, seen)
        with self.step(page, "arrows"):
            # the sidebar list is one Tab stop: the arrows move it from row to row (one row has tabindex 0, the focused one)
            rows = "[...document.querySelectorAll('#sidebar .sidebar-body [data-row-for]')].filter((r) => r.getClientRects().length)"
            stop = "document.querySelector('#sidebar .sidebar-body [data-row-for][tabindex=\"0\"]')"
            page.eval("(%s).focus(), true" % stop)
            self.press(page, "Home")
            order = page.eval("%s.map((r) => r.dataset.rowFor)" % rows)
            self.assertGreaterEqual(len(order), 3, order)
            for i, key in ((1, "ArrowDown"), (2, "ArrowDown"), (1, "ArrowUp")):
                self.press(page, key)
                page.wait_for("document.activeElement.dataset.rowFor === %s && %s.filter((r) => r.tabIndex === 0).length === 1"
                              " && document.activeElement.tabIndex === 0" % (js(order[i]), rows), 3,
                              "%s on to row %d, the only Tab stop" % (key, i))
        with self.step(page, "popover"):
            # the card's worktree button: Enter opens its popover, Esc gives the focus back to the button
            link = "%s.querySelector('.agent-wt-link')" % self.card
            page.eval("(window.__opener = %s).focus(), true" % link)
            page.key("Enter")
            page.wait_for("%s && document.getElementById('studio-popover').contains(document.activeElement)" % POPOVER_OPEN, 10,
                          "Enter on the card's worktree button opening its popover, with the focus in it")
            page.key("Escape")
            page.wait_for("!(%s) && document.activeElement === window.__opener" % POPOVER_OPEN, 5,
                          "Esc closing the popover, the focus back on the worktree button")
        with self.step(page, "errors"):
            self.assertEqual([e for e in page.errors if not any(x in e for x in EXPECTED)], [])

    @unittest.expectedFailure  # the next-step badge is a plain <span>: no Tab stop and no Enter (the worktree button above opens it)
    def test_enter_on_the_next_step_badge_opens_the_popover(self):
        page = self.open()
        badge = "%s.querySelector('.next-step')" % self.card
        page.wait_for("!!%s?.querySelector('.next-step')" % self.card, 15, "the card's next step")
        page.eval("(window.__opener = %s).focus(), true" % badge)
        self.assertTrue(page.eval("document.activeElement === window.__opener"), "the next-step badge takes the focus")
        page.key("Enter")
        page.wait_for(POPOVER_OPEN, 5, "Enter on the next-step badge opening the worktree popover")
        page.key("Escape")
        page.wait_for("!(%s) && document.activeElement === window.__opener" % POPOVER_OPEN, 5, "Esc giving the focus back to the badge")


if __name__ == "__main__":
    unittest.main()
