// The Web Studio as the gateway gives it, over a folder made here: which file answers an address, what a browser keeps of it, and what the page may do.
// Run with: node --test tests/fast/test_gateway_studio.mjs
import test from 'node:test';
import zlib from 'node:zlib';
import { build, entriesOf, named } from '../../../web/build.mjs';
import { assert, fs, path, send, tempDir, world } from '../support/gateway/kit.mjs';

const HTML = { accept: 'text/html,*/*' };
const SCRIPT = `export const words = [${Array.from({ length: 300 }, (_, i) => `'word${i}'`)}];\n`;

async function studio(t, files = {}) {
  const dir = tempDir(t, 'sbst-');
  const put = (name, text) => { const file = path.join(dir, name); fs.mkdirSync(path.dirname(file), { recursive: true }); fs.writeFileSync(file, text); return file; };
  for (const [name, text] of Object.entries({ 'index.html': '<title>home</title>', 'usage.html': '<title>usage</title>', 'not-found.html': '<title>lost</title>', 'app.js': SCRIPT, 'favicon.svg': '<svg/>', 'vendor/xterm.js': 'x', ...files })) put(name, text);
  const w = await world(t, { pages: dir });
  return { dir, put, get: (url, headers = {}, method = 'GET') => send(w.port, method, url, { headers }), port: w.port };
}

test('an address is a file or a page without its ending, and nothing else of the disk', async (t) => {
  const s = await studio(t, { '.hidden': 'no', 'app.js.br': 'packed', '../sbst-outside.txt': 'no' });
  t.after(() => fs.rmSync(path.join(s.dir, '..', 'sbst-outside.txt'), { force: true }));
  for (const [url, body] of [['/', '<title>home</title>'], ['/index.html', '<title>home</title>'], ['/usage?embed=1', '<title>usage</title>'], ['/app.js?v=abc', SCRIPT], ['/favicon.ico', '<svg/>']]) assert.equal((await s.get(url)).body, body, url);
  for (const url of ['/.hidden', '/app.js.br', '/../sbst-outside.txt', '/%2e%2e/sbst-outside.txt', '/vendor/..%2f.hidden', '/vendor', '/vendor/', '//app.js', '/usage/', '/api/tabs', '/app.js%00']) {
    const r = await s.get(url);
    assert.deepEqual([r.status, r.body.error.code], [404, 'not_found'], url);
  }
  assert.equal((await s.get('/', {}, 'POST')).status, 404, 'it only gives');
  const lost = await s.get('/nothing', HTML);
  assert.deepEqual([lost.status, lost.body], [404, '<title>lost</title>'], 'a person gets a page of the Studio');
});

test('a page is never kept, a file is asked about again, and what is not ours stays an hour', async (t) => {
  const s = await studio(t);
  const [page, file, vendor] = [await s.get('/'), await s.get('/app.js'), await s.get('/vendor/xterm.js')];
  assert.deepEqual([page, file, vendor].map((r) => r.headers['cache-control']), ['no-store', 'no-cache', 'public, max-age=3600']);
  assert.equal(page.headers.etag, undefined);
  const { etag, 'last-modified': at } = file.headers;
  const again = async (headers) => { const r = await s.get('/app.js', headers); return [r.status, r.bytes.length]; };
  assert.deepEqual(await again({ 'if-none-match': etag }), [304, 0]);
  assert.deepEqual(await again({ 'if-none-match': `"other", W/${etag}` }), [304, 0]);
  assert.deepEqual(await again({ 'if-modified-since': at }), [304, 0]);
  assert.equal((await again({ 'if-none-match': '"other"', 'if-modified-since': at }))[0], 200, 'the tag is worth more than the date');
  s.put('app.js', `${SCRIPT}// more`);
  const now = await s.get('/app.js', { 'if-none-match': etag });
  assert.deepEqual([now.status, now.body], [200, `${SCRIPT}// more`]);
});

test('a page of another version is asked for again, once, and then runs the script there is', async (t) => {
  const s = await studio(t);
  const own = (await s.get('/app.js')).headers.etag.slice(1, 13);
  assert.equal((await s.get(`/app.js?v=${own}`)).body, SCRIPT);
  const old = await s.get('/app.js?v=AAAAAAAAAAAA', { 'if-none-match': `"${own}"` });
  assert.deepEqual([old.status, old.headers['cache-control'], old.headers.etag], [200, 'no-store', undefined]);
  const kept = new Map();
  const memory = { getItem: (k) => kept.get(k) ?? null, setItem: (k, v) => kept.set(k, v) };
  const run = (sessionStorage, window = {}) => {
    const did = [];
    new Function('window', 'sessionStorage', 'location', 'load', old.body.replace('import(', 'load('))(window, sessionStorage, { reload: () => did.push('reload') }, (at) => did.push(at));
    return did;
  };
  const page = {};
  assert.deepEqual([run(memory, page), run(memory, page)], [['reload'], []], 'its other scripts wait for the new page');
  assert.deepEqual(run(memory), ['/app.js'], 'it came back as old');
  kept.set('swarmbox.renewed', String(Date.now() - 3600000));
  assert.deepEqual(run(memory), ['reload'], 'another day');
  assert.deepEqual(run({ getItem() { throw new Error('off'); } }), ['/app.js']);
});

test('a packed copy goes to a browser that takes it, the smallest first, and is told apart from the others', async (t) => {
  const s = await studio(t, { 'app.js.br': zlib.brotliCompressSync(SCRIPT), 'app.js.gz': zlib.gzipSync(SCRIPT) });
  const taken = async (accept) => { const r = await s.get('/app.js', accept ? { 'accept-encoding': accept } : {}); assert.equal(Number(r.headers['content-length']), r.bytes.length); assert.equal(r.headers.vary, 'Accept-Encoding'); return r; };
  const [br, gz, plain, refused] = [await taken('gzip, deflate, br'), await taken('gzip'), await taken(''), await taken('br;q=0, gzip')];
  assert.deepEqual([br, gz, plain, refused].map((r) => r.headers['content-encoding']), ['br', 'gzip', undefined, 'gzip']);
  assert.deepEqual([zlib.brotliDecompressSync(br.bytes), zlib.gunzipSync(gz.bytes), plain.bytes].map(String), [SCRIPT, SCRIPT, SCRIPT]);
  assert.equal(new Set([br, gz, plain].map((r) => r.headers.etag)).size, 3);
  assert.equal((await s.get('/app.js', { 'accept-encoding': 'br', 'if-none-match': br.headers.etag })).status, 304);
  assert.equal((await s.get('/', { 'accept-encoding': 'br' })).headers.vary, undefined, 'a small one has no packed copy');
  const head = await s.get('/app.js', { 'accept-encoding': 'br' }, 'HEAD');
  assert.deepEqual([head.status, head.bytes.length, head.headers['content-length']], [200, 0, br.headers['content-length']]);
});

test('a page runs only the scripts of the Studio, and talks only to the address it was asked at', async (t) => {
  const s = await studio(t);
  const said = async (host) => Object.fromEntries((await send(s.port, 'GET', '/usage', { host })).headers['content-security-policy'].split('; ').map((d) => [d.split(' ')[0], d.split(' ').slice(1).join(' ')]));
  const here = await said('box.example.com');
  assert.deepEqual([here['default-src'], here['script-src'], here['object-src'], here['frame-ancestors'], here['connect-src']], ["'self'", "'self'", "'none'", "'self'", "'self' ws://box.example.com wss://box.example.com"]);
  assert.equal((await said('a b;c'))['connect-src'], "'self'", 'a name that is no name adds nothing');
  const { headers } = await s.get('/app.js');
  assert.deepEqual([headers['x-content-type-options'], headers['x-frame-options'], headers['referrer-policy'], headers['cross-origin-opener-policy']], ['nosniff', 'SAMEORIGIN', 'same-origin', 'same-origin']);
  assert.match(headers['permissions-policy'], /^microphone=\(self\), camera=\(\)/);
});

test('with the Web Studio off the box gives its APIs, and says so to a person', async (t) => {
  const w = await world(t, { pages: null });
  const page = await send(w.port, 'GET', '/', { headers: HTML });
  assert.deepEqual([page.status, /The Web Studio is off/.test(page.body)], [404, true]);
  assert.equal((await send(w.port, 'GET', '/app.js')).body.error.code, 'not_found');
  assert.equal((await w.owner('GET', '/gateway/v1')).status, 200);
});

test('the Studio of this checkout is made whole: every page, its scripts by what is in them, and the types a telephone asks for', async (t) => {
  const out = tempDir(t, 'sbst-');
  const vendor = tempDir(t, 'sbst-');
  fs.writeFileSync(path.join(vendor, 'xterm.js'), 'x');
  await build(out, { plain: true, vendor });
  assert.deepEqual(fs.readdirSync(out).filter((n) => ['build.mjs', 'package.json', 'node_modules'].includes(n)), []);
  for (const name of entriesOf(out)) assert.ok(fs.existsSync(path.join(out, `${name}.js`)), name);
  assert.match(fs.readFileSync(path.join(out, 'index.html'), 'utf8'), /<script type="module" src="\/app\.js\?v=[\w-]{12}">/);
  const w = await world(t, { pages: out });
  const { body: manifest } = await send(w.port, 'GET', '/manifest.webmanifest');
  assert.deepEqual([manifest.id, manifest.start_url, manifest.scope, manifest.display], ['/', '/', '/', 'standalone']);
  const icons = manifest.icons.filter((i) => i.type === 'image/png');
  assert.deepEqual(new Set(icons.map((i) => i.sizes)), new Set(['192x192', '512x512']));
  for (const i of icons) { const r = await send(w.port, 'GET', i.src); assert.deepEqual([r.status, r.headers['content-type'], r.bytes.subarray(1, 4).toString()], [200, 'image/png', 'PNG'], i.src); }
  // behind a login, a manifest asked for without the cookie gets the login's page, and what is installed is a bookmark
  for (const name of fs.readdirSync(out).filter((n) => n.endsWith('.html'))) for (const link of fs.readFileSync(path.join(out, name), 'utf8').match(/<link rel="manifest"[^>]*>/g) || []) assert.match(link, /crossorigin="use-credentials"/, name);
});

test('what is in a script changes its address, and only its own', (t) => {
  const dir = tempDir(t, 'sbst-');
  const put = (name, text) => fs.writeFileSync(path.join(dir, name), text);
  put('a.js', 'one'); put('b.css', 'two');
  const page = '<link href="/b.css"><script src="/vendor/x.js"></script><script src="/a.js"></script>';
  const before = named(page, dir);
  assert.match(before, /^<link href="\/b\.css\?v=[\w-]{12}"><script src="\/vendor\/x\.js"><\/script><script src="\/a\.js\?v=[\w-]{12}"><\/script>$/);
  put('a.js', 'three');
  const [was, is] = [before, named(page, dir)].map((h) => h.match(/v=([\w-]{12})/g));
  assert.deepEqual([was[0] === is[0], was[1] === is[1]], [true, false]);
  assert.throws(() => named('<script src="/none.js"></script>', dir), /not there/);
});

test('a page has one module script: Safari up to iOS 26 runs a second one before what both import is ready', () => {
  const web = path.join(import.meta.dirname, '../../../web');
  const pages = fs.readdirSync(web).filter((n) => n.endsWith('.html'));
  assert.ok(pages.includes('index.html'));
  const many = pages.filter((n) => [...fs.readFileSync(path.join(web, n), 'utf8').matchAll(/<script\b[^>]*\btype="?module\b/g)].length > 1);
  assert.deepEqual(many, []);
});
