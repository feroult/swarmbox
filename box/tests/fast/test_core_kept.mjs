// The sessions over a stop of the box (container/core/kept.mjs): the terminals are in memory, and "the box starts again" is another core with another
// run of the box, over the same state and the same terminals as herdr-core gives them back: each an empty shell with its labels.
import { test } from 'node:test';
import { agentsIn, ask, assert, doing, fakeTabs, fs, opening, path, say, serve, tempDir, until } from '../support/core/kit.mjs';

async function world(t, more = {}) {
  const dir = fs.realpathSync(tempDir(t));
  const w = { dir, tabs: fakeTabs(), run: 1 };
  w.start = async (options = {}) => Object.assign(w, await serve(t, dir, { tabs: w.tabs, boxRun: `run ${w.run}`, env: { SWARMBOX_AGENTS_CMD: agentsIn(dir) }, ...more, ...options }));
  /** The box stops, whoever was at work, and starts. */
  w.reboot = async (options) => { w.fall(); for (const r of w.tabs.rows) Object.assign(r, { empty: true, bare: Boolean(r.agent), status: undefined }); w.run += 1; await w.start(options); };
  w.fall = () => { w.kill(); w.tabs.follow(() => {}); };
  w.list = async () => (await w.api.get('/v1/sessions')).sessions;
  w.open = async (o = {}) => (await w.api.post('/v1/sessions', opening({ view: 'terminal', ...o }))).session;
  w.act = (id, action) => w.api.act(id, 'actions', doing(action));
  w.is = (id, state) => until(async () => { const s = (await w.list()).find((x) => x.id === id); return s && s.state === state && s; }, `${id} to be ${state}`);
  w.opened = () => w.tabs.ran.filter((r) => r[0] === 'open');
  w.set = async (values) => { const { revision } = await w.api.group('settings'); await w.api.does('settings', 'set', null, { revision, values }); };
  await w.start();
  w.cursor = (await w.api.get('/v1/sessions')).cursor;
  w.told = async (id) => (await w.api.get(`/v1/events?limit=1000&after=${w.cursor}`)).events.filter((e) => e.session_id === id).map((e) => `${e.type.slice(8)} ${e.data.session.state}`);
  return w;
}
const label = (args, name) => (args.find((a) => a.startsWith(`swarmbox.${name}=`)) || '').split(/=(.*)/s)[1];

test('an agent at work when the box stopped goes on under the same id, where it was, as it was opened', async (t) => {
  const w = await world(t);
  fs.mkdirSync(path.join(w.home, 'shop'));
  const s = await w.open({ folder: { root: 'home', path: 'shop' }, title: 'The till', context: false });
  const [row] = w.tabs.rows;
  Object.assign(row, { worktree: { path: path.join(w.home, 'shop'), branch: 'b', base: 'main', repo: '/r' }, title_source: 'auto', past_titles: ['Before'] });
  w.tabs.set('t1', { state: 'working' });
  await w.is(s.id, 'working');
  await w.reboot();
  await until(() => w.opened().length === 2, 'the agent to be opened again');
  await w.is(s.id, 'starting');
  assert.deepEqual(w.tabs.rows.map((r) => r.tab), ['t2'], 'its old terminal stays');
  const again = w.opened()[1];
  assert.deepEqual(again.slice(0, 7), ['open', '--cwd', path.join(w.home, 'shop'), '--agent', 'demo', '--resume', '--no-context']);
  assert.deepEqual(['session', 'title', 'title_source', 'past_titles', 'worktree', 'branch', 'base', 'repo'].map((k) => label(again, k)), [s.id, 'The till', 'auto', '["Before"]', path.join(w.home, 'shop'), 'b', 'main', '/r']);
  const l = await w.told(s.id);
  assert.deepEqual(l.slice(l.indexOf('turn_started working')), ['turn_started working', 'turn_ended parked', 'changed starting']);
  assert.equal((await w.list()).length, 1);
});

test('with `parked` an agent waits for a hand: it was interrupted, its name can change, and it comes back with it', async (t) => {
  const w = await world(t);
  await w.set({ 'sessions.at_start': 'parked' });
  const s = await w.open();
  await w.reboot();
  assert.equal((await w.is(s.id, 'parked')).parked_for, 'interrupted');
  await until(() => w.tabs.rows.length === 0, 'its old terminal to close');
  assert.equal((await w.api.bad('POST', `/v1/sessions/${s.id}/actions`, doing('to_chat'))).code, 'parked');
  assert.equal((await w.api.good('PATCH', `/v1/sessions/${s.id}`, ask({ title: 'Later' }))).session.parked_for, 'interrupted');
  await w.act(s.id, 'stop');
  await w.reboot();
  await w.is(s.id, 'parked');
  assert.equal(w.opened().length, 1);
  assert.equal((await w.act(s.id, 'resume')).session.state, 'starting');
  assert.deepEqual([label(w.opened()[1], 'title'), label(w.opened()[1], 'title_source')], ['Later', 'user']);
  await w.act(s.id, 'resume');
  assert.equal(w.opened().length, 2, 'it was at work already');
});

test('parked by hand it stays parked over a restart, and is forgotten when it is closed', async (t) => {
  const w = await world(t);
  const s = await w.open();
  assert.deepEqual([(await w.act(s.id, 'park')).session.state, w.tabs.rows.length], ['parked', 0]);
  await w.act(s.id, 'park');
  await w.reboot();
  w.tabs.change();
  await w.is(s.id, 'parked');
  assert.equal(w.opened().length, 1);
  await w.act(s.id, 'close');
  assert.deepEqual(await w.list(), []);
});

test('a message wakes a parked terminal, and is sent again once its agent listens; one that was interrupted can be settled', async (t) => {
  const w = await world(t);
  await w.set({ 'sessions.at_start': 'parked' });
  const s = await w.open();
  await w.reboot();
  await w.is(s.id, 'parked');
  assert.equal((await w.act(s.id, 'park')).session.parked_for, 'settled');
  await w.reboot();
  assert.equal((await w.is(s.id, 'parked')).parked_for, 'settled', 'over a restart too');
  const no = await w.api.bad('POST', `/v1/sessions/${s.id}/messages`, say('hello'));
  assert.deepEqual([no.code, no.retryable], ['busy', true]);
  assert.equal((await w.is(s.id, 'starting')).parked_for, null);
});

test('an agent at work in its terminal is not parked; a shell is, whatever runs in it', async (t) => {
  const w = await world(t);
  const [s, shell] = [await w.open(), await w.open({ agent: null })];
  for (const [state, is] of [['working', 'working'], ['blocked', 'waiting']]) {
    w.tabs.set('t1', { state });
    await w.is(s.id, is);
    assert.equal((await w.api.bad('POST', `/v1/sessions/${s.id}/actions`, doing('park'))).code, 'busy');
  }
  Object.assign(w.tabs.rows[1], { runs: 'npm' });
  w.tabs.change();
  await w.is(shell.id, 'working');
  assert.equal((await w.act(shell.id, 'park')).session.state, 'parked');
  assert.equal(w.tabs.rows.length, 1);
});

test('the core falls between saying that a session is parked and closing its terminal: it is at work, and parks when asked again', async (t) => {
  const w = await world(t);
  const s = await w.open();
  const { run } = w.tabs;
  w.tabs.run = async (args, stdin) => { if (args[0] === 'close') { w.fall(); await new Promise(() => {}); } return run.call(w.tabs, args, stdin); };
  const request = doing('park');
  w.api.act(s.id, 'actions', request).catch(() => {});
  await until(() => !w.core.sessions.get(s.id) || w.core.sessions.get(s.id).session.state === 'parked', 'it to be parked');
  w.tabs.run = run;
  w.tabs.rows[0].session = s.id;
  await w.start();
  await w.is(s.id, 'starting');
  assert.equal((await w.api.act(s.id, 'actions', request)).session.state, 'parked');
  assert.equal(w.tabs.rows.length, 0);
});

test('a terminal that does not close when it is parked is a session at work again', async (t) => {
  const w = await world(t);
  const s = await w.open();
  w.tabs.fails = Object.assign(new Error('it holds on'), { code: 'backend_error' });
  await w.api.bad('POST', `/v1/sessions/${s.id}/actions`, doing('park'));
  w.tabs.fails = null;
  w.tabs.change();
  await w.is(s.id, 'starting');
});

test('a terminal that its person ended is closed, not parked', async (t) => {
  const w = await world(t);
  await w.open();
  w.tabs.rows = [];
  w.tabs.change();
  await until(async () => (await w.list()).length === 0, 'the session to close');
});

test('a terminal that is not kept ends with the box; a shell stands where it was', async (t) => {
  const w = await world(t);
  const [shell, once, later] = [await w.open({ agent: null }), await w.open({ keep: false }), await w.open()];
  assert.deepEqual([shell.kept, once.kept, later.kept], [true, false, true]);
  assert.equal((await w.api.good('PATCH', `/v1/sessions/${later.id}`, ask({ kept: false }))).session.kept, false);
  await w.open({ agent: null, keep: false });
  await w.reboot();
  await until(async () => (await w.list()).length === 1, 'the three to close');
  assert.deepEqual([(await w.list())[0].id, (await w.list())[0].state, w.tabs.rows.length], [shell.id, 'idle', 1]);
});

test('a parked session that is not kept is there until the box stops', async (t) => {
  const w = await world(t);
  const s = await w.open();
  await w.act(s.id, 'park');
  await w.api.good('PATCH', `/v1/sessions/${s.id}`, ask({ kept: false }));
  await w.is(s.id, 'parked');
  await w.reboot();
  w.tabs.change();
  await until(async () => (await w.list()).length === 0, 'it to go');
});

test('a parked session that is not kept comes back by hand as one that is not', async (t) => {
  const w = await world(t);
  const [once, stays] = [await w.open({ keep: false }), await w.open()];
  for (const s of [once, stays]) { await w.act(s.id, 'park'); await w.is(s.id, 'parked'); await w.act(s.id, 'resume'); }
  assert.deepEqual(w.opened().slice(2).map((r) => label(r, 'keep')), ['off', undefined]);
  assert.deepEqual((await w.list()).map((s) => [s.id, s.kept]), [[once.id, false], [stays.id, true]]);
});

test('one whose folder is gone stays parked and says why; the others come back', async (t) => {
  const w = await world(t);
  fs.mkdirSync(path.join(w.home, 'gone'));
  const lost = await w.open({ folder: { root: 'home', path: 'gone' } });
  const other = await w.open();
  fs.rmdirSync(path.join(w.home, 'gone'));
  await w.reboot();
  await w.is(other.id, 'starting');
  await w.is(lost.id, 'parked');
  assert.equal((await w.api.bad('POST', `/v1/sessions/${lost.id}/actions`, doing('resume'))).code, 'folder_gone');
  fs.mkdirSync(path.join(w.home, 'gone'));
  const n = w.opened().length;
  w.fall();
  await w.start();
  w.tabs.change();
  await w.is(lost.id, 'parked');
  assert.equal(w.opened().length, n, 'it was tried once: another start of the core does not try again');
});

test('one of a worktree whose repository went away with it is over', async (t) => {
  const w = await world(t);
  const at = path.join(w.home, 'wt');
  fs.mkdirSync(at);
  const s = await w.open({ folder: { root: 'home', path: 'wt' } });
  w.tabs.rows[0].worktree = { path: at, branch: 'b', base: 'main', repo: '/r' };
  w.tabs.change();
  await until(async () => (await w.list())[0].worktree, 'the worktree to be seen');
  fs.rmdirSync(at);
  await w.reboot();
  await until(async () => (await w.told(s.id)).at(-1) === 'closed closed', 'it to end');
});

test('the core falls while it brings them back: the rest come back too, each once', async (t) => {
  const w = await world(t);
  const ids = [(await w.open()).id, (await w.open()).id, (await w.open()).id];
  const { run } = w.tabs;
  let n = 0;
  w.tabs.run = async (args, stdin) => { if (args[0] === 'open' && (n += 1) === 2) { w.fall(); await new Promise(() => {}); } return run.call(w.tabs, args, stdin); };
  await w.reboot();
  await until(() => n === 2, 'the second to be on its way');
  w.tabs.run = run;
  await w.start();
  for (const id of ids) await w.is(id, 'starting');
  assert.deepEqual([w.tabs.rows.length, w.opened().length], [3, 6]);
});

test('an agent typed into a shell is that session from then on, and comes back', async (t) => {
  const w = await world(t);
  const s = await w.open({ agent: null });
  const [row] = w.tabs.rows;
  Object.assign(row, { name: 'shell', dir: '~', agent: 'demo', typed: true });
  w.tabs.change();
  await until(() => w.tabs.ran.some((r) => r[0] === 'label'), 'the terminal to be labelled');
  assert.deepEqual(w.tabs.ran.at(-1), ['label', 't1', `swarmbox.session=${s.id}`, 'swarmbox.agent=demo', 'swarmbox.title=demo']);
  delete row.typed;
  await w.reboot();
  await w.is(s.id, 'starting');
  assert.equal(w.opened()[1].includes('--resume'), true);
});

test('a terminal somebody else opened is labelled once with its session, and named by its own name or its folder', async (t) => {
  const w = await world(t);
  w.tabs.row({ name: 'worker1', agent: 'demo', dir: '~/shop' });
  w.tabs.row({ name: 'demo-2', agent: 'demo', dir: '~/shop' });
  w.tabs.row({ name: 'shell-3' });
  w.tabs.change();
  w.tabs.change();
  await until(() => w.tabs.ran.length >= 3, 'the labels');
  const by = (tab) => w.tabs.ran.filter((r) => r[1] === tab).map((r) => r.slice(3));
  assert.deepEqual([by('t1'), by('t2'), by('t3')], [[['swarmbox.title=worker1', 'swarmbox.title_source=user']], [['swarmbox.title=shop']], [[]]]);
  assert.equal(new Set((await w.list()).map((s) => s.id)).size, 3);
});

test('an empty box opens a shell, once in its life; one with a parked session does not', async (t) => {
  const w = await world(t, { firstShell: true });
  await until(() => w.tabs.rows.length === 1, 'the first shell');
  w.tabs.change();
  assert.deepEqual(w.opened()[0], ['open', '--name', 'shell', '--cwd', w.home]);
  const [s] = await until(async () => { const l = await w.list(); return l.length && l; }, 'its session');
  await w.act(s.id, 'close');
  w.fall();
  await w.start();
  w.tabs.change();
  const kept = await w.open();
  await w.act(kept.id, 'park');
  await w.reboot();
  w.tabs.change();
  await w.is(kept.id, 'parked');
  assert.equal(w.opened().length, 2);
});

test('an agent that ended leaves a shell: the session says so, takes no message, and comes back as a shell', async (t) => {
  for (const how of [{ left: true }, { bare: true }]) { // opened for it; typed into a shell
    const w = await world(t);
    const s = await w.open();
    const [row] = w.tabs.rows;
    w.tabs.set('t1', { state: 'working' });
    await w.is(s.id, 'working');
    Object.assign(row, how, { status: undefined });
    const shell = await w.open({ agent: null });
    w.tabs.rows.find((r) => r.session === shell.id).bare = true; // a shell is labelled as one
    w.tabs.change();
    assert.equal((await w.is(s.id, 'idle')).agent, null);
    await until(() => w.tabs.ran.some((r) => r[0] === 'label' && r[2] === 'swarmbox.agent='), 'its label to go');
    assert.equal((await w.api.bad('POST', `/v1/sessions/${s.id}/messages`, say('rm it'))).code, 'no_agent_here');
    await w.api.act(shell.id, 'messages', say('ls'));
    Object.assign(row, { left: undefined, bare: undefined, agent: 'demo', typed: true, status: { state: 'idle' } });
    w.tabs.change();
    await until(async () => (await w.list())[0].agent === 'demo', 'the agent typed again');
    await until(() => w.tabs.ran.at(-1).includes('swarmbox.agent=demo'), 'its label');
    w.kill();
  }
});
