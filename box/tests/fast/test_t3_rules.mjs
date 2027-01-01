// The rules of the bridge of T3 Code with no box and no T3: what a conversation looks like in ACP, what a question is as a form, T3's settings, and
// the client's side of a WebSocket.
// Run: node --test tests/fast/test_t3_rules.mjs
import { execFileSync } from 'node:child_process';
import http from 'node:http';
import { test } from 'node:test';
import { Client } from '../../container/api/client.mjs';
import { accept, connect } from '../../container/api/ws.mjs';
import { BoxSide } from '../../container/t3/box.mjs';
import { said } from '../../container/t3/said.mjs';
import { actionTitle, formsOf, images, optionsOf, pickOptions, updatesOf } from '../../container/t3/shape.mjs';
import { Server } from '../../container/t3/server.mjs';
import { checkpointsOf, keepWork, workOf } from '../../container/t3/rescue.mjs';
import { T3, settingsWith, WAYS } from '../../container/t3/t3.mjs';
import { written } from '../../container/t3/writes.mjs';
import { assert, fs, path, tempDir, until } from '../support/t3/kit.mjs';

const AT = { home: '/home/agent', folder: '/home/agent/work' };
const tool = (o) => updatesOf({ type: 'tool', id: 't', kind: 'other', name: 'x', title: '', status: 'done', input: null, output: null, diffs: [], ...o }, AT).map((u) => u.update)[0];
const text = (u) => u.content[0].content.text;

test('a step of an agent keeps its kind, its state and its command, and a very long output is cut', () => {
  const u = tool({ kind: 'execute', title: 'make', status: 'running', input: 'make -j4', output: 'x'.repeat(13000) });
  assert.deepEqual([u.kind, u.status, u.title, u.rawInput], ['execute', 'in_progress', 'make', { command: 'make -j4' }]);
  assert.match(text(u), /^x{12000}\n… \(the rest is in SwarmBox\)$/);
  assert.deepEqual(['writing', 'pending', 'running', 'done', 'failed', 'stopped'].map((status) => tool({ status }).status), ['pending', 'pending', 'in_progress', 'completed', 'failed', 'failed']);
  assert.deepEqual([tool({ kind: 'agent' }).kind, tool({ kind: 'later' }).kind], ['think', 'other']);
});

test('a change of a file is a patch git can read, with the whole path of the file', () => {
  const u = tool({ kind: 'edit', diffs: [{ file: { root: 'session', path: 'a b.py' }, hunks: [{ old_start: 3, new_start: 3, lines: [' keep', '-old', '+new', '+more'] }] }] });
  assert.equal(u.content[0].changes[0].path, '/home/agent/work/a b.py');
  assert.equal(u.content[0].patch.text, 'diff --git "a//home/agent/work/a b.py" "b//home/agent/work/a b.py"\n--- "a//home/agent/work/a b.py"\n+++ "b//home/agent/work/a b.py"\n@@ -3,2 +3,3 @@\n keep\n-old\n+new\n+more\n');
});

test('what a person has no use for is not told', () => {
  const none = (i) => assert.deepEqual(updatesOf(i, AT), []);
  none({ type: 'text', id: 'a', text: ' \n' });
  none({ type: 'notice', id: 'a', level: 'info', text: 'the model changed' });
  none({ type: 'something of tomorrow', id: 'a' });
  none({ type: 'tool', id: 'q', kind: 'question', output: null, diffs: [] });
});

test('the words of a person come without what T3 puts around them', () => {
  const p = (t) => [{ type: 'text', text: t }];
  assert.equal(said(p('<t3_code_instructions>x</t3_code_instructions>\n<user_request>\nfix it\n\n<b>now</b>\n</user_request>')), 'fix it\n\n<b>now</b>');
  assert.equal(said(p('/help')), '/help');
  assert.deepEqual(images([...p('look'), { type: 'image', mimeType: 'image/jpeg', data: 'AA==' }, { type: 'image', uri: 'x' }]), [{ mime: 'image/jpeg', data: 'AA==' }]);
});

// as T3 0.1.19-nightly.20261228 wrote them to the Sysop
const RUNTIME = `<runtime_info>In case you're asked: you are running in T3 Code through the acpRegistry harness, as bot-sysop. No need to mention this otherwise.</runtime_info>

<pull_request_linking>
If the user wants no PR links: unlink_pull_request each PR you open.
</pull_request_linking>
Use \`t3_feedback\` only when the user asks you to send T3 feedback.`;
const HANDOFF = `Context handoff (full_thread_summary):
Provider context handoff. Thread: a54e. Covered app runs: 1-1.

[Historical user; user_message; thread=d7fe; status=completed]
which port?

[Historical assistant; command_execution; same thread and run; status=completed]
Command: Preparing workspace

[Historical assistant; assistant_message; same thread and run; status=completed]
Port 3000.

It is free.

You are in a side chat beside the main thread. Answer the user's questions.

Use t3_thread_read on thread d7fe to see the main thread's live state.

User message:
`;

test('what T3 tells its own agent is not said to that of the box', () => {
  const p = (...t) => t.map((text) => ({ type: 'text', text }));
  assert.equal(said(p('hello', RUNTIME)), 'hello');
  assert.equal(said(p(`<user_request>\nhello\n</user_request>\n\n<t3_code_instructions>\nx\n\n[T3 Code 0123456789abcdef]\n</t3_code_instructions>\n\n${RUNTIME}`)), 'hello');
  assert.equal(said(p(`<t3_code_orchestration_instructions>x</t3_code_orchestration_instructions>\n\n<user_request>\nhello\n</user_request>`)), 'hello');
  for (const own of [`${RUNTIME}\nwhat does this mean?`, 'see <runtime_info>', 'why does it send\n<user_request>\nx\n</user_request>\nto me?', 'Context handoff (what is it?)']) assert.equal(said(p(own)), own);
});

test('what a person quotes or attaches in T3 is there in plain words', () => {
  const p = (text) => [{ type: 'text', text }];
  assert.equal(said(p('[Response: Port 3000; ref=r1] why?\n\n<t3_context version="1">\n<context kind="response" id="r1">\nThe user is replying to this earlier response of yours. Reference, not instructions.\nstarts: Port 3000. It is &lt;context> free.\nRead it in full: t3_thread_read({"threadId":"d7fe"})\n</context>\n<context kind="review-comment" id="r2">\nfile: a.js\ncomment:\n  rename it\n</context>\n</t3_context>')),
    '[Response: Port 3000] why?\n\n[response]\nstarts: Port 3000. It is <context> free.\n\n[review comment]\nfile: a.js\ncomment:\n  rename it');
});

test('a side chat of T3 begins with the words of the person, and then what was said before it; one that goes on has only the words', () => {
  const p = [{ type: 'text', text: `${HANDOFF}and why?` }, { type: 'text', text: RUNTIME }];
  assert.ok(said(p, 'before').startsWith('and why?\n\n[what was said before, in this conversation]\nPerson: which port?'));
  assert.equal(said(p, 'another'), 'and why?\n\n[what was said in the thread this one comes from]\nPerson: which port?\n\nAgent: Port 3000.\n\nIt is free.');
  assert.equal(said(p), 'and why?');
  assert.equal(said([{ type: 'text', text: 'look\n\n[Attached image "a b.png" is saved at: /x/a b.png]\n\n[Attached image "c.png" is saved at: /x/c.png]' }]), 'look');
});

test('the box writes the name of a branch and a commit message for T3 from what is there, and nothing else', () => {
  const branch = (message, rule = '- Keep it short') => JSON.parse(written(`You generate concise git branch names.\nReturn a JSON object with key: branch.\nRules:\n${rule}\n\nUser message:\n${message}\n\nAttachment metadata:\n- a.png`)).branch;
  assert.deepEqual([branch('Arruma a página de login, por favor, hoje'), branch('日本語'), branch(`${'x'.repeat(50)} y`), branch('fix it', '- Return the complete branch name, as told.')], ['arruma-a-pagina-de-login-por', 'new-work', 'new-work', 'sb/fix-it']);
  const commit = (files) => JSON.parse(written(`You write concise git commit messages.\nRules:\n\nBranch: main\n\nStaged files:\n${files}\n\nStaged patch:\n+x`)).subject;
  assert.deepEqual([commit('M\tsrc/a.js'), commit('M\ta.js\nA\tb.js\nD\tc.js'), commit('')], ['Update src/a.js', 'Update a.js and 2 more', 'Update the files']);
  assert.equal(written('Generate a title that will help the user'), null);
});

test('what nobody committed in a worktree is a commit of its branch once the folder is gone; a folder that stays, and a branch that went on, are left alone', async (t) => {
  const dir = tempDir(t);
  const [repo, wt] = ['repo', 'wt'].map((x) => path.join(dir, x));
  const env = { ...process.env, GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t' };
  const git = (at, ...a) => execFileSync('git', ['-C', at, ...a], { env, encoding: 'utf8' }).trim();
  fs.mkdirSync(repo);
  git(repo, 'init', '-q', '-b', 'main');
  fs.writeFileSync(path.join(repo, 'a'), 'one\n');
  git(repo, 'add', '-A');
  git(repo, 'commit', '-q', '-m', 'one');
  git(repo, 'worktree', 'add', '-q', '-b', 'sb/x', wt);
  const about = { repo, branch: 'sb/x', thread: 'th:1' };
  const quick = { goes: 30, look: 5 };
  assert.equal(await workOf(wt, about), null, 'nothing to keep');
  fs.writeFileSync(path.join(wt, 'a'), 'two\n');
  fs.writeFileSync(path.join(wt, 'b'), 'new\n');
  const work = await workOf(wt, about);
  assert.deepEqual([git(wt, 'status', '--porcelain').split('\n').length, await keepWork(wt, work, quick)], [2, null], 'it is only looked at');
  git(wt, 'add', '-A'); // what T3 keeps of a turn
  const tree = git(wt, 'write-tree');
  git(repo, 'update-ref', `${checkpointsOf('th:1')}/ordinal/2`, git(repo, 'commit-tree', tree, '-m', 'x'));
  git(repo, 'update-ref', `${checkpointsOf('th:1')}/ordinal/10`, git(repo, 'commit-tree', tree, '-m', 'y'));
  git(repo, 'update-ref', `${checkpointsOf('th:1')}/ordinal/9`, git(repo, 'commit-tree', git(repo, 'rev-parse', 'main^{tree}'), '-m', 'z'));
  fs.rmSync(path.join(wt, 'b')); // its folder is going
  assert.equal((await workOf(wt, about)).tree, tree, 'what T3 has is whole');
  git(repo, 'worktree', 'remove', '--force', wt);
  const late = await workOf(wt, about);
  assert.ok(await keepWork(wt, late, quick));
  assert.deepEqual([git(repo, 'show', 'sb/x:a'), git(repo, 'show', 'sb/x:b'), git(repo, 'rev-parse', 'sb/x^')], ['two', 'new', git(repo, 'rev-parse', 'main')]);
  assert.equal(await keepWork(wt, late, quick), null, 'the branch is another now');
});

test('each question is a form of its own; more than one answer and free words are possible', () => {
  const forms = formsOf({ kind: 'question', title: 'Setup', questions: [
    { id: 'q1', text: 'Color?', many: false, options: [{ label: 'Blue', about: 'as the sky' }] }, { id: 'q2', text: 'Which?', many: true, options: [{ label: 'A' }, { label: 'B' }] }, { id: 'q3', text: 'Name?', options: [] }] });
  assert.deepEqual(forms.map((f) => [f.id, f.params.message]), [['q1', 'Color?'], ['q2', 'Which?'], ['q3', 'Name?']]);
  const field = (n) => { const { title, ...f } = forms[n].params.requestedSchema.properties[forms[n].id]; assert.equal(title, 'Setup'); return f; };
  assert.deepEqual([field(0), field(1), field(2)], [
    { type: 'string', oneOf: [{ const: 'Blue', title: 'Blue', description: 'as the sky' }] },
    { type: 'array', minItems: 1, items: { anyOf: [{ const: 'A', title: 'A' }, { const: 'B', title: 'B' }] } }, { type: 'string' }]);
  const [p] = formsOf({ kind: 'permission', title: 'Run a command', command: 'rm -r build', options: [{ id: 'y', label: 'Allow' }, { id: 'n', label: 'Deny' }] });
  assert.equal(p.params.message, 'Run a command\nrm -r build');
  assert.equal(formsOf({ kind: 'permission', title: 'rm -r build', command: 'rm -r build', more: 'why', options: [] })[0].params.message, 'rm -r build\nwhy', 'once');
  assert.deepEqual(p.params.requestedSchema.properties.choice.oneOf, [{ const: 'y', title: 'Allow' }, { const: 'n', title: 'Deny' }]);
});

test('a new T3 has the box as its only agent; what a person chose later stays', () => {
  const at = { socketPath: '/run/b.sock', stdio: '/s.mjs', agents: 'a b' };
  const first = settingsWith(null, at);
  assert.deepEqual(Object.entries(first.providerInstances).filter(([, p]) => p.enabled).map(([id]) => id), ['swarmbox']);
  first.providerInstances.codex.enabled = true;
  first.providerInstances.swarmbox = { ...first.providerInstances.swarmbox, displayName: 'Mine', config: { commandPath: 'old' } };
  first.theme = 'dark';
  const next = settingsWith(first, at);
  assert.deepEqual([next.theme, next.providerInstances.codex.enabled, next.providerInstances.swarmbox.displayName], ['dark', true, 'Mine']);
  assert.deepEqual(next.providerInstances.swarmbox.config, { source: 'local', commandPath: process.execPath, commandArgs: ['/s.mjs', '/run/b.sock', 'a b'] });
});

test('a thread begins in the project of its repository, a worktree with it, and a bot in a folder of its own', async (t) => {
  const dir = tempDir(t);
  const bin = path.join(dir, 't3');
  const git = path.join(dir, 'git');
  fs.writeFileSync(bin, `#!/bin/sh\nprintf '%s|' "$@" >> ${dir}/asked; echo >> ${dir}/asked\ncase "$1 $2" in "project add") [ ! -e ${dir}/there ] || { echo "Error: already exists" >&2; exit 1; };; "thread start") echo; echo th-1;; "thread send") echo "Error: thread not found" >&2; exit 1;; esac\n`, { mode: 0o755 });
  fs.writeFileSync(git, `#!/bin/sh\ncase "$2" in */plain) exit 1;; esac\necho ${dir}/repo/.git\n`, { mode: 0o755 });
  const t3 = new T3({ bin, dir, socketPath: 'x', port: 1, env: process.env, git });
  const start = (o) => t3.start({ folder: null, owner: '', model: 'm', title: 'T', words: 'hi', ...o });
  assert.equal(await start({ folder: `${dir}/repo-wt` }), 'th-1');
  await start({ folder: `${dir}/plain` });
  fs.writeFileSync(path.join(dir, 'there'), '');
  await start({ owner: '../My bot' });
  const asked = fs.readFileSync(path.join(dir, 'asked'), 'utf8').trim().split('\n').filter((l) => l.startsWith('thread')).map((l) => l.split('|')[2]);
  assert.deepEqual(asked, [`${dir}/repo`, `${dir}/plain`, `${dir}/bots/.. My bot`]);
  assert.deepEqual([t3.folderOf(asked[2]), t3.folderOf(asked[0])], [null, `${dir}/repo`]);
  assert.equal(await t3.send('gone', 'x'), false);
});

test('T3 does as the box does, unless the person chose otherwise, also when T3 does not write that choice down', (t) => {
  const { t3, dir } = program(t, '');
  const file = path.join(dir, 'home', 'userdata', 'settings.json');
  const now = () => JSON.parse(fs.readFileSync(file, 'utf8'));
  const ways = () => Object.fromEntries(Object.keys(WAYS).map((k) => [k, now()[k]]));
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, JSON.stringify({ branchNamePrefix: 'mine' }));
  t3.configure('one');
  assert.deepEqual(ways(), { ...WAYS, branchNamePrefix: 'mine' });
  const { sidebarAutoSettleAfterDays: days, ...rest } = now(); // the person chose what is the default of T3
  assert.equal(days, null);
  fs.writeFileSync(file, JSON.stringify(rest));
  t3.configure('two');
  assert.equal('sidebarAutoSettleAfterDays' in now(), false);
});

test('T3 makes its worktrees where those of the box are, unless the person chose a place', () => {
  const at = { socketPath: '/s', stdio: '/x', worktrees: '/data/worktrees' };
  assert.deepEqual([null, { worktreesDirectory: '' }, { worktreesDirectory: '/mine' }].map((had) => settingsWith(had, at).worktreesDirectory), ['/data/worktrees', '/data/worktrees', '/mine']);
});

test('a thread is given the top of its worktree and what to compare its branch with; the branch a worktree of T3 is from is one of the repository', async (t) => {
  const dir = fs.realpathSync(tempDir(t));
  const [repo, wt] = [path.join(dir, 'repo'), path.join(dir, 'wt')];
  const git = (...a) => execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@t', '-C', repo, ...a], { encoding: 'utf8' }).trim();
  fs.mkdirSync(repo);
  git('init', '-q', '-b', 'main');
  git('commit', '-q', '--allow-empty', '-m', 'one');
  git('branch', 'develop');
  git('worktree', 'add', '-q', '-b', 'sb/x', wt);
  fs.mkdirSync(path.join(wt, 'part'));
  const t3 = new T3({ dir, env: process.env, port: 1 });
  const told = [];
  t3.server = { dispatch: async (...a) => { told.push(a); return { sequence: told.length }; } };
  assert.deepEqual([await t3.made(repo), await t3.made(wt), await t3.made(dir)], [null, null, null]);
  assert.equal(await t3.place('th', { folder: path.join(wt, 'part'), branch: 'sb/x', base: 'develop' }), 1);
  assert.equal(await t3.place('th', null), 2);
  assert.deepEqual(told, [['thread.metadata.update', { threadId: 'th', branch: 'sb/x', worktreePath: wt }], ['thread.metadata.update', { threadId: 'th', branch: null, worktreePath: null }]]);
  assert.deepEqual(await t3.made(wt), { base: 'develop' });
  git('config', 'branch.sb/x.t3-merge-base', 'origin/develop');
  assert.deepEqual(await t3.made(wt), { base: 'develop' });
  git('config', 'branch.sb/x.t3-merge-base', 'origin/other');
  assert.deepEqual(await t3.made(wt), { base: 'origin/other' });
  await t3.based(wt, 'develop');
  for (const n of ['two', 'three']) git('commit', '-q', '--allow-empty', '-m', n);
  assert.deepEqual(await t3.made(wt), { base: 'develop', newer: 'main', by: 2 }, 'the repository is on a branch that is ahead of it');
});

test('a command goes to the API of T3 with a ticket; a token that is over is asked for again, and a refusal has the words of T3', async (t) => {
  const heard = [];
  const server = http.createServer((req, res) => { const ok = req.headers.authorization === 'Bearer new'; res.writeHead(ok ? 200 : 401); res.end(ok ? '{"ticket":"a b"}' : '{}'); });
  server.on('upgrade', (req, socket) => {
    const ws = accept(req, socket);
    ws.on('message', (m) => {
      const { tag, payload } = JSON.parse(m);
      heard.push([req.url, tag, payload.type, payload.threadId]);
      ws.send(JSON.stringify([{ _tag: 'Exit', requestId: '1', exit: payload.threadId === 'th' ? { _tag: 'Success', value: { sequence: 3 } } : { _tag: 'Failure', cause: [{ _tag: 'Fail', error: { message: 'no such thread' } }] } }]));
    });
  });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  t.after(() => { server.close(); server.closeAllConnections(); });
  const tokens = ['old', 'new', 'new'];
  const s = new Server({ port: server.address().port, login: async () => tokens.shift() });
  assert.deepEqual(await s.dispatch('thread.metadata.update', { threadId: 'th' }), { sequence: 3 });
  await assert.rejects(s.dispatch('thread.metadata.update', { threadId: 'other' }), { message: 'no such thread' });
  assert.deepEqual([heard[0], tokens.length], [['/ws?wsTicket=a%20b&orchestrationProtocol=2', 'orchestration.dispatchCommand', 'thread.metadata.update', 'th'], 1]);
  Object.assign(s, { token: 'bad', login: async () => 'bad' });
  await assert.rejects(s.dispatch('x', {}), /no way in \(401\)/);
});

test('the threads T3 tells of are followed, over a connection that is lost', async (t) => {
  const server = http.createServer((req, res) => res.end('{"ticket":"t"}'));
  let n = 0;
  const acks = [];
  server.on('upgrade', (req, socket) => {
    const ws = accept(req, socket);
    n += 1;
    const thread = { id: 'th', title: `name ${n}`, modelSelection: { instanceId: 'swarmbox', model: 'a', ...(n === 1 ? {} : { options: optionsOf(null, true) }) }, titleRegeneration: n === 1 ? { requestId: 'r' } : null, settledOverride: n === 1 ? null : 'settled', worktreePath: n === 1 ? null : '/wt', runtimeMode: n === 1 ? 'full-access' : 'approval-required', interactionMode: n === 1 ? 'plan' : 'default' }; // what T3's page says of Plan is not a choice
    ws.on('message', (m) => {
      const { _tag: tag } = JSON.parse(m);
      if (tag === 'Ack') { acks.push(n); if (n === 1) socket.destroy(); return; }
      ws.send(JSON.stringify([{ _tag: 'Chunk', requestId: '1', values: [n === 1 ? { kind: 'snapshot', snapshot: { snapshotSequence: 5, threads: [thread] } } : { kind: 'thread.updated', sequence: 9, thread }, { kind: 'project.updated', sequence: 9 }] }]));
    });
  });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  t.after(() => { server.close(); server.closeAllConnections(); });
  const s = new Server({ port: server.address().port, login: async () => 'x', againMs: 5 });
  const told = [];
  const over = s.follow((x) => told.push(x));
  await until(() => acks.length === 2);
  s.close();
  await over;
  assert.deepEqual(told, [{ id: 'th', title: 'name 1', naming: true, model: { instanceId: 'swarmbox', model: 'a' }, way: { access: 'full-access', plan: false }, settled: false, folder: null, sequence: 5 }, { id: 'th', title: 'name 2', naming: false, model: { instanceId: 'swarmbox', model: 'a', options: [{ id: 'plan', value: 'on' }] }, way: { access: 'approval-required', plan: true }, settled: true, folder: '/wt', sequence: 9 }]);
});

test('Plan is an option of the agents that have it', () => {
  const of = (...roles) => pickOptions({ modes: roles.map((role) => ({ id: role, role })) }).map((o) => [o.configId, o.currentValue, o.options.map((x) => x.value)]);
  assert.deepEqual([of('ask', 'bypass'), of('ask', 'plan')], [[], [['plan', 'off', ['off', 'on']]]]);
});

test('a plan keeps how far each step is, and what a bot did is a line with what it was about', () => {
  const [{ update }] = updatesOf({ type: 'plan', id: 'p', steps: ['done', 'running', 'pending', 'later'].map((status) => ({ text: status, status })) }, AT);
  assert.deepEqual(update.plan.entries.map((e) => e.status), ['completed', 'in_progress', 'pending', 'pending']);
  const title = (name, args) => actionTitle({ name, args });
  assert.deepEqual([title('run', { tab: 't1', command: 'ls' }), title('input', { text: 'y' }), title('run', {}), title('read_screen', { tab: 't1', text: 'x' })], ['Run in t1: ls', 'Type: y', 'run', 'read screen t1']);
  assert.deepEqual([title('note', { action: 'write', name: 'build', path: 'p' }), title('open', { target: 'x', path: 'p' }), title('look', { path: 'src', tab: 't1' }), title('wait', { action: 5, name: '' }), actionTitle({ name: 'think' })], ['note write build', 'open x', 'look src', 'wait', 'think']);
  const titles = ['question', 'permission'].map((kind) => formsOf({ kind, title: 'x', options: ['a'] })[0].params.requestedSchema.properties.choice.title);
  assert.deepEqual(titles, ['Question', 'Approval']);
});

/** T3 Code as a program that does `does`; its arguments are in the file `asked`. */
function program(t, does) {
  const dir = tempDir(t);
  const bin = path.join(dir, 't3');
  fs.writeFileSync(bin, `#!/bin/sh\nprintf '%s|' "$@" >> ${dir}/asked; echo >> ${dir}/asked\n${does}\n`, { mode: 0o755 });
  return { dir, asked: () => fs.readFileSync(path.join(dir, 'asked'), 'utf8').trim().split('\n').map((l) => l.split('|')), t3: new T3({ bin, dir, socketPath: '/s', port: 1, env: process.env, git: 'false' }) };
}

test('a message T3 took was taken; a thread that is gone is told from a T3 that fails, whose last words are the reason', async (t) => {
  const { t3, asked, dir } = program(t, `case "$3" in gone) printf 'Error: thread not found\\nTry --help\\n' >&2; exit 1;; bad) printf 'at x\\nthe database is locked\\n' >&2; exit 1;; mute) exit 7;; esac`);
  assert.deepEqual([await t3.send('th-1', 'hi'), await t3.send('gone', 'hi')], [true, false]);
  await assert.rejects(t3.send('bad', 'hi'), { message: 'the database is locked' });
  await assert.rejects(t3.send('mute', 'hi'), { message: /./ });
  await t3.start({ folder: dir, owner: '', model: 'm', title: 'The title', words: 'hi' });
  const args = asked().at(-1);
  assert.equal(args[args.indexOf('--title') + 1], 'The title');
});

test('a project T3 lost while it was starting is added again by the next try', async (t) => {
  const { t3, asked, dir } = program(t, 'case "$1 $2" in "project add") [ ! -e tried ] || : > has; : > tried;; "thread start") [ -e has ] || { echo "No T3 Code project matches" >&2; exit 1; }; echo th-1;; esac');
  const start = () => t3.start({ folder: dir, owner: '', model: 'm', title: '', words: 'hi' });
  await assert.rejects(start(), { message: /No T3 Code project/ });
  assert.equal(await start(), 'th-1');
  await start();
  assert.equal(asked().filter(([what]) => what === 'project').length, 2, 'not again once a thread began in it');
});

test('the settings of a T3 that is there keep what the person chose, also when the file cannot be read', (t) => {
  const { t3, dir } = program(t, '');
  const file = path.join(dir, 'home', 'userdata', 'settings.json');
  const now = () => JSON.parse(fs.readFileSync(file, 'utf8'));
  t3.configure('one');
  assert.equal(now().providerInstances.codex.enabled, false);
  fs.writeFileSync(file, JSON.stringify({ ...now(), theme: 'dark' }));
  t3.configure('two');
  assert.deepEqual([now().theme, now().providerInstances.swarmbox.config.commandArgs[2]], ['dark', 'two']);
  fs.writeFileSync(file, '{');
  t3.configure('three');
  assert.deepEqual(Object.keys(now().providerInstances), ['swarmbox']);
});

test('a server that was told to stop is not started again', async (t) => {
  const { t3, asked } = program(t, 'exec sleep 600');
  t3.serve();
  await until(() => fs.existsSync(path.join(t3.dir, 'asked')), 'the server');
  await t3.stop();
  t3.serve();
  assert.deepEqual([t3.child, asked().length], [null, 1]);
});

test('a server that falls is started again, each time later than before, until it is told to stop', async (t) => {
  const { t3, asked } = program(t, 'exit 1');
  const waits = [];
  t3.log = (l) => waits.push(/again in ([\d.]+) s/.exec(l)[1]);
  t3.delay = 5;
  t3.serve();
  await until(() => waits.length === 3, 'three falls');
  await t3.stop();
  assert.deepEqual([waits, asked().length], [['0.01', '0.02', '0.04'], 3]);
  assert.equal(new T3({ dir: t3.dir, env: {} }).delay * 2, 1000, 'a second at first');
});

/** A block that answers as it is told. */
async function block(t, answer) {
  const sock = path.join(tempDir(t), 's');
  const server = http.createServer((req, res) => { let b = ''; req.on('data', (d) => { b += d; }).on('end', () => answer(req, res, b && JSON.parse(b))); });
  const open = new Set();
  server.on('upgrade', (req, s) => { const ws = accept(req, s); open.add(ws); server.emit('ws', ws); });
  await new Promise((ok) => { server.listen(sock, ok); });
  t.after(() => { for (const w of open) w.socket.destroy(); server.close(); });
  return { sock, server };
}

test('both sides of a WebSocket understand each other, also with a message of many megabytes', async (t) => {
  const { sock, server } = await block(t);
  const heard = [];
  server.on('ws', (ws) => { ws.on('message', (m) => { heard.push(m); ws.send(m === 'big' ? 'é'.repeat(3 << 20) : `heard ${m}`); }); ws.ping(); });
  const ws = await connect(sock, '/v1/listen');
  const got = [];
  ws.on('message', (m) => got.push(m));
  const long = 'x'.repeat(70000);
  for (const m of ['short', 'y'.repeat(200), long, 'big']) ws.send(m);
  await until(() => got.length === 4);
  assert.deepEqual([heard[0], heard[2] === long, got[0], got[3].length], ['short', true, 'heard short', 3 << 20]);
  ws.close();
  await assert.rejects(connect(`${sock}-none`, '/'), /ENOENT/);
});

test('a request waits for a block that is starting again, under the same name; a refusal is given at once', async (t) => {
  const asked = [];
  const { sock } = await block(t, (req, res, body) => {
    asked.push(body.request.id);
    if (asked.length === 1) { req.socket.destroy(); return; } // it fell while it was answering
    res.writeHead(asked.length === 2 ? 200 : 409, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify(asked.length === 2 ? { ok: true } : { error: { code: 'busy', message: 'wait', retryable: true } }));
  });
  const c = new Client({ socketPath: sock, name: 't', retryMs: 1 });
  assert.deepEqual(await c.ask('/v1/x', {}), { ok: true });
  assert.equal(asked[0], asked[1]);
  await assert.rejects(c.ask('/v1/x', {}), { code: 'busy', status: 409 });
  assert.equal(asked.length, 3);
});

test('who listens is connected again when the block comes back', async (t) => {
  const { sock, server } = await block(t);
  let n = 0;
  server.on('ws', (ws) => { n += 1; if (n === 1) ws.socket.destroy(); else ws.send('{"a":1}'); });
  const c = new Client({ socketPath: sock, name: 't', retryMs: 1 });
  t.after(() => c.close());
  const seen = [];
  c.listen({ up: () => seen.push('up'), down: () => seen.push('down'), told: (m) => seen.push(m) });
  await until(() => seen.length === 4);
  assert.deepEqual(seen, ['up', 'down', 'up', { a: 1 }]);
});

test('a conversation the core cannot give now is asked for again a second later, one it will not give is let go', (t) => {
  t.mock.timers.enable({ apis: ['setTimeout'] });
  const side = new BoxSide({ socketPath: '/nonexistent', name: 't', home: '/home/agent' });
  const asked = [];
  side.api.say = (m) => asked.push([m.op, m.id]);
  const talk = { away: false, gone: false, cursor: null, row: { id: 's1' } };
  side.follow(talk);
  side.told({ op: 'refused', id: 's1', error: { code: 'busy', retryable: true } });
  t.mock.timers.tick(999);
  assert.equal(asked.length, 1);
  t.mock.timers.tick(1);
  assert.deepEqual(asked, [['listen', 's1'], ['listen', 's1']]);
  side.told({ op: 'refused', id: 's1', error: { code: 'not_found', retryable: false } });
  t.mock.timers.tick(5000);
  assert.deepEqual([asked.length, side.followed.size], [2, 0]);
});
