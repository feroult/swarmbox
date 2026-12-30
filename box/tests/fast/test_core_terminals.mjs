// swarmbox-core and the terminals: sessions that swarmbox-tabs holds, without herdr-core and without the Chat engine.
import { test } from 'node:test';
import { Journal, pageOf } from '../../container/api/journal.mjs';
import { agentsIn, ask, assert, doing, fakeTabs, fs, opening, path, say, serve, tempDir, until } from '../support/core/kit.mjs';

async function world(t, more = {}) {
  const dir = more.dir || tempDir(t);
  const tabs = more.tabs || fakeTabs();
  const C = await serve(t, dir, { tabs, ...more, env: { SWARMBOX_AGENTS_CMD: agentsIn(dir), ...more.env } });
  return { dir, tabs, ...C };
}
const terminal = (more) => opening({ view: 'terminal', ...more });
const names = (l) => l.map((e) => e.type.slice(8));
const all = async (api, c) => (await api.get(`/v1/events?after=${c}`)).events;
const list = async (api) => (await api.get('/v1/sessions')).sessions;

test('a terminal is opened, told, renamed, written to and closed', async (t) => {
  const { api, tabs, home } = await world(t);
  const c = (await api.get('/v1/sessions')).cursor;
  const r = await api.post('/v1/sessions', terminal({ title: 'Mine' }));
  const id = r.session.id;
  assert.deepEqual([r.session.agent, r.session.view, r.session.title, r.session.opened_by.client], ['demo', 'terminal', 'Mine', 'cli']);
  assert.deepEqual(tabs.ran[0], ['open', '--cwd', home, '--agent', 'demo', '--title', 'Mine', '--label', `swarmbox.session=${id}`]);
  assert.equal(r.session.state, 'starting');
  assert.deepEqual((({ code, retryable }) => [code, retryable])(await api.bad('POST', `/v1/sessions/${id}/messages`, say('too soon'))), ['busy', true]);
  tabs.set('t1', { state: 'idle' });
  const m = await api.act(id, 'messages', say('/clear'));
  assert.deepEqual(tabs.ran.at(-1), ['send', 't1', '--run', '-', '--slash', '--agent', '--queue', '/clear']);
  tabs.set('t1', { state: 'working' });
  tabs.set('t1', { state: 'blocked', msg: 'Allow?' });
  tabs.set('t1', { state: 'working' });
  tabs.set('t1', { state: 'done' });
  assert.equal((await api.good('PATCH', `/v1/sessions/${id}`, ask({ title: ' Ot\u202eher\u200b\n' }))).session.title, 'Other');
  assert.equal((await api.bad('PATCH', `/v1/sessions/${id}`, ask({ title: '\u202e\u200b' }))).code, 'bad_request');
  await api.act(id, 'actions', doing('close'));
  const l = await all(api, c);
  assert.deepEqual(names(l), ['opened', 'changed', 'turn_started', 'waiting', 'answered', 'turn_ended', 'changed', 'closed']);
  assert.deepEqual((({ state, asks, revision }) => [state, asks, revision])(l.at(-1).data.session), ['closed', 0, l.length]);
  assert.deepEqual([l[2].data.message, l[3].data.ask.title, l[4].data.ask_id], [m.message_id, 'Allow?', l[3].data.ask.id]);
  assert.deepEqual([3, 4].map((i) => l[i].data.session.waits_for), ['Allow?', null]);
  assert.deepEqual(await list(api), []);
});

test('a message to a terminal: only when idle, at once, or not at all', async (t) => {
  const { api, tabs } = await world(t);
  const { session: { id } } = await api.post('/v1/sessions', terminal());
  tabs.set('t1', { state: 'working' });
  assert.equal((await api.bad('POST', `/v1/sessions/${id}/messages`, say('x', { when: 'if_idle' }))).code, 'busy');
  assert.equal((await api.bad('POST', `/v1/sessions/${id}/messages`, say('x', { when: 'idle' }))).code, 'unsupported');
  await api.act(id, 'actions', doing('stop'));
  assert.deepEqual(tabs.ran.at(-1), ['send', 't1', '--input', '{Esc}']);
  tabs.set('t1', { state: 'idle' });
  const n = tabs.ran.length;
  await api.act(id, 'actions', doing('stop')); // nothing to stop: no key is sent to a prompt
  assert.equal(tabs.ran.length, n);
  await api.act(id, 'messages', say('x', { when: 'idle' }));
  const pictures = ask({ content: { text: 'x', images: [{ mime: 'image/png', data: 'AAAA' }] }, when: 'now' });
  assert.equal((await api.bad('POST', `/v1/sessions/${id}/messages`, pictures)).code, 'unsupported');
  assert.equal((await api.bad('GET', `/v1/sessions/${id}/conversation`)).code, 'unsupported');
  assert.equal((await api.bad('PATCH', `/v1/sessions/${id}`, ask({ model: 'm' }))).code, 'unsupported');
  tabs.fails = Object.assign(new Error('nothing answers'), { code: 'no_session' });
  assert.deepEqual((({ code, retryable }) => [code, retryable])(await api.bad('POST', `/v1/sessions/${id}/messages`, say('y'))), ['unavailable', true]);
});

test('a plain shell is a session: a command begins it, stop is ctrl-c, it has no chat', async (t) => {
  const { api, tabs } = await world(t);
  const { session: s, message_id: none } = await api.post('/v1/sessions', terminal({ agent: null, message: { text: 'make', images: [] } }));
  assert.equal(none, null); // a command is no message: nothing will name it again
  assert.deepEqual([s.agent, tabs.ran.at(-1)], [null, ['send', 't1', '--run', '-', 'make']]);
  await api.act(s.id, 'actions', doing('stop'));
  assert.deepEqual(tabs.ran.at(-1), ['send', 't1', '--input', '{C-c}']);
  assert.equal((await api.bad('POST', `/v1/sessions/${s.id}/actions`, doing('to_chat'))).code, 'unsupported');
  assert.equal((await api.bad('POST', `/v1/sessions/${s.id}/actions`, doing('unqueue', { message_id: 'msg_00000000000000000000000000' }))).code, 'unsupported');
});

test('a shell is at work while a command runs in it, and a dialog read from the screen is what its agent waits for', async (t) => {
  const { api, tabs } = await world(t);
  const { session: s } = await api.post('/v1/sessions', terminal({ agent: null }));
  const { cursor } = await api.get('/v1/sessions');
  const held = api.get(`/v1/events?after=${cursor}&wait_s=20`);
  tabs.rows[0].runs = true;
  tabs.change();
  const page = await held;
  assert.deepEqual([names(page.events), page.events[0].data.session.state], [['turn_started'], 'working']);
  delete tabs.rows[0].runs;
  tabs.change();
  assert.deepEqual(names((await api.get(`/v1/events?after=${page.cursor}&wait_s=20`)).events), ['turn_ended']);
  Object.assign(tabs.rows[0], { agent: 'demo', asks: 'rm -rf x · Do you want to proceed?' });
  tabs.set('t1', { state: 'blocked' });
  await until(async () => (await list(api))[0].waits_for === 'rm -rf x · Do you want to proceed?');
});

test('a page of events with nothing new is held for the time that was asked, and is then empty', async (t) => {
  const journal = new Journal(tempDir(t));
  t.mock.timers.enable({ apis: ['setTimeout'] });
  let page = null;
  const came = pageOf(journal, new URLSearchParams({ after: journal.cursor(), wait_s: '2' })).then((p) => { page = p; });
  t.mock.timers.tick(1999);
  await new Promise((ok) => { setImmediate(ok); });
  assert.equal(page, null);
  t.mock.timers.tick(1 + 20);
  t.mock.timers.tick(20); // and what comes together with it
  await came;
  assert.deepEqual([page.events, journal.watchers.size], [[], 0]);
});

test('a terminal nobody opened here is a session too, and its name stays across a restart', async (t) => {
  const w = await world(t);
  w.tabs.row({ agent: 'demo', dir: '~/work' });
  w.tabs.change();
  const [s] = await until(async () => { const l = await list(w.api); return l.length && l; });
  assert.deepEqual([s.opened_by, s.folder, s.title], [null, { root: 'home', path: 'work' }, 'n1']);
  const { cursor } = await w.api.get('/v1/sessions');
  w.kill();
  const again = await world(t, { dir: w.dir, tabs: w.tabs });
  assert.deepEqual(await list(again.api), [s]);
  assert.deepEqual(await all(again.api, cursor), []);
  // the same address of another life of herdr-core is another terminal
  w.tabs.rows = [];
  w.tabs.made = 0;
  w.tabs.row({ agent: 'demo', dir: '~/work', created_ms: 5 });
  w.tabs.change();
  const [n] = await until(async () => { const l = await list(again.api); return l.length === 1 && l[0].id !== s.id && l; });
  assert.deepEqual(names(await all(again.api, cursor)), ['opened', 'closed']);
  assert.deepEqual([n.id === s.id, n.created_at], [false, '1970-01-01T00:00:00.005Z']);
});

test('a list taken before a newer one changes nothing', async (t) => {
  const { api, tabs, core } = await world(t);
  const old = await tabs.now();
  const { session: { id } } = await api.post('/v1/sessions', terminal());
  core.sessions.then(() => core.sessions.sawTabs(old));
  await core.sessions.queue;
  assert.equal((await api.session(id)).state, 'starting');
});

test('a stuck agent is said once, and that it moves again', async (t) => {
  const { api, tabs } = await world(t);
  const { session: { id } } = await api.post('/v1/sessions', terminal());
  tabs.set('t1', { state: 'working' });
  const { cursor } = await api.get('/v1/sessions');
  tabs.rows[0].stuck = { since_ms: 1767000000000, idle_s: 700 };
  tabs.change(); tabs.change();
  delete tabs.rows[0].stuck;
  tabs.change();
  const l = await until(async () => { const x = (await all(api, cursor)).slice(-2); return x.length === 2 && x; });
  assert.deepEqual(names(l), ['stuck', 'changed']);
  assert.equal(l[0].data.since, '2025-12-29T09:20:00.000Z');
  assert.equal((await api.session(id)).stuck_since, null);
});

test('opened in a worktree of its own; a worktree nobody uses does not stay', async (t) => {
  const dir = tempDir(t);
  const wt = path.join(dir, 'wt');
  const log = path.join(dir, 'log');
  fs.writeFileSync(wt, `#!/bin/sh\necho "$*" >> ${log}\n[ "$3" = --base ] && [ "$4" = nowhere ] && { echo '{"err":"bad_ref","msg":"no such base"}'; exit 1; }\necho '{"ok":true,"path":"${dir}/home","branch":"sb/x","base":"main","repo_root":"/r"}'\n`, { mode: 0o755 });
  const { api, tabs, home } = await world(t, { dir, env: { SWARMBOX_CORE_WORKTREE_CMD: wt } });
  const { session: s } = await api.post('/v1/sessions', terminal({ worktree: { base: null } }));
  assert.deepEqual([s.worktree.branch, s.worktree.base, /^wt_/.test(s.worktree.id)], ['sb/x', 'main', true]);
  assert.equal((await api.bad('POST', '/v1/sessions', terminal({ worktree: { base: 'nowhere' } }))).message, 'no such base');
  tabs.fails = Object.assign(new Error('no'), { code: 'no_session' });
  assert.equal((await api.bad('POST', '/v1/sessions', terminal({ worktree: { base: 'main' } }))).code, 'unavailable');
  // the terminal is there, though its command did not arrive: it keeps its folder
  tabs.fails = null;
  const run = tabs.run;
  tabs.run = async (args, stdin) => { if (args[0] === 'send') throw Object.assign(new Error('no'), { code: 'no_session' }); return run(args, stdin); };
  assert.equal((await api.bad('POST', '/v1/sessions', terminal({ agent: null, message: { text: 'make', images: [] }, worktree: { base: 'last' } }))).code, 'unavailable');
  assert.deepEqual(fs.readFileSync(log, 'utf8').trim().split('\n'), [`create ${home}`, `create ${home} --base nowhere`, `create ${home} --base main`, `remove ${home}`, `create ${home} --base last`]);
});

test('without the Chat engine the terminals work and a chat is unavailable', async (t) => {
  const { api } = await world(t);
  assert.deepEqual((await api.get('/v1')).agents[0].views, ['terminal']);
  assert.deepEqual((({ code, retryable }) => [code, retryable])(await api.bad('POST', '/v1/sessions', opening())), ['unavailable', true]);
  assert.equal((await api.bad('POST', '/v1/sessions', terminal({ model: 'm' }))).code, 'unsupported');
});

test('a message typed when the box fell is not typed again: nobody knows whether it arrived', async (t) => {
  const w = await world(t);
  const { session: { id } } = await w.api.post('/v1/sessions', terminal());
  w.tabs.set('t1', { state: 'idle' });
  const body = say('once');
  w.tabs.run = () => new Promise(() => {}); // it never comes back
  const lost = w.api.act(id, 'messages', body).catch(() => 'cut');
  await until(() => w.core.requests.get(body.request.id));
  w.kill();
  assert.equal(await lost, 'cut');
  const again = await world(t, { dir: w.dir, tabs: Object.assign(fakeTabs(), { rows: w.tabs.rows }) });
  assert.equal((await again.api.bad('POST', `/v1/sessions/${id}/messages`, body)).code, 'outcome_unknown');
});

test('a terminal opened or closed when the box fell is found again: asked again, nothing is done twice', async (t) => {
  let w = await world(t);
  const fall = async (cmd, call) => { // what was asked is done, and the core falls before it hears so
    const { run } = w.tabs;
    let did;
    const done = new Promise((ok) => { did = ok; });
    w.tabs.run = async (args, stdin) => { await run(args, stdin); if (args[0] !== cmd) return {}; did(); return new Promise(() => {}); };
    const lost = call().catch(() => 'cut');
    await done;
    w.kill();
    assert.equal(await lost, 'cut');
    w = await world(t, { dir: w.dir, tabs: Object.assign(fakeTabs(), { rows: w.tabs.rows, made: w.tabs.made }) });
  };
  const opens = terminal({ agent: null, message: { text: 'make', images: [] } });
  await fall('open', () => w.api.post('/v1/sessions', opens));
  const r = await w.api.post('/v1/sessions', opens);
  assert.deepEqual([r.message_id, r.repeated, w.tabs.ran, (await list(w.api)).map((s) => s.id)], [null, false, [], [r.session.id]]);
  const closes = doing('close');
  await fall('close', () => w.api.act(r.session.id, 'actions', closes));
  await until(async () => !(await list(w.api)).length, 'the end of the session');
  const c = await w.api.act(r.session.id, 'actions', closes);
  assert.deepEqual([c.session.id, c.repeated, w.tabs.ran], [r.session.id, false, []]);
});

test('a terminal that could not be closed goes on being told', async (t) => {
  const { api, tabs } = await world(t);
  const { session: { id } } = await api.post('/v1/sessions', terminal());
  tabs.fails = Object.assign(new Error('no'), { code: 'no_session' });
  assert.equal((await api.bad('POST', `/v1/sessions/${id}/actions`, doing('close'))).code, 'unavailable');
  tabs.set('t1', { state: 'working' });
  assert.equal((await api.session(id)).state, 'working');
});

test('the list comes in pages that name one moment', async (t) => {
  const { api, tabs } = await world(t);
  for (let i = 0; i < 205; i++) tabs.row({ created_ms: 1767000000000 + (i % 7) });
  tabs.change();
  await until(async () => (await list(api)).length === 200);
  const a = await api.get('/v1/sessions');
  tabs.rows.splice(3, 1);
  tabs.change();
  await until(async () => (await api.get('/v1/events?after=' + a.cursor)).events.length === 1);
  const b = await api.get(`/v1/sessions?page=${encodeURIComponent(a.next)}`);
  assert.deepEqual([b.cursor, b.next, b.sessions.length, new Set([...a.sessions, ...b.sessions].map((s) => s.id)).size], [a.cursor, null, 5, 205]);
  tabs.rows = [];
  tabs.change();
  await until(async () => (await list(api)).length === 0);
  assert.deepEqual((await api.get(`/v1/sessions?page=${encodeURIComponent(a.next)}`)).sessions, []);
  const first = await api.get(`/v1/events?after=${a.cursor}&limit=1`);
  const rest = await api.get(`/v1/events?after=${first.cursor}`);
  assert.deepEqual([first.events.length, first.more, rest.events.length, rest.more], [1, true, 204, false]);
  assert.deepEqual((({ events, more, reset }) => [events, more, reset])(await api.get('/v1/events?after=zzz:1')), [[], false, 'other_journal']);
  assert.equal((await api.bad('GET', '/v1/sessions?page=x')).code, 'bad_request');
});

test('a terminal closed while it waited for an answer says that it closed, not that somebody answered', async (t) => {
  const { api, tabs } = await world(t);
  const { session: { id } } = await api.post('/v1/sessions', terminal());
  tabs.set('t1', { state: 'blocked', msg: 'Allow?' });
  const c = (await api.get('/v1/sessions')).cursor;
  const run = tabs.run;
  tabs.run = async (args, stdin) => { if (args[0] === 'close') tabs.set('t1', { state: 'idle' }); return run(args, stdin); };
  await api.act(id, 'actions', doing('close'));
  assert.deepEqual(names(await all(api, c)), ['closed']);
});

test('a message the agent did not take is not said to be delivered', async (t) => {
  const { api, tabs } = await world(t);
  const { session: { id } } = await api.post('/v1/sessions', terminal());
  tabs.set('t1', { state: 'idle' });
  const run = tabs.run;
  tabs.run = async (args, stdin) => ({ ...await run(args, stdin), verified: false }); // a question of the agent's own is on the screen
  assert.equal((await api.bad('POST', `/v1/sessions/${id}/messages`, say('hi'))).code, 'outcome_unknown');
  tabs.fails = Object.assign(new Error('hc connect did not finish'), { code: 'timeout' });
  assert.equal((await api.bad('POST', `/v1/sessions/${id}/messages`, say('hi'))).code, 'outcome_unknown');
});

test('a turn shorter than the time between two looks is told, and a look by the way does not tell it twice', async (t) => {
  const { api, tabs, core } = await world(t);
  const { session: { id } } = await api.post('/v1/sessions', terminal());
  tabs.set('t1', { state: 'idle' });
  const c = (await api.get('/v1/sessions')).cursor;
  tabs.set('t1', { state: 'idle' }, { state: 'working' });
  // two looks see it begin and end before who follows the terminals says so
  for (const state of ['working', 'idle']) { tabs.rows[0].status = { state }; const o = await tabs.now(); await core.sessions.then(() => core.sessions.sawTabs(o)); }
  const late = { at: 0, tabs: tabs.rows, passed: [{ tab: 't1', status: { state: 'working' } }, { tab: 't1', status: { state: 'idle' } }] };
  await core.sessions.then(() => core.sessions.sawTabs(late));
  assert.deepEqual(names(await all(api, c)), ['turn_started', 'turn_ended', 'turn_started', 'turn_ended']);
});
