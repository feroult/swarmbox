// How the gateway keeps the routes of the previews (container/gateway/routes.mjs), and which request it calls a preview's. The proxy itself is in
// test_previews.py.
import http from 'node:http';
import { test } from 'node:test';
import { createPreviewProxy } from '../../container/gateway/previews.mjs';
import { createPreviewRoutes } from '../../container/gateway/routes.mjs';
import { addressHere, previewsHere } from '../../container/studio/app/previews-here.js';
import { assert } from '../support/core/kit.mjs';
import { send, world as gateway } from '../support/gateway/kit.mjs';

function world(routes = {}) {
  const w = { state: { ports: [], domains: ['example.com'], hosts: ['studio.example.com'], flat: [], ...routes }, reads: 0, away: false, gate: null };
  w.routes = createPreviewRoutes({ read: async () => { w.reads += 1; const now = structuredClone(w.state); if (w.gate) await w.gate; if (w.away) throw new Error('away'); return now; } });
  const proxy = createPreviewProxy({ routes: w.routes, reservedPorts: [7681] });
  w.find = async (host) => { const m = await proxy.find({ headers: { host } }); return m && (m.ok ? m.port : m.reason); };
  return w;
}

test('a port shared a moment ago is found before the core tells of it; what is known asks nobody', async () => {
  const w = world();
  await w.routes.read();
  assert.deepEqual([await w.find('localhost:7681'), await w.find('127.0.0.1:7681'), await w.find('studio.example.com'), await w.find('else.example.net'), w.reads], [null, null, null, null, 1]);
  assert.deepEqual([await w.find('3030.example.com'), w.reads], ['unshared', 2]);
  w.state.ports = [{ port: 3030, name: 'till' }];
  assert.deepEqual([await w.find('till.example.com'), w.reads], [3030, 3], 'asked a moment before, it was not');
  assert.deepEqual([await w.find('3030.example.com'), await w.find('3030.localhost'), w.reads], [3030, 3030, 3]);
  assert.deepEqual([await Promise.all(Array.from({ length: 20 }, () => w.find('3031.example.com'))).then((all) => new Set(all).size), w.reads <= 5], [1, true], 'one read stands for many that ask at once');
  assert.equal(await w.find('nobody.example.com'), null);
});

test('a change told while the routes are read is read after it', async () => {
  const w = world();
  let open;
  w.gate = new Promise((r) => { open = r; });
  const first = w.routes.read();
  w.state.ports = [{ port: 3030, name: null }];
  const second = w.routes.read();
  open();
  await Promise.all([first, second]);
  assert.equal(await w.find('3030.localhost'), 3030);
});

test('while the core is away what it said stands; before it said anything a preview is told to wait, and the Studio answers', async () => {
  const w = world({ ports: [{ port: 3030, name: null }] });
  w.away = true;
  assert.deepEqual([await w.find('3030.localhost'), await w.find('studio.example.com')], ['starting', null]);
  w.away = false;
  assert.equal(await w.find('3030.localhost'), 3030);
  w.away = true;
  await w.routes.read();
  assert.equal(await w.find('3030.localhost'), 3030);
});

test('a page sees each preview at the address that works from where it is', () => {
  const p = { port: 3030, name: 'till', shared: true, urls: { public: ['https://till.example.com/'], local: ['http://till.localhost:7681/', 'http://3030.localhost:7681/'] } };
  const state = { domains: [{ name: 'example.com', from: 'host' }], hosts: ['studio.example.com'], previews: [p, { port: 4000, name: null, shared: false, urls: { public: [], local: [] } }] };
  const at = (hostname, port = '') => { const here = previewsHere(state, { hostname, port }); return [here.inPanel, addressHere(here.previews[0], { hostname })]; };
  assert.deepEqual(at('localhost', '9000'), [true, 'http://till.localhost:9000/']);
  assert.deepEqual(at('127.0.0.1', '7681'), [true, 'http://till.localhost:7681/']);
  assert.deepEqual(at('studio.example.com'), [true, 'https://till.example.com/']);
  assert.deepEqual(at('studio.example.com.evil.com'), [false, 'https://till.example.com/']);
  assert.equal(addressHere({ urls: { public: [], local: ['http://a.localhost:7681/'] } }, { hostname: 'studio.example.com' }), 'http://a.localhost:7681/', 'with no public one, the one at home');
  assert.deepEqual(previewsHere(state, { hostname: 'localhost', port: '7681' }).domains, ['example.com']);
});

test('a port is a number from 1 to 65535 written in one way; another number is a name, and so the Studio\'s', async () => {
  const w = world({ ports: [{ port: 9, name: 'db' }, { port: 1024, name: null }], flat: ['mybox.example.org'] });
  await w.routes.read();
  const of = async (...hosts) => Promise.all(hosts.map((h) => w.find(h)));
  assert.deepEqual(await of('1.localhost', '65535.localhost', '9.localhost'), ['unshared', 'unshared', 9]);
  assert.deepEqual(await of('0.localhost', '65536.localhost', '09.localhost', '99999.localhost'), [null, null, null, null]);
  assert.deepEqual(await of('9-mybox.example.org', '1024-mybox.example.org', 'db-mybox.example.org'), [9, 1024, 9]);
});

/** An app behind the door of the gateway: it keeps what it heard. */
async function app(t) {
  const w = await gateway(t);
  const heard = [];
  const server = http.createServer((req, res) => { heard.push(req); res.end('the app'); });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  t.after(() => { server.close(); server.closeAllConnections(); });
  const { port } = server.address();
  w.state.ports.push({ port, name: null });
  const host = `${port}.localhost:${w.port}`;
  return { heard, port, host, ask: (method, url, headers = {}) => send(w.port, method, url, { host, headers }), at: (name) => send(w.port, 'GET', '/', { host: name }) };
}

test('an app hears its own address where the preview\'s was, and who asks from elsewhere as they are', async (t) => {
  const a = await app(t);
  const hears = async (headers) => { await a.ask('GET', '/', headers); return a.heard.at(-1).headers; };
  const here = `http://127.0.0.1:${a.port}`;
  const own = await hears({ origin: `https://${a.host}`, referer: `https://${a.host}/a?b=1`, 'x-forwarded-proto': 'https, http', 'x-forwarded-for': '10.0.0.9' });
  assert.deepEqual([own.origin, own.referer, own['x-forwarded-proto'], own['x-forwarded-for']], [here, `${here}/a?b=1`, 'https', '10.0.0.9, 127.0.0.1']);
  const other = await hears({ origin: 'https://evil.example', referer: `https://${a.host}.evil.example/` });
  assert.deepEqual([other.origin, other.referer, other['x-forwarded-proto'], other['x-forwarded-for']], ['https://evil.example', `https://${a.host}.evil.example/`, 'http', '127.0.0.1']);
  assert.equal((await hears({ connection: 'close, x-mine', upgrade: 'h2c' })).upgrade, undefined, 'only a socket is upgraded');
});

test('of the paths of the box in a preview only two are read, and never by the app; the rest is the app\'s', async (t) => {
  const a = await app(t);
  const head = await a.ask('HEAD', '/__swarmbox/frame');
  assert.deepEqual([head.status, head.bytes.length, Number(head.headers['content-length']) > 0], [200, 0, true]);
  assert.match((await a.ask('GET', '/__swarmbox/frame?x=1')).body, /preview-frame/);
  assert.deepEqual([(await a.ask('GET', `/__swarmbox/return?studio=localhost:${a.host.split(':')[1]}`)).status, (await a.ask('GET', '/__swarmbox/return')).status], [302, 404]);
  assert.equal(a.heard.length, 0);
  for (const [method, url] of [['POST', '/__swarmbox/frame'], ['GET', '/__swarmbox/else']]) assert.equal((await a.ask(method, url)).body, 'the app', url);
  assert.deepEqual(a.heard.map((r) => [r.method, r.url]), [['POST', '/__swarmbox/frame'], ['GET', '/__swarmbox/else']]);
});

test('a page that waits for the box asks again by itself; one that says no does not', async (t) => {
  const a = await app(t);
  const no = await a.at('1.localhost');
  assert.deepEqual([no.status, no.headers.refresh], [404, undefined]);
  const w = await gateway(t);
  Object.defineProperty(w, 'state', { get() { throw new Error('away'); } });
  const wait = await send(w.port, 'GET', '/', { host: '1.localhost' });
  assert.deepEqual([wait.status, Number(wait.headers.refresh) > 0], [503, true]);
});
