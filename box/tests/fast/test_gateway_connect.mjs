// The second door (container/gateway/connect.mjs), before the real door of the port: who is let in and who is not, what goes on and what stays, and that who
// is removed is out, with what they had open. The sessions are signed here, apart from the code that reads them.
import crypto from 'node:crypto';
import http from 'node:http';
import net from 'node:net';
import { test } from 'node:test';
import { COOKIE, askService, createConnect, keysOf, pathIn, serveConnect, sessionOf, settingOf } from '../../container/gateway/connect.mjs';
import { assert, fs, neighbour, path, tempDir, until, world } from '../support/gateway/kit.mjs';

const BOX = 'b7f3a9c2k';
const HOST = `${BOX}.example.app`;
const PREVIEW = `3030-${HOST}`;
const SERVICE = 'https://example.app';
const pair = crypto.generateKeyPairSync('ed25519');
const other = crypto.generateKeyPairSync('ed25519');
const jwks = (p, kid = 'k1') => ({ keys: [{ ...p.publicKey.export({ format: 'jwk' }), kid }] });
const setting = (more = {}) => ({ v: 1, service: SERVICE, box: BOX, host: HOST, credential: 'c', keys: jwks(pair), ...more });
const b64 = (o) => Buffer.from(typeof o === 'string' ? o : JSON.stringify(o)).toString('base64url');

/** A session as the service signs it; `head`, `by` and the rest change what a forger would. */
function token(now, { host = HOST, head = {}, by = pair, ...claims } = {}) {
  const text = `${b64({ alg: 'EdDSA', kid: 'k1', ...head })}.${b64({ iss: 'swarmbox-connect', aud: host, sub: 'u1', jti: 's1', box: BOX, role: 'owner', client: 'browser', exp: Math.floor(now / 1000) + 3600, ...claims })}`;
  return `${text}.${crypto.sign(null, Buffer.from(text), by.privateKey).toString('base64url')}`;
}

/** A request on the socket, as the connector makes it. */
const send = (sock, method, url, { headers = {}, body = null } = {}) => new Promise((resolve, reject) => {
  const req = http.request({ socketPath: sock, method, path: url, agent: false, headers: { host: 'whatever', ...headers } }, (res) => {
    let out = '';
    res.on('data', (d) => { out += d; }).on('end', () => resolve({ status: res.statusCode, headers: res.headers, body: out })).on('error', () => resolve({ status: res.statusCode, cut: true, body: out }));
  });
  req.on('error', reject);
  req.end(body);
});
const upgrade = (sock, url, headers) => new Promise((resolve, reject) => {
  const socket = net.connect(sock, () => socket.write(`GET ${url} HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n${Object.entries(headers).map(([k, v]) => `${k}: ${v}\r\n`).join('')}\r\n`));
  const w = { socket, text: '', closed: false };
  socket.on('data', (d) => { w.text += d; w.status = Number(w.text.slice(9, 12)); resolve(w); }).on('close', () => { w.closed = true; resolve(w); }).on('error', reject);
});

/** The gateway of the kit with the second door before it, a core that answers, and a server on a shared port. */
async function box(t, { bodyMs, standing = () => ({ standing: ['s1'] }), trade = () => { throw Object.assign(new Error('no'), { refused: true }); } } = {}) {
  const app = { asked: [] };
  const server = http.createServer((req, res) => { app.asked.push({ url: req.url, headers: req.headers }); res.setHeader('set-cookie', 'mine=1'); res.end('the app'); });
  server.on('upgrade', (req, socket) => { app.asked.push({ url: req.url, headers: req.headers }); socket.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n'); });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  t.after(() => { server.close(); server.closeAllConnections(); });
  const port = server.address().port;
  const w = await world(t, { state: { ports: [{ port, name: 'site' }], hosts: [HOST], flat: [HOST] } });
  Object.assign(w, { app, core: await neighbour(t, w.sockets.box), calls: [], standing, trade, shared: `${port}-${HOST}` });
  w.connect = createConnect({ door: w.door, now: w.now, ...(bodyMs ? { bodyMs } : {}), log: (l) => w.lines.push(l), ask: async (s, call, body) => { w.calls.push({ call, body }); return call === 'sessions/check' ? w.standing(body) : w.trade(body); } });
  assert.equal(w.connect.set(setting()), true);
  w.sock = path.join(w.dir, 'door.sock');
  await new Promise((ok) => { w.connect.server.listen(w.sock, ok); });
  t.after(() => { w.connect.server.close(); w.connect.server.closeAllConnections(); });
  w.as = (o = {}) => ({ 'x-swarmbox-host': o.host || HOST, cookie: `${COOKIE}=${token(w.at, o)}` });
  w.get = (url, o, more = {}) => send(w.sock, 'GET', url, { headers: { ...w.as(o), ...more } });
  return w;
}

test('nobody gets past without a session of this very host', async (t) => {
  const w = await box(t);
  const none = { 'x-swarmbox-host': HOST };
  assert.equal((await send(w.sock, 'GET', '/box/v1/sessions', { headers: none })).status, 401);
  assert.equal((await upgrade(w.sock, '/box/v1/listen', none)).status, 401);
  const bad = {
    'of a preview': { 'x-swarmbox-host': HOST, cookie: w.as({ host: PREVIEW }).cookie },
    'of the Studio, on a preview': { 'x-swarmbox-host': w.shared, cookie: w.as().cookie },
    'of another box': w.as({ box: 'baaaaaaaa' }),
    'over': w.as({ exp: Math.floor(w.at / 1000) }),
    'without an end': w.as({ exp: undefined }),
    'signed by another': w.as({ by: other }),
    'by a key nobody knows': w.as({ head: { kid: 'k2' } }),
    'of another issuer': w.as({ iss: 'x' }),
    'for several hosts': w.as({ aud: [HOST] }),
    'of a guest': w.as({ role: 'guest' }),
    'of no role': w.as({ role: undefined }),
    'of the check, which only asks whether the box is up': w.as({ role: 'check' }),
  };
  for (const [what, headers] of Object.entries(bad)) {
    assert.equal((await send(w.sock, 'GET', '/box/v1/sessions', { headers })).status, 401, what);
    assert.equal((await upgrade(w.sock, '/box/v1/listen', headers)).status, 401, `${what}, a socket`);
  }
  assert.equal(w.core.asked.length + w.app.asked.length, 0);
  for (const host of ['', 'example.app', `x${HOST}`, `${HOST}.evil.org`, 'baaaaaaaa.example.app']) assert.equal((await send(w.sock, 'GET', '/', { headers: { ...w.as(), 'x-swarmbox-host': host } })).status, 404, host);
});

test('a token that is not one is no session, and never an error', () => {
  const at = { keys: keysOf(jwks(pair)), host: HOST, box: BOX, now: Date.now() };
  const good = token(at.now);
  assert.equal(sessionOf(good, at).sid, 's1');
  const [h, p, s] = good.split('.');
  const none = b64({ alg: 'none', kid: 'k1' });
  const shared = `${b64({ alg: 'HS256', kid: 'k1' })}.${p}`;
  const hmac = crypto.createHmac('sha256', pair.publicKey.export({ format: 'jwk' }).x).update(shared).digest('base64url');
  for (const bad of [null, undefined, '', 'a', 'a.b', 'a.b.c', `${good}.x`, `${h}.${p}.`, `${none}.${p}.`, `${none}.${p}.${s}`, `${shared}.${hmac}`, `${h}.${b64({ aud: HOST })}.${s}`, 'x'.repeat(5000), `${b64('null')}.${p}.${s}`]) assert.equal(sessionOf(bad, at), null, String(bad).slice(0, 40));
  assert.equal(sessionOf(token(at.now, { head: { crit: ['x'] } }), at), null);
});

test('who is let in reaches the Studio and the previews, and the login stays at the door', async (t) => {
  const w = await box(t);
  const r = await w.get('/box/v1/sessions', {}, { cookie: `a=1; ${w.as().cookie}; b=2`, 'x-swarmbox-session': '' });
  assert.equal(r.status, 401, 'an empty header is not a cookie');
  assert.equal((await w.get('/box/v1/sessions')).status, 200);
  assert.equal((await send(w.sock, 'GET', '/box/v1/sessions', { headers: { 'x-swarmbox-host': HOST, 'x-swarmbox-session': token(w.at) } })).status, 200, 'an app has no cookies');
  const p = await send(w.sock, 'GET', '/a?b=1', { headers: { 'x-swarmbox-host': w.shared, cookie: `a=1; ${w.as({ host: w.shared }).cookie}; b=2`, authorization: 'Bearer of the app' } });
  assert.deepEqual([p.status, p.body, p.headers['x-swarmbox-door']], [200, 'the app', '1']);
  const { headers, url } = w.app.asked[0];
  assert.deepEqual([url, headers.cookie, headers.authorization, headers['x-forwarded-host'], headers['x-forwarded-proto']], ['/a?b=1', 'a=1; b=2', 'Bearer of the app', w.shared, 'https']);
  assert.ok(!JSON.stringify(w.app.asked).includes('x-swarmbox-') && !JSON.stringify(w.app.asked).includes(COOKIE));
  assert.equal((await w.get('/', { host: `9999-${HOST}` })).status, 404, 'a port that is not shared');
  const cross = await send(w.sock, 'POST', '/box/v1/jobs', { headers: { ...w.as(), origin: `https://${w.shared}` }, body: '{}' });
  assert.equal(cross.status, 403, 'a preview does not speak for the Studio');
  assert.equal((await send(w.sock, 'POST', '/box/v1/jobs', { headers: { ...w.as(), origin: `https://${HOST}` }, body: '{}' })).status, 200);
  assert.equal((await upgrade(w.sock, '/box/v1/listen', { ...w.as(), Origin: `https://${w.shared}` })).status, 403, 'nor joins its sockets: the browser sends the cookie along');
});

test('a ticket is traded once, by the page of the service only, and the way on stays in the box', async (t) => {
  let left = 1;
  const w = await box(t, { trade: ({ ticket, host }) => { if (ticket !== 'good' || !left--) throw Object.assign(new Error('no'), { refused: true }); return { session: token(w.at, { host, jti: 's1' }) }; } });
  const post = (body, headers = {}) => send(w.sock, 'POST', '/__swarmbox/connect', { headers: { 'x-swarmbox-host': HOST, origin: SERVICE, ...headers }, body });
  assert.equal((await post('ticket=good', { origin: `https://${PREVIEW}` })).status, 403);
  assert.equal((await post('ticket=good', { origin: 'null' })).status, 403);
  assert.equal((await send(w.sock, 'GET', '/__swarmbox/connect?ticket=good', { headers: { 'x-swarmbox-host': HOST } })).status, 405);
  assert.equal((await post(`ticket=${'x'.repeat(9000)}`)).status, 413);
  assert.equal(w.calls.length, 0);
  const r = await post('ticket=good&next=%2Fa%3Fb%3D1');
  assert.deepEqual([r.status, r.headers.location], [303, '/a?b=1']);
  assert.match(r.headers['set-cookie'][0], /^__Host-swarmbox=[^;]+; Path=\/; Secure; HttpOnly; SameSite=Lax; Max-Age=3600$/);
  assert.equal((await send(w.sock, 'GET', '/box/v1/sessions', { headers: { 'x-swarmbox-host': HOST, cookie: r.headers['set-cookie'][0].split(';')[0] } })).status, 200);
  assert.equal((await post('ticket=good')).status, 403, 'used');
  left = 1; w.trade = () => ({ session: token(w.at, { host: PREVIEW }) });
  assert.equal((await post('ticket=good')).status, 403, 'a session of another host is not kept');
  w.trade = () => { throw new Error('away'); };
  assert.equal((await post('ticket=good')).status, 503);
  for (const [from, to] of [['/x', '/x'], ['//evil.org', '/'], ['/\\evil.org', '/'], ['https://evil.org', '/'], ['/a\r\nb', '/'], ['', '/'], [null, '/'], ['/__swarmbox/connect', '/'], ['/__swarmbox/return?studio=a.b', '/__swarmbox/return?studio=a.b']]) assert.equal(pathIn(from), to, String(from));
});

test('who is removed is out at once, with what they had open; the others stay', async (t) => {
  let good = ['s1', 's2'];
  const w = await box(t, { standing: () => ({ standing: good }) });
  const a = await upgrade(w.sock, '/box/v1/listen', w.as());
  const b = await upgrade(w.sock, '/box/v1/listen', w.as({ jti: 's2' }));
  const p = await upgrade(w.sock, '/hmr', w.as({ host: w.shared }));
  assert.deepEqual([a.status, b.status, p.status], [101, 101, 101]);
  const before = w.calls.length;
  await w.get('/box/v1/sessions');
  assert.equal(w.calls.length, before, 'what was just heard is not asked again');
  good = ['s2'];
  await w.connect.tick();
  await until(() => a.closed && p.closed, 'both of s1 to close');
  assert.equal(b.closed, false);
  assert.equal((await w.get('/box/v1/sessions')).status, 401);
  assert.equal((await w.get('/box/v1/sessions', { jti: 's2' })).status, 200);
  w.at += 31000;
  good = [];
  assert.equal((await w.get('/box/v1/sessions', { jti: 's2' })).status, 401, 'with nothing open it is asked at the next request');
  await until(() => b.closed, 's2 to close');
});

test('a session that is over closes what it has open', async (t) => {
  const w = await box(t);
  const a = await upgrade(w.sock, '/box/v1/listen', w.as());
  w.at += 3600000;
  await w.connect.tick();
  await until(() => a.closed, 'it to close');
});

test('with the service silent, who was in stays for five minutes, and nobody new comes in', async (t) => {
  const w = await box(t);
  const a = await upgrade(w.sock, '/box/v1/listen', w.as());
  w.standing = () => { throw new Error('away'); };
  w.at += 240000;
  await w.connect.tick();
  assert.equal(a.closed, false);
  const asked = w.calls.length;
  assert.equal((await w.get('/box/v1/sessions')).status, 200);
  assert.equal(w.calls.length, asked, 'it is not asked at every request while it is silent');
  assert.equal((await w.get('/box/v1/sessions', { jti: 'new' })).status, 401);
  w.at += 61000;
  await w.connect.tick();
  await until(() => a.closed, 'it to close');
  assert.equal((await w.get('/box/v1/sessions')).status, 401);
  w.standing = () => ({ standing: ['s1'] });
  w.at += 11000;
  assert.equal((await w.get('/box/v1/sessions')).status, 200, 'and it comes back with the service');
});

test('a box the service does not know any more lets nobody in; another setting puts everybody out', async (t) => {
  const w = await box(t);
  const a = await upgrade(w.sock, '/box/v1/listen', w.as());
  w.standing = () => { throw Object.assign(new Error('gone'), { refused: true }); };
  await w.connect.tick();
  await until(() => a.closed, 'it to close');
  w.standing = () => ({ standing: ['s1'] });
  const b = await upgrade(w.sock, '/box/v1/listen', w.as());
  assert.equal(b.status, 101);
  assert.equal(w.connect.set(null), false);
  await until(() => b.closed, 'the second to close');
  assert.equal((await w.get('/')).status, 404);
});

test('the service may change its keys, and says so to who asks', async (t) => {
  const w = await box(t, { standing: () => ({ standing: ['s1'], keys: { keys: [...jwks(pair).keys, ...jwks(other, 'k2').keys] } }) });
  assert.equal((await w.get('/box/v1/sessions')).status, 200);
  assert.equal((await w.get('/box/v1/sessions', { by: other, head: { kid: 'k2' } })).status, 200);
  assert.equal(w.calls.filter((c) => !c.body.sessions.length).length, 0, 'it came with the answer about who is in');
  assert.equal((await w.get('/box/v1/sessions', { by: pair, head: { kid: 'k2' } })).status, 401, 'the name of a key is not the key');
});

test('a key changed while nobody was in is learned from the service, not from who comes', async (t) => {
  let keys = jwks(pair);
  const w = await box(t, { standing: ({ sessions }) => ({ standing: sessions, keys }), trade: () => ({ session: token(w.at, { by: other, head: { kid: 'k2' }, jti: 's2' }) }) });
  const fresh = { by: other, head: { kid: 'k2' } };
  const learned = () => w.calls.filter((c) => c.call === 'sessions/check' && !c.body.sessions.length).length;
  assert.equal((await w.get('/box/v1/sessions', fresh)).status, 401, 'the service does not know that key');
  for (let i = 0; i < 5; i++) assert.equal((await w.get('/box/v1/sessions', { ...fresh, head: { kid: `x${i}` } })).status, 401);
  assert.equal(learned(), 1, 'tokens made up do not make the box ask each time');
  keys = jwks(other, 'k2');
  w.at += 31000;
  const enter = await send(w.sock, 'POST', '/__swarmbox/connect', { headers: { 'x-swarmbox-host': HOST, origin: SERVICE }, body: 'ticket=t' });
  assert.equal(enter.status, 303, 'who signs in after the change gets in');
  assert.equal(learned(), 2);
  assert.equal((await w.get('/box/v1/sessions', fresh)).status, 200);
  assert.equal((await w.get('/box/v1/sessions')).status, 401, 'and the old key is good for nothing');
});

test('the check says that the box is up, and opens nothing else', async (t) => {
  const w = await box(t);
  assert.equal((await w.get('/__swarmbox/ready', { role: 'check' })).status, 204);
  assert.equal((await w.get('/', { role: 'check' })).status, 401);
  assert.equal((await send(w.sock, 'GET', '/__swarmbox/ready', { headers: { 'x-swarmbox-host': HOST } })).status, 401);
});

test('an upgrade that the server behind did not accept ends there: the next request on the connection reaches nobody', async (t) => {
  const w = await box(t);
  const got = [];
  const plain = http.createServer((req, res) => { got.push(req.headers); res.end('not a socket'); });
  await new Promise((ok) => { plain.listen(0, '127.0.0.1', ok); });
  t.after(() => { plain.close(); plain.closeAllConnections(); });
  const port = plain.address().port;
  w.state.ports.push({ port, name: null });
  const host = `${port}-${HOST}`;
  const u = await upgrade(w.sock, '/', w.as({ host }));
  assert.equal(u.status, 200);
  assert.match(u.text, /connection: close/i);
  u.socket.write(`GET /box/v1/sessions HTTP/1.1\r\nHost: x\r\nX-SwarmBox-Host: ${HOST}\r\nCookie: ${w.as().cookie}\r\n\r\n`);
  await until(() => u.closed, 'the connection to end');
  assert.equal(got.length, 1);
  assert.equal(JSON.stringify(got).includes(COOKIE), false);
});

test('before the previews are known, a preview is not taken for the Studio', async (t) => {
  const w = await box(t);
  w.state.flat.length = 0; // as while the core does not answer: this host is of no preview domain
  w.state.hosts.length = 0;
  for (const url of ['/', '/box/v1/sessions', '/device/box/v1/sessions']) assert.equal((await w.get(url, { host: PREVIEW })).status, 503, url);
  assert.equal((await upgrade(w.sock, '/box/v1/listen', w.as({ host: PREVIEW }))).status, 503);
  assert.equal(w.core.asked.length, 0);
});

test('a ticket that never ends is not waited for, and few are read at once', async (t) => {
  const w = await box(t, { bodyMs: 100 });
  const slow = () => { const u = { closed: false, text: '' }; u.socket = net.connect(w.sock, () => u.socket.write(`POST /__swarmbox/connect HTTP/1.1\r\nHost: x\r\nX-SwarmBox-Host: ${HOST}\r\nOrigin: ${SERVICE}\r\nContent-Length: 100\r\n\r\nticket=`)); u.socket.on('data', (d) => { u.text += d; }).on('close', () => { u.closed = true; }).on('error', () => {}); return u; };
  const all = Array.from({ length: 21 }, slow);
  await until(() => all.some((u) => u.text.includes(' 503 ')), 'one too many to be told');
  await until(() => all.filter((u) => u.closed).length >= 20, 'the slow ones to be cut');
  assert.equal((await send(w.sock, 'POST', '/__swarmbox/connect', { headers: { 'x-swarmbox-host': HOST, origin: SERVICE }, body: 'ticket=x' })).status, 403, 'and there is room again');
});

test('half a setting is none', () => {
  assert.equal(settingOf(setting()).host, HOST);
  const secret = { keys: [{ ...pair.privateKey.export({ format: 'jwk' }), kid: 'k1' }] };
  for (const bad of [null, {}, setting({ v: 2 }), setting({ box: 'x' }), setting({ host: 'other.example.app' }), setting({ host: `${BOX}` }), setting({ credential: '' }), setting({ service: 'http://example.app' }), setting({ service: `${SERVICE}/x` }), setting({ service: 'x' }), setting({ keys: {} }), setting({ keys: secret })]) assert.equal(settingOf(bad), null, JSON.stringify(bad));
});

test('the socket is there while the setting is', async (t) => {
  const dir = tempDir(t, 'sbg-');
  let changes = 0;
  const connect = createConnect({ door: http.createServer(), ask: async () => ({ standing: [] }) });
  const run = path.join(dir, 'run');
  fs.mkdirSync(run);
  const s = serveConnect({ dir, run, connect, changed: () => { changes += 1; }, everyMs: 1e6 });
  t.after(() => s.stop());
  const sock = path.join(run, 'door.sock');
  assert.equal(fs.existsSync(sock), false);
  fs.writeFileSync(path.join(dir, 'box.json'), JSON.stringify(setting()));
  s.look();
  await until(() => fs.existsSync(sock), 'the socket');
  assert.equal((await send(sock, 'GET', '/', { headers: { 'x-swarmbox-host': HOST } })).status, 401);
  assert.deepEqual(fs.readdirSync(path.join(dir, 'run')), ['door.sock'], 'nothing beside it: the connector is given this folder');
  fs.rmSync(path.join(dir, 'box.json'));
  s.look();
  await until(() => !fs.existsSync(sock), 'the socket to go');
  assert.equal(changes, 3);
});

test('what the service answers: a no, a silence, and never another place', async (t) => {
  let answer = (res) => res.end('{"standing":[]}');
  const seen = [];
  const server = http.createServer((req, res) => { seen.push([req.url, req.headers.authorization]); req.resume().on('end', () => answer(res)); });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  t.after(() => { server.close(); server.closeAllConnections(); });
  const at = { service: `http://127.0.0.1:${server.address().port}`, credential: 'c1' };
  assert.deepEqual(await askService(at, 'sessions/check', {}), { standing: [] });
  assert.deepEqual(seen[0], ['/connect/v1/sessions/check', 'Bearer c1']);
  const fails = async (status, refused, headers = {}) => { answer = (res) => { res.writeHead(status, headers); res.end('{}'); }; await assert.rejects(askService(at, 'x', {}), (e) => Boolean(e.refused) === refused, String(status)); };
  for (const s of [400, 401, 403, 410]) await fails(s, true);
  for (const s of [404, 429, 500, 503]) await fails(s, false);
  await fails(302, false, { location: 'http://127.0.0.1:1/' });
});
