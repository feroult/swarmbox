// The previews (container/core/groups/previews.mjs, ports.mjs): what is shared under which name and address, which servers of the box are the person's, and
// what the gateway is told. The servers are real ones on random ports of the loopback; who owns a port is read from a /proc of the test.
import http from 'node:http';
import net from 'node:net';
import { test } from 'node:test';
import { portsOf } from '../../container/core/ports.mjs';
import { assert, fakeTabs, fs, path, serve, tempDir, until } from '../support/core/kit.mjs';

const listen = (t, server) => new Promise((ok) => { server.listen(0, '127.0.0.1', () => { t.after(() => { server.closeAllConnections?.(); server.close(); }); ok(server.address().port); }); });
const page = (t, title, type = 'text/html', more = {}) => listen(t, http.createServer((req, res) => { res.writeHead(200, { 'Content-Type': type, ...more }); res.end(`<title>${title}</title>`); }));
const mute = (t) => listen(t, net.createServer((s) => s.on('error', () => {})));
/** A port nobody listens on: one just given back. */
const free = async () => { const s = net.createServer(); await new Promise((ok) => { s.listen(0, '127.0.0.1', ok); }); const { port } = s.address(); await new Promise((ok) => { s.close(ok); }); return port; };

/** A /proc of its own: `procs`: { pid: { argv, cwd, parent, ports, env, exe } }. */
function procOf(dir, procs) {
  const proc = path.join(dir, 'proc');
  fs.mkdirSync(path.join(proc, 'net'), { recursive: true });
  const rows = [];
  let inode = 100;
  for (const [pid, p] of Object.entries(procs)) {
    const at = path.join(proc, pid);
    fs.mkdirSync(path.join(at, 'fd'), { recursive: true });
    fs.writeFileSync(path.join(at, 'cmdline'), p.argv.map((a) => `${a}\0`).join(''));
    fs.writeFileSync(path.join(at, 'environ'), Object.entries(p.env || {}).map(([k, v]) => `${k}=${v}\0`).join(''));
    fs.writeFileSync(path.join(at, 'stat'), `${pid} (a (b) c) S ${p.parent || 1} 0 0`);
    if (p.cwd) fs.symlinkSync(p.cwd, path.join(at, 'cwd'));
    if (p.exe) fs.symlinkSync(p.exe, path.join(at, 'exe'));
    for (const [i, where] of (p.ports || []).entries()) {
      const [addr, port, state = '0A'] = [].concat(where).length > 1 ? where : ['0100007F', where];
      inode += 1;
      rows.push(`   0: ${addr}:${port.toString(16).toUpperCase().padStart(4, '0')} 00000000:0000 ${state} 0:0 0:0 0 1000 0 ${inode} 1 0`);
      fs.symlinkSync(`socket:[${inode}]`, path.join(at, 'fd', String(i + 3)));
    }
  }
  fs.writeFileSync(path.join(proc, 'net', 'tcp'), ['  sl  local_address', ...rows].join('\n'));
  return proc;
}

function repository(dir, name, branch = 'main') {
  const repo = path.join(dir, name);
  fs.mkdirSync(path.join(repo, '.git'), { recursive: true });
  fs.writeFileSync(path.join(repo, '.git', 'HEAD'), `ref: refs/heads/${branch}\n`);
  return repo;
}

async function world(t, { env = {}, host, procs = {}, dir = tempDir(t) } = {}) {
  const w = { dir, hostFile: path.join(dir, 'state', 'swarmbox', 'previews-host.json') };
  w.host = (o) => { fs.mkdirSync(path.dirname(w.hostFile), { recursive: true }); fs.writeFileSync(w.hostFile, JSON.stringify(o)); };
  if (host) w.host(host);
  w.up = () => serve(t, dir, { tabs: fakeTabs(), env: { SWARMBOX_AGENTS_CMD: '/nowhere', SWARMBOX_TEST_PROC_DIR: procOf(tempDir(t), procs), SWARMBOX_TEST_PREVIEWS_HOST_MS: '20', ...env } });
  Object.assign(w, await w.up());
  w.share = async (port, args = {}) => (await w.api.does('previews', 'share', String(port), args)).result;
  w.no = async (...what) => (await w.api.refuses('previews', ...what)).code;
  w.routes = () => w.api.group('previews/routes');
  return w;
}

test('a shared port has its addresses, the best first, and keeps them over a restart of the core', async (t) => {
  const w = await world(t);
  const port = await page(t, 'The till');
  assert.deepEqual(await w.share(port), { port, name: null, urls: { public: [], local: [`http://${port}.localhost:7681/`] }, listening: true });
  await w.api.does('previews', 'domain_add', 'Example.COM.');
  assert.deepEqual((await w.share(port, { name: 'till' })).urls, {
    public: ['https://till.example.com/', `https://${port}.example.com/`], local: ['http://till.localhost:7681/', `http://${port}.localhost:7681/`],
  });
  assert.equal((await w.share(port)).name, 'till', 'shared again, it keeps its name');
  w.kill();
  const { api } = await w.up();
  assert.equal((await api.group(`previews/address?port=${port}`)).urls.public[0], 'https://till.example.com/');
  assert.equal((await api.does('previews', 'share', String(port), { name: null })).result.name, null);
});

test('flat addresses come before the others, from the host and from the setting of the box', async (t) => {
  const w = await world(t, { host: { domains: ['example.com'], flat: ['mybox.example.com'] }, env: { SWARMBOX_PREVIEWS_FLAT: 'other.example.org, 10.0.0.1,nodot' } });
  const { urls } = await w.share(3030, { name: 'hello' });
  assert.deepEqual(urls.public, ['https://hello-other.example.org/', 'https://3030-other.example.org/', 'https://hello-mybox.example.com/', 'https://3030-mybox.example.com/', 'https://hello.example.com/', 'https://3030.example.com/']);
  assert.deepEqual((await w.routes()).flat, ['other.example.org', 'mybox.example.com']);
  w.host({ flat: ['mybox.example.com', `${'m'.repeat(40)}.example.com`] });
  for (const name of ['mybox', 'app-mybox', 'n'.repeat(23)]) assert.equal(await w.no('share', '3031', { name }), 'bad_name', name);
  assert.equal((await w.share(3031, { name: 'n'.repeat(22) })).name.length, 22, 'as long as one part of an address');
});

test('a name is of one port, one part of an address, and never one of the box', async (t) => {
  const w = await world(t, { host: { domains: ['example.com'], studio: ['studio.example.com'] } });
  await w.share(3030, { name: 'app' });
  assert.equal(await w.no('share', '3031', { name: 'app' }), 'name_taken');
  for (const name of ['www', 'web', 'localhost', 'swarmbox-test-core', 'studio', '9lives', 'my app', 'App', '-a', 'a-', '', 'x'.repeat(41), 7]) assert.equal(await w.no('share', '3032', { name }), 'bad_name', String(name));
  assert.deepEqual((await w.routes()).ports, [{ port: 3030, name: 'app' }], 'what is refused shares nothing');
  await w.api.does('previews', 'stop', '3030');
  assert.equal((await w.share(3031, { name: 'app' })).name, 'app');
});

test('what is no port, no domain, not shared or the box itself is refused', async (t) => {
  const w = await world(t, { env: { SWARMBOX_WEB_PORT: '7700' } });
  for (const port of ['0', '65536', '03030', '3030x', '-1', null]) assert.equal(await w.no('share', port), 'bad_port', port);
  for (const port of ['7681', '7700']) assert.equal(await w.no('share', port), 'port_of_the_box');
  for (const domain of ['not a domain', 'localhost', '10.0.0.1', null]) assert.equal(await w.no('domain_add', domain), 'bad_domain', domain);
  assert.equal((await w.api.wrong('previews/address?port=3030')).code, 'not_shared');
  assert.equal((await w.share(3030)).urls.local[0], 'http://3030.localhost:7700/');
});

test('stopping one, those nobody listens on, or all; one that was not shared is none', async (t) => {
  const w = await world(t);
  const [up, a, b] = [await page(t, 'x'), await free(), await free()];
  for (const p of [up, a, b]) await w.share(p);
  const stop = async (action, target) => (await w.api.does('previews', action, target)).result.stopped;
  assert.deepEqual(await stop('prune'), [a, b].sort((x, y) => x - y));
  assert.deepEqual([await stop('stop', String(a)), await stop('stop', String(up))], [[], [up]]);
  await w.share(up);
  await w.share(a);
  assert.deepEqual([await stop('stop'), (await w.routes()).ports], [[up, a].sort((x, y) => x - y), []]);
});

test('the list asks every server, and says whose it is', async (t) => {
  const { setTimeout: later } = globalThis;
  t.mock.method(globalThis, 'setTimeout', (f, ms, ...a) => later(f, ms === 1500 ? 250 : ms, ...a)); // how long a server that says nothing is waited for
  const dir = tempDir(t);
  const shop = repository(dir, 'shop', 'new-till');
  const [html, text, quiet, gone] = [await page(t, ' My &amp;\n App '), await page(t, 'no', 'text/plain'), await mute(t), await free()];
  const w = await world(t, { dir, procs: { 10: { argv: ['/usr/bin/node', 'server.js', '--port', '1'], cwd: path.join(shop), ports: [html] }, 11: { argv: ['vite'], cwd: shop, ports: [text, quiet] }, 12: { argv: ['nc'], cwd: dir, ports: [9] } } });
  for (const p of [html, gone]) await w.share(p);
  const { previews } = await w.api.group('previews');
  assert.deepEqual(previews.map((p) => p.port), [html, text, quiet, gone].sort((a, b) => a - b), 'port 9 is of no repository');
  const of = (port) => { const { latency_ms: ms, shared_at: at, urls, ...p } = previews.find((x) => x.port === port); return { ...p, urls: urls.local.length, at: Boolean(at), slow: ms >= 200 }; };
  const repository_ = { name: 'shop', path: shop, branch: 'new-till', worktree: false };
  assert.deepEqual(of(html), { port: html, name: null, shared: true, at: true, status: 'up', http_status: 200, title: 'My & App', framed: true, repository: repository_, command: 'node server.js --port', urls: 1, slow: false });
  assert.deepEqual(of(text), { port: text, name: null, shared: false, at: false, status: 'up', http_status: 200, title: '', framed: true, repository: repository_, command: 'vite', urls: 0, slow: false });
  assert.deepEqual([of(quiet).status, of(quiet).slow, of(gone).status, of(gone).repository, of(gone).command], ['listening', true, 'down', null, '']);
});

test('a page that refuses the frame of another address is told apart', async (t) => {
  const w = await world(t);
  const cases = [[{ 'X-Frame-Options': 'DENY' }, false], [{ 'Content-Security-Policy': "default-src *; frame-ancestors 'none'" }, false], [{ 'Content-Security-Policy': "frame-ancestors 'self'" }, false],
    [{ 'Content-Security-Policy': 'frame-ancestors *', 'X-Frame-Options': 'DENY' }, true], [{ 'Content-Security-Policy': "script-src 'self'" }, true]];
  const ports = await Promise.all(cases.map(([h]) => page(t, 'x', 'text/html', h)));
  for (const p of ports) await w.share(p);
  const { previews } = await w.api.group('previews');
  assert.deepEqual(ports.map((port) => previews.find((p) => p.port === port).framed), cases.map(([, framed]) => framed));
});

test('the servers of agents, of the box and of its tests are left out; what an agent starts for its person is not', async (t) => {
  const dir = tempDir(t);
  const lib = path.join(dir, 'addons', 'voice', 'lib');
  fs.mkdirSync(path.join(lib, 'box_voice'), { recursive: true });
  const cases = {
    20: [true, { argv: ['demo', '--serve'] }], 21: [true, { argv: ['node', '/opt/x/bin/demo.js'] }], 22: [true, { argv: ['x'], exe: '/opt/demo' }],
    23: [true, { argv: ['python3', '-m', 'box_voice'] }], 24: [true, { argv: ['node', '/usr/local/share/swarmbox/gateway/main.mjs'] }],
    25: [true, { argv: ['node', 'x.js'], env: { SWARMBOX_TEST_SUITE: '1' } }], 26: [true, { argv: ['typescript-language-server'], parent: 27 }],
    27: [false, { argv: ['bash'], parent: 20 }], 28: [false, { argv: ['npm', 'run', 'dev'], parent: 20 }], 29: [false, { argv: ['my-mcp-site'] }],
    30: [false, { argv: ['python3', '-m', 'http.server'] }], 31: [false, { argv: ['node', '-m'] }],
  };
  const proc = procOf(dir, Object.fromEntries(Object.entries(cases).map(([pid, [, p]]) => [pid, { ...p, ports: [Number(pid) + 3000] }])));
  const found = portsOf({ proc, agents: ['demo'], modules: [lib] });
  for (const [pid, [inner, p]] of Object.entries(cases)) assert.equal(found.get(Number(pid) + 3000).inner, inner, p.argv.join(' '));
});

test('only who listens on the loopback or on every address counts', (t) => {
  const V6 = ['00000000000000000000000001000000', '00000000000000000000000000000000', '0000000000000000FFFF00000100007F'];
  const proc = procOf(tempDir(t), { 5: { argv: ['x'], ports: [['0100007F', 3001], ['00000000', 3002], ['0A00000F', 3003], ['0100007F', 3004, '01'], ...V6.map((a, i) => [a, 3010 + i])] } });
  assert.deepEqual([...portsOf({ proc }).keys()], [3001, 3002, 3010, 3011, 3012]);
  assert.deepEqual([...portsOf({ proc: '/nowhere' }).keys()], []);
});

test('the gateway hears when its routes change, by an action and by the host', async (t) => {
  const w = await world(t);
  const { head } = (await w.api.get('/v1')).journal;
  const changes = async () => (await w.api.good('GET', `/v1/events?after=${head}`)).events.filter((e) => e.type === 'group.changed' && e.data.group === 'previews').length;
  await w.share(3030, { name: 'app' });
  assert.equal(await changes(), 1);
  w.host({ domains: ['example.com'], studio: ['studio.example.com'] });
  await until(async () => (await changes()) > 1, 'the change of the host');
  assert.deepEqual(await w.routes(), { ports: [{ port: 3030, name: 'app' }], domains: ['example.com'], hosts: ['studio.example.com'], flat: [] });
  await w.api.does('previews', 'domain_add', 'example.org');
  assert.deepEqual((await w.api.group('previews')).domains, [{ name: 'example.com', from: 'host' }, { name: 'example.org', from: 'box' }]);
  assert.deepEqual((await w.api.does('previews', 'domain_remove', 'example.org')).result.domains, ['example.com']);
  fs.writeFileSync(w.hostFile, '{"domains": [');
  assert.deepEqual((await w.routes()).domains, [], 'a file cut in the middle tells nothing');
});
