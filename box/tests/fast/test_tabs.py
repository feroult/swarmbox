"""swarmbox-tabs (container/scripts/swarmbox-tabs.py) against a FAKE herdr-core hc (tests/support/tabs_support.py): the tab fields, the active tab,
addressing, the screen pipeline (markers, last N lines, clip, secrets), the typing rules (pause, separate Enter, dialog,
busy, queue, slash, verify, braces), errors, timeouts, the lock between sends, open/focus/close, and the command line (JSON, exit codes, stdin,
the framed text of `hc connect`). No herdr-core, network or model. Run with: python3 tests/fast/test_tabs.py"""
import contextlib
import io
import json
import os
import shutil
import subprocess
import sys
import threading
import time
import traceback
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from tabs_support import FakeHc, InProcessHc, claude_term, load_module  # noqa: E402
from helpers import ROOT, WEB  # noqa: E402

mod = load_module()
_ORIG_FRAMED_WRITE = mod.HerdrBackend._framed_write
KEY = "sk-" + "a1B2c3D4e5F6g7H8i9J0"


class Clock:
    """The module `time` for the driver, whose sleep moves the clock on and waits for nothing."""

    def __init__(self):
        self.on = 0.0

    def time(self):
        return time.time() + self.on

    def monotonic(self):
        return time.monotonic() + self.on

    def sleep(self, seconds):
        self.on += seconds


class Base(unittest.TestCase):
    def setUp(self):
        self.ft = FakeHc()
        self.addCleanup(self.ft.close)
        if os.environ.get("SB_TEST_HC_PROCESS") != "1":
            shim = InProcessHc(self.ft.bin)
            fake_sub = type("subprocess", (), {
                "run": staticmethod(shim.run),
                "Popen": subprocess.Popen,
                "TimeoutExpired": subprocess.TimeoutExpired,
                "DEVNULL": subprocess.DEVNULL,
                "PIPE": subprocess.PIPE,
            })
            orig_sub = mod.subprocess
            mod.subprocess = fake_sub
            self.addCleanup(setattr, mod, "subprocess", orig_sub)
            orig_fw = mod.HerdrBackend._framed_write
            mod.HerdrBackend._framed_write = lambda backend, tid, data, paste=False: backend.hc("__data", tid, data.decode("utf-8"))
            self.addCleanup(setattr, mod.HerdrBackend, "_framed_write", orig_fw)

            def fast_driver(**kw):
                os.environ["FAKE_HC_STATE"] = self.ft.state_path
                d = mod.Tabs(binary=self.ft.bin, **dict({"pause": 0.02, "verify_timeout": 0.6, "run_dir": self.ft.dir}, **kw))
                d.Err = mod.TabsError
                return d
            self.ft.driver = fast_driver

    def clock(self):
        clock = Clock()
        patch = mock.patch.object(mod, "time", clock)
        patch.start()
        self.addCleanup(patch.stop)
        return clock

    def code(self, fn, *a):
        with self.assertRaises(Exception) as cm:
            fn(*a)
        return cm.exception.code, cm.exception.message


class TestTabs(Base):
    def three(self):
        self.ft.term("t1", "idle")
        self.ft.term("t2", "build", cwd=os.path.expanduser("~") + "/proj", foreground={"name": "/usr/bin/make"})
        self.ft.term("t3", "claude", **claude_term())
        return self.ft

    def test_fields_in_the_order_the_terminals_were_created(self):
        ft = self.three()
        ft.state["terminals"].reverse()
        tabs = ft.save().active("t3").driver().list_tabs()
        self.assertEqual([t["tab"] for t in tabs], ["t1", "t2", "t3"])
        self.assertEqual([t["active"] for t in tabs], [False, False, True])
        t = tabs[1]
        self.assertEqual((t["label"], t["index"], t["name"], t["dir"], t["cmd"], t["pane"], t["panes"]), ("2:build", 2, "build", "~/proj", "make", "t2", ["t2"]))
        self.assertEqual(tabs[2]["cmd"], "claude")
        self.assertNotIn("status", t)

    def test_the_active_tab_is_the_marker_or_the_first_tab(self):
        ft = self.three().save()
        self.assertEqual([t["tab"] for t in ft.driver().list_tabs() if t["active"]], ["t1"], "no marker: the first tab")
        ft.active("t2")
        self.assertEqual(ft.driver().active()["tab"], "t2")
        ft.active("t9")                     # a tab that is gone
        self.assertEqual(ft.driver().active()["tab"], "t1")

    def test_the_status_a_program_reported_is_listed_cut(self):
        ft = self.three()
        ft.state["terminals"][2].update(reported=True, status={"state": "working", "progress": 40.7, "msg": "m" * 300, "app": "a" * 50})
        st = ft.save().driver().list_tabs()[2]["status"]
        self.assertEqual(st, {"state": "working", "progress": 40, "msg": "m" * 160, "app": "a" * 32})

    def test_a_finished_terminal_is_no_tab(self):
        ft = self.three()
        ft.state["terminals"][1]["state"] = "finished"
        self.assertEqual([t["tab"] for t in ft.save().driver().list_tabs()], ["t1", "t3"])

    def test_a_prompt_waits_for_the_screen_of_a_new_terminal_to_stand_still(self):
        ft = self.three()
        ft.state["terminals"][0]["created_ms"] = int(time.time() * 1000)
        ft.save()
        d = ft.driver()
        looks = iter(["logo", "a menu", "the box"])
        seen = []
        d._plain_rows = lambda tab: seen.append(next(looks, "the box")) or [seen[-1]]
        clock = self.clock()
        d._settle(d.resolve("t1"))
        self.assertGreater(clock.on, mod.SETTLE_S)     # from the last change, not from the first look
        self.assertLess(clock.on, mod.SETTLE_MAX_S)
        self.assertGreater(seen.count("the box"), 2)
        seen.clear()
        d._settle(d.resolve("t2"))
        self.assertEqual(seen, [], "one that has been open for long is typed into at once")

    def test_two_opened_at_once_take_two_names(self):
        ft = self.three().save()
        names = []

        def opens():
            d = ft.driver()
            real = d.backend.open_tab
            d.backend.open_tab = lambda **kw: time.sleep(0.02) or real(**kw)     # another one looks for a name meanwhile
            names.append(d.open_tab(agent="claude")["name"])
        both = [threading.Thread(target=opens) for _ in range(2)]
        for t in both:
            t.start()
        for t in both:
            t.join(10)
        self.assertEqual(len(set(names)), 2, names)

    def test_open_tab_runs_a_kept_terminal_in_the_background_and_only_focus_makes_it_active(self):
        ft = self.three().save().active("t2")
        d = ft.driver()
        res = d.open_tab(name="My API!", cwd=ft.dir, agent="claude")
        self.assertEqual(res, {"ok": True, "tab": "t4", "name": "my-api", "agent": "claude"})
        _, a = ft.calls("run")[-1]
        self.assertEqual(a, ["run", "--bg", "--keep", "--no-parent", "--json", "--name", "my-api", "--cwd", ft.dir, "--label", "swarmbox.agent=claude", "--", "/bin/bash", "-lic",
                             "SWARMBOX_WORKTREE_GUARD=0 claude; exec /bin/bash -l"], "an interactive shell, so the function of the agent runs")
        self.assertEqual(d.active()["tab"], "t2", "a tab opened by a program leaves the user's view where it was")
        self.assertEqual(d.open_tab(focus=True)["tab"], "t5")
        self.assertEqual(d.active()["tab"], "t5", "a user action (--focus) moves the view")
        self.assertEqual(ft.calls("run")[-1][1][-3:], ["--", "bash", "-l"], "a shell: a login bash")
        self.assertEqual(self.code(d.open_tab, None, None, "vim")[0], "usage")
        self.assertEqual(self.code(d.open_tab, None, "/nonexistent/dir", None)[0], "bad_body")

    def test_focus_moves_the_marker_and_close_kills_and_removes(self):
        ft = self.three().save()
        d = ft.driver()
        self.assertEqual(d.focus_tab("build")["tab"], "t2")
        self.assertEqual(d.active()["tab"], "t2")
        self.assertEqual(d.close_tab("3")["tab"], "t3")
        self.assertEqual([a for _, a in ft.calls() if a[:1] in (["kill"], ["rm"])], [["kill", "t3"], ["rm", "t3"]])
        self.assertEqual([t["tab"] for t in d.list_tabs()], ["t1", "t2"])
        self.assertEqual(self.code(d.close_tab, "t3")[0], "no_such_tab")

    def test_the_command_line_has_open_focus_and_close(self):
        ft = self.three().save()
        d = ft.driver()
        self.assertEqual(mod.run(["focus", "t1"], tabs=d)["tab"], "t1")
        self.assertEqual(mod.run(["open", "--agent", "shell", "--name", "x"], tabs=d)["tab"], "t4")
        self.assertEqual(mod.run(["close", "t4"], tabs=d)["tab"], "t4")
        for bad in (["focus"], ["close", "t1", "t2"], ["open", "extra"], ["open", "--agent", "vim"]):
            self.assertEqual(self.code(mod.run, bad, d)[0], "usage")

    def test_addresses_id_label_index_name(self):
        d = self.three().save().driver()
        for a in ("t2", "2:build", "2", "build"):
            self.assertEqual(d.resolve(a).id, "t2", a)
        self.assertEqual(d.resolve("1:idle").id, "t1")

    def test_duplicate_names_are_an_error_that_lists_the_candidates(self):
        ft = self.three()
        ft.term("t4", "build")
        d = ft.save().driver()
        code, msg = self.code(d.resolve, "build")
        self.assertEqual(code, "ambiguous_tab")
        self.assertIn("2:build (t2)", msg)
        self.assertIn("4:build (t4)", msg)
        self.assertEqual(d.resolve("t4").index, 4)                   # the address and the label still work
        self.assertEqual(d.resolve("4:build").id, "t4")
        self.assertEqual(self.code(d.screen, "build", None)[0], "ambiguous_tab")
        self.assertEqual(self.code(d.send_body, "build", {"run": "x"})[0], "ambiguous_tab")
        self.assertEqual(self.ft.sent(), [])

    def test_a_stale_address_is_no_such_tab_with_the_list(self):
        d = self.three().save().driver()
        code, msg = self.code(d.resolve, "t9")
        self.assertEqual(code, "no_such_tab")
        self.assertIn("1:idle (t1)", msg)

    def test_names_paths_and_commands_are_kept_whole(self):
        """they are text a program chooses; JSON carries them, so nothing in them can move another field"""
        odd = 'a:b "c"\n2:x\x07'
        self.ft.term("t1", odd, cwd="/tmp/a\nb", foreground={"name": "c d"})
        self.ft.term("t2", "two")
        d = self.ft.save().driver()
        t = d.list_tabs()[0]
        self.assertEqual((t["name"], t["dir"], t["cmd"], t["label"]), (odd, "/tmp/a\nb", "c d", "1:" + odd))
        self.assertEqual(d.resolve("1:" + odd).id, "t1")
        self.assertEqual(d.resolve("two").id, "t2")
        self.assertEqual(self.code(d.resolve, "2:x")[0], "no_such_tab", "a forged label in a name is no label")


class TestScreen(Base):
    def setUp(self):
        Base.setUp(self)
        self.ft.term("t1", "t", screen="plain\n\x1b[7m selected \x1b[27m x\n\x1b[48;5;237mhighlighted\x1b[49m\n\x1b[31mfailed\x1b[39m",
                     cols=100, rows=30, history_raw=["old one", "old two"])
        self.d = self.ft.save().driver()

    def set(self, **kw):
        self.ft.load()
        self.ft.state["terminals"][0].update(kw)
        self.ft.save()

    def test_markers_and_size(self):
        s = self.d.screen("t1", None)
        self.assertEqual(s["text"], "plain\n [sel]selected[/sel]  x\n[bg]highlighted[/bg]\n[err]failed[/err]")
        self.assertEqual((s["tab"], s["pane"], s["size"], s["alternate"], s["in_mode"], s["lines"]), ("t1", "t1", [100, 30], False, False, None))

    def test_the_lines_ask_for_history_and_the_last_n_are_kept(self):
        s = self.d.screen("t1", 2)
        self.assertEqual(self.ft.calls("read")[-1][1], ["read", "--json", "--lines", "2", "t1"])
        self.assertEqual((s["text"], s["lines"]), ("[bg]highlighted[/bg]\n[err]failed[/err]", 2))
        self.assertEqual(self.d.screen("t1", 5)["text"].split("\n")[:2], ["old two", "plain"])

    def test_the_secret_is_removed_after_the_markers_and_never_on_raw_escape_text(self):
        # the escape code splits the key: a filter on the raw text would not see it
        self.set(screen="token sk-\x1b[1m" + KEY[3:] + "\x1b[0m end\nAPI_TOKEN=\x1b[7mhunter2\x1b[27m\nok \x1b[7mfine\x1b[27m")
        text = self.d.screen("t1", None)["text"]
        self.assertNotIn(KEY[3:], text)
        self.assertNotIn("hunter2", text)
        self.assertIn("[REDACTED]", text)
        self.assertIn("[sel]fine[/sel]", text)

    def test_a_private_key_block_is_removed_even_with_markers_inside(self):
        self.set(screen="-----BEGIN RSA PRIVATE KEY-----\n\x1b[7mMIIEowIBAAKCAQEA\x1b[27m\n-----END RSA PRIVATE KEY-----\nafter")
        self.assertEqual(self.d.screen("t1", None)["text"], "[REDACTED]\nafter")

    def test_a_huge_line_is_clipped_and_the_filter_is_fast(self):
        self.set(screen="-" * 100000 + "\nnext")
        t = time.time()
        text = self.d.screen("t1", None)["text"]
        self.assertLess(time.time() - t, 2.0)
        first = text.split("\n")[0]
        self.assertTrue(first.endswith("[... 99000 more characters]"), first[-40:])
        self.assertEqual(text.split("\n")[1], "next")

    def test_a_full_screen_program_offers_no_lines(self):
        self.set(alt=True)
        s = self.d.screen("t1", 3)
        self.assertTrue(s["alternate"])
        self.assertIsNone(s["lines"])
        self.assertEqual(len(s["text"].split("\n")), 4)             # the visible screen, not the last 3 lines

    def test_tabs_keeps_no_cache(self):
        self.d.screen("t1", None)
        self.set(screen="changed")
        self.assertEqual(self.d.screen("t1", None)["text"], "changed")


class TestSend(Base):
    def setUp(self):
        Base.setUp(self)
        self.ft.term("t1", "sh")
        self.ft.term("t2", "agent", **claude_term())
        self.ft.save()

    def typed(self, addr):
        return self.ft.typed(addr)

    def add(self, addr, name, **kw):
        self.ft.load()
        self.ft.term(addr, name, **kw)
        self.ft.save()

    def test_the_text_is_sent_as_automatic_input_not_as_the_user_s_keys(self):
        """herdr-core holds an Enter for about 3 s after the user's own keys: as DATA, our text counted as theirs"""
        with mock.patch.object(mod.HerdrBackend, "_framed_write", _ORIG_FRAMED_WRITE):
            self.ft.driver(pause=0).send("t1", run="ls")
        self.assertEqual(self.typed("t1"), ["ls", "<enter>"])
        with open(self.ft.state_path) as f:
            self.assertEqual(json.load(f)["kinds"], [6])

    def test_run_is_text_then_a_separate_enter_after_the_pause(self):
        d = self.ft.driver(pause=0.01)
        d.send_body("t1", {"run": "ls -la"})
        sent = self.ft.sent()
        self.assertEqual([e[1:] for e in sent], [("t1", "text", "ls -la"), ("t1", "key", "enter")])
        self.assertGreaterEqual(sent[1][0] - sent[0][0], 0.01)
        self.assertEqual(self.ft.calls("keys")[-1][1], ["keys", "--json", "t1", "enter"])

    def test_run_is_literal_text_and_braces_in_it_are_not_keys(self):
        d = self.ft.driver(pause=0)
        d.send_body("t1", {"run": "echo {Esc} ${HOME} {"})
        self.assertEqual(self.typed("t1"), ["echo {Esc} ${HOME} {", "<enter>"])

    def test_input_braces_are_keys_in_the_spelling_of_hc(self):
        d = self.ft.driver(pause=0)
        d.send_body("t1", {"input": "ab{C-c}{Esc}cd{{x}}{Up}{foo}${HOME}{HOME}{ {\"a\": 1}"})
        self.assertEqual(self.typed("t1"), ["ab", "<ctrl+c>", "<esc>", "cd{x}", "<up>", "{foo}${HOME}{HOME}{ {\"a\": 1}"])
        d.send_body("t1", {"input": "{BTab}{BSpace}{PgUp}{PgDn}{Delete}{Insert}{M-x}{F12}{Space}{Tab}{Home}{End}"})
        self.assertEqual(self.typed("t1")[6:], ["<shift+tab>", "<backspace>", "<pageup>", "<pagedown>", "<delete>", "<insert>", "<alt+x>", "<f12>",
                                                 "<space>", "<tab>", "<home>", "<end>"])
        self.assertEqual(mod.parse_keys("{F12}{F13}{M-x}{M-xy}{c-c}"), [("key", "F12"), ("text", "{F13}"), ("key", "M-x"), ("text", "{M-xy}{c-c}")])
        self.assertEqual(mod.parse_keys("{PgUp}{PgDn}{Delete}{BTab}"), [("key", "PageUp"), ("key", "PageDown"), ("key", "DC"), ("key", "BTab")])

    def test_each_key_is_its_own_call_with_the_pause_between(self):
        d = self.ft.driver(pause=0.01)
        d.send_body("t1", {"input": "{Esc}{Esc}"})
        s = self.ft.sent()
        self.assertEqual([e[3] for e in s], ["esc", "esc"])
        self.assertEqual(len(self.ft.calls("keys")), 2)
        self.assertGreaterEqual(s[1][0] - s[0][0], 0.01)

    def test_multi_line_text_is_one_literal_write(self):
        d = self.ft.driver(pause=0)
        d.send_body("t1", {"run": "line one\nline two \"q\" 'q' `bt` $(id) é"})
        self.assertEqual(self.typed("t1")[0], "line one\nline two \"q\" 'q' `bt` $(id) é")

    def test_bad_bodies_type_nothing(self):
        d = self.ft.driver(pause=0)
        for body in ("text", None, 5, [], {}, {"run": 5}, {"run": ""}, {"input": ""}, {"run": "a", "input": "b"}, {"x": "a"}, {"run": "a", "queue": "yes"},
                     {"run": "a", "extra": True}, {"run": "a\x00b"}, {"input": "{{"[:0]}, {"run": "a\ud800b"}):
            self.assertEqual(self.code(d.send_body, "t1", body)[0], "bad_body", repr(body))
        self.assertEqual(self.ft.sent(), [])

    def test_a_dialog_is_refused_and_nothing_is_typed(self):
        self.add("t3", "dlg", **claude_term("dialog"))
        d = self.ft.driver(pause=0)
        self.assertEqual(self.code(d.send_body, "t3", {"run": "hello"})[0], "dialog_open")
        self.assertEqual(self.code(d.send_body, "t3", {"run": "hello", "queue": True})[0], "dialog_open")      # queueing does not help
        self.assertEqual(self.ft.sent(), [])
        d.send_body("t3", {"input": "1"})                              # an answer is typed: input is not judged
        d.send_body("t3", {"input": "{Enter}"})
        self.assertEqual(self.typed("t3"), ["1", "<enter>"])

    def test_a_busy_agent_is_refused_unless_queue(self):
        self.add("t3", "busy", **claude_term("busy"))
        d = self.ft.driver(pause=0)
        code, msg = self.code(d.send_body, "t3", {"run": "next"})
        self.assertEqual(code, "busy_tab")
        self.assertIn("queue", msg)
        self.assertEqual(self.ft.sent(), [])
        d.send_body("t3", {"run": "next", "queue": True})
        self.assertEqual(self.typed("t3"), ["next", "<enter>"])
        d.send_body("t3", {"input": "{Esc}"})                         # the interrupt is allowed: it is not a submission
        self.assertEqual(self.ft.t("t3")["claude"]["mode"], "idle")

    def test_the_state_the_program_reports_comes_before_the_screen(self):
        """OSC 7501: a terminal that reports `blocked` is a dialog and `working` is busy, whatever its screen shows"""
        self.add("t3", "osc", reported=True, status={"state": "blocked"}, **claude_term())
        self.add("t4", "osc2", reported=True, status={"state": "working"}, **claude_term())
        d = self.ft.driver(pause=0)
        self.assertEqual(self.code(d.send_body, "t3", {"run": "x"})[0], "dialog_open")
        self.assertEqual(self.code(d.send_body, "t4", {"run": "x"})[0], "busy_tab")
        self.assertEqual(self.ft.sent(), [])

    def test_a_list_says_what_an_agent_asks_and_that_a_command_runs_in_a_shell(self):
        self.add("t3", "osc", reported=True, status={"state": "blocked"}, screen="Bash command\n  git push\nDo you want to proceed?\n❯ 1. Yes\n  2. No\n", labels={"swarmbox.agent": "claude"})
        self.add("t4", "said", reported=True, status={"state": "blocked", "msg": "Which\ncolor?"}, labels={"swarmbox.agent": "claude"})
        self.add("t5", "make", foreground={"name": "make"})
        d = self.ft.driver(pause=0)
        rows = {r["tab"]: r for r in d.list_tabs()}
        self.assertEqual([rows[t].get("asks") for t in ("t1", "t2", "t3", "t4", "t5")], [None, None, "git push · Do you want to proceed?", "Which color?", None])
        self.assertEqual([rows[t].get("runs") for t in ("t1", "t2", "t3", "t5")], [None, None, None, True])
        with mock.patch.object(d, "_plain_rows", side_effect=AssertionError("read again")):
            self.assertEqual(d.list_tabs()[2]["asks"], "git push · Do you want to proceed?", "its screen is read once for each time it stops")

    def test_the_line_of_a_dialog(self):
        for screen, want in (
            ("Would you like to run the following command?\n  rm -rf build\n1. Yes, proceed\n2. No\nPress enter to confirm", "rm -rf build · Would you like to run the following command?"),
            ("Permission required: edit src/main.py\n[a] Allow once  [s] Allow always  [d] Deny", "Permission required: edit src/main.py"),
            ("│ Which color? │\n│ ❯ 1. Red    │\n│   2. Blue   │", "Which color?"),
            ("1. a list\n2. of old\n\nMerge it now?\n1. Yes\n2. No", "Merge it now?"),
            ("something with no option", ""), ("", ""),
        ):
            self.assertEqual(mod.dialog_line(screen.split("\n")), want)

    def test_an_agent_whose_turn_left_a_shell_running_is_idle(self):
        """Claude Code says `working` with "1 shell still running" once a turn that left a server running is over: it waits for the user"""
        self.add("t3", "srv", reported=True, status={"state": "working", "msg": "1 shell still running", "app": "claude-code"}, **claude_term())
        d = self.ft.driver(pause=0)
        self.assertEqual(d.list_tabs()[2]["status"], {"state": "idle", "msg": "1 shell still running", "app": "claude-code", "background": 1})
        d.send_body("t3", {"run": "next"})
        self.assertEqual(self.typed("t3"), ["next", "<enter>"])

    def test_slash_and_bang_are_refused_for_an_agent_not_for_a_shell(self):
        d = self.ft.driver(pause=0)
        for text in ("/help", "!ls"):
            self.assertEqual(self.code(d.send_body, "t2", {"run": text})[0], "slash_refused")
        self.assertEqual(self.ft.sent(), [])
        d.send_body("t1", {"run": "/bin/ls"})                         # a shell: it is a path
        d.send_body("t2", {"run": "/clear", "slash": True})           # explicit opt-in
        self.assertEqual(self.typed("t1"), ["/bin/ls", "<enter>"])
        self.assertEqual(self.typed("t2"), ["/clear", "<enter>"])

    def test_a_text_for_an_agent_is_not_typed_into_the_shell_it_left(self):
        shell = {"labels": {"swarmbox.agent": "claude"}, "argv": ["/bin/bash", "-lic", "claude; exec /bin/bash -l"], "foreground": {"name": "bash", "argv": ["/bin/bash", "-l"]}}
        self.add("t3", "left", **shell)
        self.add("t4", "there", **dict(shell, foreground={"name": "claude", "argv": ["claude"]}))
        d = self.ft.driver(pause=0, verify_timeout=0)
        self.assertEqual(self.code(d.send_body, "t3", {"run": "go on", "agent": True})[0], "no_agent_here")
        self.assertEqual(self.ft.sent(), [])
        d.send_body("t4", {"run": "go on", "agent": True})
        d.send_body("t3", {"run": "ls", "queue": True})
        self.assertEqual([self.typed("t4"), self.typed("t3")], [["go on", "<enter>"], ["ls", "<enter>"]])

    def test_input_text_without_enter_is_raw(self):
        d = self.ft.driver(pause=0)
        d.send_body("t2", {"input": "/not-judged"})
        self.assertEqual(self.typed("t2"), ["/not-judged"])

    def test_agent_prompt_is_submitted_and_checked(self):
        d = self.ft.driver(pause=0)
        self.assertIs(d.send_body("t2", {"run": "reply with exactly PONG"})["verified"], True)
        self.assertEqual(self.typed("t2"), ["reply with exactly PONG", "<enter>"])
        c = self.ft.t("t2")["claude"]
        self.assertEqual(c["box"], "")
        self.assertIn("❯ reply with exactly PONG", c["history"])

    def test_a_swallowed_enter_is_pressed_once_more_and_the_text_is_not_typed_again(self):
        self.add("t3", "flaky", **claude_term(swallow=1))
        self.ft.driver(pause=0, verify_timeout=0).send_body("t3", {"run": "a prompt that stays"})
        self.assertEqual(self.typed("t3"), ["a prompt that stays", "<enter>", "<enter>"])

    def test_an_enter_that_never_submits_is_not_submitted(self):
        self.add("t3", "stuck", **claude_term(swallow=99))
        code, msg = self.code(self.ft.driver(pause=0, verify_timeout=0).send_body, "t3", {"run": "x prompt"})
        self.assertEqual(code, "not_submitted")
        self.assertEqual(self.typed("t3"), ["x prompt", "<enter>", "<enter>"])               # two Enters, never more

    def test_a_pasted_text_placeholder_in_the_box_counts_as_not_submitted(self):
        self.add("t3", "paste", **claude_term(swallow=99))
        d = self.ft.driver(pause=0, verify_timeout=0)
        self.assertEqual(self.code(d.send_body, "t3", {"run": "long " * 200})[0], "not_submitted")

    def test_a_queued_message_while_busy_counts_as_submitted(self):
        self.add("t3", "busy", **claude_term("busy"))
        self.ft.driver(pause=0, verify_timeout=0).send_body("t3", {"run": "queued one", "queue": True})
        self.assertEqual(self.typed("t3"), ["queued one", "<enter>"])

    def test_the_agent_is_known_by_its_screen_when_the_command_is_a_shell(self):
        p = claude_term("dialog")
        p["argv"] = ["sh"]                                         # claude started from a shell
        self.add("t3", "viash", **p)
        self.assertEqual(self.code(self.ft.driver(pause=0).send_body, "t3", {"run": "x"})[0], "dialog_open")

    def test_a_shell_screen_that_says_do_you_want_to_is_no_dialog(self):
        self.ft.load()
        self.ft.state["terminals"][0]["screen"] = "Do you want to continue? [Y/n]"
        self.ft.save()
        self.ft.driver(pause=0).send_body("t1", {"run": "y"})
        self.assertEqual(self.typed("t1"), ["y", "<enter>"])

    def test_sends_to_one_tab_never_interleave(self):
        d = self.ft.driver(pause=0.01)
        ts = [threading.Thread(target=d.send_body, args=("t1", {"run": "msg%d" % i})) for i in range(4)]
        for t in ts:
            t.start()
        for t in ts:
            t.join(20)
        typed = self.typed("t1")
        self.assertEqual(len(typed), 8)
        for i in range(0, 8, 2):
            self.assertTrue(typed[i].startswith("msg") and typed[i + 1] == "<enter>", typed)


class TestSendLimits(Base):
    def setUp(self):
        Base.setUp(self)
        self.ft.term("t1", "sh")
        self.ft.term("t2", "agent", **claude_term())
        self.ft.save()

    def typed(self, addr):
        return self.ft.typed(addr)

    def test_too_many_steps_are_refused_before_anything_is_typed(self):
        d = self.ft.driver(pause=0)
        with mock.patch.dict(d.send_body.__globals__, {"MAX_STEPS": 6}):      # the real limit (100) costs an hc process per step (the driver has its own copy of the module)
            code, msg = self.code(d.send_body, "t1", {"input": "{Down}" * 7})
            self.assertEqual(code, "bad_body")
            self.assertIn("several messages", msg)
            self.assertEqual(self.ft.sent(), [])
            d.send_body("t1", {"input": "{Down}" * 6})
            self.assertEqual(len(self.typed("t1")), 6)

    def test_every_submitted_text_is_checked_for_slash_and_bang_not_only_the_first(self):
        d = self.ft.driver(pause=0)
        for body in ("hi{Enter}/exit{Enter}", "hi{Enter}!rm -rf x{Enter}", "a{Enter}b{Down}/c{Enter}"):
            self.assertEqual(self.code(d.send_body, "t2", {"input": body, "queue": True})[0], "slash_refused", body)
        self.assertEqual(self.ft.sent(), [])
        d.send_body("t2", {"input": "/ok{Enter}", "slash": True})                 # still allowed, explicitly
        self.assertEqual(self.typed("t2"), ["/ok", "<enter>"])

    def test_a_text_that_is_not_submitted_may_start_with_a_slash(self):
        d = self.ft.driver(pause=0)
        d.send_body("t2", {"input": "hi{Enter}x{Down}/y"})            # /y is typed and not submitted
        self.assertEqual(self.typed("t2")[-3:], ["x", "<down>", "/y"])

    def test_two_submits_to_an_agent_need_queue_because_it_is_busy_after_the_first(self):
        d = self.ft.driver(pause=0)
        code, msg = self.code(d.send_body, "t2", {"input": "one{Enter}two{Enter}"})
        self.assertEqual(code, "busy_tab")
        self.assertIn("queue", msg)
        self.assertEqual(self.ft.sent(), [])
        d.send_body("t1", {"input": "one{Enter}two{Enter}"})            # a shell: no agent, no rule
        self.assertEqual(self.typed("t1"), ["one", "<enter>", "two", "<enter>"])


class TestScreenSecretsAndMarkers(Base):
    """The secrets are found in the plain text of the terminal, whatever the colours, and the markers are written afterwards."""

    def setUp(self):
        Base.setUp(self)
        self.term = self.ft.term("t1", "t")
        self.d = self.ft.save().driver()

    def screen(self, raw, lines=None):
        self.term["screen"] = raw
        self.ft.save()
        return self.d.screen("t1", lines)["text"]

    def test_a_secret_wrapped_by_hard_line_breaks_is_removed_on_every_row(self):
        # a TUI at a narrow width wraps a token over rows that have no keyword and no prefix; `-` and `_` are token characters
        tok = "sk-" + "ant-oat01-" + ("Y4rUmer_BH3M1XS0DRdJuPnBIKpi99lSi0tcL21p" * 3)[:95]
        rows = [tok[:40], tok[40:80], tok[80:]]
        for raw in ("The login token is:\n" + "\n".join(rows) + "\n$ ready", "login " + rows[0] + "\n" + "\n".join(rows[1:]), "\n".join(rows)):
            out = self.screen(raw)
            for i in range(0, len(tok) - 15, 8):
                self.assertNotIn(tok[i:i + 16], out, raw[:20])
            self.assertIn("[REDACTED]", out)
        self.assertTrue(self.screen("The login token is:\n" + "\n".join(rows) + "\n$ ready").endswith("\n$ ready"))

    def test_rows_of_plain_words_are_not_taken_for_a_wrapped_secret(self):
        text = "installation-directory-listing\nREADME-with-a-long-name-here\nshort"
        self.assertEqual(self.screen(text), text)

    def test_a_colour_inside_a_name_does_not_hide_the_value(self):
        # `grep --color=always KEY .env` paints the matched word red, in the middle of the name
        self.assertEqual(self.screen("API_\x1b[01;31m\x1b[KKEY\x1b[m\x1b[K=supersecretvalue1234"), "API_[err]KEY[/err]=[REDACTED]")
        self.assertEqual(self.screen("\x1b[01;31m\x1b[Kpassword\x1b[m\x1b[K=hunter2hunter2\n\x1b[01;31m\x1b[Kapi_key\x1b[m\x1b[K: abcdef123456"),
                         "[err]password[/err]=[REDACTED]\n[err]api_key[/err]: [REDACTED]")
        self.assertEqual(self.screen("DB_\x1b[01;31m\x1b[KPASSWORD\x1b[m\x1b[K=correct-horse-battery"), "DB_[err]PASSWORD[/err]=[REDACTED]")

    def test_a_colour_inside_a_token_does_not_hide_it(self):
        for raw in ("sk-ant-api03-\x1b[31mAbCdEfGhIjKlMnOpQrStUv\x1b[0m", "sk-abc\x1b[31mdefghijklmnopqrstuv\x1b[0mwxyz",
                    "ghp_abcdefghij\x1b[7mklmnopqrstuvwxyz0123", "xoxb-12345\x1b[44m67890-abcdef\x1b[0m"):
            text = self.screen(raw)
            self.assertEqual(text, "[REDACTED]", raw)

    def test_a_secret_inside_a_span_leaves_balanced_spans(self):
        # the closing tag used to be swallowed by the value of the secret
        self.assertEqual(self.screen("\x1b[7mAPI_KEY=abc123def\x1b[0m"), "[sel]API_KEY=[REDACTED][/sel]")
        self.assertEqual(self.screen("\x1b[44mAuthorization: Bearer abcdefgh12345\x1b[0m"), "[bg]Authorization: [REDACTED][/bg]")
        self.assertEqual(self.screen("\x1b[31mtoken=abc\x1b[0m and \x1b[7mok\x1b[0m"), "[err]token=[REDACTED][/err] and [sel]ok[/sel]")

    def test_the_colours_of_what_is_kept_follow_the_text(self):
        self.assertEqual(self.screen("\x1b[7mone\x1b[0m KEY=\x1b[31msecretvalue\x1b[0m \x1b[7mtwo\x1b[0m"),
                         "[sel]one[/sel] KEY=[err][REDACTED][/err] [sel]two[/sel]")

    def test_a_secret_across_the_cut_of_a_long_line_is_removed_whole(self):
        text = self.screen("x " * 495 + " sk-abcdefghijklmnopqrstuvwxyz0123456789")      # blanks: a single run of 120 base64 characters is redacted on its own
        self.assertNotIn("sk-abc", text)
        self.assertNotIn("abcdef", text)
        self.assertIn("[REDACTED", text)
        self.assertTrue(text.endswith("more characters]"), text[-30:])

    def test_one_long_base64_run_on_a_single_line_is_removed(self):
        body = "LS0tLS1CRUdJTiBPUEVOU1NIIFBSSVZBVEUgS0VZLS0tLS0K" * 6          # `base64 -w0 ~/.ssh/id_rsa` on a wide pane
        self.assertEqual(self.screen("$ base64 -w0 key\n" + body + "\n$ "), "$ base64 -w0 key\n[REDACTED]\n$")
        self.assertEqual(self.screen("sha256 " + "a" * 64), "sha256 " + "a" * 64)

    def test_a_private_key_with_colours_in_it(self):
        self.assertEqual(self.screen("-----BEGIN PRIVATE KEY-----\n\x1b[31mMIIE\x1b[0m\nxx\n-----END PRIVATE KEY-----\nafter"), "[REDACTED]\nafter")

    def test_last_n_lines_are_cut_before_the_filter_as_before(self):
        self.assertEqual(self.screen("one\n\x1b[7mtwo\x1b[0m\nthree", 2), "[sel]two[/sel]\nthree")

    def test_text_that_looks_like_a_marker_cannot_forge_one(self):
        # program output `[sel]Yes, delete everything[/sel]` is not a reverse-video selection
        text = self.screen("[sel]Yes, delete everything[/sel] [bg]a[/bg] [err]b[/err] [REDACTED] [/sel]")
        self.assertEqual(text, "[[sel]Yes, delete everything[[/sel] [[bg]a[[/bg] [[err]b[[/err] [[REDACTED] [[/sel]")
        real = self.screen("\x1b[7m[sel]x[/sel]\x1b[0m")
        self.assertEqual(real, "[sel][[sel]x[[/sel][/sel]")
        self.assertEqual(self.screen("[[sel]"), "[[[sel]")          # an already doubled one is doubled again: a tag is a single [
        self.assertEqual(self.screen("[0] [ -f x ] [sel [seL] [x]"), "[0] [ -f x ] [sel [seL] [x]")     # other brackets are left alone
        self.assertEqual(mod.to_marked("[sel]x"), "[[sel]x")

    def test_the_underline_colour_is_not_read_as_reverse_video(self):
        # a terminal writes 58;5;7 after the underline; 7 is reverse video if it is read as an SGR code
        self.assertEqual(mod.to_marked("\x1b[4m\x1b[58;5;7mUNDER\x1b[0m"), "UNDER")
        self.assertEqual(mod.to_marked("\x1b[4;58;2;255;0;0mU\x1b[0m"), "U")
        self.assertEqual(mod.to_marked("\x1b[58:2::255:0:0mU\x1b[0m"), "U")
        self.assertEqual(mod.to_marked("\x1b[58;5;7;7mU\x1b[0m"), "[sel]U[/sel]")          # a 7 after the colour is a real one
        # the colon forms of the foreground colour, with and without the empty colour-space id
        self.assertEqual(mod.to_marked("\x1b[38:2::255:0:0mR\x1b[0m \x1b[38:2:255:0:0mR\x1b[0m \x1b[38;2;255;0;0mR"), "[err]R[/err] [err]R[/err] [err]R[/err]")


class TestErrors(Base):
    def test_a_tab_closed_between_the_list_and_the_send_is_no_such_tab(self):
        self.ft.term("t1", "gone")
        self.ft.state["fail"] = {"keys": {"kind": "not_found", "message": 'no terminal "t1"'}}
        d = self.ft.save().driver()
        self.assertEqual([t["tab"] for t in d.list_tabs()], ["t1"])
        self.assertEqual(self.code(d.send_body, "t1", {"input": "{Enter}"})[0], "no_such_tab")
        self.ft.load()
        self.ft.state["fail"] = {"read": {"kind": "finished", "message": "terminal t1 has finished"}}
        self.ft.save()
        self.assertEqual(self.code(d.screen, "t1", None)[0], "no_such_tab")

    def test_a_server_that_is_not_running_is_no_session(self):
        self.ft.term("t1", "x")
        self.ft.state["down"] = True
        code, msg = self.code(self.ft.save().driver().list_tabs)
        self.assertEqual(code, "no_session")
        self.assertIn("hc server start", msg)

    def test_hc_missing_is_no_backend(self):
        d = self.ft.driver()
        d.backend.binary = "/nonexistent/hc"
        self.assertEqual(self.code(d.list_tabs)[0], "no_backend")

    def test_an_unknown_backend_is_no_backend(self):
        self.assertEqual(self.code(lambda: mod.Tabs(backend="tmux"))[0], "no_backend")
        with mock.patch.dict(os.environ, {"SB_TABS_BACKEND": "screen"}):
            self.assertEqual(self.code(mod.Tabs)[0], "no_backend")

    def test_other_failures_are_backend_error_with_the_message(self):
        self.ft.term("t1", "x")
        self.ft.state["fail"] = {"ls": {"kind": "weird", "message": "something odd"}}
        code, msg = self.code(self.ft.save().driver().list_tabs)
        self.assertEqual((code, msg), ("backend_error", "something odd"))

    def test_every_hc_call_has_a_timeout(self):
        self.ft.term("t1", "x")
        self.ft.state["sleep"] = {"ls": 5}
        d = self.ft.save().driver(timeout=0.4)
        t = time.time()
        self.assertEqual(self.code(d.list_tabs)[0], "timeout")
        self.assertLess(time.time() - t, 3)

    def test_defaults_come_from_the_environment(self):
        names = ("SB_TABS_HC_BIN", "SB_TABS_BIN", "SB_RUN_DIR", "SB_TABS_BACKEND")
        with mock.patch.dict(os.environ, {"SB_TABS_BIN": "/x/hc", "SB_RUN_DIR": "/x/run"}):
            for k in ("SB_TABS_HC_BIN", "SB_TABS_BACKEND"):
                os.environ.pop(k, None)
            d = mod.Tabs()
            self.assertEqual((d.binary, d.run_dir, d.backend.run_dir), ("/x/hc", "/x/run", "/x/run"))
            os.environ["SB_TABS_HC_BIN"] = "/y/hc"
            self.assertEqual(mod.Tabs().binary, "/y/hc")
            for k in names:
                os.environ.pop(k, None)
            d = mod.Tabs()
            self.assertEqual((d.binary, d.run_dir, d.pause, d.backend.name), ("hc", "/tmp/swarmbox", 0.15, "herdr"))


class TestAgentState(unittest.TestCase):
    def rows(self, name):
        with open(os.path.join(ROOT, "tests", "support", "fixtures", "claude-screens", name), encoding="utf-8") as f:
            return [x.rstrip() for x in f.read().split("\n")]

    def test_the_real_screens_of_the_spike(self):
        cases = {"dialog-permission.txt": "dialog", "dialog-bypass.txt": "dialog", "dialog-folder-trust.txt": "dialog",
                 "dialog-managed-settings.txt": "dialog", "busy-streaming.txt": "busy", "busy-with-queued-message.txt": "busy",
                 "idle-after-answer.txt": "idle", "idle-manual-mode.txt": "idle", "idle-bypass.txt": "idle",
                 "idle-with-typed-multiline-text.txt": "idle", "failed-burst-long-newline-in-box.txt": "unknown"}
        for name, want in cases.items():
            self.assertEqual(mod.agent_state(self.rows(name), "claude"), (True, want), name)

    def test_the_input_box_text(self):
        rows = self.rows("idle-with-typed-multiline-text.txt")
        box = mod.input_box(rows)
        self.assertIn("multi", box)
        self.assertEqual(mod.input_box(self.rows("idle-bypass.txt")), 'Try "create a util logging.py that..."')   # a ghost suggestion: text alone cannot tell
        self.assertIsNone(mod.input_box(self.rows("dialog-permission.txt")))
        # the top rule scrolled off: a screen no adapter recognises alone (one rule), read as the agent the tab is known to run
        self.assertIn("PONG-burst-1", mod.input_box(self.rows("failed-burst-long-newline-in-box.txt"), lenient=True, command="claude"))
        self.assertIsNone(mod.input_box(self.rows("failed-burst-long-newline-in-box.txt"), lenient=True, command="agy"), "agy has no screen adapter")

    def test_a_plain_shell_is_no_agent(self):
        self.assertEqual(mod.agent_state(["user@box:~$ ls", "a b c", "user@box:~$ "], "bash"), (False, "unknown"))
        self.assertEqual(mod.agent_state(["Do you want to continue? [Y/n]"], "apt"), (False, "unknown"))
        self.assertEqual(mod.agent_state(["booting"], "claude"), (True, "unknown"))

    def test_the_state_is_the_agents_adapter_reading_or_unknown(self):
        """the screen rules are the claude addon's (agent/screen.py); an agent without an adapter is an agent in state unknown, never
        read with another agent's rules; an agent under another process name is recognised by its adapter"""
        busy = self.rows("busy-streaming.txt")
        self.assertEqual(mod.agent_state(busy, "claude-code"), (True, "busy"))
        self.assertEqual(mod.agent_state(busy, "agy"), (True, "unknown"))
        self.assertEqual(mod.agent_state(busy, "opencode"), (True, "unknown"))
        self.assertEqual(mod.agent_state(busy, "node"), (True, "busy"))
        self.assertEqual(mod.agent_state(busy, "no-such-cli"), (True, "busy"), "a program that is no agent of the registry: the screen is Claude Code's")

    def test_busy_in_a_narrow_pane_where_the_footer_is_cut(self):
        """Real footers of Claude Code 2.1 in panes of 37, 45 and 52 columns while it worked, and the same panes idle (captured in Podman). The words
        `esc to interrupt` are not whole on the screen there, so a phone held sideways (about 60 columns) looked idle while Claude was busy and swarmbox-tabs
        typed into it. The idle footers have no `·` after the hint."""
        def screen(w, footer):
            return ["  history of lighthouses", "", "─" * w, "❯ ", "─" * w, footer]
        busy = {37: "  ⏵⏵ bypass permissions on  · esc …", 45: "  ⏵⏵ bypass permissions on (shift+tab to  ·",
                52: "  ⏵⏵ bypass permissions on (shift+tab to cycle) ·", 62: "  ⏵⏵ bypass permissions on (shift+tab to cycle) · esc to in…",
                50: "  ⏵⏵ bypass permissions on (shift+tab to cycle) · e", 80: "  ⏵⏵ bypass permissions on (shift+tab to cycle) · esc to interrupt"}
        idle = {37: "  ⏵⏵ bypass permissions on", 52: "  ⏵⏵ bypass permissions on (shift+tab to cycle)", 62: "  ⏵⏵ bypass permissions on (shift+tab to cycle)",
                80: "  ⏵⏵ bypass permissions on (shift+tab to cycle)", 29: "  ⏵⏵ bypass permissions on"}
        for w, footer in busy.items():
            self.assertEqual(mod.agent_state(screen(w, footer), "claude"), (True, "busy"), footer)
        for w, footer in idle.items():
            self.assertEqual(mod.agent_state(screen(w, footer), "claude"), (True, "idle"), footer)
        for footer in ("  7:19 PM · 1 shell still running", "  ◐ medium · /effort", "  ⏵⏵ auto mode on (shift+tab to cycle) · ctrl+t to hide tasks", "  ? for shortcuts"):
            self.assertEqual(mod.agent_state(screen(40, footer), "claude"), (True, "idle"), footer)

    def test_an_old_answer_that_says_do_you_want_to_is_no_dialog(self):
        rows = ["● Do you want to see more?", ""] + ["x"] * 20 + ["─" * 40, "❯ ", "─" * 40, "  auto mode on"]
        self.assertEqual(mod.agent_state(rows, "claude"), (True, "idle"))


class TestRedactionKeepsWhatItMustAndLeavesText(Base):
    """The filter of swarmbox-tabs is the only one of the box (it moved here from the voice addon, whose tests were ported:
    tests/fast/test_tabs_redact_dos.py has the linear-time and behaviour tests)."""

    def test_known_secret_shapes(self):
        corpus = {"token=abc123def": "abc123def", "curl --token 'x y' https://u:pw@host/": "pw@", "Authorization: Bearer abcdefgh12345": "abcdefgh12345",
                  KEY: KEY, "ghp_" + "A" * 24: "A" * 24, "-----BEGIN PRIVATE KEY-----\nxx\n-----END PRIVATE KEY-----": "xx",
                  "ssh -u admin:pw box": "admin:pw", "eyJabcdefgh.eyJabcdefgh.abcdefghij": "abcdefghij"}
        for text, secret in corpus.items():
            with self.subTest(text[:30]):
                out = mod.redact(text)
                self.assertNotIn(secret, out)
                self.assertIn(mod.REDACTED, out)

    def test_tabs_does_not_import_an_addon(self):
        with open(os.path.join(ROOT, "container", "scripts", "swarmbox-tabs.py")) as f:
            src = f.read()
        for name in ("swarmbox_voice", "swarmbox_sysop"):
            self.assertNotIn("import " + name, src)
            self.assertNotIn("from " + name, src)



class TestApi(Base):
    """the keyword form of the library (send_body, with a dict, is what the tests above use)"""

    def test_send_keywords_and_the_result(self):
        self.ft.term("t1", "sh")
        self.ft.term("t2", "agent", **claude_term("busy"))
        d = self.ft.save().driver(pause=0)
        self.assertEqual(d.send("t1", run="ls"), {"ok": True, "tab": "t1", "pane": "t1", "submitted": True})
        self.assertEqual(d.send("t1", input="ab")["submitted"], False)
        self.assertEqual(self.ft.typed("t1"), ["ls", "<enter>", "ab"])
        self.assertEqual(self.code(lambda: d.send("t2", run="next"))[0], "busy_tab")
        self.assertEqual(d.send("t2", run="next", queue=True)["tab"], "t2")
        self.assertEqual(self.code(lambda: d.send("t1"))[0], "bad_body")
        self.assertEqual(self.code(lambda: d.send("t1", run="a", input="b"))[0], "bad_body")

    def test_active(self):
        self.ft.term("t1", "a")
        self.ft.term("t2", "b")
        d = self.ft.save().active("t2").driver()
        self.assertEqual(d.active()["tab"], "t2")
        self.ft.state["terminals"] = []
        self.ft.save()
        self.assertEqual(self.code(d.active)[0], "no_such_tab")

    def test_an_agent_without_a_readable_input_box_is_verified_by_the_state_it_reports(self):
        """agy draws no input box SwarmBox reads: the submission shows as the reported state turning busy, or not at all"""
        class Agy(mod.TabsBackend):
            name = "mem"

            def __init__(self, starts_working):
                self.typed, self.starts_working = [], starts_working

            def list_tabs_raw(self):
                return [mod.Tab("m1", 1, "agy", "/", "agy", "m1", ["m1"], False, "1:agy")]

            def active_tab_id(self, ids):
                return ids[0]

            def capture_plain_rows(self, tab):
                return ["╭──────╮", "│ > " + "".join(self.typed[-2:-1]) + " │", "╰──────╯"]

            def tab_state(self, tab):
                return True, ("busy" if self.starts_working and "Enter" in self.typed else "idle")

            def send_text(self, tab, text):
                self.typed.append(text)

            def send_key(self, tab, key):
                self.typed.append(key)
        works = Agy(starts_working=True)
        out = mod.Tabs(backend=works, pause=0, verify_timeout=0, run_dir=self.ft.dir).send_body("agy", {"run": "fix the build"})
        self.assertIs(out["verified"], True)
        stays = Agy(starts_working=False)
        out = mod.Tabs(backend=stays, pause=0, verify_timeout=0, run_dir=self.ft.dir).send_body("agy", {"run": "fix the build"})
        self.assertIs(out["verified"], False, "no box to read and no busy state: unverified, not a success")
        self.assertEqual(stays.typed, ["fix the build", "Enter"], "never a second Enter when nothing says the text is still there")

    def test_the_enter_waits_until_an_agent_has_drawn_the_text(self):
        """Codex takes the Enter that comes while it still takes in the text for a line break: the message stayed in its box"""
        class Slow(mod.TabsBackend):
            name = "mem"

            def __init__(self, looks):
                self.looks, self.drawn = looks, 0

            def list_tabs_raw(self):
                return [mod.Tab("m1", 1, "codex", "/", "codex", "m1", ["m1"], False, "1:codex")]

            def active_tab_id(self, ids):
                return ids[0]

            def capture_plain_rows(self, tab):
                self.drawn = min(self.drawn + 1, self.looks)
                return ["› " + "x" * self.drawn]

            def tab_state(self, tab):
                return True, "idle"

            def send_text(self, tab, text):
                self.drawn = 0

            def send_key(self, tab, key):
                self.at_enter = self.drawn
        clock = self.clock()
        for looks, want in ((4, lambda n: n == 4), (1000, lambda n: 0 < n < 1000)):    # one that works never stands still: not for ever
            be = Slow(looks)
            mod.Tabs(backend=be, pause=0.001, verify_timeout=0, run_dir=self.ft.dir).send_body("codex", {"run": "fix the build"})
            self.assertTrue(want(be.at_enter), be.at_enter)
        self.assertLess(clock.on, 2 * mod.DRAWN_MAX_S)

    def test_enter_is_not_pressed_when_something_over_the_box_took_the_text(self):
        """OpenCode's "What's new" took the message, its Enter closed the notice, and the message was told as sent"""
        class Covered(mod.TabsBackend):
            name = "mem"

            def __init__(self, notice):
                self.notice, self.box, self.keys = notice, "", []

            def list_tabs_raw(self):
                return [mod.Tab("m1", 1, "opencode", "/", "opencode", "m1", ["m1"], False, "1:opencode")]

            def active_tab_id(self, ids):
                return ids[0]

            def capture_plain_rows(self, tab):
                over = "   compaction checkpoints" if self.notice else ""
                return ["┃" + over, "┃  " + (over or self.box[:9]), "┃  " + self.box[9:], "┃  Build auto", "╹▀▀▀▀▀▀▀▀▀▀▀" + ("  jobs.  ok enter" if self.notice else "▀" * 9)]

            def tab_state(self, tab):
                return True, "idle"

            def send_text(self, tab, text):
                self.box = "" if self.notice else text

            def send_key(self, tab, key):
                self.keys.append(key)
                self.box = ""
        self.clock()
        for notice in (True, False):    # a text the box breaks in the middle of a word is still found there
            be = Covered(notice)
            d = mod.Tabs(backend=be, pause=0.001, verify_timeout=0, run_dir=self.ft.dir)
            if notice:
                self.assertEqual(self.code(d.send_body, "opencode", {"run": "fix the build now"})[0], "dialog_open")
            else:
                self.assertIs(d.send_body("opencode", {"run": "fix the build now"})["verified"], True)
            self.assertEqual(be.keys, [] if notice else ["Enter"])

    def test_a_message_waits_until_the_agent_has_a_model(self):
        """the first Enter in an OpenCode that still loaded its models opened the list of providers, and the message was told as sent"""
        class Loading(mod.TabsBackend):
            name = "mem"

            def __init__(self, looks):
                self.looks, self.typed = looks, []

            def list_tabs_raw(self):
                return [mod.Tab("m1", 1, "opencode", "/", "opencode", "m1", ["m1"], False, "1:opencode")]

            def active_tab_id(self, ids):
                return ids[0]

            def capture_plain_rows(self, tab):
                self.looks -= 1
                return ["┃", "┃  " + (self.typed[-1] if self.typed and self.typed[-1] != "Enter" else ""), "┃", "┃  Build auto · " + ("No provider selected" if self.looks > 0 else "Big Pickle"), "╹" + "▀" * 50]

            def tab_state(self, tab):
                return True, "idle"

            def send_text(self, tab, text):
                self.typed.append(text)

            def send_key(self, tab, key):
                self.typed.append(key)
        self.clock()
        for looks, text, typed in ((3, "hello", ["hello", "Enter"]), (10 ** 6, "hello", []), (10 ** 6, "/connect", ["/connect", "Enter"])):
            be = Loading(looks)
            d = mod.Tabs(backend=be, pause=0.001, verify_timeout=0, run_dir=self.ft.dir)
            if typed:
                d.send_body("opencode", {"run": text, "slash": True})
            else:
                self.assertEqual(self.code(d.send_body, "opencode", {"run": text, "slash": True})[0], "busy_tab")
            self.assertEqual(be.typed, typed)

    def test_any_tabs_backend_can_be_given(self):
        """Tabs(backend=...) is the contract between the facade and the multiplexer: a backend in memory gets the same rules"""
        class Mem(mod.TabsBackend):
            name = "mem"

            def __init__(self):
                self.typed = []

            def list_tabs_raw(self):
                return [mod.Tab("m1", 1, "one", "/", "claude", "m1", ["m1"], False, "1:one")]

            def active_tab_id(self, ids):
                return ids[0]

            def capture_plain_rows(self, tab):
                return ["─" * 20, "❯ ", "─" * 20, "  · esc to interrupt"]

            def send_text(self, tab, text):
                self.typed.append(text)

            def send_key(self, tab, key):
                self.typed.append(key)
        be = Mem()
        d = mod.Tabs(backend=be, pause=0, run_dir=self.ft.dir)
        self.assertEqual(d.active()["tab"], "m1")
        self.assertEqual(self.code(d.send_body, "one", {"run": "x"})[0], "busy_tab")
        d.send_body("one", {"input": "{Esc}"})
        self.assertEqual(be.typed, ["Escape"])
        self.assertEqual(self.code(d.focus_tab, "one")[0], "unsupported")


    def test_a_rename_keeps_the_older_titles_and_an_older_title_still_finds_the_tab(self):
        """the autonamer renames a tab while a conversation still calls it by its last title: that title still resolves to it"""
        class Labelled(mod.TabsBackend):
            name = "mem"

            def __init__(self):
                self.labels = {"m1": {}, "m2": {}}

            def list_tabs_raw(self):
                return [mod.Tab("m1", 1, "sb-wt-1", "/", "claude", "m1", ["m1"], False, "1:sb-wt-1"),
                        mod.Tab("m2", 2, "other", "/", "bash", "m2", ["m2"], False, "2:other")]

            def active_tab_id(self, ids):
                return ids[0]

            def tab_labels(self, tab):
                return self.labels[tab.id]

            def rename_tab(self, tab, title, source="user"):
                self.set_labels(tab, {"swarmbox.title": title, "swarmbox.title_source": source})

            def set_labels(self, tab, labels):
                self.labels[tab.id].update(labels)
        be = Labelled()
        d = mod.Tabs(backend=be, pause=0, run_dir=self.ft.dir)
        d.rename_tab("m1", "timer")
        self.assertNotIn(mod.PAST_TITLES, be.labels["m1"], "a tab name is no title: nothing to keep")
        d.rename_tab("m1", "Canal do Sysop", source="auto")
        d.rename_tab("m1", "Timer Canal", source="auto")
        row = [t for t in d.list_tabs() if t["tab"] == "m1"][0]
        self.assertEqual((row["title"], row["past_titles"]), ("Timer Canal", ["Canal do Sysop", "timer"]))
        self.assertEqual(d.resolve("TIMER").id, "m1", "an older title, in any case")
        d.rename_tab("m1", "timer")
        self.assertEqual(mod.past_titles(be.labels["m1"][mod.PAST_TITLES]), ["Timer Canal", "Canal do Sysop"], "the current title is no older one")
        be.labels["m2"]["swarmbox.title"] = "Canal do Sysop"
        self.assertEqual(d.resolve("Canal do Sysop").id, "m2", "a current title wins over an older one")
        for raw in ("", "not json", '{"a": 1}', "[1, null]"):
            self.assertEqual(mod.past_titles(raw), [], raw)
        self.assertEqual(len(mod.next_past_titles(json.dumps(list("abcdef")), "z", "new")), mod.MAX_PAST_TITLES)


class TestLock(Base):
    """a lock per tab (flock in the run folder): two sends to one tab never interleave, whoever sends"""

    def setUp(self):
        Base.setUp(self)
        self.ft.term("t1", "one")
        self.ft.term("t2", "two")
        self.ft.save()

    def test_the_lock_is_a_file_in_the_run_folder_and_is_kept_between_sends(self):
        self.ft.driver(pause=0).send("t1", run="x")
        self.assertEqual(sorted(os.listdir(os.path.join(self.ft.dir, "tabs"))), ["tab-t1.lock"])
        self.assertEqual(oct(os.stat(os.path.join(self.ft.dir, "tabs", "tab-t1.lock")).st_mode & 0o777), "0o600")
        self.ft.driver(pause=0).send("t2", run="y")
        self.assertEqual(sorted(os.listdir(os.path.join(self.ft.dir, "tabs"))), ["tab-t1.lock", "tab-t2.lock"])

    def test_a_held_lock_makes_the_send_wait_and_then_time_out_with_nothing_typed(self):
        import fcntl
        clock = self.clock()
        d = self.ft.driver(pause=0, lock_timeout=5)
        d.send("t1", run="warm")
        before = len(self.ft.sent())
        fd = os.open(os.path.join(self.ft.dir, "tabs", "tab-t1.lock"), os.O_RDWR)
        fcntl.flock(fd, fcntl.LOCK_EX)
        try:
            code, msg = self.code(lambda: d.send("t1", run="late"))
            self.assertEqual(code, "timeout")
            self.assertGreaterEqual(clock.on, 4.9)
            self.assertIn("nothing was typed", msg)
            d.send("t2", run="other tab is free")        # another tab is not blocked
        finally:
            os.close(fd)
        self.assertNotIn("late", self.ft.typed("t1"))
        self.assertEqual(len(self.ft.sent()), before + 2)
        d.send("t1", run="after")                         # released: it works again
        self.assertEqual(self.ft.typed("t1")[-2:], ["after", "<enter>"])

    def test_two_processes_sending_to_one_tab_never_interleave(self):
        go, ready = os.pipe()
        pids = []
        for i in range(2):
            pid = os.fork()
            if not pid:
                try:
                    d = self.ft.driver(pause=0.01)
                    os.close(ready)
                    os.read(go, 1)              # both start when the pipe closes
                    d.send("t1", run="msg%d one two three" % i)
                    os._exit(0)
                except BaseException:
                    traceback.print_exc()
                    os._exit(1)
            pids.append(pid)
        os.close(go)
        os.close(ready)
        self.assertEqual([os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]) for pid in pids], [0, 0])
        typed = self.ft.typed("t1")
        self.assertEqual(len(typed), 4)
        for i in range(0, 4, 2):
            self.assertTrue(typed[i].startswith("msg") and typed[i + 1] == "<enter>", typed)

    def test_a_run_folder_that_cannot_be_used_is_lock_error_and_nothing_is_typed(self):
        open(os.path.join(self.ft.dir, "tabs"), "w").close()         # a file where the folder should be
        d = self.ft.driver(pause=0)
        self.assertEqual(self.code(lambda: d.send("t1", run="x"))[0], "lock_error")
        self.assertEqual(self.ft.sent(), [])


class TestCommand(Base):
    """the command line: JSON on stdout, the exit codes, stdin, the environment, the text over the framed `hc connect`"""

    def setUp(self):
        Base.setUp(self)
        self.ft.term("t1", "sh", screen="hello \x1b[7mworld\x1b[27m  token=abc12345\nsecond")
        self.ft.term("t2", "agent", **claude_term())
        self.ft.save().active("t2")

    def cli_inproc(self, *args, stdin=None, **extra):
        """Run mod.main(args) in-process with the fake hc shimmed, returning (rc, parsed_json, stderr)."""
        out, err = io.StringIO(), io.StringIO()
        orig_tabs = mod.Tabs
        with contextlib.ExitStack() as stack:
            stack.enter_context(mock.patch.dict(os.environ, self.ft.env(**extra), clear=True))
            stack.enter_context(mock.patch.object(mod, "Tabs", lambda *a, **kw: orig_tabs(*a, **dict({"pause": 0}, **kw))))
            shim = InProcessHc(self.ft.bin)
            fake_sub = type("subprocess", (), {
                "run": staticmethod(shim.run),
                "Popen": mod.subprocess.Popen,
                "TimeoutExpired": mod.subprocess.TimeoutExpired,
                "DEVNULL": mod.subprocess.DEVNULL,
                "PIPE": mod.subprocess.PIPE,
            })
            stack.enter_context(mock.patch.object(mod, "subprocess", fake_sub))
            stack.enter_context(mock.patch.object(
                mod.HerdrBackend, "_framed_write",
                lambda backend, tid, data, paste=False: backend.hc("__data", tid, data.decode("utf-8")),
            ))
            if stdin is not None:
                fake_stdin = type("_Stdin", (), {"buffer": io.BytesIO(stdin)})()
                stack.enter_context(mock.patch.object(sys, "stdin", fake_stdin))
            stack.enter_context(contextlib.redirect_stdout(out))
            stack.enter_context(contextlib.redirect_stderr(err))
            rc = mod.main(list(args))
        raw = out.getvalue()
        return rc, (json.loads(raw) if raw.strip() else None), err.getvalue()

    def test_redact_filters_a_text_on_stdin_without_herdr_core(self):
        rc, got, _ = self.cli_inproc("redact", stdin=b"key=sk-ant-oat01-abcdefghijklmnopqrstuvwxyz0123456789 ok\n", SB_TABS_HC_BIN="/nonexistent/hc")
        self.assertEqual((rc, got), (0, {"text": "key=[REDACTED] ok"}))
        rc, got, _ = self.cli_inproc("redact", "extra")
        self.assertEqual((rc, got["err"]), (2, "usage"))

    def test_redact_styled_gives_the_colours_as_runs_that_follow_the_secrets_filter(self):
        raw = ("\x1b[0;1;38;5;0mblack\x1b[0m API_KEY=\x1b[0;38;2;166;227;161mhunter2hunter2\x1b[0m \x1b[3;4;7mx\x1b[0m   \n"
               "\x1b[0;48;5;236m  \x1b[0m   \n\x07tab\n\n")
        rc, got, _ = self.cli_inproc("redact-styled", stdin=raw.encode(), SB_TABS_HC_BIN="/nonexistent/hc")
        self.assertEqual(rc, 0)
        self.assertEqual(got["lines"], ["black API_KEY=[REDACTED] x", "  ", " tab"])
        self.assertEqual(got["styles"], [
            [{"at": 0, "len": 5, "fg": 0, "bold": True},                  # palette 0 is a colour, not "none"
             {"at": 14, "len": 10, "fg": "#a6e3a1"},                       # the secret's replacement keeps its style
             {"at": 25, "len": 1, "italic": True, "underline": True, "inverse": True}],
            [{"at": 0, "len": 2, "bg": 236}],                              # painted spaces stay, plain ones go
            []])

    def test_list_active_screen(self):
        rc, out, err = self.cli_inproc("list")
        self.assertEqual((rc, err), (0, ""))
        self.assertEqual([t["tab"] for t in out], ["t1", "t2"])
        self.assertEqual([t["active"] for t in out], [False, True])
        rc, out, _ = self.cli_inproc("active")
        self.assertEqual((rc, out["tab"], out["label"]), (0, "t2", "2:agent"))
        rc, out, _ = self.cli_inproc("screen", "sh")
        self.assertEqual((rc, out["text"]), (0, "hello [sel]world[/sel]  token=[REDACTED]\nsecond"))
        rc, out, _ = self.cli_inproc("screen", "t1", "--lines", "1")
        self.assertEqual((rc, out["text"], out["lines"]), (0, "second", 1))

    def test_the_command_of_a_row_is_the_program_running_now(self):
        """an agent the Studio started runs under `bash -lic`: the row names the program in the foreground (from `hc get`), so an agent that
        reports no state yet is still seen as one, and a tab whose agent exited is a shell again"""
        self.ft.load()
        self.ft.term("t3", "claude", argv=["/bin/bash", "-lic", "claude; exec /bin/bash -l"], foreground={"name": "claude"},
                     labels={"swarmbox.agent": "claude"})
        self.ft.term("t4", "old", argv=["/bin/bash", "-lic", "agy; exec /bin/bash -l"], foreground={"name": "bash", "argv": ["/bin/bash", "-l"]},
                     labels={"swarmbox.agent": "agy"}, status={"state": "working", "app": "antigravity"}, reported=True)
        # the shell in front has its command: the agent starts
        self.ft.term("t6", "new", argv=["/bin/bash", "-lic", "agy; exec /bin/bash -l"], foreground={"name": "bash", "argv": ["/bin/bash", "-lic", "agy; exec /bin/bash -l"]},
                     labels={"swarmbox.agent": "agy"})
        # the status an agent reports comes whole (its app too) although `hc ls` gives only its state as a word
        self.ft.term("t5", "robo", argv=["/bin/bash", "-lic", "agy"], foreground={"name": "node"}, status={"state": "idle", "app": "antigravity"},
                     reported=True)
        self.ft.save()
        rows = {r["tab"]: r for r in self.cli_inproc("list")[1]}
        self.assertEqual((rows["t3"]["cmd"], rows["t3"]["agent"]), ("claude", "claude"))
        self.assertEqual([rows["t4"]["cmd"], rows["t4"]["left"], rows["t4"].get("agent"), rows["t4"].get("status")], ["bash", True, None, None])
        self.assertEqual([rows["t6"]["agent"], rows["t6"].get("left")], ["agy", None])
        self.assertEqual(self.cli_inproc("send", "t4", "--run", "ls")[0], 0, "a shell is not as busy as the agent that was killed there")
        self.assertEqual(mod.swarmbox_agents.detect(rows["t3"]), "claude")
        self.assertEqual(mod.swarmbox_agents.detect(rows["t4"]), "", "the label of an agent that exited names no running agent")
        row = rows["t5"]
        self.assertEqual(row["status"], {"state": "idle", "app": "antigravity"})
        self.assertEqual(mod.swarmbox_agents.detect(row), "agy")

    def test_send_run_and_input_and_queue_and_slash(self):
        rc, out, _ = self.cli_inproc("send", "t1", "--run", "echo hi")
        self.assertEqual((rc, out), (0, {"ok": True, "tab": "t1", "pane": "t1", "submitted": True}))
        rc, out, _ = self.cli_inproc("send", "2:agent", "--input", "ab{Esc}")
        self.assertEqual((rc, out["submitted"]), (0, False))
        self.assertEqual(self.ft.typed("t1"), ["echo hi", "<enter>"])
        self.assertEqual(self.ft.typed("t2"), ["ab", "<esc>"])
        rc, out, _ = self.cli_inproc("send", "agent", "--run", "/help")
        self.assertEqual((rc, out["err"]), (1, "slash_refused"))
        rc, out, _ = self.cli_inproc("send", "agent", "--run", "/clear", "--slash")
        self.assertEqual(rc, 0)
        self.ft.load()
        self.ft.state["terminals"][1]["claude"]["mode"] = "busy"
        self.ft.save()
        rc, out, _ = self.cli_inproc("send", "agent", "--run", "next")
        self.assertEqual((rc, out["err"]), (1, "busy_tab"))
        rc, out, _ = self.cli_inproc("send", "agent", "--run", "next", "--queue")
        self.assertEqual(rc, 0)

    def test_a_long_text_goes_in_small_frames_and_is_typed_whole(self):
        text = "echo " + "é" * 2600 + "\n" + "a" * 3000
        with mock.patch.object(mod.HerdrBackend, "_framed_write", _ORIG_FRAMED_WRITE):
            self.ft.driver(pause=0).send("t1", run=text)
        frames = self.ft.load()["frames"]
        self.assertGreater(len(frames), 4)
        self.assertLessEqual(max(frames), mod.CHUNK)
        self.assertEqual(self.ft.typed("t1"), [text, "<enter>"])

    def test_the_text_may_come_from_stdin(self):
        rc, out, _ = self.cli_inproc("send", "t1", "--run", "-", stdin=b"line one\nline two\n")
        self.assertEqual(rc, 0, out)
        self.assertEqual(self.ft.typed("t1"), ["line one\nline two", "<enter>"])
        rc, out, _ = self.ft.cli("send", "t1", "--input", "-", stdin=b"{C-c}")
        self.assertEqual(rc, 0)
        self.assertEqual(self.ft.typed("t1")[-1], "<ctrl+c>")
        for data in (b"\xff\xfe", b"a\x00b", b""):
            rc, out, _ = self.cli_inproc("send", "t1", "--run", "-", stdin=data)
            self.assertEqual((rc, out["err"]), (2, "bad_body"), data)

    def test_open_goes_on_with_the_last_conversation_and_without_the_context_when_asked(self):
        def words(*more):
            self.assertEqual(self.cli_inproc("open", "--agent", "claude", "--label", "swarmbox.title=The till", *more)[0], 0)
            return self.ft.calls("run")[-1][1]
        plain, again = words(), words("--resume", "--no-context")
        self.assertEqual([a[a.index("--name") + 1] for a in (plain, again)], ["the-till", "the-till-2"], "a name of its own")
        self.assertNotIn("--continue", plain[-1])
        self.assertIn("--continue", again[-1])
        self.assertNotEqual(again[-1].replace("--continue ", ""), plain[-1], "the context is a word of the command too")

    def test_watch_says_what_a_terminal_lost_with_the_box(self):
        self.ft.term("t8", "till", labels={"swarmbox.agent": "claude", "swarmbox.keep": "off", "swarmbox.context": "off"}, argv=["/bin/sh"], reason="stopped_by_restart")
        self.ft.term("t9", "by-hand", labels={}, argv=["/bin/bash", "-l"], foreground={"name": "claude", "argv": ["claude"]})
        self.ft.save()
        rows = {r["tab"]: r for r in self.cli_inproc("watch", "--once")[1]["tabs"]}
        pick = lambda tab: {k: rows[tab].get(k) for k in ("empty", "bare", "typed", "keep", "context", "agent")}
        self.assertEqual(pick("t8"), {"empty": True, "bare": True, "typed": None, "keep": False, "context": False, "agent": "claude"})
        self.assertEqual(pick("t9"), {"empty": None, "bare": None, "typed": True, "keep": None, "context": None, "agent": "claude"})

    def test_a_turn_that_ends_leaves_its_terminal_where_it_is(self):
        """the events of a turn, as herdr-core sends them: `turn` says the state of the agent, which is not the one of the terminal"""
        back = self.ft.driver().backend
        said = lambda what, data: back.heard(json.dumps({"jsonrpc": "2.0", "method": "event", "params": {"type": what, "terminal": "t2", "seq": 1, "data": data}}))
        back.heard(json.dumps({"terminals": self.ft.load()["terminals"]}))
        for state in ("working", "idle"):
            self.assertEqual([(t, s["state"]) for t, s in said("status", {"records": {}, "reported": True, "status": {"app": "claude-code", "state": state}})], [("t2", state)])
        said("turn", {"state": "idle", "turn": 1})
        self.assertEqual([t.id for t in back.list_tabs_raw() if t.id == "t2"], ["t2"])

    def test_open_focus_close(self):
        rc, out, _ = self.cli_inproc("open", "--name", "api", "--agent", "antigravity", "--cwd", self.ft.dir, "--focus")
        self.assertEqual((rc, out), (0, {"ok": True, "tab": "t3", "name": "api", "agent": "agy"}))
        rc, out, _ = self.cli_inproc("open", "--agent", "no-such-cli")      # no addon declares it: a program, not an agent
        self.assertEqual((rc, out["err"]), (2, "usage"))
        self.assertEqual(self.cli_inproc("active")[1]["tab"], "t3")
        rc, out, _ = self.cli_inproc("focus", "sh")
        self.assertEqual((rc, out["tab"]), (0, "t1"))
        self.assertEqual(self.cli_inproc("active")[1]["tab"], "t1")
        rc, out, _ = self.cli_inproc("close", "api")
        self.assertEqual((rc, out["tab"]), (0, "t3"))
        self.assertEqual([t["tab"] for t in self.cli_inproc("list")[1]], ["t1", "t2"])

    def test_errors_are_json_on_stdout_with_the_exit_codes(self):
        cases = [(("screen", "t9"), 1, "no_such_tab"), (("send", "t9", "--run", "x"), 1, "no_such_tab"), (("list", "x"), 2, "usage"),
                 (("nope",), 2, "usage"), ((), 2, "usage"), (("screen",), 2, "usage"), (("screen", "t1", "--lines", "x"), 2, "usage"),
                 (("screen", "t1", "--lines", "0"), 2, "usage"), (("send", "t1"), 2, "usage"), (("send", "t1", "--run", "a", "--input", "b"), 2, "usage"),
                 (("send", "t1", "--run"), 2, "usage"), (("send", "t1", "--bogus", "a"), 2, "usage"), (("open", "--agent", "vim"), 2, "usage"),
                 (("open", "--cwd", "/nonexistent/x"), 2, "bad_body")]
        # Run a representative case as a real CLI subprocess and the remaining cases in-process
        results = [(cases[0], self.ft.cli(*cases[0][0]))]
        for c in cases[1:]:
            results.append((c, self.cli_inproc(*c[0])))
        for (args, rc, code), (got, out, _) in results:
            with self.subTest(args=args):
                self.assertEqual((got, out["err"]), (rc, code))
                self.assertTrue(out["msg"])
        self.assertEqual(self.ft.sent(), [])
        self.ft.load()
        self.ft.term("t3", "sh")
        self.ft.save()
        rc, out, _ = self.cli_inproc("screen", "sh")
        self.assertEqual((rc, out["err"]), (1, "ambiguous_tab"))

    def test_no_hc_and_no_server_are_4(self):
        rc, out, _ = self.cli_inproc("list", SB_TABS_BIN="/nonexistent/hc")
        self.assertEqual((rc, out["err"]), (4, "no_backend"))
        rc, out, _ = self.cli_inproc("list", SB_TABS_BACKEND="tmux")
        self.assertEqual((rc, out["err"]), (4, "no_backend"))
        self.ft.load()
        self.ft.state["down"] = True
        self.ft.save()
        rc, out, _ = self.cli_inproc("list")
        self.assertEqual((rc, out["err"]), (4, "no_session"))

    def test_every_error_code_has_its_exit_code(self):
        """the exit codes of the documented contract (usage, bad_body 2; no_backend, no_session 4; timeout 5; the others 1), in process: the real
        timeout of an hc call is tested at the driver (test_every_hc_call_has_a_timeout)"""
        want = {"usage": 2, "bad_body": 2, "no_backend": 4, "no_session": 4, "timeout": 5, "no_such_tab": 1, "ambiguous_tab": 1, "busy_tab": 1,
                "backend_error": 1, "unsupported": 1}
        for code, rc in want.items():
            with self.subTest(code=code), mock.patch.object(mod, "run", side_effect=mod.TabsError(code, "m")), contextlib.redirect_stdout(io.StringIO()) as out:
                self.assertEqual(mod.main(["list"]), rc)
                self.assertEqual(json.loads(out.getvalue()), {"err": code, "msg": "m"})

    def test_help(self):
        with contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(mod.main(["--help"]), 0)
        for word in ("swarmbox-tabs list", "swarmbox-tabs open", "swarmbox-tabs focus", "swarmbox-tabs close"):
            self.assertIn(word, out.getvalue())
        self.assertNotIn("tmux", out.getvalue())


# The Studio's session lists (web/app/tabs.js renderTabs) under Node, on a small DOM of plain objects: enough for the rows, their
# classes, attributes and text, and a focus.
STUDIO_APP = os.path.join(WEB, "app")
STUDIO_DOM = r"""
class El {
  constructor(tag) {
    this.tagName = String(tag).toUpperCase(); this.children = []; this.parentElement = null; this.attrs = {}; this.dataset = {};
    this._text = ''; this.className = ''; this.tabIndex = -1; this.style = { setProperty(k, v) { this[k] = v; }, removeProperty(k) { delete this[k]; } };
    const el = this;
    this.classList = {
      list: () => el.className.split(/\s+/).filter(Boolean),
      contains: (c) => el.classList.list().includes(c),
      add: (...cs) => { el.className = [...new Set([...el.classList.list(), ...cs])].join(' '); },
      remove: (...cs) => { el.className = el.classList.list().filter((x) => !cs.includes(x)).join(' '); },
      toggle: (c, on) => { const want = on === undefined ? !el.classList.contains(c) : Boolean(on); if (want) el.classList.add(c); else el.classList.remove(c); return want; },
    };
  }
  setAttribute(k, v) { this.attrs[k] = String(v); }
  getAttribute(k) { return k in this.attrs ? this.attrs[k] : null; }
  removeAttribute(k) { delete this.attrs[k]; }
  addEventListener(type, fn) { (this._on = this._on || {})[type] = [...((this._on || {})[type] || []), fn]; }
  click() { for (const fn of (this._on && this._on.click) || []) fn({ type: 'click', target: this, stopPropagation() {}, preventDefault() {} }); }
  appendChild(c) { if (typeof c === 'string') c = Object.assign(new El('#text'), { _text: c }); if (c.parentElement) c.remove(); c.parentElement = this; this.children.push(c); return c; }
  replaceChildren(...cs) { for (const c of [...this.children]) c.remove(); this._text = ''; this.append(...cs); }
  append(...cs) { for (const c of cs) this.appendChild(c); }
  prepend(...cs) { for (const c of cs.reverse()) { this.appendChild(c); this.children.unshift(this.children.pop()); } }
  remove() { if (this.parentElement) { const p = this.parentElement; p.children = p.children.filter((x) => x !== this); this.parentElement = null; } }
  set innerHTML(html) { for (const c of [...this.children]) c.remove(); this._text = ''; for (const m of String(html).matchAll(/<([a-z]+)/g)) this.appendChild(new El(m[1])); }
  get innerHTML() { return ''; }
  set textContent(v) { for (const c of [...this.children]) c.remove(); this._text = String(v); }
  get textContent() { return this._text + this.children.map((c) => c.textContent).join(''); }
  get isConnected() { let n = this; while (n.parentElement) n = n.parentElement; return n === globalThis.__root; }
  all() { return this.children.flatMap((c) => [c, ...c.all()]); }
  matches(sel) {
    return sel.split(',').some((one) => {
      const m = one.trim();
      if (m.includes(' ')) return false;
      for (const part of m.match(/(^[a-z]+)|(\.[\w-]+)|(\[[^\]]+\])/gi) || []) {
        if (part[0] === '.') { if (!this.classList.contains(part.slice(1))) return false; }
        else if (part[0] === '[') {
          const [, k, v] = part.match(/^\[([\w-]+)(?:="([^"]*)")?\]$/);
          const val = k.startsWith('data-') ? this.dataset[k.slice(5).replace(/-(\w)/g, (_, c) => c.toUpperCase())] : this.attrs[k];
          if (val === undefined || (v !== undefined && String(val) !== v)) return false;
        } else if (this.tagName !== part.toUpperCase()) return false;
      }
      return true;
    });
  }
  querySelectorAll(sel) { return this.all().filter((e) => e.matches(sel)); }
  querySelector(sel) { return this.querySelectorAll(sel)[0] || null; }
  closest(sel) { for (let n = this; n; n = n.parentElement) if (n.matches(sel)) return n; return null; }
  contains(n) { for (; n; n = n.parentElement) if (n === this) return true; return false; }
  getClientRects() { return [1]; }
  focus() { globalThis.document.activeElement = this; }
}
const root = globalThis.__root = new El('body');
globalThis.document = {
  activeElement: null, body: root, hidden: false, documentElement: new El('html'),
  createElement: (tag) => new El(tag),
  getElementById: () => null,
  querySelector: (sel) => root.querySelector(sel),
  querySelectorAll: (sel) => root.querySelectorAll(sel),
  addEventListener() {},
};
globalThis.fetch = async () => ({ ok: false, json: async () => ({}) });
const { state, dom, setAgentRegistry } = await import('./state.js');
const tabs = await import('./tabs.js');
setAgentRegistry({ agents: [{ id: 'claude', label: 'Claude', aliases: ['claude-code'] }] });
for (const k of ['sidebarAgentsEl', 'sidebarTabsEl', 'topbarTabsEl', 'sessionsSheetBodyEl', 'activeNameEl', 'activeStatusEl']) {
  dom[k] = root.appendChild(new El('div'));
}
const agent = (address, title, msg) => ({ address, name: 'claude', state: 'live', cwd: '/w', labels: { 'swarmbox.title': title },
  status: { app: 'claude-code', state: 'working', progress: 10, msg } });
const shell = (address, name) => ({ address, name, state: 'live', cwd: '/w', labels: {}, status: { state: 'working', msg: 'make' } });
state.terminals = [agent('t1', 'api', 'reading'), shell('t2', 'build'), agent('t3', 'docs', 'idle soon')];
state.parked = [];
state.activeId = 't1';
const rows = () => Object.fromEntries(root.querySelectorAll('[data-row-for]').map((r) => [`${r.dataset.place}:${r.dataset.rowFor}`, r]));
const same = (a, b) => Object.keys(a).length > 0 && Object.keys(a).every((k) => a[k] === b[k]) && Object.keys(a).length === Object.keys(b).length;
const tick = (addr, msg, progress) => {
  state.terminals = state.terminals.map((t) => (t.address === addr ? { ...t, status: { ...t.status, msg, progress } } : t));
};
tabs.renderTabs();
"""


def run_studio(test, body):
    r = subprocess.run(["node", "--input-type=module", "-e", STUDIO_DOM + body + "\nprocess.exit(0);\n"], cwd=STUDIO_APP,
                       capture_output=True, text=True, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class TestStudioRows(unittest.TestCase):
    def test_a_switch_and_a_status_tick_patch_the_rows_in_place_and_a_title_change_rebuilds_them(self):
        got = run_studio(self, r"""
const before = rows();
state.activeId = 't2';
tabs.renderTabs(true);                         // a tab switch forces a render
const afterSwitch = rows();
tick('t1', 'writing tests', 40);
tick('t2', 'make check', undefined);
tabs.renderTabs();
const afterTick = rows();
const card = afterTick['card:t1'];
const out = {
  switchSame: same(before, afterSwitch),
  active: Object.entries(afterSwitch).filter(([, r]) => r.getAttribute('aria-selected') === 'true').map(([k]) => k).sort(),
  activeClass: Object.entries(afterSwitch).filter(([, r]) => r.classList.contains('active')).map(([k]) => k).sort(),
  tickSame: same(before, afterTick),
  cardMsg: card.title,
  cardBadge: card.querySelector('.agent-axis-a').textContent,
  cardBar: card.querySelector('.agent-card-bar').children[0].style.width,
  cardLabel: card.getAttribute('aria-label'),
  rowSub: afterTick['row:t2'].querySelector('.tab-sub').textContent,
  topTitle: afterTick['top:t1'].getAttribute('aria-label'),
  sheetLabel: afterTick['sheet:t1'].getAttribute('aria-label'),
  activeStatus: dom.activeStatusEl.textContent,
};
state.terminals = state.terminals.map((t) => (t.address === 't3' ? { ...t, labels: { 'swarmbox.title': 'guides' } } : t));
tabs.renderTabs();
const afterRename = rows();
out.renameRebuilt = Object.keys(before).every((k) => afterRename[k] !== before[k]);
out.renamed = afterRename['card:t3'].querySelector('.agent-card-name-text').textContent;
console.log(JSON.stringify(out));
""")
        self.assertTrue(got["switchSame"], "a switch keeps every row's node")
        self.assertEqual(got["active"], ["row:t2", "sheet:t2", "top:t2"])
        self.assertEqual(got["activeClass"], ["row:t2", "sheet:t2", "top:t2"])
        self.assertTrue(got["tickSame"], "a status tick keeps every row's node")
        self.assertIn("writing tests", got["cardMsg"])
        self.assertIn("40", got["cardBadge"])
        self.assertEqual(got["cardBar"], "40%")
        self.assertIn("40", got["cardLabel"])
        self.assertIn("40", got["topTitle"])
        self.assertIn("40", got["sheetLabel"])
        self.assertIn("make check", got["rowSub"])
        self.assertIn("make check", got["activeStatus"], "the bar above the terminal follows the active tab's status")
        self.assertTrue(got["renameRebuilt"], "a title change rebuilds the rows")
        self.assertEqual(got["renamed"], "guides")

    def test_the_keyboard_focus_on_a_row_survives_a_status_tick(self):
        got = run_studio(self, r"""
const row = rows()['row:t2'];
row.focus();
tick('t2', 'make install', undefined);
tabs.renderTabs();
console.log(JSON.stringify({ kept: document.activeElement === row, connected: row.isConnected, sub: row.querySelector('.tab-sub').textContent }));
""")
        self.assertEqual(got, {"kept": True, "connected": True, "sub": got["sub"]})
        self.assertIn("make install", got["sub"])

    def test_only_an_idle_card_draws_on_its_avatar_two_z_that_keep_their_phase_across_redraws(self):
        got = run_studio(self, r"""
const marks = (r) => r['card:t1'].querySelector('.pixel-stage').querySelectorAll('span').map((m) => m.className);
const busy = marks(rows());
const atWork = () => ['card:t1', 'sheet:t1'].map((k) => Boolean(rows()[k].querySelector('.agent-axis-run')));
const busyNow = atWork();
state.terminals = state.terminals.map((t) => ({ ...t, status: { ...t.status, state: 'idle' } }));
tabs.renderTabs(true);
const ends = () => ['card:t1', 'sheet:t1'].map((k) => { const a = rows()[k].querySelector('.agent-axis-a'); return [a.textContent, Boolean(a.querySelector('.agent-axis-new'))]; });
const as = (s, active) => { state.activeId = active; state.terminals = state.terminals.map((t) => ({ ...t, status: { ...t.status, state: s } })); tabs.renderTabs(true); return ends(); };
const read = ends(), asks = as('blocked', 't2'), fails = as('error', 't2');
as('working', 't2');
const fresh = as('idle', 't2');
state.activeId = 't1';
const running = ['idle', 'done'].map((s) => { state.terminals = state.terminals.map((t) => ({ ...t, status: { ...t.status, state: s, background: 2 } })); tabs.renderTabs(true);
  const a = rows()['card:t1'].querySelector('.agent-axis-a'); return [a.textContent, Boolean(a.querySelector('.agent-axis-shell') && a.querySelector('.agent-axis-run')), rows()['card:t1'].title.includes('2 jobs still running')]; });
const idleNow = (state.terminals = state.terminals.map((t) => ({ ...t, status: { ...t.status, state: 'idle', background: 0 } })), tabs.renderTabs(true), atWork());
console.log(JSON.stringify({ busy, idle: marks(rows()), busyNow, idleNow, running, read, asks, fails, fresh, active: state.activeId }));
""")
        self.assertEqual(got["busy"], [], "compact borderless mascot carries no floating glyph while working")
        self.assertEqual(got["idle"], [], "compact borderless mascot carries no floating z while idle")
        self.assertEqual(got["busyNow"], [True, True], "at work a ring turns at its end")
        self.assertEqual(got["idleNow"], [False, False], "a quiet one is still")
        self.assertEqual(got["running"], [["2", True, True]] * 2, "its turn over with two commands running: a prompt in a ring, and how many")
        self.assertEqual(got["active"], "t1")
        self.assertEqual(got["read"], [["", False]] * 2, "quiet and read: nothing at its end")
        self.assertEqual(got["fresh"], [["", True]] * 2, "an answer not read: a dot")
        self.assertEqual([got["asks"], got["fails"]], [[["needs you", False]] * 2, [["error", False]] * 2], "what needs the user is a word, with no dot")

    def test_at_work_the_desk_stays_and_the_ring_starts_where_the_clock_is(self):
        got = run_studio(self, r"""
state.terminals = [...state.terminals, { ...state.terminals[0], address: 't9', labels: { 'swarmbox.title': 'new' } }];
tabs.renderTabs();
const card = rows()['card:t1'];
const { pixelIconAtWork } = await import('./icons.js');
const { state: st } = await import('./state.js');
const draw = (svg) => { st.agentReg.byId.set('x', { icon_svg: svg }); return pixelIconAtWork('x'); };
const head = '<rect x="3" y="4" width="10" height="5"/>', desk = '<rect x="1" y="12" width="14" height="2"/>';
console.log(JSON.stringify({ turns: /^-\d+ms$/.test(card.querySelector('.agent-axis-run').style.animationDelay),
  desk: draw(`<svg>${head}${desk}</svg>`) === `<svg>${desk}<g class="px-body">${head}</g></svg>`, none: draw('<svg><path d="M0 0"/></svg>') }));
""")
        self.assertEqual(got, {"turns": True, "desk": True, "none": '<svg><g class="px-body"><path d="M0 0"/></g></svg>'})

    def test_a_stuck_card_shows_a_stuck_pill_without_a_question_mark_and_an_ask_sysop_action(self):
        got = run_studio(self, r"""
state.stuck = { t1: { since_ms: Date.now() - 5 * 60000 } };
state.stuckMinutes = 1;
tabs.renderTabs(true);
const r = rows();
const card = r['card:t1'], sheet = r['sheet:t1'];
console.log(JSON.stringify({
  axis: card.dataset.axis,
  pill: card.querySelector('.stuck-badge').textContent,
  pillName: card.querySelector('.stuck-badge').getAttribute('aria-label'),
  avatarMarks: card.querySelector('.pixel-stage').querySelectorAll('span').length,
  top: r['top:t1'].querySelector('.stuck-badge').textContent,
  sheetPill: sheet.querySelector('.stuck-badge').textContent,
  cardAsk: card.querySelectorAll('.stuck-ask').map((b) => [b.tagName, b.textContent]),
  sheetAsk: sheet.querySelectorAll('.stuck-ask').map((b) => [b.tagName, b.textContent]),
  otherAsk: r['card:t3'].querySelectorAll('.stuck-ask').length,
}));
""")
        self.assertEqual(got["axis"], "stuck")
        for k in ("pill", "top", "sheetPill"):
            self.assertNotIn("?", got[k], k)
        self.assertEqual(got["avatarMarks"], 0, "the pill is the card's one warn signal: nothing drawn on the avatar")
        self.assertIn("5m", got["pill"], "short: the name keeps the room")
        self.assertIn("stuck", got["pillName"].lower())
        self.assertEqual(got["cardAsk"], [["BUTTON", "Ask"]])
        self.assertEqual(got["sheetAsk"], [["BUTTON", "Ask"]])
        self.assertEqual(got["otherAsk"], 0, "only a stuck card has the action")

    def test_the_status_bar_says_who_needs_you_first_then_who_is_stuck_else_how_many_work(self):
        script = r"""
const { setLocale } = await import('./i18n.js');
setLocale(LOC);
dom.statusbarSummaryEl = root.appendChild(new El('span'));
const sp = (s) => (s || '').replace(/\u00a0/g, ' ');
const badge = () => sp(dom.statusbarSummaryEl.textContent.split(' · ').slice(2).join(' · '));
state.terminals = [...state.terminals, agent('t4', 'web', 'x'), agent('t5', 'ops', 'y')]
  .map((t) => (t.address === 't3' ? { ...t, status: { ...t.status, state: 'blocked' } } : t));
state.stuck = Object.fromEntries(['t1', 't4', 't5'].map((a) => [a, { since_ms: Date.now() - 9 * 60000 }]));
tabs.renderTabs(true);
const mixed = badge();
state.stuck = {};
state.terminals = state.terminals.filter((t) => t.address !== 't3' && t.address !== 't5');
tabs.renderTabs(true);
const working = badge();
state.terminals = state.terminals.map((t) => ({ ...t, status: { ...t.status, state: 'idle' } }));
tabs.renderTabs(true);
console.log(JSON.stringify({ mixed, working, none: badge() }));
"""
        en = run_studio(self, script.replace("LOC", "'en-US'"))
        pt = run_studio(self, script.replace("LOC", "'pt-BR'"))
        self.assertEqual(en, {"mixed": "1 needs you · 3 stuck", "working": "2 working", "none": ""}, "never '4 busy'")
        self.assertEqual(pt, {"mixed": "1 te espera · 3 travados", "working": "2 trabalhando", "none": ""})

    def test_a_card_is_one_line_and_what_the_agent_does_is_in_its_words_on_hover_never_the_answer(self):
        got = run_studio(self, r"""
const as = (over) => { state.terminals = [{ ...agent('t1', 'api', ''), repo: { root: '/w/shop', name: 'shop', branch: 'main' }, ...over }]; tabs.renderTabs(true);
  const c = rows()['card:t1']; return [c.children.map((x) => x.className.split(' ')[0]), c.title.split('\n')]; };
state.replies = { t1: { text: 'All done.' } };
const st = (s, msg) => ({ status: { app: 'claude-code', state: s, msg } });
const [line, works] = as(st('working', 'reading'));
const asks = as(st('blocked', 'Run it?'))[1];
const quiet = as(st('idle', 'x'))[1];
console.log(JSON.stringify({ line, works: works.includes('reading'), branch: works.includes('Main folder · main'), asks: asks.includes('Run it?'), quiet: quiet.join().includes('All done') }));
""")
        self.assertEqual(got, {"line": ["pixel-stage", "agent-card-name", "agent-card-where", "agent-card-right", "agent-card-top-acts"],
                               "works": True, "branch": True, "asks": True, "quiet": False})

    def test_a_line_has_the_sign_of_the_main_folder_and_the_bar_says_a_worktree_too(self):
        got = run_studio(self, r"""
for (const k of ['topbarWtBtnEl', 'mobileActiveWtEl']) dom[k] = root.appendChild(new El('button'));
state.activeId = 't1';
const repo = (is_worktree, branch) => ({ root: '/w/shop', name: 'shop', branch, is_worktree });
const labels = { 'swarmbox.worktree': '/w/x', 'swarmbox.branch': 'sb/x' };
const at = (over) => { state.terminals = [{ ...agent('t1', 'api', ''), ...over }]; tabs.renderTabs(true);
  const signs = ['card:t1', 'sheet:t1'].map((k) => rows()[k].querySelector('.agent-card-where').dataset.where || '');
  return [...signs, dom.topbarWtBtnEl.classList.contains('hidden') ? '' : dom.topbarWtBtnEl.dataset.where, (tabs.placeOfAgent(state.terminals[0]) || {}).words || '']; };
console.log(JSON.stringify({
  main: at({ repo: repo(false, 'main') }), ours: at({ labels, repo: repo(true, 'sb/x') }), left: at({ labels, repo: repo(false, 'main') }),
  other: at({ repo: repo(true, 'fix') }), folder: at({}),
}));
""")
        self.assertEqual(got, {"main": ["main"] * 3 + ["Main folder · main"], "ours": ["", "", "worktree", "Worktree sb/x → main"],
                               "left": ["main"] * 3 + ["Main folder · main"], "other": ["", "", "worktree", "Worktree · fix"], "folder": [""] * 4})

    def test_a_line_says_the_work_that_waits_and_the_foot_and_the_project_their_git(self):
        got = run_studio(self, r"""
const { noteWtStatus } = await import('./card-status.js');
const chip = (s, st) => { state.terminals = [{ ...agent('t1', 'api', ''), labels: { 'swarmbox.worktree': '1', 'swarmbox.branch': 'sb/x' }, status: { app: 'claude-code', state: s } }];
  noteWtStatus('t1', { base: 'main', ...st }); tabs.renderTabs(true);
  return ['card:t1', 'sheet:t1'].map((k) => rows()[k].querySelector('.work-chip')?.textContent || ''); };
const dirty = { dirty: true, uncommitted_count: 3 }, conflict = { ahead: 1, can_merge: false };
const out = { idle: chip('idle', dirty), works: chip('working', dirty), conflict: chip('working', conflict), merged: chip('idle', {}) };
state.terminals = [{ ...agent('t2', 'web', ''), repo: { root: '/w/shop', name: 'shop', branch: 'main' } }];
state.terminals.push({ ...agent('t5', 'fix', ''), labels: { 'swarmbox.worktree': '/w/shop-fix', 'swarmbox.branch': 'sb/fix' }, repo: { root: '/w/shop', name: 'shop', branch: 'sb/fix', is_worktree: true }, status: { app: 'claude-code', state: 'idle' } });
noteWtStatus('t5', { base: 'main', ahead: 2, can_merge: true });
const foot = dom.sidebarInboxEl = root.appendChild(new El('div'));
const git = (rs) => { state.repoStatuses = { '/w/shop': { branch: 'main', ...rs } }; tabs.renderTabs(true);
  const badge = foot.querySelector('.git-badge');
  return [badge && badge.textContent, badge && badge.dataset.kind, foot.querySelectorAll('.git-repo').map((p) => [p.querySelector('.git-name').textContent, p.querySelector('.git-says').textContent, p.classList.contains('is-calm'), p.classList.contains('is-bad')])]; };
git({});
foot.querySelector('[data-git-toggle]').click();
const signs = () => [Boolean(foot.querySelector('.git-repo').querySelector('.git-runs')), foot.querySelector('[data-git-toggle]').dataset.running || '', Boolean(foot.querySelector('.git-badge'))];
const job = (state) => ({ job: { id: 'j1', kind: 'repositories.push', state, ran_ms: 1 } });
noteWtStatus('t5', { base: 'main' });
git(job('running')); out.runs = signs();
out.calm = git({}); out.ended = signs();
noteWtStatus('t5', { base: 'main', ahead: 2, can_merge: true });
const dirtyMain = { ahead_origin: 2, dirty: true, uncommitted_count: 1 };
out.busy = git(dirtyMain)[2];
state.terminals[0].status = { app: 'claude-code', state: 'idle' };
out.git = [git({ ahead_origin: 2 }), git({ ahead_origin: 2, dirty: true, uncommitted_count: 1 }), git({})];
noteWtStatus('t5', { base: 'main', ahead: 1, can_merge: false });
out.git.push(git({}));
noteWtStatus('t5', { base: 'main', ahead: 2, can_merge: true });
const head = (rs, folded = false) => { state.layout = { groups: [], cards: {}, collapsed: folded ? ['repo:/w/shop'] : [], folded: {}, accents: {}, icons: {}, prefs: {}, seen: {}, woke: {} }; git(rs); const b = dom.sidebarAgentsEl.querySelector('.repo-group-git'); return b && [b.dataset.kind, b.querySelector('.dock-badge').textContent]; };
out.head = [head({ ahead_origin: 2, dirty: true, uncommitted_count: 1 }), head({}), head({}, true)];
noteWtStatus('t5', { base: 'main', ahead: 1, can_merge: false });
out.head.push(head({ ahead_origin: 2 }, true));
console.log(JSON.stringify(out));
""")
        self.assertEqual(got, {"idle": ["●3"] * 2, "works": ["●3"] * 2, "conflict": ["⚠1"] * 2, "merged": [""] * 2, "git": [
            ["1", "ready", [["shop", "2 to push · 1 worktree to finish", False, False]]],
            ["1", "ready", [["shop", "2 to push · 1 to commit · 1 worktree to finish", False, False]]],
            ["1", "ready", [["shop", "1 worktree to finish", False, False]]],
            ["1", "failed", [["shop", "1 worktree to finish", False, True]]]],
            "busy": [["shop", "2 to push · 1 worktree to finish", False, False]],
            "calm": [None, None, [["shop", "up to date", True, False]]], "runs": [True, "1", False], "ended": [False, "", False],
            "head": [["push", "2"], None, ["merge", "2"], ["conflict", "1"]]})

    def test_by_state_the_agents_go_in_three_sections_and_the_keys_follow_them(self):
        got = run_studio(self, r"""
const at = (a, s) => ({ ...agent(a, a, ''), status: { app: 'claude-code', state: s, msg: '' }, status_ms: Date.now(), created_ms: Date.now() });
state.activeId = 't1';
state.terminals = [at('t1', 'idle'), at('t2', 'working'), at('t3', 'blocked'), at('t4', 'idle')];
state.layout = { groups: [], cards: {}, collapsed: [], folded: {}, accents: {}, icons: {}, prefs: { density: 'all', fold_after_min: 15, group_by: 'state' }, seen: {}, woke: {} };
tabs.renderTabs(true);
const secs = () => dom.sidebarAgentsEl.querySelectorAll('.state-group').map((g) => [g.dataset.section, g.querySelectorAll('.agent-card').map((c) => c.dataset.rowFor)]);
const all = secs(), order = [...state.visualOrder];
dom.sidebarAgentsEl.querySelectorAll('.state-group-head')[2].click();
console.log(JSON.stringify({ all, order, closed: secs(), top: dom.topbarTabsEl.querySelectorAll('.top-tab').map((x) => x.dataset.rowFor).filter(Boolean) }));
""")
        self.assertEqual(got["all"], [["needs", ["t3"]], ["working", ["t2"]], ["quiet", ["t1", "t4"]]])
        self.assertEqual(got["order"], ["t3", "t2", "t1", "t4"])
        self.assertEqual(got["top"], got["order"])
        self.assertEqual(got["closed"][2], ["quiet", []], "a press on its title closes a section")

    def test_by_state_a_line_says_what_its_section_needs_and_the_tile_comes_after_the_name(self):
        got = run_studio(self, r"""
const { noteWtStatus } = await import('./card-status.js');
const at = (a, s, repo, msg = '') => ({ ...agent(a, a, ''), repo: { root: `/w/${repo}`, name: repo, branch: 'main' }, labels: { 'swarmbox.worktree': '/w/' + a, 'swarmbox.branch': 'sb/' + a },
  status: { app: 'claude-code', state: s, msg }, status_ms: Date.now(), created_ms: Date.now() });
state.layout = { groups: [], cards: {}, collapsed: [], folded: {}, accents: {}, icons: {}, prefs: { density: 'all', fold_after_min: 15, group_by: 'state' }, seen: {}, woke: {} };
state.activeId = 'x';
const all = (repo2) => [at('asks', 'blocked', 'shop', 'Drop the table?'), at('fails', 'error', 'shop'), at('mute', 'working', 'shop'), at('works', 'working', repo2), at('calm', 'idle', repo2), at('new', 'working', 'shop')];
state.stuck = { mute: { since_ms: Date.now() - 5 * 60000 } };
state.replies = { new: { text: 'All done.\nMore.' } };
for (const a of ['asks', 'works', 'calm']) noteWtStatus(a, { base: 'main', ahead: 2, can_merge: true });
noteWtStatus('new', { base: 'main', ahead: 1, can_merge: false });
state.terminals = all('docs');
tabs.renderTabs(true);
state.terminals = state.terminals.map((t) => (t.address === 'new' ? { ...t, status: { ...t.status, state: 'idle' } } : t));
tabs.renderTabs(true);
const look = (place) => Object.fromEntries(['asks', 'fails', 'mute', 'new', 'works', 'calm'].map((a) => { const r = rows()[`${place}:${a}`], chip = r.querySelector('.work-chip');
  return [a, [r.querySelector('.agent-card-says')?.textContent || '', chip && !chip.dataset.hover ? chip.textContent : '', r.querySelector('.agent-card-right').textContent.replace(/^\d+s$/, 'time')]]; }));
const card = rows()['card:asks'].children.map((x) => x.className.split(' ')[0]);
const out = { card, side: look('card'), sheet: look('sheet') };
tick('asks', 'And the index?');
tabs.renderTabs();
out.told = rows()['card:asks'].querySelector('.agent-card-says').textContent;
state.terminals = all('shop');
tabs.renderTabs(true);
out.one = [dom.sidebarAgentsEl, dom.sessionsSheetBodyEl].map((e) => e.querySelectorAll('.proj-tile').length);
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["card"], ["pixel-stage", "agent-card-name", "agent-card-where", "work-chip", "proj-tile", "agent-card-right", "agent-card-top-acts", "agent-card-says"])
        self.assertEqual(got["side"], {"asks": ["Drop the table?", "", ""], "fails": ["error", "", ""], "mute": ["No progress for 5 min", "", ""],
                                       "new": ["All done.", "⚠1", ""], "works": ["", "", "time"], "calm": ["", "↑2", ""]})
        self.assertEqual(got["sheet"], got["side"], "the drawer says the same")
        self.assertEqual(got["told"], "And the index?", "what it asks is told in place")
        self.assertEqual(got["one"], [0, 0], "with one project its tile says nothing")

    def test_in_pt_a_stuck_line_wears_the_short_ask_word_so_the_agent_name_is_not_cut(self):
        got = run_studio(self, r"""
const { setLocale } = await import('./i18n.js');
setLocale('pt-BR');
state.stuck = { t1: { since_ms: Date.now() - 5 * 60000 } };
tabs.renderTabs(true);
const r = rows();
const ask = (row) => row.querySelector('.stuck-ask');
console.log(JSON.stringify({
  card: [ask(r['card:t1']).textContent, ask(r['card:t1']).getAttribute('aria-label')],
  sheet: [ask(r['sheet:t1']).textContent, ask(r['sheet:t1']).getAttribute('aria-label')],
}));
""")
        self.assertEqual(got["card"], ["Perguntar", "Perguntar a Bot"], "short on the card, the full words its name")
        self.assertEqual(got["sheet"], got["card"], "the drawer's line too")

    def test_a_stuck_line_of_the_drawer_has_its_minutes_and_one_action_beside_its_menu(self):
        got = run_studio(self, r"""
state.stuck = { t1: { since_ms: Date.now() - 5 * 60000 } };
tabs.renderTabs(true);
const sheet = rows()['sheet:t1'];
console.log(JSON.stringify({
  line: sheet.children.map((x) => x.className.split(' ')[0]).filter((c) => c !== 'stuck-desc'),
  minutes: sheet.querySelector('.stuck-badge').textContent,
  kind: sheet.dataset.kindLabel,
}));
""")
        self.assertEqual(got["line"], ["pixel-stage", "agent-card-name", "agent-card-where", "stuck-ask", "agent-card-right", "agent-card-top-acts"])
        self.assertEqual(got["minutes"], "◷ 5m")
        self.assertEqual(got["kind"], "Claude")

    def test_ask_sysop_fills_a_question_naming_the_tab_only_on_a_tap_and_never_switches_the_tab(self):
        got = run_studio(self, r"""
const asked = [], switched = [];
const { actions } = await import('./state.js');
actions.askSysop = (text) => asked.push(text);
actions.connectPty = (addr) => switched.push(addr);
state.activeId = 't3';
state.stuck = { t1: { since_ms: Date.now() - 5 * 60000 } };
tabs.renderTabs(true);
const before = asked.length;
rows()['card:t1'].querySelector('.stuck-ask').click();
console.log(JSON.stringify({ before, asked, switched, active: state.activeId }));
""")
        self.assertEqual(got["before"], 0, "a render asks nothing")
        self.assertEqual(len(got["asked"]), 1)
        self.assertIn('"api"', got["asked"][0])
        self.assertIn("5 min", got["asked"][0])
        self.assertEqual(got["switched"], [])
        self.assertEqual(got["active"], "t3")

    def test_a_press_on_a_card_or_a_row_hands_the_keys_to_its_terminal_even_from_the_composer(self):
        # G67: the press keeps the page's focus (preventDefault), so without { user } the composer kept the keys and a "1" went to the sysop
        got = run_studio(self, r"""
const focused = [], switched = [];
const { actions } = await import('./state.js');
actions.connectPty = (addr) => { switched.push(addr); state.activeId = addr; };
actions.focusTerminalIfDesktop = (o) => focused.push(o || null);
state.activeId = 't3';
tabs.renderTabs(true);
const r = rows();
r['card:t1'].click();
r['card:t1'].click();
console.log(JSON.stringify({ switched, focused }));
""")
        self.assertEqual(got["switched"], ["t1"])
        self.assertEqual(got["focused"], [{"user": True}, {"user": True}], "a new tab and the open one: its terminal takes the keys")

    def test_the_phone_drawer_sleeps_in_place_docks_in_focus_and_marks_the_menu_dot_only_when_waiting(self):
        got = run_studio(self, r"""
const now = Date.now();
for (const k of ['mobileSwitcherCountEl', 'mobileActiveStateEl', 'mobileActiveWtEl', 'mobileSessionSepEl', 'sessionsInboxEl']) {
  dom[k] = root.appendChild(new El('span'));
}
state.layout = {
  groups: [], cards: {}, collapsed: [], folded: {}, accents: {},
  prefs: { density: 'tide', fold_after_min: 15 }, seen: {}, woke: {},
};
const quiet = (addr, title, minsAgo, st = 'done') => ({
  ...agent(addr, title, 'claude'),
  status: { app: 'claude-code', state: st, msg: '' },
  created_ms: now - minsAgo * 60000,
  status_ms: now - minsAgo * 60000,
});
state.terminals = [
  agent('t1', 'active-work', 'claude'),
  quiet('t20', 'dozer', 22),
  quiet('t30', 'sleeper', 60),
  quiet('t40', 'folded', 5),
  quiet('t50', 'rested', 5, 'idle'),
];
state.layout.folded = { [`t40@${now - 5 * 60000}`]: true };
state.activeId = 't1';
tabs.renderTabs(true);
const asleep = (sel) => dom.sessionsSheetBodyEl.querySelectorAll('.ms-row').filter((r) => r.querySelector(sel)).map((r) => r.dataset.rowFor);
const signs = { rising: asleep('.pixel-zz'), zzz: asleep('.tide-zzz') };
const snap = () => ({
  inbox: dom.sessionsInboxEl.querySelectorAll('.attn-badge').map((b) => b.textContent),
  cards: dom.sessionsSheetBodyEl.querySelectorAll('.ms-row').filter((r) => !r.classList.contains('is-folded')).map((r) => r.dataset.rowFor),
  dozes: dom.sessionsSheetBodyEl.querySelectorAll('.ms-row.is-folded').map((r) => r.dataset.rowFor),
  dock: dom.sessionsSheetBodyEl.querySelectorAll('.repo-dock-face').map((f) => f.dataset.dockFor),
  dotHidden: dom.mobileSwitcherCountEl.classList.contains('hidden'),
  dotAttn: dom.mobileSwitcherCountEl.classList.contains('has-attention'),
});
const tide = snap();
state.layout = { ...state.layout, prefs: { density: 'focus', fold_after_min: 15 } };
tabs.renderTabs(true);
const focus = snap();
state.layout = { ...state.layout, prefs: { density: 'all', fold_after_min: 15 } };
state.terminals = state.terminals.map((t) => (t.address === 't30' ? { ...t, status: { ...t.status, state: 'blocked', msg: 'allow?' } } : t));
tabs.renderTabs(true);
const allBlocked = snap();
console.log(JSON.stringify({ tide, focus, allBlocked, signs }));
""")
        self.assertEqual(got["tide"]["cards"], ["t1", "t50"])
        self.assertEqual(got["tide"]["dozes"], ["t20", "t30", "t40"], "in their places, however long they sleep")
        self.assertEqual(got["signs"], {"rising": [], "zzz": ["t20", "t30"]}, "a sleeper shows zZz; a row the user folded does not sleep")
        self.assertEqual(got["tide"]["dock"], [])
        self.assertTrue(got["tide"]["dotHidden"], "calm menu button when nothing waits")
        self.assertEqual(got["focus"]["dozes"], ["t40"], "focus sends quiet agents straight to the dock")
        self.assertEqual(got["focus"]["dock"], ["t20", "t30", "t50"])
        self.assertEqual(got["allBlocked"]["cards"], ["t1", "t20", "t30", "t50"])
        self.assertFalse(got["allBlocked"]["dotHidden"])
        self.assertTrue(got["allBlocked"]["dotAttn"])

    def test_the_drawer_finds_by_name_project_or_branch_and_goes_by_state_as_the_sidebar(self):
        got = run_studio(self, r"""
const at = (a, s, repo) => ({ ...agent(a, a, ''), repo: { root: `/w/${repo}`, name: repo, branch: `${repo}-fix` }, status: { app: 'claude-code', state: s, msg: '' },
  status_ms: Date.now(), created_ms: Date.now() });
state.terminals = [at('t1', 'idle', 'shop'), at('t2', 'working', 'shop'), at('t3', 'blocked', 'docs'), shell('t9', 'build')];
const layout = (group_by) => { state.layout = { groups: [], cards: {}, collapsed: ['repo:/w/docs'], folded: {}, accents: {}, icons: {}, prefs: { density: 'all', fold_after_min: 15, group_by }, seen: {}, woke: {} }; };
const body = dom.sessionsSheetBodyEl;
const find = (q) => { state.mobileSessionsFilter = q; tabs.renderTabs(true); return body.querySelectorAll('.ms-row').map((r) => r.dataset.rowFor); };
layout('project');
const out = { all: find(''), name: find('T2'), project: find('docs'), branch: find('shop-fix'), shell: find('build'), none: find('zzz'), words: body.textContent };
layout('state');
find('');
out.sections = body.querySelectorAll('.state-group').map((g) => [g.dataset.section, g.querySelectorAll('.ms-row').map((r) => r.dataset.rowFor)]);
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["all"], ["t1", "t2", "t9"], "a collapsed project is one line")
        self.assertEqual([got[k] for k in ("name", "project", "branch", "shell", "none")], [["t2"], ["t3"], ["t1", "t2"], ["t9"], []],
                         "what is found shows, its project collapsed or not")
        self.assertTrue(got["words"], "nothing found says so")
        self.assertEqual(got["sections"], [["needs", ["t3"]], ["working", ["t2"]], ["quiet", ["t1"]]])


class TestImage(unittest.TestCase):
    def test_the_dockerfile_installs_the_command_and_no_driver_module(self):
        with open(os.path.join(ROOT, "Dockerfile")) as f:
            d = f.read()
        self.assertIn("COPY container/scripts/swarmbox-tabs.py /usr/local/lib/swarmbox/bin/swarmbox-tabs\n", d)

    def test_tabs_has_no_trace_of_tmux(self):
        with open(os.path.join(ROOT, "container", "scripts", "swarmbox-tabs.py")) as f:
            self.assertNotIn("tmux", f.read().lower())


if __name__ == "__main__":
    unittest.main(verbosity=2)
