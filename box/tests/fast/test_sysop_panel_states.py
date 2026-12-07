"""The Sysop panel's situations (public/app/sysop-layout.js sysopPanelState): from the sysop snapshot's `up`/`bus`/`down` and the box
config's install state of the addon, which situation the panel is in and what it shows (title, body, whether the composer takes a goal,
the suggestion chips, the capsule word, the Events tab's empty state). The Sysop down (G30): the store still reads the conversation
(sysop-store.mjs) and says why it is down, and the panel keeps the turns, says so after them, and keeps the composer's text and focus.

Real programs: the ES modules run directly under Node (the panel over the fake document of test_sysop_labels.py).
Run with: python3 -W error tests/fast/test_sysop_panel_states.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402
from test_sysop_labels import run_node, STORE  # noqa: E402

APP = os.path.join(ROOT, "container", "web", "herdr", "public", "app")


def panel_states(cases):
    body = ("import { sysopPanelState } from './sysop-layout.js';\n"
            "const cases = %s;\n"
            "console.log(JSON.stringify(cases.map(([snap, installed]) => sysopPanelState(snap, installed))));\n" % json.dumps(cases))
    r = subprocess.run(["node", "--input-type=module", "-e", body], cwd=APP, capture_output=True, text=True, timeout=30)
    if r.returncode != 0:
        raise AssertionError(r.stderr)
    return json.loads(r.stdout)


def shown(p):
    return (p["name"], p["title"], p["body"], p["canSend"], p["chips"], p["word"], p["eventsEmpty"])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class SysopPanelStates(unittest.TestCase):
    def test_each_situation_has_its_own_words_and_only_a_running_sysop_takes_goals(self):
        got = panel_states([
            [{"up": True, "bus": "connected"}, True],
            [{"up": True, "bus": ""}, None],            # an older service that does not say: running
            [{"up": True, "bus": "down"}, True],
            [{"up": True, "bus": "stopped"}, None],     # the service ending: installed, whatever the config says yet
            [{"up": False, "bus": ""}, True],
            [{"up": False, "bus": ""}, False],
            [None, False],                              # no snapshot yet
        ])
        self.assertEqual([shown(p) for p in got], [
            ("running", "", "", True, True, "", ""),
            ("running", "", "", True, True, "", ""),
            ("reconnecting", "sysop.panel_reconnecting_title", "sysop.panel_reconnecting_body", False, False,
             "sysop.word_reconnecting", ""),
            ("stopped", "sysop.panel_stopped_title", "sysop.panel_stopped_body", False, False, "sysop.word_offline",
             "sysop.ev_empty_offline"),
            ("stopped", "sysop.panel_stopped_title", "sysop.panel_stopped_body", False, False, "sysop.word_offline",
             "sysop.ev_empty_offline"),
            ("absent", "sysop.panel_absent_title", "sysop.empty_install", False, False, "sysop.word_absent",
             "sysop.ev_empty_absent"),
            ("absent", "sysop.panel_absent_title", "sysop.empty_install", False, False, "sysop.word_absent",
             "sysop.ev_empty_absent"),
        ])
        # a composer that can't send always says why
        self.assertTrue(all(p["reason"] for p in got if not p["canSend"]))

    def test_down_before_the_config_says_whether_it_is_installed_claims_neither(self):
        p, = panel_states([[{"up": False}, None]])
        self.assertEqual(shown(p), ("offline", "sysop.empty_offline", "", False, False, "sysop.word_offline", "sysop.ev_empty_offline"))

    def test_down_with_its_watcher_alive_is_restarting_whatever_the_config_says(self):
        got = panel_states([[{"up": False, "down": "restarting"}, inst] for inst in (True, False, None)])
        self.assertEqual({shown(p) for p in got}, {("restarting", "sysop.panel_restarting_title", "sysop.panel_restarting_body", False,
                                                    False, "sysop.word_restarting", "sysop.ev_empty_offline")})
        self.assertEqual(got[0]["reason"], "sysop.composer_restarting")

    def test_a_crash_loop_says_so_with_its_log_whatever_the_config_says(self):
        got = panel_states([[{"up": False, "down": "crashloop"}, inst] for inst in (True, False, None)])
        self.assertEqual({(shown(p), p["action"]) for p in got}, {(("crashloop", "sysop.panel_crashloop_title",
                                                                   "sysop.panel_crashloop_body", False, False, "sysop.word_crashloop",
                                                                   "sysop.ev_empty_offline"), "log")})

    def test_back_up_a_stale_down_word_is_ignored(self):
        p, = panel_states([[{"up": True, "bus": "connected", "down": "crashloop"}, True]])
        self.assertEqual(p["name"], "running")


def sysop_dirs(test):
    """a run folder and a state folder of a Sysop that is down: no status.json, one goal it answered, one it was running, a schedule
    and a note"""
    tmp = tempfile.mkdtemp(prefix="swarmbox-test-down-")
    test.addCleanup(shutil.rmtree, tmp, True)
    sysop = os.path.join(tmp, "state", "swarmbox", "sysop")
    now = time.time()
    for gid, g in (("g1", {"state": "done", "summary": "two agents run"}), ("g2", {"state": "running"})):
        os.makedirs(os.path.join(sysop, "goals", gid))
        with open(os.path.join(sysop, "goals", gid, "state.json"), "w", encoding="utf-8") as f:
            json.dump({"text": "what runs " + gid, "source": "web", "created": now - 60, "started": now - 60, **g}, f)
    with open(os.path.join(sysop, "goals", "g2", "calls.jsonl"), "w", encoding="utf-8") as f:
        f.write(json.dumps({"t": now - 30, "fn": "read_tab", "args": {"tab": "t1"}, "ok": True}) + "\n")
    with open(os.path.join(sysop, "automations.json"), "w", encoding="utf-8") as f:
        json.dump({"items": [{"id": "a1", "name": "PING", "kind": "schedule", "every": 60, "prompt": "ping", "state": "active",
                              "created": now - 300}]}, f)
    os.makedirs(os.path.join(sysop, "notes"))
    with open(os.path.join(sysop, "notes", "loop.md"), "w", encoding="utf-8") as f:
        f.write("the loop state\n")
    run = os.path.join(tmp, "run", "sysop")
    os.makedirs(run)
    return tmp, run


def snapshot(test, tmp):
    js = ("import { readSysopSnapshot } from %s;\nconst s = readSysopSnapshot([]);\n"
          "console.log(JSON.stringify({ up: s.up, down: s.down, log: s.log, turns: s.turns.map((t) => [t.id, t.state, t.running, "
          "t.actions.length]), automations: s.automations.map((a) => a.id), notes: s.notes.length }));" % json.dumps(STORE))
    env = dict(os.environ, SB_RUN_DIR=os.path.join(tmp, "run"), XDG_STATE_HOME=os.path.join(tmp, "state"), HOME=tmp)
    env.pop("SB_STATE_DIR", None)
    r = subprocess.run(["node", "--input-type=module", "-e", js], capture_output=True, text=True, env=env, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class SysopDown(unittest.TestCase):
    def test_without_status_json_the_store_still_gives_the_turns_the_automations_and_the_notes(self):
        tmp, _ = sysop_dirs(self)
        got = snapshot(self, tmp)
        self.assertEqual((got["up"], got["down"]), (False, "stopped"))
        # the goal it was running when it went down is not running, and keeps the step it had taken
        self.assertEqual(got["turns"], [["g1", "done", False, 0], ["g2", "running", False, 1]])
        self.assertEqual((got["automations"], got["notes"]), (["a1"], 1))
        self.assertEqual(got["log"], "", "no log yet: nothing to open")
        log = os.path.join(tmp, "state", "swarmbox", "sysop", "serve.log")
        with open(log, "w", encoding="utf-8") as f:
            f.write("serving\n")
        self.assertEqual(snapshot(self, tmp)["log"], log)

    def test_the_store_says_restarting_while_the_watcher_lives_and_crashloop_once_it_gave_up(self):
        tmp, run = sysop_dirs(self)
        with open(os.path.join(run, "watch.pid"), "w", encoding="utf-8") as f:
            f.write("%d\n" % os.getpid())
        restarting = snapshot(self, tmp)["down"]
        with open(os.path.join(run, "crashloop"), "w", encoding="utf-8") as f:
            f.write("the sysop service keeps crashing (status 1); see serve.log\n")
        self.assertEqual((restarting, snapshot(self, tmp)["down"]), ("restarting", "crashloop"))

    def test_down_the_panel_keeps_the_turns_says_why_after_them_and_the_composer_keeps_its_text_and_focus(self):
        # renderSysop draws the whole panel: every element it looks up is in this document (a hidden div when the test has no use for it)
        extra = ("document.getElementById = (id) => body.querySelector('#' + id) || "
                 "(() => { const el = new El0('div'); el.id = id; el.classList.add('hidden'); panel.appendChild(el); return el; })();\n")
        got = run_node(self, r"""
globalThis.fetch = () => Promise.resolve({ ok: false, status: 503, json: async () => ({}) });
const turn = (id, st, reply) => ({ id, source: 'web', prompt: 'what runs ' + id, state: st, running: false, started: now - 60000,
  ended: st === 'done' ? now - 50000 : 0, actions: [], notes: [], reply });
const input = document.getElementById('goal-input');
input.value = 'half a goal';
input.focus();
const snap = (down) => ({ up: false, bus: '', down, log: '/s/serve.log', state: 'off', settings: {},
  turns: [turn('g1', 'done', 'two agents run'), turn('g2', 'running', '')] });
const feed = document.getElementById('sysop-feed');
const seen = (down) => {
  chat.renderSysop(snap(down));
  const note = feed.querySelector('.sysop-down-note');
  const feet = feed.querySelectorAll('.turn-foot');
  return { turns: feed.querySelectorAll('.turn-ask').length, note: note ? note.dataset.panel : '', cut: feet[feet.length - 1].dataset.state,
    cta: feed.querySelectorAll('.sysop-down-note .sysop-offline-cta').length, disabled: Boolean(input.disabled),
    focus: document.activeElement === input, text: input.value, dot: document.getElementById('sysop-dot').dataset.state,
    empty: feed.classList.contains('is-empty') };
};
const restarting = seen('restarting');
const crashloop = seen('crashloop');
chat.renderSysop({ ...snap(''), up: true, bus: 'connected', down: '', state: 'idle' });
console.log(JSON.stringify({ restarting, crashloop, back: feed.querySelectorAll('.sysop-down-note').length }));
""", dom_extra=extra)
        r, c = got["restarting"], got["crashloop"]
        self.assertEqual((r["turns"], r["note"], r["cut"], r["cta"], r["empty"]), (2, "restarting", "cut", 0, False))
        self.assertEqual((c["note"], c["cta"]), ("crashloop", 1), "a crash loop has its log one press away")
        for st in (r, c):
            self.assertEqual((st["disabled"], st["focus"], st["text"], st["dot"]), (False, True, "half a goal", "down"))
        self.assertEqual(got["back"], 0, "back up, the note goes")


def node(body):
    r = subprocess.run(["node", "--input-type=module", "-e", body], cwd=APP, capture_output=True, text=True, timeout=30)
    if r.returncode != 0:
        raise AssertionError(r.stderr)
    return json.loads(r.stdout)


# The composer's box on a 360 px phone, measured in headless Chromium (2026-12-07, G48): 246 px of text at 16 px Inter, about 7.8 px a
# character, so 31 characters; the budget keeps a margin for wide letters.
SHORT_PLACEHOLDER_BUDGET = 28


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ComposerFits(unittest.TestCase):
    def test_the_placeholder_is_the_longest_of_its_words_that_fits_one_line(self):
        got = node("""import { pickPlaceholder } from './sysop-layout.js';
const fitsIn = (n) => (s) => s.length <= n;
const args = ['Ask Sysop or direct an agent…', 'Ask Sysop…', '(Alt+G)'];
console.log(JSON.stringify([40, 30, 12, 0].map((n) => pickPlaceholder(fitsIn(n), ...args))));""")
        self.assertEqual(got, ["Ask Sysop or direct an agent… (Alt+G)", "Ask Sysop or direct an agent…", "Ask Sysop…", "Ask Sysop…"],
                         "nothing fits: the short words")

    def test_the_short_placeholders_fit_one_line_of_a_360_px_phone_in_every_language(self):
        got = node("""import sysop from './i18n/sysop.js';
const keys = ['goal_ask_short', 'goal_redirect_short', 'goal_follow_up'];
console.log(JSON.stringify(Object.fromEntries(Object.entries(sysop).map(([loc, tb]) => [loc, keys.map((k) => tb[k])]))));""")
        self.assertIn("pt-BR", got)
        for loc, words in got.items():
            for w in words:
                self.assertLessEqual(len(w), SHORT_PLACEHOLDER_BUDGET, "%s: %r" % (loc, w))


if __name__ == "__main__":
    unittest.main()
