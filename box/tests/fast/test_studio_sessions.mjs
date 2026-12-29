// The Studio's tabs and the sessions of the core (container/web/herdr/{routes-tabs,sessions-view}.mjs): the real core over the terminals of a herdr-core in
// memory, and what a page asks of the Studio's server: open, close, park, wake.
import { execFileSync } from 'node:child_process';
import os from 'node:os';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import { agentsBody, assert, ask, fakeTabs, fs, path, programs, serve, tempDir, until } from '../support/core/kit.mjs';

const ROOT = fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(), 'sbt-studio-')));
Object.assign(process.env, { HOME: path.join(ROOT, 'home'), SB_RUN_DIR: path.join(ROOT, 'run'), SWARMBOX_AGENT: 'claude', XDG_CONFIG_HOME: path.join(ROOT, 'home', '.config'), GIT_CONFIG_GLOBAL: '/dev/null' });
const { closeTabSession, createTabSession, resumeSession } = await import('../../container/web/herdr/routes-tabs.mjs');
const { createSessionsView } = await import('../../container/web/herdr/sessions-view.mjs');
const { createWorktreesView } = await import('../../container/web/herdr/worktrees-view.mjs');
const { followSettings } = await import('../../container/web/herdr/settings-file.mjs');
const { createPromptStore } = await import('../../container/web/herdr/prompt-store.mjs');
process.on('exit', () => fs.rmSync(ROOT, { recursive: true, force: true }));

const WORKTREE = fileURLToPath(new URL('../../container/scripts/swarmbox-worktree.py', import.meta.url));
const WHO = { GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t', GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_NOSYSTEM: '1' };

async function world(t) {
  const dir = fs.realpathSync(tempDir(t));
  const home = path.join(dir, 'home');
  const repo = path.join(home, 'shop');
  fs.mkdirSync(repo, { recursive: true });
  for (const a of [['init', '-q', '-b', 'main'], ['commit', '-q', '--allow-empty', '-m', 'first']]) execFileSync('git', ['-C', repo, ...a], { env: { ...process.env, ...WHO } });
  const p = programs(dir, { 'swarmbox-worktree': `exec python3 ${WORKTREE} "$@"`, 'swarmbox-agents': agentsBody([{ id: 'claude', label: 'Claude', installed: true }]) });
  const tabs = fakeTabs();
  const env = { ...WHO, ...p.env, SB_DATA_DIR: path.join(dir, 'data'), XDG_CONFIG_HOME: process.env.XDG_CONFIG_HOME };
  const C = await serve(t, dir, { env, tabs });
  const { api } = C;
  // the same terminals, as herdr-core tells them to the Studio
  const terms = () => new Map(tabs.rows.map((r) => [r.tab, {
    address: r.tab, name: r.name, cwd: r.dir, state: 'live', argv: r.argv, created_ms: r.created_ms, foreground: { name: r.agent || 'bash', cwd: r.dir },
    labels: { ...(r.labels || {}), ...(r.session ? { 'swarmbox.session': r.session } : {}), ...(r.worktree ? { 'swarmbox.worktree': r.worktree.path } : {}), ...(r.agent ? { 'swarmbox.agent': r.agent } : {}) },
  }]));
  const calls = [];
  const hc = {
    get terminals() { return terms(); },
    listSnapshot: () => [...terms().values()],
    refreshTerminals: async () => {},
    async call(method, o) {
      calls.push([method, o]);
      if (method !== 'terminal.run') return {};
      const l = o.labels || {};
      const row = tabs.row({ name: o.name, dir: o.cwd, argv: o.argv, labels: l, agent: l['swarmbox.agent'], title: l['swarmbox.title'], session: l['swarmbox.session'], ...(l['swarmbox.keep'] === 'off' ? { keep: false } : {}), ...(l['swarmbox.context'] === 'off' ? { context: false } : {}),
        ...(l['swarmbox.worktree'] ? { worktree: { path: l['swarmbox.worktree'], branch: l['swarmbox.branch'], base: l['swarmbox.base'], repo: l['swarmbox.repo'] } } : {}) });
      tabs.change();
      return { terminal: terms().get(row.tab) };
    },
  };
  const core = { group: (name, view) => api.group(view ? `${name}/${view}` : name), act: api.does, sessions: async () => (await api.get('/v1/sessions')).sessions, actOn: (id, action) => api.good('POST', `/v1/sessions/${id}/actions`, ask({ action })) };
  const sessions = createSessionsView({ core: { sessions: core.sessions, act: core.actOn }, labels: (a) => { const x = terms().get(a); return x ? x.labels : null; }, show: () => {}, home, waitMs: 300 });
  const sent = [];
  const hub = { broadcast: (m) => sent.push(m), buildSnapshot: (x) => ({ ...x, pending: worktrees.pending(hc.listSnapshot()).map((w) => w.path) }) };
  const worktrees = createWorktreesView({ core, parked: sessions.parked, eventClients: new Set([1]), broadcast: (m) => hub.broadcast(m), buildSnapshot: (x) => hub.buildSnapshot(x) });
  const runWt = async (args) => JSON.parse(execFileSync(p.file('swarmbox-worktree'), args, { env: { ...process.env, ...env, HOME: home }, encoding: 'utf8' }));
  const ctx = { hc, hub, worktrees, sessions, runWt };
  const w = { ...C, dir, home, repo, tabs, ctx, sessions, worktrees, sent, calls };
  w.set = async (values) => { const { revision } = await api.group('settings'); await api.does('settings', 'set', null, { revision, values }); followSettings(); };
  t.after(() => { try { fs.unlinkSync(path.join(process.env.XDG_CONFIG_HOME, 'swarmbox', 'settings.json')); } catch (_) {} followSettings(); });
  w.open = async (o = {}) => {
    const r = await createTabSession({ preset: 'agent', agent: 'claude', cwd: repo, ...o }, ctx);
    if (r.status === 201) { r.tab = r.body.terminal.address; r.id = await sessions.of(r.tab); }
    return r;
  };
  w.close = async (tab, park) => { const r = await closeTabSession(tab, { park }, ctx); await sessions.refresh(); return r; };
  w.wake = (id, choice) => resumeSession(id, choice ? { worktree_choice: choice } : {}, ctx);
  return w;
}
const row = (w, tab) => w.tabs.rows.find((r) => r.tab === tab);

test('a tab that is closed is gone; one that is parked waits under the tabs with its name and folder, and wakes as a tab', async (t) => {
  const w = await world(t);
  const [a, b] = [await w.open({ worktree_choice: 'same' }), await w.open({ worktree_choice: 'same', title: 'The till', context: false })];
  assert.deepEqual([row(w, a.tab).title, row(w, b.tab).title], ['shop', 'The till']);
  assert.match(b.body.terminal.argv.join(' '), /SWARMBOX_CONTEXT=0 claude/);
  assert.doesNotMatch(a.body.terminal.argv.join(' '), /SWARMBOX_CONTEXT/);
  assert.deepEqual((await w.close(a.tab)).body, { ok: true, parked: false, auto_cleaned_worktree: false });
  assert.deepEqual(w.sessions.parked(), []);
  assert.equal((await w.close(b.tab, true)).body.parked, true);
  assert.deepEqual(w.sessions.parked().map(({ id, title, agent, missing_cwd }) => [id, title, agent, missing_cwd]), [[b.id, 'The till', 'claude', false]]);
  const back = await w.wake(b.id);
  assert.deepEqual([back.status, back.body.terminal.labels['swarmbox.session'], w.tabs.rows.length], [200, b.id, 1]);
  const again = w.tabs.ran.filter((r) => r[0] === 'open').at(-1);
  assert.deepEqual([again.includes('--resume'), again.includes('--no-context')], [true, true]);
  await w.sessions.refresh();
  assert.equal((await w.wake(b.id)).status, 200, 'it is a tab already');
  assert.equal(w.tabs.rows.length, 1);
});

test('a parked session is not woken beside an agent at work without asking; a worktree of its own leaves it parked', async (t) => {
  const w = await world(t);
  const a = await w.open();
  await w.close(a.tab, true);
  const b = await w.open();
  assert.equal(b.status, 201, 'who is parked is not at work there');
  const no = await w.wake(a.id);
  assert.deepEqual([no.status, no.body.error, no.body.session, no.body.collision.here.map((x) => x.tab)], [409, 'worktree_collision', a.id, [b.tab]]);
  const own = await w.wake(a.id, 'new');
  assert.equal(own.status, 201);
  assert.match(own.body.worktree.path, /worktrees/);
  assert.doesNotMatch(own.body.terminal.argv.join(' '), /--continue/);
  await w.sessions.refresh();
  assert.deepEqual(w.sessions.parked().map((s) => s.id), [a.id]);
  assert.equal((await w.wake(a.id, 'same')).status, 200);
  assert.equal((await w.wake('ses_0000000000', 'same')).status, 404);
});

test('an empty worktree goes with its tab and is never shown as left behind on the way; parked, it stays', async (t) => {
  const w = await world(t);
  const a = await w.open({ worktree_choice: 'new' });
  const dir = a.body.worktree.path;
  await w.worktrees.refresh();
  w.sent.length = 0;
  await w.close(a.tab, true);
  await w.worktrees.refresh();
  assert.ok(fs.existsSync(dir));
  assert.deepEqual(w.ctx.hub.buildSnapshot({}).pending, []);
  const back = await w.wake(a.id);
  const { body } = await w.close(back.body.terminal.address);
  assert.deepEqual([body.auto_cleaned_worktree, fs.existsSync(dir)], [true, false]);
  assert.deepEqual(w.sent.filter((m) => m.pending && m.pending.length), []);
});

test('with worktrees always, an agent asked where another works gets its own; it starts in the same part of the repository', async (t) => {
  const w = await world(t);
  fs.mkdirSync(path.join(w.repo, 'app'));
  fs.writeFileSync(path.join(w.repo, 'app', 'a'), 'a');
  for (const a of [['add', '.'], ['commit', '-qm', 'app']]) execFileSync('git', ['-C', w.repo, ...a], { env: { ...process.env, ...WHO } });
  await w.open();
  const asked = await w.open({ cwd: path.join(w.repo, 'app') });
  assert.equal(asked.body.error, 'worktree_collision');
  await w.set({ 'worktrees.when': 'auto' });
  const own = await w.open({ cwd: path.join(w.repo, 'app') });
  assert.equal(own.body.terminal.cwd, path.join(own.body.worktree.path, 'app'));
});

test('what a tab opened for once is not kept, a tab that is not there is refused, and one the core does not know yet is not closed behind its back', async (t) => {
  const w = await world(t);
  const once = await w.open({ persist: false });
  assert.equal((await w.api.session(once.id)).kept, false);
  assert.equal((await w.close('t99')).status, 404);
  const { row: r } = { row: w.tabs.row({ name: 'x' }) };
  assert.equal((await w.close(r.tab)).status, 503);
  assert.ok(row(w, r.tab));
});

test('closing the terminal a chat is open in ends that terminal, and the chat goes on', async (t) => {
  const w = await world(t);
  const r = w.tabs.row({ name: 'x', labels: { 'swarmbox.chat': 'c1' }, session: 'ses_0000000000' });
  assert.equal((await w.close(r.tab)).status, 200);
  assert.deepEqual(w.calls.at(-1), ['terminal.kill', { terminal: r.tab }]);
});

test('the parked sessions follow what the core tells, an older word changes nothing, and a folder that went away is said', async (t) => {
  const w = await world(t);
  const s = (more) => ({ id: 'ses_1', revision: 3, state: 'parked', title: 'A', agent: null, folder: { root: 'box', path: 'nowhere/at/all' }, worktree: null, ...more });
  const say = (more) => w.sessions.told({ data: { session: s(more) } });
  say({});
  assert.deepEqual(w.sessions.parked(), [{ id: 'ses_1', title: 'A', agent: 'shell', cwd: '/nowhere/at/all', worktree: null, missing_cwd: true }]);
  say({ revision: 2, state: 'idle' });
  assert.equal(w.sessions.parked().length, 1);
  say({ revision: 4, state: 'closed' });
  assert.deepEqual(w.sessions.parked(), []);
});

test('the prompts of a tab stay with its session: parked and woken it is another terminal', () => {
  let at = 0;
  const store = createPromptStore({ now: () => (at += 5000) });
  store.add({ address: 't1', created_ms: 5 }, 'before it had a name');
  const named = { address: 't1', created_ms: 5, labels: { 'swarmbox.session': 'ses_1' } };
  store.add(named, 'then');
  assert.deepEqual(store.list({ address: 't9', created_ms: 77, labels: { 'swarmbox.session': 'ses_1' } }).map((x) => x.text), ['before it had a name', 'then']);
  assert.deepEqual(store.list({ address: 't1', created_ms: 99 }), []);
});

test('what an agent asks and since when it is still are named by its tab, and a page hears when they change', () => {
  let shown = 0;
  const s = (id, more) => ({ id, revision: 1, state: 'working', waits_for: null, stuck_since: null, ...more });
  const view = createSessionsView({ core: {}, labels: () => null, show: () => { shown += 1; } });
  const tabs = [{ address: 't1', labels: { 'swarmbox.session': 'a' } }, { address: 't2', labels: { 'swarmbox.session': 'b' } }, { address: 't3' }];
  const told = (session) => { view.told({ data: { session } }); return [view.asks(tabs), view.stuck(tabs), shown]; };
  assert.deepEqual(told(s('a')), [{}, {}, 0]);
  assert.deepEqual(told(s('a', { revision: 2, state: 'waiting', waits_for: 'Push?' })), [{ t1: 'Push?' }, {}, 1]);
  assert.deepEqual(told(s('b', { stuck_since: '2026-12-29T00:00:00.000Z' })), [{ t1: 'Push?' }, { t2: { since_ms: Date.UTC(2026, 11, 29) } }, 2]);
  assert.deepEqual(told(s('a', { revision: 3 })), [{}, { t2: { since_ms: Date.UTC(2026, 11, 29) } }, 3]);
  assert.deepEqual(told(s('a', { revision: 4, last_reply: 'x' }))[2], 3, 'what a page does not show brings no snapshot');
});
