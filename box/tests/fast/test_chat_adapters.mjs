// The chat adapters of the agents (container/addons/*/agent/chat.mjs) and the parts under them, on recordings of the real programs
// (tests/support/fixtures/chat, made by tests/support/chat/record.mjs from the conformance suite), folded by the product's own Session.
//
// No agent runs: what is checked is what the box makes of what the agents really said. The live suite is tests/support/chat/real.sh.
import fs from 'node:fs';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { acp } from '../../container/chat/acp.mjs';
import { hunks } from '../../container/chat/diff.mjs';
import { lineReader } from '../../container/chat/lines.mjs';
import { MAX_OUTPUT, Session } from '../../container/chat/session.mjs';
import { transcript } from '../../container/chat/transcript.mjs';
import { usageText } from '../../container/chat/usage.mjs';
import claude from '../../container/addons/claude/agent/chat.mjs';
import agy from '../../container/addons/antigravity/agent/chat.mjs';
import codex from '../../container/addons/codex/agent/chat.mjs';
import copilot from '../../container/addons/copilot/agent/chat.mjs';
import opencode from '../../container/addons/opencode/agent/chat.mjs';
import grok from '../../container/addons/grok/agent/chat.mjs';

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..');
const need = (v, why) => { if (!v) throw new Error(JSON.stringify(why ?? 'no').slice(0, 1500)); };
const kit = { acp, hunks, usageText, env: { HOME: '/nowhere' }, maxOutput: MAX_OUTPUT };
const adapters = { claude: claude(kit), agy: agy(kit), codex: codex(kit), copilot: copilot(kit), opencode: opencode(kit), grok: grok(kit) };
const cache = new Map();
const read = (name) => {
  if (!cache.has(name)) cache.set(name, fs.readFileSync(path.join(ROOT, 'tests', 'support', 'fixtures', 'chat', `${name}.jsonl`), 'utf8').trim().split('\n').map((l) => JSON.parse(l)));
  return cache.get(name);
};
const session = (agent) => new Session('c1', { agent, cwd: '/world/lab/g1', mode: adapters[agent].ask }, adapters[agent]);
const fold = (name, lines = read(name), at = () => {}) => { const S = session(name.split('-')[0]); for (const l of lines) { S.feed(l); at(S, l); } return S; };
const turn = (S, text) => {
  const i = S.items.findIndex((x) => x.type === 'user' && (text instanceof RegExp ? text.test(x.text) : x.text === text));
  const n = S.items.findIndex((x, k) => k > i && x.type === 'user');
  need(i >= 0, `no ${text}`);
  return S.items.slice(i + 1, n < 0 ? undefined : n);
};
const tool = (l, kind) => l.find((i) => i.type === 'tool' && i.kind === kind);

test('both agents say the same things in the common format', () => {
  for (const agent of ['claude', 'agy', 'codex', 'copilot', 'opencode', 'grok']) {
    const S = fold(`${agent}-actions`);
    const story = turn(S, 'story one');
    need(story.length === 1 && /Step 4/.test(story[0].text) && !story[0].live, [agent, story]);
    need(turn(S, 'think')[0].type === 'thought', [agent, turn(S, 'think')]);
    const ran = tool(turn(S, /^run .*echo hi there/), 'execute');
    need(ran && ran.status === 'done' && /hi there/.test(ran.output) && /echo hi there/.test(ran.title), [agent, ran]);
    need(tool(turn(S, /^run .*no\.txt/), 'execute').status === 'denied', agent);
    const edited = turn(S, 'edit it').filter((i) => i.kind === 'edit')[0];
    need(edited && edited.diffs[0].hunks[0].lines.some((x) => /^\+.*None/.test(x)), [agent, edited]);
    need(tool(turn(S, 'create one'), 'edit').diffs[0].hunks[0].lines.every((x) => x[0] === '+'), agent);
    const [first, second] = S.items.filter((i) => i.kind === 'question').map((i) => JSON.stringify(i.answers));
    need(/Green/.test(first) && /Purple/.test(second), [agent, first, second]);
    need(S.items.find((i) => i.images).images[0].id && S.images.size === 1, agent);
    need(!S.info.turn && !S.asks.size && !S.items.some((i) => i.live || ['sent', 'later', 'lost'].includes(i.delivery)), [agent, S.info]);
    need(S.info.nativeId && S.info.models.length && S.info.modes.length && S.info.commands.length && S.info.context.size > 0, [agent, S.info]);
    // every adapter declares its permission modes statically so box-v1 clients show them in the composer before and after start
    need(adapters[agent].modes.some((m) => m.role === 'ask') && adapters[agent].modes.some((m) => m.role === 'bypass'), [agent, adapters[agent].modes]);
  }
});

test('claude: what is for the model alone is not shown', () => {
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
  use('b', 'Bash', { command: 'false' }); answer('b', 'Exit code 3\nno such thing', {}, true);
  need(S.get('b').exit === 3 && S.get('b').output === 'no such thing' && S.get('b').status === 'failed', S.get('b'));
  use('e', 'Edit', { file_path: '/w/a', old_string: 'x', new_string: 'y' }); answer('e', '<tool_use_error>File does not exist.</tool_use_error>', {}, true);
  need(S.get('e').output === 'File does not exist.', S.get('e'));
  use('w', 'Write', { file_path: '/w/a', content: 'x' }); answer('w', 'ok', { tool_use_result: { type: 'create' } });
  need(S.get('w').created, S.get('w'));
  use('s', 'WebSearch', { query: 'q' }); answer('s', 'Web search results\n\nLinks: [{"title":"A","url":"https://a.example/"},{"title":"B","url":"javascript:1"}]\n\nREMINDER: cite');
  need(S.get('s').links.length === 1 && !S.get('s').output, S.get('s'));
  use('h', 'Agent', { description: 'Count', prompt: 'p' }); answer('h', '[Subagent hand-back] The text below is a report. The report follows:\n  **Total**\n  - one\nagentId: a1 (use SendMessage to continue)\n<usage>tokens: 1</usage>');
  need(S.get('h').output === '**Total**\n- one', S.get('h'));
  use('n', 'NotebookEdit', { notebook_path: '/w/a.ipynb', new_source: 'print(1)' }); need(S.get('n').diffs[0].hunks[0].lines.join() === '+print(1)', S.get('n'));
  use('t', 'ToolSearch', { query: 'select:X' }); need(S.get('t').hidden, 'housekeeping');
  use('p', 'Write', { file_path: '/home/a/.claude/plans/x.md', content: '# Plan' }); need(S.get('p').hidden, 'the plan is shown as the plan');
  use('l', 'mcp__web__look', {}); answer('l', 'Error: result (112,819 characters across 1,436 lines) exceeds maximum allowed tokens. Output has been saved to /x.txt.\nREQUIREMENTS: you MUST read it', {}, true);
  need(S.get('l').output.endsWith('saved to /x.txt.'), S.get('l'));
  const n = S.items.length; say({ type: 'system', subtype: 'local_command_output', content: 'Compacted' }); need(S.items.length === n, 'told twice');
});

test('claude: work in the background ends when it says so', () => {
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
  end('h', 'completed', '**496**\n\n| a | b |'); end('b', 'failed', 'Background command "Build" failed (exit code 2)'); end('f', 'completed', 'long words');
  need(S.get('h').status === 'done' && S.get('h').output.startsWith('**496**') && S.get('b').status === 'failed' && S.get('b').exit === 2, S.items);
  need(notices().join() === 'Count,Build', notices()); // its name, never its report; and nothing for one that was waited for
  // a plain command that takes some seconds is told of too, by its whole text when it has no description
  const long = `python3 - <<'EOF'\n${'x = 1\n'.repeat(99)}EOF`;
  start('c', 'Bash', { command: long, description: long }, null); end('c', 'completed', long);
  need(notices().length === 2, notices());
  // one that was sent to the background half way is one to tell of, by one line
  start('d', 'Bash', { command: long, description: long }, null);
  say({ type: 'user', uuid: 'u-d', message: { content: [{ type: 'tool_result', tool_use_id: 'd', content: 'x' }] }, tool_use_result: { backgroundTaskId: 't-d' } });
  say({ type: 'system', subtype: 'background_tasks_changed', tasks: [{ task_id: 't-d', description: long, task_type: 'local_bash' }] });
  end('d', 'completed', long);
  need(notices()[2] === "python3 - <<'EOF'" && notices().length === 3 && S.info.tasks[0].name === notices()[2], notices());
});

test('claude: a conversation that begins with a paste or a picture is one to go on with', () => {
  const home = fs.mkdtempSync('/tmp/swarmbox-test-past-');
  try {
    const a = claude({ ...kit, env: { HOME: home } });
    const dir = `${home}/.claude/projects/-w`; fs.mkdirSync(dir, { recursive: true });
    const user = (content, more = {}) => ({ type: 'user', uuid: 'u', message: { content }, ...more });
    const put = (id, ...lines) => fs.writeFileSync(`${dir}/${id}.jsonl`, lines.map((l) => `${JSON.stringify(l)}\n`).join(''));
    const paste = user('\n<pasted_content id="a1">\nBuild the thing\n</pasted_content id="a1">');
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
  } finally { fs.rmSync(home, { recursive: true, force: true }); }
});

test('a request shows what it would do', () => {
  for (const agent of ['claude', 'agy', 'codex', 'copilot', 'opencode', 'grok']) {
    const seen = [];
    fold(`${agent}-actions`, undefined, (S) => { for (const a of S.asks.values()) if (!seen.some((x) => x.id === a.id)) seen.push(a); });
    const [run, , edit, , question] = seen;
    need(/echo hi there/.test(run.command) && run.options[0].role === 'allow' && run.options.at(-1).role === 'deny', [agent, run]);
    need(edit.kind === 'permission' && edit.diffs[0].hunks.length >= 1 && !edit.command, [agent, edit]);
    need(question.questions[0].free && question.questions[0].options.map((o) => o.label).join() === 'Blue,Green', [agent, question]);
  }
});

test('the same log gives the same state and a trimmed log too', () => {
  const fixtures = [
    ['claude-actions', 0.6], ['claude-modes', 0.6], ['agy-actions', 0.6],
    ['codex-actions', 0.6], ['copilot-actions', 0.6], ['opencode-actions', 0.85],
    ['grok-actions', 0.6], ['grok-modes', 0.6],
  ];
  for (const [name, ratio] of fixtures) {
    const lines = read(name);
    const view = (S) => JSON.stringify([S.items.map(({ typing, at, id, ...i }) => Object.entries(i).filter(([, v]) => v != null).sort()), { ...S.info, since: 0 }, [...S.asks]]).replaceAll(/"n\d[^"]*"/g, '');
    const one = view(fold(name, lines));
    need(one === view(fold(name, lines)), `${name}: read twice`);
    const { trim } = adapters[name.split('-')[0]];
    const less = trim(lines);
    const size = (l) => JSON.stringify(l).length;
    need(size(less) < size(lines) * ratio, `${name}: ${size(lines)} to ${size(less)}`);
    need(one === view(fold(name, less)), `${name}: trimmed`);
    need(size(trim(less)) === size(less), `${name}: trimmed twice`);
  }
});

test('grok modes, plan and subagent helper', () => {
  const plans = [];
  const S = fold('grok-modes', undefined, (s) => {
    for (const a of s.asks.values()) if (a.kind === 'plan' && !plans.includes(a)) plans.push(a);
  });
  need(plans.length >= 1 && /The plan/.test(plans[0].text), plans);
  need(plans[0].options.some((o) => o.role === 'plan_keep') && plans[0].options.some((o) => o.role === 'plan_ask'), plans[0].options);
  need(S.items.some((i) => i.parent), 'no subagent step');
  need(S.info.effort === 'low', S.info.effort);
});

test('acp kit extensions: steering, skip replay, config models and custom questions', () => {
  const a = acp({
    command: () => ({ args: [] }), terminal: () => ({ yolo: false, args: [] }), authMethod: () => null,
  });
  const S = new Session('c1', { agent: 'demo', cwd: '/w', mode: 'default' }, a);
  const o = (v) => S.feed({ t: 1, d: 'o', v });
  const i = (m) => S.feed({ t: 1, d: 'i', ...m });
  // 1. initialize without sessionCapabilities.resume + with _meta.steering
  S.feed({ t: 1, d: 'start', v: { resume: { id: 's1', load: false } } });
  S.set('old-1', { type: 'text', text: 'kept from log' });
  i(a.next(S)[0]);
  o({ id: 'initialize#0', result: { protocolVersion: 1, agentCapabilities: { loadSession: true, sessionCapabilities: { list: {} } }, _meta: { steering: { supported: true } }, authMethods: [] } });
  // wake falls back to session/load without wiping and ignores replayed chunks
  const loadReq = a.next(S)[0];
  need(loadReq.v.method === 'session/load', loadReq);
  i(loadReq);
  o({ method: 'session/update', params: { update: { sessionUpdate: 'agent_message_chunk', content: { type: 'text', text: 'replayed noise' } } } });
  o({ id: 'session/load#0', result: { sessionId: 's1', configOptions: [
    { id: 'model', category: 'model', currentValue: 'm1', options: [{ value: 'm1', name: 'M1' }, { value: 'm2', name: 'M2' }] },
    { id: 'effort', category: 'thought_level', currentValue: 'high', options: [{ value: 'low', name: 'Low' }, { value: 'high', name: 'High' }] },
  ] } });
  need(S.items.length === 1 && S.items[0].text === 'kept from log', S.items);
  need(S.info.model === 'm1' && S.info.models.length === 2 && S.info.effort === 'high' && S.info.efforts.includes('low'), S.info);
  // 2. configOption model switch + effort refresh
  const setM = a.setModel(S, 'm2')[0];
  need(setM.v.method === 'session/set_config_option' && setM.v.params.configId === 'model', setM);
  i(setM);
  o({ id: setM.v.id, result: { configOptions: [{ id: 'model', category: 'model', currentValue: 'm2', options: [{ value: 'm1' }, { value: 'm2' }] }, { id: 'effort', category: 'thought_level', currentValue: 'low', options: [{ value: 'low' }] }] } });
  need(S.info.model === 'm2' && S.info.effort === 'low', S.info);
  // 3. _session/steering + promptRequired fallback
  const p1 = a.prompt(S, { id: 'p1', text: 'first' }); i(p1);
  const p2 = a.prompt(S, { id: 'p2', text: 'second' });
  need(p2.v.method === '_session/steering', p2);
  i(p2);
  need(S.get('p2').delivery === 'sent', S.get('p2'));
  o({ id: p2.v.id, result: { outcome: 'promptRequired' } });
  const fallback = a.next(S).find((m) => m.v.method === 'session/prompt');
  need(fallback && fallback.v.id === 'session/prompt#p2', a.next(S));
  // 4. <id>_custom freeform elicitation
  o({ id: 7, method: 'elicitation/create', params: { message: 'Pick', requestedSchema: { properties: { q0: { title: 'Color?', enum: ['Blue', 'Green'], type: 'string' }, q0_custom: { type: 'string' } } } } });
  const ask = [...S.asks.values()][0];
  need(ask.questions.length === 1 && ask.questions[0].free && ask.questions[0].other === 'q0_custom', ask);
  const ans = a.answer(S, ask, { answers: { q0: 'Purple' } });
  need(ans.v.result.content.q0_custom === 'Purple', ans);
});

test('modes, a plan, a helper and a job in the background', () => {
  const plans = [];
  const tasks = new Set();
  const helpers = new Set();
  const S = fold('claude-modes', undefined, (s) => {
    for (const x of s.items) if (x.kind === 'agent' && x.status === 'done') helpers.add(x.output);
    for (const a of s.asks.values()) if (a.kind === 'plan' && !plans.includes(a)) plans.push(a);
    s.info.tasks.forEach((t) => tasks.add(t.name));
  });
  need(/The plan/.test(plans[0].text) && plans[0].options.map((o) => o.role).join() === 'plan_edits,plan_ask,plan_keep', plans);
  need(tasks.has('A slow job') && !S.info.tasks.length, [...tasks]);
  // what a helper in the background answers at once is for the model alone
  need(helpers.size && ![...helpers].some((x) => /internal metadata/.test(x)), [...helpers]);
  need(S.items[0].code === 'cleared' && S.info.cost > 0 && S.info.effort === 'low', S.items[0]);
});

test('a prompt during a turn does not cut the answer that is written', () => {
  // Antigravity ends the first prompt as soon as it has the second, and goes on writing its answer
  const S = session('agy');
  const o = (v) => S.feed({ t: 1, d: 'o', v });
  const chunk = (messageId, text) => o({ method: 'session/update', params: { update: { sessionUpdate: 'agent_message_chunk', messageId, content: { type: 'text', text } } } });
  const p = (id) => S.feed({ t: 1, d: 'i', ...adapters.agy.prompt(S, { id, text: id }) });
  S.feed({ t: 1, d: 'start', v: {} });
  p('one'); chunk('m1', 'Here '); p('two'); o({ id: 'session/prompt#one', result: { stopReason: 'end_turn' } }); chunk('m1', 'it is.');
  need(S.items.map((i) => i.text).join('|') === 'one|Here it is.|two' && S.info.turn && S.get('two').delivery === 'sent' && S.items[1].live, S.items);
  chunk('m2', 'And two.'); need(S.get('two').delivery === 'read' && S.get('two').steered && !S.items[1].live && S.items[3].live, S.items);
  o({ id: 'session/prompt#two', result: { stopReason: 'end_turn' } }); need(!S.info.turn && !S.items[3].live, S.items);
});

// A conversation with an agent that speaks ACP and takes messages during a turn, by hand
function acpTalk(agent) {
  const S = session(agent);
  const o = (v) => S.feed({ t: 1, d: 'o', v });
  const u = (update) => o({ method: 'session/update', params: { update } });
  S.feed({ t: 1, d: 'start', v: {} });
  S.x.steering = agent !== 'agy';
  const over = (id, stopReason = 'end_turn') => o({ id: `session/prompt#${id}`, result: { stopReason } });
  let open = '';
  return {
    S, o, over,
    say: (id) => {
      const during = S.info.turn;
      S.feed({ t: 1, d: 'i', ...adapters[agent].prompt(S, { id, text: id }) });
      if (during && agent === 'agy') over(open); // it ends the prompt before at once
      open = id;
    },
    text: (messageId, text = 'x') => u({ sessionUpdate: 'agent_message_chunk', messageId, content: { type: 'text', text } }),
    think: (messageId) => u({ sessionUpdate: 'agent_thought_chunk', messageId, content: { type: 'text', text: 'hm' } }),
    begin: (id) => u({ sessionUpdate: 'tool_call', toolCallId: id, kind: 'execute', title: id, status: 'in_progress' }),
    end: (id) => u({ sessionUpdate: 'tool_call_update', toolCallId: id, status: 'completed' }),
    at: (id) => `${S.get(id).delivery || 'plain'}${S.get(id).steered ? '+steered' : ''}`,
  };
}

test('a message given during a turn is read at the next request of the agent to its model, not before and not only at the end', () => {
  for (const agent of ['copilot', 'opencode', 'agy']) {
    const c = acpTalk(agent);
    c.say('one'); need(c.at('one') === 'plain', [agent, 'one that begins a turn says nothing']);
    // in the middle of a request: its thought, its words and its tools are still of it
    c.think('h1'); c.say('two'); c.text('m1'); c.text('m1'); c.begin('a'); c.begin('b'); need(c.at('two') === 'sent', [agent, c.at('two')]);
    c.end('a'); c.text('m1'); need(c.at('two') === 'sent', [agent, 'a tool still runs']);
    c.end('b'); need(c.at('two') === 'sent', [agent, 'the tools ended and nothing came']);
    c.text('m2'); need(c.at('two') === 'read+steered', [agent, c.at('two')]);
    // given when the tools had ended already: the request on its way does not have it
    c.begin('d'); c.end('d'); c.say('three'); c.text('m3'); need(c.at('three') === 'sent', [agent, 'the request was on its way']);
    c.think('h4'); need(c.at('three') === 'read+steered', [agent, c.at('three')]);
    c.text('m4'); c.say('four'); c.over(agent === 'agy' ? 'four' : 'one'); need(c.at('four') === 'read+steered', [agent, 'the turn ended well']);
  }
});

test('a message the agent had not read when it was stopped says what becomes of it', () => {
  for (const [agent, how] of [['copilot', 'lost'], ['opencode', 'later'], ['agy', 'later']]) {
    const c = acpTalk(agent);
    c.say('one'); c.text('m1'); c.say('two'); c.over(agent === 'agy' ? 'two' : 'one', 'cancelled');
    need(c.at('two') === how && !c.S.info.turn, [agent, c.at('two')]);
    c.say('three'); need(c.at('two') === how, [agent, 'nobody heard the next one yet']);
    c.text('m2'); need(c.at('two') === (how === 'later' ? 'read' : 'lost') && c.at('three') === 'plain', [agent, c.at('two')]);
  }
  const c = acpTalk('opencode'); // its process ended
  c.say('one'); c.say('two'); c.S.feed({ t: 2, d: 'end', v: { code: 1 } }); need(c.at('two') === 'lost', c.at('two'));
  const d = acpTalk('opencode'); // it refused it
  d.say('one'); d.say('two'); d.o({ id: '_session/steering#two', error: { code: -32603, message: 'no' } }); need(d.at('two') === 'lost' && d.S.info.turn, d.at('two'));
});

test('claude says itself when it reads a message: in the turn, or after a stop', () => {
  for (const stopped of [false, true]) {
    const S = session('claude');
    const i = (v) => S.feed({ t: 1, d: 'i', v });
    const o = (v) => S.feed({ t: 1, d: 'o', v });
    S.feed({ t: 1, d: 'start', v: {} });
    for (const id of ['one', 'two']) i(adapters.claude.prompt(S, { id, text: id }).v);
    need(!S.get('one').delivery && S.get('two').delivery === 'sent', S.items);
    if (stopped) { i(adapters.claude.stop(S)[0].v); o({ type: 'user', uuid: 'x', message: { content: [{ type: 'text', text: '[Request interrupted by user]' }] } }); need(S.get('two').delivery === 'sent', 'it still has it'); }
    o({ type: 'user', uuid: 'two', isReplay: true, message: { content: 'two' } });
    need(S.get('two').delivery === 'read' && Boolean(S.get('two').steered) === !stopped, [stopped, S.get('two')]);
  }
});

test('the answer to a command is not glued to the answer before it', () => {
  const S = session('agy'); S.feed({ t: 1, d: 'start', v: { pid: 1, args: [], resume: null } });
  const piece = (text, messageId) => S.feed({ t: 1, d: 'o', v: { method: 'session/update', params: { update: { sessionUpdate: 'agent_message_chunk', messageId, content: { type: 'text', text } } } } });
  piece('It is ', 'step-3'); piece('done.', 'step-3'); piece('### Session'); piece(' of now');
  need(JSON.stringify(S.items.map((i) => i.text)) === '["It is done.","### Session of now"]', S.items);
});

test('usage is told from the numbers of each agent', async () => {
  const S = session('claude'); S.info.context = { used: 50000, size: 200000 };
  S.info.limit = { unifiedWindows: { five_hour: { utilization: 0.4, resetsAt: Date.now() / 1000 + 7230 } } };
  const r = { session: { total_cost_usd: 1.5, model_usage: { 'claude-x': { inputTokens: 1200, outputTokens: 30, cacheReadInputTokens: 0, costUSD: 1.5 } } }, rate_limits: null };
  const { commands } = adapters.claude;
  const said = await commands.usage(S, '', { ask: async () => r });
  need(/50,000 of 200,000 tokens \(25%\)/.test(said) && /\| 5 hours \| 40% \| 2 h/.test(said) && /claude-x \| 1,200 \| 30/.test(said) && /[$]1.50/.test(said), said);
  const plan = await commands.usage(S, '', { ask: async () => ({ ...r, rate_limits: { seven_day: { utilization: 7, resets_at: null }, extra_usage: { utilization: 1 } } }) });
  need(/\| 7 days \| 7% \| –/.test(plan) && !/5 hours|extra/.test(plan), plan);
  const refuse = (code) => async () => { throw Object.assign(new Error('no'), { code }); };
  need(await commands.usage(S, '', { ask: refuse('refused') }) === null, 'an older one answers its own command');
  need(await commands.usage(S, '', { ask: refuse('login') }).catch((e) => e.code) === 'login', 'hidden');
  fs.mkdirSync('/tmp', { recursive: true });
  const dir = fs.mkdtempSync('/tmp/swarmbox-test-usage-'); const A = session('agy'); A.info.cwd = dir;
  const program = (name, body) => { fs.writeFileSync(`${dir}/${name}`, `#!/bin/sh\n${body}\n`, { mode: 0o755 }); return { cmd: `${dir}/${name}` }; };
  const group = JSON.stringify({ command: { data: { groups: [{ name: 'Gemini Models', buckets: [{ window: '5h', name: 'x', remaining_fraction: 0.45 }] }] } } });
  try {
    const quota = await adapters.agy.commands.usage(A, '', program('one', `echo '${group}'`));
    need(/Gemini Models, 5 hours \| 55% /.test(quota), quota);
    const key = await adapters.agy.commands.usage(A, '', program('two', 'echo "error: not with a key" >&2; exit 2'));
    need(key === 'not with a key', key);
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

test('antigravity tells an error of the provider and its old questions in words of its own', () => {
  const S = session('agy');
  const o = (v) => S.feed({ t: 1, d: 'o', v });
  const update = (u) => o({ method: 'session/update', params: { update: u } });
  const words = (messageId, text) => update({ sessionUpdate: 'agent_message_chunk', messageId, content: { type: 'text', text } });
  S.feed({ t: 1, d: 'start', v: {} });
  S.feed({ t: 1, d: 'i', ...adapters.agy.prompt(S, { id: 'one', text: 'one' }) });
  words('m1', 'I will look.');
  update({ sessionUpdate: 'tool_call', toolCallId: 'q', name: 'ask_question', status: 'in_progress', kind: 'other', title: 'Run ask_question', rawInput: { questions: [{ question: 'Which color?', options: ['Blue'] }] } });
  need(!S.items.some((i) => i.live) && S.get('q').questions[0].text === 'Which color?', S.items); // it writes no more: it waits
  words('m2', '\n⚠ agent executor error: generating and executing: Error 400, Message: refused\n');
  o({ id: 'session/prompt#one', result: { stopReason: 'end_turn' } });
  const last = S.items.at(-1);
  need(last.type === 'notice' && last.level === 'error' && last.text === 'Error 400, Message: refused' && S.info.error === last.text, last);
  S.feed({ t: 1, d: 'i', ...adapters.agy.prompt(S, { id: 'two', text: 'two' }) }); words('m3', 'Better now.');
  need(!S.info.error && S.items.at(-1).type === 'text', S.items);
  words('m4', '\n⚠ Individual quota reached. Resets in 52m25s.\n'); need(S.items.at(-1).type === 'notice' && /^Individual quota/.test(S.info.error), S.items.at(-1));
  words('m5', '⚠ Take care with that file.'); need(S.items.at(-1).type === 'text', S.items.at(-1));
});

test('auto-approve is only given when it was chosen', () => {
  const launch = { yolo: ['--yolo-flag'], mcp: ['--mcp-config', 'x'], context: ['--ctx'], env: {} };
  for (const [agent, check] of [
    ['claude', (cmd) => /--permission-mode bypassPermissions/.test(cmd.args.join(' '))],
    ['agy', (cmd) => /--yolo-flag/.test(cmd.args.join(' '))],
    ['copilot', (cmd) => /--yolo-flag/.test(cmd.args.join(' '))],
    ['grok', (cmd) => /--yolo-flag/.test(cmd.args.join(' '))],
    ['opencode', (cmd) => !/"permission"/.test(cmd.env.OPENCODE_CONFIG_CONTENT)],
  ]) {
    const S = session(agent);
    need(!check(adapters[agent].command(S, launch, null)) && !adapters[agent].terminal(S).yolo, agent);
    S.info.mode = adapters[agent].bypass;
    need(check(adapters[agent].command(S, launch, null)) && adapters[agent].terminal(S).yolo, agent);
  }
  // Codex sets approval policy on turn/start, and yolo only in terminal()
  const C = session('codex');
  need(!adapters.codex.terminal(C).yolo && adapters.codex.prompt(C, { id: 'p1', text: 'hi' }).v.params.approvalPolicy === 'untrusted', 'codex ask');
  C.info.mode = adapters.codex.bypass;
  need(adapters.codex.terminal(C).yolo && adapters.codex.prompt(C, { id: 'p2', text: 'hi' }).v.params.approvalPolicy === 'never', 'codex bypass');
});

test('a closed agent is left with the calls of its servers', () => {
  const profile = { kind: 'closed', instructions: 'Keep the house.', servers: [{ name: 'house', command: '/bin/house', args: [], env: { K: 'v' }, calls: ['look', 'open_door'] }], env: {}, disk: 'own' };
  const files = {};
  const o = { profile, home: { root: '/h', config: '/h/config', work: '/h/work', tmp: '/h/tmp' }, write: (n, t) => { files[n] = t; return `/h/${n}`; }, env: {}, owner: '/nowhere' };
  const c = adapters.claude.closed(session('claude'), o, { id: 'n1' });
  const of = (f) => c.args[c.args.indexOf(f) + 1];
  need(of('--tools') === '' && of('--setting-sources') === '' && of('--permission-mode') === 'dontAsk' && of('--allowedTools') === 'mcp__house__look,mcp__house__open_door', c);
  need(['--strict-mcp-config', '--disable-slash-commands'].every((w) => c.args.includes(w)) && of('--resume') === 'n1' && JSON.parse(of('--settings')).disableAllHooks, c);
  need(JSON.parse(files['config/servers.json']).mcpServers.house.env.K === 'v' && /^Keep the house/.test(files['config/instructions.md']) && c.env.CLAUDE_CONFIG_DIR === '/h/config', files);
  for (const [env, provider] of [[{}, undefined], [{ GEMINI_API_KEY: 'k' }, 'gemini']]) {
    const a = adapters.agy.closed(session('agy'), { ...o, env }, null);
    const s = JSON.parse(files['.gemini/antigravity-cli/settings.json']);
    need(s.permissions.allow.join() === 'mcp(house/look),mcp(house/open_door)' && ['write_file(*)', 'command(*)', 'read_url(*)'].every((w) => s.permissions.deny.includes(w)) && s.allowNonWorkspaceAccess === false && s.modelProvider === provider, s);
    need(a.args.join(' ') === 'acp --add-dir /h/rules' && /Keep the house[^]*`open_door` of `house`/.test(files['rules/AGENTS.md']), a);
  }
});

test('the cost of a conversation adds up over the starts of its agent', () => {
  const S = session('claude');
  const start = { t: 1, d: 'start', v: { pid: 1 } };
  const spent = (usd) => ({ t: 1, d: 'o', v: { type: 'result', subtype: 'success', is_error: false, total_cost_usd: usd } });
  const log = [start, spent(1), spent(2), start, spent(0.5)];
  for (const l of log) S.feed(l);
  need(S.info.cost === 2.5, S.info.cost);
  const T = session('claude');
  for (const l of adapters.claude.trim(log)) T.feed(l);
  need(T.info.cost === 2.5, T.info.cost);
});

test('codex reviews, names a skill and lives without a list of models', () => {
  const a = adapters.codex; const S = session('codex');
  const o = (v) => S.feed({ t: 1, d: 'o', v }); const i = (m) => S.feed({ t: 1, d: 'i', ...m });
  S.feed({ t: 1, d: 'start', v: {} });
  for (const m of a.next(S)) i(m); o({ id: 'initialize#0', result: {} }); for (const m of a.next(S)) i(m); for (const m of a.next(S)) i(m);
  o({ id: 'skills/list#0', result: { data: [{ skills: [{ name: 'greet', description: 'Hi', path: '/s/greet/SKILL.md', enabled: true, scope: 'user' }] }] } });
  o({ id: 'thread/start#0', result: { thread: { id: 't1' }, model: 'm1' } });
  o({ id: 'model/list#0', error: { code: -1, message: 'offline' } });
  need(a.ready(S), 'no list of models, no chat');
  const names = S.info.commands.map((c) => c.name);
  need(names.includes('greet') && names.includes('review') && !names.includes('plan'), names);
  const skill = a.prompt(S, { id: 'p1', text: '/greet Ana' }).v.params.input;
  need(skill[0].text === '/greet Ana' && skill[1].type === 'skill' && skill[1].path === '/s/greet/SKILL.md', skill);
  need(a.prompt(S, { id: 'p2', text: '/review the tests' }).v.params.target.instructions === 'the tests', 'custom');
  const review = a.prompt(S, { id: 'p3', text: '/review' });
  need(review.v.method === 'review/start' && review.v.params.target.type === 'uncommittedChanges', review);
  i(review); need(S.info.turn && S.get('p3').text === '/review', S.items);
  S.info.models = [{ id: 'm2', efforts: ['low', 'medium'], effort: 'medium' }]; S.info.effort = 'xhigh';
  i(a.setModel(S, 'm2')[0]); need(S.info.effort === 'medium', S.info.effort);
  // its screen refuses "untrusted": what asks there is a sandbox that only reads
  need(/-a on-request -s read-only/.test(a.terminal(S).args.join(' ')), a.terminal(S).args);
});

test('opencode auto-approve leaves the user rules and allows what is asked', () => {
  const a = adapters.opencode; const S = session('opencode'); S.feed({ t: 1, d: 'start', v: {} }); S.x.step = 'ready'; S.x.waits = false;
  const launch = { mcp: [], context: [], env: { OPENCODE_CONFIG_CONTENT: '{"instructions":["/c.md"]}' } };
  const config = () => JSON.parse(a.command(S, launch, null).env.OPENCODE_CONFIG_CONTENT);
  need(config().permission['*'] === 'ask' && config().instructions.length === 1, config());
  const asks = (id) => S.feed({ t: 1, d: 'o', v: { id, method: 'session/request_permission', params: { toolCall: { toolCallId: `k${id}`, name: 'shell', kind: 'execute', title: 'ls' },
    options: [{ optionId: 'always', name: 'Always', kind: 'allow_always' }, { optionId: 'once', name: 'Once', kind: 'allow_once' }, { optionId: 'no', name: 'No', kind: 'reject_once' }] } } });
  asks(1); need(S.asks.size === 1 && !a.next(S).length, 'answered for the person');
  S.asks.clear(); S.info.mode = 'bypass';
  need(!('permission' in config()), config());
  asks(2); const [yes] = a.next(S);
  need(!S.asks.size && yes.v.id === 2 && yes.v.result.outcome.optionId === 'once', yes);
  S.feed({ t: 1, d: 'i', ...yes }); need(!a.next(S).length, 'answered twice');
});

test('codex: a question on the way is answered during the turn', () => {
  const a = adapters.codex; const S = session('codex'); S.feed({ t: 1, d: 'start', v: {} }); S.info.nativeId = 't1'; S.x.step = 'ready';
  const o = (method, params) => S.feed({ t: 1, d: 'o', v: { method, params } }); const i = (m) => S.feed({ t: 1, d: 'i', ...m });
  const begin = (id) => o('turn/started', { turn: { id } }); const end = () => o('turn/completed', { turn: { status: 'completed' } });
  const asks = (id, ...questions) => { const item = { type: 'agentMessage', id, text: `words of ${id}`, delivery: 'async', questions };
    o('item/started', { item }); o('item/completed', { item }); return S.asks.get(`a${id}`); };
  const color = { title: 'Color?', options: ['Blue', 'Green'] };
  begin('u1');
  const q = asks('q1', color);
  need(q.kind === 'question' && q.questions[0].options[1].id === 'Green' && S.get('q1').status === 'pending', [q, S.items]);
  const sent = a.answer(S, q, { answers: { 0: 'Green' } });
  need(sent.v.method === 'turn/steer' && sent.v.params.expectedTurnId === 'u1' && sent.v.params.input[0].text === 'Green', sent);
  i(sent); o('item/completed', { item: { type: 'userMessage', id: 'm1', clientId: sent.v.params.clientUserMessageId, content: [{ type: 'text', text: 'Green' }] } });
  need(!S.asks.size && S.get('q1').answers['Color?'] === 'Green' && S.get('q1').status === 'done' && S.items.length === 1, S.items);
  i(a.answer(S, asks('q2', color, { title: 'Name?', options: null }), { answers: { 0: 'Blue', 1: 'Ana' } }));
  need(JSON.stringify(S.get('q2').answers) === '{"Color?":"Blue","Name?":"Ana"}', S.get('q2'));
  i(a.answer(S, asks('q3', color), { option: 'deny' })); need(S.get('q3').status === 'denied' && !S.get('q3').answers, S.get('q3'));
  // a stop answers nothing, and a turn that ended leaves what was asked as words
  const open = asks('q4', color); need(a.stop(S).every((m) => m.v.method === 'turn/interrupt'), a.stop(S));
  const late = a.answer(S, open, { answers: { 0: 'Blue' } });
  end(); need(!S.asks.size && S.get('q4').type === 'text' && S.get('q4').text === 'words of q4', S.get('q4'));
  // an answer that came after the end is the next message, once
  i(late); S.feed({ t: 1, d: 'o', v: { id: late.v.id, error: { code: -1, message: 'no active turn' } } });
  const [next] = a.next(S); need(next.v.method === 'turn/start' && next.v.params.input[0].text === 'Blue', next);
  i(next); need(!a.next(S).length && S.items.at(-1).type === 'user' && S.items.at(-1).text === 'Blue', S.items.at(-1));
  end(); need(!asks('q5', color) && S.get('q5').type === 'text', 'an old conversation asks again');
});

test('back from the terminal the chat keeps what it has and adds what is new', () => {
  const back = (history, before = ['one', '/compact', 'two']) => {
    const S = session('copilot'); S.info.nativeId = 's1';
    before.forEach((text, k) => { S.set(`u${k}`, { type: 'user', text }); S.set(`t${k}`, { type: 'text', text: `kept ${k}` }); });
    S.feed({ t: 1, d: 'place', v: { place: 'terminal', tab: 't1' } }); S.feed({ t: 2, d: 'place', v: { place: 'chat', nativeId: 's1', back: true } });
    S.feed({ t: 3, d: 'start', v: { resume: { id: 's1', load: true } } });
    S.feed({ t: 3, d: 'i', v: { id: 'session/load#0', method: 'session/load', params: {} } });
    for (const [who, text] of history) S.feed({ t: 3, d: 'o', v: { method: 'session/update', params: { update: { sessionUpdate: `${who}_message_chunk`, content: { type: 'text', text } } } } });
    S.feed({ t: 3, d: 'o', v: { id: 'session/load#0', result: { sessionId: 's1' } } });
    return S.items.filter((i) => !i.hidden).map((i) => i.code || i.text).join('|');
  };
  const old = [['user', 'one'], ['agent', 'A1'], ['user', 'two'], ['agent', 'A2']];
  const kept = 'one|kept 0|/compact|kept 1|two|kept 2|to_terminal|';
  need(back(old) === `${kept}to_chat`, back(old));
  const more = back([...old, ['user', 'two'], ['agent', 'A3'], ['user', 'three']]);
  need(more === `${kept}two|A3|three|to_chat`, more);
  const other = back([['user', 'elsewhere'], ['user', 'stopped before'], ['agent', 'A9']]);
  need(other === 'elsewhere|stopped before|A9', other); // another history; two messages with nothing between them stay two
  need(back(old.slice(0, 2)) === `${kept}to_chat`, back(old.slice(0, 2)));
});

test('a history read again tells the answers and a plan sent back', () => {
  const run = (agent, ...list) => {
    const S = session(agent); S.feed({ t: 1, d: 'start', v: {} }); S.x.replay = true;
    for (const u of list) S.feed({ t: 1, d: 'o', v: { method: 'session/update', params: { update: { sessionUpdate: 'tool_call', toolCallId: 'k', ...u } } } });
    return S.get('k');
  };
  const words = (text) => ({ status: 'completed', content: [{ type: 'content', content: { type: 'text', text } }] });
  const meta = (name) => ({ _meta: { 'x.ai/tool': { name } } }); const update = { sessionUpdate: 'tool_call_update' };
  const g = run('grok', { title: 'Ask: Color?', rawInput: { questions: [{ question: 'Color?', options: [] }] }, rawOutput: { UserAnswered: { answers: [{ question: 'Color?', picked: ['Green'] }] } }, ...words('x'), ...meta('ask_user_question') });
  need(g.answers['Color?'] === 'Green', g);
  need(run('grok', { title: 'Plan: Exit', ...words('The user wants to revise the plan.'), ...meta('exit_plan_mode') }).status === 'denied', 'refused plan');
  const c = run('copilot', { title: 'ask_user', kind: 'other', rawInput: { message: 'Color?' } }, { ...update, ...words('User responded: Green') });
  need(c.answers['Color?'] === 'Green', c);
  const o = run('opencode', { name: 'question', title: 'question', kind: 'other', rawInput: { questions: [{ question: 'Color?' }] } }, { ...update, ...words('x'), rawOutput: { metadata: { answers: [['Green']] } } });
  need(o.answers['Color?'] === 'Green', o);
  const patch = run('copilot', { title: 'apply_patch', kind: 'edit', status: 'pending', rawInput: '*** Begin Patch' }, { ...update, status: 'completed',
    content: [{ type: 'diff', path: '/w/a.py', oldText: '', newText: 'x' }], rawOutput: { detailedContent: '--- a/w/a.py\n+++ b/w/a.py\n@@ -1,0 +1,1 @@\n+x\n' } });
  need(patch.kind === 'edit' && patch.diffs[0].path === '/w/a.py', patch);
  const S = session('copilot'); S.feed({ t: 1, d: 'start', v: {} }); const hear = (v) => S.feed({ t: 1, d: 'o', v });
  hear({ method: 'session/update', params: { update: { sessionUpdate: 'tool_call', toolCallId: 'k', title: 'ask_user', kind: 'other', status: 'pending', rawInput: { message: 'Which one?' } } } });
  hear({ id: 5, method: 'elicitation/create', params: { toolCallId: 'k', message: 'Which one?', requestedSchema: { properties: { p: { type: 'string', title: 'Preference', enum: ['Blue'] } } } } });
  S.feed({ t: 1, d: 'i', ...adapters.copilot.answer(S, [...S.asks.values()][0], { answers: { p: 'Blue' } }) });
  need(S.get('k').answers['Which one?'] === 'Blue', S.get('k'));
});

test('codex: a thought with no words is not shown', () => {
  const S = session('codex'); S.feed({ t: 1, d: 'start', v: {} });
  const o = (method, params) => S.feed({ t: 1, d: 'o', v: { method, params } });
  const item = { type: 'reasoning', id: 'r1', summary: [], content: [] };
  o('item/started', { item }); need(S.info.activity === 'thinking', S.info); o('item/completed', { item }); need(!S.items.length, S.items);
  o('item/started', { item: { ...item, id: 'r2' } }); o('item/reasoning/summaryTextDelta', { itemId: 'r2', delta: 'Hm' });
  need(S.get('r2').type === 'thought' && S.get('r2').text === 'Hm', S.items);
});

test('a command that ends with an error failed whatever the agent says of its tool', () => {
  const run = (agent, u) => {
    const S = session(agent); S.feed({ t: 1, d: 'start', v: {} });
    S.feed({ t: 1, d: 'o', v: { method: 'session/update', params: { update: { sessionUpdate: 'tool_call', toolCallId: 'k', kind: 'execute', title: 'x', ...u } } } });
    return S.get('k');
  };
  const words = (text) => ({ content: [{ type: 'content', content: { type: 'text', text } }] });
  const other = (code) => run('agy', { status: 'completed', name: 'run_command', rawOutput: { exit_code: code }, ...words(`Command exited with code ${code}.\n\nCommand output:\nhi\r\n`) });
  need(other(3).status === 'failed' && other(3).exit === 3 && other(3).output === 'hi\r\n', other(3));
  need(other(0).status === 'done' && other(0).exit === 0, other(0));
  const xai = (code, status) => run('grok', { status, rawOutput: { type: 'Bash', exit_code: code }, ...words('hi') });
  need(xai(3, 'completed').status === 'failed' && xai(3, 'completed').exit === 3, xai(3, 'completed'));
  need(xai(0, 'completed').status === 'done' && xai(0, 'in_progress').status === 'running', xai(0, 'in_progress'));
});

test('antigravity lists the conversations of the folder to the second', async () => {
  const tmp = fs.mkdtempSync('/tmp/swarmbox-test-agy-past-');
  const fake = path.join(tmp, 'agy');
  fs.writeFileSync(fake, `#!/usr/bin/env node
const all = [{ sessionId: 'a', cwd: process.cwd(), title: 'One', updatedAt: '2026-12-29T00:56:14Z' }, { sessionId: 'b', cwd: '/other', title: 'Two', updatedAt: '2026-12-29T00:56:15Z' }];
require('readline').createInterface({ input: process.stdin }).on('line', (l) => { const m = JSON.parse(l);
  const page = m.params.cursor ? { sessions: [{ ...all[0], sessionId: 'c' }] } : { sessions: all, nextCursor: 'more' };
  console.log(JSON.stringify({ jsonrpc: '2.0', id: m.id, result: m.method === 'session/list' ? page : {} })); });
`, { mode: 0o755 });
  try {
    const a = agy({ ...kit, env: process.env });
    const dir = fs.realpathSync(tmp);
    const got = await a.past(dir, fake);
    need(got.map((c) => c.id).join() === 'a,c' && got[0].title === 'One' && got[0].at === Date.UTC(2026, 11, 29, 0, 56, 14), got);
    need((await a.past(dir, '/nowhere/agy')).length === 0, 'no program');
  } finally { fs.rmSync(tmp, { recursive: true, force: true }); }
});

test('the transcript for programs', () => {
  const t = transcript(fold('claude-actions'));
  need(/^> run touch no.txt$/m.test(t) && /^\* Bash: touch no.txt \(denied\)$/m.test(t) && /^ {4}\+.*None/m.test(t), t);
  need(transcript(fold('claude-actions'), 5).split('\n').length <= 5, 'not cut');
});

test('a diff is what changed with three lines around', () => {
  const old = Array.from({ length: 30 }, (_, i) => `line ${i}`);
  const now = [...old]; now[4] = 'four'; now.splice(20, 1);
  const h = hunks(old.join('\n'), now.join('\n'));
  need(h.length === 2 && h[0].lines.join('|') === ' line 1| line 2| line 3|-line 4|+four| line 5| line 6| line 7', h);
  need(h[1].oldStart === 18 && h[1].oldLines === 7 && h[1].newLines === 6 && h[1].lines.filter((l) => l[0] === '-').join() === '-line 20', h[1]);
  need(hunks('', 'a\nb').length === 1 && hunks('same', 'same').length === 0, 'edges');
  const t = Date.now(); hunks(Array.from({ length: 20000 }, (_, i) => `a${i}`).join('\n'), Array.from({ length: 20000 }, (_, i) => `b${i}`).join('\n'));
  need(Date.now() - t < 3000, `a whole new file took ${Date.now() - t} ms`);
});

test('a line ends at the newline byte only whatever the pieces', () => {
  const got = []; const r = lineReader((l, n) => got.push([l, n]));
  const all = Buffer.from('a\u2028b\né\n'); for (const b of all) r(Buffer.from([b]));
  need(got.length === 2 && got[0][0] === 'a\u2028b' && got[1][0] === 'é' && got[0][1] + got[1][1] === all.length, got);
});
