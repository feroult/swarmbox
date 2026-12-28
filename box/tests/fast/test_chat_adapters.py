"""The chat adapters of the agents (container/addons/*/agent/chat.mjs) and the parts under them, on recordings of the real programs
(tests/support/fixtures/chat, made by tests/support/chat/record.mjs from the conformance suite), folded by the product's own Session.

No agent runs: what is checked is what the box makes of what the agents really said. The live suite is tests/support/chat/real.sh.
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

CHAT = os.path.join(ROOT, "container", "web", "herdr", "chat")
PRELUDE = """
import fs from 'node:fs';
import { acp } from '%(chat)s/acp.mjs';
import { hunks } from '%(chat)s/diff.mjs';
import { lineReader } from '%(chat)s/lines.mjs';
import { MAX_OUTPUT, Session } from '%(chat)s/session.mjs';
import { transcript } from '%(chat)s/transcript.mjs';
import claude from '%(root)s/container/addons/claude/agent/chat.mjs';
import agy from '%(root)s/container/addons/antigravity/agent/chat.mjs';
const need = (v, why) => { if (!v) throw new Error(JSON.stringify(why ?? 'no').slice(0, 1500)); };
const kit = { acp, hunks, env: { HOME: '/nowhere' }, maxOutput: MAX_OUTPUT };
const adapters = { claude: claude(kit), agy: agy(kit) };
const read = (name) => fs.readFileSync(`%(root)s/tests/support/fixtures/chat/${name}.jsonl`, 'utf8').trim().split('\\n').map((l) => JSON.parse(l));
const session = (agent) => new Session('c1', { agent, cwd: '/world/lab/g1', mode: adapters[agent].ask }, adapters[agent]);
const fold = (name, lines = read(name), at = () => {}) => { const S = session(name.split('-')[0]); for (const l of lines) { S.feed(l); at(S, l); } return S; };
const turn = (S, text) => { const i = S.items.findIndex((x) => x.type === 'user' && x.text === text); const n = S.items.findIndex((x, k) => k > i && x.type === 'user'); need(i >= 0, `no ${text}`); return S.items.slice(i + 1, n < 0 ? undefined : n); };
const tool = (l, kind) => l.find((i) => i.type === 'tool' && i.kind === kind);
const texts = (l) => l.filter((i) => i.type === 'text').map((i) => i.text).join('\\n');
""" % {"chat": CHAT, "root": ROOT}


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Adapters(unittest.TestCase):
    def run_js(self, body):
        p = subprocess.run(["node", "--input-type=module", "-"], input=PRELUDE + body, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                           universal_newlines=True, timeout=60)
        self.assertEqual(p.returncode, 0, p.stderr)

    def test_both_agents_say_the_same_things_in_the_common_format(self):
        self.run_js("""
        for (const agent of ['claude', 'agy']) {
          const S = fold(`${agent}-actions`);
          const story = turn(S, 'story one');
          need(story.length === 1 && /Step 4/.test(story[0].text) && !story[0].live, story);
          need(turn(S, 'think')[0].type === 'thought', turn(S, 'think'));
          const ran = tool(turn(S, 'run touch made.txt; echo hi there'), 'execute');
          need(ran.status === 'done' && /hi there/.test(ran.output) && /echo hi there/.test(ran.title), ran);
          need(tool(turn(S, 'run touch no.txt'), 'execute').status === 'denied', agent);
          const edited = turn(S, 'edit it').filter((i) => i.kind === 'edit')[0];
          need(edited.diffs[0].hunks[0].lines.some((x) => /^\\+.*None/.test(x)), edited);
          need(tool(turn(S, 'create one'), 'edit').diffs[0].hunks[0].lines.every((x) => x[0] === '+'), agent);
          const [first, second] = S.items.filter((i) => i.kind === 'question').map((i) => JSON.stringify(i.answers));
          need(/Green/.test(first) && /Purple/.test(second), [first, second]);
          need(S.items.find((i) => i.images).images[0].id && S.images.size === 1, agent);
          need(!S.info.turn && !S.asks.size && !S.items.some((i) => i.live || i.waiting), S.info);
          need(S.info.nativeId && S.info.models.length && S.info.modes.length && S.info.commands.length && S.info.context.size > 0, S.info);
        }
        """)

    def test_a_request_shows_what_it_would_do(self):
        self.run_js("""
        for (const agent of ['claude', 'agy']) {
          const seen = [];
          fold(`${agent}-actions`, undefined, (S) => { for (const a of S.asks.values()) if (!seen.some((x) => x.id === a.id)) seen.push(a); });
          const [run, denied, edit, , question] = seen;
          need(/echo hi there/.test(run.command) && run.options[0].role === 'allow' && run.options.at(-1).role === 'deny', run);
          need(edit.kind === 'permission' && edit.diffs[0].hunks.length === 1 && !edit.command, edit);
          need(question.questions[0].free && question.questions[0].options.map((o) => o.label).join() === 'Blue,Green', question);
        }
        """)

    def test_the_same_log_gives_the_same_state_and_a_trimmed_log_too(self):
        self.run_js("""
        for (const name of ['claude-actions', 'claude-modes', 'agy-actions']) {
          const lines = read(name);
          const view = (S) => JSON.stringify([S.items.map(({ typing, at, id, ...i }) => Object.entries(i).filter(([, v]) => v != null).sort()), { ...S.info, since: 0 }, [...S.asks]]).replaceAll(/"n\\d[^"]*"/g, '');
          const one = view(fold(name, lines));
          need(one === view(fold(name, lines)), `${name}: read twice`);
          const { trim } = adapters[name.split('-')[0]];
          const less = trim(lines);
          const size = (l) => JSON.stringify(l).length;
          need(size(less) < size(lines) * 0.6, `${name}: ${size(lines)} to ${size(less)}`);
          need(one === view(fold(name, less)), `${name}: trimmed`);
          need(size(trim(less)) === size(less), `${name}: trimmed twice`);
        }
        """)

    def test_modes_a_plan_a_helper_and_a_job_in_the_background(self):
        self.run_js("""
        const plans = [];
        const tasks = new Set();
        const helpers = new Set();
        const S = fold('claude-modes', undefined, (s) => { for (const x of s.items) if (x.kind === 'agent' && x.status === 'done') helpers.add(x.output); for (const a of s.asks.values()) if (a.kind === 'plan' && !plans.includes(a)) plans.push(a); s.info.tasks.forEach((t) => tasks.add(t.name)); });
        need(/The plan/.test(plans[0].text) && plans[0].options.map((o) => o.role).join() === 'plan_edits,plan_ask,plan_keep', plans);
        need(tasks.has('A slow job') && !S.info.tasks.length, [...tasks]);
        // what a helper in the background answers at once is for the model alone
        need(helpers.size && ![...helpers].some((x) => /internal metadata/.test(x)), [...helpers]);
        need(S.items[0].code === 'cleared' && S.info.cost > 0 && S.info.effort === 'low', S.items[0]);
        """)

    def test_a_prompt_during_a_turn_does_not_cut_the_answer_that_is_written(self):
        # Antigravity ends the first prompt as soon as it has the second, and goes on writing its answer
        self.run_js("""
        const S = session('agy');
        const o = (v) => S.feed({ t: 1, d: 'o', v });
        const chunk = (messageId, text) => o({ method: 'session/update', params: { update: { sessionUpdate: 'agent_message_chunk', messageId, content: { type: 'text', text } } } });
        const p = (id) => S.feed({ t: 1, d: 'i', ...adapters.agy.prompt(S, { id, text: id }) });
        S.feed({ t: 1, d: 'start', v: {} });
        p('one'); chunk('m1', 'Here '); p('two'); o({ id: 'session/prompt#one', result: { stopReason: 'end_turn' } }); chunk('m1', 'it is.');
        need(S.items.map((i) => i.text).join('|') === 'one|Here it is.|two' && S.info.turn && S.get('two').waiting && S.items[1].live, S.items);
        chunk('m2', 'And two.'); need(!S.get('two').waiting && !S.items[1].live && S.items[3].live, S.items);
        o({ id: 'session/prompt#two', result: { stopReason: 'end_turn' } }); need(!S.info.turn && !S.items[3].live, S.items);
        """)

    def test_antigravity_tells_an_error_of_the_provider_and_its_old_questions_in_words_of_its_own(self):
        self.run_js("""
        const S = session('agy');
        const o = (v) => S.feed({ t: 1, d: 'o', v });
        const update = (u) => o({ method: 'session/update', params: { update: u } });
        const words = (messageId, text) => update({ sessionUpdate: 'agent_message_chunk', messageId, content: { type: 'text', text } });
        S.feed({ t: 1, d: 'start', v: {} });
        S.feed({ t: 1, d: 'i', ...adapters.agy.prompt(S, { id: 'one', text: 'one' }) });
        words('m1', 'I will look.');
        update({ sessionUpdate: 'tool_call', toolCallId: 'q', name: 'ask_question', status: 'in_progress', kind: 'other', title: 'Run ask_question', rawInput: { questions: [{ question: 'Which color?', options: ['Blue'] }] } });
        need(!S.items.some((i) => i.live) && S.get('q').questions[0].text === 'Which color?', S.items); // it writes no more: it waits
        words('m2', '\\n⚠ agent executor error: generating and executing: Error 400, Message: refused\\n');
        o({ id: 'session/prompt#one', result: { stopReason: 'end_turn' } });
        const last = S.items.at(-1);
        need(last.type === 'notice' && last.level === 'error' && last.text === 'Error 400, Message: refused' && S.info.error === last.text, last);
        S.feed({ t: 1, d: 'i', ...adapters.agy.prompt(S, { id: 'two', text: 'two' }) }); words('m3', 'Better now.');
        need(!S.info.error && S.items.at(-1).type === 'text', S.items);
        """)

    def test_auto_approve_is_only_given_when_it_was_chosen(self):
        self.run_js("""
        const launch = { yolo: ['--dangerously-skip-permissions'], mcp: ['--mcp-config', 'x'], context: ['--ctx'] };
        for (const [agent, flag] of [['claude', /--permission-mode bypassPermissions/], ['agy', /--dangerously-skip-permissions/]]) {
          const S = session(agent);
          need(!flag.test(adapters[agent].command(S, launch, null).args.join(' ')) && !adapters[agent].terminal(S).yolo, agent);
          S.info.mode = adapters[agent].bypass;
          need(flag.test(adapters[agent].command(S, launch, null).args.join(' ')) && adapters[agent].terminal(S).yolo, agent);
        }
        """)

    def test_the_transcript_for_programs(self):
        self.run_js("""
        const t = transcript(fold('claude-actions'));
        need(/^> run touch no.txt$/m.test(t) && /^\\* Bash: touch no.txt \\(denied\\)$/m.test(t) && /^ {4}\\+.*None/m.test(t), t);
        need(transcript(fold('claude-actions'), 5).split('\\n').length <= 5, 'not cut');
        """)

    def test_a_diff_is_what_changed_with_three_lines_around(self):
        self.run_js("""
        const old = Array.from({ length: 30 }, (_, i) => `line ${i}`);
        const now = [...old]; now[4] = 'four'; now.splice(20, 1);
        const h = hunks(old.join('\\n'), now.join('\\n'));
        need(h.length === 2 && h[0].lines.join('|') === ' line 1| line 2| line 3|-line 4|+four| line 5| line 6| line 7', h);
        need(h[1].oldStart === 18 && h[1].oldLines === 7 && h[1].newLines === 6 && h[1].lines.filter((l) => l[0] === '-').join() === '-line 20', h[1]);
        need(hunks('', 'a\\nb').length === 1 && hunks('same', 'same').length === 0, 'edges');
        const t = Date.now(); hunks(Array.from({ length: 20000 }, (_, i) => `a${i}`).join('\\n'), Array.from({ length: 20000 }, (_, i) => `b${i}`).join('\\n'));
        need(Date.now() - t < 3000, `a whole new file took ${Date.now() - t} ms`);
        """)

    def test_a_line_ends_at_the_newline_byte_only_whatever_the_pieces(self):
        self.run_js("""
        const got = []; const r = lineReader((l, n) => got.push([l, n]));
        const all = Buffer.from('a\\u2028b\\né\\n'); for (const b of all) r(Buffer.from([b]));
        need(got.length === 2 && got[0][0] === 'a\\u2028b' && got[1][0] === 'é' && got[0][1] + got[1][1] === all.length, got);
        """)


if __name__ == "__main__":
    unittest.main()
