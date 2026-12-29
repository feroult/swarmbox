// One block asking another (container/api/client.mjs), and the door it knocks at (server.mjs), over a real unix socket and an odd server where it takes one.
// Run with: node --test tests/fast/test_api_client.mjs
import http from 'node:http';
import net from 'node:net';
import test from 'node:test';
import { Client } from '../../container/api/client.mjs';
import { Refusal, unavailable } from '../../container/api/refusal.mjs';
import { bytesOf, createServer, wordsOf } from '../../container/api/server.mjs';
import { assert, fs, path, tempDir, until } from '../support/api/kit.mjs';

const up = async (t, server, sock) => {
  const open = new Set();
  server.on('connection', (s) => { open.add(s); s.on('close', () => open.delete(s)); });
  await new Promise((ok) => { server.listen(sock, ok); });
  const down = () => new Promise((ok) => { for (const s of open) s.destroy(); server.close(ok); });
  t.after(down);
  return down;
};
const client = (t, socketPath, more = {}) => { const c = new Client({ socketPath, name: 'test', retryMs: 5, patienceMs: 2000, ...more }); t.after(() => c.close()); return c; };

test('an answer, its bytes, and a refusal in its own words', async (t) => {
  const sock = path.join(tempDir(t, 'sbcl-'), 's');
  await up(t, http.createServer((req, res) => {
    const [status, body] = { '/ok': [200, '{"a":1}'], '/made': [201, '{"a":2}'], '/no': [409, '{"error":{"code":"busy","message":"later","retryable":true}}'], '/odd': [200, '<html>'], '/more': [300, '{"error":{"code":"x","message":"y","retryable":false}}'] }[req.url];
    res.writeHead(status); res.end(body);
  }), sock);
  const c = client(t, sock);
  assert.deepEqual([await c.get('/ok'), await c.get('/made'), String(await c.call('GET', '/odd', undefined, { raw: true }))], [{ a: 1 }, { a: 2 }, '<html>']);
  await assert.rejects(c.get('/no'), { code: 'busy', message: 'later', status: 409, retryable: true });
  await assert.rejects(c.call('GET', '/no', undefined, { raw: true }), { code: 'busy' }, 'a refusal is one for who wanted bytes too');
  await assert.rejects(c.get('/more'), { code: 'x' });
  await assert.rejects(c.get('/odd'), { code: 'unavailable' });
  await assert.rejects(client(t, `${sock}-none`).get('/ok'), { code: 'unavailable' });
});

test('what changes the box keeps its name while the block is away, and is not asked again when it was refused', async (t) => {
  const sock = path.join(tempDir(t, 'sbcl-'), 's');
  const c = client(t, sock);
  const asked = [];
  const answer = c.ask('/v1/x', { a: 1 }, { method: 'PATCH' });
  setTimeout(() => up(t, http.createServer(async (req, res) => {
    let s = ''; for await (const p of req) s += p;
    asked.push([req.method, JSON.parse(s)]);
    if (asked.length === 1) { req.socket.destroy(); return; } // it fell while it did it
    res.writeHead(asked.length === 2 ? 200 : 409); res.end(asked.length === 2 ? '{"ok":true}' : '{"error":{"code":"busy","message":"m","retryable":true}}');
  }), sock), 15);
  assert.deepEqual(await answer, { ok: true });
  assert.equal(asked.length, 2);
  assert.deepEqual([asked[0][0], asked[0][1].a, asked[0][1].request.author.client], ['PATCH', 1, 'test']);
  assert.equal(asked[0][1].request.id, asked[1][1].request.id);
  await assert.rejects(c.ask('/v1/x', {}), { code: 'busy' });
  assert.equal(asked.length, 3);
});

test('a request waits for a block that is away no longer than its patience, and not at all once closed', async (t) => {
  const sock = path.join(tempDir(t, 'sbcl-'), 's');
  await assert.rejects(client(t, sock, { patienceMs: 20 }).ask('/v1/x', {}), { code: 'unavailable' });
  const c = client(t, sock, { patienceMs: 60000 });
  const waits = assert.rejects(c.ask('/v1/x', {}), { code: 'unavailable' });
  c.close();
  await waits;
});

test('it listens for as long as it lives: connected again after a fall, each time told so, and never after it is closed', async (t) => {
  const sock = path.join(tempDir(t, 'sbcl-'), 's');
  const got = [];
  const sockets = ({ parts }) => (parts[0] === 'listen' ? (ws) => { ws.on('message', (m) => ws.send(JSON.stringify({ echo: JSON.parse(m) }))); } : null);
  const door = () => createServer({ answer: () => ({}), check: () => null, sockets });
  const c = client(t, sock);
  c.say({ early: true }); // nobody is there: it is not an error
  await c.listen({ up: () => { got.push('up'); c.say({ n: got.length }); }, down: () => got.push('down'), told: (m) => got.push(m) });
  assert.deepEqual(got, []);
  let down = await up(t, door(), sock);
  await until(() => got.length === 2, 'an answer');
  await down();
  await until(() => got.includes('down'), 'the loss to be told');
  down = await up(t, door(), sock);
  await until(() => got.length === 5, 'it to be back');
  assert.deepEqual(got, ['up', { echo: { n: 1 } }, 'down', 'up', { echo: { n: 4 } }]);
  c.close();
  await until(() => got.length === 6, 'the end');
  await down();
  await up(t, door(), sock);
  await new Promise((r) => { setTimeout(r, 40); }); // nothing to wait for: that it does not come back
  assert.equal(got.length, 6);
});

test('the door: a file, bytes, a refusal with its fields, and addresses that are none', async (t) => {
  const dir = tempDir(t, 'sbcl-');
  const sock = path.join(dir, 's');
  fs.writeFileSync(path.join(dir, 'f'), 'the file');
  fs.writeFileSync(path.join(dir, 'locked'), 'x', { mode: 0 });
  const logged = [];
  const file = (name) => ({ status: 206, headers: { 'X-A': 'b' }, stream: () => fs.createReadStream(path.join(dir, name)) });
  await up(t, createServer({
    log: (l) => logged.push(l), check: (schema, o) => (o.bad ? 'bad is not known' : null), journal: { cursor: () => 'x' },
    answer: async ({ method, parts, query, body }) => {
      switch (parts[0]) {
        case 'file': return file('f'); case 'gone': return file('none'); case 'locked': return file('locked'); case 'empty': return { status: 304, headers: { ETag: 'e' }, stream: null };
        case 'bytes': return { type: 'image/png', raw: Buffer.from('png') }; case 'fields': throw Object.assign(new Refusal('no_room', 'full', 507), { fields: { mb: 3 } });
        case 'crash': throw new TypeError('oops'); case 'body': return { got: await body('x') }; default: return { method, parts, q: query.get('q') };
      }
    },
  }), sock);
  const ask = (where, { method = 'GET', body, headers } = {}) => new Promise((ok, no) => {
    const r = http.request({ socketPath: sock, path: where, method, headers }, (res) => { let s = ''; res.on('data', (d) => { s += d; }); res.on('end', () => ok({ status: res.statusCode, headers: res.headers, text: s, json: (() => { try { return JSON.parse(s); } catch (_) { return null; } })() })); });
    r.on('upgrade', (res, s) => { s.destroy(); ok({ status: 101 }); });
    r.on('error', no); r.end(body);
  });
  let r = await ask('/v1/file'); assert.deepEqual([r.status, r.headers['x-a'], r.text], [206, 'b', 'the file']);
  r = await ask('/v1/gone'); assert.deepEqual([r.status, r.text], [404, '']);
  if (process.getuid() !== 0) assert.equal((await ask('/v1/locked')).status, 403);
  r = await ask('/v1/empty'); assert.deepEqual([r.status, r.headers.etag], [304, 'e']);
  r = await ask('/v1/bytes'); assert.deepEqual([r.headers['content-type'], r.text], ['image/png', 'png']);
  r = await ask('/v1/fields'); assert.deepEqual([r.status, r.json.error], [507, { code: 'no_room', message: 'full', retryable: r.json.error.retryable, request_id: null, fields: { mb: 3 } }]);
  assert.deepEqual(logged, [], 'what is refused is no error of the block');
  r = await ask('/v1/crash'); assert.equal(r.json.error.code, 'internal'); assert.match(logged[0], /oops/);
  r = await ask('/v1/a%2Fb/c?q=1'); assert.deepEqual(r.json, { method: 'GET', parts: ['a/b', 'c'], q: '1' });
  for (const where of ['/v2/x', '/', '/v1/%ff']) assert.ok([400, 404].includes((await ask(where)).status), where);
  const id = 'req_0123456789AB';
  r = await ask('/v1/body', { method: 'POST', body: JSON.stringify({ request: { id }, bad: true }) }); assert.deepEqual([r.json.error.code, r.json.error.request_id], ['bad_request', id]);
  r = await ask('/v1/body', { method: 'POST', body: '{' }); assert.deepEqual([r.json.error.code, r.json.error.request_id], ['bad_request', null]);
  const ws = { Connection: 'Upgrade', Upgrade: 'websocket', 'Sec-WebSocket-Version': '13', 'Sec-WebSocket-Key': 'dGhlIHNhbXBsZSBub25jZQ==' };
  for (const where of ['/v1/other', '/v2/listen', '/v1/listen/more']) { r = await ask(where, { headers: ws }); assert.deepEqual([r.status, r.json.error.code], [404, 'not_found'], where); }
  assert.throws(() => wordsOf('/%'), { code: 'bad_request' });
});

test('what is sent is taken up to a size, and more is refused before it is read whole', async () => {
  assert.equal(String(await bytesOf([Buffer.from('a'), Buffer.from('b')])), 'ab');
  await assert.rejects(bytesOf([{ length: 30 << 20 }, { length: 30 << 20 }]), { code: 'too_big', status: 413 });
});

test('the door for what is upgraded: what a client says at once is heard, and a refusal comes as an answer, logged when it is a mistake of the block', async (t) => {
  const sock = path.join(tempDir(t, 'sbcl-'), 's');
  const logged = [];
  const heard = [];
  await up(t, createServer({
    log: (l) => logged.push(l), answer: () => ({}), check: () => '',
    sockets({ parts: [kind], query }) {
      if (kind === 'away') throw unavailable('later');
      if (kind === 'crash') throw new TypeError('oops');
      if (kind === 'joined') return { joins: ({ socket, head, failed }) => (query.has('no') ? failed(unavailable('nobody there')) : socket.end(`HTTP/1.1 101 x\r\n\r\n${head}`)) };
      return (ws) => ws.on('message', (m) => { heard.push(m); ws.close(); });
    },
  }), sock);
  const ask = (where, more = '') => new Promise((ok, no) => {
    let s = '';
    const c = net.connect(sock, () => c.write(Buffer.concat([Buffer.from(`GET /v1/${where} HTTP/1.1\r\nHost: box\r\nConnection: Upgrade\r\nUpgrade: websocket\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n`), Buffer.from(more)])));
    c.on('data', (d) => { s += d; }).on('close', () => ok(s)).on('error', no);
  });
  assert.match(await ask('talk', [0x81, 0x82, 0, 0, 0, 0, 104, 105]), /^HTTP\/1\.1 101 /);
  assert.deepEqual(heard, ['hi']);
  assert.match(await ask('joined', 'first words'), /first words$/);
  for (const where of ['away', 'joined?no=1']) assert.match(await ask(where), /^HTTP\/1\.1 503 Service Unavailable\r\n[^]*"code":"unavailable"[^]*"retryable":true/, where);
  assert.deepEqual(logged, []);
  assert.match(await ask('crash'), /^HTTP\/1\.1 500 /);
  assert.match(logged[0], /oops/);
});
