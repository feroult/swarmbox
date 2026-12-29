// When a telephone is told, and what it is told (container/gateway/notices.mjs): with a clock of the test, a person who is there or not, and a service of
// the telephones that keeps what it was given.
import http from 'node:http';
import { test } from 'node:test';
import { Devices } from '../../container/gateway/devices.mjs';
import { Notices } from '../../container/gateway/notices.mjs';
import { BOX, assert, keys, tempDir, until } from '../support/gateway/kit.mjs';

const S = 1000;
const MIN = 60 * S;
const T0 = Date.UTC(2026, 11, 29, 12);

async function world(t, { about = ['needs', 'ended', 'said'], language = 'en', ...times } = {}) {
  const w = { dir: tempDir(t, 'sbg-'), at: T0, here: false, sent: [], reply: null, lines: [], n: 0 };
  const server = http.createServer((req, res) => {
    let text = '';
    req.on('data', (d) => { text += d; }).on('end', () => {
      const { status = 200, body = { data: [{ status: 'ok', id: 'x' }] }, falls, held } = w.reply || {};
      if (falls) { req.socket.destroy(); return; }
      w.sent.push(...JSON.parse(text));
      Promise.resolve(held).then(() => { res.writeHead(status, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(body)); });
    });
  });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  t.after(() => { server.close(); server.closeAllConnections(); });
  const now = () => w.at;
  w.open = () => {
    w.devices = new Devices({ dir: w.dir, box: () => BOX, now });
    w.notices = new Notices({ dir: w.dir, devices: w.devices, box: () => BOX, here: async () => { if (w.here === null) throw new Error('away'); return w.here; }, url: `http://127.0.0.1:${server.address().port}/`, lookMs: 1e6, ...times, now, log: (l) => w.lines.push(l) });
    t.after(() => w.notices.close());
  };
  w.open();
  w.phone = async (more = {}) => {
    const { device } = await w.devices.pair({ public_key: (await keys()).publicKey, name: 'P', platform: 'ios' });
    const d = w.devices.get(device.id);
    w.devices.change(d.id, { notices: { service: 'expo', token: `T${w.devices.all.size}`, about, language, ...more } }, d);
    return d;
  };
  w.session = (state, more = {}) => ({ id: 'ses_a', state, listed: true, stuck_since: null, ...more });
  w.tell = (type, data, more = {}) => w.notices.events('box', [{ cursor: `a:${w.n += 1}`, type, at: new Date(w.at).toISOString(), session_id: 'ses_a', data, ...more }], `a:${w.n}`);
  w.bot = (type, data) => w.notices.events('bots', [{ cursor: `b:${w.n += 1}`, type, at: new Date(w.at).toISOString(), bot_id: 'sysop', data }], `b:${w.n}`);
  /** Time goes by, and it looks: the words that were sent then. */
  w.after = async (ms) => { w.at += ms; w.sent.length = 0; await w.notices.look(); return w.sent.map((m) => m.body); };
  await w.phone();
  return w;
}
const ask = { id: 'itm_1', kind: 'permission', title: 'rm -rf the secret plan' };

test('a question is told once it has waited with nobody there, once, and never what it asks', async (t) => {
  const w = await world(t);
  w.tell('session.waiting', { session: w.session('waiting', { title: 'secret plan' }), ask });
  assert.deepEqual(await w.after(5 * S), []);
  assert.deepEqual(await w.after(10 * S), ['The box needs you']);
  assert.deepEqual(w.sent, [{ to: 'T1', title: 'SwarmBox', body: 'The box needs you', sound: 'default', priority: 'high', data: { box_id: BOX.id, about: 'needs', session_id: 'ses_a' } }]);
  w.tell('session.changed', { session: w.session('waiting') });
  assert.deepEqual(await w.after(MIN), []);
  w.tell('session.waiting', { session: w.session('waiting'), ask: { ...ask, id: 'itm_2' } });
  assert.deepEqual(await w.after(MIN), ['The box needs you'], 'another question');
});

test('one answered before that is not told, and one a person leaves open is told when they have left', async (t) => {
  const w = await world(t);
  w.tell('session.waiting', { session: w.session('waiting'), ask });
  w.tell('session.answered', { session: w.session('working'), ask_id: ask.id, by: null });
  assert.deepEqual(await w.after(MIN), []);
  w.here = true;
  w.tell('session.waiting', { session: w.session('waiting'), ask });
  assert.deepEqual(await w.after(MIN), []);
  w.here = null;
  assert.deepEqual(await w.after(MIN), [], 'while nobody knows whether they are there');
  w.here = false;
  assert.deepEqual(await w.after(30 * MIN), ['The box needs you']);
});

test('an agent that stopped for want of a person is told: signed out, failed, stuck; one that nobody lists is not', async (t) => {
  const w = await world(t);
  for (const s of [w.session('login_needed'), w.session('failed'), w.session('working', { stuck_since: '2026-12-29T12:00:00Z' })]) {
    w.tell('session.changed', { session: s });
    assert.deepEqual(await w.after(MIN), ['The box needs you'], s.state);
    w.tell('session.changed', { session: w.session('idle') });
  }
  w.tell('session.waiting', { session: w.session('waiting', { listed: false }), ask });
  assert.deepEqual(await w.after(MIN), []);
});

test('long work that ended is news when nobody is there; short, stopped or begun again it is not', async (t) => {
  const w = await world(t);
  const run = (ms, outcome = 'done') => {
    w.tell('session.turn_started', { session: w.session('working'), message: null });
    w.at += ms;
    w.tell('session.turn_ended', { session: w.session('idle'), outcome });
  };
  run(MIN);
  assert.deepEqual(await w.after(MIN), []);
  run(3 * MIN);
  assert.deepEqual(await w.after(MIN), ['Work ended']);
  run(3 * MIN, 'stopped');
  assert.deepEqual(await w.after(MIN), []);
  run(3 * MIN);
  w.tell('session.turn_started', { session: w.session('working'), message: null });
  assert.deepEqual(await w.after(MIN), []);
  run(3 * MIN);
  w.here = true;
  assert.deepEqual(await w.after(MIN), []);
  w.here = false;
  assert.deepEqual(await w.after(MIN), [], 'who was there saw it');
});

test('a bot that asks or says something is told, with everything of one moment in one notice', async (t) => {
  const w = await world(t, { language: 'pt-BR' });
  w.bot('bot.said', { text: 'the build is red', level: 'warn' });
  assert.deepEqual(await w.after(MIN), ['Um bot tem algo para você']);
  assert.equal(w.sent[0].data.bot_id, 'sysop');
  w.bot('bot.waiting', { ask: { id: 'a1' } });
  w.bot('bot.waiting', { ask: { id: 'a2' } });
  w.bot('bot.waiting', { ask: { id: 'a3' } });
  w.bot('bot.answered', { ask_id: 'a3', outcome: 'allowed' });
  assert.deepEqual(await w.after(MIN), ['2 coisas precisam de você']);
  w.bot('bot.said', { text: 'x', level: 'info' });
  w.tell('session.waiting', { session: w.session('waiting'), ask });
  assert.deepEqual(await w.after(MIN), ['2 avisos']);
});

test('each device is told what it asked for, if it may see the box', async (t) => {
  const w = await world(t, { about: ['ended'] });
  const second = await w.phone({ about: ['needs'], language: 'fr' });
  w.tell('session.waiting', { session: w.session('waiting'), ask });
  assert.deepEqual([await w.after(MIN), w.sent[0].to], [['The box needs you'], 'T2']);
  w.devices.change(second.id, { permissions: ['talk'] }, null);
  w.bot('bot.waiting', { ask: { id: 'a1' } });
  assert.deepEqual(await w.after(MIN), []);
});

test('a service that does not answer is asked again, one that refuses is not, and a telephone that is gone is forgotten', async (t) => {
  const w = await world(t);
  w.reply = { status: 503, body: {} };
  w.bot('bot.waiting', { ask: { id: 'a1' } });
  await w.after(MIN);
  w.reply = null;
  assert.deepEqual(await w.after(MIN), ['The box needs you']);
  assert.deepEqual(await w.after(MIN), []);
  w.reply = { status: 400, body: { errors: [{ message: 'bad' }] } };
  w.bot('bot.waiting', { ask: { id: 'a2' } });
  await w.after(MIN);
  w.reply = { body: { data: [{ status: 'error', message: 'gone', details: { error: 'DeviceNotRegistered' } }] } };
  assert.deepEqual(await w.after(MIN), [], 'refused for good');
  w.bot('bot.waiting', { ask: { id: 'a3' } });
  await w.after(MIN);
  assert.deepEqual(w.devices.list()[0].notices, null);
  await assert.rejects(w.notices.test(w.devices.get(w.devices.list()[0].id)), { code: 'no_notices' });
});

test('what waits is told after the gateway starts again, and what was told is not told again', async (t) => {
  const w = await world(t);
  w.tell('session.waiting', { session: w.session('waiting'), ask });
  w.notices.close();
  w.open();
  assert.deepEqual(await w.after(MIN), ['The box needs you']);
  w.notices.close();
  w.open();
  assert.equal(w.notices.cursors.box, 'a:1');
  w.notices.session(w.session('waiting'));
  assert.deepEqual(await w.after(MIN), []);
  w.bot('bot.waiting', { ask: { id: 'a1' } });
  w.notices.only('bot ', new Set());
  assert.deepEqual(await w.after(MIN), [], 'answered while the gateway was away');
});

test('old news is none: work that ended while the box slept', async (t) => {
  const w = await world(t);
  const at = new Date(w.at - 2 * 60 * MIN).toISOString();
  w.notices.events('bots', [{ cursor: 'b:1', type: 'bot.said', at, bot_id: 'sysop', data: { text: 'x', level: 'info' } }], 'b:1');
  assert.deepEqual(await w.after(MIN), []);
});

test('work that stopped to ask is as long as from its beginning, also when the gateway started again meanwhile', async (t) => {
  const w = await world(t);
  w.tell('session.turn_started', { session: w.session('working'), message: null });
  w.at += MIN;
  w.tell('session.waiting', { session: w.session('waiting'), ask });
  w.tell('session.answered', { session: w.session('working'), ask_id: ask.id, by: null });
  w.notices.close();
  w.open();
  w.at += 2 * MIN;
  w.tell('session.turn_ended', { session: w.session('idle'), outcome: 'done' });
  assert.deepEqual(await w.after(MIN), ['Work ended']);
});

test('everything that waits is there after the gateway starts again, however close it came', async (t) => {
  const w = await world(t);
  w.bot('bot.waiting', { ask: { id: 'a1' } });
  w.bot('bot.waiting', { ask: { id: 'a2' } });
  w.notices.close();
  w.open();
  assert.deepEqual(await w.after(MIN), ['2 things need you']);
});

test('what a block says is there now takes nothing from another block', async (t) => {
  const w = await world(t);
  w.tell('session.waiting', { session: w.session('waiting'), ask });
  w.bot('bot.waiting', { ask: { id: 'a1' } });
  w.notices.only('bot ', new Set(['bot sysop a1']));
  w.notices.only('session ', new Set());
  assert.deepEqual([await w.after(MIN), w.sent[0].data.bot_id], [['The box needs you'], 'sysop']);
});

test('what could not be sent is sent later, to who still wants it', async (t) => {
  const w = await world(t);
  const [gone, off] = [await w.phone(), await w.phone()];
  for (const reply of [{ falls: true }, { status: 500, body: {} }, { status: 429, body: {} }]) {
    w.reply = reply;
    w.bot('bot.waiting', { ask: { id: `a${w.n}` } });
    await w.after(MIN);
    w.reply = null;
    if (reply.falls) { w.devices.revoke(gone.id, null); w.devices.change(off.id, { notices: null }, off); }
    assert.deepEqual([await w.after(MIN), w.sent.map((m) => m.to)], [['The box needs you'], ['T1']], JSON.stringify(reply));
  }
});

test('a notice that was refused says why, in the words of who refused it', async (t) => {
  const w = await world(t);
  w.reply = { body: { data: [{ status: 'error', message: 'the token is of another app' }] } };
  await assert.rejects(w.notices.test([...w.devices.all.values()][0]), { code: 'notice_failed', message: /the token is of another app/ });
});

test('it looks by itself, and tells what came together once', async (t) => {
  const w = await world(t, { graceMs: 0, lookMs: 1 });
  for (const id of ['a1', 'a2', 'a3']) w.bot('bot.waiting', { ask: { id } });
  await until(() => !w.notices.waiting.size, 'the notice');
  assert.deepEqual(w.sent.map((m) => m.body), ['3 things need you']);
});

test('while the service is slow, what is on its way is not sent again, and what came later does not wait for it', async (t) => {
  const w = await world(t);
  let go;
  w.reply = { held: new Promise((ok) => { go = ok; }) };
  w.bot('bot.waiting', { ask: { id: 'a1' } });
  w.at += MIN;
  const first = w.notices.look();
  await until(() => w.sent.length === 1, 'the first to be on its way');
  w.reply = null;
  w.bot('bot.waiting', { ask: { id: 'a2' } });
  assert.deepEqual(await w.after(MIN), ['The box needs you']);
  w.bot('bot.answered', { ask_id: 'a1' });
  go();
  await first;
  w.bot('bot.waiting', { ask: { id: 'a1' } });
  assert.deepEqual(await w.after(MIN), ['The box needs you'], 'answered on the way, and asked again');
});
