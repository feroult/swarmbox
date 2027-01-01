// What the box says, turned into what a screen shows: no telephone and no box here.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';
import { changed, textOf, threadName, written } from '../src/box/bots.ts';
import { folded, rowsOf, withOlder } from '../src/box/conversation.ts';
import { blocks, plain, spans } from '../src/box/markdown.ts';
import { grouped, needing, withSession } from '../src/box/sessions.ts';
import { joined, resampled, wav } from '../src/box/wav.ts';

const text = (id, words) => ({ id, type: 'text', text: words, parent: null, live: false });
const call = (id, status = 'done', parent = null) => ({ id, type: 'tool', kind: 'read', title: id, status, parent });
const talk = (items, more = {}) => ({ cursor: 'j:4', items, asks: [], queue: [], live: { turn: null }, older: 2, ...more });

test('changes are folded once each and in order; a hole asks for the whole', () => {
  const c = talk([text('a', 'He')]);
  const now = folded(c, [{ n: 4, op: 'append', item_id: 'a', field: 'text', text: 'again' }, { n: 5, op: 'append', item_id: 'a', field: 'text', text: 'llo' }, { n: 6, op: 'ask', ask: { id: 'q' } }, { n: 7, op: 'of-tomorrow' }]);
  assert.deepEqual([now.items[0].text, now.asks.length, now.cursor], ['Hello', 1, 'j:7']);
  assert.equal(c.items[0].text, 'He', 'what a screen holds is not changed under it');
  assert.equal(folded(c, [{ n: 6, op: 'cleared' }]), null);
  assert.deepEqual(folded(now, [{ n: 8, op: 'ask_gone', ask_id: 'q' }, { n: 9, op: 'cleared' }]).items, []);
});

test('an older page goes before what is here, and what is in both is there once', () => {
  const c = withOlder(talk([text('b'), text('c')]), talk([text('a'), text('b')], { older: 0 }));
  assert.deepEqual([c.items.map((i) => i.id), c.older], [['a', 'b', 'c'], 0]);
});

test('what was done between two sayings is one row, live while any of it is, with what a helper did inside', () => {
  const rows = rowsOf([text('a'), call('1'), call('2', 'running'), call('3', 'done', '2'), text('b'), call('4'), { id: 'x', type: 'of-tomorrow' }]);
  assert.deepEqual(rows.map((r) => [r.type, r.items?.length, r.live]), [['text', undefined, undefined], ['work', 3, true], ['text', undefined, undefined], ['work', 1, false], ['other', undefined, undefined]]);
});

test('the agents are in the order in which they need somebody; an old word about one changes nothing', () => {
  const s = (id, state, more = {}) => ({ id, revision: 5, state, title: id, listed: true, agent: 'claude', stuck_since: null, folder: { root: 'home', path: 'lab' }, worktree: null, changed_at: '2026-01-01T00:00:00Z', ...more });
  let all = new Map();
  for (const one of [s('rest', 'idle'), s('busy', 'working'), s('stuck', 'working', { stuck_since: 'x' }), s('asks', 'waiting', { changed_at: '2026-01-02T00:00:00Z' }), s('hidden', 'waiting', { listed: false }), s('done', 'parked', { parked_for: 'settled' }), s('cut', 'parked', { parked_for: 'interrupted' })]) all = withSession(all, one);
  assert.deepEqual(grouped(all).map((g) => [g.group, g.sessions.map((x) => x.id)]), [['needs', ['asks', 'stuck']], ['working', ['busy']], ['rest', ['rest']], ['interrupted', ['cut']], ['settled', ['done']]]);
  assert.equal(needing(all), 2);
  assert.equal(withSession(all, s('asks', 'idle', { revision: 4 })), all);
  assert.equal(withSession(all, s('asks', 'closed', { revision: 6 })).has('asks'), false);
  assert.deepEqual(grouped(all, 'LAB bus').flatMap((g) => g.sessions.map((x) => x.id)), ['busy']);
});

test('a bot: its parts change one by one, and what it writes is there before its turn has it', () => {
  const v = { cursor: '1', bot: { id: 'b' }, threads: [{ id: 't' }], turns: [], blocks: { memory: [] } };
  const now = changed(v, [{ cursor: '2', part: 'turn', id: 'x', value: { id: 'x', state: 'running' } }, { cursor: '3', part: 'thread', id: 't', value: null }, { cursor: '4', part: 'memory', id: null, value: [1] }]);
  assert.deepEqual([now.turns.length, now.threads.length, now.blocks.memory, now.cursor], [1, 0, [1], '4']);
  let w = written(null, { turn_id: 'x', whole: false, events: [{ type: 'text.delta', data: { block: '1', text: 'He' } }, { type: 'text.delta', data: { block: '1', text: 'llo' } }] });
  w = written(w, { turn_id: 'x', whole: false, events: [{ type: 'text', data: { block: '2', text: 'You' } }] });
  assert.equal(textOf(w), 'Hello\n\nYou');
  assert.equal(textOf(written(w, { turn_id: 'y', whole: false, events: [] })), '', 'another turn begins empty');
  assert.deepEqual([threadName({ id: 'default', name: 'default' }, { name: 'Ann' }), threadName({ id: 't2', name: 'Bills' }, { name: 'Ann' })], ['Ann', 'Bills']);
});

test('Markdown: what agents write most, and what is still being written', () => {
  assert.deepEqual(blocks('# T\n\ntext **b** and `c*d`\n\n- [x] one\n  - two\n1. three\n\n> q\n\n---').map((b) => b.type), ['heading', 'text', 'item', 'item', 'item', 'quote', 'rule']);
  assert.deepEqual(blocks('```js\na\n\nb').at(0), { type: 'code', language: 'js', text: 'a\n\nb' }, 'a fence that is not closed yet');
  assert.deepEqual(blocks('| a | b |\n|---|:-:|\n| 1 | `x\\|y` |').at(0).rows[0].length, 2);
  assert.deepEqual(spans('see [it](https://x.y/a_b) or https://x.y/c_(d). snake_case_name'), [{ text: 'see ' }, { text: 'it', href: 'https://x.y/a_b' }, { text: ' or ' }, { text: 'https://x.y/c_(d)', href: 'https://x.y/c_(d)' }, { text: '. snake_case_name' }]);
  assert.equal(spans('\\*no\\*').map((s) => (s.italic ? '!' : '') + s.text).join(''), '*no*');
  assert.deepEqual(spans('**not closed'), [{ text: '**not closed' }]);
  assert.equal(plain('## Done\n- made [a.txt](file:///a.txt) with `ok` in **it**, snake_case'), 'Done made a.txt with ok in it, snake_case');
});

test('what the microphone gives goes as 16 kHz WAV whatever its own rate', () => {
  const rate = 48000;
  const tone = Float32Array.from({ length: rate }, (_, i) => Math.sin((2 * Math.PI * 440 * i) / rate));
  const out = wav(resampled(joined([tone.subarray(0, 1000), tone.subarray(1000)]), rate));
  const v = new DataView(out.buffer);
  assert.deepEqual([v.getUint32(24, true), v.getUint16(22, true), v.getUint32(40, true), out.length], [16000, 1, 32000, 32044]);
  let crossings = 0;
  for (let i = 1; i < 16000; i += 1) if (v.getInt16(44 + i * 2, true) > 0 !== v.getInt16(42 + i * 2, true) > 0) crossings += 1;
  assert.ok(Math.abs(crossings - 880) < 4, `it is still 440 Hz: ${crossings}`);
  assert.equal(resampled(new Float32Array([2, 2, 2]), rate)[0], 32767, 'too loud is only loud');
});

test('both languages fill the same places', () => {
  const src = fs.readFileSync(new URL('../src/ui/words.ts', import.meta.url), 'utf8');
  const of = (name) => (0, eval)(`(${new RegExp(`const ${name}[^=]*= (\\{[\\s\\S]*?\\n\\});`).exec(src)[1]})`);
  const [en, pt] = [of('en'), of('pt')];
  const places = (s) => [...new Set(s.match(/\{\w+\}/g) || [])].sort().join();
  assert.deepEqual(Object.keys(en).filter((k) => places(en[k]) !== places(pt[k] ?? '')), []);
});
