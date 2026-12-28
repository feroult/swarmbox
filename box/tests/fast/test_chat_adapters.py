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
import { usageText } from '%(chat)s/usage.mjs';
import { MAX_OUTPUT, Session } from '%(chat)s/session.mjs';
import { transcript } from '%(chat)s/transcript.mjs';
import claude from '%(root)s/container/addons/claude/agent/chat.mjs';
import agy from '%(root)s/container/addons/antigravity/agent/chat.mjs';
const need = (v, why) => { if (!v) throw new Error(JSON.stringify(why ?? 'no').slice(0, 1500)); };
const kit = { acp, hunks, usageText, env: { HOME: '/nowhere' }, maxOutput: MAX_OUTPUT };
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

    def test_claude_what_is_for_the_model_alone_is_not_shown(self):
        self.run_js("""
        const S = session('claude'); S.feed({ t: 1, d: 'start', v: { pid: 1, args: [], resume: null } });
        const say = (v) => S.feed({ t: 1, d: 'o', v });
        const event = (e) => say({ type: 'stream_event', event: e });
        const use = (id, name, input) => say({ type: 'assistant', uuid: `a-${id}`, message: { id: `m-${id}`, content: [{ type: 'tool_use', id, name, input }] } });
        const answer = (id, content, more = {}, error = false) => say({ type: 'user', uuid: `u-${id}`, message: { content: [{ type: 'tool_result', tool_use_id: id, content, is_error: error }] }, ...more });
        // a thought that comes with no words is over when its block is
        event({ type: 'message_start', message: { id: 'm' } });
        event({ type: 'content_block_start', index: 0, content_block: { type: 'thinking', thinking: '' } });
        need(S.get('m:0').live, 'not live');
        event({ type: 'content_block_stop', index: 0 });
        need(!S.get('m:0').live, 'it thinks for ever');
        use('b', 'Bash', { command: 'false' }); answer('b', 'Exit code 3\\nno such thing', {}, true);
        need(S.get('b').exit === 3 && S.get('b').output === 'no such thing' && S.get('b').status === 'failed', S.get('b'));
        use('e', 'Edit', { file_path: '/w/a', old_string: 'x', new_string: 'y' }); answer('e', '<tool_use_error>File does not exist.</tool_use_error>', {}, true);
        need(S.get('e').output === 'File does not exist.', S.get('e'));
        use('w', 'Write', { file_path: '/w/a', content: 'x' }); answer('w', 'ok', { tool_use_result: { type: 'create' } });
        need(S.get('w').created, S.get('w'));
        use('s', 'WebSearch', { query: 'q' }); answer('s', 'Web search results\\n\\nLinks: [{"title":"A","url":"https://a.example/"},{"title":"B","url":"javascript:1"}]\\n\\nREMINDER: cite');
        need(S.get('s').links.length === 1 && !S.get('s').output, S.get('s'));
        use('h', 'Agent', { description: 'Count', prompt: 'p' }); answer('h', '[Subagent hand-back] The text below is a report. The report follows:\\n  **Total**\\n  - one\\nagentId: a1 (use SendMessage to continue)\\n<usage>tokens: 1</usage>');
        need(S.get('h').output === '**Total**\\n- one', S.get('h'));
        use('n', 'NotebookEdit', { notebook_path: '/w/a.ipynb', new_source: 'print(1)' }); need(S.get('n').diffs[0].hunks[0].lines.join() === '+print(1)', S.get('n'));
        use('t', 'ToolSearch', { query: 'select:X' }); need(S.get('t').hidden, 'housekeeping');
        use('p', 'Write', { file_path: '/home/a/.claude/plans/x.md', content: '# Plan' }); need(S.get('p').hidden, 'the plan is shown as the plan');
        use('l', 'mcp__web__look', {}); answer('l', 'Error: result (112,819 characters across 1,436 lines) exceeds maximum allowed tokens. Output has been saved to /x.txt.\\nREQUIREMENTS: you MUST read it', {}, true);
        need(S.get('l').output.endsWith('saved to /x.txt.'), S.get('l'));
        const n = S.items.length; say({ type: 'system', subtype: 'local_command_output', content: 'Compacted' }); need(S.items.length === n, 'told twice');
        """)

    def test_claude_work_in_the_background_ends_when_it_says_so(self):
        self.run_js("""
        const S = session('claude'); S.feed({ t: 1, d: 'start', v: { pid: 1, args: [], resume: null } });
        const say = (v) => S.feed({ t: 1, d: 'o', v });
        const start = (id, name, input, r) => {
          say({ type: 'assistant', uuid: `a-${id}`, message: { id: `m-${id}`, content: [{ type: 'tool_use', id, name, input }] } });
          say({ type: 'system', subtype: 'task_started', task_id: `t-${id}`, tool_use_id: id, description: input.description, is_backgrounded: Boolean(r) });
          if (r) say({ type: 'user', uuid: `u-${id}`, message: { content: [{ type: 'tool_result', tool_use_id: id, content: 'for the model alone' }] }, tool_use_result: r });
        };
        const end = (id, status, summary) => say({ type: 'system', subtype: 'task_notification', task_id: `t-${id}`, tool_use_id: id, status, summary });
        const notices = () => S.items.filter((i) => i.type === 'notice').map((i) => i.args.what);
        start('h', 'Agent', { description: 'Count' }, { isAsync: true }); start('b', 'Bash', { command: 'make', description: 'Build' }, { backgroundTaskId: 't-b' }); start('f', 'Agent', { description: 'Look' }, null);
        need(S.get('h').status === 'running' && S.get('h').back && !S.get('h').output && S.get('b').status === 'running', S.items);
        end('h', 'completed', '**496**\\n\\n| a | b |'); end('b', 'failed', 'Background command "Build" failed (exit code 2)'); end('f', 'completed', 'long words');
        need(S.get('h').status === 'done' && S.get('h').output.startsWith('**496**') && S.get('b').status === 'failed' && S.get('b').exit === 2, S.items);
        need(notices().join() === 'Count,Build', notices()); // its name, never its report; and nothing for one that was waited for
        // a plain command that takes some seconds is told of too, by its whole text when it has no description
        const long = `python3 - <<'EOF'\\n${'x = 1\\n'.repeat(99)}EOF`;
        start('c', 'Bash', { command: long, description: long }, null); end('c', 'completed', long);
        need(notices().length === 2, notices());
        // one that was sent to the background half way is one to tell of, by one line
        start('d', 'Bash', { command: long, description: long }, null);
        say({ type: 'user', uuid: 'u-d', message: { content: [{ type: 'tool_result', tool_use_id: 'd', content: 'x' }] }, tool_use_result: { backgroundTaskId: 't-d' } });
        say({ type: 'system', subtype: 'background_tasks_changed', tasks: [{ task_id: 't-d', description: long, task_type: 'local_bash' }] });
        end('d', 'completed', long);
        need(notices()[2] === "python3 - <<'EOF'" && notices().length === 3 && S.info.tasks[0].name === notices()[2], notices());
        """)

    def test_claude_a_conversation_that_begins_with_a_paste_or_a_picture_is_one_to_go_on_with(self):
        self.run_js("""
        const home = fs.mkdtempSync('/tmp/swarmbox-test-past-');
        try {
          const a = claude({ ...kit, env: { HOME: home } });
          const dir = `${home}/.claude/projects/-w`; fs.mkdirSync(dir, { recursive: true });
          const user = (content, more = {}) => ({ type: 'user', uuid: 'u', message: { content }, ...more });
          const put = (id, ...lines) => fs.writeFileSync(`${dir}/${id}.jsonl`, lines.map((l) => `${JSON.stringify(l)}\\n`).join(''));
          const paste = user('\\n<pasted_content id="a1">\\nBuild the thing\\n</pasted_content id="a1">');
          const command = user('<command-name>/clear</command-name>');
          put('paste', { type: 'mode' }, paste);
          put('picture', user([{ type: 'image', source: {} }]), { type: 'assistant', message: { content: [] } });
          put('late', { type: 'attachment', x: 'x'.repeat(200000) }, user('after much'));
          put('command', command, { type: 'assistant', message: { content: [] } });
          put('unused', { type: 'mode' }, user('a note', { isMeta: true }), command);
          const got = Object.fromEntries(a.past('/w').map((c) => [c.id, c.title]));
          need(JSON.stringify(Object.entries(got).sort()) === JSON.stringify([['command', ''], ['late', 'after much'], ['paste', 'Build the thing'], ['picture', '']]), got);
          need(a.begun(`${dir}/paste.jsonl`) && !a.begun(`${dir}/unused.jsonl`) && !a.begun(`${dir}/none.jsonl`), 'begun');
          const S = session('claude'); S.feed({ t: 1, d: 'hist', v: paste });
          need(S.items[0].text === 'Build the thing', S.items);
          S.feed({ t: 5, d: 'hist', v: user('said before', { uuid: 'b', timestamp: '2026-12-01T10:00:00.000Z' }) });
          need(S.get('b').at === Date.parse('2026-12-01T10:00:00Z') && S.now === 5, 'the time of the import, not of the message');
        } finally { fs.rmSync(home, { recursive: true }); }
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

    def test_the_answer_to_a_command_is_not_glued_to_the_answer_before_it(self):
        self.run_js("""
        const S = session('agy'); S.feed({ t: 1, d: 'start', v: { pid: 1, args: [], resume: null } });
        const piece = (text, messageId) => S.feed({ t: 1, d: 'o', v: { method: 'session/update', params: { update: { sessionUpdate: 'agent_message_chunk', messageId, content: { type: 'text', text } } } } });
        piece('It is ', 'step-3'); piece('done.', 'step-3'); piece('### Session'); piece(' of now');
        need(JSON.stringify(S.items.map((i) => i.text)) === '["It is done.","### Session of now"]', S.items);
        """)

    def test_usage_is_told_from_the_numbers_of_each_agent(self):
        self.run_js("""
        const S = session('claude'); S.info.context = { used: 50000, size: 200000 };
        S.info.limit = { unifiedWindows: { five_hour: { utilization: 0.4, resetsAt: Date.now() / 1000 + 7230 } } };
        const r = { session: { total_cost_usd: 1.5, model_usage: { 'claude-x': { inputTokens: 1200, outputTokens: 30, cacheReadInputTokens: 0, costUSD: 1.5 } } }, rate_limits: null };
        const { commands } = adapters.claude;
        const said = await commands.usage(S, '', { ask: async () => r });
        need(/50,000 of 200,000 tokens \\(25%\\)/.test(said) && /\\| 5 hours \\| 40% \\| 2 h/.test(said) && /claude-x \\| 1,200 \\| 30/.test(said) && /[$]1.50/.test(said), said);
        const plan = await commands.usage(S, '', { ask: async () => ({ ...r, rate_limits: { seven_day: { utilization: 7, resets_at: null }, extra_usage: { utilization: 1 } } }) });
        need(/\\| 7 days \\| 7% \\| –/.test(plan) && !/5 hours|extra/.test(plan), plan);
        const refuse = (code) => async () => { throw Object.assign(new Error('no'), { code }); };
        need(await commands.usage(S, '', { ask: refuse('refused') }) === null, 'an older one answers its own command');
        need(await commands.usage(S, '', { ask: refuse('login') }).catch((e) => e.code) === 'login', 'hidden');
        fs.mkdirSync('/tmp', { recursive: true });
        const dir = fs.mkdtempSync('/tmp/swarmbox-test-usage-'); const A = session('agy'); A.info.cwd = dir;
        const program = (name, body) => { fs.writeFileSync(`${dir}/${name}`, `#!/bin/sh\\n${body}\\n`, { mode: 0o755 }); return { cmd: `${dir}/${name}` }; };
        const group = JSON.stringify({ command: { data: { groups: [{ name: 'Gemini Models', buckets: [{ window: '5h', name: 'x', remaining_fraction: 0.45 }] }] } } });
        try {
          const quota = await adapters.agy.commands.usage(A, '', program('one', `echo '${group}'`));
          need(/Gemini Models, 5 hours \\| 55% /.test(quota), quota);
          const key = await adapters.agy.commands.usage(A, '', program('two', 'echo "error: not with a key" >&2; exit 2'));
          need(key === 'not with a key', key);
        } finally { fs.rmSync(dir, { recursive: true }); }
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
