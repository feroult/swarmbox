// The keyboard and the mouse of the cockpit: Ctrl+A and Alt, a mouse sequence anywhere in a read, the box where a goal is written; and the one table of
// keys, which the footer and the help are made of.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as I from '../../container/cockpit/input.mjs';
import { KEYS } from '../../container/cockpit/keys.mjs';
import { TABLES } from '../../container/cockpit/words.mjs';

function fake(extra = {}) {
  const c = {
    log: [], writes: [], focus: 'terminal', prefixMode: false, prefixTimer: null, helpOpen: false, scrollOffset: 0, goalDraft: '', goalCursor: 0, closed: false, hitboxes: [], prevRows: [],
    _type: (b) => c.stream.write(b), stream: { write: (b) => c.writes.push(Buffer.from(b).toString('latin1')) }, layout: () => ({ pane: { x: 0, y: 1, w: 80, h: 20, pad: 0, innerW: 80 } }), scheduleRender() {},
    shutdown: () => c.log.push('quit'), _switchIndex: (i) => c.log.push(`switch${i}`), _cycleTab: (d) => c.log.push(`cycle${d}`), _createTab: (p) => c.log.push(`new:${p}`),
    _closeActiveTab: () => c.log.push('close'), _toggleSidebar: () => c.log.push('sidebar'), _togglePanel: () => c.log.push('panel'), _focusGoal: () => c.log.push('goal'),
    _decide: (a) => c.log.push(`bot:${a}`), _cycleTheme: () => c.log.push('theme'), _submitGoal: () => c.log.push(`submit:${c.goalDraft}`), _scroll: (d) => c.log.push(`scroll${d}`),
    _handleMouse: (b, x, y, p) => c.log.push(`mouse:${b},${x},${y},${p ? 'M' : 'm'}`), _enterPrefix: () => { I.enterPrefix(c); clearTimeout(c.prefixTimer); }, _clearPrefix: () => I.clearPrefix(c),
    _handlePrefixKey: (b) => I.handlePrefixKey(c, b), _handleAltKey: (ch) => I.handleAltKey(c, ch), _handleGoalKey: (b) => I.handleGoalKey(c, b), ...extra,
  };
  return c;
}
const feed = (c, ...reads) => { for (const r of reads) I.handleStdin(c, Buffer.from(r, 'latin1')); return c; };
const did = (...reads) => { const c = feed(fake(), ...reads); return [c.writes, c.log]; };
const goal = (...reads) => { const c = fake({ focus: 'goal' }); for (const r of reads) I.handleStdin(c, Buffer.from(r, 'utf8')); return c; };

test('Ctrl+A then an arrow or an F key: the whole sequence goes, in one read or two', () => {
  for (const seq of ['\x1b[A', '\x1b[H', '\x1b[15~', '\x1bOP', '\x1bq']) for (const reads of [[`\x01${seq}z`], ['\x01', seq, 'z']]) assert.deepEqual(did(...reads), [['z'], []], JSON.stringify(reads));
});

test('what each key does', () => {
  assert.equal(['1', 'n', 'p', 'c', 'C', 'x', 'b', 's', 'g', 'a', 'v', 'X', 't', 'q'].map((k) => did(`\x01${k}`)[1]).join(' '),
    'switch0 cycle1 cycle-1 new:shell new:agent close sidebar panel goal bot:approve bot:veto bot:stop theme quit');
  assert.equal(['1', 'n', 'b', 's', 'g', 't'].map((k) => did(`\x1b${k}`)[1]).join(' '), 'switch0 new:shell sidebar panel goal theme');
  assert.equal(feed(fake(), '\x01?').helpOpen, true);
  assert.deepEqual([did('\x01\x01'), did('\x1bq'), did('\x1b'), did('ls\x01n')], [[['\x01'], []], [['\x1bq'], []], [['\x1b'], []], [['ls'], ['cycle1']]]);
});

test('a mouse sequence among keys, cut by the end of a read, or of an old terminal', () => {
  assert.deepEqual(did('ab\x1b[<0;5;6Mcd'), [['ab', 'cd'], ['mouse:0,4,5,M']]);
  assert.deepEqual(did('x\x1b[<0;1', '2;7My'), [['x', 'y'], ['mouse:0,11,6,M']]);
  assert.deepEqual(did(`k\x1b[M${String.fromCharCode(32, 37, 35)}j\x1b[M#`, '!!'), [['k', 'j'], ['mouse:0,4,2,M', 'mouse:3,0,0,m']]);
});

test('the goal: a letter with its accent and a family of emoji are one; a paste of many lines is one line, and is not sent', () => {
  const family = '\u{1F468}\u200d\u{1F469}\u200d\u{1F467}';
  const draft = (...reads) => goal(...reads).goalDraft;
  assert.equal(draft('ae\u0301', '\x7f'), 'a');
  assert.equal(draft(`a${family}b`, '\x1b[D', '\x1b[D', '\x1b[3~'), 'ab');
  assert.equal(draft(`a${family}`, '\x7f'), 'a');
  assert.equal(draft('e\u0301x', '\x1b[D', '\x1b[D', 'Z'), 'Ze\u0301x');
  assert.equal(draft('abc', '\x01', 'X', '\x05', 'Y'), 'XabcY');
  assert.equal(draft('a\x1bOPb\x1b[15~c'), 'abc');
  const pasted = goal('first line\r\nsecond\rthird  \n  fourth\r');
  assert.deepEqual([pasted.goalDraft, pasted.log], ['first line second third fourth', []]);
  assert.deepEqual([goal('hi', '\r').log, goal('hi', '\x1b').focus], [['submit:hi'], 'terminal']);
});

test('every key of the table does something, and what does something is in the table', () => {
  const spy = () => {
    const calls = [];
    return new Proxy({ calls, _type: () => calls.push('write'), helpOpen: false, prevRows: [], focus: 'terminal', scrollOffset: 0, closed: false, stream: { write: () => calls.push('write') }, scheduleRender() {}, shutdown: () => calls.push('quit'), layout: () => ({ pane: { h: 20 } }) },
      { get: (o, k) => (k in o ? o[k] : typeof k === 'string' && k.startsWith('_') ? () => calls.push(k) : undefined) });
  };
  const afterPrefix = (ch) => { const c = spy(); I.handlePrefixKey(c, ch.charCodeAt(0)); return c.calls.length > 0 || c.helpOpen; };
  const withAlt = (ch) => { const c = spy(); return I.handleAltKey(c, ch) === true && c.calls.length > 0; };
  const all = Array.from({ length: 126 }, (_, i) => String.fromCharCode(i + 1));
  assert.deepEqual(all.filter(afterPrefix).sort(), KEYS.flatMap((k) => k.prefix || []).sort());
  assert.deepEqual([...new Set(all.filter(withAlt).map((c) => c.toLowerCase()))].sort(), KEYS.flatMap((k) => k.alt || []).sort());
  for (const s of KEYS.flatMap((k) => k.seq || [])) { const c = spy(); I.handleStdin(c, Buffer.from(s)); assert.ok(c.calls.includes('_scroll'), JSON.stringify(s)); }
  assert.deepEqual(KEYS.flatMap((k) => [k.label, `${k.label}_short`]).filter((k) => !TABLES['en-US'][k]), []);
});
