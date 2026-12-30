// swarmbox-bots falls and comes back: what was asked is done once wherever it fell, and nothing is told twice; its engine goes on
// meanwhile. The service is in this process, and what it left on disk when it fell is what the next one finds; the last test kills the real process.
import { spawn } from 'node:child_process';
import { test } from 'node:test';
import { BOTS, ask, assert, client, engine, fs, lives, path, say, sameSchemas, serve, CONTRACT, tempDir, until } from '../support/bots/kit.mjs';

async function start(t, E, env = {}) {
  const p = spawn(process.execPath, [path.join(BOTS, 'main.mjs')], { env: { ...E.env, ...env }, stdio: ['ignore', 'pipe', 'inherit'] });
  t.after(() => p.kill('SIGKILL'));
  const gone = new Promise((ok) => { p.on('exit', (code, signal) => ok(signal || code)); });
  let out = '';
  p.stdout.on('data', (d) => { out += d; });
  await until(() => out.includes('listening on') || p.exitCode !== null || p.signalCode, 'the service');
  return { p, gone, api: client(path.join(E.dir, 'run/bots/bots.sock')) };
}

/** The same in this process, one after the other: `next(where)` falls at `where`. */
function services(t, E) {
  const L = lives(path.join(E.dir, 'lives'));
  fs.mkdirSync(path.join(L.at(), 'swarmbox'), { recursive: true });
  fs.symlinkSync(E.state, path.join(L.at(), 'swarmbox', 'sysop')); // the engine has one state, whatever happens to the service
  return { next: (where) => L.next(where, ({ crash }) => serve(t, E, { env: { XDG_STATE_HOME: L.at() }, crash })) };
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
    const box = services(t, E);
    let s = await box.next();
    const { cursor } = await s.api.view();
    const oldest = (await s.api.get('/v1')).journal.oldest;
    s.kill();
    const asked = [];
    for (const [to, body] of [['threads', ask({ name: 'The API', scope: null, autonomy: null })], ['threads/api/messages', say('go on')]]) {
      s = await box.next(where);
      await assert.rejects(s.api.to(to, body));
      await s.gone;
      s = await box.next();
      const r = await s.api.to(to, body);
      assert.deepEqual([r.repeated, r.thread_id], [where === 'ended', 'api']);
      asked.push(r.turn_id);
      s.kill();
    }
    assert.deepEqual(E.asked.map((q) => q.op), ['session_new', 'goal']);
    E.begin(asked[1]);
    E.end(asked[1]);
    for (let i = 0; i < 2; i++) {
      s = await box.next();
      const events = (await s.api.get(`/v1/events?after=${oldest}`)).events;
      assert.deepEqual(events.map((e) => [e.type, e.turn_id]), [['bot.changed', null], ['bot.turn_started', asked[1]], ['bot.turn_ended', asked[1]]]);
      assert.notEqual((await s.api.view()).cursor.split(':')[0], cursor.split(':')[0]);
      if (!i) s.kill();
    }
  });
}

test('the process itself: killed in the middle of a request it does it once when it is back; a second one leaves with 3, or events would have one number twice; asked to stop it takes its socket away', async (t) => {
  const E = await engine(tempDir(t));
  t.after(E.close);
  const dying = await start(t, E, { SWARMBOX_TEST_BOTS_CRASH: 'done' });
  const body = say('go on');
  await assert.rejects(dying.api.to('threads/default/messages', body));
  assert.equal(await dying.gone, 'SIGKILL');
  const a = await start(t, E);
  assert.equal((await a.api.to('threads/default/messages', body)).repeated, false);
  assert.deepEqual(E.asked.map((q) => q.op), ['goal']);
  assert.equal(await (await start(t, E)).gone, 3);
  a.p.kill('SIGTERM');
  assert.equal(await a.gone, 0);
  await assert.rejects(a.api.view(), /ENOENT/);
});

test('the schemas beside the service are those of the contract, and refuse what the contract refuses', () => sameSchemas(path.join(BOTS, 'contract'), CONTRACT));
