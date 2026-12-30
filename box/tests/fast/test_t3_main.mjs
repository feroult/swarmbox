// What of swarmbox-t3 is a process of its own (container/t3/main.mjs, stdio.mjs, command.mjs): when T3 Code is started and what it is told of the agents,
// with a core and bots written here. That it is kept running and let go of is in test_t3_service.py.
import { spawn } from 'node:child_process';
import { describe, test } from 'node:test';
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
  fs.writeFileSync(bin, '#!/bin/sh\nexec sleep 600\n', { mode: 0o755 });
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

test('an agent of T3 with no bridge says so and fails; the command says how it is used', async (t) => {
  const none = await run('stdio.mjs', [path.join(tempDir(t), 'none.sock')]);
  assert.deepEqual([none.code, /does not answer/.test(none.err), none.out], [1, true, '']);
  const [help, more, other] = await Promise.all([['--help'], ['link', 'me'], []].map((args) => run('command.mjs', args)));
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
