// What a group of the core decides by itself (container/core/groups): with a box in memory, so that each answer of a program can be given. How the groups work
// with the real programs: test_core_worktrees.mjs, test_core_groups.mjs, test_core_look.mjs.
import { test } from 'node:test';
import { assert, fs, path, tempDir } from '../support/core/kit.mjs';
import agentsGroup from '../../container/core/groups/agents.mjs';
import browserGroup from '../../container/core/groups/browser.mjs';
import clientsGroup from '../../container/core/groups/clients.mjs';
import containersGroup from '../../container/core/groups/containers.mjs';
import { gitOf } from '../../container/core/groups/git.mjs';
import { isVerified, normalize, publisherOf } from '../../container/core/groups/mcp-registry.mjs';
import foldersGroup from '../../container/core/groups/folders.mjs';
import mcpGroup from '../../container/core/groups/mcp.mjs';
import powerGroup from '../../container/core/groups/power.mjs';
import repositoriesGroup, { written } from '../../container/core/groups/repositories.mjs';
import settingsGroup from '../../container/core/groups/settings.mjs';
import screensGroup from '../../container/core/groups/screens.mjs';
import worktreesGroup from '../../container/core/groups/worktrees.mjs';

const fails = (code, o = {}, more = {}) => ({ ok: false, code, out: Object.keys(o).length ? JSON.stringify(o) : '', err: '', ...more });
/** `answers(args)`: what a program prints as JSON, or `fails(...)`. */
function boxOf(t, answers = () => ({})) {
  const dir = fs.realpathSync(tempDir(t));
  const b = {
    dir, stateDir: path.join(dir, 'state'), home: dir, env: {}, ran: [], said: [], told: [], lines: [], closed: [], folk: [], work: [], now: () => 1e6, refuses: null,
    settings: { get: () => 'en-US' }, jobs: () => b.work, changed: () => {}, log: (l) => b.lines.push(l), crash: () => {}, beginFor: () => async () => ({}),
    run: async (bin, args, options) => { b.ran.push(args.join(' ')); b.stdin = options && options.stdin; const o = answers(args); return o && o.ok === false ? o : { ok: true, code: 0, out: JSON.stringify(o), err: '' }; },
    people: { list: () => b.folk, say: async (session, text, r, why) => { if (b.refuses) throw Object.assign(new Error('no'), { code: b.refuses }); b.said.push([session, why, text]); }, close: async (session) => { b.closed.push(session); } },
  };
  b.told = [];
  const list = b.told;
  b.told = (e) => list.push(e);
  b.events = list;
  b.person = (session, where, more = {}) => ({ session, tab: `t${b.folk.length}`, title: session, agent: 'demo', state: 'idle', path: where, changed_at: '1', ...more });
  return b;
}
const request = { id: 'req_1' };
const refused = async (p, code, status) => { try { await p; } catch (err) { assert.equal(err.code, code); if (status) assert.equal(err.status, status); return err; } throw new Error(`not refused with ${code}`); };
const job = () => { const j = { details: [], tell: (d) => j.details.push(d) }; return j; };

// ---- the repositories

const REPO = { repo_root: '/r', branch: 'main', head: 'h1', verify_cmd: 'make test' };
function repositories(t, more = {}, say = {}) {
  const b = boxOf(t, ([verb]) => say[verb] ?? (verb === 'repo-status' ? { ...REPO, ...more } : { exit_code: 0, output: 'fine' }));
  b.group = repositoriesGroup(b);
  b.verbs = () => b.ran.map((r) => r.split(' ')[0]);
  return b;
}

test('checking a repository sends nothing unless it is asked, and never after a check that failed', async (t) => {
  const b = repositories(t);
  const plain = await b.group.actions.verify('/r', {}, { request });
  const j = job();
  assert.deepEqual(await plain.work(j), { result: { pushed: false } });
  assert.deepEqual([b.verbs(), plain.detail.push, j.details.at(-1).exit_code, j.details.at(-1).output], [['repo-status', 'verify'], false, 0, 'fine']);
  const sends = await b.group.actions.verify('/r', { push: true }, { request });
  assert.deepEqual(await sends.work(job()), { result: { pushed: true } });
  assert.deepEqual(b.verbs().slice(-2), ['verify', 'push']);
  const bad = repositories(t, {}, { verify: fails(1, { err: 'checks_failed', msg: 'red', exit_code: 3, output: 'boom' }) });
  const work = await bad.group.actions.verify('/r', { push: true }, { request });
  const k = job();
  await refused(work.work(k), 'checks_failed', 409);
  assert.deepEqual([bad.verbs(), k.details.at(-1).exit_code, k.details.at(-1).output], [['repo-status', 'verify'], 3, 'boom']);
  const silent = repositories(t, {}, { verify: fails(1) });
  const s = job();
  await refused((await silent.group.actions.verify('/r', {}, { request })).work(s), 'checks_failed');
  assert.deepEqual([s.details.at(-1).exit_code, s.details.at(-1).output], [1, '']);
  assert.deepEqual(await repositories(t, { verify_cmd: '' }).group.actions.verify('/r', {}, { request }), { by: 'nobody', push: false, problem: null });
});

test('a push tells its phases, whether what it sends was checked, and what it did', async (t) => {
  const pushed = async (more, say, jobs = []) => {
    const b = repositories(t, more, say);
    b.work = jobs;
    const j = job();
    const { result } = await (await b.group.actions.push('/r')).work(j);
    return [result, j.details];
  };
  const checked = (state, head) => [{ target: '/r', kind: 'repositories.verify', state, detail: { head } }];
  const [result, [first]] = await pushed({}, { push: {} });
  assert.deepEqual(result, { commits: null, up_to_date: false, from: '', head: '', branch: 'main', upstream: '' });
  assert.deepEqual(first, { phase: 'send', hook: '', hook_ms: null, branch: 'main', upstream: '', head: 'h1', checked: false, output: '' });
  assert.deepEqual((await pushed({ upstream: 'o/main' }, { push: { commits: 2, up_to_date: true, from: 'a', head: 'b', branch: 'x' } }))[0], { commits: 2, up_to_date: true, from: 'a', head: 'b', branch: 'x', upstream: 'o/main' });
  const seen = async (...a) => (await pushed({}, { push: {} }, checked(...a)))[1][0].checked;
  assert.deepEqual([await seen('done', 'h1'), await seen('failed', 'h1'), await seen('done', 'h0')], [true, false, false]);
  assert.deepEqual((await pushed({}, { push: {} }, [{ ...checked('done', 'h1')[0], target: '/other' }]))[1][0].checked, false, 'the check of another repository');
  assert.equal(written('a\nold', 'x\rnew\r\nz'), 'a\nnew\nz');
});

test('merging all: with nothing chosen nothing is squashed, cleaned, checked or sent; what is left says why', async (t) => {
  const b = repositories(t);
  const calls = [];
  const wt = (name, more) => ({ path: `/w/${name}`, branch: name, ahead: 1, can_merge: true, ...more });
  let rows = [wt('a')];
  b.worktrees = { list: async () => rows, waits: (p) => p === '/w/later', merge: async (p, options) => { calls.push(options); if (p === '/w/bad') throw Object.assign(new Error('odd'), { fields: { n: 1 } }); return { branch: p.slice(3) }; } };
  const began = [];
  let answer = { result: { by: 'nobody' } };
  const all = (args) => b.group.actions.merge_all('/r', args, { begin: async (_, o) => { began.push(o); return answer; } });
  assert.deepEqual(await all({}), { merged: [{ path: '/w/a', branch: 'a' }], left: [], after: null });
  assert.deepEqual([calls, began], [[{ squash: false, clean: false, verify: false, push: false }], []]);
  assert.deepEqual((await all({ squash: true, clean: true, verify: true, push: true })).after, { by: 'nobody' });
  assert.deepEqual(calls[1], { squash: true, clean: true, verify: false, push: false }, 'each one: the check and the push are once, for all');
  assert.deepEqual(began[0], { action: 'verify', target: '/r', args: { push: true, merged: { branches: ['a'], commits: [], files: [] } } });
  answer = { job: { id: 'job_1', detail: { cmd: 'make' } } };
  assert.deepEqual((await all({ verify: true })).after, { by: 'box', push: false, job: 'job_1', cmd: 'make' });
  rows = [wt('later'), wt('dirty', { dirty: true }), wt('none', { ahead: 0 }), wt('in', { landed_upstream: true, base_upstream: 'o/main' }), wt('files', { can_merge: false, conflict_files: ['a', 'b'] }),
    wt('why', { can_merge: false, merge_block: { msg: 'locked' }, conflict_files: ['a'] }), wt('bare', { can_merge: false }), wt('bad'), wt('next')];
  const { merged, left, after } = await all({ verify: true });
  assert.deepEqual([merged, after], [[], null], 'nothing merged: nothing to check');
  assert.deepEqual(left.map((x) => [x.branch, x.reason, x.message]), [['later', 'waits_for_commit', ''], ['dirty', 'uncommitted', ''], ['none', 'nothing_to_merge', ''], ['in', 'landed', 'already in o/main'],
    ['files', 'blocked', 'a, b'], ['why', 'blocked', 'locked'], ['bare', 'blocked', ''], ['bad', 'failed', 'odd'], ['next', 'not_tried', '']]);
  assert.equal(left[7].n, 1);
});

test('only the push that failed last is given to be fixed, in the words of where it stopped', async (t) => {
  const root = tempDir(t);
  fs.mkdirSync(path.join(root, '.git'));
  const b = repositories(t, { repo_root: fs.realpathSync(root) });
  const last = (kind, state, detail = {}) => { b.work = [{ target: fs.realpathSync(root), kind, state, detail, problem: { message: 'no' } }]; return b.group.actions.fix_push(root, {}, { request }); };
  b.folk = [b.person('a', root)];
  for (const [kind, state] of [['repositories.push', 'done'], ['repositories.verify', 'failed']]) await refused(last(kind, state), 'no_failed_push');
  await last('repositories.push', 'failed', { hook: 'pre-push', phase: 'send' });
  assert.match(b.said[0][2], /main/);
  assert.doesNotMatch(b.said[0][2], /pre-push/, 'the hook had let it through');
});

// ---- git, and who is asked

test('a refusal of git keeps its code and what a client can read of it', async (t) => {
  const says = async (r) => { const { git } = gitOf(boxOf(t, () => r)); return refused(git(['merge', '/x']), r.want); };
  const err = await says({ ...fails(1, { ok: false, err: 'merge_conflict', msg: 'two files', conflict_files: ['a'], odd: { b: 1 }, list: [1], branch: null, ahead: 2 }), want: 'merge_conflict' });
  assert.deepEqual([err.message, err.fields, err.retryable], ['two files', { conflict_files: ['a'], branch: null, ahead: 2 }, false]);
  assert.equal((await says({ ...fails(1, {}, { err: 'swarmbox-worktree: broken' }), want: 'worktree_failed' })).message, 'broken');
  assert.equal((await says({ ...fails(1, { err: 'Not A Code' }), want: 'worktree_failed' })).message.length > 0, true);
  assert.equal((await says({ ...fails(127), want: 'worktree_failed' })).status, 503);
});

test('who is asked: the one named and no other, else one that is free, the last to have changed first', (t) => {
  const { chosen, onMain, within } = gitOf(boxOf(t));
  const p = (session, state, at) => ({ session, tab: `tab_${session}`, state, changed_at: at });
  const all = [p('q', 'waiting', '9'), p('w', 'working', '8'), p('old', 'idle', '1'), p('new', 'idle', '5')];
  assert.deepEqual([chosen(all).session, chosen(all.slice(0, 2)).session, chosen(all, 'q').session, chosen(all, 'tab_w').session, chosen(all, 'none'), chosen([])], ['new', 'w', 'q', 'w', null, null]);
  assert.deepEqual([onMain('/nowhere'), within('/nowhere')], [[], []]);
  const b = boxOf(t);
  const [main, tree, plain] = ['main', 'tree', 'plain'].map((n) => { const d = path.join(b.dir, n); fs.mkdirSync(path.join(d, 'sub'), { recursive: true }); return d; });
  fs.mkdirSync(path.join(main, '.git', 'worktrees', 'tree'), { recursive: true });
  fs.writeFileSync(path.join(tree, '.git'), `gitdir: ${path.join(main, '.git', 'worktrees', 'tree')}\n`);
  b.folk = [b.person('m', main), b.person('s', path.join(main, 'sub')), b.person('t', tree), b.person('p', plain), b.person('z', main, { state: 'parked' })];
  assert.deepEqual(gitOf(b).onMain(main).map((x) => x.session), ['m', 's'], 'not those of a worktree of it, of no repository, or parked');
});

// ---- the worktrees

function worktrees(t, say = {}) {
  const b = boxOf(t, ([verb]) => (typeof say[verb] === 'function' ? say[verb]() : say[verb]) ?? {});
  b.wt = path.join(b.dir, 'wt');
  fs.mkdirSync(b.wt);
  b.folk = [b.person('a', b.wt)];
  b.group = worktreesGroup(b);
  return b;
}
const MERGED = { branch: 'x', base: 'main', post_sha: 'c', repo_root: '/r', commits_list: [], files: [] };

test('a merge asked again after a fall does not say that nothing was there: nobody knows whether it was made', async (t) => {
  for (const err of ['nothing_to_merge', 'not_a_worktree']) {
    const b = worktrees(t, { merge: fails(1, { err, msg: 'no' }) });
    await refused(b.group.actions.merge(b.wt, {}, { request, again: true }), 'outcome_unknown', 409);
    await refused(b.group.actions.merge(b.wt, {}, { request }), err);
  }
  const b = worktrees(t, { merge: fails(1, { err: 'merge_conflict', msg: 'no' }) });
  await refused(b.group.actions.merge(b.wt, {}, { request, again: true }), 'merge_conflict');
});

test('whoever is in a worktree is closed only when it went away', async (t) => {
  for (const [args, cleaned, closed] of [[{ clean: true }, true, ['a']], [{ clean: true }, false, []], [{}, undefined, []]]) {
    const b = worktrees(t, { merge: { ...MERGED, cleaned } });
    await b.group.actions.merge(b.wt, args, { request });
    assert.deepEqual([b.closed, b.ran.at(-1)], [closed, `merge ${b.wt}${args.clean ? ' --clean' : ''}`]);
  }
  const b = worktrees(t, { merge: MERGED });
  const o = await b.group.actions.merge(b.wt, { verify: true }, { request, begin: async () => { throw Object.assign(new Error('busy'), { code: 'busy' }); } });
  assert.deepEqual(o.after, { by: 'nobody', push: false, problem: { code: 'busy', message: 'busy' } }, 'it is merged all the same');
});

test('what waits for a commit is forgotten when its agent was not told, and kept when nobody knows', async (t) => {
  const waits = async (code, then) => { const b = worktrees(t, { status: { branch: 'x', base: 'main' } }); b.refuses = code; await refused(b.group.actions.commit(b.wt, { then }, { request }), code); return Boolean(b.group.waits(b.wt)); };
  assert.deepEqual([await waits('busy', {}), await waits('outcome_unknown', {}), await waits('busy', null), await waits('outcome_unknown', null)], [false, true, false, false]);
});

test('a worktree removed again after a fall is removed; by force only when it is asked; a rebase only when it is asked', async (t) => {
  const gone = worktrees(t, { remove: fails(1, { err: 'not_a_worktree', msg: 'no' }) });
  assert.deepEqual(await gone.group.actions.remove(gone.wt, {}, { request, again: true }), { ok: true, path: gone.wt });
  assert.deepEqual(gone.closed, ['a']);
  await refused(gone.group.actions.remove(gone.wt, {}, { request }), 'not_a_worktree');
  const dirty = worktrees(t, { remove: fails(1, { err: 'dirty_worktree', msg: 'no' }) });
  await refused(dirty.group.actions.remove(dirty.wt, {}, { request, again: true }), 'dirty_worktree');
  assert.deepEqual(dirty.closed, []);
  const b = worktrees(t);
  await b.group.actions.remove(b.wt, { force: 'yes' }, { request });
  await b.group.actions.remove(b.wt, { force: true }, { request });
  await b.group.actions.sync(b.wt, {});
  await b.group.actions.sync(b.wt, { rebase: true });
  assert.deepEqual(b.ran, [`remove ${b.wt}`, `remove ${b.wt} --force`, `sync ${b.wt}`, `sync ${b.wt} --rebase`]);
});

test('only a worktree that the box made, empty and with its base, is tidied away', async (t) => {
  const tidy = async (st, folk = []) => { const b = worktrees(t, { status: st }); b.folk = folk.map((p) => b.person('a', b.wt, p)); return [(await b.group.actions.tidy(b.wt)).removed, b.ran.some((r) => r.startsWith('remove'))]; };
  const ok = { managed: true, empty: true };
  assert.deepEqual(await tidy(ok), [true, true]);
  for (const st of [{ ...ok, managed: false }, { ...ok, empty: false }, { ...ok, base_missing: true }, fails(1)]) assert.deepEqual(await tidy(st), [false, false]);
  assert.deepEqual(await tidy(ok, [{ state: 'parked' }]), [false, false]);
});

test('that it merges is on disk before it does, so that after a fall in the middle it is told and not made again', async (t) => {
  const file = (b) => JSON.parse(fs.readFileSync(path.join(b.stateDir, 'merges.json'), 'utf8')).waiting;
  const ended = { type: 'session.turn_ended', session_id: 'a', data: { session: {} } };
  const ready = { branch: 'x', base: 'main', ahead: 1, can_merge: true, repo_root: '/r' };
  let seen = null;
  const b = worktrees(t, { status: ready, merge: () => { [seen] = file(b); return MERGED; } });
  await b.group.actions.commit(b.wt, { then: {} }, { request });
  assert.equal(file(b)[0].merging, false);
  b.group.heard({ ...ended, type: 'session.changed' });
  b.group.heard({ ...ended, session_id: 'other' });
  assert.equal(b.ran.length, 1, 'no turn of its agent ended');
  b.group.heard(ended);
  for (let i = 0; i < 50 && file(b).length; i += 1) await new Promise((ok) => { setTimeout(ok, 5); });
  assert.deepEqual([seen.merging, file(b), b.events.map((e) => [e.type, e.data.commit])], [true, [], [['worktree.merged', 'c']]]);
  // it fell there: what the repository says of its last merge decides
  const after = async (last) => {
    const c = worktrees(t, { status: { ...ready, ahead: 0 }, 'repo-status': { last_merge: last } });
    fs.mkdirSync(c.stateDir, { recursive: true });
    fs.writeFileSync(path.join(c.stateDir, 'merges.json'), JSON.stringify({ waiting: [{ path: c.wt, since: 1e6, resolving: false, merging: true, session: 'a', request, options: {}, branch: 'x', base: 'main', repo: '/r' }] }));
    const g = worktreesGroup(c);
    g.heard(ended);
    for (let i = 0; i < 50 && file(c).length; i += 1) await new Promise((ok) => { setTimeout(ok, 5); });
    assert.ok(!c.ran.some((r) => r.startsWith('merge ')));
    return c.events.map((e) => [e.type, e.data.reason || e.data.commit]);
  };
  assert.deepEqual(await after({ branch: 'x', post_sha: 'c9' }), [['worktree.merged', 'c9']]);
  for (const last of [{ branch: 'other', post_sha: 'c8' }, null]) assert.deepEqual(await after(last), [['worktree.merge_failed', 'nothing']]);
});

// ---- what a client keeps

test('what a client keeps is written over only by who read the last of it; asked again it is the same answer', (t) => {
  const stateDir = tempDir(t);
  const { actions, read } = clientsGroup({ stateDir });
  const keep = (client, revision, value, again = false) => actions.keep(client, { revision, value }, { again });
  assert.deepEqual(keep('web', 0, { a: 1 }), { client: 'web', revision: 1, value: { a: 1 } });
  assert.deepEqual(keep('web', 0, { a: 1 }, true).revision, 1, 'its answer was lost');
  for (const a of [['web', 0, { a: 1 }], ['web', 0, { a: 2 }, true], ['web', 7, { a: 1 }, true], ['new', 1, 1]]) assert.throws(() => keep(...a), { code: 'changed_meanwhile' });
  assert.equal(keep('web', 1, 'x'.repeat((256 << 10) - 2)).revision, 2);
  for (const v of ['x'.repeat((256 << 10) - 1), undefined]) assert.throws(() => keep('web', 2, v), { code: 'bad_request' });
  assert.equal(fs.statSync(path.join(stateDir, 'clients')).mode & 0o777, 0o700);
  for (let i = 1; i < 50; i += 1) keep(`c${i}`, 0, i);
  assert.equal(read().clients.length, 50);
  assert.throws(() => keep('one-more', 0, 1), { code: 'bad_request' });
  assert.equal(keep('c1', 1, 2).revision, 2, 'one that is there still writes');
});

// ---- the registry of MCP servers

test('who published a server, and whether it runs where its publisher is', () => {
  assert.deepEqual(['com.notion/mcp', 'io.github.getsentry/x', 'io.github/x', 'io.gitlab.x/y', 'com.github.x/y', 'alone/x', ''].map((n) => { const p = publisherOf(n); return [p.kind, p.who, p.label]; }), [
    ['domain', 'notion.com', 'notion'], ['github', 'getsentry', 'getsentry'], ['domain', 'github.io', 'github'], ['domain', 'x.gitlab.io', 'gitlab'], ['domain', 'x.github.com', 'github'], ['none', 'alone', 'alone'], ['none', '', '']]);
  const on = (name, ...urls) => isVerified(publisherOf(name), urls.map((url) => ({ url })));
  assert.deepEqual([on('com.notion/x', 'https://notion.com/mcp'), on('com.notion/x', 'https://mcp.notion.com'), on('com.notion/x'), on('io.github.a/x', 'https://b.dev')], [true, true, true, true]);
  assert.deepEqual([on('com.notion/x', 'https://notnotion.com'), on('com.notion/x', 'https://notion.com.evil.dev'), on('com.notion/x', 'not an address'), on('alone/x')], [false, false, false, false]);
});

test('a search shows each server once, with what can be used of it, the service itself first', () => {
  const server = (name, more = {}, meta) => ({ server: { name, remotes: [{ type: 'sse', url: `https://${publisherOf(name).who}/x` }], ...more }, ...(meta ? { _meta: { 'io.modelcontextprotocol.registry/official': meta } } : {}) });
  const names = (servers, q = 'acme') => normalize({ servers }, q).map((s) => s.name);
  assert.deepEqual(names([server('dev.wrap/acme', { remotes: [{ type: 'sse', url: 'https://other.dev' }] }), server('org.b/acme', { title: 'B' }), server('org.a/acme', { title: 'A' }), server('com.acme/mcp')]), ['com.acme/mcp', 'org.a/acme', 'org.b/acme', 'dev.wrap/acme']);
  assert.deepEqual(names([server('com.acme/a'), server('com.acme/a'), server('com.acme/old', {}, { status: 'deprecated' }), server('com.acme/b', {}, { status: 'active' }), server('com.acme/c', {}, {}), { server: { name: 7 } }, {}, null]), ['com.acme/a', 'com.acme/b', 'com.acme/c']);
  assert.deepEqual([names([server('com.acme/a')], 'acme other'), normalize({ servers: [server('com.acme/a')] }, 'acme a')[0].own, normalize(null, 'x')], [[], false, []]);
  const remotes = (...r) => (normalize({ servers: [server('com.acme/a', { remotes: r, packages: [{ registryType: 'npm', identifier: 'a' }] })] }, 'acme')[0].remotes);
  assert.deepEqual(remotes({ type: 'streamable-http', url: 'https://a' }, { type: 'sse', url: 'https://b' }, { type: 'odd', url: 'https://c' }, { type: 'sse', url: 'ftp://d' }, { type: 'sse', url: 'https://{e}' }, { type: 'sse' }).map((r) => [r.type, r.url]), [['http', 'https://a'], ['sse', 'https://b']]);
  const [{ headers }] = remotes({ type: 'sse', url: 'https://a', headers: [null, {}, { name: 'K', isSecret: true }, { name: 'L', isRequired: true, isSecret: 'yes' }] });
  assert.deepEqual(headers.map((h) => [h.name, h.isRequired, h.isSecret]), [['K', false, true], ['L', true, false]]);
  const [{ packages }] = normalize({ servers: [server('com.acme/a', { packages: [{ registryType: 'npm', identifier: 'a', transport: { type: 'stdio' }, environmentVariables: [null, {}, { name: 'V' }] }, { registryType: 'npm' }, { identifier: 'b', transport: 'x' }, { registryType: 'oci', identifier: 'c', transport: 'x' }] })] }, 'acme');
  assert.deepEqual(packages.map((p) => [p.id, p.transport, p.env.map((v) => v.name)]), [['a', 'stdio', ['V']], ['c', '', []]]);
});

// ---- the others

test('how a program of the MCP servers failed is told; an edit replaces nothing that was not asked', async (t) => {
  const says = async (r, code, status) => (await refused(mcpGroup(boxOf(t, () => r)).read(), code, status)).message;
  assert.equal(await says(fails(1, { ok: false, error: 'not_found', message: 'none' }), 'not_found', 404), 'none');
  await says(fails(2, { ok: false, error: 'bad_url' }), 'mcp_bad_url', 400);
  assert.equal(await says(fails(1, { ok: false }), 'mcp_failed', 409), 'it was not done');
  await says(fails(124), 'mcp_timeout', 504);
  assert.equal(await says(fails(1), 'mcp_unavailable', 502), 'the MCP servers do not answer');
  assert.equal(await says(fails(1, {}, { err: 'swarmbox-mcp: odd' }), 'mcp_unavailable'), 'odd');
  const b = boxOf(t);
  await mcpGroup(b).actions.edit('a', { config: { url: 'x' }, replace: true });
  assert.deepEqual([b.ran, JSON.parse(b.stdin)], [['edit a --json'], { config: { url: 'x' } }]);
});

test('the agent that begins when none is named: the one of the box, else the first that can be had', async (t) => {
  const dir = tempDir(t);
  const agent = (id, installed, more = {}) => ({ id, cmd: id, aliases: [], installed, dir, ...more });
  const read = async (agents, said, views = []) => agentsGroup({ ...boxOf(t), registry: { all: async () => ({ agents, default: said, shell_names: [] }) }, agentsSaid: async () => views }).read();
  const both = [agent('off', false), agent('a', true), agent('b', true)];
  assert.deepEqual([(await read(both, 'b')).default, (await read(both, 'off')).default, (await read(both.slice(0, 1), 'off')).default], ['b', 'a', null]);
  const { agents: [, one] } = await read(both, 'a', [{ id: 'b', views: ['chat'] }]);
  assert.deepEqual([one.name, one.views, one.modes, one.can, one.answers], ['a', ['terminal'], [], [], false]);
  const icon = async (svg, hooks = { icon: true }) => { fs.writeFileSync(path.join(dir, 'icon.svg'), svg); return (await read([agent('a', true, { hooks })], 'a')).agents[0].icon_svg.length; };
  const sized = (n) => `<svg>${'x'.repeat(n - 11)}</svg>`;
  assert.deepEqual([await icon(sized(16384)), await icon(sized(16385)), await icon(sized(20), {}), await icon(sized(20), undefined)], [16384, 0, 0, 20]);
  for (const bad of ['<svg><script>x</script></svg>', '<svg onload = "x">', '<svg><a href="JavaScript:x"/></svg>', '<svgx></svgx>', 'x<svg></svg>']) assert.equal(await icon(bad), 0, bad);
});

test('the browser is looked at again after each thing it did; the empty page needs no address', async (t) => {
  const b = boxOf(t, ([verb]) => (verb === 'status' ? { running: false, port: 1 } : {}));
  const { read, actions } = browserGroup(b);
  await read();
  await read();
  assert.deepEqual(b.ran, ['status --json'], 'known for a moment');
  for (const [did, call] of [['stop', () => actions.stop()], ['mode shared', () => actions.mode('shared')], ['set idle-minutes 0', () => actions.settings(null, { idle_minutes: 0 })], ['set idle-minutes 1440', () => actions.settings(null, { idle_minutes: 1440 })]]) {
    b.ran.length = 0;
    await call();
    assert.deepEqual(b.ran, [did, 'status --json']);
  }
  for (const n of [-1, 1441, 1.5, '5']) await refused(actions.settings(null, { idle_minutes: n }), 'bad_idle_minutes', 400);
  await refused(actions.open_tab('file:///etc/passwd'), 'bad_url', 400);
  for (const none of ['', 'about:blank']) await refused(actions.open_tab(none), 'tab_open_failed', 502);
  await refused(actions.close_tab('A'.repeat(32)), 'browser_not_running', 404);
});

test('the service for the containers says what it was set to when it cannot be asked', async (t) => {
  const service = (o) => containersGroup(boxOf(t, (args) => (args.at(-1) === '--json' ? o : {}))).actions.service('always');
  assert.deepEqual(await service(fails(1)), { api: { mode: 'always', running: false, supervised: false } });
  assert.deepEqual(await service({ mode: 'odd', running: true }), { api: { mode: 'always', running: false, supervised: false } });
  assert.deepEqual(await service({ mode: 'always', running: true, supervised: true }), { api: { mode: 'always', running: true, supervised: true } });
});

test('a session that asks to be allowed is answered with yes or no, and with nothing else', async (t) => {
  const b = boxOf(t);
  const decided = [];
  Object.assign(b.people, { screen: () => ({ session: 'a', tab: 't1' }), decide: async (...x) => decided.push(x.slice(0, 2)) });
  const { actions, views } = screensGroup({ ...b, tabs: { run: async () => ({}) }, screens: { links: (tab) => [tab] } });
  for (const decision of ['allow', 'deny']) await actions.answer('a', { decision });
  for (const decision of ['yes', undefined, '']) await refused(actions.answer('a', { decision }), 'bad_request');
  assert.deepEqual(decided, [['a', 'allow'], ['a', 'deny']]);
  assert.deepEqual(views.links(new URLSearchParams('session=a')), { session: 'a', links: ['t1'] });
});

test('a setting that is saved stays, and what did not start again with it is told; only an addon that is not there is installed', async (t) => {
  const set = async (effect, r, addons = []) => {
    const b = boxOf(t, () => r);
    const began = [];
    Object.assign(b, { settings: { get: () => 'one,two,,three', set: () => [{ id: 'x', effect }], shown: () => ({}) }, read: async () => ({ addons }) });
    const o = await settingsGroup(b).actions.set(null, { revision: 1, values: { x: 1 } }, { begin: async (_, x) => { began.push(x.target); return { job: x.target }; } });
    return [o.failed, began];
  };
  assert.deepEqual(await set('chat', fails(1)), [[{ what: 'chat', message: 'chat did not start again' }], []]);
  assert.deepEqual(await set('chat', fails(1, {}, { err: 'odd' })), [[{ what: 'chat', message: 'odd' }], []]);
  assert.deepEqual([await set('chat', fails(127)), await set('voice', {})], [[[], []], [[], []]]);
  assert.deepEqual(await set('addons', {}, [{ name: 'one', installed: true }, { name: 'two', installed: false }]), [[], ['two', 'three']]);
});

test('a folder is a repository only when it is asked', async (t) => {
  const b = boxOf(t);
  const at = path.join(b.dir, 'new');
  await foldersGroup({ ...b, env: process.env, liveFolders: () => [] }).actions.create(at, {}, {});
  assert.deepEqual(fs.readdirSync(at), []);
});

test('only a job that runs keeps the box awake; a mode and a shortest sleep that are not said are the usual ones', async (t) => {
  const b = boxOf(t);
  b.work = [{ kind: 'addons.install', target: 'x', state: 'done' }, { kind: 'addons.install', target: 'y', state: 'failed' }];
  const { read, views, actions } = powerGroup({ ...b, people: { ...b.people, seen: () => true }, machine: { used: () => null, typed: () => null, slept: () => null, born: () => null, sync: async () => {} } });
  assert.deepEqual((await read()).awake, []);
  b.work.push({ kind: 'addons.install', target: 'z', state: 'running' }, { kind: 'packages.gc', target: null, state: 'running' });
  assert.deepEqual((await read()).awake.map((a) => [a.kind, a.what]), [['job', 'addons: install z'], ['job', 'packages: gc']]);
  for (const q of ['', 'min_sleep_s=', 'mode=balanced&min_sleep_s=60']) assert.equal((await views.host(new URLSearchParams(q))).suspendable, false);
  await refused(views.host(new URLSearchParams('min_sleep_s=5')), 'bad_request');
  for (const o of [{}, { min_sleep_s: null }, { mode: 'aggressive', min_sleep_s: 60 }]) assert.equal((await actions.prepare(null, o)).verdict, 'veto');
});
