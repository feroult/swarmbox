// What a request reaches (container/gateway: door, rights, blocks): the APIs for a page and for a device, what each permission opens, the author, the
// Studio with all the rest, and what is said when nobody is behind the door.
import http from 'node:http';
import net from 'node:net';
import { test } from 'node:test';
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

test('each permission opens what it says and nothing else', () => {
  const of = (call, body) => { const [method, block, ...parts] = call.split(/ \/|\//); return rightOf({ block, method, parts, body }).permission; };
  const table = {
    see: ['GET /box', 'GET /box/sessions', `GET /box/sessions/${ses}/conversation`, 'GET /box/power', 'GET /box/screens/text', 'GET /bots/bots/sysop', 'GET /voice', 'POST /box/traces/actions'],
    files: ['GET /box/worktrees/diff', 'GET /box/stacks/review', 'GET /box/files/text', 'HEAD /box/files/raw/home/a'],
    talk: [['POST /box/sessions', { agent: 'claude' }], `POST /box/sessions/${ses}/messages`, `POST /box/sessions/${ses}/answers`, `POST /box/sessions/${ses}/actions`, `PATCH /box/sessions/${ses}`,
      'POST /bots/bots/sysop/threads/main/messages', 'POST /bots/bots/sysop/routines/r1', ['POST /bots/bots/sysop/answers', { text: 'yes' }], 'POST /voice/transcriptions',
      ['POST /box/worktrees/actions', { action: 'commit', args: {} }], ['POST /box/worktrees/actions', { action: 'resolve' }], ['POST /box/worktrees/actions', { action: 'cancel_merge' }]],
    approve: [['POST /bots/bots/sysop/answers', { decision: 'allow' }], ['POST /bots/bots/sysop/answers', { decision: 'deny' }]],
    terminals: ['GET /box/browser/picture/T1', `GET /box/sessions/${ses}/terminal`, 'POST /box/screens/actions', ['POST /box/sessions', { agent: null }]],
    manage: ['POST /box/worktrees/actions', ['POST /box/worktrees/actions', { action: 'commit', args: { then: { squash: true } } }], ['POST /box/worktrees/actions', { action: 'merge' }], ['POST /box/worktrees/actions', { action: 'remove' }], 'POST /box/settings/actions', 'POST /box/power/actions', 'POST /box/jobs/job_1/actions', 'POST /box/something-new/actions', 'PATCH /bots', 'PATCH /bots/bots/sysop/settings', 'POST /bots/bots/sysop/login', 'POST /bots/something'],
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

test('everything else is the Studio\'s, which is told where a request came from', async (t) => {
  const w = await world(t);
  const studio = await neighbour(t, w.sockets.studio, (a) => ({ status: 201, headers: { 'content-type': 'text/css', 'set-cookie': 'a=b', 'x-swarmbox-instance': 'studio-1' }, body: `${a.method} ${a.url}` }));
  const r = await send(w.port, 'POST', '/api/x?a=%2F&b', { headers: { 'x-swarmbox-client': '10.1.1.1', cookie: 'c=1' }, body: 'some' });
  assert.deepEqual([r.status, r.body, r.headers['set-cookie'], r.headers['x-swarmbox-instance']], [201, 'POST /api/x?a=%2F&b', ['a=b'], 'studio-1']);
  const [a] = studio.asked;
  assert.deepEqual([a.headers['x-swarmbox-client'], a.headers.cookie, a.headers.host, String(a.text)], ['127.0.0.1', 'c=1', `127.0.0.1:${w.port}`, 'some']);
  assert.equal((await send(w.port, 'GET', '/boxes/v1')).body, 'GET /boxes/v1');
  const ws = await knock(w.port, '/ws/pty/t1?cols=80');
  ws.socket.write('ls');
  await until(() => ws.text.endsWith('<ls>'), 'the echo');
  assert.deepEqual([studio.asked.at(-1).url, studio.asked.at(-1).headers['x-swarmbox-client']], ['/ws/pty/t1?cols=80', '127.0.0.1']);
  ws.socket.destroy();
  await until(() => !studio.sockets.size, 'the end of it at the Studio');
});

test('while the Studio starts, its port answers: a page that asks again, and a refusal that is not the Studio\'s', async (t) => {
  const w = await world(t);
  const page = await send(w.port, 'GET', '/', { headers: { accept: 'text/html' } });
  assert.deepEqual([page.status, page.headers.refresh, page.headers['content-type']], [503, '2', 'text/html; charset=utf-8']);
  const api = await send(w.port, 'POST', '/api/tabs', { body: '{}' });
  assert.deepEqual([api.status, api.body.error, api.headers['x-swarmbox-instance']], [503, 'unavailable', undefined]);
  assert.equal((await knock(w.port, '/ws/events')).status, 503);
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
  assert.equal(w.visits, 0, 'what a page asks by itself');
  await at('/', { accept: 'text/html,*/*' });
  await at('/', { 'sec-fetch-mode': 'navigate' });
  await at('/save', {}, 'POST');
  assert.deepEqual([w.visits, seen.length], [3, 5]);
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
