"""The page of the Chat in a real browser, on a computer and in the size of a phone (docs/chat-mode.md, "The page"): a person writes, reads,
answers, stops, goes up and comes back, and the page keeps its place, its draft and its words.

The stack of tests/support/studio_support.py with chat=True: the worktree's Studio and chat engine, and the fake agent `demo` of
tests/support/chat (no model, no network). The real programs are in tests/slow/test_chat_real.py. Needs SWARMBOX_TEST_REAL=1
(sh dev/test-slow.sh sets it); skips when hc, node, chromium or node_modules are missing. SWARMBOX_TEST_SHOTS=FOLDER keeps a picture of each
scene, and of a step that failed.
"""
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
DESK = (1280, 860, False)
PHONE = (390, 844, True)
SHOTS = os.environ.get("SWARMBOX_TEST_SHOTS")
# the stack runs no voice addon; the page puts in front a session that another test just closed; two pages order the list at once, and one does it again
EXPECTED = ("/voice/v1", "/box/v1/screens/actions", "/box/v1/clients/actions")
PANE = "document.querySelector('.chat-pane:not([hidden])')"
SCROLL = PANE + ".querySelector('.c-scroll')"
INPUT = PANE + ".querySelector('textarea')"
AT_END = "(() => { const s = %s; return s.scrollHeight - s.scrollTop - s.clientHeight < 3; })()" % SCROLL


def js(v):
    return json.dumps(v)


def one(css):
    return "!!%s.querySelector(%s)" % (PANE, js(css))


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class TheChatPage(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.stack = studio_support.StudioStack(tabs=("shell",), chat=True, hover=True).start()
        cls.addClassCleanup(cls.stack.stop)
        cls.work = os.path.join(cls.stack.dir, "work")
        os.makedirs(os.path.join(cls.work, "src"))
        with open(os.path.join(cls.work, "src", "api.py"), "w") as f:
            f.write("def get(key):\n    return key\n")

    def chat(self, text="", **more):
        a = self.stack.open("demo", self.work, view="chat", text=text, **more)["tab"]
        session = self.stack.session_at(a)
        self.addCleanup(self.stack.call, "POST", "/box/v1/sessions/%s/actions" % session, {"action": "close"})
        return a

    def open(self, size=DESK, errors=EXPECTED):
        page = self.stack.browser.new_page(*size)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); localStorage.setItem('swarmbox-herdr-auth-dismissed', '1'); } catch (_) {}")
        page.send("Page.bringToFront")
        page.navigate(self.stack.url + "/")

        def end():
            if self._outcome.success:
                self.assertEqual([e for e in page.errors if not any(x in e for x in errors)], [])
            else:
                self.shot(page, "failed", tempfile.gettempdir())
            page.close()
        self.addCleanup(end)
        return page

    def shot(self, page, name, folder=SHOTS):
        if folder:
            size = "phone" if page.eval("innerWidth") < 861 else "desk"
            print("picture: %s" % page.screenshot(os.path.join(folder, "chat-%s-%s-%s.png" % (self.id().rsplit(".", 1)[-1][5:], name, size))), file=sys.stderr)

    def ready(self, page, address):
        page.wait_for("%s && %s && %s.dataset.chat === %s" % (PANE, one(".c-composer"), PANE, js(self.stack.session_at(address))), 15, "the chat")

    def write(self, page, text):
        page.eval("%s.focus()" % INPUT)
        page.send("Input.insertText", {"text": text})

    def says(self, page, text, seconds=10):
        page.wait_for("%s.innerText.includes(%s)" % (PANE, js(text)), seconds, "the words %r" % text)

    def click(self, page, css):
        """A real press at the middle of an element, so what covers it is found out."""
        at = page.wait_for("(() => { const e = %s.querySelector(%s) || document.querySelector(%s); if (!e) return null; e.scrollIntoView({ block: 'nearest' });"
                           " const r = e.getBoundingClientRect(); const x = r.x + r.width / 2, y = r.y + r.height / 2; const top = document.elementFromPoint(x, y);"
                           " return r.width && (e === top || e.contains(top)) ? [x, y] : null; })()" % (PANE, js(css), js(css)), 5, "a press on " + css)
        for kind in ("mousePressed", "mouseReleased"):
            page.send("Input.dispatchMouseEvent", {"type": kind, "x": at[0], "y": at[1], "button": "left", "clickCount": 1})

    def overflow(self, page):
        self.assertEqual(page.eval("[document.documentElement.scrollWidth <= innerWidth, %s.scrollWidth <= %s.clientWidth]" % (SCROLL, SCROLL)), [True, True])

    def test_a_new_chat_has_its_line_all_along_and_one_name(self):
        repo = os.path.join(self.stack.dir, "work", "shop")
        for args in (["init", "-q", "-b", "main", repo], ["-C", repo, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "one"]):
            subprocess.run(["git", *args], check=True, env=self.stack.env)
        here = self.stack.open("demo", repo, view="chat")["tab"]
        page = self.open()
        rows = "[...document.querySelectorAll('#sidebar-agents .agent-card')]"
        page.wait_for("%s.some((r) => r.dataset.rowFor === %s) && import('/app/state.js').then((m) => m.state.bootDismissed)" % (rows, js(here)), 15, "the list")
        for where, name in (("same", "shop"), ("new", "sb-wt-")):
            page.eval("""(() => { const known = %s.map((r) => r.dataset.rowFor); window.__said = []; window.__eye?.disconnect();
              window.__eye = new MutationObserver(() => { const r = %s.find((x) => !known.includes(x.dataset.rowFor)), n = r?.querySelector('.agent-card-name-text');
                const said = !r ? 'no line' : n.classList.contains('is-unnamed') ? '' : n.textContent; if (said !== window.__said.at(-1)) window.__said.push(said); window.__row = r?.dataset.rowFor; });
              window.__eye.observe(document.getElementById('sidebar-agents'), { childList: true, subtree: true });
              import('/app/state.js').then((m) => m.actions.spawnTab('agent', { agent: 'demo', cwd: %s, worktree_choice: '%s', view: 'chat' })); })()""" % (rows, rows, js(repo), where))
            page.wait_for("/^c\\d+$/.test(window.__row)", 15, "its session")
            said = page.eval("window.__said")
            if said[0] == "no line":      # the list was drawn for another reason before the page asked for it
                said = said[1:]
            self.assertEqual(len(said), 1 if where == "same" else 2, "its name, once it is known: %s" % said)
            self.assertTrue(said[-1].startswith(name) and "no line" not in said and (where == "same" or said[0] == ""), said)
            page.eval("window.__eye.disconnect()")

    # ---- a conversation, at both sizes

    def talk(self, size):
        a = self.chat(title="Fix the api")
        page = self.open(size)
        self.ready(page, a)
        self.shot(page, "empty")
        self.write(page, "tour of it")
        if size is PHONE:
            page.key("Enter")   # the phone's keyboard: a new line, not a message
            self.assertEqual(page.eval(INPUT + ".value"), "tour of it\n")
            self.click(page, ".c-send")
        else:
            page.key("Enter")
        self.says(page, "All 14 tests pass.")
        page.wait_for("%s.querySelectorAll('.c-answer[data-end=\"1\"]').length === 1" % PANE)
        self.assertEqual(page.eval(INPUT + ".value"), "")
        self.assertEqual(page.eval("[...%s.querySelectorAll('.c-feed > .c-steps')].length" % PANE), 2)
        self.assertTrue(page.eval(one(".c-diff .c-ln-add")))         # a change is open by itself
        self.assertFalse(page.eval(one(".c-step[data-kind=read] .c-out")))
        self.click(page, ".c-step[data-kind=execute] .c-step-head")
        page.wait_for(one(".c-step[data-kind=execute] .c-out"))
        self.overflow(page)
        page.eval("%s.scrollTop = 1e6" % SCROLL)   # the press may have gone up to reach the step: the reader comes back down
        page.wait_for(AT_END)
        self.shot(page, "answer")
        self.write(page, "ask first")
        self.click(page, ".c-send")
        page.wait_for(one(".c-ask"))
        self.shot(page, "ask")
        self.click(page, ".c-ask .is-yes")
        self.says(page, "It is made.")
        page.wait_for("!" + one(".c-ask"))
        self.write(page, "form")
        self.click(page, ".c-send")
        page.wait_for(one(".c-ask.is-question"))
        self.assertTrue(page.eval("%s.querySelector('.c-ask .is-yes').disabled" % PANE))
        self.click(page, ".c-choice:nth-child(2)")
        self.shot(page, "question")
        self.click(page, ".c-ask .is-yes")
        self.says(page, '"color":"green"')
        self.overflow(page)
        self.assertTrue(page.eval(AT_END))
        return page

    def test_desk_a_conversation(self):
        page = self.talk(DESK)
        self.assertEqual(page.eval("document.activeElement === %s" % INPUT), True)

    def test_phone_a_conversation(self):
        page = self.talk(PHONE)
        # the touch keys and the capsule are the terminal's; the Sysop is in the top bar
        self.assertEqual(page.eval("['touch-keys', 'mobile-capsule'].map((i) => document.getElementById(i).offsetHeight)"), [0, 0])
        self.click(page, "#btn-chat-sysop")
        page.wait_for("document.querySelector('.app').dataset.mobileSysop === '1'")

    # ---- the composer

    def test_a_draft_survives_a_reload_and_the_queue_gives_a_message_back(self):
        a = self.chat()
        page = self.open()
        self.ready(page, a)
        self.write(page, "half a thought")
        page.navigate(self.stack.url + "/")
        self.ready(page, a)
        self.assertEqual(page.eval(INPUT + ".value"), "half a thought")
        page.eval("%s.value = ''; %s.dispatchEvent(new Event('input'))" % (INPUT, INPUT))
        self.write(page, "slow work")
        page.key("Enter")
        page.wait_for(one(".c-stop:not([hidden])"))
        self.assertFalse(page.eval(one(".c-send:not([hidden])")))      # nothing written: the one button is Stop
        self.write(page, "and then this")
        page.key("Enter")
        self.says(page, "and then this")
        page.key("Escape")                                               # stops the turn
        page.wait_for("!" + one(".c-stop:not([hidden])"), 10)
        self.says(page, "You said: and then this")                       # what waited goes next

    def test_a_message_sent_during_a_turn_says_how_far_it_got(self):
        for size in (DESK, PHONE):
            a = self.chat()
            page = self.open(size)
            self.ready(page, a)
            how = lambda text: page.wait_for("(() => { const e = [...%s.querySelectorAll('.c-user')].find((x) => x.textContent.includes(%s));"
                                             " return e ? [e.dataset.delivery, (e.querySelector('.c-how') || {}).textContent || ''] : null; })()" % (PANE, js(text)), 10, text)
            self.write(page, "slower work")
            self.click(page, ".c-send")
            page.wait_for(one(".c-stop:not([hidden])"))
            self.says(page, "3 ")
            self.assertEqual(how("slower work"), ["read", ""])             # one that begins a turn says nothing
            self.write(page, "and the tests")
            self.click(page, ".c-send")
            page.wait_for(one('.c-user[data-delivery="read"] .c-how'))      # this agent reads it at once
            self.assertEqual(how("and the tests"), ["read", "Read during the turn"])
            self.overflow(page)
            self.shot(page, "read")
            session = self.stack.session_at(a)
            self.stack.call("POST", "/box/v1/sessions/%s/messages" % session, {"content": {"text": "for later", "images": []}, "when": "idle"})
            page.wait_for(one(".c-wants .is-want .c-link"))
            self.says(page, "Queued \u00b7 goes when this turn ends")
            self.click(page, ".c-stop")                                      # what the box held is not lost from sight
            page.wait_for(one('.c-user[data-delivery="lost"] .c-link'), 10)
            self.assertEqual(how("for later")[0], "lost")
            self.shot(page, "lost")
            self.click(page, '.c-user[data-delivery="lost"] .c-link')
            self.assertEqual(page.eval(INPUT + ".value"), "for later")

    def test_the_menus_of_commands_files_and_settings_by_the_keyboard(self):
        a = self.chat("hello")
        page = self.open()
        self.ready(page, a)
        self.says(page, "You said: hello")
        self.write(page, "/re")
        page.wait_for(one(".c-menu-item"))
        self.assertEqual(page.eval("[...%s.querySelectorAll('.c-menu-l')].map((e) => e.textContent)" % PANE), ["/review"])
        self.shot(page, "commands")
        page.key("Enter")
        self.assertEqual(page.eval(INPUT + ".value"), "/review ")
        self.write(page, "@api")
        page.wait_for(one(".c-menu-item"))
        page.key("Tab")
        self.assertEqual(page.eval(INPUT + ".value"), "/review @src/api.py ")
        page.eval("%s.querySelector('[data-chip=model]').focus()" % PANE)
        page.key("Enter")
        page.wait_for(one(".c-menu-item"))
        page.key("ArrowDown")
        page.key("Enter")
        page.wait_for("%s.querySelector('[data-chip=model]').textContent === 'Two· Effort'" % PANE)
        self.assertTrue(page.eval("document.activeElement === %s.querySelector('[data-chip=model]')" % PANE))

    def test_arrow_up_and_down_recall_history_commands_stopped_turns_and_draft(self):
        a = self.chat()
        page = self.open()
        self.ready(page, a)
        # 1. normal prompt, multiline prompt, and slash command (which matches availableCommands)
        self.write(page, "first prompt")
        page.key("Enter")
        self.says(page, "You said: first prompt")
        self.write(page, "multi line one\nmulti line two")
        page.key("Enter")
        self.says(page, "You said: multi line one")
        self.write(page, "/review")
        page.wait_for(one(".c-menu-item"))
        page.key("Escape")
        page.wait_for("!" + one(".c-menu-item"))
        page.key("Enter")
        self.says(page, "You said: /review")
        # 2. a turn stopped via Escape (plus a queued message cancelled on Stop)
        self.write(page, "slower stop me")
        page.key("Enter")
        page.wait_for(one(".c-stop:not([hidden])"))
        page.key("Escape")
        page.wait_for("!" + one(".c-stop:not([hidden])"), 10)
        # 3. type an unsent draft, walk up through all history items (including stopped + multiline + /review) and back down
        self.write(page, "unsent draft")
        page.key("ArrowUp")
        self.assertEqual(page.eval(INPUT + ".value"), "slower stop me")
        self.assertEqual(page.eval(INPUT + ".selectionStart"), len("slower stop me"))
        page.key("ArrowUp")
        self.assertEqual(page.eval(INPUT + ".value"), "/review")
        self.assertFalse(page.eval(one(".c-menu-item")))  # recalling /review must NOT open the / autocomplete menu
        page.key("ArrowUp")
        self.assertEqual(page.eval(INPUT + ".value"), "multi line one\nmulti line two")
        self.assertEqual(page.eval(INPUT + ".selectionStart"), 0)
        page.key("ArrowUp")
        self.assertEqual(page.eval(INPUT + ".value"), "first prompt")
        page.key("ArrowUp")
        self.assertEqual(page.eval(INPUT + ".value"), "first prompt")
        page.key("ArrowDown")
        self.assertEqual(page.eval(INPUT + ".value"), "multi line one\nmulti line two")
        page.key("ArrowDown")
        self.assertEqual(page.eval(INPUT + ".value"), "/review")
        self.assertFalse(page.eval(one(".c-menu-item")))
        page.key("ArrowDown")
        self.assertEqual(page.eval(INPUT + ".value"), "slower stop me")
        page.key("ArrowDown")
        self.assertEqual(page.eval(INPUT + ".value"), "unsent draft")
        # 4. recalling a slash command lets Enter re-send it directly without opening the / menu
        reviews_before = page.eval("[...%s.querySelectorAll('.c-answer')].filter((e) => e.innerText.includes('You said: /review')).length" % PANE)
        page.key("ArrowUp")
        page.key("ArrowUp")
        self.assertEqual(page.eval(INPUT + ".value"), "/review")
        self.assertFalse(page.eval(one(".c-menu-item")))
        page.key("Enter")
        self.assertEqual(page.eval(INPUT + ".value"), "")
        page.wait_for("[...%s.querySelectorAll('.c-answer')].filter((e) => e.innerText.includes('You said: /review')).length === %d" % (PANE, reviews_before + 1), 10, "re-sent /review")
        # 5. multiline draft with caret on line 2 does NOT trigger history on ArrowUp; line 1 does
        self.write(page, "draft line 1\ndraft line 2")
        page.key("ArrowUp")
        self.assertEqual(page.eval(INPUT + ".value"), "draft line 1\ndraft line 2")
        self.assertLessEqual(page.eval(INPUT + ".selectionStart"), len("draft line 1"))
        page.key("ArrowUp")
        self.assertEqual(page.eval(INPUT + ".value"), "/review")
        page.key("ArrowDown")
        self.assertEqual(page.eval(INPUT + ".value"), "draft line 1\ndraft line 2")
        # 6. open / menu still uses ArrowUp / ArrowDown for menu navigation
        page.eval("%s.value = ''; %s.dispatchEvent(new Event('input'))" % (INPUT, INPUT))
        self.write(page, "/")
        page.wait_for("%s.querySelectorAll('.c-menu-item').length >= 2" % PANE)
        first_opt = page.eval("%s.querySelector('.c-menu-item[aria-selected=\"true\"] .c-menu-l').textContent" % PANE)
        page.key("ArrowDown")
        second_opt = page.eval("%s.querySelector('.c-menu-item[aria-selected=\"true\"] .c-menu-l').textContent" % PANE)
        self.assertNotEqual(first_opt, second_opt)
        self.assertEqual(page.eval(INPUT + ".value"), "/")
        page.key("ArrowUp")
        self.assertEqual(page.eval("%s.querySelector('.c-menu-item[aria-selected=\"true\"] .c-menu-l').textContent" % PANE), first_opt)
        self.assertEqual(page.eval(INPUT + ".value"), "/")
        page.key("Escape")
        page.wait_for("!" + one(".c-menu-item"))

    def test_a_picture_goes_with_the_message_and_shows_in_it(self):
        a = self.chat()
        page = self.open()
        self.ready(page, a)
        page.eval("""(async () => { const c = document.createElement('canvas'); c.width = 3000; c.height = 1500; c.getContext('2d').fillRect(9, 9, 900, 900);
          const b = await new Promise((r) => c.toBlob(r)); const d = new DataTransfer(); d.items.add(new File([b], 'a.png', { type: 'image/png' }));
          %s.dispatchEvent(new ClipboardEvent('paste', { clipboardData: d, bubbles: true, cancelable: true })); })()""" % INPUT)
        page.wait_for(one(".c-shot img"))
        self.write(page, "look")
        self.shot(page, "attached")
        page.key("Enter")
        self.says(page, "You said: look")
        page.wait_for("%s.querySelector('.c-feed .c-pic img')?.naturalWidth === 2000" % PANE, 10, "the picture, made smaller")
        # seen large in the page itself, at its real size after a click, and gone with Esc
        page.eval("%s.querySelector('.c-pic').click()" % PANE)
        page.wait_for("document.querySelector('.c-view[open] img')?.clientWidth > 600")
        page.eval("document.querySelector('.c-view img').click()")
        page.wait_for("document.querySelector('.c-view img').clientWidth === 2000")
        page.key("Escape")
        page.wait_for("!document.querySelector('.c-view')")

    # ---- the connection

    def test_a_connection_that_died_without_a_word_is_opened_again(self):
        a = self.chat("hello")
        page = self.open()
        page.add_init_script("""window.beats = Array.from({ length: 80 }, () => { const b = { n: 0 }; setInterval(() => { b.n++; }, 100); return b; });
          const Real = WebSocket; window.WebSocket = class extends Real { set onmessage(f) { super.onmessage = f && ((e) => { if (this !== window.deaf) f(e); }); }
            constructor(u) { super(u); if (u.endsWith('/box/v1/listen')) window.last = this; } };""")
        page.navigate(self.stack.url + "/")
        self.ready(page, a)
        self.says(page, "You said: hello")
        page.eval("window.deaf = window.last")          # open, and nothing comes on it any more
        self.write(page, "still there?")
        page.key("Enter")
        page.eval("(() => { const now = Date.now; Date.now = () => now() + 30000; })()")
        self.says(page, "You said: still there?")
        self.assertTrue(page.eval("window.last !== window.deaf"))
        # what the page draws ends no timer but its own
        was = page.eval("window.beats.map((b) => b.n)")
        page.eval("new Promise((r) => setTimeout(r, 400))")
        self.assertEqual([i for i, n in enumerate(page.eval("window.beats.map((b) => b.n)")) if n == was[i]], [])

    # ---- the scroll

    def test_a_long_conversation_stays_still_for_a_reader_who_went_up(self):
        a = self.chat("many 400")
        for size in (DESK, PHONE):
            page = self.open(size)
            self.ready(page, a)
            self.says(page, "Answer 400:", 20)
            self.assertTrue(page.eval(AT_END))
            self.assertLess(page.eval("%s.querySelectorAll('.c-answer').length" % PANE), 250)  # only the end of it
            # going up brings the older ones, and the line being read stays where it is
            for _ in range(2):
                first = page.eval("(() => { const s = %s; s.scrollTop = 60; s.dispatchEvent(new Event('scroll')); const e = s.querySelector('.c-feed').firstElementChild; window.E = e; return e.getBoundingClientRect().top; })()" % SCROLL)
                page.wait_for("E !== %s.querySelector('.c-feed').firstElementChild" % PANE, 10, "older messages")
                page.eval("new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)))")
                self.assertAlmostEqual(page.eval("E.getBoundingClientRect().top"), first, delta=2)
            page.eval("%s.scrollTop -= 200" % SCROLL)
            page.eval("new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)))")
            top = page.eval("E.getBoundingClientRect().top")
            self.stack.say(a, "news for %s" % size[0])
            page.wait_for("%s.innerText.includes('You said: news for %s')" % (PANE, size[0]))
            self.assertAlmostEqual(page.eval("E.getBoundingClientRect().top"), top, delta=2)
            self.assertEqual(page.eval("%s.querySelector('.c-down').dataset.unseen" % PANE), "1")
            self.shot(page, "up")
            self.click(page, ".c-down")
            page.wait_for(AT_END)
            page.wait_for("%s.querySelector('.c-down').hidden" % PANE)

    def test_the_earlier_prompts_lead_to_a_message_the_page_does_not_have(self):
        a = self.chat("the first words")
        for text in ("many 400", "the last words"):
            self.stack.say(a, text)
        lit = "(() => { const e = %s.querySelector('.c-user[data-lit]'); if (!e) return ''; const r = e.getBoundingClientRect(), s = %s.getBoundingClientRect();" \
              " return r.top >= s.top && r.bottom <= s.bottom ? e.querySelector('.c-bubble').textContent : ''; })()" % (PANE, SCROLL)
        for size in (DESK, PHONE):
            page = self.open(size)
            self.ready(page, a)
            self.says(page, "You said: the last words", 20)
            self.assertFalse(page.eval("%s.innerText.includes('You said: the first words')" % PANE))
            self.click(page, "#btn-asked")
            page.wait_for("document.querySelectorAll('.ask-hist-row').length === 3")
            self.shot(page, "history")
            self.click(page, ".ask-hist-row:last-child")
            page.wait_for(lit + " === 'the first words'", 10, "the first message, lit")
            self.shot(page, "there")
            if size is DESK:
                self.click(page, ".c-turn:last-child")
            else:
                self.click(page, "#btn-asked")
                self.click(page, ".ask-hist-row")
            page.wait_for(lit + " === 'the last words'", 10, "the last message, lit")
            self.assertEqual(page.eval("%s.querySelector('.c-turns').getClientRects().length > 0" % PANE), size is DESK, "only a desk has room for the marks")

    def test_a_command_the_adapter_answers_says_that_it_is_on_its_way(self):
        for size in (DESK, PHONE):
            a = self.chat("slow one")
            page = self.open(size)
            self.ready(page, a)
            self.write(page, "/clock 1500")
            self.click(page, ".c-send")
            page.wait_for(one(".c-looking"))
            page.wait_for("getComputedStyle(%s.querySelector('.c-looking')).opacity === '1'" % PANE)
            self.shot(page, "looking")
            self.says(page, "It is noon.")
            self.assertFalse(page.eval(one(".c-looking")))
            self.assertEqual(page.eval("[...%s.querySelectorAll('.c-md th, .c-md td')].map((e) => getComputedStyle(e).textAlign.replace('start', 'left'))" % PANE),
                             ["left", "right"] * 2)   # a title stands on the side of its column
            self.shot(page, "answered")

    def test_typing_never_moves_the_conversation(self):
        a = self.chat("many 40")
        page = self.open()
        self.ready(page, a)
        self.says(page, "Answer 40:")
        self.write(page, "one\ntwo\nthree\nfour\nfive")
        page.wait_for(AT_END)
        # a conversation whose height changes only while the text is measured is moved by Safari, and by Chromium when it is short: look at that moment
        page.eval("(() => { const i = %s, s = %s, own = Object.getOwnPropertyDescriptor(Element.prototype, 'scrollHeight'); window.__seen = [s.clientHeight];"
                  " Object.defineProperty(i, 'scrollHeight', { get() { window.__seen.push(s.clientHeight); return own.get.call(i); } }); })()" % (INPUT, SCROLL))
        for c in "abc":
            page.send("Input.insertText", {"text": c})
        seen = page.eval("window.__seen")
        self.assertGreater(len(seen), 3)
        self.assertEqual(len(set(seen)), 1, seen)
        self.assertTrue(page.eval(AT_END))

    def test_the_light_over_a_command_that_prints_all_the_time_goes_all_the_way(self):
        a = self.chat("hello")
        page = self.open()
        self.ready(page, a)
        self.write(page, "noisy")
        self.click(page, ".c-send")
        page.wait_for(one(".c-feed > .c-user + .c-working"))   # how long it works, under the message that began it
        page.wait_for(one(".c-feed .c-lit.c-shine > .c-verb + .c-target"))   # one light, over the command too
        # the light is seen in each quarter of its way, though no one piece of text lives for a quarter of it
        page.eval("(() => { window.__quarters = new Set(); window.__words = new Set(); const look = () => { const e = %s.querySelector('.c-feed .c-lit.c-shine'); if (e) { __words.add(e);"
                  " __quarters.add(Math.min(3, Math.floor(parseFloat(getComputedStyle(e).backgroundPositionX) / 25))); }"
                  " requestAnimationFrame(look); }; look(); })()" % PANE)
        page.wait_for("window.__words.size > 20 && window.__quarters.size === 4")

    def test_what_an_agent_is_writing_keeps_its_lines_and_the_place_of_its_reader(self):
        page = self.open()
        page.navigate(self.stack.url + "/chat-catalog")
        got = page.eval("""(async () => {
          const { drawItem } = await import(document.querySelector('script[type=module][src]').src.replace(/[^/]*$/, 'app/chat-cards.js'));
          const e = document.createElement('div'); document.body.append(e);
          const ctx = { cwd: '/w', home: '/h', redraw: () => draw(60) };
          const draw = (n) => drawItem(e, { id: 'w', type: 'tool', kind: 'execute', status: 'writing', links: [], diffs: [], images: [],
            input: '{"command":' + JSON.stringify(Array.from({ length: n }, (_, i) => `echo "line ${i} of a long command, with some more words in it to fill it"`).join('\\n')).slice(0, -1) }, ctx);
          const tick = () => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
          draw(60); e.querySelector('.c-step-head').click(); await tick();
          const pre = e.querySelector('.c-pre'); const first = pre.firstChild; const end = () => pre.scrollHeight - pre.scrollTop - pre.clientHeight < 3;
          const out = { opened: end() };
          draw(200); await tick(); out.followed = end();
          pre.scrollTop = 0; await tick(); draw(300); await tick();
          out.same = e.querySelector('.c-pre') === pre && pre.firstChild === first; out.place = pre.scrollTop;
          out.words = [first.textContent.slice(0, 13), pre.textContent.trimEnd().split('\\n').length];
          return out; })()""")
        self.assertEqual(got, {"opened": True, "followed": True, "same": True, "place": 0, "words": ['echo "line 0 ', 300]})

    def test_a_slow_wheel_leaves_the_end_and_the_keys_move_the_conversation(self):
        a = self.chat("many 40")
        page = self.open()
        self.ready(page, a)
        self.says(page, "Answer 40:")
        page.wait_for(AT_END)
        x, y = page.center(SCROLL)
        top = page.eval(SCROLL + ".scrollTop")
        for _ in range(8):   # a touchpad, or the first frames of a smooth wheel: a few pixels each
            page.send("Input.dispatchMouseEvent", {"type": "mouseWheel", "x": x, "y": y, "deltaX": 0, "deltaY": -6})
            page.eval("new Promise((r) => setTimeout(r, 60))")
        self.assertLess(page.eval(SCROLL + ".scrollTop"), top - 30)
        top = page.eval(SCROLL + ".scrollTop")
        page.eval(INPUT + ".focus()")
        page.key("PageUp")
        page.wait_for("%s.scrollTop < %s - 100" % (SCROLL, top), 3, "PageUp from the composer")
        # the conversation that has the focus, with the keyboard in use, has no ring around it
        page.eval("%s.focus({ focusVisible: true })" % SCROLL)
        self.assertEqual(page.eval("(() => { const e = %s, s = getComputedStyle(e); return [document.activeElement === e, e.matches(':focus-visible'), s.boxShadow, s.outlineStyle]; })()" % SCROLL),
                         [True, True, "none", "none"])
        # back in the window with nothing focused: the letters go to the chat again
        page.eval("(document.activeElement.blur(), window.dispatchEvent(new Event('focus')))")
        self.assertTrue(page.eval("document.activeElement === %s" % INPUT))

    def test_nothing_takes_the_page_from_who_writes(self):
        a, b = self.chat("alpha", title="A"), self.chat("beta", title="B")
        page = self.open()
        self.ready(page, b)
        writes = "document.activeElement === %s && %s.dataset.chat" % (INPUT, PANE)
        first = self.stack.session_at(a)
        self.click(page, '.agent-card[data-row-for="%s"]' % a)
        page.wait_for("(%s) === %s" % (writes, js(first)), 3, "the focus in the chat that was picked")
        pause = "new Promise((r) => setTimeout(r, 1400))"   # past the time a page's own switch counts (follow-tab.js)
        self.write(page, "half a")
        page.eval(pause)
        self.stack.act("screens", "focus", self.stack.session_at(b), by="another-page")
        page.eval(pause)
        self.assertEqual(page.eval(writes), first)
        # typed a moment ago, nothing left in the box: it stays too
        page.eval("(%s.select(), document.execCommand('delete'))" % INPUT)
        self.stack.act("screens", "focus", self.stack.session_at(a), by="another-page")
        page.eval("new Promise((r) => setTimeout(r, 300))")
        self.stack.act("screens", "focus", self.stack.session_at(b), by="another-page")
        page.eval(pause)
        self.assertEqual(page.eval(writes), first)

    def test_a_slow_finger_leaves_the_end(self):
        a = self.chat("many 40")
        page = self.open(PHONE)
        self.ready(page, a)
        self.says(page, "Answer 40:")
        page.wait_for(AT_END)
        # lines go on coming while the finger moves a pixel at a time
        page.eval("(() => { const s = %s; window.grow = setInterval(() => { const p = document.createElement('p'); p.textContent = 'more'; s.querySelector('.c-inner').append(p); }, 30); })()" % SCROLL)
        page.send("Input.dispatchTouchEvent", {"type": "touchStart", "touchPoints": [{"x": 195, "y": 300}]})
        for i in range(1, 70):
            page.send("Input.dispatchTouchEvent", {"type": "touchMove", "touchPoints": [{"x": 195, "y": 300 + i}]})
            page.eval("new Promise(requestAnimationFrame)")
        page.send("Input.dispatchTouchEvent", {"type": "touchEnd", "touchPoints": []})
        page.eval("new Promise((r) => setTimeout(() => { clearInterval(window.grow); r(); }, 300))")
        self.assertFalse(page.eval(AT_END))

    def test_the_wheel_over_the_composer_moves_the_conversation(self):
        a = self.chat("many 60")
        page = self.open()
        self.ready(page, a)
        self.says(page, "Answer 60:")
        page.wait_for(AT_END)
        x, y = page.eval("(() => { const r = %s.getBoundingClientRect(); return [r.x + 60, r.y + 10]; })()" % INPUT)

        def wheel(dy):
            was = page.eval("%s.scrollTop" % SCROLL)
            page.send("Input.dispatchMouseEvent", {"type": "mouseWheel", "x": x, "y": y, "deltaX": 0, "deltaY": dy})
            page.wait_for("%s.scrollTop !== %s" % (SCROLL, was), 5, "the conversation to move")
            return page.eval("%s.scrollTop" % SCROLL) - was
        self.assertLess(wheel(-300), -200)
        self.assertGreater(wheel(100), 50)
        # a long draft moves first, for as long as it has more to show
        self.write(page, "line\n" * 60)
        top = page.eval("%s.scrollTop" % SCROLL)
        page.eval("%s.scrollTop = 200" % INPUT)
        x, y = page.eval("(() => { const r = %s.getBoundingClientRect(); return [r.x + 60, r.y + 40]; })()" % INPUT)
        page.send("Input.dispatchMouseEvent", {"type": "mouseWheel", "x": x, "y": y, "deltaX": 0, "deltaY": -60})
        page.wait_for("%s.scrollTop < 200" % INPUT, 5, "the draft to move")
        self.assertEqual(page.eval("%s.scrollTop" % SCROLL), top)

    def test_the_interface_grows_on_a_big_monitor_and_by_the_setting(self):
        a = self.chat("hello")
        text = "parseFloat(getComputedStyle(%s.querySelector('.c-md')).fontSize)" % PANE
        for size, scale in (((1280, 860, False), 1), ((1920, 1080, False), 1), ((2560, 1300, False), 1.15), ((3440, 1300, False), 1.25), ((3440, 700, False), 1), (PHONE, 1)):
            page = self.open(size)
            self.ready(page, a)
            self.says(page, "You said: hello")
            got = page.eval("Number(getComputedStyle(document.documentElement).getPropertyValue('--ui'))")
            self.assertEqual(got, scale, size)
            if size is not PHONE:
                self.assertAlmostEqual(page.eval(text), 15.5 * scale, delta=0.1)
            self.overflow(page)
            # the column takes its part of a wide pane, and the composer is as wide as the messages
            col, box, pane = page.eval("['.c-feed', '.c-foot-in', '.c-scroll'].map((c) => %s.querySelector(c).getBoundingClientRect().width)" % PANE)
            if size is not PHONE:
                self.assertAlmostEqual(col, min(max(760 * scale, pane * 0.86), 1060 * scale, pane - 48), delta=16, msg=size)
                self.assertAlmostEqual(col, box, delta=2)
        page = self.open()
        self.ready(page, a)
        self.says(page, "You said: hello")
        page.eval("import('/app/ui-scale.js').then((m) => m.setUiSize('125'))")
        page.wait_for("Math.abs(%s - 19.375) < 0.05" % text, 5, "the chosen size")
        page.navigate(self.stack.url + "/")
        self.ready(page, a)
        self.says(page, "You said: hello")
        page.wait_for("Math.abs(%s - 19.375) < 0.05" % text, 5, "the chosen size after a reload")

    def test_the_composer_grows_upward_with_images_and_no_early_scrollbar(self):
        a = self.chat()
        page = self.open()
        self.ready(page, a)
        paste = """(async (n) => { const d = new DataTransfer();
          for (let i = 0; i < n; i++) { const c = document.createElement('canvas'); c.width = 200; c.height = 120; c.getContext('2d').fillRect(0, 0, 200, 120);
            const b = await new Promise((r) => c.toBlob(r)); d.items.add(new File([b], 'shot-' + i + '.png', { type: 'image/png' })); }
          %s.dispatchEvent(new ClipboardEvent('paste', { clipboardData: d, bubbles: true, cancelable: true })); })""" % INPUT
        measure = """(() => { const t = %s, r = t.getBoundingClientRect();
          return { sh: t.scrollHeight, ch: t.clientHeight, oy: getComputedStyle(t).overflowY, top: r.top, bottom: r.bottom }; })()""" % INPUT
        base = page.eval(measure)
        self.assertEqual(base["oy"], "hidden")
        page.eval("(%s)(1)" % paste)
        page.wait_for("%s.querySelectorAll('.c-shot').length === 1" % PANE, 10, "1 attached image")
        self.write(page, "First line of a note\nSecond line of a note")
        page.eval("new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)))")
        m1 = page.eval(measure)
        self.assertLessEqual(m1["sh"], m1["ch"] + 2)
        self.assertEqual(m1["oy"], "hidden")
        self.assertAlmostEqual(m1["bottom"], base["bottom"], delta=2)
        page.eval("(%s)(3)" % paste)
        page.wait_for("%s.querySelectorAll('.c-shot').length === 4" % PANE, 10, "4 attached images")
        self.write(page, "\nThird line\nFourth line\nFifth line\nSixth line")
        page.eval("new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)))")
        m2 = page.eval(measure)
        self.assertLessEqual(m2["sh"], m2["ch"] + 2)
        self.assertEqual(m2["oy"], "hidden")
        self.assertGreater(m2["ch"], m1["ch"] + 40)
        self.assertLess(m2["top"], m1["top"] - 40)
        self.assertAlmostEqual(m2["bottom"], base["bottom"], delta=2)
        self.overflow(page)

    def test_another_tab_and_back_keeps_the_place_and_the_draft(self):
        a = self.chat("many 60")
        page = self.open()
        self.ready(page, a)
        self.says(page, "Answer 60:")
        self.write(page, "not sent")
        page.eval("%s.scrollTop = 900" % SCROLL)
        page.eval("new Promise((r) => setTimeout(r, 200))")
        top = page.eval(SCROLL + ".scrollTop")
        shell = next(s["tab"] for s in self.stack.screens() if s["kind"] != "chat")
        page.eval("document.querySelector('[data-row-for=%s]').click()" % js(shell))
        page.wait_for("!!document.querySelector('.term-pane.active:not(.hydrating)') && !document.getElementById('term-wrap').hidden && document.getElementById('chat-view').hidden", 15, "the terminal")
        page.eval("document.querySelector('[data-row-for=%s]').click()" % js(a))
        self.ready(page, a)
        self.assertAlmostEqual(page.eval(SCROLL + ".scrollTop"), top, delta=2)
        self.assertEqual(page.eval(INPUT + ".value"), "not sent")
        page.navigate(self.stack.url + "/")      # the box remembers the tab that was open
        self.ready(page, a)

    def test_the_keys_are_the_chats_from_another_window_and_from_another_agent(self):
        a, b = self.chat("hello"), self.chat("many 3")
        page = self.open()
        page.wait_for("import('/app/state.js').then((m) => %s.every((x) => m.state.visualOrder.includes(x)))" % js([a, b]), 15, "both in the list")
        page.wait_for(PANE + " !== null", 15, "a chat")
        writes = "document.activeElement === %s" % INPUT
        go = "import('/app/state.js').then((m) => { const n = m.state.visualOrder.indexOf(%s) + 1; document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: String(n), code: 'Digit' + n, altKey: true, bubbles: true, cancelable: true })); return true; })"
        for at in (a, b, a):   # by the keyboard, from the message box of the other
            page.eval(go % js(at))
            self.ready(page, at)
            page.eval("new Promise((r) => setTimeout(r, 120))")   # the focus of what was hidden goes at the next frame
            self.assertTrue(page.eval(writes), "the message box of the chat shown has the keys")
        page.eval("document.querySelector('.agent-card[data-row-for=%s]').click()" % js(b))
        self.ready(page, b)
        self.assertTrue(page.eval(writes))
        back = "window.dispatchEvent(new Event('focus')), true"
        self.click(page, ".c-answer")
        self.assertFalse(page.eval(writes), "a click on the conversation takes the keys from the message box")
        page.eval(back)
        self.assertTrue(page.eval(writes), "back in the window")
        page.eval("document.getElementById('goal-input').focus({ preventScroll: true })")
        had = page.eval("document.activeElement.id")
        page.eval(back)
        self.assertEqual(page.eval("document.activeElement.id"), had, "a field keeps them")

    def test_a_press_on_the_words_of_a_line_opens_it_while_it_is_drawn_again(self):
        a = self.chat("hello")
        page = self.open()
        self.ready(page, a)
        self.write(page, "noisy")
        self.click(page, ".c-send")
        page.wait_for(one(".c-feed .c-lit > .c-target") + " && " + one(".c-step[data-kind=execute] .c-chev"))
        head = PANE + ".querySelector('.c-step[data-kind=execute] > .c-step-head')"
        was = page.eval(head + ".getAttribute('aria-expanded')")
        x, y = page.center("%s.querySelector('.c-verb')" % head)
        press = lambda kind: page.send("Input.dispatchMouseEvent", {"type": kind, "x": x, "y": y, "button": "left", "clickCount": 1})
        press("mousePressed")
        page.eval("(() => { window.__verb = %s.querySelector('.c-verb'); })()" % head)
        page.wait_for("!window.__verb.isConnected", 5, "the words drawn again under the press")
        press("mouseReleased")
        page.wait_for("%s.getAttribute('aria-expanded') !== %s" % (head, js(was)), 3, "the press opened or closed it")

    def test_the_light_is_one_for_the_page_after_another_tab_and_back(self):
        a = self.chat("hello")
        page = self.open()
        self.ready(page, a)
        # a line that is not drawn again, one made later, and both hidden and shown again
        page.eval("import('/app/chat-cards.js').then(async (m) => { const s = %s; window.__lit = []; for (let i = 0; i < 2; i += 1) { const e = m.shineEl('Reading'); __lit.push(e); s.append(e);"
                  " await new Promise((r) => setTimeout(r, 330)); } return true; })" % SCROLL)
        page.eval("new Promise((r) => { const p = %s; p.style.display = 'none'; setTimeout(() => { p.style.display = ''; setTimeout(r, 200); }, 170); })" % PANE)
        x = page.eval("window.__lit.map((e) => e.getAnimations()[0]).map((n) => n.currentTime + Number(-n.effect.getTiming().delay) - document.timeline.currentTime)")
        self.assertEqual(len(x), 2)
        for off in x:
            self.assertAlmostEqual(off, 0, delta=40, msg="counted from the beginning of the page: %s" % x)

    def test_a_click_in_the_message_box_closes_what_a_button_opened(self):
        a = self.chat("hello")
        page = self.open()
        self.ready(page, a)
        for chip in ("model", "mode"):
            self.click(page, "[data-chip=%s]" % chip)
            page.wait_for(one(".c-menu:not([hidden])"))
            self.click(page, "textarea")
            page.wait_for("!" + one(".c-menu:not([hidden])"), 5, "no menu after a click in the message box")
        self.assertTrue(page.eval("document.activeElement === " + INPUT))

    def test_a_shell_in_the_folder_of_the_agent_opens_under_its_conversation(self):
        a = self.chat("hello")
        page = self.open()
        self.ready(page, a)
        self.says(page, "You said: hello")
        shown = "!!document.querySelector('#under-host .term-pane.active:not(.hydrating)')"
        self.click(page, "#btn-under")
        page.wait_for(shown, 15, "the shell under the conversation")
        self.assertTrue(page.eval("document.activeElement.closest('#under-host') !== null"))    # the keys are its
        shell = page.eval("document.querySelector('#under-host .term-pane').dataset.addr")
        page.send("Input.insertText", {"text": "echo in-$((40+2))-$PWD"})
        page.key("Enter")
        folder = page.eval("import('/app/state.js').then((m) => m.state.terminals.find((x) => x.address === %s).cwd)" % js(a))
        page.wait_for("import('/app/state.js').then((m) => { const b = m.state.tabSessions.get(%s).term.buffer.active; let s = ''; for (let i = 0; i < b.length; i += 1) s += b.getLine(i).translateToString(true);"
                      " return s.includes(%s); })" % (js(shell), js("in-42-" + folder)), 10, "the shell in the folder of the agent")
        self.assertTrue(page.eval("!!%s && import('/app/state.js').then((m) => m.state.activeId === %s)" % (PANE, js(a))))  # the page stays at the agent
        self.shot(page, "under")
        # hidden it goes on, and it is the same one the next time, after a reload too
        self.click(page, "#btn-under-close")
        page.wait_for("document.getElementById('under').hidden")
        page.key("i", "alt")
        page.wait_for(shown)
        page.navigate(self.stack.url + "/")
        self.ready(page, a)
        page.wait_for(shown, 15, "the shell after a reload")
        self.assertEqual(page.eval("document.querySelector('#under-host .term-pane').dataset.addr"), shell)
        # as a tab it leaves the panel, and the panel takes it back
        self.click(page, "#btn-under-tab")
        page.wait_for("!!document.querySelector('#terminal .term-pane.active:not(.hydrating)') && document.getElementById('under').hidden", 15, "the shell as a tab")
        self.assertTrue(page.eval("document.getElementById('btn-under').hidden"))

    def test_the_folder_and_the_other_view_are_in_the_menu_of_the_card(self):
        a = self.chat("hello")
        page = self.open()
        self.ready(page, a)
        self.says(page, "You said: hello")
        self.click(page, "#btn-files")
        page.wait_for("!!document.querySelector('#file-drawer .sbv-dir-view')", 10, "the files of the folder")
        page.key("Escape")
        page.wait_for("document.getElementById('file-drawer-backdrop').classList.contains('hidden')")
        page.wait_for("import('/app/state.js').then((m) => { const card = [...document.querySelectorAll('.agent-card')].find((x) => x.dataset.rowFor === m.state.activeId);"
                      " return Boolean(card) && !card.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true, clientX: 60, clientY: 200 })); })", 10, "the card")
        page.wait_for("!!document.querySelector('.card-ctx-menu [data-view=terminal]')")
        self.shot(page, "menu")
        page.eval("document.querySelector('.card-ctx-menu [data-view=terminal]').click()")
        page.wait_for("document.getElementById('app').dataset.view === 'terminal'", 20, "the conversation as a terminal")
        # the fake agent runs no program in its terminal, so its row there is a shell's: what the card of a real one has in its menu
        self.assertEqual(page.eval("Promise.all([import('/app/state.js'), import('/app/tab-views.js')]).then(([s, v]) => v.viewMoves({ address: s.state.activeId, agent: 'demo' }).map((x) => x.view))"), ["chat"])

    # ---- the engine goes away

    def test_an_engine_that_dies_is_told_and_the_conversation_goes_on(self):
        a = self.chat("hello")
        page = self.open(errors=EXPECTED + ("503",))
        self.ready(page, a)
        self.says(page, "You said: hello")
        self.stack.kill_engine()
        page.wait_for("!!document.querySelector('.c-line:not([hidden]) .c-shine') || !document.querySelector('.chat-pane')", 10, "the line, or the tab gone from the list")
        self.shot(page, "lost")
        self.stack.start_engine()
        self.ready(page, a)
        page.wait_for("!%s.querySelector('.c-line:not([hidden])')" % PANE, 20, "the line gone")
        self.write(page, "again")
        page.key("Enter")
        self.says(page, "You said: again", 15)

    # ---- how one is opened

    def test_new_agent_offers_the_chat(self):
        page = self.open()
        page.wait_for("document.documentElement.classList.contains('swarmbox-ready')")
        page.eval("import('/app/state.js').then((m) => { m.state.installedAgents = [{ id: 'demo', name: 'Demo' }]; return import('/app/new-agent.js'); }).then((m) => { m.openNewAgentPopover(false, %s); })" % js(self.work))
        page.wait_for("!!document.querySelector('.nag-views [data-choice=chat]')")
        self.assertEqual(page.eval("document.querySelector('.nag-views [data-choice=chat]').getAttribute('aria-checked')"), "true")   # unless the terminal was chosen last
        page.key("v")
        self.assertEqual(page.eval("document.querySelector('.nag-views [data-choice=terminal]').getAttribute('aria-checked')"), "true")
        page.key("v")
        self.assertEqual(page.eval("document.querySelector('.nag-views [data-choice=chat]').getAttribute('aria-checked')"), "true")
        self.shot(page, "new-agent")
        page.eval("document.querySelector('.nag-cta').click()")
        page.wait_for(PANE + " && " + one("textarea"), 15)
        page.wait_for("document.activeElement === %s" % INPUT)
        a = page.eval(PANE + ".dataset.chat")
        self.stack.call("POST", "/box/v1/sessions/%s/actions" % a, {"action": "close"})
        page.wait_for("!document.querySelector('.chat-pane[data-chat=%s]')" % js(a))

    def test_the_catalogue_draws_every_card_at_both_sizes(self):
        for size in (DESK, PHONE):
            page = self.open(size)
            page.navigate(self.stack.url + "/chat-catalog")
            page.wait_for("document.querySelectorAll('.cat-group').length > 15 && document.querySelectorAll('.c-ask').length > 4")
            self.assertTrue(page.eval("document.documentElement.scrollWidth <= innerWidth"))
            small = page.eval("innerWidth < 861 ? [...document.querySelectorAll('.c-btn, .c-choice, .c-step-head')].filter((b) => b.offsetHeight < 40).map((b) => b.className) : []")
            self.assertEqual(small, [])
            # every expandable step (including finished and live thought pills, reads, runs, mcp, helpers) opens downwards and closes cleanly
            check = page.eval("""(() => {
              const failed = [];
              for (const head of document.querySelectorAll('#catalog .c-step-head')) {
                if (head.getAttribute('aria-disabled') === 'true') continue;
                const step = head.closest('.c-step');
                const was = step.dataset.open;
                head.click();
                const body = step.querySelector('.c-step-body');
                if (was === '0' && (!body || !body.children.length || body.getBoundingClientRect().height <= 0)) {
                  failed.push(['open', step.dataset.kind, step.dataset.status]);
                }
                head.click();
                if (was === '0' && body && body.children.length !== 0) {
                  failed.push(['close', step.dataset.kind, step.dataset.status]);
                }
              }
              const emptyPlans = [...document.querySelectorAll('#catalog .c-card.c-plan')].filter((p) => !p.hidden && !p.querySelector('.c-md')).length;
              const rawTargets = [...document.querySelectorAll('#catalog .c-target')].map((e) => e.textContent).filter((t) => /^\\{"/.test(t));
              const badDiffs = [...document.querySelectorAll('#catalog .c-step[data-kind=edit] .c-target, #catalog .c-ask .c-diff-name')].map((e) => e.textContent).filter((t) => t.startsWith('/'));
              const badOpts = [...document.querySelectorAll('#catalog .c-ask .c-btn')].map((b) => b.textContent).filter((t) => /\\s$/.test(t));
              return { failed, emptyPlans, rawTargets, badDiffs, badOpts };
            })()""")
            self.assertEqual(check, {"failed": [], "emptyPlans": 0, "rawTargets": [], "badDiffs": [], "badOpts": []})

    def test_what_runs_in_the_background_is_one_drawer_over_the_composer(self):
        for size in (DESK, PHONE):
            page = self.open(size)
            page.navigate(self.stack.url + "/chat-catalog")
            page.wait_for("document.querySelectorAll('.c-ask').length > 4")
            page.eval("""import('/app/chat-tasks.js').then(({ createTasks }) => {
              window.__stopped = []; window.__take = false;
              const d = window.__d = createTasks({ stop: async (id) => { __stopped.push(id); return __take; } });
              d.el.id = 'drawer';
              const at = document.querySelector('[data-group=tasks] .c-drawer'); at.replaceWith(d.el);
              window.__jobs = ['a', 'b', 'c'].map((id) => ({ id, name: `Job ${id} with a name that is longer than the screen of a phone is wide, and goes on` }));
              d.draw(__jobs.slice(0, 1), true); return true; })""")
            # one: its stop is on the line. Refused, the button comes back
            self.click(page, "#drawer .c-drawer-stop")
            page.wait_for("__stopped.join() === 'a' && !!document.querySelector('#drawer .c-drawer-stop')")
            inside = page.eval("(() => { const d = document.querySelector('#drawer').getBoundingClientRect(), c = document.querySelector('#drawer + .c-composer').getBoundingClientRect();"
                               " return [d.left > c.left && d.right < c.right, d.bottom >= c.top, document.documentElement.scrollWidth <= innerWidth]; })()")
            self.assertEqual(inside, [True, True, True])
            # several: one line until it is opened, and "Stop all" asks once more
            page.eval("(() => { __take = true; __stopped.length = 0; __d.draw(__jobs, true); })()")
            self.assertEqual(page.eval("document.querySelectorAll('#drawer .c-drawer-all').length"), 0)
            self.click(page, "#drawer .c-drawer-head")
            page.wait_for("document.querySelector('#drawer .c-drawer-rows').getBoundingClientRect().height > 100")
            page.eval("Promise.all(document.querySelector('#drawer').getAnimations({ subtree: true }).filter((a) => a.effect.getComputedTiming().iterations === 1).map((a) => a.finished)).then(() => true)")
            self.assertEqual(page.eval("(() => { const r = document.querySelector('#drawer .c-drawer-rows'), c = document.querySelector('#drawer + .c-composer');"
                                       " return [r.scrollHeight - r.clientHeight, r.getBoundingClientRect().bottom <= c.getBoundingClientRect().top + 2]; })()"), [0, True])
            page.eval("document.querySelector('#drawer').scrollIntoView({ block: 'center' })")
            self.shot(page, "drawer")
            self.click(page, "#drawer .c-drawer-all")
            self.assertEqual(page.eval("__stopped.length"), 0)
            self.click(page, "#drawer .c-drawer-all.is-sure")
            page.wait_for("__stopped.join() === 'a,b,c' && document.querySelectorAll('#drawer .c-drawer-word').length === 3")
            page.eval("__d.draw([], true)")
            self.assertTrue(page.eval("document.querySelector('#drawer').hidden"))

    def test_a_line_under_the_pointer_is_as_wide_as_its_words_with_its_arrow_for_icon(self):
        page = self.open()
        page.navigate(self.stack.url + "/chat-catalog")
        page.wait_for("document.querySelectorAll('.c-ask').length > 4")
        line = "document.querySelector('[data-group=read] .c-step[data-status=done] > .c-step-head')"
        look = ("(() => { const h = %s, o = (s) => getComputedStyle(h.querySelector(s)).opacity; return [h.offsetWidth < h.parentElement.offsetWidth / 2,"
                " getComputedStyle(h).backgroundColor, o('.c-ico'), o('.c-chev')]; })()" % line)
        none = "rgba(0, 0, 0, 0)"
        self.assertEqual(page.eval(look), [True, none, "1", "0"])
        x, y = page.eval("(() => { const h = %s; h.scrollIntoView({ block: 'center' }); const r = h.getBoundingClientRect(); return [r.x + 40, r.y + r.height / 2]; })()" % line)
        page.send("Input.dispatchMouseEvent", {"type": "mouseMoved", "x": x, "y": y})
        page.wait_for("%s.matches(':hover') && JSON.stringify(%s) === %s" % (line, look, js(json.dumps([True, none, "0", "1"], separators=(",", ":")))))
        self.shot(page, "hover")

    def test_thoughts_folds_session_diffs_and_queued_bubbles_work_in_a_live_chat(self):
        a = self.chat(title="Export fix")
        page = self.open(DESK)
        self.ready(page, a)
        self.write(page, "work")
        page.key("Enter")
        self.says(page, "The 7 tests of the export pass.")
        # 1. thought pill expands downwards into .c-thought and collapses back without errors
        self.click(page, ".c-step[data-kind=thought] .c-step-head")
        page.wait_for(one(".c-step[data-kind=thought][data-open='1'] .c-thought"))
        self.assertIn("export times out", page.eval("%s.querySelector('.c-step[data-kind=thought] .c-thought').innerText" % PANE))
        self.click(page, ".c-step[data-kind=thought] .c-step-head")
        page.wait_for("!" + one(".c-step[data-kind=thought] .c-thought"))
        # 2. folded quiet steps expand and a step inside them opens too
        self.click(page, ".c-fold")
        page.wait_for(one(".c-fold-kids .c-step"))
        self.click(page, ".c-fold-kids .c-step[data-kind=read] .c-step-head")
        page.wait_for(one(".c-fold-kids .c-step[data-kind=read] .c-out"))
        # 3. session-rooted diffs show relative paths (no leading /)
        targets = page.eval("[...%s.querySelectorAll('.c-step[data-kind=edit] .c-target')].map((e) => e.textContent)" % PANE)
        self.assertIn("src/store/accounts.py", targets)
        self.assertFalse(any(t.startswith("/") for t in targets), targets)
        # 4. live streaming thought opened by hand updates in place and keeps its state when done
        live_ok = page.eval("""(async () => {
          const { drawItem } = await import('/app/chat-cards.js');
          const e = document.createElement('div'); document.body.append(e);
          const item = { id: 'th-live', type: 'thought', text: 'First line', live: true, at: '2026-01-05T14:32:00Z', parent: null };
          const ctx = { cwd: '/w', home: '/h', settled() {}, redraw: () => drawItem(e, item, ctx) };
          drawItem(e, item, ctx);
          e.querySelector('.c-step-head').click();
          const opened = e.dataset.open === '1' && !!e.querySelector('.c-thought .is-writing');
          item.text = 'First line\\n\\nSecond **bold** line';
          drawItem(e, item, ctx);
          const updated = e.querySelector('.c-thought').innerText.includes('Second bold line');
          item.live = false;
          drawItem(e, item, ctx);
          const settled = e.dataset.open === '1' && !e.querySelector('.c-thought .is-writing') && !e.querySelector('.c-shine');
          e.querySelector('.c-step-head').click();
          const closed = e.dataset.open === '0' && !e.querySelector('.c-thought');
          e.remove();
          return { opened, updated, settled, closed };
        })()""")
        self.assertEqual(live_ok, {"opened": True, "updated": True, "settled": True, "closed": True})
        # 5. sending/queued bubble keeps .c-user.is-want class (dashed queued style)
        self.write(page, "slower")
        page.key("Enter")
        page.wait_for(one(".c-stop:not([hidden])"))
        page.eval("""(() => {
          const orig = window.fetch;
          window.__holdFetch = new Promise((r) => { window.__releaseFetch = r; });
          window.fetch = (...a) => (String(a[0]).includes('/messages') ? window.__holdFetch.then(() => orig(...a)) : orig(...a));
        })()""")
        self.write(page, "queued while busy")
        page.key("Enter")
        page.wait_for(one(".c-wants .c-user.is-want"))
        self.assertEqual(page.eval("getComputedStyle(%s.querySelector('.c-wants .c-user.is-want .c-bubble')).borderStyle" % PANE), "dashed")
        page.eval("window.__releaseFetch()")
        page.key("Escape")
        page.wait_for("!" + one(".c-stop:not([hidden])"), 10)
        self.overflow(page)


if __name__ == "__main__":
    unittest.main()
