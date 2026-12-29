"""The panel of the bot in the browser, with everything behind it real but the model: the Web Studio, the bots service and the engine of the Sysop,
whose brain is the scripted `claude` of tests/support/fixtures/sysop.

The stack (tests/support/studio_support.py) shares nothing with the box it runs in. Needs SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh sets
it); skips when hc, node, chromium or node_modules are missing. $SWARMBOX_TEST_SHOTS: a folder for screenshots.
"""
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402
import sysop_support as ss  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()
SHOTS = os.environ.get("SWARMBOX_TEST_SHOTS")
DESK, PHONE = (1280, 860, False), (390, 844, True)
FEED = "document.getElementById('sysop-feed').textContent"
SHOWN = "(id) => { const e = document.getElementById(id); return !!e && !e.classList.contains('hidden') && e.getBoundingClientRect().width > 0 && e.getBoundingClientRect().left < innerWidth && getComputedStyle(e).visibility === 'visible'; }"


def bot(root, bid, name, **more):
    os.makedirs(os.path.join(root, bid))
    with open(os.path.join(root, bid, "bot.json"), "w") as f:
        json.dump(dict({"id": bid, "name": name, "about": "", "engine": "goals", "service": bid,
                        "blocks": ["conversation", "approvals", "routines", "memory", "history", "settings", "login", "repositories", "summaries"]}, **more), f)


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class ThePanelOfTheBot(unittest.TestCase):
    def setUp(self):
        self.stack = studio_support.StudioStack(tabs=("alpha",))
        self.addCleanup(self.stack.stop)
        self.stack.start()
        self.tabs = ss.FakeTabs(os.path.join(self.stack.dir, "tabs.sock"))
        self.addCleanup(self.tabs.stop)

    def sysop(self, **env):
        self.stack.start_sysop(**dict(self.tabs.cmd_env, **env))
        self.tabs.model._env = {"SWARMBOX_TEST_FAKE_CLAUDE_SCRIPT": self.stack.brain_script}

    def open(self, size=DESK):
        page = self.stack.browser.new_page(*size)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); localStorage.setItem('swarmbox-herdr-auth-dismissed', '1'); } catch (_) {}")
        page.navigate(self.stack.url + "/")
        page.wait_for("!!document.querySelector('.term-pane.active')", 20, "the page")
        button = "document.getElementById('%s')" % ("btn-mobile-sysop" if size[2] else "btn-toggle-sysop")
        if page.eval(button + ".dataset.on") != "1":
            page.eval(button + ".click()")
        page.wait_for("(%s)('goal-input')" % SHOWN, 10, "the panel")
        return page

    def asks(self, page, text):
        page.wait_for("!document.getElementById('goal-input').disabled && !document.getElementById('btn-send-goal').disabled || document.getElementById('goal-input').value === ''", 15)
        page.eval("(() => { const i = document.getElementById('goal-input'); i.focus(); i.value = %s; i.dispatchEvent(new Event('input', { bubbles: true })); })()" % json.dumps(text))
        page.wait_for("!document.getElementById('btn-send-goal').disabled", 15, "the bot taking a message")
        page.eval("document.getElementById('btn-send-goal').click()")

    def says(self, page, text, seconds=20):
        page.wait_for("%s.includes(%s)" % (FEED, json.dumps(text)), seconds, "%r in the conversation" % text)

    def shot(self, page, name):
        if SHOTS:
            page.screenshot(os.path.join(SHOTS, "bots-%s.png" % name))

    def talk(self, size):
        """a message, what it waits for allowed on the page, its answer; the services fall and what was said stays"""
        page = self.open(size)
        page.wait_for("!!document.querySelector('#sysop-panel .sysop-offline-cta')", 10, "why it takes nothing")
        self.shot(page, "off-%d" % size[0])
        self.sysop(SWARMBOX_SYSOP_AUTONOMY="confirm-risky")
        self.stack.script({"tool": "say", "args": {"text": "cleaning the build"}}, {"tool": "run", "args": {"tab": "@1", "command": "rm -rf build"}},
                          {"tool": "done", "args": {"summary": "The build is **clean**."}})
        self.asks(page, "clean the build")
        page.wait_for("(%s)('btn-allow') || (%s)('btn-mobile-allow')" % (SHOWN, SHOWN), 20, "what waits for an answer")
        self.assertEqual(self.tabs.sent, [])
        self.shot(page, "waits-%d" % size[0])
        page.eval("document.getElementById((%s)('btn-allow') ? 'btn-allow' : 'btn-mobile-allow').click()" % SHOWN)
        self.says(page, "The build is clean.")
        self.assertEqual(len(self.tabs.sent), 1)
        self.shot(page, "answered-%d" % size[0])
        # the service of the bots dies as in a crash: the page keeps the conversation, says it is starting again, and goes on by itself
        self.stack.end("bots", kill=True)
        page.wait_for("!!document.querySelector('#sysop-feed .sysop-down-note')", 15, "that it is off")
        self.assertIn("The build is clean.", page.eval(FEED))
        self.stack.start_bots()
        page.wait_for("!document.querySelector('#sysop-feed .sysop-down-note')", 15, "that it is back")
        self.stack.script({"tool": "done", "args": {"summary": "Here again."}})
        self.asks(page, "still there?")
        self.says(page, "Here again.")
        return page

    def test_desk_a_message_an_approval_and_a_crash_of_the_service(self):
        self.talk(DESK)

    def test_phone_a_message_an_approval_and_a_crash_of_the_service(self):
        self.talk(PHONE)

    def test_a_turn_is_read_while_it_is_written_also_by_a_page_that_comes_in_the_middle(self):
        self.sysop()
        page = self.open()
        self.stack.script({"tool": "say", "args": {"text": "looking at the tabs"}}, {"sleep": 4}, {"tool": "done", "args": {"summary": "Two tabs."}})
        self.asks(page, "what runs?")
        live = "document.querySelector('#sysop-feed').textContent.includes('looking at the tabs') && !document.querySelector('#sysop-feed').textContent.includes('Two tabs.')"
        page.wait_for(live, 15, "what it says while it works")
        other = self.open()
        other.wait_for(live, 5, "the turn so far, on a page that came later")
        for p in (page, other):
            self.says(p, "Two tabs.")

    def test_another_name_fewer_blocks_and_another_main_bot_need_no_change_of_the_page(self):
        self.stack.end("bots")
        root = os.path.join(self.stack.dir, "definitions")
        bot(root, "sysop", "Ana", main=True, blocks=["conversation", "approvals", "settings"])
        bot(root, "bia", "Bia", blocks=["conversation"])
        self.stack.start_bots(root)
        self.sysop()
        page = self.open()
        title = "document.querySelector('.sysop-title').textContent"
        page.wait_for(title + ".includes('Ana')", 15, "its name")
        page.wait_for("!(%s)('sysop-tab-now')" % SHOWN, 5, "no tab for what it does not have")
        page.wait_for("!document.getElementById('sb-boot') || getComputedStyle(document.getElementById('sb-boot')).opacity === '0'", 10)
        self.assertNotIn("Sysop", page.eval("document.getElementById('sysop-panel').innerText"))
        self.shot(page, "named")
        self.stack.script({"tool": "done", "args": {"summary": "I am Ana."}})
        self.asks(page, "who are you?")
        self.says(page, "I am Ana.")
        # Settings: a row for each thing it takes, and who is the main one, since there are two
        page.eval("document.querySelector('[data-open-settings]').click()")
        page.eval("document.querySelector('#settings-nav .snav-item[data-section=sysop]').click()")
        page.wait_for("[...document.querySelectorAll('#main-bot option')].map((o) => o.textContent).join().includes('Bia')", 10, "the choice of the main bot")
        self.shot(page, "settings")
        page.eval("(() => { const s = document.getElementById('main-bot'); s.value = 'bia'; s.dispatchEvent(new Event('change', { bubbles: true })); })()")
        page.wait_for(title + ".includes('Bia')", 15, "the other one in the panel")


if __name__ == "__main__":
    unittest.main()
