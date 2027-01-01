// The worktrees, the repositories and the folders of the box over its API (container/core/groups/{worktrees,repositories,folders}.mjs), with real git and
// the real swarmbox-worktree; the agents are terminals in memory, and "an agent commits" is the test that commits.
import { execFile, execFileSync } from 'node:child_process';
import { describe, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import { warm } from '../support/warm.mjs';
import { agentsIn, ask, assert, fakeTabs, fs, path, programs, serve, tempDir, until, opening } from '../support/core/kit.mjs';

const PROGRAM = fileURLToPath(new URL('../../container/scripts/swarmbox-worktree.py', import.meta.url));
const WHO = { GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t', GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_NOSYSTEM: '1' };
const git = (dir, ...a) => execFileSync('git', ['-C', dir, ...a], { encoding: 'utf8', env: { ...process.env, ...WHO } }).trim();

// one repository with a commit, copied for each world; and the program, warm
const base = tempDir();
git(base, 'init', '-q', '-b', 'main', '--template=', 'shop');
fs.writeFileSync(path.join(base, 'shop', 'a.txt'), 'one\n');
git(path.join(base, 'shop'), 'add', '.');
git(path.join(base, 'shop'), 'commit', '-qm', 'first');
await warm(base, { 'swarmbox-worktree': PROGRAM });

async function world(t, { options } = {}) {
  const dir = fs.realpathSync(tempDir(t));
  const home = path.join(dir, 'home');
  const repo = path.join(home, 'shop');
  fs.cpSync(path.join(base, 'shop'), repo, { recursive: true });
  const p = programs(dir, { 'swarmbox-worktree': `${base}/swarmbox-worktree "$@"; s=$?; while [ "$1" = status ] && [ -e ${dir}/slow ]; do sleep 0.01; done; echo "$1" >> ${dir}/done; exit $s`, 'no-tabs': 'echo "[]"' });
  const tabs = fakeTabs();
  const env = { ...WHO, ...p.env, SB_TABS_BIN: '/nowhere/hc', SWARMBOX_TEST_TABS_BIN: p.file('no-tabs'), SWARMBOX_AGENTS_CMD: agentsIn(dir), SB_DATA_DIR: path.join(dir, 'data'), XDG_CONFIG_HOME: path.join(home, '.config') };
  const again = () => serve(t, dir, { env, tabs, ...options });
  const s = await again();
  const w = { ...s, dir, home, repo, tabs, p, again, env };
  w.by = async (...args) => JSON.parse((await promisify(execFile)(p.file('swarmbox-worktree'), args, { env: { ...process.env, ...env, HOME: home } })).stdout);
  w.made = (name) => w.by('create', repo, '--branch', name);
  /** A worktree with an agent in it: { path, tab, session } */
  w.agent = async (name, at) => {
    const wt = at ? null : await w.made(name);
    const row = tabs.row({ agent: 'demo', dir: at || wt.path, title: name, status: { state: 'idle' }, ...(wt ? { worktree: { path: wt.path, branch: wt.branch, base: wt.base } } : {}) });
    tabs.change();
    const session = await until(async () => (await w.api.get('/v1/sessions')).sessions.find((x) => x.title === name), `the session ${name}`);
    return { path: at || wt.path, tab: row.tab, session: session.id };
  };
  w.write = (where, text, commit) => { fs.writeFileSync(path.join(where, 'a.txt'), text); if (commit) git(where, 'commit', '-qam', commit); };
  w.turn = (a) => { tabs.set(a.tab, { state: 'working' }); tabs.set(a.tab, { state: 'idle' }); };
  w.sent = (a) => tabs.ran.filter((r) => r[0] === 'send' && r[1] === a.tab).map((r) => r.at(-1));
  w.act = async (...what) => { const o = await w.api.does(...what); return o.job || o.result; };
  w.told = async (type) => (await w.api.get('/v1/events?limit=1000&after=' + `${w.cursor}`)).events.filter((e) => e.type === type);
  w.cursor = (await s.api.get('/v1/sessions')).cursor;
  return w;
}
const over = (w, job) => until(async () => { const j = await w.api.get(`/v1/jobs/${job.id}`); return j.state !== 'running' && j; }, 'the end of the job');

describe('worktrees', { concurrency: 8 }, () => {
  test('a worktree made elsewhere is there with its session, is merged only by itself, and nothing removes it', async (t) => {
    const w = await world(t);
    const at = path.join(w.dir, 'elsewhere');
    git(w.repo, 'worktree', 'add', '-q', '-b', 'theirs', at);
    const one = async () => (await w.api.group('worktrees')).worktrees.find((x) => x.branch === 'theirs');
    assert.deepEqual([(await one()).path, (await one()).outside, (await one()).managed, (await one()).empty], [at, true, false, true]);
    const { session } = await w.api.post('/v1/sessions', opening({ view: 'terminal', folder: { root: 'box', path: at.slice(1) } }));
    assert.deepEqual([session.worktree.branch, session.worktree.base, session.worktree.id], ['theirs', 'main', (await one()).worktree]);
    await w.api.does('worktrees', 'adopt', at, { base: 'main' });
    await w.api.act(session.id, 'actions', ask({ action: 'close' }));
    assert.deepEqual(await w.act('worktrees', 'tidy', at), { removed: false });
    w.write(at, 'two\n', 'theirs');
    assert.deepEqual((await w.act('repositories', 'merge_all', w.repo)).left.map((x) => x.reason), ['outside']);
    assert.equal((await w.act('worktrees', 'merge', at, { clean: true })).cleaned, false);
    assert.equal(fs.existsSync(at), true);
  });

  test('a settled session whose worktree was cleaned has it again, in the same folder, when it is resumed', async (t) => {
    const w = await world(t);
    const { session: s } = await w.api.post('/v1/sessions', opening({ view: 'terminal', folder: { root: 'home', path: 'shop' }, worktree: { base: null } }));
    const dir = (await w.api.group('worktrees')).worktrees[0].path;
    await w.api.act(s.id, 'actions', ask({ action: 'park' }));
    const old = async () => (await w.api.group('worktrees/old')).items.find((x) => x.path === dir);
    assert.deepEqual([(await old()).candidate, (await old()).held], [true, []]);
    w.write(dir, 'two\n', 'mine');
    assert.match((await old()).held[0], /settled session, and it is not merged/);
    await w.by('merge', dir, '--clean');
    assert.equal(fs.existsSync(dir), false);
    const back = (await w.api.act(s.id, 'actions', ask({ action: 'resume' }))).session;
    assert.deepEqual([fs.readFileSync(path.join(dir, 'a.txt'), 'utf8'), back.worktree, back.state === 'parked'], ['two\n', s.worktree, false]);
  });

  test('a worktree shows what it holds, who is in it and the name its session gives it', async (t) => {
    const w = await world(t);
    const a = await w.agent('calc');
    w.write(a.path, 'two\n');
    const { worktrees: [one] } = await w.api.group('worktrees');
    assert.deepEqual([one.path, one.branch, one.dirty, one.waiting, one.agents.map((x) => x.session)], [a.path, 'calc', true, null, [a.session]]);
    assert.equal((await w.api.session(a.session)).worktree.id, one.worktree);
    assert.equal((await w.api.group(`worktrees/status?worktree=${one.worktree}`)).path, a.path);
    assert.equal((await w.api.bad('GET', '/v1/worktrees/status?worktree=wt_0000000000')).code, 'not_a_worktree');
    assert.equal((await w.api.bad('GET', '/v1/worktrees/status?worktree=relative')).code, 'bad_path');
    assert.match((await w.api.group(`worktrees/diff?worktree=${one.worktree}`)).diff, /^$|a\.txt/);
  });

  test('a session opened in a worktree nobody is in is of that worktree, and a part of a repository begins in the same part of a new one', async (t) => {
    const w = await world(t);
    const wt = await w.made('calc');
    const { session: s } = await w.api.post('/v1/sessions', opening({ agent: 'demo', view: 'terminal', folder: { root: 'box', path: wt.path.slice(1) } }));
    assert.deepEqual([s.worktree.branch, s.worktree.base], ['calc', 'main']);
    fs.mkdirSync(path.join(w.repo, 'mobile'));
    fs.writeFileSync(path.join(w.repo, 'mobile', 'b.txt'), 'x');
    git(w.repo, 'add', '.');
    git(w.repo, 'commit', '-qm', 'a part');
    const { session: p } = await w.api.post('/v1/sessions', opening({ agent: 'demo', view: 'terminal', folder: { root: 'home', path: 'shop/mobile' }, worktree: { base: null } }));
    assert.match(p.folder.path, /\/mobile$/);
    const { session: main } = await w.api.post('/v1/sessions', opening({ agent: 'demo', view: 'terminal', folder: { root: 'home', path: 'shop' } }));
    assert.equal(main.worktree, null);
  });

  test('a worktree another program made is adopted, and a session opened in it has its base', async (t) => {
    const w = await world(t);
    git(w.repo, 'branch', 'develop');
    const { root } = await w.api.group('worktrees/place');
    const dir = path.join(root, 'shop', 'other-1');
    git(w.repo, 'worktree', 'add', '-q', '-b', 'other/one', dir, 'develop');
    const r = await w.act('worktrees', 'adopt', dir, { base: 'develop' });
    assert.deepEqual([r.branch, r.base], ['other/one', 'develop']);
    const { session: s } = await w.api.post('/v1/sessions', opening({ agent: 'demo', view: 'terminal', folder: { root: 'box', path: dir.slice(1) } }));
    assert.deepEqual([s.worktree.id, s.worktree.branch, s.worktree.base], [r.worktree, 'other/one', 'develop']);
    assert.equal((await w.api.refuses('worktrees', 'adopt', w.repo)).code, 'not_a_worktree');
  });

  test('merging tells the world, and with clean the worktree, its branch and its agent go', async (t) => {
    const w = await world(t);
    const a = await w.agent('calc');
    w.write(a.path, 'two\n', 'two');
    const r = await w.act('worktrees', 'merge', a.path, { clean: true });
    assert.deepEqual([r.branch, r.base, r.cleaned, r.after], ['calc', 'main', true, null]);
    assert.equal(fs.readFileSync(path.join(w.repo, 'a.txt'), 'utf8'), 'two\n');
    assert.equal(fs.existsSync(a.path), false);
    assert.deepEqual((await w.told('worktree.merged')).map((e) => [e.data.branch, e.data.into, e.data.commit]), [['calc', 'main', git(w.repo, 'rev-parse', 'HEAD')]]);
    assert.equal((await w.told('session.closed')).length, 1);
    assert.equal(w.tabs.rows.length, 0);
  });

  test('a merge that conflicts is refused with its files, and nothing changes', async (t) => {
    const w = await world(t);
    const a = await w.agent('calc');
    w.write(a.path, 'two\n', 'two');
    w.write(w.repo, 'three\n', 'three');
    const no = await w.api.refuses('worktrees', 'merge', a.path, { clean: true });
    assert.deepEqual([no.code, no.fields.conflict_files], ['merge_conflict', ['a.txt']]);
    assert.equal(w.tabs.rows.length, 1);
    assert.deepEqual(await w.told('worktree.merged'), []);
    assert.equal((await w.api.refuses('worktrees', 'sync', a.path)).code, 'sync_conflict');
  });

  test('commit and merge: the box merges once a turn ends with everything committed, and not before', async (t) => {
    const w = await world(t);
    const a = await w.agent('calc');
    w.write(a.path, 'two\n');
    const r = await w.act('worktrees', 'commit', a.path, { then: { clean: true } });
    assert.equal(r.agent.session, a.session);
    assert.equal(r.waiting.options.clean, true);
    assert.match(w.sent(a)[0], /^\[UI action\] Review our uncommitted changes/);
    const looks = () => fs.readFileSync(path.join(w.dir, 'done'), 'utf8').split('\n').filter((l) => l === 'status').length;
    const before = looks();
    w.turn(a); // a question: nothing committed
    await until(async () => (await w.told('session.turn_ended')).length === 1);
    await until(() => looks() > before, 'the look at the worktree'); // a turn that ends during it is not looked at
    assert.deepEqual([(await w.told('worktree.merged')).length, (await w.api.group('worktrees')).worktrees.length], [0, 1]);
    git(a.path, 'commit', '-qam', 'two');
    w.turn(a);
    await until(async () => (await w.told('worktree.merged')).length === 1);
    await until(() => !fs.existsSync(a.path));
    await until(() => w.tabs.rows.length === 0);
    assert.deepEqual(await w.told('worktree.merge_failed'), []);
  });

  test('a look at a worktree writes nothing in its index: an agent may commit at that moment', async (t) => {
    const w = await world(t);
    const { path: dir } = await w.made('calc');
    const index = path.resolve(dir, git(dir, 'rev-parse', '--git-path', 'index'));
    fs.utimesSync(path.join(dir, 'a.txt'), 1, 1); // git would write what it learnt of it
    const was = fs.statSync(index);
    assert.equal((await w.by('status', dir)).dirty, false);
    const now = fs.statSync(index);
    assert.deepEqual([now.ino, now.mtimeMs], [was.ino, was.mtimeMs]);
  });

  test('a turn that ends while the one before is looked at is looked at too', async (t) => {
    const w = await world(t);
    const a = await w.agent('calc');
    w.write(a.path, 'two\n');
    await w.act('worktrees', 'commit', a.path, { then: {} });
    const asked = () => w.p.calls('swarmbox-worktree').filter((l) => l.startsWith('status')).length;
    const before = asked();
    fs.writeFileSync(path.join(w.dir, 'slow'), '');
    w.turn(a); // nothing committed
    await until(() => asked() > before, 'the look');
    await until(async () => (await w.told('session.turn_ended')).length === 1);
    git(a.path, 'commit', '-qam', 'two');
    w.turn(a);
    await until(async () => (await w.told('session.turn_ended')).length === 2);
    fs.unlinkSync(path.join(w.dir, 'slow'));
    await until(async () => (await w.told('worktree.merged')).length === 1, 'the merge');
  });

  test('a conflict is given to the agent once, and is then told as a merge that will not be made', async (t) => {
    const w = await world(t);
    const a = await w.agent('calc');
    w.write(a.path, 'two\n', 'two');
    await w.act('worktrees', 'commit', a.path, { then: {} });
    w.write(w.repo, 'three\n', 'three');
    w.turn(a);
    await until(() => w.sent(a).length === 2);
    assert.match(w.sent(a)[1], /git merge main/);
    assert.equal((await w.api.group(`worktrees/status?worktree=${a.path}`)).waiting.resolving, true);
    w.turn(a);
    const [e] = await until(async () => { const l = await w.told('worktree.merge_failed'); return l.length && l; });
    assert.deepEqual([e.data.reason, e.data.files, e.session_id], ['conflict', [{ root: 'session', path: 'a.txt' }], a.session]);
    assert.equal((await w.api.group(`worktrees/status?worktree=${a.path}`)).waiting, null);
  });

  test('a merge that waited is not made into a base with changes of its own, nor when it landed by another way', async (t) => {
    const w = await world(t);
    const [a, b, c] = [await w.agent('calc'), await w.agent('docs'), await w.agent('none')];
    git(w.repo, 'init', '-q', '--bare', path.join(w.dir, 'origin'));
    git(w.repo, 'remote', 'add', 'origin', path.join(w.dir, 'origin'));
    git(w.repo, 'push', '-qu', 'origin', 'main');
    w.write(b.path, 'by pull request\n', 'two');
    git(b.path, 'push', '-q', 'origin', 'HEAD:main');
    for (const x of [a, b, c]) await w.act('worktrees', 'commit', x.path, { then: {} });
    w.turn(b);
    w.turn(c);
    await until(async () => (await w.told('worktree.merge_failed')).length === 2);
    w.write(a.path, 'two\n', 'two');
    fs.writeFileSync(path.join(w.repo, 'a.txt'), 'mine\n');
    w.turn(a);
    const failed = await until(async () => { const l = await w.told('worktree.merge_failed'); return l.length === 3 && l; });
    assert.deepEqual(Object.fromEntries(failed.map((e) => [e.session_id, e.data.reason])), { [a.session]: 'base_dirty', [b.session]: 'landed', [c.session]: 'nothing' });
    assert.equal(fs.readFileSync(path.join(w.repo, 'a.txt'), 'utf8'), 'mine\n');
  });

  test('whoever looks at a repository has it fetched, at most once a minute', async (t) => {
    let now = Date.now();
    const w = await world(t, { options: { now: () => now } });
    const fetches = () => w.p.calls('swarmbox-worktree').filter((c) => c.startsWith('fetch ')).length;
    const look = () => w.api.group(`repositories/status?path=${w.repo}`);
    await look();
    await look();
    await until(() => fetches() === 1);
    now += 61000;
    await look();
    await until(() => fetches() === 2);
  });

  test('what waits is given up on demand, when its agent closes, and when nothing is committed in time', async (t) => {
    let now = Date.now();
    const w = await world(t, { options: { now: () => now } });
    const a = await w.agent('calc');
    w.write(a.path, 'two\n');
    await w.act('worktrees', 'commit', a.path, { then: {} });
    assert.deepEqual(await w.act('worktrees', 'cancel_merge', a.path), { cancelled: true });
    assert.deepEqual(await w.act('worktrees', 'cancel_merge', a.path), { cancelled: false });
    await w.act('worktrees', 'commit', a.path, { then: {} });
    now += 2 * 3600000;
    w.turn(a);
    await until(async () => (await w.told('worktree.merge_failed')).length === 1);
    await w.act('worktrees', 'commit', a.path, { then: {} });
    w.tabs.rows = [];
    w.tabs.change();
    await until(async () => (await w.told('worktree.merge_failed')).length === 2);
    assert.deepEqual((await w.told('worktree.merge_failed')).map((e) => e.data.reason), ['expired', 'closed']);
    assert.equal((await w.api.refuses('worktrees', 'commit', a.path)).code, 'no_agent_here');
  });

  test('a merge that waited is made after the core fell, once, also when it fell between the merge and telling it', async (t) => {
    const w = await world(t);
    const a = await w.agent('calc');
    const b = await w.agent('other');
    w.write(a.path, 'two\n');
    await w.act('worktrees', 'commit', a.path, { then: { clean: true } });
    w.kill();
    git(a.path, 'commit', '-qam', 'two'); // its turn ended while nobody looked
    const two = await w.again();
    await until(() => !fs.existsSync(a.path));
    await until(async () => (await two.api.get('/v1/sessions')).sessions.length === 1);
    two.kill();
    // merged, and the core fell before it told
    fs.writeFileSync(path.join(b.path, 'b.txt'), 'b\n');
    git(b.path, 'add', '.');
    git(b.path, 'commit', '-qm', 'b');
    await w.by('merge', b.path);
    const file = path.join(w.dir, 'state', 'swarmbox', 'core', 'merges.json');
    const session = b.session;
    fs.writeFileSync(file, JSON.stringify({ waiting: [{ path: b.path, since: Date.now(), resolving: false, merging: true, session, request: ask().request, options: {}, branch: 'other', base: 'main', repo: w.repo }] }));
    const head = git(w.repo, 'rev-parse', 'HEAD');
    const three = await w.again();
    const told = async (type) => (await three.api.get(`/v1/events?limit=1000&after=${w.cursor}`)).events.filter((e) => e.type === type);
    await until(async () => (await told('worktree.merged')).length === 2);
    assert.deepEqual((await told('worktree.merged')).map((e) => e.data.branch), ['calc', 'other']);
    assert.equal(git(w.repo, 'rev-parse', 'HEAD'), head);
    assert.deepEqual(await told('worktree.merge_failed'), []);
    assert.deepEqual(JSON.parse(fs.readFileSync(file)).waiting, []);
  });

  test('an empty worktree nobody is in is tidied away; one with work, or with somebody in it, stays', async (t) => {
    const w = await world(t);
    const a = await w.agent('busy');
    const [empty, work] = [await w.made('empty'), await w.made('work')];
    w.write(work.path, 'two\n');
    assert.deepEqual(await Promise.all([a, empty, work].map((x) => w.act('worktrees', 'tidy', x.path))), [{ removed: false }, { removed: true }, { removed: false }]);
    assert.equal((await w.api.refuses('worktrees', 'remove', work.path)).code, 'dirty_worktree');
    await w.act('worktrees', 'remove', work.path, { force: true });
    await w.act('worktrees', 'remove', a.path);
    assert.equal(w.tabs.rows.length, 0);
  });

  test('an empty worktree goes with the last session in it: not while one is parked there, never with work in it', async (t) => {
    const w = await world(t);
    const [a, b] = [await w.agent('empty'), await w.agent('work')];
    w.write(b.path, 'two\n');
    const act = (s, action) => w.api.act(s.session, 'actions', ask({ action }));
    await act(a, 'park');
    assert.deepEqual(await w.act('worktrees', 'tidy', a.path), { removed: false });
    const { worktrees } = await w.api.group('worktrees');
    assert.deepEqual(worktrees.find((x) => x.path === a.path).agents.map((x) => x.state), ['parked']);
    assert.equal((await w.api.refuses('worktrees', 'commit', a.path)).code, 'no_agent_here');
    assert.deepEqual((await w.api.group(`repositories/check?path=${a.path}`)).here, []);
    await act(a, 'close');
    await act(b, 'close');
    await until(() => !fs.existsSync(a.path), 'the empty one to go');
    assert.deepEqual(await w.act('worktrees', 'tidy', b.path), { removed: false });
    assert.deepEqual(await w.act('worktrees', 'tidy', a.path), { removed: true });
  });

  test('a worktree removed while the box is already removing it is removed, not a failure', async (t) => {
    const w = await world(t);
    const { path: dir } = await w.made('empty');
    const [one, two] = await Promise.all([w.act('worktrees', 'tidy', dir), w.act('worktrees', 'remove', dir)]);
    assert.deepEqual([one.removed, two.ok, fs.existsSync(dir)], [true, true, false]);
  });

  test('a session parked in a worktree goes when the worktree is removed', async (t) => {
    const w = await world(t);
    const a = await w.agent('calc');
    await w.api.act(a.session, 'actions', ask({ action: 'park' }));
    await w.act('worktrees', 'remove', a.path);
    assert.deepEqual((await w.api.get('/v1/sessions')).sessions, []);
  });

  test('all that is ready is merged; the rest is left with its reason, and nothing is tried after a failure', async (t) => {
    const w = await world(t);
    const file = (dir, name) => { fs.writeFileSync(path.join(dir, name), name); git(dir, 'add', '.'); git(dir, 'commit', '-qm', name); };
    const [one, two, dirty, bad] = await Promise.all(['one', 'two', 'dirty', 'bad'].map((n) => w.made(n)));
    await w.made('empty');
    file(one.path, '1');
    w.write(bad.path, 'bad\n', 'bad');
    w.write(two.path, 'two\n', 'two');
    w.write(dirty.path, 'x\n');
    w.write(w.repo, 'main\n', 'main');
    const r = await w.act('repositories', 'merge_all', w.repo, { clean: true, verify: true });
    assert.deepEqual(r.merged.map((m) => m.branch), ['one']);
    assert.deepEqual(Object.fromEntries(r.left.map((x) => [x.branch, x.reason])), { two: 'blocked', bad: 'blocked', dirty: 'uncommitted', empty: 'nothing_to_merge' });
    assert.deepEqual(r.after, { by: 'nobody', push: false, problem: null });
  });

  test('after a merge the agent of the main checkout checks; without one the box does, as a job, and pushes what passed', async (t) => {
    const w = await world(t);
    const origin = path.join(w.dir, 'origin.git');
    git(w.repo, 'init', '-q', '--bare', origin);
    fs.writeFileSync(path.join(w.repo, 'Makefile'), 'test:\n\t@grep -q ok a.txt\n');
    git(w.repo, 'add', '.');
    git(w.repo, 'remote', 'add', 'origin', origin);
    git(w.repo, 'commit', '-qm', 'make');
    git(w.repo, 'push', '-qu', 'origin', 'main');
    const one = await w.made('one');
    w.write(one.path, 'ok\n', 'ok');
    const r = await w.act('worktrees', 'merge', one.path, { clean: true, verify: true, push: true });
    assert.deepEqual([r.after.by, r.after.push], ['box', true]);
    const j = await over(w, { id: r.after.job });
    assert.deepEqual([j.kind, j.state, j.result, j.detail.exit_code], ['repositories.verify', 'done', { pushed: true }, 0]);
    assert.equal(git(origin, 'rev-parse', 'main'), git(w.repo, 'rev-parse', 'main'));
    w.write(w.repo, 'no\n', 'breaks');
    const bad = await over(w, await w.act('repositories', 'verify', w.repo, { push: true }));
    assert.deepEqual([bad.state, bad.problem.code], ['failed', 'checks_failed']);
    assert.notEqual(git(origin, 'rev-parse', 'main'), git(w.repo, 'rev-parse', 'main'));
    const a = await w.agent('main', w.repo);
    const o = await w.act('repositories', 'verify', w.repo, { push: true });
    assert.deepEqual([o.by, o.agent.session], ['agent', a.session]);
    assert.match(w.sent(a)[0], /`make test`.*push main to origin/);
  });

  test('a push shows its hook and what it said; refused, the agent of the main checkout is asked to fix it', async (t) => {
    const w = await world(t);
    const origin = path.join(w.dir, 'origin.git');
    git(w.repo, 'init', '-q', '--bare', origin);
    git(w.repo, 'remote', 'add', 'origin', origin);
    const hook = path.join(w.repo, '.git', 'hooks', 'pre-push');
    fs.mkdirSync(path.dirname(hook));
    fs.writeFileSync(hook, '#!/bin/sh\necho "2 tests failed" >&2\nexit 1\n', { mode: 0o755 });
    assert.equal((await w.api.refuses('repositories', 'fix_push', w.repo)).code, 'no_failed_push');
    const no = await over(w, await w.act('repositories', 'push', w.repo));
    assert.deepEqual([no.state, no.problem.code, no.detail.phase], ['failed', 'push_failed', 'hook']);
    assert.match(no.detail.output, /2 tests failed/);
    assert.equal((await w.api.refuses('repositories', 'fix_push', w.repo)).code, 'no_main_agent');
    const a = await w.agent('main', w.repo);
    await w.act('repositories', 'fix_push', w.repo);
    assert.match(w.sent(a)[0], /refused by the pre-push hook/);
    assert.equal((await w.api.group(`repositories/status?path=${w.repo}`)).job.id, no.id);
    fs.writeFileSync(hook, '#!/bin/sh\nexit 0\n', { mode: 0o755 });
    const yes = await over(w, await w.act('repositories', 'push', w.repo));
    assert.deepEqual([yes.state, yes.result.up_to_date, yes.detail.phase], ['done', false, 'send']);
    assert.ok(yes.detail.hook_ms >= 0);
  });

  test('where a new agent would start says who is there and who is beside it', async (t) => {
    const w = await world(t);
    const here = (p) => w.api.group(`repositories/check?path=${encodeURIComponent(p)}`);
    assert.deepEqual([(await here(w.home)).repository, (await here(w.repo)).here, (await here(w.repo)).when], [null, [], 'ask']);
    const a = await w.agent('calc');
    const m = await w.agent('main', w.repo);
    const o = await here(w.repo);
    assert.deepEqual([o.repository.root, o.branch, o.here.map((x) => x.session), o.beside.map((x) => x.session)], [w.repo, 'main', [m.session], [a.session]]);
    const inside = await here(a.path);
    assert.deepEqual([inside.here.map((x) => x.session), inside.beside], [[a.session], []]);
    const { repositories } = await w.api.group('repositories');
    assert.deepEqual(repositories.map((r) => [r.path, r.branch]), [[w.repo, 'main']]);
  });

  test('folders: what is in one, the last used, and a new one made whole or not at all', async (t) => {
    const w = await world(t);
    const o = await w.api.group('folders/in');
    assert.deepEqual([o.path, o.folders.map((f) => [f.name, f.repository])], [w.home, [['shop', true]]]);
    assert.equal((await w.api.bad('GET', '/v1/folders/in?path=/nowhere/at/all')).code, 'not_a_folder');
    const made = path.join(w.home, 'deep', 'new');
    assert.equal((await w.act('folders', 'create', made, { git: true })).repository, true);
    assert.equal((await w.api.refuses('folders', 'create', made)).code, 'folder_exists');
    assert.equal((await w.api.refuses('folders', 'create', path.join(w.repo, 'a.txt', 'x'))).code, 'folder_failed');
    fs.mkdirSync(path.join(w.home, 'locked'), { mode: 0o500 });
    if (process.getuid() !== 0) assert.equal((await w.api.refuses('folders', 'create', path.join(w.home, 'locked', 'x'))).code, 'folder_failed');
    fs.writeFileSync(w.p.file('git'), '#!/bin/sh\necho "fatal: cannot write the repository" >&2\nexit 128\n', { mode: 0o755 });
    assert.match((await w.api.refuses('folders', 'create', path.join(w.home, 'teams', 'red'), { git: true })).message, /cannot write the repository/);
    assert.equal(fs.existsSync(path.join(w.home, 'teams')), false);
    await w.act('folders', 'used', w.repo);
    await w.act('folders', 'used', made);
    assert.deepEqual((await w.api.group('folders')).recent.map((f) => f.path), [made, w.repo]);
  });

  test('the agents are written to in their language', async (t) => {
    const w = await world(t);
    const a = await w.agent('calc');
    const { revision } = await w.api.group('settings');
    await w.act('settings', 'set', null, { revision, values: { 'language.agents': 'pt-BR' } });
    await w.act('worktrees', 'resolve', a.path);
    assert.match(w.sent(a)[0], /Traga a main .*responda em português/s);
  });
});

test('a worktree is made by whoever has no session to put in it, and the old ones are listed before anything goes', async (t) => {
  const w = await world(t);
  const made = await w.act('worktrees', 'create', w.repo, { branch: 'mine' });
  assert.deepEqual([made.branch, made.base, fs.existsSync(path.join(made.path, 'a.txt'))], ['mine', 'main', true]);
  assert.match(made.worktree, /^wt_/);
  assert.equal((await w.api.group('worktrees/old?days=0')).dry_run, true);
  assert.equal((await w.api.wrong('worktrees/old?days=soon')).code, 'bad_request');
  assert.equal((await w.api.refuses('worktrees', 'create', 'shop')).code, 'bad_path');
});
