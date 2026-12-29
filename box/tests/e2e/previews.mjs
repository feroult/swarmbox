// The previews as an agent, a person and the gateway meet them (previews.sh runs it in the box).
//   node previews.mjs AGENT [only]
import { execFileSync, spawn } from 'node:child_process';
import http from 'node:http';
import { assert, client, fs, opening, path, sleep, until } from '../support/core/kit.mjs';

const [, , agent, only = ''] = process.argv;
const { HOME } = process.env;
const again = (f) => async (...a) => { for (let t = Date.now(); ; await sleep(100)) try { return await f(...a); } catch (err) { if (!['ENOENT', 'ECONNREFUSED', 'ECONNRESET'].includes(err.code) || Date.now() - t > 20000) throw err; } };
const api = Object.fromEntries(Object.entries(client('/tmp/swarmbox/core/box.sock')).map(([k, f]) => [k, typeof f === 'function' ? again(f) : f]));
const swarmbox = (...a) => execFileSync('swarmbox', ['preview', ...a], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
/** A request at the web port, for a name. */
const visit = again((host, where = '/') => new Promise((ok, no) => {
  http.get({ host: '127.0.0.1', port: 7681, path: where, headers: { host }, agent: false }, (res) => { let text = ''; res.on('data', (d) => { text += d; }); res.on('end', () => ok({ status: res.statusCode, text })); }).on('error', no);
}));
const repo = path.join(HOME, 'lab', 'shop');
fs.mkdirSync(path.join(repo, 'site'), { recursive: true });
execFileSync('git', ['init', '-q', '-b', 'main', repo]);
fs.writeFileSync(path.join(repo, 'site', 'index.html'), '<title>The shop</title>fresh fruit');
const serve = (port) => spawn('python3', ['-m', 'http.server', String(port), '--bind', '127.0.0.1', '-d', 'site'], { cwd: repo, stdio: 'ignore', detached: true });

let failed = 0;
async function step(name, f) {
  if (only && !name.includes(only)) return;
  const t = Date.now();
  try { const note = await f(); console.log('PASS', name, note ? `(${note})` : '', `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.message).slice(0, 700), `${Date.now() - t} ms`); }
}

await step('a server found in a repository is listed; shared, the very next request at its name reaches it', async () => {
  serve(4100);
  const found = await until(async () => (await api.group('previews')).previews.find((p) => p.port === 4100 && p.status === 'up'), 'the server');
  assert.deepEqual([found.shared, found.title, found.repository.name], [false, 'The shop', 'shop']);
  assert.equal((await visit('4100.localhost:7681')).status, 404);
  for (let i = 0; i < 20; i += 1) {
    const [first] = swarmbox('share', '4100', '--name', `shop${i}`).split('\n');
    assert.equal(first, `http://shop${i}.localhost:7681/`);
    assert.match((await visit(`shop${i}.localhost:7681`)).text, /fresh fruit/, `the name ${i}`);
  }
  await until(async () => !/fresh fruit/.test((await visit('shop1.localhost:7681')).text), 'the old name to go');
});

await step('what the host says counts with nothing run in the box', async () => {
  const file = path.join(HOME, '.local', 'state', 'swarmbox', 'previews-host.json');
  fs.writeFileSync(file, JSON.stringify({ domains: ['example.com'], studio: ['studio.example.com'], flat: ['mybox.example.net'] }));
  await until(() => swarmbox('url', '4100') === 'https://shop19-mybox.example.net/', 'the address of the host');
  for (const host of ['4100.example.com', 'shop19.example.com', '4100-mybox.example.net']) await until(async () => /fresh fruit/.test((await visit(host)).text), host);
  for (const host of ['studio.example.com', 'mybox.example.net']) assert.match((await visit(host)).text, /SwarmBox/, host);
  assert.equal((await visit('nobody-mybox.example.net')).status, 404);
});

await step('the core and the Studio fall: what is shared is there when they are back', async () => {
  for (const what of ['core/main.mjs', 'herdr-web/server.mjs']) { try { execFileSync('pkill', ['-KILL', '-f', what]); } catch (_) {} } // of this test's own box
  await until(async () => /fresh fruit/.test((await visit('shop19.localhost:7681')).text), 'the preview', 30000);
  await until(async () => (await api.get('/v1')).box, 'the core', 30000); // the door did not fall, and needs nobody for what is shared already
  assert.equal(swarmbox('url', '4100'), 'https://shop19-mybox.example.net/');
});

await step(`${agent} shows a page by its notes: it shares the port and gives its address`, async () => {
  const { agents } = await api.get('/v1');
  const mode = (agents.find((a) => a.id === agent).modes.find((m) => m.role === 'bypass') || {}).id || null;
  const text = 'Serve the folder site of this repository on a free port with python3, in the background so that it goes on after you end, and give me the address where I can open it from my phone. Say only the address.';
  const { session } = await api.post('/v1/sessions', opening({ agent, folder: { root: 'home', path: 'lab/shop' }, mode, message: { text, images: [] } }));
  await until(async () => (await api.session(session.id)).state === 'idle', 'the end of the turn', 180000);
  const theirs = (await api.group('previews')).previews.find((p) => p.shared && p.port !== 4100);
  assert.ok(theirs, 'it shared nothing');
  const said = (await api.good('GET', `/v1/sessions/${session.id}/conversation`)).items.at(-1).text;
  const [best] = [...theirs.urls.public, ...theirs.urls.local];
  assert.ok(said.includes(best.replace(/\/$/, '')), `it said ${said}`);
  assert.match((await visit(new URL(best).host)).text, /fresh fruit/);
  return said;
});

await step('stopping the ports nobody listens on leaves the others', async () => {
  swarmbox('share', '4999');
  assert.equal(swarmbox('stop', '--down'), 'no longer shared: 4999');
  assert.match((await visit('4100.localhost:7681')).text, /fresh fruit/);
  swarmbox('stop', '--all');
  await until(async () => (await visit('4100.localhost:7681')).status === 404, 'the preview to go');
});

console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
