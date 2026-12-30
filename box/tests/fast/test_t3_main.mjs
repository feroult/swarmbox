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

test('an agent of T3 with no bridge says so and fails; the command says how it is used', async (t) => {
  const none = await run('stdio.mjs', [path.join(tempDir(t), 'none.sock')]);
  assert.deepEqual([none.code, /does not answer/.test(none.err), none.out], [1, true, '']);
  const [help, more, other] = await Promise.all([['--help'], ['pair', 'me'], []].map((args) => run('command.mjs', args)));
  assert.deepEqual([help.code, /^usage/.test(help.out), help.err], [0, true, '']);
  for (const r of [more, other]) assert.deepEqual([r.code, r.out, /^usage/.test(r.err)], [2, '', true]);
});

test('a link that T3 does not give is told in the words of T3', async (t) => {
  const dir = tempDir(t, 'sbm-');
  const bin = path.join(dir, 't3');
  fs.writeFileSync(bin, '#!/bin/sh\necho "the store is locked" >&2\nexit 1\n', { mode: 0o755 });
  await block(t, path.join(dir, 'core', 'box.sock'), { '/v1/previews/actions': { result: { urls: { public: [], local: ['http://t3.localhost:7681/'] } } } });
  const r = await run('command.mjs', ['pair'], { SB_RUN_DIR: dir, SB_STATE_DIR: dir, SWARMBOX_TEST_T3_BIN: bin });
  assert.deepEqual([r.code, r.out, r.err], [1, '', 'swarmbox-t3: T3 Code did not answer: the store is locked\n']);
  fs.writeFileSync(bin, '#!/bin/sh\nexit 1\n');
  const silent = await run('command.mjs', ['pair'], { SB_RUN_DIR: dir, SB_STATE_DIR: dir, SWARMBOX_TEST_T3_BIN: bin });
  assert.match(silent.err, /did not answer: \S/, 'one that says nothing is told too');
});
});
