// What a client is shown of a terminal and when (container/core/terminals/picture.mjs), and the frames of `hc connect` (wire.mjs), by a clock of their own.
import { test } from 'node:test';
import { Picture } from '../../container/core/terminals/picture.mjs';
import { Modes, Pictures, WHOLE, PLAIN, typed } from '../../container/core/terminals/output.mjs';
import { Wire } from '../../container/core/terminals/wire.mjs';
import { assert } from '../support/core/kit.mjs';

const OPEN = '\x1b[?2026h';
const SHUT = '\x1b[?2026l';
const CLEAR = '\x1b[2J';

function picture(t, { whole = false } = {}) {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'], now: 1e6 });
  const p = { whole, shown: '', told: [], tick: (ms) => t.mock.timers.tick(ms) };
  p.p = new Picture({ show: (b) => { p.shown += b; }, tell: (m) => p.told.push(m), size: () => ({ cols: 90, rows: 20, owner: true }), whole: () => p.whole, timings: () => WHOLE, now: () => Date.now() });
  p.push = (s) => p.p.push(Buffer.from(s));
  p.types = () => p.told.map((m) => m.type);
  /** The ms until something is told. */
  p.wait = (most = 6000) => { const n = p.told.length; for (let i = 1; i <= most; i++) { p.tick(1); if (p.told.length > n) return i; } return null; };
  p.live = () => { p.p.begins({ resizes: false }); p.wait(); p.told.length = 0; p.shown = ''; };
  return p;
}

test('a plain terminal: its history in one piece, soon after the last of it, and at the latest at the cap', (t) => {
  const p = picture(t);
  p.p.begins({ resizes: true });
  p.p.begins({ resizes: true });
  assert.equal(p.wait(), PLAIN.hydrate_initial_ms, 'an empty one');
  assert.deepEqual(p.told, [{ type: 'hydrated', cols: 90, rows: 20, owner: true, tui: false, fallback_ms: PLAIN.resize_client_fallback_ms }], 'and it is not drawn again');
  const q = picture(t.mock.timers.reset() || t);
  q.p.begins({ resizes: false });
  q.push('one ');
  q.tick(70);
  q.push('two');
  assert.equal(q.shown, '');
  assert.equal(q.wait(), PLAIN.hydrate_flush_ms);
  assert.equal(q.shown, 'one two');
  q.push('!');
  assert.equal(q.shown, 'one two!');
  t.mock.timers.reset();
  const r = picture(t);
  r.p.begins({ resizes: false });
  let ms = 0;
  while (!r.told.length && ms < 5000) { r.push('.'); r.tick(10); ms += 10; }
  assert.equal(ms, PLAIN.hydrate_cap_ms);
});

test('a program that draws the whole screen: the redraw that follows a pause is waited for, a spinner is not one', (t) => {
  const begin = () => { t.mock.timers.reset(); const p = picture(t, { whole: true }); p.p.begins({ resizes: false }); p.push('history'); return p; };
  let p = begin();
  assert.equal(p.wait(), WHOLE.hydrate_flush_ms);
  p = begin();
  p.tick(WHOLE.hydrate_gap_ms);
  p.push('x'.repeat(WHOLE.hydrate_min_bytes));
  assert.equal(p.wait(), 160);
  p = begin();
  p.tick(WHOLE.hydrate_gap_ms - 1);
  p.push('x'.repeat(WHOLE.hydrate_min_bytes));
  assert.equal(p.wait(), WHOLE.hydrate_flush_ms, 'no pause: it is still the history');
  p = begin();
  p.tick(WHOLE.hydrate_gap_ms);
  p.push('x'.repeat(WHOLE.hydrate_min_bytes - 1));
  assert.equal(p.wait(), WHOLE.hydrate_flush_ms, 'a spinner');
  const late = (first, gap) => { p = begin(); for (let i = 0; i < first; i += 20) { p.tick(20); p.push('.'); } p.tick(gap); p.push('x'.repeat(WHOLE.hydrate_min_bytes)); return p.wait(); };
  assert.deepEqual([late(120, 40), late(120, 39), late(100, 40)], [160, WHOLE.hydrate_flush_ms, WHOLE.hydrate_flush_ms], 'later, a short pause is enough');
  t.mock.timers.reset();
  p = picture(t, { whole: true });
  p.p.begins({ resizes: true });
  p.push('history');
  p.wait();
  assert.deepEqual([p.types(), p.p.state], [['hydrated', 'resizing'], 'masked'], 'it draws again: hidden until then');
});

test('after a change of size nothing is shown until the program has drawn: how long is by what came', (t) => {
  const p = picture(t, { whole: true });
  assert.equal(p.p.mask(), false, 'it is still coming');
  p.live();
  const after = (...parts) => { p.p.mask({ seq: 7 }); p.shown = ''; for (const s of parts) p.push(s); const held = p.shown; const ms = p.wait(); return [held, ms, p.told.at(-1).seq]; };
  assert.deepEqual(after(), ['', WHOLE.resize_quiet_ms, 7]);
  assert.deepEqual(after('x'.repeat(511)), ['', WHOLE.settle_ms, 7]);
  assert.deepEqual(after('x'.repeat(511), 'x'), ['', 320, 7]);
  assert.deepEqual(after(`${OPEN}half`), ['', 420, 7]);
  assert.deepEqual(after(`${OPEN}all${SHUT}`), ['', WHOLE.settle_ms, 7]);
  p.p.mask();
  assert.equal(p.p.seq, 8, 'one without a number has the next');
  assert.deepEqual(p.p.program(), { tui: true, fallback_ms: WHOLE.resize_client_fallback_ms });
  p.whole = false;
  assert.equal(p.p.program().tui, true, 'it left the screen while it was hidden');
  p.wait();
  assert.deepEqual(p.p.program(), { tui: false, fallback_ms: PLAIN.resize_client_fallback_ms });
  assert.deepEqual(after('x'), ['', PLAIN.settle_ms, 7]);
});

test('one late redraw is hidden too, once, and only of a program that cleared the screen soon after', (t) => {
  const p = picture(t, { whole: true });
  p.live();
  p.push(CLEAR);
  assert.equal(p.p.state, 'live', 'its size did not change');
  const redraw = (ms, bytes = CLEAR) => { p.p.mask(); const from = Date.now(); p.wait(); p.tick(ms - (Date.now() - from)); p.told.length = 0; p.push(bytes); const s = p.p.state; p.wait(); return s; };
  assert.deepEqual([redraw(WHOLE.late_redraw_ms), redraw(WHOLE.late_redraw_ms + 1), redraw(2000, 'text')], ['masked', 'live', 'live']);
  redraw(1500);
  assert.deepEqual(p.types(), ['resizing', 'resized']);
  p.push(CLEAR);
  assert.equal(p.p.state, 'live', 'a program that clears often does not hide for ever');
  p.whole = false;
  assert.equal(redraw(200), 'live');
});

test('the end of a stream shows all of it; a client that left is told nothing', (t) => {
  const p = picture(t, { whole: true });
  p.p.begins({ resizes: true });
  p.push('a');
  p.p.ends();
  assert.deepEqual([p.shown, p.types()], ['a', ['hydrated']]);
  p.push(`${OPEN}b`);
  p.p.ends();
  assert.equal(p.shown, `a${OPEN}b`);
  p.p.mask();
  p.push('c');
  p.p.stop();
  assert.deepEqual([p.wait(), p.shown], [null, `a${OPEN}b`]);
});

test('a picture held at its limit goes, and a mark that never ends is not kept', () => {
  const got = [];
  const p = new Pictures((b) => got.push(String(b)), { bytes: 10 });
  p.push(Buffer.from(`${OPEN}1`));
  assert.deepEqual(got, []);
  p.push(Buffer.from('2'));
  assert.deepEqual(got, [`${OPEN}12`]);
  const m = new Modes();
  m.push(Buffer.from(`\x1b[?${'1;'.repeat(20)}`));
  assert.equal(m.rest, '');
  m.push(Buffer.from('text \x1b[?1049'));
  assert.equal(m.rest, '\x1b[?1049');
  m.push(Buffer.from(`${'x'.repeat(9)}\x1b[1mword`));
  assert.equal(m.rest, '');
  assert.deepEqual(['\x1b[<0;1;2M', '\x1b[I', '\x1b[3;4R', 'a', '\x1b[A'].map((s) => typed(Buffer.from(s))), [false, false, false, true, true]);
});

// ---- the frames

const frame = (channel, kind, data) => { const h = Buffer.alloc(9); h.writeUInt32LE(channel, 0); h[4] = kind; h.writeUInt32LE(data.length, 5); return Buffer.concat([h, Buffer.from(data)]); };
function wire() {
  const w = { sent: [], got: [], sized: [], gone: [], lost: [], w: new Wire() };
  const stdin = { writable: true, write: (b) => w.sent.push(b) };
  w.link = { p: { stdin, kill() {} }, framed: true, next: 1, asked: new Map(), streams: new Map(), sizes: new Map(), chunks: [], length: 0, over: false, no: (err) => w.lost.push(err.message) };
  Object.assign(w.w, { sized: (tab, s) => w.sized.push([tab, s.cols, s.rows]), gone: (tab) => w.gone.push(tab) });
  w.link.streams.set(5, { paused: false, owed: 0, onData: (b) => w.got.push(String(b)), onClose: (o) => w.got.push(o) });
  w.read = (b) => w.w.read(w.link, b);
  w.event = (params) => w.read(frame(0, 0, JSON.stringify({ method: 'event', params })));
  return w;
}

test('frames are read however they are cut, and what is of no stream is passed over', () => {
  const all = Buffer.concat([frame(5, 0, 'one'), frame(9, 0, 'nobody'), frame(5, 0, ''), frame(5, 0, 'two'), frame(5, 2, ''), frame(5, 0, 'late')]);
  for (const size of [1, 8, 9, 10, all.length]) {
    const w = wire();
    for (let i = 0; i < all.length; i += size) w.read(all.subarray(i, i + size));
    assert.deepEqual(w.got, ['one', '', 'two', { lost: false }], `${size} at a time`);
    assert.deepEqual([w.link.length, w.sent.map((b) => [b.readUInt32LE(0), b[4], b.readUInt32LE(9)])], [0, [[5, 1, 3], [5, 1, 3]]], 'credit for what was read, and none for nothing');
  }
});

test('before the frames it speaks lines; a program that is not hc is let go', () => {
  const w = wire();
  w.link.framed = false;
  let said = null;
  w.link.asked.set(1, { ok: (r) => { said = r; }, no: () => {} });
  w.read(Buffer.from('a banner\n[]\nnull\n{"id":1,"res'));
  w.read(Buffer.concat([Buffer.from('ult":7}\n'), frame(5, 0, 'x')]));
  assert.deepEqual([said, w.got], [7, ['x']]);
  const other = wire();
  other.link.framed = false;
  other.read(Buffer.alloc(1 << 20, 120));
  assert.deepEqual(other.lost, []);
  other.read(Buffer.from('x'));
  assert.deepEqual([other.lost, other.link.over], [['it does not speak as hc does'], true]);
});

test('a refusal says its kind; the sizes and the ends of the terminals are told as they happen', async () => {
  const w = wire();
  const no = async (error) => { const p = w.w.ask(w.link, 'x', {}); w.read(frame(0, 0, JSON.stringify({ id: w.link.next - 1, error }))); try { return await p; } catch (err) { return [err.message, err.kind]; } };
  assert.deepEqual([await no({ message: 'gone', data: { kind: 'not_found' } }), await no({})], [['gone', 'not_found'], ['refused', undefined]]);
  for (const [i, type] of ['size', 'created', 'restarted', 'other'].entries()) w.event({ type, terminal: `t${i}`, data: { cols: 100, rows: 40 } });
  w.event({ type: 'size', data: { cols: 1, rows: 1 } });
  w.event({ type: 'size', terminal: 't9' });
  w.event({ type: 'size', terminal: 't9', data: { cols: 0, rows: 40 } });
  w.event({ type: 'size', terminal: 't9', data: { cols: 100, rows: 0 } });
  w.event({ type: 'size', terminal: 't1', data: { cols: 1, rows: 1 } });
  assert.deepEqual(w.sized, [['t0', 100, 40], ['t1', 100, 40], ['t2', 100, 40], ['t1', 20, 6]]);
  w.event({ type: 'removed', terminal: 't0' });
  assert.deepEqual([w.gone, [...w.link.sizes.keys()]], [['t0'], ['t1', 't2']]);
  w.sent.length = 0;
  w.event({ type: 'missed' });
  const asked = JSON.parse(w.sent[0].subarray(9));
  assert.deepEqual([asked.method, asked.params], ['terminal.list', { all: false }], 'some were not told: all are asked for');
  w.read(frame(0, 0, JSON.stringify({ id: asked.id, result: { terminals: [{ address: 't7', cols: 80, rows: 24 }] } })));
  await null;
  assert.deepEqual(w.link.sizes.get('t7'), { cols: 80, rows: 24 });
});

test('a link that is over is written to no more, and its streams are told once', () => {
  const w = wire();
  w.w.link = w.link;
  w.w.lost(w.link, 'gone');
  w.w.lost(w.link, 'again');
  assert.deepEqual([w.got, w.lost, w.w.link], [[{ lost: true }], ['gone'], null]);
  w.w.credit(w.link, 5, 9);
  assert.deepEqual(w.sent, []);
});
