"""The last answer of a quiet agent, read from its own transcript (last-reply.mjs, docs/sidebar-order.md).

What the answer is: the last text the agent wrote after the user's last prompt (a Claude Code transcript, a Codex rollout), its Markdown
marks dropped and clipped. Where it is found: the registry says which agents have one (agent.conf REPLY, REPLY_DIR, REPLY_DIR_ENV); the
statusline's session binding names the file, or, for a rollout, the newest one made in the tab's folder since the tab started. Only a
.jsonl file inside the agent's folder is read; a folder two tabs of one agent share is left out.

Real program: the module under node, with transcripts in a temporary home. Run with: python3 -W error tests/fast/test_last_reply.py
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

MODULE = os.path.join(ROOT, "container", "web", "herdr", "last-reply.mjs")

SCRIPT = r"""
import fs from 'node:fs';
import path from 'node:path';
const m = await import(process.argv[1]);
const home = process.argv[2];
const J = (recs) => recs.map((r) => JSON.stringify(r));
const out = {};
const userP = (text) => ({ type: 'user', message: { role: 'user', content: text } });
const asst = (text, extra = {}) => ({ type: 'assistant', timestamp: '2026-12-11T10:00:00Z', message: { content: [{ type: 'text', text }] }, ...extra });
const toolUse = { type: 'assistant', message: { content: [{ type: 'tool_use', name: 'Bash' }] } };
const toolResult = { type: 'user', message: { role: 'user', content: [{ type: 'tool_result', content: 'ok' }] } };
out.claude = [
  m.lastReply(J([userP('faz X'), asst('primeiro'), toolUse, toolResult, asst('Feito: X pronto.')])),
  m.lastReply(J([userP('faz X'), asst('Feito.'), userP('agora Y')])),
  m.lastReply(J([userP('faz X'), asst('Feito.'), { type: 'user', isMeta: true, message: { content: 'meta' } }, userP('<command-name>/clear</command-name>')])),
  m.lastReply(J([userP('faz X'), asst('Feito.'), asst('do subagente', { isSidechain: true })])),
  m.lastReply(['not json', '', ...J([userP('a'), asst('b')])]),
];
const ev = (type, payload) => ({ type, timestamp: '2026-12-11T10:00:01Z', payload });
const umsg = (text) => ev('response_item', { type: 'message', role: 'user', content: [{ type: 'input_text', text }] });
const amsg = (text) => ev('response_item', { type: 'message', role: 'assistant', content: [{ type: 'output_text', text }] });
out.codex = [
  m.lastReply(J([umsg('<environment_context>x</environment_context>'), umsg('corrige'), amsg('corrigi'), ev('event_msg', { type: 'task_complete', last_agent_message: 'Corrigido e testado.' })])),
  m.lastReply(J([umsg('corrige'), amsg('olhando...'), amsg('Corrigi o bug.'), umsg('<environment_context>y</environment_context>')])),
  m.lastReply(J([umsg('corrige'), amsg('Corrigi.'), umsg('e o resto?')])),
];
out.clean = [
  m.cleanReply('## Título\n\n**negrito** e `código` e [link](http://x)\n\n- um\n- dois\n```js\nconst a = 1;\n```'),
  m.cleanReply('x'.repeat(m.MAX_CHARS + 10)).length,
];
// the folders from the registry: REPLY_DIR under the home, REPLY_DIR_ENV standing for its first folder
const claude = { reply: { format: 'claude-jsonl', dir: '.claude/projects', dir_env: 'CLAUDE_CONFIG_DIR' } };
const codex = { reply: { format: 'codex-rollout', dir: '.codex/sessions', dir_env: 'CODEX_HOME' } };
out.dirs = [
  m.replyDir(claude, {}, '/h'), m.replyDir(claude, { CLAUDE_CONFIG_DIR: '/cfg' }, '/h'), m.replyDir({ reply: {} }, {}, '/h'),
  m.replyDir({ reply: { format: 'x', dir: '../etc' } }, {}, '/h'), m.replyDir(claude, { CLAUDE_CONFIG_DIR: 'rel' }, '/h'),
];
// a reader over a home: a Claude tab bound by its session file, Codex tabs found by their folder
const run = path.join(home, 'run');
fs.mkdirSync(path.join(run, 'tabs'), { recursive: true });
const proj = path.join(home, '.claude', 'projects', '-w-a');
fs.mkdirSync(proj, { recursive: true });
fs.writeFileSync(path.join(proj, 's.jsonl'), J([userP('faz X'), asst('Claude respondeu.')]).join('\n') + '\n');
fs.writeFileSync(path.join(run, 'tabs', 'c1.session.json'), JSON.stringify({ transcript_path: path.join(proj, 's.jsonl') }));
// a binding that points outside the agent's folder, through a link, is not read
fs.writeFileSync(path.join(home, 'secret.jsonl'), J([asst('segredo')]).join('\n'));
fs.symlinkSync(path.join(home, 'secret.jsonl'), path.join(proj, 'link.jsonl'));
fs.writeFileSync(path.join(run, 'tabs', 'c2.session.json'), JSON.stringify({ transcript_path: path.join(proj, 'link.jsonl') }));
const now = Date.parse('2026-12-11T12:00:00Z');
const d = new Date(now);
const day = path.join(home, '.codex', 'sessions', String(d.getFullYear()), String(d.getMonth() + 1).padStart(2, '0'), String(d.getDate()).padStart(2, '0'));
fs.mkdirSync(day, { recursive: true });
const rollout = (name, cwd, text, mtime) => {
  const f = path.join(day, name);
  fs.writeFileSync(f, J([ev('session_meta', { cwd }), umsg('faz'), ev('event_msg', { type: 'task_complete', last_agent_message: text })]).join('\n') + '\n');
  fs.utimesSync(f, mtime / 1000, mtime / 1000);
};
rollout('rollout-old.jsonl', '/w/b', 'de antes da aba', now - 3600000);
rollout('rollout-1.jsonl', '/w/b', 'Codex respondeu.', now - 60000);
rollout('rollout-2.jsonl', '/w/b/', 'Codex respondeu depois.', now - 30000);
rollout('rollout-3.jsonl', '/w/c', 'pasta compartilhada', now - 30000);
const reg = { claude, codex };
const reader = m.createReplyReader({ env: { SB_RUN_DIR: run }, home, now: () => now, agentOf: (id) => reg[id] || null });
const tabs = [
  { address: 'c1', agent: 'claude', created_ms: now - 600000, foreground: { cwd: '/w/a' } },
  { address: 'c2', agent: 'claude', created_ms: now - 600000, foreground: { cwd: '/w/a' } },
  { address: 'x1', agent: 'codex', created_ms: now - 600000, foreground: { cwd: '/w/b' } },
  { address: 'x2', agent: 'codex', created_ms: now - 600000, foreground: { cwd: '/w/c' } },
  { address: 'x3', agent: 'codex', created_ms: now - 600000, foreground: { cwd: '/w/c' } },
  { address: 'o1', agent: 'other', created_ms: now - 600000, foreground: { cwd: '/w/b' } },
];
const got = reader.replies(tabs);
out.reader = Object.fromEntries(Object.entries(got).map(([k, v]) => [k, v.text]));
// a transcript that changes is read again
fs.appendFileSync(path.join(proj, 's.jsonl'), J([userP('e agora?'), asst('Agora também.')]).join('\n') + '\n');
out.changed = reader.replies(tabs).c1.text;
// the links of the answers, for a terminal whose replay lost them
out.linksOf = m.linksOf(J([
  userP('[prompt](file:///no.md)'),
  asst('**Ver:** [a.md](file:///h/a.md) e [**o** `site`](https://x.dev/p_(1)?q=1 "t"), ![img](file:///h/i.png) [rel](docs/x.md)'),
  asst('`[code](file:///h/c.md)`\n```\n[fence](file:///h/f.md)\n```\n[a.md](file:///h/b/a.md)'),
  asst('[sub](file:///h/s.md)', { isSidechain: true }), amsg('[cx](/h/cx.md)'),
]));
fs.appendFileSync(path.join(proj, 's.jsonl'), J([asst('[z](file:///h/z.md)')]).join('\n') + '\n');
out.links = [reader.links('c1', tabs), reader.links('c2', tabs), reader.links('gone', tabs)];
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class LastReplyTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="swarmbox-test-last-reply.")
        r = subprocess.run(["node", "--input-type=module", "-e", SCRIPT, "file://" + MODULE, cls.tmp],
                           capture_output=True, text=True, timeout=30)
        if r.returncode != 0:
            raise RuntimeError(r.stderr)
        cls.out = json.loads(r.stdout)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, True)

    def test_a_claude_answer_is_the_last_text_after_the_last_prompt(self):
        c = self.out["claude"]
        self.assertEqual(c[0]["text"], "Feito: X pronto.")
        self.assertEqual(c[0]["at"], 1796983200000)
        self.assertIsNone(c[1], "a prompt with no answer yet has none")
        self.assertEqual(c[2]["text"], "Feito.", "a meta record and a slash command are not prompts")
        self.assertEqual(c[3]["text"], "Feito.", "a subagent's text is not the answer")
        self.assertEqual(c[4]["text"], "b")

    def test_a_codex_answer_is_the_turns_last_message(self):
        c = self.out["codex"]
        self.assertEqual(c[0]["text"], "Corrigido e testado.")
        self.assertEqual(c[1]["text"], "Corrigi o bug.", "the context Codex sends as the user is no prompt")
        self.assertIsNone(c[2])

    def test_the_links_of_the_answers_in_order_code_and_images_left_out(self):
        self.assertEqual([(x["label"], x["target"]) for x in self.out["linksOf"]],
                         [("a.md", "file:///h/a.md"), ("o site", "https://x.dev/p_(1)?q=1"), ("a.md", "file:///h/b/a.md"), ("cx", "/h/cx.md")])

    def test_a_tabs_links_come_from_its_own_transcript_inside_the_agents_folder(self):
        self.assertEqual(self.out["links"], [[{"label": "z", "target": "file:///h/z.md"}], [], []])

    def test_markdown_marks_and_blank_lines_go_and_a_long_answer_is_clipped(self):
        self.assertEqual(self.out["clean"][0], "Título\nnegrito e código e link\n• um\n• dois\nconst a = 1;")
        self.assertEqual(self.out["clean"][1], 4000)

    def test_the_folder_comes_from_the_registry_and_its_variable(self):
        self.assertEqual(self.out["dirs"], ["/h/.claude/projects", "/cfg/projects", "", "", "/h/.claude/projects"])

    def test_the_reader_finds_bound_and_rollout_transcripts_inside_the_agents_folder_only(self):
        self.assertEqual(self.out["reader"], {"c1": "Claude respondeu.", "x1": "Codex respondeu depois."})

    def test_a_transcript_that_changes_is_read_again(self):
        self.assertEqual(self.out["changed"], "Agora também.")


if __name__ == "__main__":
    unittest.main()
