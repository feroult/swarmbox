// The commands of the box in T3 Code (container/t3/commands.mjs), written in a thread: with the real core, the real worktrees and git, and an engine whose agent
// is fake ("the agent commits" is the test that commits). What a command says of a state that is hard to reach is asked of the command alone.
import { execFileSync } from 'node:child_process';
import { after as atEnd, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { pathOf } from '../../container/api/words.mjs';
import { commandIn, outcome, runCommand } from '../../container/t3/commands.mjs';
import { doing } from '../support/core/kit.mjs';
import { boxAndT3 } from '../support/t3/box.mjs';
import { assert, fs, path, tempDir, texts, until } from '../support/t3/kit.mjs';
import { warm } from '../support/warm.mjs';

const WHO = { GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t', GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_NOSYSTEM: '1' };
const git = (dir, ...a) => execFileSync('git', ['-C', dir, ...a], { encoding: 'utf8', env: { ...process.env, ...WHO } }).trim();
const PROGRAM = fileURLToPath(new URL('../../container/scripts/swarmbox-worktree.py', import.meta.url));

// "the agent commits": once its worktree was looked at so many times, which the box does when a turn of it ends
const own = tempDir({ after: atEnd });
const commits = path.join(own, 'commits');
await warm(own, { 'swarmbox-worktree': PROGRAM });
const AGENT = `if [ "$1" = status ] && [ -s ${commits} ]; then n=$(($(cat ${commits}) - 1)); echo $n > ${commits}; if [ $n = 0 ]; then git -C "$2" commit -qam 'the work'; : > ${commits}; fi; fi`;
const { C, W, api, t3, open, said } = await boxAndT3(undefined, { direct: true, programs: { 'swarmbox-worktree': `${AGENT}\nexec ${own}/swarmbox-worktree "$@"` }, env: { ...WHO, SB_TABS_BIN: '/nowhere/hc' } });
const repo = path.join(C.home, 'shop');
fs.mkdirSync(repo);
git(repo, 'init', '-q', '-b', 'main', '--template=');
const write = (dir, text, commit) => { fs.writeFileSync(path.join(dir, 'a.txt'), text); git(dir, 'add', '.'); if (commit) git(dir, 'commit', '-qm', commit); };
write(repo, 'one\n', 'first');

/** A session in a worktree of its own, with its thread. */
async function inTree(words) {
  const s = await open(words, { folder: { root: 'home', path: 'shop' }, worktree: { base: null } });
  const th = await t3.of(words);
  await th.over();
  const { folder } = await api.session(s.id);
  const ask = async (text) => texts(await th.over(await th.say(text)));
  return { id: s.id, th, ask, dir: pathOf(folder, { home: C.home }) };
}

test('what is committed is merged, what is new in the base comes in, and the agent hears of none of it', async () => {
  const a = await inTree('a');
  assert.match(await a.ask('/status'), /made from \*\*main\*\*: 0 commits ahead, 0 behind\.[\s\S]*Nothing to merge/);
  assert.equal(await a.ask('/merge'), 'Nothing to merge.');
  write(a.dir, 'two\n', 'second');
  assert.match(await a.ask('/status'), /1 commit ahead[\s\S]*- second[\s\S]*It can be merged: `\/merge`/);
  assert.match(await a.ask('/merge'), /^\*\*sb\/[^*]+\*\* is in \*\*main\*\*\.$/);
  assert.equal(git(repo, 'log', '-1', '--format=%s'), 'second');
  write(repo, 'three\n', 'third');
  assert.equal(await a.ask('/box-sync'), '1 commit of main came in.');
  assert.equal(await a.ask('/sync'), 'Nothing new in main.');
  assert.match(await a.ask('/merge it please'), /takes only squash, push, cancel/);
  assert.deepEqual(await said(a.id), ['a']);
});

test('a merge of what is not committed is one turn: the agent is asked, and the end says that it is merged', async () => {
  const a = await inTree('b');
  write(a.dir, 'by the agent\n');
  fs.writeFileSync(commits, '3'); // the command looks, then the box as it asks, then the box when the turn is over
  assert.match(await a.ask('/merge squash'), /^You said: [\s\S]*commit[\s\S]*\n\*\*sb\/[^*]+\*\* is in \*\*main\*\*\.$/);
  assert.match(git(repo, 'log', '-1', '--format=%s'), /^Merge worktree/);
  assert.equal(a.th.turns.length, 2, 'what the box wrote to the agent is no message of its own in T3');
});

test('a merge whose agent did not commit waits, is given up, and one that comes later is said with the next turn', async () => {
  const a = await inTree('w');
  write(a.dir, 'half\n');
  assert.match(await a.ask('/merge'), /Not everything is committed, so the merge waits/);
  assert.match(await a.ask('/merge'), /waits for the agent to commit already/);
  assert.equal(await a.ask('/merge cancel'), 'It is not merged any more.');
  assert.match(await a.ask('/merge'), /so the merge waits/);
  git(a.dir, 'commit', '-qam', 'the other half');
  await a.ask('go on');
  await until(() => git(repo, 'log', '-1', '--format=%s') === 'the other half', 'the merge');
  const { talk } = [...W.bridge.rooms.values()].find((r) => r.mem.thread === a.th.id);
  await until(() => talk.note, 'the word of the box');
  assert.match(await a.ask('thanks'), /^_\*\*sb\/[^*]+\*\* is in \*\*main\*\*\._\nYou said: thanks$/);
});

test('a conflict is said with its files and the way out, and nothing is changed', async () => {
  const a = await inTree('c');
  write(a.dir, 'mine\n', 'mine');
  write(repo, 'theirs\n', 'theirs');
  const head = git(a.dir, 'rev-parse', 'HEAD');
  assert.match(await a.ask('/merge'), /conflicts with main in `a\.txt`\. `\/resolve`/);
  assert.match(await a.ask('/sync'), /stays as it was\. `\/resolve`/);
  assert.equal(git(a.dir, 'rev-parse', 'HEAD'), head);
  assert.match(await a.ask('/resolve'), /You said: [\s\S]*git merge main/);
});

test('in the repository itself there is nothing to merge; with no session the box still answers, and the first message begins one', async () => {
  const s = await open('d', { folder: { root: 'home', path: 'shop' } });
  const d = await t3.of('d');
  await d.over();
  assert.match(texts(await d.over(await d.say('/merge'))), /in the repository itself, not in a worktree: there is nothing to merge/);
  assert.match(texts(await d.over(await d.say('/status'))), /\*\*main\*\*, in the repository itself[\s\S]*Everything is committed/);
  await api.act(s.id, 'actions', doing('close'));
  const e = t3.thread({ model: 'demo', cwd: C.home });
  assert.match(texts(await e.over(await e.say('/previews'))), /Nothing is shared/);
  assert.match(texts(await e.over(await e.say('/commit'))), /no session of the box yet/);
  await e.leave();
  assert.equal(texts(await e.over(await e.say('hello'))), 'You said: hello');
});

test('the menu has the commands of the box, by another name when an agent has one of that name, which is then the agent\'s', () => {
  const side = W.bridge.sides[0];
  const real = side.commands;
  side.commands = () => [{ agent: 'demo', name: 'usage', about: 'Its own' }];
  const up = [];
  W.bridge.tellCommands([{ up: (_, u) => up.push(...u.availableCommands) }]);
  side.commands = real;
  assert.deepEqual(up.map((c) => c.name), ['status', 'commit', 'sync', 'resolve', 'merge', 'previews', 'box-usage', 'studio', 'usage']);
  side.commands = () => [{ agent: 'demo', name: 'usage' }];
  const whose = ['/usage', '/box-usage', '/usages', 'see /usage'].map((w) => Boolean(W.bridge.ours(w, 'demo')));
  const other = Boolean(W.bridge.ours('/usage', 'another'));
  side.commands = real;
  assert.deepEqual([whose, other], [[false, true, false, false], true]);
});

test('what stands in the way of a merge is said, with what comes after it', async () => {
  const s = { branch: 'sb/x', base: 'main', ahead: 2, behind: 0, dirty: false, can_merge: true, conflict_files: [], commits: [] };
  const talk = { key: 'session:1', row: { id: '1', worktree: { id: 'wt_1' } } };
  const say = async (words, state, after = null, err) => {
    const acts = [];
    const side = { owns: () => true, worktree: async () => ({ ...s, ...state }), act: async (...a) => { acts.push(a); if (err) throw err; return { branch: 'sb/x', base: 'main', after, cancelled: true }; } };
    return { ...await runCommand(commandIn(words), { side, talk }), acts };
  };
  for (const [state, want] of [[{ main_dirty: true, main_uncommitted_count: 1 }, /has 1 change not committed in main/], [{ landed_upstream: true, base_upstream: 'origin/main' }, /in origin\/main already/], [{ base_missing: true }, /not there any more/],
    [{ can_merge: false, merge_block: { code: 'x', msg: 'main is elsewhere' } }, /main is elsewhere/], [{ waiting: { since: 1 } }, /waits for the agent/]]) {
    const o = await say('/merge', state);
    assert.match(o.say, want);
    assert.deepEqual(o.acts, []);
  }
  for (const [by, want] of [['agent', /agent of the repository checks it, and sends it/], ['box', /runs `make test`, and sends it/], ['nobody', /was not sent/]]) {
    const o = await say('/merge push', {}, { by, push: true, cmd: 'make test' });
    assert.match(o.say, want);
    assert.deepEqual(o.acts[0].slice(0, 4), ['worktrees', 'merge', 'wt_1', { squash: false, verify: true, push: true }]);
  }
  assert.equal((await say('/merge cancel', { waiting: {} })).say, 'It is not merged any more.');
  assert.match((await say('/merge', {}, null, Object.assign(new Error('the hook said no'), { code: 'x' }))).say, /did not do it: the hook said no/);
  assert.equal(outcome({ type: 'worktree.merge_failed', data: { branch: 'x', into: 'main', message: 'x conflicts' } }), '**x** was not merged into **main**: x conflicts.');
});

test('the addresses, the tokens and the Studio are said as a person can use them', async () => {
  const acts = [];
  const urls = { public: ['https://shop.example.com/', 'https://3000.example.com/'], local: ['http://shop.localhost:7681/'] };
  const r = (cost) => ({ sessions: 2, tokens: { input: 1000, cache_read: 1500, cache_write: 0, output: 20 }, cost });
  const gives = {
    previews: { hosts: ['box.example.com'], previews: [{ port: 3000, name: 'shop', shared: true, status: 'up', urls }, { port: 4000, shared: false, repository: { name: 'api' } }] },
    'usage?since=24h&by=agent': { available: true, agent_info: { claude: { label: 'Claude' } }, rows: [{ agent: 'claude', ...r(1.234) }, { agent: 'x', ...r(null) }], total: r(1.234) },
  };
  const side = { studio: 'http://localhost:7681', owns: () => true, read: async (w) => gives[w], act: async (...a) => { acts.push(a); return {}; } };
  const talk = { key: 'session:1', row: { id: 's1' }, usage: { used: 23000, size: 200000, cost: { amount: 0.5 } } };
  const say = async (w, t = talk) => (await runCommand(commandIn(w), { side, talk: t })).say;
  assert.match(await say('/previews'), /- \*\*shop\*\*: https:\/\/shop\.example\.com\/ or, at home, http:\/\/shop\.localhost:7681\/[\s\S]*- port 4000, in api/);
  const usage = await say('/usage');
  assert.match(usage, /This session: 23\.0k of 200\.0k in its memory, \$0\.50\./);
  assert.match(usage, /\| Claude \| 2 \| 2\.5k \| 20 \| \$1\.23 \|\n\| x \| 2 \| 2\.5k \| 20 \| - \|/);
  assert.equal(await say('/studio'), 'It is in front in the Web Studio: https://box.example.com or, at home, http://localhost:7681');
  assert.deepEqual(acts, [['screens', 'focus', 's1', {}]]);
  assert.match(await say('/studio', null), /^The Web Studio: /);
});
