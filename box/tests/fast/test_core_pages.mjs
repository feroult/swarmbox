// The page of an addon as the core tells of it (container/core/groups/pages.mjs), with that of T3 Code: whether it is there, its address, and a link that lets a device in.
import http from 'node:http';
import { test } from 'node:test';
import { assert, fakeTabs, fs, path, programs, serve, tempDir } from '../support/core/kit.mjs';

async function world(t, { installed = true, body = 'echo "{\\"link\\": \\"$2/pair#token=ONE\\"}"' } = {}) {
  const dir = tempDir(t);
  const app = http.createServer((req, res) => res.end('T3'));
  await new Promise((ok) => { app.listen(0, '127.0.0.1', ok); });
  t.after(() => { app.close(); app.closeAllConnections(); });
  const { port } = app.address();
  const addon = path.join(dir, 'image', 't3');
  fs.mkdirSync(addon, { recursive: true });
  fs.writeFileSync(path.join(addon, 'addon.conf'), 'NAME=t3\nVERSION=0.1\nCOMMANDS="t3"\n');
  fs.copyFileSync(new URL('../../container/addons/t3/page.json', import.meta.url), path.join(addon, 'page.json'));
  if (installed) {
    const at = path.join(dir, 'baked', 't3');
    fs.mkdirSync(path.join(at, '0.1'), { recursive: true });
    fs.writeFileSync(path.join(at, '0.1', '.swarmbox-env'), '');
    fs.symlinkSync('0.1', path.join(at, 'current'));
  }
  const p = programs(dir, { 'swarmbox-t3': body });
  const { api } = await serve(t, dir, { tabs: fakeTabs(), env: { ...p.env, SWARMBOX_T3_PORT: String(port), SWARMBOX_AGENTS_CMD: '/nowhere' } });
  const page = async () => (await api.group('pages')).pages[0];
  return { api, app, port, p, page };
}

test('T3 Code has one address, the public one first, and its link is at that one', async (t) => {
  const { api, app, port, p, page } = await world(t);
  assert.deepEqual(await page(), { addon: 't3', state: 'up', installed: true, version: '0.1', port, urls: null }, 'nobody shared it');
  await api.does('previews', 'domain_add', 'example.com');
  const urls = { public: ['https://t3.example.com/', `https://${port}.example.com/`], local: ['http://t3.localhost:7681/', `http://${port}.localhost:7681/`] };
  assert.deepEqual((await api.does('pages', 'pair', 't3')).result, { link: 'https://t3.example.com/pair#token=ONE', url: urls.public[0], minutes: 15 });
  assert.deepEqual((await page()).urls, urls);
  await api.does('pages', 'restart', 't3');
  assert.deepEqual(p.calls('swarmbox-t3'), ['link https://t3.example.com 15m', 'restart']);
  assert.deepEqual((await api.group('previews/routes')).ports, [{ port, name: 't3', door: { addon: 't3', path: '/api/auth/session', field: 'authenticated' } }], 'the gateway is told of its door');
  assert.equal((await api.refuses('pages', 'pair', 'voice')).code, 'unknown_page');
  await new Promise((ok) => { app.close(ok); app.closeAllConnections(); });
  assert.equal((await page()).state, 'starting');
});

test('its name may be the one of another server: then it has its port', async (t) => {
  const { api, port } = await world(t);
  await api.does('previews', 'share', '3030', { name: 't3' });
  assert.deepEqual((await api.does('pages', 'share', 't3')).result.urls.local, [`http://${port}.localhost:7681/`]);
});

test('without T3 Code nothing is shared; one that gives no link says why', async (t) => {
  const none = await world(t, { installed: false });
  assert.deepEqual(await none.page(), { addon: 't3', state: 'absent', installed: false, version: null, port: none.port, urls: null });
  for (const a of ['share', 'pair', 'restart']) assert.equal((await none.api.refuses('pages', a, 't3')).code, 'page_not_installed');
  assert.deepEqual((await none.api.group('previews/routes')).ports, []);
  const mute = await world(t, { body: 'echo "swarmbox-t3: the store is locked" >&2; exit 1' });
  const no = await mute.api.refuses('pages', 'pair', 't3');
  assert.deepEqual([no.code, /the store is locked$/.test(no.message)], ['unavailable', true]);
});
