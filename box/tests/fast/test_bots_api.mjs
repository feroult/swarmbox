// swarmbox-bots as a client uses it: the view of a bot and what changes in it, what can be asked, once each, and what happened while it was away.
import { describe, test } from 'node:test';
import { definitionsIn, stateRootOf } from '../../container/bots/bots.mjs';
import { ask, assert, definition, engine, fold, fs, path, say, serve, sleep, tempDir, until, world } from '../support/bots/kit.mjs';

const S = () => Date.now() / 1000;
const names = (l) => l.map((e) => e.type.slice(4));
const all = async (api) => told(api, (await api.get('/v1')).journal.oldest);
const told = async (api, after) => (await api.get(`/v1/events?after=${after}`)).events;

describe('the bots over their API', { concurrency: 6 }, () => {
test('a bot answers with all that a screen of it shows, each part as the contract has it', async (t) => {
  const now = S();
  const { api } = await world(t, (E) => {
    E.write('sessions.json', { items: [{ id: 'default' }, { id: 'api', name: 'The API', scope: 'repo/api', autonomy: 'auto', created: now - 50 }, { id: 'old', name: 'Old', archived: true, created: now - 90 }] });
    E.write('automations.json', { items: [
      { id: 'a1', kind: 'schedule', state: 'active', name: 'Watch the build', every: 600, next: now + 60, about: 'Looks at the build', asked: 'watch it', prompt: 'look', runs: 2, ok_runs: 2, max_runs: 10, history: [{ run: 1, t: now - 9, state: 'done', summary: 'ok 1', goal: 'g9' }, { run: 2, t: now - 5, state: 'done', summary: 'ok 2', goal: 'g8' }] },
      { id: 'a2', kind: 'trigger', state: 'paused', name: 'On idle', when: 'idle', tab: 't2', paused_by: 'brain_quota', paused_until: now + 500 },
    ] });
    E.write('login.json', '{}');
    E.write('notes/build.md', '# Build\n- run make\n- then test\n');
    E.write('summaries.json', { schema: 1, tabs: { t1: { text: 'It builds.', attention: 'none', at: '2026-01-02T03:04:05Z', trigger: 'stop', state: 'idle' } } });
    E.write(`digests/repos/${'a'.repeat(16)}.json`, { repo: 'app', top: '/home/me/app', base: 'abc123', at: now - 100 });
    E.write(`digests/repos/${'a'.repeat(16)}.md`, 'What app is.');
    E.write('digests/sessions/t1.json', { agent: 'claude', cwd: '/work/app', key: 'a'.repeat(16), repo: 'app', commit: 'abc123', context: true, base: 'abc123', base_at: now - 100, changes: 3, at: now - 20 });
    E.add('system_events.jsonl', { id: 'e1', ts: now - 30, kind: 'notify', text: 'The build is red', level: 'warn', goal: 'g1' });
    E.add('system_events.jsonl', { id: 'e2', ts: now - 20, kind: 'autocontext', phase: 'made', key: 'a'.repeat(16), repo: 'app', top: '/home/me/app' });
    E.goal({ id: 'g1', client_id: 'req_0123456789', text: 'fix the build', state: 'done', started: now - 40, ended: now - 30, summary: 'It is **fixed**.', say: [{ t: now - 35, text: 'Looking at the log first' }], calls: [{ t: now - 36, tool: 'send', args: { tab: 't1', command: 'make' }, ok: true, summary: 'typed' }, { t: now - 31, tool: 'done', args: {}, ok: true }] });
    E.goal({ id: 'g2', session: 'api', source: 'ui', text: '[ui-action lang=pt-BR: Explain]\nexplain the api', state: 'failed', started: now - 20, ended: now - 10, error: 'limit reached', error_code: 'brain_quota', error_until: now + 999 });
  }, tempDir(t));
  const hello = await api.get('/v1');
  assert.deepEqual([hello.main_bot, hello.bots.map((b) => [b.id, b.name, b.state, b.asks])], ['sysop', [['sysop', 'Sysop', 'idle', 0]]]);
  const v = await api.view();
  assert.deepEqual(v.threads.map((x) => [x.id, x.name, x.scope, x.autonomy, x.archived, x.state, x.preview, x.turns]), [
    ['default', 'default', null, null, false, 'idle', 'It is fixed.', ['g1']], ['api', 'The API', 'repo/api', 'auto', false, 'idle', 'explain the api', ['g2']], ['old', 'Old', null, null, true, 'idle', '', []],
  ]);
  const [g1, g2] = v.turns;
  assert.deepEqual([g1.request_id, g1.reply, g1.steps.map((s) => [s.action.name, s.action.args, s.outcome]), g1.asides.map((a) => a.text)], ['req_0123456789', 'It is **fixed**.', [['send', { tab: 't1', command: 'make' }, 'ok']], ['Looking at the log first']]);
  assert.deepEqual([g2.command, g2.text, g2.problem.code, g2.reply], ['Explain', 'explain the api', 'brain_quota', '']);
  const { routines, memory, history, login, repositories, summaries, settings } = v.blocks;
  assert.deepEqual(routines.map((r) => [r.id, r.kind, r.state, r.paused_by, r.history.map((h) => h.repeated)]), [['a1', 'schedule', 'active', null, [false, true]], ['a2', 'trigger', 'paused', 'brain_quota', []]]);
  assert.deepEqual([memory.map((n) => [n.name, n.preview]), history.map((h) => h.kind), login.via, repositories.items.map((r) => [r.name, r.state]), repositories.sessions[0].changed_files], [[['build', '# Build / run make / then test']], ['notify', 'autocontext'], 'saved', [['app', 'ready']], 3]);
  assert.deepEqual([summaries.t1.text, settings.items.length], ['It builds.', 9]);
  assert.equal((await api.get('/v1/bots/sysop/memory/build')).text, '# Build\n- run make\n- then test\n');
  assert.equal((await api.get(`/v1/bots/sysop/repositories?id=${'a'.repeat(16)}`)).text, 'What app is.');
});

test('who starts an agent is told what there is to read first, by whoever writes it, and tells how the agent began', async (t) => {
  const { E, api } = await world(t, null, tempDir(t));
  const commit = 'a'.repeat(40);
  const here = { agent: 'claude', tab: 't1', folder: { root: 'home', path: 'work' }, commit };
  const nothing = { state: 'none', by: null, file: null, repository: '', reason: null };
  E.does = (q) => (q.op === 'context_ask' ? { state: 'writing', file: null, repository: 'app', reason: 'new' } : q.op === 'context_now' ? { state: 'ready', file: `${E.env.HOME}/d/x.md`, repository: 'app', reason: null } : {});
  assert.deepEqual(await api.post('/v1/contexts', ask(here)), { state: 'writing', by: 'Sysop', file: null, repository: 'app', reason: 'new' });
  assert.deepEqual(await api.get(`/v1/contexts?commit=${commit}`), { state: 'ready', by: 'Sysop', file: { root: 'home', path: 'd/x.md' }, repository: 'app', reason: null });
  const began = ask({ ...here, given: true, outcome: 'skipped' });
  assert.deepEqual([(await api.post('/v1/contexts/began', began)).repeated, (await api.post('/v1/contexts/began', began)).repeated], [false, true]);
  assert.deepEqual(E.asked, [{ op: 'context_ask', agent: 'claude', tab: 't1', dir: `${E.env.HOME}/work` }, { op: 'context_now', commit }, { op: 'context_began', agent: 'claude', tab: 't1', dir: `${E.env.HOME}/work`, commit, given: true, outcome: 'skipped' }]);
  await api.bad('GET', '/v1/contexts?commit=../x');
  E.does = null;
  E.refuses = { code: 'off', message: 'it does not write now' };
  assert.deepEqual(await api.post('/v1/contexts', ask(here)), nothing);
  await E.close();
  assert.deepEqual(await api.post('/v1/contexts', ask(here)), nothing);
  assert.equal((await api.post('/v1/contexts/began', ask({ ...here, given: false, outcome: null }))).repeated, false);
});

test('what changes is told in parts, and a client that comes back goes on from where it was', async (t) => {
  const { E, api, listen } = await world(t, null, tempDir(t));
  const ws = await listen();
  ws.follow('bot', { bot_id: 'sysop', after: null }, 'b');
  await ws.until((h) => h.op === 'view');
  const { turn_id: id, cursor } = await api.says('build it');
  assert.equal(fold(ws.of('b').slice(0, 1)).turns.length, 0);
  await until(() => fold(ws.of('b')).turns.some((x) => x.id === id && x.state === 'queued'));
  E.begin(id);
  await until(() => fold(ws.of('b')).bot.state === 'working');
  E.end(id);
  const mine = await until(() => { const v = fold(ws.of('b')); return v.bot.state === 'idle' && v.turns[0].state === 'done' && v; });
  const whole = await api.view();
  assert.deepEqual(mine, whole);
  const back = await listen();
  back.follow('bot', { bot_id: 'sysop', after: cursor }, 'b').follow('bot', { bot_id: 'sysop', after: 'zz:1' }, 'c').follow('bot', { bot_id: 'nobody', after: null }, 'd');
  await back.until((h) => h.id === 'd');
  await back.until((h) => h.id === 'b' && h.op === 'changes' && h.changes.at(-1).cursor === whole.cursor);
  assert.deepEqual([back.of('b').some((h) => h.op === 'view'), back.of('c')[0].op, back.of('d')[0].error.code], [false, 'view', 'not_found']);
});

test('everything that can be asked reaches the engine as it takes it', async (t) => {
  const { E, api } = await world(t, (e) => {
    e.write('sessions.json', { items: [{ id: 'default' }, { id: 'api', name: 'The API' }] });
    e.write('automations.json', { items: [{ id: 'a1', kind: 'schedule', state: 'active', name: 'x' }] });
    e.write('notes/build.md', 'x');
    e.write(`digests/repos/${'b'.repeat(16)}.json`, { repo: 'app', top: e.dir, at: 5 });
  }, tempDir(t));
  E.does = (q) => (q.op === 'session_new' ? { session: 'new-one' } : q.op === 'context_check' ? { need: 'behind', wait: true, changes: 2, at: 5 } : {});
  const web = { client: 'studio', device: null, actor: null };
  const by = (more) => { const b = ask(more); return { request: { ...b.request, author: web }, ...more }; };
  await api.to('threads/default/messages', by({ text: 'a', spoken: true, command: null }));
  await api.to('threads/api/messages', by({ text: 'b', spoken: false, command: { label: 'Why [x]?', language: 'pt-BR' } }));
  await api.to('threads/api/messages', say('c'));
  assert.deepEqual(E.asked.map((q) => [q.source, q.session, q.text]), [['voice', 'default', 'a'], ['ui', 'api', '[ui-action lang=pt-BR: Why [x ?]\nb'], ['cli', 'api', 'c']]);
  E.asked.length = 0;
  assert.equal((await api.to('threads', ask({ name: 'New one', scope: null, autonomy: 'auto' }))).thread_id, 'new-one');
  await api.patch('/v1/bots/sysop/threads/api', ask({ scope: 'repo/x' }));
  await api.to('threads/api/actions', ask({ action: 'stop', turn_id: 'g7' }));
  for (const action of ['stop_all', 'clear', 'archive', 'unarchive']) await api.to('threads/api/actions', ask({ action }));
  await api.to('routines/a1', ask({ action: 'pause' }));
  await api.to('memory/build', ask({ action: 'remove' }));
  await api.to('login', ask({ action: 'code', code: 'secret' }));
  await api.to(`repositories/${'b'.repeat(16)}`, ask({ action: 'rewrite', tab: 't1' }));
  await api.to('summaries/t1', ask({ action: 'write' }));
  assert.deepEqual(E.asked, [
    { op: 'session_new', name: 'New one', scope: 'all', autonomy: 'auto' }, { op: 'session_set', session: 'api', scope: 'repo/x' }, { op: 'stop', session: 'api', goal: 'g7', all: false },
    { op: 'stop', session: 'api', goal: null, all: true }, { op: 'session_clear', session: 'api' }, { op: 'session_archive', session: 'api', archived: true }, { op: 'session_archive', session: 'api', archived: false },
    { op: 'automation', id: 'a1', action: 'pause' }, { op: 'note_remove', name: 'build' }, { op: 'connect', action: 'code', code: 'secret' }, { op: 'context_write', dir: E.dir, tab: 't1' }, { op: 'summarize', tab: 't1' },
  ]);
  assert.deepEqual(await api.get(`/v1/bots/sysop/repositories/check?root=box&path=${encodeURIComponent(E.dir.slice(1))}`), { need: 'behind', waits: true, changed_files: 2, written_at: '1970-01-01T00:00:05.000Z' });
  assert.ok(!fs.readFileSync(path.join(E.dir, 'state/swarmbox/bots/requests.jsonl'), 'utf8').includes('secret'));
});

test('a refusal says why, in the words of the contract', async (t) => {
  const { E, api } = await world(t, (e) => e.write('sessions.json', { items: [{ id: 'default' }, { id: 'old', archived: true }] }), tempDir(t));
  const code = async (...a) => (await api.refused(...a)).code;
  assert.deepEqual([
    await code('threads/none/messages', say('x')), await code('threads/old/messages', say('x')), await code('threads/default/messages', { text: 'x' }), await code('routines/a9', ask({ action: 'pause' })),
    await code('memory/none', ask({ action: 'remove' })), await code('answers', ask({ ask_id: 'p9', decision: 'allow' })), await code('nothing', ask({})), await code('threads/default/nothing', ask({})),
  ], ['not_found', 'archived', 'bad_request', 'not_found', 'not_found', 'already_answered', 'not_found', 'not_found']);
  E.refuses = { ok: false, code: 'queue_full', message: 'the queue is full' };
  const full = await api.refused('threads/default/messages', say('x'));
  assert.deepEqual([full.code, full.retryable], ['queue_full', true]);
  await E.close();
  fs.rmSync(path.join(E.run, 'control.sock'), { force: true });
  const away = await api.refused('threads/default/messages', say('x'));
  assert.deepEqual([away.code, away.retryable], ['unavailable', true]);
});

test('a request is done once, and a turn that waits is answered from any client', async (t) => {
  const { E, api } = await world(t, null, tempDir(t));
  const m = say('once');
  const [a, b] = await Promise.all([api.to('threads/default/messages', m), api.to('threads/default/messages', m)]);
  assert.deepEqual([a.turn_id, E.asked.length, [a.repeated, b.repeated].sort()], [b.turn_id, 1, [false, true]]);
  assert.equal((await api.refused('threads/default/messages', { ...m, text: 'other' })).code, 'request_reused');
  const { cursor } = await api.get('/v1/events');
  E.begin(a.turn_id);
  E.asks(a.turn_id, { id: 'p1' });
  const v = await until(async () => { const x = await api.view(); return x.bot.state === 'waiting' && x; });
  assert.deepEqual([v.bot.asks, v.threads[0].asks[0].mode, v.threads[0].asks[0].text], [1, 'allow', 'rm -r x']);
  assert.equal((await api.refused('answers', ask({ ask_id: 'p1', text: 'yes' }))).code, 'bad_request');
  E.does = () => { fs.rmSync(path.join(E.state, `goals/${a.turn_id}/pending_action.json`)); E.add(`goals/${a.turn_id}/approvals.jsonl`, { approval_id: 'p1', outcome: 'approved', decided_by: 'cli', decided_at: S() }); return {}; };
  assert.deepEqual([(await api.to('answers', ask({ ask_id: 'p1', decision: 'allow' }))).turn_id, E.asked.at(-1).allow, E.asked.at(-1).session], [a.turn_id, true, 'default']);
  E.end(a.turn_id);
  const events = await until(async () => { const l = await told(api, cursor); return l.length === 4 && l; });
  assert.deepEqual([names(events), new Set(events.slice(0, 2).map((e) => e.request_id)), events[2].data.outcome, events[3].data.said], [['turn_started', 'waiting', 'answered', 'turn_ended'], new Set([m.request.id]), 'approved', 'done it']);
});

for (const [decision, outcome] of [['approve', 'allowed'], ['deny', 'cancelled']]) {
  test(`an ask that was answered (${decision}) waits for no one else, though the engine has not read the answer yet`, async (t) => {
    const { E, api } = await world(t, null, tempDir(t));
    const { cursor } = await api.get('/v1/events');
    E.begin('a');
    E.asks('a', { id: 'p1' });
    await until(async () => (await api.view()).bot.asks === 1);
    E.write('goals/a/decision.json', { id: 'p0', decision });
    await sleep(100);
    assert.equal((await api.view()).bot.asks, 1, 'the answer to another ask');
    E.write('goals/a/decision.json', { id: 'p1', decision });
    await until(async () => (await api.view()).bot.asks === 0);
    assert.equal((await api.refused('answers', ask({ ask_id: 'p1', decision: 'allow' }))).code, 'already_answered');
    const events = await until(async () => { const l = await told(api, cursor); return l.length === 3 && l; });
    assert.deepEqual([names(events), events[2].data.outcome], [['turn_started', 'waiting', 'answered'], outcome]);
  });
}

test('what happened while the service was away is told once, in order; what is older than its journal never', async (t) => {
  const dir = tempDir(t);
  const E = await engine(dir);
  t.after(E.close);
  E.goal({ id: 'before', state: 'done', started: 5, ended: 6 });
  let s = await serve(t, E);
  assert.deepEqual(names(await all(s.api)), ['changed']);
  const { cursor } = await s.api.get('/v1/events');
  s.stop();
  await sleep(5);
  E.goal({ id: 'a', state: 'done', started: S(), ended: S() + 0.001, quiet: true, automation: 'a1', source: 'schedule' });
  E.add('system_events.jsonl', { id: 'n1', ts: S() + 0.002, kind: 'notify', text: 'The disk is full', level: 'urgent', goal: 'a' });
  E.begin('b', { started: S() + 0.003 });
  s = await serve(t, E);
  const news = await told(s.api, cursor);
  assert.deepEqual(news.map((e) => [e.type, e.turn_id]), [['bot.turn_started', 'a'], ['bot.turn_ended', 'a'], ['bot.said', 'a'], ['bot.turn_started', 'b']]);
  assert.deepEqual([news[1].data.quiet, news[2].data], [true, { text: 'The disk is full', level: 'urgent' }]);
  s.stop();
  s = await serve(t, E);
  assert.equal((await told(s.api, cursor)).length, 4);
});

test('a bot that is off says why, keeps what it said, and takes nothing', async (t) => {
  const { E, api, bots } = await world(t, (e) => e.goal({ id: 'g1', state: 'done', started: S() - 60, ended: S() - 50 }), tempDir(t)); // well before: no news
  const look = async () => { bots.bots.get('sysop').engine.look(); const { bot, turns } = await api.view(); return [bot.state, bot.installed, bot.problem && bot.problem.code, turns.length]; };
  assert.deepEqual(await look(), ['idle', true, null, 1]);
  E.status({ pid: 0 });
  assert.deepEqual(await look(), ['off', true, 'stopped', 1]);
  E.ran('watch.pid', String(process.pid));
  assert.deepEqual(await look(), ['off', true, 'restarting', 1]);
  E.ran('crashloop', '1');
  assert.deepEqual(await look(), ['off', true, 'crashed', 1]);
  fs.rmSync(E.record); // its command stays on PATH: a shim
  assert.deepEqual(await look(), ['off', false, 'not_installed', 1]);
  assert.deepEqual(names(await all(api)), ['changed', 'changed', 'changed', 'changed', 'changed']);
});

test('no code knows a bot by its name: another name, another folder, two of them, and which one is the main', async (t) => {
  const dir = tempDir(t);
  const major = { id: 'major', name: 'Major Tom', engine: 'goals', service: 'major', blocks: ['conversation', 'approvals'] };
  const definitions = [{ id: 'ground', name: 'Ground', engine: 'goals', service: 'ground', blocks: ['conversation', 'memory'] }, { ...major, main: true }];
  const [A, B] = [await engine(dir, 'major'), await engine(dir, 'ground')];
  t.after(() => Promise.all([A.close(), B.close()]));
  A.goal({ id: 'a1' });
  B.write('notes/x.md', 'x');
  let s = await serve(t, A, { definitions });
  const hello = await s.api.get('/v1');
  assert.deepEqual([hello.main_bot, hello.bots.map((b) => b.name)], ['major', ['Ground', 'Major Tom']]);
  const [a, b] = [await s.api.get('/v1/bots/major'), await s.api.get('/v1/bots/ground')];
  assert.deepEqual([a.turns.length, Object.keys(a.blocks), b.turns.length, Object.keys(b.blocks)], [1, [], 0, ['memory']]);
  assert.equal((await s.api.bad('POST', '/v1/bots/ground/routines/a1', ask({ action: 'pause' }))).code, 'unsupported');
  assert.equal((await s.api.bad('GET', '/v1/bots/major/memory/x')).code, 'unsupported');
  await s.api.patch('/v1', ask({ main_bot: 'ground' }));
  assert.equal((await s.api.bad('PATCH', '/v1', ask({ main_bot: 'nobody' }))).code, 'bad_request');
  s.stop();
  s = await serve(t, A, { definitions });
  assert.equal((await s.api.get('/v1')).main_bot, 'ground');
  await s.api.patch('/v1', ask({ main_bot: null }));
  assert.equal((await s.api.get('/v1')).main_bot, null);
  s.stop();
  fs.rmSync(path.join(A.dir, 'state', 'swarmbox', 'bots', 'main.json'));
  for (const [list, main] of [[[], null], [[major, definitions[0]], 'major']]) {
    s = await serve(t, A, { definitions: list });
    assert.equal((await s.api.get('/v1')).main_bot, main);
    s.stop();
  }
});

test('settings: chosen here over the host over the default, by who read the last ones', async (t) => {
  const { E, api } = await world(t, null, tempDir(t), { env: { SWARMBOX_SYSOP_COUNTDOWN: '9', SWARMBOX_SYSOP_BRAIN: 'codex' } });
  const read = async () => { const { revision, items } = (await api.view()).blocks.settings; return { revision, of: (id) => { const i = items.find((x) => x.id === id); return [i.value, i.from]; } }; };
  const change = (revision, values) => api.patch('/v1/bots/sysop/settings', ask({ revision, values }));
  const wrong = async (revision, values) => (await api.bad('PATCH', '/v1/bots/sysop/settings', ask({ revision, values }))).code;
  const s = await read();
  assert.deepEqual([s.of('countdown'), s.of('brain'), s.of('autonomy')], [[9, 'host'], ['codex', 'host'], ['full-auto', 'default']]);
  await change(s.revision, { countdown: 2, autoname: false, max_seconds: 0 });
  const n = await read();
  assert.deepEqual([n.of('countdown'), n.of('autoname'), n.of('max_seconds')], [[2, 'box'], [false, 'box'], [0, 'box']]);
  assert.equal(await wrong(s.revision, { countdown: 3 }), 'changed_meanwhile');
  for (const v of [{ countdown: 31 }, { countdown: '3' }, { autonomy: 'odd' }, { max_seconds: 5 }, { model: 'a b' }, { nothing: 1 }]) assert.equal(await wrong(n.revision, v), 'bad_request');
  await change(n.revision, { countdown: null });
  assert.deepEqual([(await read()).of('countdown'), JSON.parse(fs.readFileSync(path.join(E.state, 'config.json'))).autoname], [[9, 'host'], false]);
  E.write('config.json', '{"countdown":');
  assert.equal(await wrong((await read()).revision, { countdown: 3 }), 'damaged_file');
});

test('a turn being written reaches who watches, word by word and from its beginning; the engine is told that somebody does', async (t) => {
  const { E, listen } = await world(t, (e) => { e.begin('g1'); e.live('g1', { type: 'reply.delta', block: 1, text: 'Hel' }, { type: 'reply.delta', block: 1, text: 'lo' }); }, tempDir(t));
  const watched = () => { try { return JSON.parse(fs.readFileSync(path.join(E.run, 'watching.json'))).until > S(); } catch (_) { return false; } };
  assert.equal(watched(), false);
  const ws = await listen();
  ws.follow('live', { bot_id: 'sysop' }, 'l');
  const first = await ws.until((h) => h.op === 'live');
  assert.deepEqual([first.whole, first.turn_id, first.events.map((e) => e.data)], [true, 'g1', [{ block: 1, text: 'Hello' }]]);
  assert.ok(watched());
  E.live('g1', { type: 'reply.delta', block: 1, text: ' there' }, { type: 'call', id: 1, fn: 'send', args: { tab: 't1', command: 'ls' } }, { type: 'unheard_of', x: 1 });
  await ws.until((h) => h.op === 'live' && h.events.some((e) => e.type === 'call'));
  const later = ws.of('l').slice(1).flatMap((h) => { assert.equal(h.whole, false); return h.events; });
  assert.deepEqual(later.map((e) => [e.type, e.data]), [['reply.delta', { block: 1, text: ' there' }], ['call', { id: 1, action: { name: 'send', args: { tab: 't1', command: 'ls' } } }]]);
  const two = await listen();
  two.follow('live', { bot_id: 'sysop' }, 'l');
  assert.equal((await two.until((h) => h.op === 'live')).events[0].data.text, 'Hello there');
  ws.close();
  two.close();
  await until(() => !watched(), 'nobody watches');
});

test('an address that is none is refused, and one that says no text or no folder is told so', async (t) => {
  const { E, api } = await world(t, null, tempDir(t));
  const code = async (method, where, body) => (await api.bad(method, `/v1${where}`, body)).code;
  const context = ask({ agent: 'claude', tab: 't1', folder: { root: 'home', path: '' }, commit: 'a'.repeat(40) });
  for (const where of ['/else', '/else/sysop', '/bots', '/bots/sysop/else', '/bots/sysop/else/check?root=home', '/bots/sysop/repositories/else', '/contexts/else', `/contexts/began?commit=${'a'.repeat(40)}`]) assert.equal(await code('GET', where), 'not_found', where);
  for (const [method, where] of [['POST', ''], ['PATCH', '/contexts'], ['POST', '/contexts/else'], ['POST', '/contexts/began/more'], ['POST', '/bots']]) assert.equal(await code(method, where, context), 'not_found', `${method} ${where}`);
  for (const where of ['/contexts', '/bots/sysop/repositories', '/bots/sysop/repositories?id=../x', '/bots/sysop/repositories?tab=../x', '/bots/sysop/repositories/check?path=x', '/bots/sysop/repositories/check?root=else', '/bots/sysop/repositories/check?root=box&path=/etc', '/bots/sysop/repositories/check?root=home&path=a/../../x']) assert.equal(await code('GET', where), 'bad_request', where);
  assert.equal(await code('GET', `/bots/sysop/repositories?id=${'0'.repeat(16)}`), 'not_found');
  assert.deepEqual(E.asked, []);
  E.does = () => ({ need: 'none', wait: false, changes: 0, at: null });
  fs.mkdirSync(path.join(E.env.HOME, 'work'), { recursive: true });
  for (const commit of ['0'.repeat(40), `${'a'.repeat(40)}${'0'.repeat(24)}`]) { await api.get(`/v1/contexts?commit=${commit}`).catch(() => {}); assert.equal(E.asked.at(-1).commit, commit); }
  for (const [q, dir] of [['root=home', E.env.HOME], ['root=home&path=work', path.join(E.env.HOME, 'work')]]) { await api.call('GET', `/v1/bots/sysop/repositories/check?${q}`).catch(() => {}); assert.equal(path.resolve(E.asked.at(-1).dir), dir); }
});

test('a folder with a whole definition is a bot, once; any other is left out, and the log says which', (t) => {
  const dir = tempDir(t);
  const good = { id: 'one', name: 'One', engine: 'goals', service: 'one', blocks: [] };
  const all = { a: good, b: { ...good, name: 'the same again' }, c: { ...good, id: 'Bad Id' }, d: { ...good, id: 'no-name', name: '' }, e: { ...good, id: 'no-engine', engine: 'else' }, f: { ...good, id: 'no-blocks', blocks: null }, g: { ...good, id: undefined }, h: { ...good, id: 'z', name: 'Two' }, plain: null };
  for (const [name, o] of Object.entries(all)) { fs.mkdirSync(path.join(dir, name)); if (o) fs.writeFileSync(path.join(dir, name, 'bot.json'), JSON.stringify(o)); }
  const lines = [];
  assert.deepEqual(definitionsIn(dir, (l) => lines.push(l)).map((d) => d.name), ['One', 'Two']);
  assert.deepEqual(lines.map((l) => path.basename(l.split(':')[0])), ['b', 'c', 'd', 'e', 'f', 'g']);
});

test('what the bots keep is in the folder of the box, else in that of the user', () => {
  const all = [{ SB_STATE_DIR: '/s', HOME: '/h' }, { XDG_STATE_HOME: '/x', HOME: '/h' }, { XDG_STATE_HOME: 'x', HOME: '/h' }, { HOME: '/h' }];
  assert.deepEqual(all.map(stateRootOf), ['/s', '/x/swarmbox', '/h/.local/state/swarmbox', '/h/.local/state/swarmbox']);
});

test('of several bots the main one writes what an agent reads first when it does, or else the first that does', async (t) => {
  const dir = tempDir(t);
  const writes = { blocks: ['conversation', 'repositories'] };
  const [A, B, C] = [await engine(dir, 'a'), await engine(dir, 'b'), await engine(dir, 'c')];
  t.after(() => Promise.all([A, B, C].map((e) => e.close())));
  for (const e of [B, C]) e.does = () => ({ state: 'writing', file: null, repository: 'app', reason: 'new' });
  const { api } = await serve(t, A, { definitions: [definition('a', 'A', { main: true }), definition('b', 'B', writes), definition('c', 'C', writes)] });
  const by = async () => (await api.get(`/v1/contexts?commit=${'a'.repeat(40)}`)).by;
  const main = async () => (await api.get('/v1')).bots.filter((b) => b.main).map((b) => b.id);
  assert.deepEqual([await main(), await by()], [['a'], 'B']);
  await api.patch('/v1', ask({ main_bot: 'c' }));
  assert.deepEqual([await main(), await by()], [['c'], 'C']);
});

test('what waits for a person in one bot is not said to be over by another, also after a restart', async (t) => {
  const dir = tempDir(t);
  const [A, B] = [await engine(dir, 'a'), await engine(dir, 'b')];
  t.after(() => Promise.all([A.close(), B.close()]));
  const definitions = [definition('a', 'A'), definition('b', 'B', { blocks: ['conversation', 'routines'] })];
  let s = await serve(t, A, { definitions });
  A.begin('g1');
  A.asks('g1', { id: 'p1' });
  await until(async () => (await s.api.get('/v1/bots/a')).bot.asks === 1);
  const count = (await all(s.api)).length;
  s.stop();
  B.write('automations.json', { items: [{ id: 'r1', kind: 'schedule', state: 'active', name: 'x', every: 60, next: S() + 60 }] });
  s = await serve(t, A, { definitions });
  assert.deepEqual([names(await all(s.api)).filter((n) => n === 'answered'), (await all(s.api)).length], [[], count]);
  assert.deepEqual(s.bots.needs().map((n) => [n.turns.map((x) => x.state), n.routines.map((r) => r.id)]), [[['waiting'], []], [[], ['r1']]], 'what the box is kept awake for');
});
});
