// swarmbox-gateway as one process (container/gateway/main.mjs) between a core and bots written here: what it follows of them, what it asks again after events
// were missed, and what of its settings a person sees. With a real core it is in test_gateway_service.py.
import { spawn } from 'node:child_process';
import http from 'node:http';
import { describe, test } from 'node:test';
import { block } from '../support/fake_block.mjs';
import { BOX, GATEWAY, assert, fs, path, send, tempDir, until } from '../support/gateway/kit.mjs';

const AT = '2026-12-29T12:00:00.000Z';
const HTML = { accept: 'text/html,*/*' };
const session = (state) => ({ id: 'ses_0123456789', state, listed: true, stuck_since: null });

/** `kept`: the files of the gateway from before. */
async function world(t, { env = {}, kept = {}, core = {} } = {}) {
  const dir = tempDir(t, 'sbg-');
  const [run, state] = [path.join(dir, 'run'), path.join(dir, 'state')];
  fs.mkdirSync(path.join(state, 'gateway'), { recursive: true });
  for (const [name, o] of Object.entries(kept)) fs.writeFileSync(path.join(state, 'gateway', name), JSON.stringify(o));
  const w = { sent: [], routes: { ports: [], domains: [], hosts: [], flat: [] } };
  const phones = http.createServer((req, res) => { let text = ''; req.on('data', (d) => { text += d; }).on('end', () => { w.sent.push(...JSON.parse(text).map((m) => m.data)); res.end('{"data":[{"status":"ok"}]}'); }); });
  await new Promise((ok) => { phones.listen(0, '127.0.0.1', ok); });
  t.after(() => { phones.close(); phones.closeAllConnections(); });
  w.core = await block(t, path.join(run, 'core', 'box.sock'), { '/v1': { box: BOX }, '/v1/power': { state: { here: false } }, '/v1/previews/routes': { state: w.routes }, '/v1/sessions': { sessions: [], next: null }, ...core });
  w.bots = await block(t, path.join(run, 'bots', 'bots.sock'), { '/v1': { bots: [{ id: 'sysop' }] }, '/v1/bots/sysop': { threads: [{ asks: [] }] } });
  const pages = path.join(dir, 'pages');
  fs.mkdirSync(pages);
  fs.writeFileSync(path.join(pages, 'index.html'), 'the Studio');
  for (let out = ''; !out.includes('the door is');) { // somebody else may take a free port before it does: then another one
    const free = http.createServer();
    await new Promise((ok) => { free.listen(0, '127.0.0.1', ok); });
    w.port = free.address().port;
    await new Promise((ok) => { free.close(ok); });
    const p = spawn(process.execPath, [path.join(GATEWAY, 'main.mjs')], { stdio: ['ignore', 'pipe', 'inherit'], env: { PATH: process.env.PATH, HOME: dir, SB_RUN_DIR: run, SB_STATE_DIR: state, SWARMBOX_TEST_WEB_PORT: String(w.port), SWARMBOX_TEST_WEB_IFACE: '127.0.0.1', SWARMBOX_TEST_STUDIO: pages,
      SWARMBOX_TEST_NOTICES_URL: `http://127.0.0.1:${phones.address().port}/`, SWARMBOX_TEST_NOTICES_MS: '1', ...env } });
    t.after(() => p.kill('SIGKILL'));
    p.stdout.on('data', (d) => { out += d; });
    await until(() => /the door is|cannot listen/.test(out) || p.exitCode !== null, 'the door');
    assert.match(out, /the door is|cannot listen/);
  }
  w.get = (host, headers = {}, url = '/') => send(w.port, 'GET', url, { host, headers });
  return w;
}
const phone = { id: 'dev_0123456789', name: 'P', platform: 'ios', public_key: 'k', permissions: ['see'], paired_at: 1, seen_at: null, notices: { token: 'T', about: ['needs', 'ended', 'said'], language: 'en' } };

describe('the gateway as a process', { concurrency: 6 }, () => {
test('it goes on after the last event it dealt with, and looks at what is there when it never heard one or lost its place', async (t) => {
  const w = await world(t, { kept: { 'devices.json': { devices: [phone] }, 'notices.json': { cursors: { box: 'a:7' } } } });
  const [first] = [await w.core.listens(1), await w.bots.listens(1)];
  assert.deepEqual([first.after, first.types.includes('group.changed'), first.types.includes('session.waiting')], ['a:7', true, true]);
  assert.deepEqual([w.bots.heard[0].after, w.bots.heard[0].types.includes('bot.waiting'), w.bots.heard[0].types.includes('session.waiting')], [null, true, false]);
  await until(() => w.bots.asked.includes('/v1/bots/sysop'), 'what waits in the bots');
  assert.equal(w.core.asked.includes('/v1/sessions'), false, 'the box tells what was missed');

  w.bots.tell({ op: 'listening', cursor: 'b:3' });
  w.bots.tell({ op: 'events', cursor: 'b:4', events: [{ cursor: 'b:4', type: 'bot.waiting', at: AT, bot_id: 'sysop', data: { ask: { id: 'a1' } } }] });
  await until(() => w.sent.length === 1, 'the notice');
  assert.equal(w.sent[0].bot_id, 'sysop');
  w.core.tell({ op: 'listening', cursor: 'a:9' });
  w.bots.cut();
  w.core.cut();
  assert.deepEqual([(await w.bots.listens(2)).after, (await w.core.listens(2)).after], ['b:4', 'a:9'], 'also a place it was given and heard nothing after');

  w.core.gives['/v1/sessions'] = { sessions: [], next: 'p 2' };
  w.core.gives['/v1/sessions?page=p%202'] = { sessions: [session('waiting')], next: null };
  w.core.tell({ op: 'reset' });
  assert.equal((await w.core.listens(3)).after, null);
  await until(() => w.sent.length === 2, 'what waits in the box');
  assert.equal(w.sent[1].session_id, 'ses_0123456789');
});

test('a preview that is shared no more is refused as soon as the core says so; one that is opened says that a person is there', async (t) => {
  const app = http.createServer((req, res) => res.end('the app'));
  await new Promise((ok) => { app.listen(0, '127.0.0.1', ok); });
  t.after(() => { app.close(); app.closeAllConnections(); });
  const { port } = app.address();
  const w = await world(t, { core: { '/v1/previews/routes': { state: { ports: [{ port, name: null }], domains: [], hosts: [], flat: [] } } } });
  const open = () => w.get(`${port}.localhost`, HTML);
  assert.deepEqual([(await open()).body, (await w.get('localhost', HTML)).body], ['the app', 'the Studio']);
  await open();
  await until(() => w.core.heard.some((m) => m.op === 'here'), 'the word to the core');
  assert.deepEqual(w.core.heard.filter((m) => m.op === 'here'), [{ op: 'here', id: 'preview', what: 'preview', state: 'foreground', quiet: false }], 'once for a while');
  w.core.gives['/v1/previews/routes'] = { state: w.routes };
  w.core.tell({ op: 'events', cursor: 'a:1', events: [{ cursor: 'a:1', type: 'group.changed', at: AT, session_id: null, data: { group: 'previews' } }] });
  await until(async () => (await open()).status === 404, 'the end of the preview');
});

test('a box that was given another name says it', async (t) => {
  const w = await world(t, { kept: { 'box.json': { id: BOX.id, name: 'before' } } });
  await until(async () => (await w.get('localhost', {}, '/gateway/v1')).body.box.name === BOX.name, 'the new name');
});

test('the port of the box is no preview by the number its host gives it either, and the Studio can be off', async (t) => {
  const w = await world(t, { env: { SWARMBOX_WEB_PORT: '9000', SWARMBOX_WEB: '0' } });
  assert.deepEqual([(await w.get('9000.localhost')).status, (await w.get('7681.localhost')).status, (await w.get(`${w.port}.localhost`)).status], [403, 403, 403]);
  assert.match((await w.get('localhost', HTML)).body, /Studio is off/);
});
});
