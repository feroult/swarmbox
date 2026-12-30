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
  assert.deepEqual(await page(), { addon: 't3', state: 'up', installed: true, version: '0.1', port, urls: null, connects: true }, 'nobody shared it');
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

test('its page is no preview: not in the list, and nobody stops, renames or shares it there', async (t) => {
  const { api, port, page } = await world(t);
  const { urls } = (await api.does('pages', 'share', 't3')).result;
  await api.does('previews', 'share', '3030', { name: 'till' });
  const { previews, pages } = await api.group('previews');
  assert.deepEqual([previews.filter((p) => p.shared).map((p) => p.port), pages], [[3030], [{ addon: 't3', port, status: 'up', urls }]]);
  for (const [action, args] of [['stop', {}], ['share', { name: 'mine' }]]) assert.equal((await api.refuses('previews', action, String(port), args)).code, 'page_of_the_box');
  assert.match((await api.refuses('previews', 'share', '3030', { name: 't3' })).message, /the page of t3 has it/);
  assert.deepEqual((await api.does('previews', 'stop')).result.stopped, [3030]);
  assert.deepEqual((await page()).urls, urls);
});

test('one that does not answer keeps its address when the dead ones are cleaned', async (t) => {
  const { api, app, port } = await world(t);
  await api.does('pages', 'share', 't3');
  await new Promise((ok) => { app.close(ok); app.closeAllConnections(); });
  assert.deepEqual((await api.does('previews', 'prune')).result.stopped, []);
  assert.deepEqual((await api.group('previews')).pages.map((p) => [p.port, p.status]), [[port, 'down']]);
});

test('the port of an addon that is not installed is anybody\'s', async (t) => {
  const { api, port } = await world(t, { installed: false });
  await api.does('previews', 'share', String(port), { name: 'mine' });
  const { previews, pages } = await api.group('previews');
  assert.deepEqual([previews.filter((p) => p.shared).map((p) => p.name), pages], [['mine'], []]);
  assert.deepEqual((await api.does('previews', 'stop', String(port))).result.stopped, [port]);
});

test('from another machine: its program begins it, says how it is and turns it off', async (t) => {
  const { api, p } = await world(t, { body: 'echo "{\\"state\\":\\"$2\\",\\"sign_in\\":null,\\"account\\":null,\\"message\\":null,\\"more\\":1}" | sed "s/start/preparing/;s/status/on/"' });
  const said = (state) => ({ addon: 't3', state, sign_in: null, account: null, message: null });
  assert.deepEqual((await api.does('pages', 'connect', 't3')).result, said('preparing'));
  assert.deepEqual(await api.group('pages/connect?addon=t3'), said('on'));
  assert.deepEqual((await api.does('pages', 'disconnect', 't3')).result, said('off'));
  assert.deepEqual(p.calls('swarmbox-t3'), ['connect start', 'connect status', 'connect off']);
  assert.equal((await api.wrong('pages/connect')).code, 'unknown_page');
});

test('without T3 Code nothing is shared; one that gives no link says why', async (t) => {
  const none = await world(t, { installed: false });
  assert.deepEqual(await none.page(), { addon: 't3', state: 'absent', installed: false, version: null, port: none.port, urls: null, connects: true });
  for (const a of ['share', 'pair', 'restart', 'connect', 'disconnect']) assert.equal((await none.api.refuses('pages', a, 't3')).code, 'page_not_installed');
  assert.deepEqual((await none.api.group('previews/routes')).ports, []);
  const mute = await world(t, { body: 'echo "swarmbox-t3: the store is locked" >&2; exit 1' });
  const no = await mute.api.refuses('pages', 'pair', 't3');
  assert.deepEqual([no.code, /the store is locked$/.test(no.message)], ['unavailable', true]);
});
