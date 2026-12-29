// The blocks of the box at the Studio's own address (container/web/herdr/blocks.mjs), and what the Studio's server still does itself with them: the end of
// a sign-in to an MCP server, and the picture of a tab of the box's browser. The Studio's real handler in front of a real core.
import http from 'node:http';
import net from 'node:net';
import test from 'node:test';
import { ask, assert, fakeTabs, fs, path, programs, serve, tempDir } from '../support/core/kit.mjs';
import { choose } from '../../container/web/herdr/blocks.mjs';
import { createHttpHandler } from '../../container/web/herdr/http-routes.mjs';
import { handleBrowserUpgrade, setBrowserSizeLog } from '../../container/web/herdr/routes-browser.mjs';

/** A Studio in front of a core, unless `away`. */
async function world(t, bodies = {}, { away = false } = {}) {
  const dir = tempDir(t);
  const p = programs(dir, bodies);
  const run = path.join(dir, 'run');
  fs.mkdirSync(path.join(run, 'core'), { recursive: true });
  const box = away ? null : await serve(t, dir, { env: p.env, tabs: fakeTabs() });
  if (box) fs.symlinkSync(box.sock, path.join(run, 'core', 'box.sock'));
  process.env.SB_RUN_DIR = run;
  const server = http.createServer(createHttpHandler({ hc: { listSnapshot: () => [] }, hub: {}, worktreeHub: {} }));
  server.on('upgrade', (req, socket, head) => { handleBrowserUpgrade(req, socket, head, new URL(req.url, 'http://x')); });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  t.after(() => { server.closeAllConnections(); server.close(); });
  const at = `http://127.0.0.1:${server.address().port}`;
  const post = (where, body, headers = {}) => fetch(at + where, { method: 'POST', body: JSON.stringify(body), headers: { 'Content-Type': 'application/json', ...headers } });
  return { ...box, p, dir, at, port: server.address().port, post, get: (where) => fetch(at + where) };
}
const setting = async (w, id) => (await (await w.get('/box/v1/settings')).json()).state.items.find((i) => i.id === id).value;

test('a page asks the core at the address of the Studio, and gets its own answers and refusals', async (t) => {
  const w = await world(t);
  const r = await w.get('/box/v1');
  assert.deepEqual([r.status, r.headers.get('cache-control'), Boolean(r.headers.get('x-swarmbox-instance')), (await r.json()).box.name], [200, 'no-store', true, 'swarmbox-test-core']);
  const { state: { revision } } = await (await w.get('/box/v1/settings')).json();
  const body = ask({ action: 'set', target: null, args: { revision, values: { theme: 'nord' } } });
  const first = await (await w.post('/box/v1/settings/actions', body, { Origin: w.at })).json();
  const again = await (await w.post('/box/v1/settings/actions', body)).json();
  assert.deepEqual([first.repeated, again.repeated, await setting(w, 'theme')], [false, true, 'nord']);
  const no = await w.get('/box/v1/storage/nothing');
  assert.deepEqual([no.status, (await no.json()).error.code], [404, 'not_found']);
  assert.equal((await (await w.get('/box/v1/usage?since=never')).json()).error.code, 'bad_usage_query', 'the query goes along');
});

test('another site changes nothing, and a block that is away says so, to be asked again', async (t) => {
  const w = await world(t);
  const evil = await w.post('/box/v1/settings/actions', ask({ action: 'set', target: null, args: {} }), { Origin: 'https://evil.example' });
  assert.deepEqual([evil.status, (await evil.json()).error.code], [403, 'forbidden']);
  const bots = await w.get('/bots/v1');
  const { error } = await bots.json();
  assert.deepEqual([bots.status, error.code, error.retryable], [503, 'unavailable', true]);
  assert.equal((await w.get('/voice/v1')).status, 404);
});

test('a setting chosen at the terminal stays though another hand changed one meanwhile', async (t) => {
  const w = await world(t);
  await Promise.all(['nord', 'tokyo-night', 'nord'].map((theme) => choose({ theme })).concat(choose({ 'language.people': 'pt-BR' })));
  assert.equal(await setting(w, 'language.people'), 'pt-BR');
  await assert.rejects(choose({ 'language.people': 'xx' }), { code: 'bad_setting' });
});

test('who comes back from the sign-in of an MCP server reads how it ended, and nothing of the address runs', async (t) => {
  const w = await world(t, { 'swarmbox-mcp': `case "$*" in *denied*) echo '{"error": "denied", "message": "there is <b>none</b>"}'; exit 1;; *) echo '{"name": "<gh>"}';; esac` });
  const back = async (q) => { const r = await w.get(`/api/mcp/oauth/callback?${q}`); return { r, html: await r.text() }; };
  const good = await back('state=abcdefgh12345678&code=c0de&iss=https%3A%2F%2Fauth.example');
  assert.deepEqual([good.r.status, /data-ok="1"/.test(good.html), good.html.includes('&lt;gh&gt;'), good.html.includes('<gh>')], [200, true, true, false]);
  assert.match(good.r.headers.get('content-security-policy'), /script-src 'self'/);
  assert.deepEqual(w.p.calls('swarmbox-mcp'), ['login-finish --state=abcdefgh12345678 --code=c0de --iss=https://auth.example --json']);
  const bad = await back('state=abcdefgh12345678&error=denied');
  assert.deepEqual([bad.r.status, /data-ok="0"/.test(bad.html), bad.html.includes('&lt;b&gt;none')], [400, true, true]);
  const before = w.p.calls('swarmbox-mcp').length;
  assert.equal((await back('state=%3Cx%3E&code=1')).r.status, 400);
  assert.equal(w.p.calls('swarmbox-mcp').length, before, 'a state this box could not have made');
});

test('the picture of a tab goes to Chromium without saying who looks, and starts it when it is off', async (t) => {
  const seen = [];
  const chromium = http.createServer((req, res) => res.end('[]'));
  chromium.on('upgrade', (req, socket) => { seen.push(req); socket.resume(); socket.end('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\nframe'); });
  await new Promise((ok) => { chromium.listen(0, '127.0.0.1', ok); });
  t.after(() => { chromium.closeAllConnections(); chromium.close(); });
  const w = await world(t, { 'swarmbox-browser': `case $1 in status) if [ -f "$0.up" ]; then up=true; else up=false; fi; echo "{\\"running\\": $up, \\"port\\": ${chromium.address().port}}";; start) : > "$0.up";; esac` });
  const upgrade = (where) => new Promise((ok) => {
    let got = '';
    const s = net.connect(w.port, '127.0.0.1', () => { s.write(`GET ${where} HTTP/1.1\r\nHost: studio\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: eA==\r\nOrigin: ${w.at}\r\nCookie: secret=1\r\nCf-Access: 1\r\n\r\n`); });
    s.on('data', (d) => { got += d; });
    s.on('close', () => ok(got));
  });
  assert.match(await upgrade('/ws/browser/AAAA1111BBBB'), /^HTTP\/1\.1 101 [^]*frame$/);
  assert.deepEqual([seen[0].url, seen[0].headers.host, seen[0].headers.upgrade], ['/devtools/page/AAAA1111BBBB', `127.0.0.1:${chromium.address().port}`, 'websocket']);
  for (const h of ['origin', 'cookie', 'cf-access']) assert.equal(seen[0].headers[h], undefined, h);
  assert.match(await upgrade('/ws/browser/..%2F..'), /^HTTP\/1\.1 400 /);
  assert.equal(seen.length, 1);
});

test('the page of the browser is served by the digest of its script, and its size log keeps sizes only', async (t) => {
  const w = await world(t, {}, { away: true });
  const r = await w.get('/browser');
  assert.match(await r.text(), /src="\/browser\.js\?v=[\w-]{12}"/);
  const log = path.join(w.dir, 'sizes');
  setBrowserSizeLog(log);
  t.after(() => setBrowserSizeLog(path.join('/dev', 'null')));
  assert.equal((await w.post('/api/browser/size-log', { entries: [{ event: 'refit', fields: { want: '1172x749@2', url: 'https://secret.example/', 'Bad Key': 1 } }, { event: 'other', fields: {} }, null] })).status, 200);
  const [line, ...more] = fs.readFileSync(log, 'utf8').trim().split('\n');
  assert.deepEqual([/ refit want=1172x749@2 via=direct/.test(line), /secret|Bad/.test(line), more], [true, false, []]);
});
