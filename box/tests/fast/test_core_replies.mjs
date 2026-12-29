// The last answer of a quiet agent and the links of its answers, read from its own transcript (container/core/replies.mjs, docs/sidebar-order.md).
import test from 'node:test';
import { Replies, cleanReply, lastReply, linksOf } from '../../container/core/replies.mjs';
import { assert, fs, path, tempDir } from '../support/core/kit.mjs';

const J = (records) => records.map((r) => JSON.stringify(r));
const asked = (text) => ({ type: 'user', message: { role: 'user', content: text } });
const said = (text, more = {}) => ({ type: 'assistant', timestamp: '2026-12-11T10:00:00Z', message: { content: [{ type: 'text', text }] }, ...more });
const ev = (type, payload) => ({ type, timestamp: '2026-12-11T10:00:01Z', payload });
const cxAsked = (text) => ev('response_item', { type: 'message', role: 'user', content: [{ type: 'input_text', text }] });
const cxSaid = (text) => ev('response_item', { type: 'message', role: 'assistant', content: [{ type: 'output_text', text }] });
const cxDone = (text) => ev('event_msg', { type: 'task_complete', last_agent_message: text });

test('an answer is the last text after the last prompt, in the transcript of either format', () => {
  const tool = [{ type: 'assistant', message: { content: [{ type: 'tool_use', name: 'Bash' }] } }, { type: 'user', message: { role: 'user', content: [{ type: 'tool_result', content: 'ok' }] } }];
  for (const [records, want] of [
    [[asked('do X'), said('first'), ...tool, said('Done: X.')], 'Done: X.'],
    [[asked('do X'), said('Done.'), asked('now Y')], null], // no answer yet
    [[asked('do X'), said('Done.'), { type: 'user', isMeta: true, message: { content: 'meta' } }, asked('<command-name>/clear</command-name>')], 'Done.'],
    [[asked('do X'), said('Done.'), said('of a subagent', { isSidechain: true })], 'Done.'],
    [[cxAsked('<environment_context>x</environment_context>'), cxAsked('fix'), cxSaid('fixed'), cxDone('Fixed and tested.')], 'Fixed and tested.'],
    [[cxAsked('fix'), cxSaid('looking...'), cxSaid('I fixed it.'), cxAsked('<environment_context>y</environment_context>')], 'I fixed it.'],
    [[cxAsked('fix'), cxSaid('Fixed.'), cxAsked('and the rest?')], null],
  ]) assert.equal((lastReply(J(records)) || { text: null }).text, want);
  assert.deepEqual(lastReply(['not json', '', ...J([asked('a'), said('b')])]), { text: 'b', at: Date.parse('2026-12-11T10:00:00Z') });
});

test('a line of a transcript that is odd is passed over, in either format', () => {
  const odd = ['{', '[]', 'null', '"x"', ...J([
    { type: 'assistant' }, { type: 'assistant', message: 'x' }, { type: 'assistant', message: { content: [null, { type: 'text' }, { type: 'image', text: 'seen' }] } }, { type: 'user', message: null }, { type: 'user', message: { content: [null] } },
    { type: 'event_msg' }, { type: 'event_msg', payload: 'x' }, { type: 'event_msg', payload: { type: 'task_complete', last_agent_message: null } }, { type: 'other', payload: { type: 'task_complete', last_agent_message: 'no' } },
    { type: 'response_item' }, { type: 'response_item', payload: { type: 'reasoning', role: 'assistant', content: 'thinks' } }, { type: 'other', payload: { type: 'message', role: 'user', content: 'no prompt' } },
    { type: 'event_msg', payload: { type: 'token_count', last_agent_message: 'no' } }, { type: 'summary', message: { content: 'no' } },
  ]), undefined, null];
  for (const answer of [said('Done [x](/x).'), cxDone('Done [x](/x).'), cxSaid('Done [x](/x).')]) {
    assert.equal(lastReply([...odd, ...J([answer]), ...odd]).text, 'Done x.');
  }
  assert.deepEqual(linksOf([...odd, ...J([said('[x](/x)'), { type: 'assistant', message: { content: [null, { type: 'text' }] }, x: '](' }]), 'see ](here)', '{ ](']), [{ label: 'x', target: '/x' }]);
  assert.deepEqual([lastReply(odd), lastReply([]), lastReply(undefined), linksOf(undefined)], [null, null, null, []]);
  assert.equal(lastReply(J([{ ...said('no time'), timestamp: 'x' }])).at, 0);
});

test('the marks of Markdown go, and a long answer is cut', () => {
  assert.equal(cleanReply('## Title\n\n**bold** and `code` and [link](http://x)\n\n- one\n- two\n```js\nconst a = 1;\n```'), 'Title\nbold and code and link\n• one\n• two\nconst a = 1;');
  assert.equal(cleanReply('x'.repeat(9000)).length, 4000);
});

test('the links are those of the answers, in order; code and pictures are none', () => {
  const links = linksOf(J([
    asked('[prompt](file:///no.md)'), said('**See:** [a.md](file:///h/a.md) and [**the** `site`](https://x.dev/p_(1)?q=1 "t"), ![img](file:///h/i.png) [rel](docs/x.md)'),
    said('`[code](file:///h/c.md)`\n```\n[fence](file:///h/f.md)\n```\n[a.md](file:///h/b/a.md)'), said('[sub](file:///h/s.md)', { isSidechain: true }), cxSaid('[cx](/h/cx.md)'),
  ]));
  assert.deepEqual(links.map((l) => [l.label, l.target]), [['a.md', 'file:///h/a.md'], ['the site', 'https://x.dev/p_(1)?q=1'], ['a.md', 'file:///h/b/a.md'], ['cx', '/h/cx.md']]);
});

test('whose transcript it is: the one its status line names, else the newest of its folder, and never a file of elsewhere', (t) => {
  const home = fs.realpathSync(tempDir(t));
  const run = path.join(home, 'run');
  const projects = path.join(home, '.claude/projects/-w-a');
  for (const d of [path.join(run, 'tabs'), projects]) fs.mkdirSync(d, { recursive: true });
  const file = path.join(projects, 's.jsonl');
  const bind = (tab, to) => fs.writeFileSync(path.join(run, 'tabs', `${tab}.session.json`), JSON.stringify({ transcript_path: to }));
  fs.writeFileSync(file, `${J([asked('do X'), said('Claude answered. [z](file:///h/z.md)')]).join('\n')}\n`);
  bind('t1', file);
  fs.writeFileSync(path.join(home, 'secret.jsonl'), J([said('secret')]).join('\n'));
  fs.symlinkSync(path.join(home, 'secret.jsonl'), path.join(projects, 'link.jsonl'));
  bind('t2', path.join(projects, 'link.jsonl'));
  const clock = { now: Date.parse('2026-12-11T12:00:00Z') };
  const d = new Date(clock.now);
  const day = path.join(home, '.codex/sessions', String(d.getFullYear()), String(d.getMonth() + 1).padStart(2, '0'), String(d.getDate()).padStart(2, '0'));
  fs.mkdirSync(day, { recursive: true });
  for (const [name, cwd, text, ago] of [['old', '/w/b', 'before the terminal', 3600], ['1', '/w/b', 'Codex answered.', 60], ['2', '/w/b/', 'Codex answered later.', 30], ['3', `${home}/c`, 'whose?', 30]]) {
    const f = path.join(day, `rollout-${name}.jsonl`);
    fs.writeFileSync(f, `${J([ev('session_meta', { cwd }), cxAsked('do'), cxDone(text)]).join('\n')}\n`);
    fs.utimesSync(f, clock.now / 1000 - ago, clock.now / 1000 - ago);
  }
  const agents = {
    claude: { reply: { format: 'claude-jsonl', dir: '.claude/projects', dir_env: 'CLAUDE_CONFIG_DIR' } }, codex: { reply: { format: 'codex-rollout', dir: '.codex/sessions', dir_env: 'CODEX_HOME' } },
    out: { reply: { format: 'claude-jsonl', dir: '../etc', dir_env: '' } }, none: { reply: { format: '', dir: '', dir_env: '' } },
  };
  const replies = (env = {}) => new Replies({ env, home, run, now: () => clock.now, agentOf: (id) => agents[id] || null });
  const row = (tab, agent, dir) => ({ tab, agent, dir, created_ms: clock.now - 600000 });
  const all = [row('t1', 'claude', '/w/a'), row('t2', 'claude', '/w/a'), row('t3', 'codex', '/w/b'), row('t4', 'codex', '~/c'), row('t5', 'codex', '~/c'), row('t6', 'none', '/w/b'), row('t7', 'out', '/w/b'), row('t8', 'gone', '/w/b')];
  const r = replies();
  const texts = () => Object.fromEntries([...r.last(all, all)].map(([k, v]) => [k, v.text]));
  assert.deepEqual(texts(), { t1: 'Claude answered. z', t3: 'Codex answered later.' }, 'two of one agent in one folder: whose it is cannot be told');
  assert.deepEqual(r.links(all[0], all), [{ label: 'z', target: 'file:///h/z.md' }]);
  assert.deepEqual([r.links(all[1], all), r.links(all[7], all)], [[], []]);
  fs.appendFileSync(file, `${J([asked('and now?'), said('Now too.')]).join('\n')}\n`);
  assert.equal(texts().t1, 'Now too.', 'a transcript that changed is read again');
  bind('t3', '/nowhere.jsonl');
  fs.rmSync(path.join(day, 'rollout-2.jsonl'));
  assert.equal(texts().t3, undefined);
  clock.now += 21000;
  assert.equal(texts().t3, 'Codex answered.', 'looked for again after a while');
  const elsewhere = path.join(home, 'config/projects');
  fs.mkdirSync(elsewhere, { recursive: true });
  fs.writeFileSync(path.join(elsewhere, 'e.jsonl'), J([asked('x'), said('From the other folder.')]).join('\n'));
  bind('t1', path.join(elsewhere, 'e.jsonl'));
  assert.equal(replies({ CLAUDE_CONFIG_DIR: path.join(home, 'config') }).last([all[0]], all).get('t1').text, 'From the other folder.');
  assert.equal(replies({ CLAUDE_CONFIG_DIR: 'relative' }).last([all[0]], all).size, 0);
});

test('of a long transcript only the end is read, and never from the middle of a line', (t) => {
  const home = fs.realpathSync(tempDir(t));
  const run = path.join(home, 'run');
  for (const d of [path.join(run, 'tabs'), path.join(home, 'x')]) fs.mkdirSync(d, { recursive: true });
  const file = path.join(home, 'x/a.jsonl');
  const at = (lines) => { fs.writeFileSync(file, lines.join('\n')); fs.writeFileSync(path.join(run, 'tabs/t1.session.json'), JSON.stringify({ transcript_path: file })); return new Replies({ env: {}, home, run, agentOf: () => ({ reply: { format: 'claude-jsonl', dir: 'x' } }) }); };
  const row = { tab: 't1', agent: 'a', dir: '/w', created_ms: 1 };
  assert.equal(at(J([said('first line')])).last([row], [row]).get('t1').text, 'first line', 'the first line of a short one counts');
  const noise = J([{ type: 'other', x: 'y'.repeat(1 << 20) }]);
  assert.equal(at([...J([said('long ago')]), ...noise, ...J([said('now')])]).last([row], [row]).get('t1').text, 'now');
  assert.equal(at([...J([said('long ago')]), ...noise]).last([row], [row]).size, 0);
});

test('an agent whose folder of transcripts is odd has no last answer', (t) => {
  const home = fs.realpathSync(tempDir(t));
  const run = path.join(home, 'me/run');
  fs.mkdirSync(path.join(run, 'tabs'), { recursive: true });
  const file = path.join(home, 'me/a.jsonl');
  fs.writeFileSync(file, J([said('answer')]).join('\n'));
  const texts = (reply, to = file) => {
    fs.writeFileSync(path.join(run, 'tabs/t1.session.json'), JSON.stringify({ transcript_path: to }));
    const row = { tab: 't1', agent: 'a', dir: '/w', created_ms: 1 };
    return new Replies({ env: { ELSEWHERE: '' }, home: `${home}/me/sub`, run, agentOf: () => ({ reply }) }).last([row], [row]).size;
  };
  fs.mkdirSync(`${home}/me/sub/ok`, { recursive: true });
  fs.writeFileSync(`${home}/me/sub/ok/b.jsonl`, J([said('answer')]).join('\n'));
  const inside = `${home}/me/sub/ok/b.jsonl`;
  assert.deepEqual([texts({ format: 'claude-jsonl', dir: 'ok' }, inside), texts({ format: 'claude-jsonl', dir: 'ok', dir_env: 'ELSEWHERE' }, inside)], [1, 1]);
  for (const [reply, to] of [[{ format: 'claude-jsonl', dir: '..' }, file], [{ format: 'claude-jsonl', dir: 'ok/..' }, inside], [{ format: 'claude-jsonl', dir: '/' }, inside], [{ format: '', dir: 'ok' }, inside], [{ format: 'claude-jsonl', dir: 'ok' }, 5], [undefined, inside]]) assert.equal(texts(reply, to), 0, JSON.stringify([reply, to]));
});

test('a rollout is looked for in the days since the terminal began, the newest first, whatever its hour', (t) => {
  const home = fs.realpathSync(tempDir(t));
  const now = new Date(2026, 11, 11, 0, 30).getTime();
  const put = (back, name, cwd, ago) => {
    const d = new Date(now);
    d.setDate(d.getDate() - back);
    const day = path.join(home, 's', String(d.getFullYear()), String(d.getMonth() + 1).padStart(2, '0'), String(d.getDate()).padStart(2, '0'));
    fs.mkdirSync(day, { recursive: true });
    const f = path.join(day, `${name}.jsonl`);
    fs.writeFileSync(f, J([ev('session_meta', { cwd }), cxDone(name)]).join('\n'));
    fs.utimesSync(f, (now - ago) / 1000, (now - ago) / 1000);
  };
  const text = (created) => {
    const row = { tab: 't1', agent: 'a', dir: '/w', created_ms: created };
    const r = new Replies({ env: {}, home, run: home, now: () => now, agentOf: () => ({ reply: { format: 'codex-rollout', dir: 's' } }) });
    return r.last([row], [row]).get('t1')?.text;
  };
  put(1, 'yesterday', '/w', 3600000);
  put(0, 'other', '/elsewhere', 1000);
  assert.deepEqual([text(now - 7200000), text(now - 60000)], ['yesterday', undefined], 'one of before the terminal is not its own');
  put(0, 'older', '/w', 900000);
  put(1, 'going on', '/w', 60000);
  assert.equal(text(now - 7200000), 'going on', 'the one written last, though it began the day before');
  assert.equal(text(undefined), 'older', 'of a terminal whose start is not known, one of today');
});

test('the first answer of a new agent is there at the next look, and a rollout that comes later a moment after', (t) => {
  const home = fs.realpathSync(tempDir(t));
  const run = path.join(home, 'run');
  const clock = { now: Date.parse('2026-12-11T12:00:00Z') };
  const d = new Date(clock.now);
  const day = path.join(home, '.codex/sessions', String(d.getFullYear()), String(d.getMonth() + 1).padStart(2, '0'), String(d.getDate()).padStart(2, '0'));
  for (const p of [path.join(run, 'tabs'), path.join(home, '.claude/projects/p'), day]) fs.mkdirSync(p, { recursive: true });
  const agents = { claude: { reply: { format: 'claude-jsonl', dir: '.claude/projects', dir_env: '' } }, codex: { reply: { format: 'codex-rollout', dir: '.codex/sessions', dir_env: '' } } };
  const r = new Replies({ env: {}, home, run, now: () => clock.now, agentOf: (id) => agents[id] || null });
  const all = [{ tab: 't1', agent: 'claude', dir: '/w/a', created_ms: clock.now }, { tab: 't2', agent: 'codex', dir: '/w/b', created_ms: clock.now }];
  const texts = () => Object.fromEntries([...r.last(all, all)].map(([k, v]) => [k, v.text]));
  assert.deepEqual(texts(), {});
  const file = path.join(home, '.claude/projects/p/s.jsonl');
  fs.writeFileSync(file, `${J([asked('do'), said('First.')]).join('\n')}\n`);
  fs.writeFileSync(path.join(run, 'tabs/t1.session.json'), JSON.stringify({ transcript_path: file }));
  const rollout = path.join(day, 'rollout-1.jsonl');
  fs.writeFileSync(rollout, `${J([ev('session_meta', { cwd: '/w/b' }), cxAsked('do'), cxDone('Second.')]).join('\n')}\n`);
  fs.utimesSync(rollout, clock.now / 1000, clock.now / 1000);
  assert.deepEqual(texts(), { t1: 'First.' });
  clock.now += 3000;
  assert.deepEqual(texts(), { t1: 'First.', t2: 'Second.' });
});
