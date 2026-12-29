// The WebSocket of the blocks (container/api/ws.mjs), both sides of it over a real unix socket: messages of every length, in pieces, and who breaks the protocol.
// Run with: node --test tests/fast/test_api_ws.mjs
import http from 'node:http';
import net from 'node:net';
import test from 'node:test';
import { accept, connect } from '../../container/api/ws.mjs';
import { Listener, assert, path, tempDir, until } from '../support/api/kit.mjs';

const MAX = 1 << 20; // what a client may say in one message
/** A server whose WebSockets say back what they hear; `there` are its ends of them. */
async function echo(t, options) {
  const sock = path.join(tempDir(t, 'sbws-'), 's');
  const there = [];
  const server = http.createServer().on('upgrade', (req, socket) => {
    const ws = accept(req, socket, options);
    if (!ws) return;
    there.push(ws);
    ws.on('message', (m) => ws.send(m));
  });
  await new Promise((ok) => { server.listen(sock, ok); });
  t.after(() => { for (const ws of there) ws.socket.destroy(); server.close(); });
  return { sock, there };
}
async function client(t, sock, options) {
  const ws = await connect(sock, '/', options);
  t.after(() => ws.socket.destroy());
  const got = [];
  ws.on('message', (m) => got.push(m));
  return { ws, got, says: async (m) => { const n = got.length; ws.send(m); await until(() => got.length > n || !ws.open, 'the echo'); return got.at(-1); } };
}
/** A server that is no WebSocket's: it answers `text` to whoever comes, and gives what it hears after that. */
async function odd(t, answer) {
  const sock = path.join(tempDir(t, 'sbws-'), 's');
  const heard = [];
  const server = net.createServer((s) => { t.after(() => s.destroy()); s.on('error', () => {}).once('data', () => { s.on('data', (d) => heard.push(d)); answer(s); }); });
  await new Promise((ok) => { server.listen(sock, ok); });
  t.after(() => server.close());
  return { sock, heard: () => Buffer.concat(heard) };
}
const raw = async (t, sock) => { const l = await new Listener(sock, (_, v) => v).open(); t.after(() => l.close()); return l; };

test('a message of any length arrives as it was said, up to the most a client may say', async (t) => {
  const { sock } = await echo(t, { bytes: true });
  const c = await client(t, sock, { bytes: true });
  for (const n of [0, 1, 125, 126, 127, 65535, 65536, MAX, MAX]) assert.ok(await c.says('é'.repeat(n >> 1) + 'x'.repeat(n & 1)) === 'é'.repeat(n >> 1) + 'x'.repeat(n & 1), `${n} bytes of text`);
  const bytes = Buffer.from([0, 255, 128, 7, 9]);
  assert.deepEqual(await c.says(bytes), bytes);
  c.ws.send('x'.repeat(MAX + 1));
  await until(() => !c.ws.open, 'the goodbye');
});

test('a message in pieces is one, a long one too, and together they may not be more than one may', async (t) => {
  const { sock, there } = await echo(t);
  const l = await raw(t, sock);
  l.frame(1, '"a', 0x01); l.frame(0, 'b', 0x00); l.frame(0, 'c"');
  await until(() => l.heard.length);
  assert.deepEqual(l.heard, ['abc']);
  for (let i = 0; i < 17; i += 1) l.frame(i ? 0 : 1, Buffer.alloc(65535, 32), i ? 0x00 : 0x01);
  await until(() => l.closed);
  assert.equal(l.closed, 1009);
  assert.equal(there[0].open, false);
});

test('a ping is answered with its own words, by both sides', async (t) => {
  const { sock, there } = await echo(t);
  const l = await raw(t, sock);
  for (const words of ['', 'x'.repeat(125)]) { l.pong = null; l.frame(9, words); await until(() => l.pong); assert.equal(l.pong.toString(), words); }
  const c = await client(t, sock);
  await until(() => there.length === 2);
  there[1].heard = 0;
  there[1].ping(); // two bytes, and nothing after them
  await until(() => there[1].heard, 'the pong');
  assert.ok(c.ws.open);
});

test('who breaks the protocol is told how, and closed', async (t) => {
  const { sock } = await echo(t);
  const ends = async (f) => { const l = await raw(t, sock); f(l); await until(() => l.closed); return [l.closed, l.heard.length]; };
  for (const [what, f] of Object.entries({
    'a reserved bit': (l) => l.frame(1, '1', 0xc1), 'a ping in pieces': (l) => l.frame(9, '', 0x09), 'a long ping': (l) => l.frame(9, 'x'.repeat(126)), 'a goodbye in pieces': (l) => l.frame(8, '', 0x08),
    'a kind there is not': (l) => l.frame(3, '1'), 'a message within another': (l) => { l.frame(1, '1', 0x01); l.frame(1, '2'); },
  })) assert.deepEqual(await ends(f), [1002, 0], what);
  assert.deepEqual(await ends((l) => l.frame(2, '1')), [1003, 0], 'bytes where only text is taken');
});

test('a goodbye is given back with its code, says why, and nothing comes after it', async (t) => {
  const { sock, there } = await echo(t);
  const [a, b, c] = [await raw(t, sock), await raw(t, sock), await raw(t, sock)];
  a.frame(8, Buffer.from([3, 233]));
  b.frame(8, '');
  there[2].close(undefined, 'enough');
  there[2].send('"late"');
  there[2].close(1001);
  await until(() => a.closed && b.closed && c.closed);
  assert.deepEqual([a.closed, b.closed, c.closed, c.why, c.heard], [1001, 1000, 1000, 'enough', []]);
});

test('a socket whose client went away is closed, once', async (t) => {
  const { sock, there } = await echo(t);
  const l = await raw(t, sock);
  let ends = 0;
  there[0].on('close', () => { ends += 1; });
  l.socket.end(); // only its half: the other one would stay for ever
  await until(() => ends);
  assert.deepEqual([there[0].open, there[0].socket.destroyed, ends], [false, true, 1]);
});

test('an upgrade that is not of a WebSocket is refused', async (t) => {
  const { sock, there } = await echo(t);
  const good = { Connection: 'Upgrade', Upgrade: 'WebSocket', 'Sec-WebSocket-Version': '13', 'Sec-WebSocket-Key': 'dGhlIHNhbXBsZSBub25jZQ==' };
  const ask = (more) => new Promise((ok, no) => {
    http.get({ socketPath: sock, path: '/', headers: { ...good, ...more } }, (res) => { res.resume(); ok(res.statusCode); }).on('upgrade', (res, s) => { s.destroy(); ok(res.headers['sec-websocket-accept']); }).on('error', no);
  });
  assert.equal(await ask({}), 's3pPLMBiTxaQ9kYGzzhZRbK+xOo=', 'the example of RFC 6455');
  for (const more of [{ Upgrade: 'h2c' }, { 'Sec-WebSocket-Version': '8' }, { 'Sec-WebSocket-Key': 'short' }]) assert.equal(await ask(more), 400, JSON.stringify(more));
  assert.equal(there.length, 1);
});

test('who asks hears what came with the answer, and an answer that comes in two', async (t) => {
  const hi = Buffer.from([0x81, 2, 104, 105]);
  const head = Buffer.from('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n\r\n');
  const one = await client(t, (await odd(t, (s) => s.write(Buffer.concat([head, hi])))).sock);
  await until(() => one.got.length);
  const two = await client(t, (await odd(t, (s) => { s.write(head.subarray(0, 30)); setImmediate(() => s.write(Buffer.concat([head.subarray(30), hi]))); })).sock);
  await until(() => two.got.length);
  assert.deepEqual([one.got, two.got], [['hi'], ['hi']]);
});

test('who asks fails when it is refused, when nobody is there and when the other one leaves', async (t) => {
  await assert.rejects(connect((await odd(t, (s) => s.end('HTTP/1.1 503 Busy\r\n\r\n'))).sock, '/'), { message: 'HTTP/1.1 503 Busy' });
  await assert.rejects(connect((await odd(t, (s) => s.end())).sock, '/'), /closed the connection/);
  await assert.rejects(connect('/nowhere/s', '/'), { code: 'ENOENT' });
  const masked = await odd(t, (s) => s.write(Buffer.concat([Buffer.from('HTTP/1.1 101 x\r\n\r\n'), Buffer.from([0x81, 0x80, 0, 0, 0, 0])])));
  const c = await client(t, masked.sock);
  await until(() => !c.ws.open, 'it to leave one that speaks as a client does');
  await until(() => masked.heard().length);
  assert.equal(masked.heard()[1] & 0x80, 0x80, 'what a client says is masked');
});
