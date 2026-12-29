"""A replayed terminal's links (public/app/answer-links.js) and what a tap is for (public/app/terminal-tap.js), under node against the
real @xterm/headless. The taps themselves, in a browser: tests/slow/test_studio_links.py.

Run: python3 tests/fast/test_answer_links.py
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

SCRIPT = r"""
import xt from '@xterm/headless';
const { answerLinksAt } = await import(process.argv[2] + '/app/answer-links.js');
const { inputTopRow } = await import(process.argv[2] + '/app/terminal-tap.js');
const blue = (s) => `\x1b[94m${s}\x1b[39m`;
const L = (label, target) => ({ label, target });
async function at(rows, line, links, cols = 40) {
  const t = new xt.Terminal({ cols, rows: 20, scrollback: 100, allowProposedApi: true });
  await new Promise((r) => t.write(rows.join('\r\n'), r));
  return answerLinksAt(t.buffer.active, line, links).map((l) => [l.text, l.range.start.x, l.range.start.y, l.range.end.x, l.range.end.y]);
}
const out = {};
const doc = [L('the doc', '/d')];
out.coloured = await at([`see ${blue('the doc')} now`], 1, doc);
out.plain = await at(['see the doc now'], 1, doc);
out.part = await at([blue('the docs')], 1, doc);
const wrapped = [`  read ${blue('the long')}`, `  ${blue('label')} now`];
out.wrapped = [await at(wrapped, 1, [L('the long label', '/w')]), await at(wrapped, 2, [L('the long label', '/w')])];
out.midWord = await at([blue('let-them-ru'), blue('n.mp4')], 2, [L('let-them-run.mp4', '/v')], 11);
out.sideBySide = await at([`${blue('one')} ${blue('two')}`], 1, [L('one', '/1'), L('two', '/2')]);
const table = [L('old', '/gone'), L('old', '/a1'), L('new', '/b1'), L('old', '/a2'), L('new', '/b2')];
const rows = [`| ${blue('old')} | ${blue('new')} |`, `| ${blue('old')} | ${blue('new')} |`];
out.repeated = [await at(rows, 1, table), await at(rows, 2, table)];
out.longest = await at([blue('read me first')], 1, [L('read me', '/s'), L('read me first', '/l')]);

const top = (screen, cursorRow, rows = screen.length) => inputTopRow({ rows, cursorRow, textAt: (y) => screen[y] || '' });
const rule = '─'.repeat(30);
const words = Array(10).fill('words');
out.top = {
  claude: top([...words, rule, '❯ a', '  b', '  c', rule, '  auto mode on', '', ''], 13),
  boxed: top([...words, '╭' + '─'.repeat(20) + '╮', '│ > │', '╰' + '─'.repeat(20) + '╯', '', '', ''], 11),
  bare: top([...words, '> typed', '', '', '', '', ''], 10),
  parked: top([...words, ...words], 19),
  scrolledUp: top([...words, ...words], 25) === Infinity,
};

// the marks: what is asked of the box, and the pieces of each row
globalThis.window = globalThis;
await import(process.argv[2] + '/pathlinks.js');
const { linkRanges, piecesOf } = await import(process.argv[2] + '/app/link-marks.js');
const m = new xt.Terminal({ cols: 41, rows: 20, allowProposedApi: true });
await new Promise((r) => m.write(['日本 https://x.dev/a. and server.mjs', '- /home/agent/a.md, /home/agent/no.md', `  see ${blue('the long')}`, `  ${blue('label')} ok`,
  '  /home/agent/a/long/folder/name/of-a-pro', '  ject/file.md'].join('\r\n'), r));
const askedFor = [];
const has = (p) => { askedFor.push(p); return !p.includes('no.md'); };
const buf = m.buffer.active;
out.marks = linkRanges(m, 0, 19, { has, links: [L('the long label', '/w')] }).flatMap((r) => piecesOf(buf, r))
  .map((p) => [p.line, p.x, buf.getLine(p.line).translateToString(true, p.x, p.x + p.width), p.plain]);
out.askedFor = [...new Set(askedFor)];
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node") and MODULES, "needs node and @xterm/headless")
class AnswerLinksTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with tempfile.TemporaryDirectory(prefix="swarmbox-test-answer-links.") as tmp:
            os.symlink(MODULES[0], os.path.join(tmp, "node_modules"))
            script = os.path.join(tmp, "t.mjs")
            with open(script, "w") as f:
                f.write(SCRIPT)
            r = subprocess.run(["node", script, "file://" + STUDIO], capture_output=True, text=True, timeout=30)
        if r.returncode != 0:
            raise RuntimeError(r.stderr)
        cls.out = json.loads(r.stdout)

    def test_only_a_whole_coloured_label_is_a_link(self):
        self.assertEqual(self.out["coloured"], [["/d", 5, 1, 11, 1]])
        self.assertEqual(self.out["plain"], [])
        self.assertEqual(self.out["part"], [])

    def test_a_label_wrapped_at_a_word_or_inside_one_is_found_from_either_row(self):
        self.assertEqual(self.out["wrapped"], [[["/w", 8, 1, 7, 2]]] * 2)
        self.assertEqual(self.out["midWord"], [["/v", 1, 1, 5, 2]])

    def test_links_side_by_side_and_the_longest_of_two_labels(self):
        self.assertEqual(self.out["sideBySide"], [["/1", 1, 1, 3, 1], ["/2", 5, 1, 7, 1]])
        self.assertEqual(self.out["longest"], [["/l", 1, 1, 13, 1]])

    def test_a_label_with_several_targets_goes_by_its_place_from_the_end(self):
        self.assertEqual([[x[0] for x in row] for row in self.out["repeated"]], [["/a1", "/b1"], ["/a2", "/b2"]])

    def test_the_marks_are_the_addresses_the_paths_the_box_has_and_the_answers_links_row_by_row(self):
        self.assertEqual(sorted(self.out["marks"]), [
            [0, 5, "https://x.dev/a", True], [1, 2, "/home/agent/a.md", True], [2, 6, "the long", False], [3, 2, "label", False],
            [4, 2, "/home/agent/a/long/folder/name/of-a-pro", True],
            [5, 2, "ject/file.md", True]])
        self.assertEqual(self.out["askedFor"], ["/home/agent/a.md", "/home/agent/no.md", "/home/agent/a/long/folder/name/of-a-project/file.md"])

    def test_the_rows_where_a_tap_is_for_typing(self):
        self.assertEqual(self.out["top"], {"claude": 10, "boxed": 10, "bare": 9, "parked": 16, "scrolledUp": True})


if __name__ == "__main__":
    unittest.main()
