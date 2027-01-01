// What of swarmbox-t3 is a process of its own (container/t3/main.mjs, stdio.mjs, command.mjs): when T3 Code is started and what it is told of the agents,
// with a core and bots written here. That it is kept running and let go of is in test_t3_service.py.
import { spawn } from 'node:child_process';
import { describe, test } from 'node:test';
import { stateOf, whyOf } from '../../container/t3/connect.mjs';
import { block } from '../support/fake_block.mjs';
import { blockOf } from '../support/api/kit.mjs';
import { assert, fs, path, tempDir, until } from '../support/t3/kit.mjs';

const T3 = blockOf('t3');
const agent = (id) => ({ id, name: id, installed: true, views: ['chat'] });

/** A program of the bridge, to its end: { code, out, err }. */
function run(name, args, env = {}) {
  const p = spawn(process.execPath, [path.join(T3, name), ...args], { env: { PATH: process.env.PATH, ...env }, stdio: ['ignore', 'pipe', 'pipe'] });
  const r = { out: '', err: '' };
  p.stdout.on('data', (d) => { r.out += d; });
  p.stderr.on('data', (d) => { r.err += d; });
  return new Promise((ok) => { p.on('close', (code) => ok({ code, ...r })); });
}

describe('the programs', { concurrency: 6 }, () => {
test('T3 Code is started once there is an agent, and hears of one that comes later', async (t) => {
  const dir = tempDir(t, 'sbm-');
  const [sock, state] = [path.join(dir, 'run'), path.join(dir, 'state')];
  const bin = path.join(dir, 't3');
  fs.writeFileSync(bin, `#!/bin/sh\n[ "$1" = serve ] || exit 1\necho "$1" >> ${dir}/began\nexec sleep 600\n`, { mode: 0o755 });
  const core = await block(t, path.join(sock, 'core', 'box.sock'), { '/v1': { agents: [], journal: { head: 'x:0' } }, '/v1/sessions': { sessions: [], next: null } });
  await block(t, path.join(sock, 'bots', 'bots.sock'), { '/v1': { bots: [], journal: { head: 'x:0' } } });
  const p = spawn(process.execPath, [path.join(T3, 'main.mjs')], { env: { PATH: process.env.PATH, HOME: dir, SB_RUN_DIR: sock, SB_STATE_DIR: state, SWARMBOX_TEST_T3_BIN: bin, SWARMBOX_T3_PORT: '1' }, stdio: 'ignore' });
  const gone = new Promise((ok) => { p.on('exit', ok); });
  t.after(() => p.kill('SIGKILL'));
  const file = path.join(state, 't3', 'home', 'userdata', 'settings.json');
  const list = () => JSON.parse(fs.readFileSync(file, 'utf8')).providerInstances.swarmbox.config.commandArgs[2];

  await core.listens(1);
  core.cut();
  await core.listens(2); // it had the time to do something of the first time
  assert.deepEqual([fs.existsSync(path.join(dir, 'began')), fs.existsSync(file)], [false, false]);
  core.gives['/v1'] = { agents: [agent('a')], journal: { head: 'x:0' } };
  core.tell({ op: 'reset' }); // it asks for everything again, without the wait after a connection that is lost
  await until(() => fs.existsSync(path.join(dir, 'began')), 'T3');
  const first = list();
  core.gives['/v1'] = { agents: [agent('a'), agent('b')], journal: { head: 'x:0' } };
  core.tell({ op: 'reset' }); // it asks for everything again, without the wait after a connection that is lost
  await until(() => list() !== first, 'the other agents');
  assert.equal(fs.readFileSync(path.join(dir, 'began'), 'utf8'), 'serve\n');
  p.kill('SIGTERM');
  assert.equal(await gone, 0);
});

test('T3 Code gets its address when it starts, and gives it back when it is removed', async (t) => {
  const dir = tempDir(t, 'sbm-');
  const [sock, bin] = [path.join(dir, 'run'), path.join(dir, 't3')];
  fs.writeFileSync(bin, '#!/bin/sh\n[ "$1" = serve ] || exit 0\nexec sleep 600\n', { mode: 0o755 });
  const core = await block(t, path.join(sock, 'core', 'box.sock'), { '/v1': { agents: [agent('a')], journal: { head: 'x:0' } }, '/v1/sessions': { sessions: [], next: null }, '/v1/pages/actions': { result: {} }, '/v1/previews/actions': { result: {} } });
  await block(t, path.join(sock, 'bots', 'bots.sock'), { '/v1': { bots: [], journal: { head: 'x:0' } } });
  const p = spawn(process.execPath, [path.join(T3, 'main.mjs')], { env: { PATH: process.env.PATH, HOME: dir, SB_RUN_DIR: sock, SB_STATE_DIR: path.join(dir, 'state'), SWARMBOX_TEST_T3_BIN: bin, SWARMBOX_TEST_T3_LOOK_MS: '20', SWARMBOX_T3_PORT: '4773' }, stdio: 'ignore' });
  const gone = new Promise((ok) => { p.on('exit', ok); });
  t.after(() => p.kill('SIGKILL'));
  await until(() => core.acts.length === 1, 'its address');
  fs.rmSync(bin);
  assert.equal(await gone, 0);
  assert.deepEqual(core.acts, [['/v1/pages/actions', 'share', 't3'], ['/v1/previews/actions', 'stop', '4773']]);
});

// T3 as `t3 connect` is: a question before its tunnel is there, the sign-in, and the end the test gives it in `said`.
const T3_CONNECT = `#!/bin/sh
echo "$2" >> DIR/asked
case "$2" in
status) cat DIR/status; exit ;;
logout) echo '{"desired": false}' > DIR/status; exit ;;
esac
echo "timestamp=1 level=INFO migrations" >&2
printf 'T3 Connect\\n\\033[1mDownload and install version 1? (y/N)\\033[0m'
[ "$(head -c 1)" = y ] || exit 9
printf '\\nRelay client: Installing...\\nSign in to T3 Connect. Open on any device:\\n  https://accounts.example.com/device?user_code=ABCD-EFGH\\nCode: ABCD-EFGH\\nWaiting for approval. Expires in MIN min. Ctrl+C cancels.\\n'
while [ ! -s DIR/said ]; do sleep 0.02; done
. DIR/said
`;
function connecting(t, minutes = '10') {
  const dir = tempDir(t, 'sbm-');
  const file = (name, text, mode) => fs.writeFileSync(path.join(dir, name), text, { mode });
  file('its-t3', T3_CONNECT.replaceAll('DIR', dir).replace('MIN', minutes), 0o755);
  file('swarmbox-t3', `#!/bin/sh\necho "$1" >> ${dir}/restarts\n`, 0o755);
  file('status', '{"desired": false}');
  const connect = async (word) => { const r = await run('command.mjs', ['connect', word], { PATH: `${dir}:${process.env.PATH}`, SB_STATE_DIR: dir, SWARMBOX_TEST_T3_BIN: path.join(dir, 'its-t3') }); assert.equal(r.code, 0, r.err); return JSON.parse(r.out); };
  t.after(() => connect('off'));
  const becomes = async (state) => { let c; for (let i = 0; i < 200; i += 1) { c = await connect('status'); if (c.state === state) return c; } return assert.fail(`${state}: ${JSON.stringify(c)}`); };
  return { dir, file, connect, becomes, read: (name) => fs.readFileSync(path.join(dir, name), 'utf8') };
}

test('T3 Connect: the person gets the code, and T3 starts again once they said yes', async (t) => {
  const { file, connect, becomes, read } = connecting(t);
  assert.ok(['preparing', 'signing_in'].includes((await connect('start')).state));
  const { sign_in: s } = await becomes('signing_in');
  assert.deepEqual([s.url, s.code, Date.parse(s.expires_at) > Date.now()], ['https://accounts.example.com/device?user_code=ABCD-EFGH', 'ABCD-EFGH', true]);
  assert.equal((await connect('start')).sign_in.code, 'ABCD-EFGH', 'asked twice, it is one');
  file('status', '{"desired": true, "linked": false}');
  file('said', 'echo "✓ Authorized as person@example.com"');
  assert.equal((await becomes('starting')).account, 'person@example.com');
  assert.equal(read('restarts'), 'restart\n');
  file('status', '{"desired": true, "linked": true, "reachability": {"status": "reachable"}}');
  assert.deepEqual(await connect('status'), { state: 'on', sign_in: null, account: 'person@example.com', message: null });
  assert.equal((await connect('start')).state, 'on', 'one that is on is not begun again');
  assert.deepEqual(await connect('off'), { state: 'off', sign_in: null, account: null, message: null });
  assert.equal(read('asked').split('\n').filter((w) => w === 'link').length, 1);
});

test('T3 Connect: a sign-in that is refused says why, and one that is given up ends', async (t) => {
  const { file, connect, becomes, read, dir } = connecting(t);
  await connect('start');
  file('said', 'echo "Error: the code expired" >&2; exit 1');
  assert.deepEqual(await becomes('off'), { state: 'off', sign_in: null, account: null, message: 'the code expired' });
  file('said', '');
  await connect('start');
  await becomes('signing_in');
  const { pid } = JSON.parse(read('t3/connect.json'));
  assert.equal((await connect('off')).state, 'off');
  assert.deepEqual([fs.existsSync(`/proc/${pid}`), fs.existsSync(path.join(dir, 'restarts')), read('asked').includes('logout')], [false, false, false]);
});

test('T3 Connect: nobody said yes in time', async (t) => {
  const { file, connect, becomes } = connecting(t, '0.01');
  file('said', 'echo "? Download and install version 1? (y/N)" >&2; exit 1');
  await connect('start');
  assert.match((await becomes('off')).message, /expired/);
});

test('T3 Connect: what T3 says of its link, in words for a person', () => {
  const now = 1e9;
  const say = (s, kept = null) => { const o = stateOf({ desired: true, linked: true, ...s }, kept, now); return [o.state, o.message]; };
  assert.deepEqual(say({ reachability: null }), ['starting', null]);
  assert.deepEqual(say({ reachability: { status: 'unreachable', cause: 'dns_failed', reason: 'No address.', hint: 'Wait.' } }), ['unreachable', 'No address. Wait.']);
  assert.deepEqual(say({ linked: false }, { at: now - 1000 }), ['starting', null]);
  assert.equal(say({ linked: false }, { at: now - 600000 })[0], 'unreachable');
  assert.match(say({ revoked: true })[1], /taken out/);
  const log = "    '99_Indexes',\n  ]\n}\n[14:47:26.607] ERROR (#1): CloudCliError: The relay refused this box.\n    at link (file:///t3/connect.mjs:4:416) {\n  [cause]: Error: 403\n      at x (file:///t3/y.mjs:1:1)\n}\n";
  assert.equal(whyOf(log, 'Code: ABCD-EFGH'), 'The relay refused this box.');
});

test('an agent of T3 with no bridge says so and fails; the command says how it is used', async (t) => {
  const none = await run('stdio.mjs', [path.join(tempDir(t), 'none.sock')]);
  assert.deepEqual([none.code, /does not answer/.test(none.err), none.out], [1, true, '']);
  const [help, more, other] = await Promise.all([['--help'], ['link', 'me'], ['connect', 'now']].map((args) => run('command.mjs', args)));
  assert.deepEqual([help.code, /^usage/.test(help.out), help.err], [0, true, '']);
  for (const r of [more, other]) assert.deepEqual([r.code, r.out, /^usage/.test(r.err)], [2, '', true]);
});

test('the link is the one T3 gives; one that it does not give is told in the words of T3', async (t) => {
  const dir = tempDir(t, 'sbm-');
  const bin = path.join(dir, 't3');
  const link = () => run('command.mjs', ['link', 'https://t3.example.com', '15m'], { SB_STATE_DIR: dir, SWARMBOX_TEST_T3_BIN: bin });
  const t3 = (body) => fs.writeFileSync(bin, `#!/bin/sh\n${body}\n`, { mode: 0o755 });
  t3('[ "$SWARMBOX_T3_ITSELF" = 1 ] && echo "{\\"id\\": \\"x\\", \\"pairUrl\\": \\"$9/pair#token=$5$T3CODE_HOME\\"}"');
  const given = await link();
  assert.deepEqual([given.code, JSON.parse(given.out)], [0, { link: `https://t3.example.com/pair#token=15m${dir}/t3/home` }], given.err);
  t3('echo "the store is locked" >&2; exit 1');
  assert.deepEqual(await link(), { code: 1, out: '', err: 'swarmbox-t3: the store is locked\n' });
  t3('exit 1');
  assert.match((await link()).err, /^swarmbox-t3: \S/, 'one that says nothing is told too');
});
});
