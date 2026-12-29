// The rules of the bridge of T3 Code with no box and no T3: what a conversation looks like in ACP, what a question is as a form, T3's settings, and
// the client's side of a WebSocket.
// Run: node --test tests/fast/test_t3_rules.mjs
import http from 'node:http';
import { test } from 'node:test';
import { Client } from '../../container/api/client.mjs';
import { accept, connect } from '../../container/api/ws.mjs';
import { formsOf, images, said, updatesOf } from '../../container/t3/shape.mjs';
import { T3, settingsWith } from '../../container/t3/t3.mjs';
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
