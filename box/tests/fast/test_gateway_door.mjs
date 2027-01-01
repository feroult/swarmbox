// What a request reaches (container/gateway: door, rights, blocks): the APIs for a page and for a device, what each permission opens, the author, the
// Studio with all the rest, and what is said when nobody is behind the door.
import http from 'node:http';
import net from 'node:net';
import { test } from 'node:test';
import { sameOrigin } from '../../container/gateway/door.mjs';
import { rightOf } from '../../container/gateway/rights.mjs';
import { ask, assert, knock, neighbour, send, until, valid, world } from '../support/gateway/kit.mjs';

const ses = 'ses_0123456789';
const message = () => ask({ content: { text: 'hi', images: [] }, when: 'now' });

test('a page of the box reaches the APIs as the owner; a page of another place does not', async (t) => {
  const w = await world(t);
  const box = await neighbour(t, w.sockets.box);
  const o = { ...message(), request: { id: 'req_0123456789', author: { client: 'root', device: 'dev_9999999999', actor: 'x1' } } };
  const r = await w.owner('POST', `/box/v1/sessions/${ses}/messages`, o);
  assert.deepEqual([r.status, r.headers['x-swarmbox-instance'], r.headers['x-content-type-options']], [200, 'gateway', 'nosniff']);
  assert.deepEqual([box.asked[0].url, box.asked[0].body], [`/v1/sessions/${ses}/messages`, { ...o, request: { id: 'req_0123456789', author: { client: 'studio', device: null, actor: 'x1' } } }]);
  const cross = { origin: 'https://evil.example' };
  assert.equal((await send(w.port, 'POST', '/box/v1/jobs', { headers: cross, body: '{}' })).status, 403);
  assert.equal((await knock(w.port, '/box/v1/listen', cross)).status, 403);
  assert.equal((await knock(w.port, '/ws/events', cross)).status, 403);
  assert.equal((await send(w.port, 'POST', '/device/gateway/v1/devices', { headers: cross, body: '{}' })).status, 403, 'a page elsewhere pairs nothing');
  assert.equal((await send(w.port, 'POST', '/box/v1/jobs', { headers: { origin: `https://127.0.0.1:${w.port}` }, body: '{}' })).status, 200, 'a tunnel changes the scheme');
  assert.equal(box.asked.length, 2);
});

test('an answer comes back as the block gave it: a refusal, bytes, what is not JSON', async (t) => {
  const w = await world(t);
  const box = await neighbour(t, w.sockets.box);
  const error = { error: { code: 'busy', message: 'later', retryable: true, request_id: null } };
  box.answer = () => ({ status: 409, body: error });
  const r = await w.owner('GET', '/box/v1/sessions');
  assert.deepEqual([r.status, r.body], [409, error]);
  const png = Buffer.from([137, 80, 78, 71, 0, 255]);
  box.answer = () => ({ headers: { 'content-type': 'image/png', 'set-cookie': 'a=b' }, body: png });
  const image = await w.owner('GET', `/box/v1/sessions/${ses}/images/1`);
  assert.deepEqual([image.headers['content-type'], image.headers['set-cookie'], image.bytes.equals(png)], ['image/png', undefined, true]);
  assert.equal((await send(w.port, 'POST', '/box/v1/jobs', { body: '{"a":' })).body.error.code, 'bad_request');
  assert.equal((await send(w.port, 'GET', '/bots/v1')).body.error.code, 'unavailable');
  assert.equal((await knock(w.port, '/bots/v1/listen')).status, 503);
});

test('the host that switches from 0.6 hears whether the box is up, its core with it', async (t) => {
  const w = await world(t);
  assert.deepEqual((await send(w.port, 'GET', '/api/health')).body, { ok: false });
  await neighbour(t, w.sockets.box);
  const r = await send(w.port, 'GET', '/api/health');
  assert.deepEqual([r.status, r.bytes ? r.bytes.toString() : JSON.stringify(r.body)], [200, '{"ok":true}'], 'it looks for these very letters');
});

test('each permission opens what it says and nothing else', () => {
  const of = (call, body) => { const [method, block, ...parts] = call.split(/ \/|\//); return rightOf({ block, method, parts, body }).permission; };
  const table = {
    see: ['GET /box', 'GET /box/sessions', `GET /box/sessions/${ses}/conversation`, 'GET /box/power', 'GET /box/screens/text', 'GET /bots/bots/sysop', 'GET /voice', 'GET /box/browser', 'POST /box/traces/actions'],
    files: ['GET /box/worktrees/diff', 'GET /box/stacks/review', 'GET /box/files/text', 'HEAD /box/files/raw/home/a'],
    talk: [['POST /box/sessions', { agent: 'claude' }], `POST /box/sessions/${ses}/messages`, `POST /box/sessions/${ses}/answers`, `POST /box/sessions/${ses}/actions`, `PATCH /box/sessions/${ses}`,
      'POST /bots/bots/sysop/threads/main/messages', 'POST /bots/bots/sysop/routines/r1', ['POST /bots/bots/sysop/answers', { text: 'yes' }], 'POST /voice/transcriptions',
      ['POST /box/worktrees/actions', { action: 'commit', args: {} }], ['POST /box/worktrees/actions', { action: 'resolve' }], ['POST /box/worktrees/actions', { action: 'cancel_merge' }]],
    approve: [['POST /bots/bots/sysop/answers', { decision: 'allow' }], ['POST /bots/bots/sysop/answers', { decision: 'deny' }]],
    terminals: ['GET /box/browser/picture/T1', `GET /box/sessions/${ses}/terminal`, 'POST /box/screens/actions', ['POST /box/sessions', { agent: null }]],
    manage: ['POST /box/worktrees/actions', ['POST /box/worktrees/actions', { action: 'commit', args: { then: { squash: true } } }], ['POST /box/worktrees/actions', { action: 'merge' }], ['POST /box/worktrees/actions', { action: 'remove' }], 'POST /box/settings/actions', 'POST /box/power/actions', 'POST /box/jobs/job_1/actions', 'POST /box/something-new/actions', 'PATCH /bots', 'PATCH /bots/bots/sysop/settings', 'POST /bots/bots/sysop/login', 'POST /bots/something', 'POST /bots/something/x/threads'],
  };
  for (const [permission, calls] of Object.entries(table)) for (const c of calls) assert.equal(of(...[].concat(c)), permission, String(c));
});

test('a device asks with what it was given, in its own name', async (t) => {
  const w = await world(t);
  const box = await neighbour(t, w.sockets.box, (a) => ({ body: a.url.endsWith('shell000000') ? { agent: null } : { agent: 'claude' } }));
  const p = await w.phone();
  assert.equal((await p.call('POST', `/box/v1/sessions/${ses}/messages`, message())).status, 200);
  assert.deepEqual(box.asked.at(-1).body.request.author, { client: 'app', device: p.id, actor: null });
  await w.gives(p.id, ['see', 'talk']);
  assert.equal((await p.call('POST', `/box/v1/sessions/${ses}/messages`, message())).status, 200);
  assert.equal(await p.refused('POST', '/box/v1/sessions/ses_shell000000/messages', message()), 'forbidden', 'to write in a shell is to type in a terminal');
  assert.equal(await p.refused('GET', '/box/v1/worktrees/diff?worktree=w'), 'forbidden');
  assert.equal(await p.refused('POST', '/box/v1/settings/actions', ask({ action: 'set', target: null, args: {} }), { confirmed: true }), 'forbidden');
  assert.equal(await p.refused('GET', '/box/v1/%2e%2e/settings'), 'not_found', 'an address is judged as it will be read');
  await w.gives(p.id, ['talk']);
  assert.equal(await p.refused('GET', '/box/v1/sessions'), 'forbidden');
  assert.equal(await p.refused('POST', `/box/v1/sessions/${ses}/messages`, message()), 'forbidden', 'without `see` there is nothing');
  assert.equal((await p.call('GET', '/gateway/v1')).body.you.device.permissions.length, 1);
});

test('what is risky waits for the person: what manages the box, and what a bot rates high', async (t) => {
  const w = await world(t);
  await neighbour(t, w.sockets.box);
  const bots = await neighbour(t, w.sockets.bots, () => ({ body: { threads: [{ asks: [{ id: 'low', risk: 'low' }, { id: 'high', risk: 'high' }] }] } }));
  const p = await w.phone();
  const merge = ['POST', '/box/v1/worktrees/actions', ask({ action: 'merge', target: 'w', args: {} })];
  assert.equal(await p.refused(...merge), 'confirmation_needed');
  assert.equal((await p.call(...merge, { confirmed: true })).status, 200);
  const decide = (id, decision) => ['POST', '/bots/v1/bots/sysop/answers', ask({ ask_id: id, decision })];
  assert.equal((await p.call(...decide('low', 'allow'))).status, 200);
  assert.equal(await p.refused(...decide('high', 'allow')), 'confirmation_needed');
  assert.equal(await p.refused(...decide('gone', 'allow')), 'confirmation_needed', 'one nobody knows is not a small one');
  assert.equal((await p.call(...decide('high', 'deny'))).status, 200);
  assert.equal((await p.call(...decide('high', 'allow'), { confirmed: true })).status, 200);
  await bots.close();
  assert.equal(await p.refused(...decide('low', 'allow')), 'unavailable');
});

test('a session only a service may open is refused, to a page as to a device', async (t) => {
  const w = await world(t);
  const box = await neighbour(t, w.sockets.box);
  const p = await w.phone();
  for (const more of [{ owner: { kind: 'bot', id: 'x' } }, { profile: { calls: [] } }]) {
    assert.equal((await w.owner('POST', '/box/v1/sessions', ask({ agent: 'claude', ...more }))).body.error.code, 'forbidden');
    assert.equal(await p.refused('POST', '/box/v1/sessions', ask({ agent: 'claude', ...more })), 'forbidden');
  }
  assert.equal(box.asked.length, 0);
});

test('a recording goes whole to the voice, and its text comes back', async (t) => {
  const w = await world(t);
  const voice = await neighbour(t, w.sockets.voice, () => ({ body: { text: 'hello', confidence: null } }));
  const p = await w.phone();
  const wav = Buffer.from([82, 73, 70, 70, 0, 255, 13, 10]);
  const r = await p.call('POST', '/voice/v1/transcriptions', wav, { headers: { 'Content-Type': 'audio/wav' } });
  assert.deepEqual([r.body.text, voice.asked[0].text.equals(wav), voice.asked[0].headers['content-type']], ['hello', true, 'audio/wav']);
  assert.equal(valid('hello', (await p.call('GET', '/gateway/v1')).body).blocks.voice, true);
});

test('no other address is joined, whoever asks', async (t) => {
  const w = await world(t);
  assert.deepEqual([(await knock(w.port, '/ws/pty/t1')).status, (await knock(w.port, '/gateway/v1')).status], [404, 404]);
  assert.equal((await knock(w.port, '/box/v1', { Origin: 'http://evil.example.com' })).status, 403);
});

test('a preview is chosen by its name before any address, and only a page that is opened says that somebody is there', async (t) => {
  const w = await world(t);
  const seen = [];
  const server = http.createServer((q, r) => { seen.push(q.url); r.end('the app'); });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  t.after(() => server.close());
  const { port } = server.address();
  w.state.ports.push({ port, name: 'shop' });
  const at = (url, headers = {}, method = 'GET') => send(w.port, method, url, { host: `${port}.localhost:${w.port}`, headers });
  assert.equal((await at('/box/v1/sessions')).body, 'the app');
  assert.equal((await at('/device/gateway/v1')).body, 'the app');
  await at('/api/observability/v1/traces', {}, 'POST');
  assert.equal(w.visits, 0, 'what a page asks by itself, and what it measures');
  await at('/', { accept: 'text/html,*/*' });
  await at('/', { 'sec-fetch-mode': 'navigate' });
  await at('/save', {}, 'POST');
  assert.deepEqual([w.visits, seen.length], [3, 6]);
});

test('a request that never comes whole is let go', async (t) => {
  const w = await world(t, { requestMs: 60 });
  await neighbour(t, w.sockets.voice);
  const socket = net.connect(w.port, '127.0.0.1', () => socket.write(`POST /voice/v1/transcriptions HTTP/1.1\r\nHost: 127.0.0.1:${w.port}\r\nContent-Type: audio/wav\r\nContent-Length: 1000\r\n\r\nRIFF`));
  let text = '';
  socket.on('data', (d) => { text += d; }).on('error', () => {});
  await new Promise((ok) => { socket.on('close', ok); });
  assert.match(text, /^HTTP\/1\.1 408 /);
});

test('a page is of this place by its name and its port, whatever the scheme; one with no name of its own is of another', () => {
  const of = (origin, host) => sameOrigin({ headers: { origin, host } });
  for (const [origin, host] of [[undefined, 'box.example.com'], ['https://box.example.com', 'box.example.com'], ['http://box.example.com', 'BOX.example.com:80'], ['https://box.example.com:80', 'box.example.com:80'], ['http://localhost:7681', 'localhost:7681']]) assert.equal(of(origin, host), true, `${origin} at ${host}`);
  for (const [origin, host] of [['null', 'box.example.com'], ['http://localhost:3030', 'localhost:7681'], ['https://box.example.com.evil.example', 'box.example.com'], ['https://3030.example.com', 'example.com'], ['https://box.example.com', 'a b'], ['https://box.example.com', undefined]]) assert.equal(of(origin, host), false, `${origin} at ${host}`);
});

test('a page that runs in a sandbox changes nothing and joins nothing', async (t) => {
  const w = await world(t);
  const box = await neighbour(t, w.sockets.box);
  const headers = { origin: 'null' };
  assert.equal((await send(w.port, 'POST', `/box/v1/sessions/${ses}/messages`, { headers, body: JSON.stringify(message()) })).status, 403);
  assert.equal((await knock(w.port, '/box/v1/listen', headers)).status, 403);
  assert.equal(box.asked.length, 0);
});

test('what is no request of ours goes to the block as it came, for the block to refuse', async (t) => {
  const w = await world(t);
  const box = await neighbour(t, w.sockets.box, () => ({ status: 400, body: { error: { code: 'bad_request', message: 'no', retryable: false, request_id: null } } }));
  for (const body of [null, 7, { request: 'x' }, { request: null }, {}]) {
    const r = await send(w.port, 'POST', '/box/v1/jobs', { body: JSON.stringify(body) });
    assert.deepEqual([r.status, box.asked.at(-1).body], [400, body]);
  }
});

test('a socket is joined with what its two ends say to each other, and not with what is between neighbours', async (t) => {
  const w = await world(t);
  const box = await neighbour(t, w.sockets.box);
  const ws = await knock(w.port, '/box/v1/listen', { 'Sec-WebSocket-Version': '13', 'Proxy-Authorization': 'Basic secret', 'Keep-Alive': 'timeout=5', TE: 'trailers' });
  assert.equal(ws.status, 101);
  const { headers } = box.asked[0];
  assert.deepEqual([headers['sec-websocket-version'], headers.upgrade, headers['proxy-authorization'], headers['keep-alive'], headers.te], ['13', 'websocket', undefined, undefined, undefined]);
  ws.socket.destroy();
});

test('what passes by itself says that it may be asked again: a box that starts, a block that is away', async (t) => {
  const w = await world(t);
  const p = await w.phone();
  const of = async (r) => { const { status, body } = await r; return [status, valid('error', body).error.code, body.error.retryable]; };
  const away = [503, 'unavailable', true];
  assert.deepEqual(await of(w.owner('GET', '/box/v1/sessions')), away);
  assert.deepEqual(await of(w.owner('GET', '/box/v2')), [404, 'not_found', false]);
  w.starting = true;
  assert.deepEqual([await of(w.owner('GET', '/gateway/v1')), await of(p.call('GET', '/box/v1/sessions')), await of(p.pair())], [away, away, away]);
});
