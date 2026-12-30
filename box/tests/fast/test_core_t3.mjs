// T3 Code as the core tells of it (container/core/groups/t3.mjs): whether it is there, its address, and a link that lets a device in.
import http from 'node:http';
import { test } from 'node:test';
import { assert, fakeTabs, fs, path, programs, serve, tempDir } from '../support/core/kit.mjs';

async function world(t, { installed = true, body = 'echo "{\\"pairUrl\\": \\"$2/pair#token=ONE\\"}"' } = {}) {
  const dir = tempDir(t);
  const app = http.createServer((req, res) => res.end('T3'));
  await new Promise((ok) => { app.listen(0, '127.0.0.1', ok); });
  t.after(() => { app.close(); app.closeAllConnections(); });
  const { port } = app.address();
  const addon = path.join(dir, 'image', 't3');
  fs.mkdirSync(addon, { recursive: true });
  fs.writeFileSync(path.join(addon, 'addon.conf'), 'NAME=t3\nVERSION=0.1\nCOMMANDS="t3"\n');
  if (installed) {
    const at = path.join(dir, 'baked', 't3');
    fs.mkdirSync(path.join(at, '0.1'), { recursive: true });
    fs.writeFileSync(path.join(at, '0.1', '.swarmbox-env'), '');
    fs.symlinkSync('0.1', path.join(at, 'current'));
  }
  const p = programs(dir, { 'swarmbox-t3': body });
  const { api } = await serve(t, dir, { tabs: fakeTabs(), env: { ...p.env, SWARMBOX_T3_PORT: String(port), SWARMBOX_AGENTS_CMD: '/nowhere' } });
  return { api, app, port, p };
}

test('T3 Code has one address, the public one first, and its link is at that one', async (t) => {
  const { api, app, port, p } = await world(t);
  assert.deepEqual(await api.group('t3'), { state: 'up', installed: true, version: '0.1', port, urls: null }, 'nobody shared it');
  await api.does('previews', 'domain_add', 'example.com');
  const urls = { public: ['https://t3.example.com/', `https://${port}.example.com/`], local: ['http://t3.localhost:7681/', `http://${port}.localhost:7681/`] };
  assert.deepEqual((await api.does('t3', 'pair')).result, { link: 'https://t3.example.com/pair#token=ONE', url: urls.public[0], minutes: 15 });
  assert.deepEqual((await api.group('t3')).urls, urls);
  await api.does('t3', 'restart');
  assert.deepEqual(p.calls('swarmbox-t3'), ['link https://t3.example.com 15m', 'restart']);
  await new Promise((ok) => { app.close(ok); app.closeAllConnections(); });
  assert.equal((await api.group('t3')).state, 'starting');
});

test('its name may be the one of another server: then it has its port', async (t) => {
  const { api, port } = await world(t);
  await api.does('previews', 'share', '3030', { name: 't3' });
  assert.deepEqual((await api.does('t3', 'share')).result.urls.local, [`http://${port}.localhost:7681/`]);
});

test('without T3 Code nothing is shared; one that gives no link says why', async (t) => {
  const none = await world(t, { installed: false });
  assert.deepEqual(await none.api.group('t3'), { state: 'absent', installed: false, version: null, port: none.port, urls: null });
  for (const a of ['share', 'pair', 'restart']) assert.equal((await none.api.refuses('t3', a)).code, 't3_not_installed');
  assert.deepEqual((await none.api.group('previews/routes')).ports, []);
  const mute = await world(t, { body: 'echo "swarmbox-t3: the store is locked" >&2; exit 1' });
  const no = await mute.api.refuses('t3', 'pair');
  assert.deepEqual([no.code, /the store is locked$/.test(no.message)], ['unavailable', true]);
});
