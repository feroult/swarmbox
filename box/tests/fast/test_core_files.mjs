// The files of the box for who looks at them (box-v1, `files`), what a client keeps, the traces it writes, and what is shown to a person.
import http from 'node:http';
import net from 'node:net';
import test from 'node:test';
import { execFileSync } from 'node:child_process';
import { Files } from '../../container/core/files.mjs';
import { connect } from '../../container/api/ws.mjs';
import { AUTHOR, agentsIn, ask, assert, fakeTabs, fs, lives, path, programs, serve, tempDir, until } from '../support/core/kit.mjs';

const PNG = Buffer.from('89504e470d0a1a0a0000000d49484452', 'hex');

async function world(t, { bodies = {}, ...more } = {}) {
  const dir = fs.realpathSync(tempDir(t));
  const p = programs(dir, bodies);
  const s = await serve(t, dir, { tabs: fakeTabs(), env: { ...p.env, SWARMBOX_AGENTS_CMD: agentsIn(dir) }, ...more });
  const put = (rel, text = '') => { const f = path.join(s.home, rel); fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f, text); return f; };
  const raw = (where, { method = 'GET', headers = {} } = {}) => new Promise((ok, no) => {
    http.request({ socketPath: s.sock, path: `/v1/files/raw/${where}`, method, headers }, (res) => { const b = []; res.on('data', (d) => b.push(d)).on('end', () => ok({ status: res.statusCode, headers: res.headers, text: Buffer.concat(b).toString() })); }).on('error', no).end();
  });
  return { ...s, dir, p, put, raw, read: (view, q) => s.api.group(`files/${view}?${new URLSearchParams(q)}`), wrong: (view, q) => s.api.wrong(`files/${view}?${new URLSearchParams(q)}`) };
}

test('a file is found as a person writes it, and said what it is', async (t) => {
  const w = await world(t);
  const md = w.put('shop/README.md', '# Shop\n');
  w.put('shop/run', '#!/bin/sh\n');
  w.put('shop/blob', Buffer.from([0, 66, 67]));
  w.put('shop/odd', Buffer.from([1, 66, 67]));
  for (const q of [{ path: '~/shop/README.md' }, { path: 'README.md', in: '~/shop' }, { path: md }]) assert.equal((await w.read('stat', q)).path, md);
  const kinds = {};
  for (const n of ['README.md', 'run', 'blob', 'odd', '.']) { const o = await w.read('stat', { path: n, in: '~/shop' }); kinds[n] = [o.kind, o.category]; }
  assert.deepEqual(kinds, { 'README.md': ['file', 'markdown'], run: ['file', 'text'], blob: ['file', 'binary'], odd: ['file', 'text'], '.': ['dir', 'dir'] });
  assert.equal((await w.read('text', { path: md })).content, '# Shop\n');
  assert.deepEqual(await w.read('text', { path: '~/shop/blob' }).then((o) => [o.binary, o.content, o.truncated]), [true, '', false]);
  fs.truncateSync(w.put('huge.txt', 'x'), 40 << 20);
  const huge = await w.read('stat', { path: '~/huge.txt' });
  assert.equal(huge.size, 40 << 20);
  assert.equal((await w.read('text', { path: '~/huge.txt' })).truncated, true, 'only its start is read');
  for (const p of ['', 'a\0b']) assert.equal((await w.wrong('stat', { path: p })).code, 'bad_request');
});

test('nothing outside is shown, nor a key, by any way to it', async (t) => {
  const w = await world(t);
  const key = w.put('.ssh/id', 'KEY');
  w.put('.swarmbox/env', 'K=1');
  w.put('.local/state/swarmbox/gateway/devices.json', '{}');
  w.put('.sshd-notes', 'fine');
  fs.mkdirSync(path.join(w.home, 'shop'));
  fs.symlinkSync(key, path.join(w.home, 'shop', 'notes.txt'));
  fs.symlinkSync('/etc', path.join(w.home, 'shop', 'etc'));
  for (const [p, code] of [['~/.ssh/id', 'secret'], ['~/.ssh', 'secret'], ['~/shop/notes.txt', 'secret'], ['~/.swarmbox/env', 'secret'], ['~/.local/state/swarmbox/gateway/devices.json', 'secret'], ['/etc/passwd', 'outside'], ['~/shop/etc/passwd', 'outside'], ['~/none', 'not_found'], ['', 'bad_request']]) {
    assert.equal((await w.wrong('text', { path: p })).code, code, p);
  }
  assert.deepEqual([(await w.raw('home/.ssh/id')).status, (await w.raw('box/etc/passwd')).status, (await w.raw(`home/${'..%2F'.repeat(12)}etc/passwd`)).status], [403, 403, 403]);
  assert.deepEqual((await w.read('list', { path: '~/shop' })).entries.map((e) => e.name), ['etc']);
  assert.equal((await w.read('stat', { path: '~/.sshd-notes' })).name, '.sshd-notes');
});

test('a folder whose name begins as the home folder does is another one', (t) => {
  const [home, other] = ['me-', 'me-old-'].map((n) => fs.mkdtempSync(`/dev/shm/swarmbox-test-${n}`)); // /tmp is shown whole
  t.after(() => { for (const d of [home, other, `${home}2`]) fs.rmSync(d, { recursive: true, force: true }); });
  fs.mkdirSync(`${home}2`);
  const files = new Files({ home, run: home });
  assert.equal(files.place('~'), home);
  for (const p of [`${home}2`, other]) assert.throws(() => files.place(p), { code: 'outside' });
});

test('a folder has its folders first, and says when there is more', async (t) => {
  const w = await world(t);
  for (const n of ['b10.txt', 'b9.txt', 'z/x']) w.put(`d/${n}`);
  execFileSync('mkfifo', [path.join(w.home, 'd', 'pipe')]);
  const o = await w.read('list', { path: '~/d' });
  assert.deepEqual([o.entries.map((e) => [e.name, e.kind]), o.parent, o.truncated], [[['z', 'dir'], ['b9.txt', 'file'], ['b10.txt', 'file'], ['pipe', 'other']], w.home, false]);
  assert.equal((await w.wrong('text', { path: '~/d/pipe' })).code, 'bad_request');
  assert.equal((await w.wrong('list', { path: '~/d/b9.txt' })).code, 'bad_request');
  w.put('links/a.odd');
  fs.symlinkSync('/nowhere', path.join(w.home, 'links/lost'));
  fs.symlinkSync(path.join(w.home, 'd'), path.join(w.home, 'links/to-d'));
  fs.symlinkSync(path.join(w.home, 'd/pipe'), path.join(w.home, 'links/to-pipe'));
  fs.symlinkSync('round', path.join(w.home, 'links/round'));
  assert.deepEqual((await w.read('list', { path: '~/links' })).entries.map((e) => [e.name, e.kind, e.category]), [['to-d', 'dir', 'dir'], ['a.odd', 'file', 'text'], ['to-pipe', 'other', 'binary']], 'a link to nothing is left out');
  for (let i = 0; i < 501; i++) w.put(`many/${i}`);
  const many = await w.read('list', { path: '~/many' });
  assert.deepEqual([many.entries.length, many.truncated], [500, true]);
});

test('the bytes of a file, whole or a part; a page runs in a sandbox', async (t) => {
  const w = await world(t);
  w.put('a b/clip.txt', '0123456789');
  w.put('page.html', '<h1>x</h1>');
  const at = 'home/a%20b/clip.txt';
  const all = await w.raw(at);
  assert.deepEqual([all.status, all.text, all.headers['content-length']], [200, '0123456789', '10']);
  const part = async (range) => { const r = await w.raw(at, { headers: { range } }); return [r.status, r.text, r.headers['content-range']]; };
  assert.deepEqual(await part('bytes=2-4'), [206, '234', 'bytes 2-4/10']);
  assert.deepEqual(await part('bytes=-3'), [206, '789', 'bytes 7-9/10']);
  assert.deepEqual(await part('bytes=8-'), [206, '89', 'bytes 8-9/10']);
  assert.deepEqual(await part('bytes=3-3'), [206, '3', 'bytes 3-3/10']);
  assert.deepEqual(await part('bytes=-30'), [206, '0123456789', 'bytes 0-9/10']);
  assert.deepEqual(await part('bytes=20-'), [416, '', 'bytes */10']);
  assert.deepEqual(await w.raw(at, { method: 'HEAD' }).then((r) => [r.status, r.text, r.headers['content-length']]), [200, '', '10']);
  assert.equal((await w.raw(`box${w.home}/a%20b/clip.txt`)).text, '0123456789');
  const csp = (await w.raw('home/page.html')).headers['content-security-policy'];
  assert.ok(/^sandbox allow-scripts;/.test(csp) && !/allow-same-origin/.test(csp), csp);
  assert.match((await w.raw('home/page.html?download=1')).headers['content-disposition'], /^attachment; filename\*=UTF-8''page\.html$/);
});

test('files are found by letters, those git ignores left out', async (t) => {
  const w = await world(t);
  for (const f of ['src/till.py', 'src/deep/till_test.py', 'skip/till.log', '.gitignore', '.venv/till.py', 'node_modules/till.js']) w.put(`shop/${f}`, 'skip\n.venv\nnode_modules\n');
  assert.deepEqual((await w.read('find', { in: '~/shop', q: 'TILL' })).files, ['skip/till.log', 'src/till.py', 'src/deep/till_test.py'].sort((a, b) => a.length - b.length));
  execFileSync('git', ['init', '-q'], { cwd: path.join(w.home, 'shop') });
  assert.deepEqual((await w.read('find', { in: '~/shop', q: 'TILL' })).files, ['src/till.py', 'src/deep/till_test.py']);
});

test('a pasted picture is kept, the last fifty of them, and nothing else is', async (t) => {
  const w = await world(t);
  const keep = async (b) => (await w.api.does('files', 'keep_image', null, { data: b.toString('base64') })).result.path;
  const first = await keep(PNG);
  assert.deepEqual(fs.readFileSync(first), PNG);
  fs.utimesSync(first, 1, 1);
  for (let i = 0; i < 50; i++) await keep(PNG);
  assert.deepEqual([fs.readdirSync(path.dirname(first)).length, fs.existsSync(first)], [50, false]);
  assert.equal((await w.api.refuses('files', 'keep_image', null, { data: Buffer.from('<svg onload=alert(1)>').toString('base64') })).code, 'not_a_picture');
});

test('who has the box before them is asked to open an address or a file', async (t) => {
  const w = await world(t);
  const f = w.put('report.html');
  assert.equal((await w.api.does('show', 'url', 'https://a.example/x')).result.seen_by, 0);
  const l = await w.api.listen();
  t.after(() => l.close());
  l.send({ op: 'here', id: 'h', state: 'foreground', what: 'client', quiet: false });
  l.follow('events', { after: null, types: ['show.asked'] }, 'e');
  await l.until((h) => h.op === 'listening' && h.id === 'e');
  await until(async () => (await w.api.group('show')).watching === 1);
  const other = await w.api.listen();
  t.after(() => other.close());
  for (const [who, state] of [[other, 'foreground'], [l, 'background']]) { // a page seen through the box is not the box
    who.send({ op: 'here', id: 'p', state, what: 'preview', quiet: false });
    who.follow('events', { after: null, types: ['job.ended'] }, 'p2');
    await who.until((h) => h.op === 'listening' && h.id === 'p2');
  }
  assert.equal((await w.api.does('show', 'file', '~/report.html')).result.seen_by, 1);
  await l.until((h) => h.op === 'events' && h.events.some((e) => e.data.target === f && e.data.what === 'file'));
  for (const [what, target] of [['url', 'javascript:alert(1)'], ['url', 'file:///etc/passwd'], ['file', '~/none']]) await w.api.refuses('show', what, target);
});

test('what a client keeps is the same on every device, and nobody writes over what they did not read', async (t) => {
  const w = await world(t);
  assert.deepEqual(await w.api.group('clients/kept?client=studio'), { client: 'studio', revision: 0, value: null });
  await w.api.does('clients', 'keep', 'studio', { revision: 0, value: { order: ['a'] } });
  assert.equal((await w.api.refuses('clients', 'keep', 'studio', { revision: 0, value: {} })).code, 'changed_meanwhile');
  assert.deepEqual(await w.api.group('clients/kept?client=studio'), { client: 'studio', revision: 1, value: { order: ['a'] } });
  for (const [who, value] of [['../x', 1], ['studio', 'x'.repeat(300000)]]) await w.api.refuses('clients', 'keep', who, { revision: 1, value });
});

test('an action the core did, and fell before it said so, is asked again and answered as done', async (t) => {
  const dir = fs.realpathSync(tempDir(t));
  const L = lives(dir);
  const next = (where) => L.next(where, ({ crash }) => serve(t, dir, { env: { XDG_STATE_HOME: L.at() }, tabs: fakeTabs(), crash }));
  const kept = ask({ action: 'keep', target: 'studio', args: { revision: 0, value: { order: ['a'] } } });
  const fell = await next('begun');
  await assert.rejects(fell.api.post('/v1/clients/actions', kept));
  await fell.gone;
  const c = await next();
  await c.api.does('clients', 'keep', 'studio', kept.args); // what the first one left on disk
  assert.deepEqual((await c.api.post('/v1/clients/actions', kept)).result, { client: 'studio', revision: 1, value: { order: ['a'] } });
  assert.equal((await c.api.refuses('clients', 'keep', 'studio', kept.args)).code, 'changed_meanwhile', 'another request is another writer');
});

test('a trace keeps short plain values and says who wrote it', async (t) => {
  const w = await world(t);
  await w.api.does('traces', 'write', 'voice', { entries: [{ event: 'mic_error', error: 'NotAllowedError', words: 'what the person said', ms: 12 }] });
  const line = fs.readFileSync(w.core.traces.file('voice'), 'utf8');
  assert.match(line, new RegExp(`mic_error error=NotAllowedError ms=12 by=${AUTHOR.device || AUTHOR.client}\n$`));
  await w.api.refuses('traces', 'write', 'other', { entries: [{ event: 'x' }] });
  await w.api.refuses('traces', 'write', 'voice', { entries: [{ event: 'Not A Word' }] });
});

test('the picture of a tab of the browser is joined to Chromium, which is told nothing of who asks', async (t) => {
  let asked = '';
  const chromium = net.createServer((s) => {
    s.on('error', () => {}).on('data', (d) => {
      if (/^GET \/json/.test(d)) { s.end('HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\n[]'); return; } // the group asks for its tabs
      asked = d.toString();
      s.write('HTTP/1.1 101 Switching Protocols\r\n\r\n');
    });
  });
  await new Promise((ok) => { chromium.listen(0, '127.0.0.1', ok); });
  t.after(() => chromium.close());
  const { port } = chromium.address();
  const w = await world(t, { bodies: { 'swarmbox-browser': `echo '{"running":true,"port":${port},"mode":"shared"}'` } });
  const ws = await connect(w.sock, '/v1/browser/picture/ABCDEF12', { headers: { Origin: 'https://evil.example', Cookie: 'a=1', 'X-SwarmBox-Client': '1.2.3.4' } });
  t.after(() => ws.socket.destroy());
  assert.match(asked, /^GET \/devtools\/page\/ABCDEF12 HTTP\/1\.1\r\nHost: 127\.0\.0\.1:/);
  assert.match(asked, /\r\nUpgrade: websocket\r\n(.*\r\n)*\r\n$/i);
  assert.doesNotMatch(asked, /evil|cookie|1\.2\.3\.4/i);
  ws.socket.destroy();
  await new Promise((ok) => { chromium.close(ok); });
  await assert.rejects(connect(w.sock, '/v1/browser/picture/ABCDEF12'), /503/, 'Chromium went away');
  await assert.rejects(connect(w.sock, '/v1/browser/picture/..'), /404/);
});
