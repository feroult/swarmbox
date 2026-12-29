// How the core speaks with its two neighbours: the Chat engine on its socket (container/core/chats.mjs) and the command of the terminals
// (container/core/tabs.mjs). Either may be away, fall in the middle of a word or say something odd, and is asked again.
// Run with: node --test tests/fast/test_core_neighbours.mjs
import http from 'node:http';
import test from 'node:test';
import { Chats } from '../../container/core/chats.mjs';
import { Tabs } from '../../container/core/tabs.mjs';
import { assert, fs, path, tempDir, until } from '../support/core/kit.mjs';

const SOON = [5, 5];
const refused = (p) => p.then(() => assert.fail('it was not refused'), (err) => err);

/** An engine that answers what `on(req, res, body)` says. */
async function engine(t, on) {
  const runDir = tempDir(t);
  fs.mkdirSync(path.join(runDir, 'chat'));
  const e = { calls: [], logs: [], on };
  e.start = async () => {
    e.server = http.createServer((req, res) => {
      let body = '';
      req.on('data', (d) => { body += d; }).on('end', () => { e.calls.push([req.method, req.url, req.headers['content-type'] || null, body]); e.on(req, res, body); });
    });
    await new Promise((ok) => { e.server.listen(path.join(runDir, 'chat', 'engine.sock'), ok); });
  };
  e.fall = () => new Promise((ok) => { e.server.close(ok); e.server.closeAllConnections(); });
  await e.start();
  e.chats = new Chats({ runDir, log: (l) => e.logs.push(l), backoff: SOON });
  t.after(() => { e.chats.stop(); return e.fall(); });
  return e;
}
const json = (res, o, status = 200) => { res.writeHead(status, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(o)); };

test('the engine is asked with a body only when there is one, and answers in JSON or with the bytes of a picture', async (t) => {
  const e = await engine(t, (req, res) => { if (req.url !== '/v1/picture') return json(res, { ok: 1 }); res.writeHead(200, { 'Content-Type': 'image/png' }); return res.end('PNG'); });
  assert.deepEqual([await e.chats.get('chats'), await e.chats.post('chats', { text: 'olá' }), await e.chats.post('stop')], [{ ok: 1 }, { ok: 1 }, { ok: 1 }]);
  assert.deepEqual(e.calls, [['GET', '/v1/chats', null, ''], ['POST', '/v1/chats', 'application/json', '{"text":"olá"}'], ['POST', '/v1/stop', 'application/json', '{}']]);
  const { type, raw } = await e.chats.get('picture');
  assert.deepEqual([type, String(raw)], ['image/png', 'PNG']);
});

test('a refusal of the engine keeps its word and its number, and an engine that cannot be understood, falls or says nothing is away', async (t) => {
  const e = await engine(t, (req, res) => json(res, { error: 'busy', message: 'it works' }, 409));
  const said = async () => { const err = await refused(e.chats.get('x', { timeout: 60 })); return [err.message, err.code, err.status, err.away]; };
  assert.deepEqual(await said(), ['it works', 'busy', 409, undefined]);
  e.on = (req, res) => json(res, { error: 'busy' }, 300);
  assert.deepEqual(await said(), ['busy', 'busy', 300, undefined]);
  for (const on of [(req) => req.socket.destroy(), () => {}, (req, res) => { res.writeHead(200, { 'Content-Type': 'application/json' }); res.write('{'); setImmediate(() => res.destroy()); }]) {
    e.on = on;
    const [message, , , away] = await said();
    assert.equal(away, true);
    assert.match(message, /^the chat engine does not answer: ./);
  }
  e.on = (req, res) => { res.writeHead(500, { 'Content-Type': 'text/plain' }); res.end('oops'); };
  assert.equal((await said())[3], true, 'an error page is not an answer');
});

test('what the engine tells arrives line by line however it is cut, and it is followed again when it comes back', async (t) => {
  let send;
  const e = await engine(t, (req, res) => { res.writeHead(200); res.flushHeaders(); send = res; });
  const told = [];
  let came = 0;
  e.chats.came = () => { came += 1; };
  assert.equal(e.chats.here, false);
  e.chats.follow((o) => told.push(o));
  await until(() => send);
  const bytes = Buffer.from('{"n":1,"t":"é"}\n\n{"n":2}\n{"n":3}\n');
  send.write(bytes.subarray(0, 13)); // in the middle of a letter
  await new Promise((ok) => { setImmediate(ok); });
  assert.deepEqual([told, e.chats.here], [[], false]);
  send.write(bytes.subarray(13));
  await until(() => told.length === 3);
  assert.deepEqual([told, e.chats.here, came, e.calls[0][1]], [[{ n: 1, t: 'é' }, { n: 2 }, { n: 3 }], true, 1, '/v1/stream?all=1']);
  await e.fall();
  await until(() => !e.chats.here);
  send = null;
  await e.start();
  await until(() => send);
  send.write('{"n":4}\n');
  await until(() => told.length === 4);
  assert.deepEqual([e.chats.here, came], [true, 2]);
  assert.equal(e.logs.length, 1, `its fall is written down once, not each time it is looked for: ${e.logs}`);
});

test('an engine that refuses to be followed is asked again, and nobody asks once it is over', async (t) => {
  const e = await engine(t, (req, res) => json(res, {}, 503));
  const ended = [];
  e.chats.stream('chats/a/stream', () => {}, (err) => ended.push([err.message, err.status]));
  await until(() => ended.length);
  assert.deepEqual(ended, [['refused: 503', 503]]);
  e.chats.follow(() => {});
  await until(() => e.calls.length > 4);
  assert.deepEqual([e.chats.here, e.logs], [false, []]);
  e.on = (req, res) => { res.writeHead(200); res.write('{"n":1}\n'); };
  await until(() => e.chats.here);
  e.chats.stop();
  const { length } = e.calls;
  await e.fall();
  await e.start();
  assert.equal(e.calls.length, length);
});

test('who stops following a chat is told nothing more, not even its end', async (t) => {
  let send;
  const e = await engine(t, (req, res) => { res.writeHead(200); res.write('{"n":1}\n'); send = res; });
  const said = [];
  const off = e.chats.stream('chats/a/stream', (o) => { said.push(o); off(); }, () => said.push('end'));
  await until(() => said.length);
  await until(() => send.destroyed || send.closed);
  assert.deepEqual(said, [{ n: 1 }]);
});

// ---- the terminals

/** The command of the terminals as a program that runs `body` (sh). */
function tabs(t, body) {
  const dir = tempDir(t);
  const bin = path.join(dir, 'tabs');
  fs.writeFileSync(bin, `#!/bin/sh\ncd ${dir}\n${body}\n`, { mode: 0o755 });
  const logs = [];
  const x = new Tabs({ env: { ...process.env, SWARMBOX_CORE_TABS_CMD: bin }, log: (l) => logs.push(l), backoff: SOON });
  t.after(() => x.stop());
  return { x, dir, logs };
}

test('the command of the terminals is given its words and its input, and its refusal keeps its word', async (t) => {
  const { x } = tabs(t, `case $1 in
send) printf '{"args":"%s","text":"%s"}' "$*" "$(cat)" ;;
bad) echo '{"err":"busy_tab","msg":"it works"}'; exit 1 ;;
short) echo '{"err":"busy_tab"}' ;;
late) echo '{"ok":true}'; exit 3 ;;
*) echo 'not a word of JSON'; exit 2 ;;
esac`);
  assert.deepEqual(await x.run(['send', 'w1:p1'], 'hello'), { args: 'send w1:p1', text: 'hello' });
  assert.deepEqual(await x.run(['late']), { ok: true }, 'what it says counts, not how it ends');
  const [bad, short, odd] = await Promise.all(['bad', 'short', 'odd'].map((w) => refused(x.run([w]))));
  assert.deepEqual([[bad.message, bad.code, bad.away], [short.message, short.code]], [['it works', 'busy_tab', undefined], ['busy_tab', 'busy_tab']]);
  assert.deepEqual([odd.code, odd.away], [undefined, true]);
  assert.match((await refused(new Tabs({ bin: '/nowhere/tabs' }).run(['list']))).message, /gave no answer: .*ENOENT/);
});

test('the terminals are followed for ever: an odd line is skipped, an error is told, an end begins again', async (t) => {
  const { x, dir, logs } = tabs(t, `echo $$ >> starts
echo 'noise'
if [ -e bad ]; then echo '{"err":"no_backend","msg":"nothing runs"}'; exit 1; fi
echo '{"at":1,"tabs":[]}'
[ -e short ] || cat > /dev/null`);
  const starts = () => { try { return fs.readFileSync(path.join(dir, 'starts'), 'utf8').trim().split('\n').length; } catch (_) { return 0; } };
  const told = [];
  fs.writeFileSync(path.join(dir, 'bad'), '');
  assert.equal(x.here, false);
  x.follow((o) => told.push(o));
  await until(() => logs.some((l) => l === 'the terminals are not followed: nothing runs') && starts() > 1);
  assert.deepEqual([x.here, told], [false, []]);
  fs.rmSync(path.join(dir, 'bad'));
  await until(() => told.length);
  assert.deepEqual([x.here, told], [true, [{ at: 1, tabs: [] }]]);
  assert.equal(logs.filter((l) => l === 'the terminals are not followed for a moment').length, 1, 'said once, however many times it is tried');
  await x.stop();
  const n = starts();
  assert.notEqual(x.child.signalCode ?? x.child.exitCode, null, 'nothing of it runs');
  assert.deepEqual([starts(), told.length], [n, 1]);
  await x.stop();
});

test('a command that is not there is looked for again, and written down', async () => {
  const logs = [];
  const x = new Tabs({ bin: '/nowhere/tabs', log: (l) => logs.push(l), backoff: SOON });
  x.follow(() => assert.fail('nobody said anything'));
  await until(() => logs.filter((l) => /^the terminals cannot be followed: .*ENOENT/.test(l)).length > 2);
  assert.equal(x.here, false);
  await x.stop();
});
