"""What the user sends to an agent from its terminal, and where it is in the history (public/app/prompt-capture.js, docs/last-prompt.md).

The keys the page sends give the prompt as typed; when a key makes that unsure (an arrow, Esc, a recalled prompt) the agent's input
box on the screen gives it. The screens are the six agents' input lines as the PoC measured them (Claude Code, Codex, OpenCode,
Antigravity, Grok, Copilot). The way back finds the prompt's words next to the marker first, then anywhere, newest first.

Runs the page module under node with the real @xterm/headless of the image (skipped where it is not installed).
Run: python3 tests/fast/test_prompt_capture.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

WEB = os.path.join(ROOT, "container", "web", "herdr")
STUDIO = os.path.join(ROOT, "container", "studio")
MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB, "node_modules"))
           if os.path.isdir(os.path.join(p, "@xterm", "headless"))]

HARNESS = r"""
import xt from '@xterm/headless';
import * as pc from './prompt-capture.js';
const out = {};
function feed(...chunks) {
  const cap = pc.createCapture();
  const sends = [];
  for (const c of chunks) sends.push(...pc.feedInput(cap, c));
  return sends;
}
out.keys = {
  typed: feed('h', 'e', 'llo', '\r'),
  backspace: feed('helx', '\x7f', 'lo', '\r'),
  ctrlU: feed('rascunho', '\x15', 'certo', '\r'),
  ctrlC: feed('cancelado', '\x03', 'outro', '\r'),
  paste: feed('\x1b[200~linha 1\rlinha 2\x1b[201~', '\r'),
  pasteSplit: feed('\x1b[200~parte ', 'um\x1b[201~', ' fim', '\r'),
  backslash: feed('um\\', '\r', 'dois', '\r'),
  altEnter: feed('um', '\x1b\r', 'dois', '\r'),
  arrow: feed('abc', '\x1b[D', 'x', '\r'),
  esc: feed('abc', '\x1b', '\r'),
  emptyEnter: feed('\r', '   \r'),
  menuAnswer: feed('\x1b[B', '\r'),
  mouseIgnored: feed('ok ', '\x1b[<0;10;5M\x1b[<0;10;5m', 'sim', '\r'),
  focusIgnored: feed('a', '\x1b[I', 'b', '\r'),
  two: feed('primeiro\rsegundo\r'),
};
out.isPrompt = ['ok', 'y', '1', '/clear', '!ls', '  faz isso  ', 'é'].map((s) => pc.isPrompt(s));
out.isPromptOwn = [pc.isPrompt('#nota', ['#']), pc.isPrompt('/x', ['#'])];

async function screen(text, cols = 120, rows = 20) {
  const t = new xt.Terminal({ cols, rows, scrollback: 500, allowProposedApi: true });
  await new Promise((r) => t.write(text, r));
  return t;
}
const rule = '─'.repeat(60);
const screens = {
  claude: ` ▐▛███▛█   Claude Code\r\n\r\n${rule}\r\n❯ responda só OK\r\n${rule}\r\n  …/work  Opus\x1b[4;17H`,
  claudeWrapped: `${rule}\r\n❯ um pedido longo que quebra\r\n  em duas linhas\r\n${rule}\x1b[3;17H`,
  codex: `\x1b[?1049h\r\n\r\n› responda só OK                                \r\n\r\n  GPT default\x1b[3;17H`,
  opencode: `\x1b[?1049h\r\n                       ┃\r\n                       ┃  responda só OK          \r\n                       ┃\x1b[3;42H`,
  antigravity: `${rule}\r\n> responda só OK\r\n${rule}\x1b[2;17H`,
  grok: `\x1b[?1049h  ╭${'─'.repeat(40)}╮\r\n  │ ❯ responda só OK                        │\r\n  ╰${'─'.repeat(40)}╯\x1b[2;21H`,
  copilot: `\x1b[?1049h${rule}\r\n┃ responda só OK\r\n${rule}\x1b[2;17H`,
  copilotTwoLines: `${rule}\r\n┃ linha um\r\n┃ linha dois\r\n${rule}\x1b[3;13H`,
  frame: `${rule}\x1b[1;5H`,
  empty: `\r\n\r\n\x1b[2;1H`,
};
out.screens = {};
for (const [k, v] of Object.entries(screens)) out.screens[k] = pc.screenInput(await screen(v));
out.promptText = {
  sure: pc.promptText({ typed: 'digitado', unsure: false }, await screen(screens.claude)),
  unsure: pc.promptText({ typed: 'digitado', unsure: true }, await screen(screens.claude)),
  unsureNoScreen: pc.promptText({ typed: 'digitado', unsure: true }, await screen(screens.empty)),
};

// The history: the prompt printed back one line above the marker (Claude Code), twice (the same prompt sent again), wrapped
const hist = [];
for (let i = 0; i < 40; i++) hist.push(`saída ${i}`);
hist[10] = '❯ refatora o compositor';
hist[30] = '❯ refatora o compositor';
hist[20] = '❯ ' + 'palavra '.repeat(12) + 'fim';
hist[35] = '  refatora o compositor: feito';   // an answer starting with the prompt's words, newer than it
const t = await screen(hist.join('\r\n'), 50, 10);
out.find = {
  newest: pc.findPromptLine(t, 'refatora o compositor'),
  nearOld: pc.findPromptLine(t, 'refatora o compositor', 11),
  nearNone: pc.findPromptLine(t, 'refatora o compositor', 25, 3),
  wrapped: pc.findPromptLine(t, 'palavra '.repeat(12) + 'fim'),
  missing: pc.findPromptLine(t, 'nunca foi pedido'),
  quoted: pc.findPromptLine(t, 'refatora o compositor'),
  multiline: pc.findPromptLine(t, '\n  refatora o compositor\nmais uma linha'),
};
// The rows a prompt takes, to light them all: wrapped, multi-line as Claude Code prints it back, a blank line inside, the answer after
const multi = await screen(['saída', '❯ corrija o flicker do grok', '  depois rode os testes', '', '● Feito.',
  '❯ um', '', '  dois', '', '● ok'].join('\r\n'), 50, 12);
out.rows = {
  one: pc.promptRows(t, 'refatora o compositor', 32),
  wrapped: pc.promptRows(t, 'palavra '.repeat(12) + 'fim', 20),
  multiline: pc.promptRows(multi, 'corrija o flicker do grok\ndepois rode os testes', 1),
  blankInside: pc.promptRows(multi, 'um\n\ndois', 5),
  shownShorter: pc.promptRows(multi, 'corrija o flicker do grok\ne mais coisas que o agente não mostrou', 1),
};
const alt = await screen('\x1b[?1049h' + hist.join('\r\n'), 50, 10);
out.find.altScreen = pc.findPromptLine(alt, 'saída 39');
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node") and MODULES, "node or @xterm/headless is not installed")
class PromptCaptureTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="prompt-capture-")
        shutil.copy(os.path.join(STUDIO, "app", "prompt-capture.js"), cls.tmp)
        os.symlink(MODULES[0], os.path.join(cls.tmp, "node_modules"))
        with open(os.path.join(cls.tmp, "harness.mjs"), "w", encoding="utf-8") as f:
            f.write(HARNESS)
        with open(os.path.join(cls.tmp, "package.json"), "w", encoding="utf-8") as f:
            f.write('{"type": "module"}')
        r = subprocess.run(["node", "harness.mjs"], cwd=cls.tmp, capture_output=True, text=True, timeout=60)
        if r.returncode != 0:
            raise RuntimeError(r.stderr)
        cls.out = json.loads(r.stdout.strip().splitlines()[-1])

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, True)

    def keys(self, name):
        return [(s["typed"], s["unsure"]) for s in self.out["keys"][name]]

    def test_typed_text_is_the_prompt_at_enter(self):
        self.assertEqual(self.keys("typed"), [("hello", False)])

    def test_backspace_and_ctrl_u_edit_the_typed_text(self):
        self.assertEqual(self.keys("backspace"), [("hello", False)])
        self.assertEqual(self.keys("ctrlU"), [("certo", False)])

    def test_ctrl_c_starts_over(self):
        self.assertEqual(self.keys("ctrlC"), [("outro", False)])

    def test_a_paste_is_typed_text_with_its_line_breaks_even_split_across_chunks(self):
        self.assertEqual(self.keys("paste"), [("linha 1\nlinha 2", False)])
        self.assertEqual(self.keys("pasteSplit"), [("parte um fim", False)])

    def test_backslash_enter_and_alt_enter_are_line_breaks_not_sends(self):
        self.assertEqual(self.keys("backslash"), [("um\ndois", False)])
        self.assertEqual(self.keys("altEnter"), [("um\ndois", False)])

    def test_an_arrow_or_esc_makes_the_typed_text_unsure(self):
        self.assertEqual(self.keys("arrow"), [("abcx", True)])
        self.assertEqual(self.keys("esc"), [("abc", True)])

    def test_an_enter_with_nothing_typed_is_no_send(self):
        self.assertEqual(self.keys("emptyEnter"), [])
        self.assertEqual(self.keys("menuAnswer"), [])

    def test_mouse_reports_and_focus_events_are_not_typing(self):
        self.assertEqual(self.keys("mouseIgnored"), [("ok sim", False)])
        self.assertEqual(self.keys("focusIgnored"), [("ab", False)])

    def test_two_sends_in_one_chunk(self):
        self.assertEqual(self.keys("two"), [("primeiro", False), ("segundo", False)])

    def test_short_answers_and_reserved_prefixes_are_no_prompt(self):
        self.assertEqual(self.out["isPrompt"], [True, False, False, False, False, True, False])
        self.assertEqual(self.out["isPromptOwn"], [False, True])

    def test_each_agents_input_line_reads_as_the_prompt(self):
        s = self.out["screens"]
        for agent in ("claude", "codex", "opencode", "antigravity", "grok", "copilot"):
            self.assertEqual(s[agent], "responda só OK", agent)

    def test_an_input_box_of_several_lines_reads_whole(self):
        self.assertEqual(self.out["screens"]["claudeWrapped"], "um pedido longo que quebra\nem duas linhas")
        self.assertEqual(self.out["screens"]["copilotTwoLines"], "linha um\nlinha dois")

    def test_a_frame_or_an_empty_line_under_the_cursor_reads_as_nothing(self):
        self.assertEqual(self.out["screens"]["frame"], "")
        self.assertEqual(self.out["screens"]["empty"], "")

    def test_the_screen_replaces_the_typed_text_only_when_that_is_unsure_and_the_screen_has_one(self):
        self.assertEqual(self.out["promptText"], {"sure": "digitado", "unsure": "responda só OK", "unsureNoScreen": "digitado"})

    def test_the_way_back_takes_the_newest_line_or_the_one_next_to_the_marker(self):
        f = self.out["find"]
        self.assertEqual(f["newest"], 32)   # line 20 wraps on three rows: the later lines move down two
        self.assertEqual(f["nearOld"], 10)
        self.assertEqual(f["nearNone"], -1)

    def test_a_line_with_the_prompt_mark_wins_over_a_newer_answer_quoting_it(self):
        self.assertEqual(self.out["find"]["quoted"], 32)

    def test_a_wrapped_or_multiline_prompt_is_found_by_its_first_words(self):
        self.assertEqual(self.out["find"]["wrapped"], 20)
        self.assertEqual(self.out["find"]["multiline"], 32)

    def test_the_highlight_covers_every_row_of_the_prompt_and_stops_at_the_answer(self):
        self.assertEqual(self.out["rows"], {"one": 1, "wrapped": 3, "multiline": 2, "blankInside": 3, "shownShorter": 1})

    def test_no_way_back_when_the_prompt_left_the_history_or_the_agent_draws_a_full_screen(self):
        self.assertEqual(self.out["find"]["missing"], -1)
        self.assertEqual(self.out["find"]["altScreen"], -1)


if __name__ == "__main__":
    unittest.main()
