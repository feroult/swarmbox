// Worktrees with two real agents, by box-v1 only (worktrees.sh runs it in the box).
//   node worktrees.mjs AGENT AGENT [only]
import { execFileSync } from 'node:child_process';
import { assert, client, doing, fs, opening, path, sleep, until } from '../support/core/kit.mjs';

const [, , one, two, only = ''] = process.argv;
const { HOME } = process.env;
const again = (f) => async (...a) => { for (let t = Date.now(); ; await sleep(100)) try { return await f(...a); } catch (err) { if (!['ENOENT', 'ECONNREFUSED', 'ECONNRESET'].includes(err.code) || Date.now() - t > 20000) throw err; } };
const api = Object.fromEntries(Object.entries(client('/tmp/swarmbox/core/box.sock')).map(([k, f]) => [k, typeof f === 'function' ? again(f) : f]));
const LONG = 180000;
const repo = path.join(HOME, 'lab', 'shop');
const git = (dir, ...a) => execFileSync('git', ['-C', dir, '-c', 'user.name=t', '-c', 'user.email=t@t', ...a], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
const read = (f) => fs.readFileSync(path.join(repo, f), 'utf8');
const act = async (group, action, target, args = {}) => { const o = await api.post(`/v1/${group}/actions`, { ...doing(action), target, args }); return o.job || o.result; };
const state = async (group, view = '') => (await api.get(`/v1/${group}${view ? `/${view}` : ''}`)).state;
const cursor = async () => (await api.get('/v1/sessions')).cursor;
const since = async (c) => { const all = []; for (let more = true; more;) { const p = await api.get(`/v1/events?after=${c}`); all.push(...p.events); c = p.cursor; more = p.more; } return all; };
const told = (c, type, id, what = type) => until(async () => (await since(c)).find((e) => e.type === type && e.session_id === id), what, LONG);
const over = (id) => until(async () => { const j = await api.get(`/v1/jobs/${id}`); return j.state !== 'running' && j; }, 'the end of the job', LONG);
const { agents } = await api.get('/v1');
const free = (id) => (agents.find((a) => a.id === id).modes.find((m) => m.role === 'bypass') || {}).id || null;
/** An agent that did what it was asked, in a chat in a worktree of its own (or in the main checkout). */
async function worker(agent, message, own = true) {
  const c = await cursor();
  const { session } = await api.post('/v1/sessions', opening({ agent, folder: { root: 'home', path: 'lab/shop' }, worktree: own ? { base: null } : null, mode: free(agent), message: { text: message, images: [] } }));
  assert.equal((await told(c, 'session.turn_ended', session.id, `the first turn of ${agent}`)).data.outcome, 'done');
  const w = own && (await state('worktrees')).worktrees.find((x) => x.agents.some((a) => a.session === session.id));
  return { id: session.id, path: own ? w.path : repo };
}
let failed = 0;
async function step(name, f) {
  if (only && !name.includes(only)) return;
  const t = Date.now();
  try { const note = await f(); console.log('PASS', name, note ? `(${note})` : '', `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.message).slice(0, 700), `${Date.now() - t} ms`); }
}

fs.mkdirSync(repo, { recursive: true });
execFileSync('git', ['config', '--global', 'user.name', 'Test']);
execFileSync('git', ['config', '--global', 'user.email', 'test@example.com']);
git(repo, 'init', '-q', '-b', 'main');
fs.writeFileSync(path.join(repo, 'fruit.txt'), 'Fruit we sell, one a line:\n- apple\n');
git(repo, 'add', '.');
git(repo, 'commit', '-qm', 'first');
execFileSync('git', ['init', '-q', '--bare', '-b', 'main', path.join(HOME, 'origin.git')]);
git(repo, 'remote', 'add', 'origin', path.join(HOME, 'origin.git'));
git(repo, 'push', '-qu', 'origin', 'main');

const write = (file, text) => `Write the file ${file} in this folder with one line that says ${text} and nothing more, not even a full stop. Do not commit. Do nothing else.`;
let left;
await step('two agents write in worktrees of their own; "commit and merge" merges both, and each worktree goes', async () => {
  const c = await cursor();
  const [a, b] = await Promise.all([worker(one, write('one.txt', 'from the first')), worker(two, write('two.txt', 'from the second'))]);
  assert.notEqual(a.path, b.path);
  for (const x of [a, b]) assert.equal((await state('worktrees', `status?worktree=${x.path}`)).dirty, true);
  await Promise.all([a, b].map((x) => act('worktrees', 'commit', x.path, { then: { clean: true } })));
  await Promise.all([a, b].map((x) => told(c, 'worktree.merged', x.id, `the merge of ${x.path}`)));
  await until(async () => (await state('worktrees')).worktrees.length === 0, 'the worktrees to go');
  await until(async () => !(await api.get('/v1/sessions')).sessions.some((s) => s.agent), 'the agents to close');
  assert.deepEqual([read('one.txt').trim(), read('two.txt').trim()], ['from the first', 'from the second']);
  assert.equal(git(repo, 'status', '--porcelain'), '');
});

await step('the core falls while a merge waits: it is made once', async () => {
  const c = await cursor();
  const a = await worker(one, write('three.txt', 'after the fall'));
  await act('worktrees', 'commit', a.path, { then: { squash: true, clean: true } });
  execFileSync('pkill', ['-KILL', '-f', 'core/main.mjs']); // of this test's own box
  await told(c, 'worktree.merged', a.id);
  await until(async () => !fs.existsSync(a.path), 'the worktree to go');
  assert.equal(read('three.txt').trim(), 'after the fall');
  assert.equal((await since(c)).filter((e) => e.type === 'worktree.merged').length, 1);
});

await step('a conflict: the agent resolves it with both intents, and the box merges', async () => {
  const c = await cursor();
  left = await worker(one, 'Add the line "- mango" at the end of fruit.txt. Do not commit. Do nothing else.');
  fs.writeFileSync(path.join(repo, 'fruit.txt'), 'Fruit we sell, one a line:\n- apple\n- papaya\n');
  git(repo, 'commit', '-qam', 'papaya');
  await act('worktrees', 'commit', left.path, { then: {} });
  const e = await until(async () => (await since(c)).find((x) => x.session_id === left.id && x.type.startsWith('worktree.')), 'how it ended', LONG);
  assert.equal(e.type, 'worktree.merged', JSON.stringify(e.data));
  assert.match(read('fruit.txt'), /- mango\n/);
  assert.match(read('fruit.txt'), /- papaya\n/);
  assert.doesNotMatch(read('fruit.txt'), /<<<<|>>>>/);
  return read('fruit.txt').trim().replace(/\n/g, ' / ');
});

await step('a push that the hook refuses says why; the agent of the main checkout fixes it and pushes', async () => {
  const hooks = path.join(repo, '.githooks');
  fs.mkdirSync(hooks);
  fs.writeFileSync(path.join(hooks, 'pre-push'), '#!/bin/sh\ngrep -q "^version: 2$" version.txt || { echo "version.txt must hold the line: version: 2"; exit 1; }\n', { mode: 0o755 });
  fs.writeFileSync(path.join(repo, 'version.txt'), 'version: 1\n');
  git(repo, 'config', 'core.hooksPath', '.githooks');
  git(repo, 'add', '.');
  git(repo, 'commit', '-qm', 'a hook');
  const j = await over((await act('repositories', 'push', repo)).id);
  assert.equal(j.state, 'failed');
  assert.match(j.detail.output, /must hold the line/);
  const m = await worker(two, 'Say ready and do nothing else.', false);
  const c = await cursor();
  assert.equal((await act('repositories', 'fix_push', repo)).agent.session, m.id);
  await told(c, 'session.turn_ended', m.id, 'the fix');
  assert.equal(git(repo, 'rev-parse', 'HEAD'), git(path.join(HOME, 'origin.git'), 'rev-parse', 'main'));
  assert.match(read('version.txt'), /version: 2/);
});

await step('a worktree with work is not removed by accident', async () => {
  fs.writeFileSync(path.join(left.path, 'more.txt'), 'x\n');
  await assert.rejects(act('worktrees', 'remove', left.path));
  assert.ok(fs.existsSync(left.path));
  await act('worktrees', 'remove', left.path, { force: true });
  assert.equal(fs.existsSync(left.path), false);
  await until(async () => !(await api.get('/v1/sessions')).sessions.some((s) => s.id === left.id), 'its agent to close');
});

console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
