// What the Studio's own server keeps of the core (container/web/herdr/core-link.mjs, worktrees-view.mjs), against a core on a socket that answers what the
// test says, and how its pages draw the last job of a repository (public/app/repo-job.js).
import { test } from 'node:test';
import { assert, fs, path, tempDir, until } from '../support/core/kit.mjs';
import { jobOf, shownCheckJob, shownPushJob } from '../../container/web/herdr/public/app/repo-job.js';
import { createPresence } from '../../container/web/herdr/presence.mjs';
import { createWorktreesView } from '../../container/web/herdr/worktrees-view.mjs';

const wt = (p, more = {}) => ({ path: p, repo_root: '/r/a', branch: `sb/${path.basename(p)}`, ...more });

function world({ looks = 1 } = {}) {
  const w = { parked: [], worktrees: [], repositories: {}, asked: [], sent: [], away: false };
  const core = {
    async group(name, view = '') {
      if (w.away) throw new Error('away');
      if (name === 'worktrees') return { worktrees: w.worktrees };
      const root = decodeURIComponent(view.split('path=')[1]);
      w.asked.push(root);
      if (!w.repositories[root]) throw new Error('no such');
      return { repo_root: root, ...w.repositories[root] };
    },
    async act(name, action, target) { w.asked.push(`${action} ${target}`); return { result: { removed: true } }; },
  };
  w.view = createWorktreesView({ core, parked: () => w.parked, eventClients: new Set(Array(looks).fill({})), broadcast: (m) => w.sent.push(m), buildSnapshot: (x) => x });
  return w;
}

test('a page is told of the worktrees when they are others, and of none while the core is away', async () => {
  const w = world();
  w.worktrees = [wt('/w/1'), wt('/w/2'), wt('/w/3'), wt('/w/4')];
  await w.view.refresh();
  await w.view.refresh();
  assert.deepEqual(w.sent, [{ type: 'worktrees' }]);
  w.away = true;
  await w.view.refresh();
  w.view.closing.add('/w/4'); // being closed: it would show for a moment
  const terminals = [{ address: 't1', labels: { 'swarmbox.worktree': '/w/1' } }];
  w.parked = [{ cwd: '/w/2', worktree: null }];
  assert.deepEqual(w.view.pending(terminals).map((x) => x.path), ['/w/3']);
  w.away = false;
  assert.equal(await w.view.tidy('/w/3'), true);
  w.parked = [];
  assert.deepEqual(w.view.pending(terminals).map((x) => x.path), ['/w/2']);
});

test('the repositories in use are kept, those no longer in use go, and one that fails keeps what was known', async () => {
  const w = world();
  w.repositories = { '/r/a': { branch: 'main' }, '/r/b': { branch: 'dev' } };
  const look = async (...roots) => { w.worktrees = roots.map((r, i) => wt(`/w/${i}`, { repo_root: r })); await w.view.refresh(); await w.view.refreshRepositories([]); };
  await look('/r/a', '/r/b/');
  assert.deepEqual(Object.keys(w.view.repositories()), ['/r/a', '/r/b']);
  delete w.repositories['/r/b'];
  await look('/r/b');
  assert.deepEqual(w.view.repositories(), { '/r/b': { repo_root: '/r/b', branch: 'dev' } });
  await look();
  assert.deepEqual(w.view.repositories(), {});
});

test('a job that only goes on is not told again, and what it prints stays in the box', async () => {
  const w = world();
  const job = { id: 'job_1', kind: 'repositories.push', state: 'running', ran_ms: 10, progress: 'a', detail: { phase: 'hook', output: 'x' } };
  w.repositories = { '/r/a': { job } };
  w.worktrees = [wt('/w/1')];
  await w.view.refresh();
  w.sent.length = 0;
  const look = () => w.view.refreshRepositories([]);
  await look();
  Object.assign(job, { ran_ms: 900, progress: 'b', detail: { phase: 'hook', output: 'xy' } });
  await look();
  assert.equal(w.sent.length, 1);
  assert.deepEqual(w.view.repositories()['/r/a'].job.detail, { phase: 'hook', output: '' });
  job.detail = { phase: 'send', output: '' };
  await look();
  assert.equal(w.sent.length, 2);
});

test('how a merge that waited ended is told to whoever looks; one that was just asked for is answered to who asked', () => {
  const w = world();
  const data = { branch: 'sb/1', into: 'main' };
  w.view.told({ type: 'worktree.merged', session_id: null, data }, []);
  w.view.told({ type: 'worktree.merge_failed', session_id: 'ses_1', data }, []);
  assert.deepEqual(w.sent, [{ type: 'merge', event: { type: 'worktree.merge_failed', data } }]);
});

test('the core is followed: from now on, on from where it was after a fall, and what was missed is said', async (t) => {
  // the Studio's own `ws` is not in the repository: the one of the tests, that Node finds from the file that asks for it
  const dir = tempDir(t);
  const web = path.join(dir, 'web');
  fs.mkdirSync(path.join(web, 'node_modules', 'ws'), { recursive: true });
  fs.writeFileSync(path.join(web, 'node_modules', 'ws', 'package.json'), '{"name":"ws","type":"module","main":"index.js"}');
  const listeners = [];
  globalThis.testSockets = listeners;
  fs.writeFileSync(path.join(web, 'node_modules', 'ws', 'index.js'), `import { EventEmitter } from 'node:events';
export class WebSocket extends EventEmitter { constructor(url) { super(); this.url = url; this.sent = []; globalThis.testSockets.push(this); } get readyState() { return 1; } send(d) { this.sent.push(JSON.parse(d)); } terminate() { this.emit('close'); } }\n`);
  for (const f of fs.readdirSync(new URL('../../container/web/herdr/', import.meta.url))) if (f.endsWith('.mjs')) fs.copyFileSync(new URL(`../../container/web/herdr/${f}`, import.meta.url), path.join(web, f));
  const { CoreLink } = await import(path.join(web, 'core-link.mjs'));
  const heard = [];
  let lost = 0;
  let opened = 0;
  const link = new CoreLink({ opened: () => { opened += 1; }, types: ['job.ended'], told: (e) => heard.push(e.id), lost: () => { lost += 1; }, socketPath: '/x.sock', retryMs: 5 });
  t.after(() => link.close());
  link.start();
  const next = (n) => until(() => listeners[n - 1], `connection ${n}`);
  const say = (s, m) => s.emit('message', JSON.stringify(m));
  const who = { what: 'client', state: 'foreground', quiet: true };
  assert.equal(link.here(who), false, 'there is no socket yet');
  const a = await next(1);
  a.emit('open');
  assert.deepEqual([a.url, a.sent[0], lost], ['ws+unix:///x.sock:/v1/listen', { op: 'listen', id: 'events', channel: 'events', after: null, types: ['job.ended'] }, 1]);
  say(a, { op: 'listening', id: 'events', cursor: 'c1' });
  say(a, { op: 'events', events: [{ id: 1 }, { id: 2 }], cursor: 'c2' });
  a.emit('close');
  const b = await next(2);
  b.emit('open');
  assert.deepEqual([b.sent[0].after, heard, lost, opened], ['c2', [1, 2], 1, 2]);
  link.here(who);
  assert.deepEqual(b.sent[1], { op: 'here', id: 'client', ...who });
  say(b, { op: 'reset', id: 'events', cursor: 'c9' });
  assert.equal(lost, 2);
  link.close();
  assert.equal(listeners.length, 2);
});

test('the core is told that somebody is at a page, what they do and not what comes back by itself, and again when it was away', () => {
  const said = [];
  let at = 0;
  const p = createPresence({ say: (m) => said.push([m.what, m.state, m.quiet]), now: () => at });
  const next = (f) => { said.length = 0; f(); return [...said]; };
  const here = ['client', 'foreground', false];
  assert.deepEqual(next(() => p.set('a', { state: 'background' })), []);
  assert.deepEqual(next(() => p.set('a', { state: 'foreground' })), [here]);
  assert.deepEqual(next(() => p.set('b', { state: 'foreground' })), [here], 'a second page is somebody again');
  assert.deepEqual(next(() => p.remove('a')), []);
  assert.deepEqual(next(() => p.again()), [['client', 'foreground', true]]);
  assert.deepEqual(next(() => p.set('b', { state: 'background' })), [['client', 'background', true]]);
  assert.deepEqual(next(() => p.set('b', { state: 'foreground', quiet: true })), [['client', 'foreground', true]]);
  assert.deepEqual(next(() => p.remove('b')), [['client', 'background', true]]);
  assert.deepEqual(next(() => { p.traffic(); p.traffic(); at = 10000; p.traffic(); }), [['preview', 'foreground', false], ['preview', 'foreground', false]]);
});

const job = (kind, state, more = {}) => ({ job: { id: 'job_1', kind: `repositories.${kind}`, state, ran_ms: 5000, detail: { head: 'abc1234', output: 'said' }, problem: null, result: null, ...more } });

test('a push is shown while it says something of the branch as it is', () => {
  const refused = (rs) => shownPushJob({ ...job('push', 'failed', { problem: { code: 'push_failed', message: 'refused' } }), ...rs })?.state || null;
  assert.equal(refused({ head: 'abc1234def', upstream: 'origin/main', ahead_origin: 1 }), 'push_failed');
  assert.equal(refused({ head: 'abc1234def', upstream: 'origin/main', ahead_origin: 0 }), null); // a push from a terminal landed
  assert.equal(refused({ head: 'abc1234def', upstream: '', ahead_origin: 0 }), 'push_failed');
  assert.equal(refused({ head: 'def5678', upstream: 'origin/main', ahead_origin: 2 }), null);
  const done = job('push', 'done', { result: { commits: 2, head: 'abc1234', up_to_date: false }, detail: { hook: 'pre-push', hook_ms: 3000, checked: true } });
  assert.deepEqual([shownPushJob({ ...done, head: 'abc1234' }).commits, shownPushJob({ ...done, head: 'abc1234' }).verified, shownPushJob({ ...done, head: 'abc1234', ahead_origin: 1 })], [2, true, null]);
  assert.equal(shownPushJob(job('push', 'running')).elapsed_ms, 5000);
});

test('a check says how it ended, also when only the push after it failed, until the branch moves', () => {
  const state = (s, more, head = 'abc1234') => shownCheckJob({ ...job('verify', s, more), head })?.state || null;
  assert.deepEqual([state('running'), state('done', { result: { pushed: false } }), state('done', { result: { pushed: true } })], ['running', 'passed', 'pushed']);
  assert.equal(state('failed', { problem: { code: 'checks_failed', message: '' } }), 'failed');
  const kept = job('verify', 'failed', { problem: { code: 'push_failed', message: 'no way' } });
  assert.deepEqual([jobOf(kept).state, jobOf(kept).error], ['passed', 'no way']);
  assert.equal(state('done', { result: { pushed: false } }, 'def5678'), null);
  assert.deepEqual([jobOf(job('commit', 'done')), jobOf({ job: null }), jobOf(null), shownPushJob(job('verify', 'running')), shownCheckJob(job('push', 'running'))], [null, null, null, null, null]);
});
