// The socket of a terminal (box-v1, sessions/ID/terminal) from end to end: a client, the core, and `hc connect` in its frames (tests/support/core/hc.mjs).
import { describe, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { connect } from '../../container/api/ws.mjs';
import { assert, agentsIn, fakeTabs, fs, opening, path, serve, tempDir, until, valid } from '../support/core/kit.mjs';
import { Wire } from '../../container/core/terminals/wire.mjs';

const HC = fileURLToPath(new URL('../support/core/hc.mjs', import.meta.url));

async function world(t, { fake = {}, ...more } = {}) {
  const dir = fs.realpathSync(tempDir(t));
  const file = path.join(dir, 'hc.json');
  fs.writeFileSync(file, JSON.stringify({ terminals: { t1: { cols: 100, rows: 30, screen: 'hello$ ' }, t2: { cols: 100, rows: 30 } }, ...fake }));
  const env = { ...process.env, HC_FAKE: file, SWARMBOX_TEST_HC_BIN: HC };
  const tabs = fakeTabs();
  const s = await serve(t, dir, { tabs, env: { HC_FAKE: file, SWARMBOX_TEST_HC_BIN: HC, SWARMBOX_AGENTS_CMD: agentsIn(dir) }, ...more });
  const w = { ...s, dir, env, tabs, log: () => { try { return fs.readFileSync(`${file}.log`, 'utf8').trim().split('\n').map((l) => JSON.parse(l)); } catch (_) { return []; } } };
  w.open = async (o = {}) => (await s.api.post('/v1/sessions', opening({ view: 'terminal', agent: null, ...o }))).session;
  w.show = async (id, query = 'cols=90&rows=20&client=me') => {
    const ws = await connect(s.sock, `/v1/sessions/${id}/terminal?${query}`, { bytes: true });
    Object.assign(ws, { told: [], drawn: '', over: false });
    ws.on('message', (m) => { if (typeof m === 'string') ws.told.push(valid('terminal-told', JSON.parse(m))); else ws.drawn += m; });
    ws.on('close', () => { ws.over = true; });
    t.after(() => ws.socket.destroy());
    return ws;
  };
  w.shows = async (...a) => { const ws = await w.show(...a); await until(() => ws.told.some((m) => m.type === 'hydrated')); return ws; };
  return w;
}

describe('the socket of a terminal', { concurrency: 6 }, () => {
test('a client sees the terminal, types in it and gives it its size; the person is there for every client', async (t) => {
  const w = await world(t);
  const [a, b] = [await w.open(), await w.open()];
  const ws = await w.shows(a.id);
  assert.equal(ws.drawn, 'hello$ ');
  assert.deepEqual([ws.told[0].cols, ws.told[0].rows, ws.told[0].owner, ws.told[0].tui], [90, 20, true, false]);
  ws.send(Buffer.from('é\x00\xff', 'latin1'));
  ws.send(Buffer.from('done'));
  await until(() => ws.drawn.endsWith('done'));
  ws.send(JSON.stringify({ type: 'resize', cols: 70, rows: 25, seq: 3 }));
  await until(() => ws.told.some((m) => m.type === 'resized' && m.seq === 3 && m.cols === 70));
  assert.ok(w.log().some((x) => x.resize && x.resize[0] === 70));
  assert.deepEqual(await w.api.group('screens').then((s) => s.front), { tab: 't1', by: 'me' });
  await w.shows(b.id, 'cols=90&rows=20&client=other');
  await until(() => w.tabs.front === 't2');
  assert.deepEqual(await w.api.group('screens').then((s) => s.front), { tab: 't2', by: 'other' });
  assert.equal(w.log().filter((x) => x.method === 'hello').length, 1, 'one link for all');
});

test('a message the person typed is kept with the session', async (t) => {
  const w = await world(t);
  const s = await w.open({ agent: 'demo' });
  const ws = await w.shows(s.id);
  ws.send(JSON.stringify({ type: 'asked', text: 'fix the till' }));
  await until(() => w.core.screens.asked.list(s.id).length);
  assert.deepEqual(w.core.screens.asked.list(s.id).map((m) => [m.text, m.by]), [['fix the till', 'person']]);
});

test('the end of a terminal is said, a link that is lost is not, and the next client has another link', async (t) => {
  const w = await world(t);
  const s = await w.open();
  const [a, b] = [await w.shows(s.id), await w.shows(s.id, 'mode=background&client=b')];
  a.send(Buffer.from('!end'));
  await until(() => a.over);
  assert.deepEqual(a.told.at(-1), { type: 'closed', reason: 'ended' });
  b.send(Buffer.from('!die'));
  await until(() => b.over);
  assert.ok(!b.told.some((m) => m.type === 'closed'));
  await w.shows(s.id, 'mode=again&client=b');
  assert.equal(w.log().filter((x) => x.method === 'hello').length, 2);
});

test('a session that is not there, a chat and another address', async (t) => {
  const w = await world(t);
  const none = await w.show('ses_none');
  await until(() => none.over);
  assert.deepEqual(none.told, [{ type: 'closed', reason: 'ended' }]);
  await assert.rejects(w.show('x', 'mode=mine'), /400/);
  await assert.rejects(connect(w.sock, '/v1/sessions/x/other'), /404/);
  await assert.rejects(connect(w.sock, '/v1/nothing'), /404/);
});

test('what is read is credited, and not while the client is slow', async (t) => {
  const w = await world(t);
  const wire = new Wire({ env: w.env });
  t.after(() => wire.stop());
  let got = 0;
  const s = await wire.attach('t1', { cols: 100, rows: 30 }, 0, { onData: (b) => { got += b.length; }, onClose() {} });
  const credit = () => w.log().reduce((n, x) => n + (x.credit || 0), 0);
  await until(() => credit() === 7);
  s.pause();
  s.write(Buffer.from('!big 300000'));
  await until(() => got === 300007);
  assert.equal(credit(), 7);
  s.resume();
  await until(() => credit() === 300007);
  assert.deepEqual(wire.sizeOf('t1'), { cols: 100, rows: 30 });
});

test('a program that never answers, or is not there, is given up', async (t) => {
  const w = await world(t, { fake: { mute: true } });
  const mute = new Wire({ env: w.env, helloMs: 50 });
  await assert.rejects(mute.connect(), (err) => err.away && /did not answer/.test(err.message));
  assert.equal(mute.link, null);
  await assert.rejects(new Wire({ env: w.env, bin: path.join(w.dir, 'none') }).connect(), (err) => err.away);
});
});
