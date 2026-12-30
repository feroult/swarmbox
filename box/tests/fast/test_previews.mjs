// Previews: the gateway's proxy by name (container/gateway/previews.mjs, routes.mjs; its place in the door is in test_gateway_door.mjs).
// What is shared, under which name and address, is the core's: tests/fast/test_core_previews.mjs.
//
// Run: node --test tests/fast/test_previews.mjs
//
// Serves a fake app (echoes what it received, redirects, answers a websocket upgrade) and the proxy on 127.0.0.1 at random ports;
// routes are kept in memory and reset before each test. Nothing reaches a live box or the network.
import assert from 'node:assert/strict';
import http from 'node:http';
import net from 'node:net';
import { after, beforeEach, describe, test } from 'node:test';
import { createPreviewProxy } from '../../container/gateway/previews.mjs';
import { createPreviewRoutes } from '../../container/gateway/routes.mjs';

/** A port nobody listens on, nor will: below those the system gives to who asks for any, which are the ones the other tests get. */
async function deadPort() {
  for (let port = 20000 + (process.pid % 10000); ; port += 1) {
    const s = net.createServer();
    const free = await new Promise((ok) => { s.on('error', () => ok(false)); s.listen(port, '127.0.0.1', () => ok(true)); });
    if (!free) continue;
    await new Promise((ok) => { s.close(ok); });
    return port;
  }
}

async function startHarness({ connectTimeoutMs = 50, headerTimeoutMs = 2000 } = {}) {
  let state = { ports: [], domains: [], hosts: [], flat: [] };
  const routes = createPreviewRoutes({ read: async () => structuredClone(state) });
  const sockets = new Set();
  const track = (srv) => srv.on('connection', (s) => { sockets.add(s); s.on('close', () => sockets.delete(s)); });

  const app = http.createServer((req, res) => {
    if (req.url === '/redir') { res.writeHead(302, { Location: `http://127.0.0.1:${app.address().port}/next?x=1` }); res.end(); return; }
    if (req.url === '/late') { setTimeout(() => res.end('late'), 2 * connectTimeoutMs); return; } // past the connect wait
    if (req.url === '/never') return; // past the header wait
    if (req.url === '/sse') { // quiet for more than two header waits
      res.writeHead(200, { 'Content-Type': 'text/event-stream' });
      res.write('data: one\n\n');
      setTimeout(() => res.end('data: two\n\n'), 2.5 * headerTimeoutMs);
      return;
    }
    if (req.url === '/csp') { res.writeHead(200, { 'Content-Security-Policy': "script-src 'self'" }); res.end('csp'); return; }
    const body = JSON.stringify({ url: req.url, method: req.method, headers: req.headers });
    res.writeHead(200, { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) });
    res.end(body);
  });
  app.on('upgrade', (req, socket) => {
    socket.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n');
    socket.write(`host=${req.headers.host}\n`);
    socket.on('data', (d) => socket.write(`echo:${d}`));
  });
  track(app);
  await new Promise((ok) => app.listen(0, '127.0.0.1', ok));

  const proxy = createPreviewProxy({ routes, reservedPorts: [7681], connectTimeoutMs, headerTimeoutMs });
  const front = http.createServer(async (req, res) => {
    await routes.read();
    const m = await proxy.find(req);
    if (m) return proxy.handleRequest(req, res, m);
    res.end('STUDIO');
  });
  front.on('upgrade', async (req, s, h) => {
    await routes.read();
    const m = await proxy.find(req);
    if (m) return proxy.handleUpgrade(req, s, h, m);
    s.end('HTTP/1.1 418 Studio\r\n\r\n');
  });
  track(front);
  await new Promise((ok) => front.listen(0, '127.0.0.1', ok));

  const frontPort = front.address().port;
  const appPort = app.address().port;
  const reset = () => { state = { ports: [], domains: [], hosts: [], flat: [] }; };
  const tell = (more) => {
    state = { ...state, ...more };
    state.hosts = [...new Set([...state.hosts, ...state.flat])].sort();
  };
  const share = (port, name = null) => {
    tell({ ports: [...state.ports.filter((p) => p.port !== port), { port, name }] });
  };

  const get = (host, urlPath = '/', headers = {}) => new Promise((resolve, reject) => {
    const req = http.request({ host: '127.0.0.1', port: frontPort, path: urlPath, method: 'GET', headers: { Host: host, ...headers } }, (res) => {
      const parts = [];
      res.on('data', (d) => parts.push(d));
      res.on('end', () => resolve({ status: res.statusCode, headers: res.headers, rawHeaders: res.rawHeaders, body: Buffer.concat(parts).toString('utf8') }));
    });
    req.on('error', reject);
    req.end();
  });

  const framePolicies = async (host, urlPath = '/csp') => {
    const { rawHeaders } = await get(host, urlPath);
    const out = [];
    for (let i = 0; i < rawHeaders.length; i += 2) {
      const k = rawHeaders[i].toLowerCase();
      if (k === 'content-security-policy' || k === 'x-frame-options') out.push(rawHeaders[i + 1]);
    }
    return out;
  };

  const upgrade = (host, urlPath = '/ws') => new Promise((resolve, reject) => {
    const s = net.connect(frontPort, '127.0.0.1', () => {
      s.write(`GET ${urlPath} HTTP/1.1\r\nHost: ${host}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nOrigin: http://${host}\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\r\n`);
      resolve(s);
    });
    s.on('error', reject);
  });

  const readUntil = (s, marker) => new Promise((resolve, reject) => {
    let buf = '';
    const onData = (d) => {
      buf += d.toString('utf8');
      if (buf.includes(marker)) { clean(); resolve(buf); }
    };
    const onEnd = () => { clean(); resolve(buf); };
    const onErr = (err) => { clean(); reject(err); };
    const clean = () => { s.off('data', onData); s.off('end', onEnd); s.off('close', onEnd); s.off('error', onErr); };
    s.on('data', onData); s.on('end', onEnd); s.on('close', onEnd); s.on('error', onErr);
  });

  const close = () => { for (const s of sockets) s.destroy(); front.close(); app.close(); };
  return { app: appPort, front: frontPort, connectTimeoutMs, headerTimeoutMs, reset, tell, share, get, framePolicies, upgrade, readUntil, close };
}

const H = await startHarness({ connectTimeoutMs: 50, headerTimeoutMs: 2000 });
const Q = await startHarness({ connectTimeoutMs: 50, headerTimeoutMs: 80 });
after(() => { H.close(); Q.close(); });

/** The page of an addon with a door of its own: it knows one cookie, and says so. */
async function doorWorld(t, { link = async () => 'https://elsewhere.example/pair#token=ONE', says } = {}) {
  const app = http.createServer((req, res) => {
    if (req.url !== '/in') { res.end('T3'); return; }
    res.end(says ?? JSON.stringify({ let_in: req.headers.cookie === 't3=in' }));
  });
  await new Promise((ok) => { app.listen(0, '127.0.0.1', ok); });
  const { port } = app.address();
  const links = [];
  const routes = createPreviewRoutes({ read: async () => ({ ports: [{ port, name: 't3', door: { addon: 't3', path: '/in', field: 'let_in' } }], domains: [], hosts: [], flat: [] }) });
  await routes.read();
  const proxy = createPreviewProxy({ routes, link: (addon) => { links.push(addon); return link(); } });
  const front = http.createServer((req, res) => proxy.handleRequest(req, res, { ok: true, port, parent: 'localhost', host: 't3.localhost' }));
  await new Promise((ok) => { front.listen(0, '127.0.0.1', ok); });
  t.after(() => { for (const s of [app, front]) { s.close(); s.closeAllConnections(); } });
  const get = (url, headers) => new Promise((ok, no) => { http.get({ host: '127.0.0.1', port: front.address().port, path: url, agent: false, headers: { host: 't3.localhost', ...headers } }, (res) => { res.resume(); ok([res.statusCode, res.headers.location]); }).on('error', no); });
  return { get, links };
}
const PAGE = { 'sec-fetch-mode': 'navigate', 'sec-fetch-dest': 'document' };

describe('previews', { concurrency: true }, () => {
test('who opens the page of an addon and is not let in yet gets its link; who is in, and a page that only asks, do not', async (t) => {
  const w = await doorWorld(t);
  assert.deepEqual(await w.get('/', PAGE), [302, '/pair#token=ONE'], 'at the address that was asked');
  assert.deepEqual(await w.get('/', { accept: 'text/html,*/*' }), [302, '/pair#token=ONE'], 'a browser that does not say how it asks');
  w.links.length = 0;
  for (const [url, headers] of [['/', { ...PAGE, cookie: 'CF_Authorization=x; t3=in' }], ['/', { ...PAGE, 'sec-fetch-dest': 'iframe' }], ['/', { 'sec-fetch-mode': 'cors', accept: 'text/html' }], ['/', {}], ['/pair', PAGE]]) assert.deepEqual(await w.get(url, headers), [200, undefined], url);
  assert.equal(w.links.length, 0);
});

test('with no link, or another program on that port, its own page comes', async (t) => {
  const none = await doorWorld(t, { link: async () => { throw new Error('away'); } });
  assert.deepEqual(await none.get('/', PAGE), [200, undefined]);
  for (const says of ['a site', '{"let_in": 0}', 'null']) {
    const other = await doorWorld(t, { says });
    assert.deepEqual([await other.get('/', PAGE), other.links.length], [[200, undefined], 0], says);
  }
});

describe('one after the other: each test sets the routes', { concurrency: false }, () => {
describe('proxy', () => {
  beforeEach(() => H.reset());

  test('a registered port is proxied with the app seeing its own loopback name', async () => {
    H.share(H.app);
    const host = `${H.app}.localhost:${H.front}`;
    const { status, body } = await H.get(host, '/a?b=1', { Origin: `http://${host}`, Cookie: 'CF_Authorization=jwt; theme=dark', 'Cf-Access-Jwt-Assertion': 'jwt' });
    assert.equal(status, 200, body);
    const seen = JSON.parse(body);
    assert.equal(seen.url, '/a?b=1');
    assert.equal(seen.headers.host, `127.0.0.1:${H.app}`);
    assert.equal(seen.headers.origin, `http://127.0.0.1:${H.app}`);
    assert.equal(seen.headers['x-forwarded-host'], host);
    assert.equal(seen.headers.cookie, 'theme=dark'); // the login of the box stays with the box
    assert.equal('cf-access-jwt-assertion' in seen.headers, false);
  });

  test('a preview name never reaches the studio', async () => {
    const { status, body } = await H.get(`${H.app}.localhost`);
    assert.equal(status, 404);
    assert.match(body, new RegExp(`swarmbox preview share ${H.app}`));
    assert.doesNotMatch(body, /STUDIO/);
    assert.equal((await H.get(`localhost:${H.front}`)).body, 'STUDIO');
  });

  test('an ipv4 address is the studio not a port', async () => {
    H.share(127);
    assert.equal((await H.get(`127.0.0.1:${H.front}`)).body, 'STUDIO');
  });

  test('a named preview answers by its name and any other name is the studio', async () => {
    H.share(H.app, 'hello');
    const { status, body } = await H.get(`hello.localhost:${H.front}`, '/n');
    assert.deepEqual([status, JSON.parse(body).url], [200, '/n']);
    const s = await H.upgrade('hello.localhost');
    try {
      const marker = `host=127.0.0.1:${H.app}\n`;
      assert.ok((await H.readUntil(s, marker)).includes(marker));
    } finally { s.destroy(); }
    assert.equal((await H.get('web.localhost')).body, 'STUDIO');
    assert.equal((await H.get('hello.unknown.org')).body, 'STUDIO', 'a name of a domain that is not a preview one');
  });

  test("the studio's own host is never a preview", async () => {
    H.share(H.app, 'hello');
    H.tell({ domains: ['example.org'] });
    H.tell({ domains: ['example.org'], hosts: ['hello.example.org'] });
    assert.equal((await H.get('hello.example.org')).body, 'STUDIO');
    assert.equal((await H.get('hello.localhost')).status, 200);
  });

  test('a public domain is served only once it is added', async () => {
    H.share(H.app);
    const { status, body } = await H.get(`${H.app}.example.com`);
    assert.equal(status, 404);
    assert.ok(body.includes('swarmbox preview domain add example.com'));
    H.tell({ domains: ['example.com'] });
    assert.equal((await H.get(`${H.app}.example.com`)).status, 200);
  });

  test('the web port is never a preview', async () => {
    assert.equal((await H.get('7681.localhost')).status, 403);
  });

  test("only the studio may frame a preview besides itself and the app's own policy stays", async () => {
    H.share(H.app, 'hello');
    H.tell({ domains: ['example.org'] });
    const home = await H.framePolicies('hello.localhost:7681');
    const untold = await H.framePolicies('hello.example.org');
    H.tell({ domains: ['example.org'], hosts: ['web.example.org'] });
    const told = await H.framePolicies('hello.example.org');
    assert.deepEqual(home, ["script-src 'self'", "frame-ancestors 'self' http://localhost:7681 http://127.0.0.1:7681"]);
    assert.deepEqual(untold, ["script-src 'self'", "frame-ancestors 'self'"], 'no Studio told: no other origin');
    assert.deepEqual(told, ["script-src 'self'", "frame-ancestors 'self' https://web.example.org"]);
  });

  test('a refused preview page may be framed by nothing else', async () => {
    assert.deepEqual(await H.framePolicies(`${H.app}.localhost`, '/'), ["frame-ancestors 'self'", 'SAMEORIGIN']);
  });

  test('the box answers its own two paths of a preview and returns only to its studio', async () => {
    const port = await deadPort(); // the box answers, whatever the app does
    H.share(port, 'hello');
    H.tell({ domains: ['example.org'], hosts: ['web.example.org'] });
    const frame = await H.get('hello.example.org', '/__swarmbox/frame');
    assert.equal(frame.status, 200);
    assert.ok(frame.body.includes('swarmbox:preview-frame'));
    assert.ok(frame.headers['content-security-policy'].endsWith("frame-ancestors 'self' https://web.example.org"));
    assert.equal('x-frame-options' in frame.headers, false);
    const back = '/__swarmbox/return?studio=';
    const ok = await H.get('hello.example.org', `${back}web.example.org`);
    assert.deepEqual([ok.status, ok.headers.location], [302, 'https://web.example.org/?preview=signed-in']);
    for (const other of ['evil.example', 'web.example.org.evil.example', 'web.example.org@evil.example', '']) {
      const r = await H.get('hello.example.org', `${back}${other}`);
      assert.deepEqual([r.status, r.headers.location ?? null], [404, null], other);
    }
    assert.equal((await H.get('9.example.org', '/__swarmbox/frame')).status, 404, 'a port not shared has no path of the box');
  });

  test('a redirect to the loopback stays on the public name', async () => {
    H.share(H.app);
    const { status, headers } = await H.get(`${H.app}.localhost`, '/redir');
    assert.equal(status, 302);
    assert.equal(headers.location, '/next?x=1');
  });

  test('a shared port with no server answers 502 at once', async () => {
    const port = await deadPort();
    H.share(port);
    const started = performance.now();
    const { status, body } = await H.get(`${port}.localhost`);
    assert.equal(status, 502);
    assert.ok(body.includes(`127.0.0.1:${port}`));
    assert.ok(performance.now() - started < H.headerTimeoutMs, 'a refused connection is told before the header wait ends');
  });

  test('the page of a shared port with no server may be framed by the studio as its preview', async () => {
    const port = await deadPort();
    H.share(port);
    assert.deepEqual(await H.framePolicies(`${port}.localhost:7681`, '/'), ["frame-ancestors 'self' http://localhost:7681 http://127.0.0.1:7681"]);
  });

  test('an app slower than the connect wait still answers', async () => {
    H.share(H.app);
    const { status, body } = await H.get(`${H.app}.localhost`, '/late');
    assert.deepEqual([status, body], [200, 'late']);
  });

  test('a websocket upgrade is piped both ways', async () => {
    H.share(H.app);
    const s = await H.upgrade(`${H.app}.localhost`);
    try {
      const first = await H.readUntil(s, `host=127.0.0.1:${H.app}\n`);
      assert.ok(first.includes('101 Switching Protocols'));
      s.write('ping');
      assert.ok((await H.readUntil(s, 'echo:ping')).includes('echo:ping'));
    } finally { s.destroy(); }
  });
});

describe('flat previews', () => {
  beforeEach(() => H.reset());

  test('both forms answer side by side and the studio host stays the studio', async () => {
    H.share(H.app, 'meu-site');
    H.tell({ domains: ['example.org'], hosts: ['web.example.org'], flat: ['mybox.example.org'] });
    for (const host of [`${H.app}-mybox.example.org`, 'meu-site-mybox.example.org', `${H.app}.example.org`, 'meu-site.example.org', `${H.app}.localhost:7681`]) {
      const { status, body } = await H.get(host, '/p');
      assert.equal(status, 200, host);
      const seen = JSON.parse(body);
      assert.deepEqual([seen.url, seen.headers.host, seen.headers['x-forwarded-host']], ['/p', `127.0.0.1:${H.app}`, host], host);
    }
    assert.equal((await H.get('mybox.example.org')).body, 'STUDIO');
    assert.equal((await H.get('web.example.org')).body, 'STUDIO');
  });

  test('a flat preview redirects, upgrades and may be framed by its studio', async () => {
    H.share(H.app);
    H.tell({ flat: ['mybox.example.org'] });
    const host = `${H.app}-mybox.example.org`;
    const r = await H.get(host, '/redir');
    assert.deepEqual([r.status, r.headers.location], [302, '/next?x=1']);
    const s = await H.upgrade(host);
    try {
      assert.ok((await H.readUntil(s, `host=127.0.0.1:${H.app}\n`)).includes('101 Switching Protocols'));
    } finally { s.destroy(); }
    assert.deepEqual(await H.framePolicies(host), ["script-src 'self'", "frame-ancestors 'self' https://mybox.example.org"]);
  });

  test('with flat off nothing changes', async () => {
    H.share(H.app, 'hello');
    H.tell({ domains: ['example.org'], hosts: ['mybox.example.org'] });
    assert.equal((await H.get(`${H.app}-mybox.example.org`)).body, 'STUDIO');
    assert.equal((await H.get('hello-mybox.example.org')).body, 'STUDIO');
    assert.equal((await H.get('hello.example.org')).status, 200);
  });

  test('a port is 1 to 65535 with no leading zero and unregistered ones are refused', async () => {
    H.share(H.app);
    H.tell({ flat: ['mybox.example.org'] });
    assert.equal((await H.get(`${H.app}-mybox.example.org`)).status, 200);
    for (const part of ['0', `0${H.app}`, '65536', '123456']) {
      const { status, body } = await H.get(`${part}-mybox.example.org`);
      assert.equal(status, 404, part);
      assert.doesNotMatch(body, /STUDIO/, part);
    }
    const { status, body } = await H.get('65535-mybox.example.org');
    assert.equal(status, 404);
    assert.ok(body.includes('swarmbox preview share 65535'));
    assert.equal((await H.get('7681-mybox.example.org')).status, 403, 'the web port is never a preview');
    const s = await H.upgrade('65535-mybox.example.org');
    try {
      assert.ok((await H.readUntil(s, '\r\n\r\n')).includes('404'));
    } finally { s.destroy(); }
  });

  test('a name may hold hyphens and an unknown name is refused', async () => {
    H.share(H.app, 'my-app-2');
    H.tell({ flat: ['mybox.example.org'] });
    assert.equal((await H.get('my-app-2-mybox.example.org')).status, 200);
    const { status, body } = await H.get('nope-mybox.example.org');
    assert.equal(status, 404);
    assert.ok(body.includes('--name nope'));
    assert.doesNotMatch(body, /STUDIO/);
  });

  test('look-alike hosts are not previews', async () => {
    H.share(H.app, 'hello');
    H.tell({ flat: ['mybox.example.org'] });
    for (const host of [`${H.app}-mybox.example.org.evil.com`, `${H.app}-myboxx.example.org`, `${H.app}-xmybox.example.org`, `${H.app}-mybox.evil.example.org`,
      'hello-mybox.example.com', `${H.app}.mybox.example.org`, '-mybox.example.org', 'mybox.example.org']) {
      const { status, body } = await H.get(host);
      assert.equal(status === 200 && body.startsWith('{'), false, host);
    }
    assert.equal((await H.get(`${H.app}-mybox.example.org`, '/', { 'X-Forwarded-Host': 'mybox.example.org' })).status, 200);
    assert.equal((await H.get('mybox.example.org', '/', { 'X-Forwarded-Host': `${H.app}-mybox.example.org` })).body, 'STUDIO', 'X-Forwarded-Host is never read');
  });

  test('the longest flat label wins', async () => {
    H.share(H.app);
    H.tell({ flat: ['box.example.org', 'my-box.example.org'] });
    assert.equal((await H.get(`${H.app}-my-box.example.org`)).status, 200);
    assert.ok((await H.framePolicies(`${H.app}-my-box.example.org`))[1].includes('https://my-box.example.org'));
  });
});

});

describe('quiet apps', { concurrency: true }, () => {
  Q.share(Q.app);

  test('a quiet event stream is not cut', async () => {
    const { status, headers, body } = await Q.get(`${Q.app}.localhost`, '/sse');
    assert.deepEqual([status, headers['content-type']], [200, 'text/event-stream']);
    assert.equal(body, 'data: one\n\ndata: two\n\n');
  });

  test('an app that never answers is said to be slow not absent', async () => {
    const { status, body } = await Q.get(`${Q.app}.localhost`, '/never');
    assert.equal(status, 504);
    assert.ok(body.includes('too slowly'));
    assert.equal(body.includes('Nothing answers'), false);
  });
});
});
