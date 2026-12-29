// How the Studio keeps the routes of the previews (container/web/herdr/preview-routes.mjs), and which request it calls a preview's. The proxy itself is in
// test_previews.py.
import { test } from 'node:test';
import { createPreviewProxy } from '../../container/web/herdr/preview-proxy.mjs';
import { createPreviewRoutes } from '../../container/web/herdr/preview-routes.mjs';
import { addressHere, previewsHere } from '../../container/web/herdr/public/app/previews-here.js';
import { assert } from '../support/core/kit.mjs';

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
