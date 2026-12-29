// swarmbox-bots falls and comes back: what was asked is done once wherever it fell, and nothing is told twice. The real process, killed, over an
// engine that goes on meanwhile.
import { spawn } from 'node:child_process';
import { test } from 'node:test';
import { BOTS, ask, assert, client, engine, path, say, sameSchemas, CONTRACT, tempDir, until } from '../support/bots/kit.mjs';

async function start(t, E, env = {}) {
  const p = spawn(process.execPath, [path.join(BOTS, 'main.mjs')], { env: { ...E.env, ...env }, stdio: ['ignore', 'pipe', 'inherit'] });
  t.after(() => p.kill('SIGKILL'));
  const gone = new Promise((ok) => { p.on('exit', (code, signal) => ok(signal || code)); });
  let out = '';
  p.stdout.on('data', (d) => { out += d; });
  await until(() => out.includes('listening on') || p.exitCode !== null || p.signalCode, 'the service');
  return { p, gone, api: client(path.join(E.dir, 'run/bots/bots.sock')) };
}

for (const where of ['begun', 'done', 'ended']) {
  test(`killed when a request is ${where}: asked again it is done once, and told once`, async (t) => {
    const E = await engine(tempDir(t));
    t.after(E.close);
    E.does = (q) => {
      if (q.op !== 'session_new') return {};
      E.write('sessions.json', { items: [{ id: 'default' }, { id: 'api', name: q.name, created: Date.now() / 1000 }] });
      return { session: 'api' };
    };
    let s = await start(t, E);
    const { cursor } = await s.api.view();
    const oldest = (await s.api.get('/v1')).journal.oldest;
    s.p.kill('SIGKILL');
    await s.gone;
    const asked = [];
    for (const [to, body] of [['threads', ask({ name: 'The API', scope: null, autonomy: null })], ['threads/api/messages', say('go on')]]) {
      s = await start(t, E, { SWARMBOX_TEST_BOTS_CRASH: where });
      await assert.rejects(s.api.to(to, body));
      assert.equal(await s.gone, 'SIGKILL');
      s = await start(t, E);
      const r = await s.api.to(to, body);
      assert.deepEqual([r.repeated, r.thread_id], [where === 'ended', 'api']);
      asked.push(r.turn_id);
      s.p.kill('SIGKILL');
      await s.gone;
    }
    assert.deepEqual(E.asked.map((q) => q.op), ['session_new', 'goal']);
    E.begin(asked[1]);
    E.end(asked[1]);
    for (let i = 0; i < 2; i++) {
      s = await start(t, E);
      const events = (await s.api.get(`/v1/events?after=${oldest}`)).events;
      assert.deepEqual(events.map((e) => [e.type, e.turn_id]), [['bot.changed', null], ['bot.turn_started', asked[1]], ['bot.turn_ended', asked[1]]]);
      assert.notEqual((await s.api.view()).cursor.split(':')[0], cursor.split(':')[0]);
      if (!i) { s.p.kill('SIGKILL'); await s.gone; }
    }
  });
}

test('two of them on one socket would number the events twice: the second leaves with 3; asked to stop it takes its socket away', async (t) => {
  const E = await engine(tempDir(t));
  t.after(E.close);
  const a = await start(t, E);
  assert.equal(await (await start(t, E)).gone, 3);
  a.p.kill('SIGTERM');
  assert.equal(await a.gone, 0);
  await assert.rejects(a.api.view(), /ENOENT/);
});

test('the schemas beside the service are those of the contract, and refuse what the contract refuses', () => sameSchemas(path.join(BOTS, 'contract'), CONTRACT));
