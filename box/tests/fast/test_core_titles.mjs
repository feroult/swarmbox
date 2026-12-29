// What a person or a program wrote, as the box keeps it: the name of a session (container/core/titles.mjs) and the last messages to an agent that works in a
// terminal (container/core/asked.mjs).
// Run with: node --test tests/fast/test_core_titles.mjs
import test from 'node:test';
import { Asked, clean } from '../../container/core/asked.mjs';
import { titleOf } from '../../container/core/titles.mjs';
import { assert, fs, path, tempDir } from '../support/core/kit.mjs';

const FAMILY = '\u{1F468}\u200d\u{1F469}\u200d\u{1F467}';
const HEART = '\u2764\ufe0f\u200d\u{1F525}';
const SCOTLAND = '\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}';

test('a name shows what it says: nothing hidden in it, one spelling of each letter, one line', () => {
  for (const [raw, want] of [
    [' Fix\n the\tlogin ', 'Fix the login'], ['pay\u202Efdp.exe', 'payfdp.exe'], ['a\u200bb\ufeffc', 'abc'], ['a\u200db', 'ab'], ['cafe\u0301', 'caf\u00e9'], ['a\ud800b\udc00c', 'abc'], ['\u{1F600}', '\u{1F600}'],
    ['\u200d\u{1F525}', '\u{1F525}'], ['a\u{E0041}b', 'ab'], ['\u200b\u2028', ''], [null, ''], [0, ''],
  ]) assert.equal(titleOf(raw), want, JSON.stringify(raw));
  for (const whole of [FAMILY, HEART, SCOTLAND, `x${FAMILY}y`, `ok ${SCOTLAND}`]) assert.equal(titleOf(whole), whole, 'an emoji of many parts stays one');
});

test('a long name is cut between two signs, never in one', () => {
  const letters = titleOf('x'.repeat(500)).length;
  assert.ok(letters >= 40 && letters <= 100, `${letters}`);
  assert.equal(titleOf('y'.repeat(letters)), 'y'.repeat(letters));
  assert.equal(titleOf(FAMILY.repeat(500)), FAMILY.repeat(letters), 'an emoji counts as one');
  assert.equal(titleOf(`${'x'.repeat(letters - 1)} tail`), 'x'.repeat(letters - 1));
});

test('a message is kept without what a terminal would do with it, and a long one is cut', () => {
  assert.equal(clean(' one \r\ntwo\x1b[31m\x07\n\n\tthree \n'), 'one\ntwo[31m\n\n\tthree');
  assert.deepEqual([clean(null), clean(undefined), clean(' \n ')], ['', '', '']);
  const long = clean('word '.repeat(5000));
  assert.ok(long.length < 10000 && long.endsWith('word…'), long.slice(-20));
  assert.equal(clean(long), long);
});

test('the last messages of a session are kept with who wrote them, and only what is new is news', (t) => {
  const dir = tempDir(t);
  const clock = { now: 1e12 };
  const open = () => { const a = new Asked({ dir, now: () => clock.now }); t.after(() => clearTimeout(a.timer)); return a; };
  const a = open();
  assert.deepEqual([a.add('s', ' \x07', 'person'), a.list('s')], [false, []]);
  assert.deepEqual([a.add('s', 'go', 'person'), a.add('s', 'go\n', 'program')], [true, false], 'typed by the box and seen by the client');
  clock.now += 60000;
  assert.equal(a.add('s', 'go', 'person'), true, 'said again later is said twice');
  assert.deepEqual(a.list('s'), [{ text: 'go', at: 1e12, by: 'person' }, { text: 'go', at: 1e12 + 60000, by: 'person' }]);
  for (let i = 0; i < 100; i += 1) a.add('s', `m${i}`, 'person');
  const kept = a.list('s');
  assert.deepEqual([kept.length < 100, kept.at(-1).text], [true, 'm99']);
  a.stop();
  assert.deepEqual(open().list('s'), kept);
});

test('of too many sessions the one spoken to longest ago is forgotten; what is on disk and no list is none', (t) => {
  const dir = tempDir(t);
  const file = path.join(dir, 'asked.json');
  fs.writeFileSync(file, JSON.stringify({ sessions: { odd: { length: 1 }, none: [], good: [{ text: 'x', at: 1, by: 'person' }] } }));
  const a = new Asked({ dir });
  assert.deepEqual([...a.of.keys()], ['good']);
  a.add('first', 'x', 'person');
  a.add('second', 'x', 'person');
  a.add('good', 'y', 'person');
  for (let i = 0; a.list('first').length && i < 1000; i += 1) a.add(`s${i}`, 'x', 'person');
  assert.deepEqual([a.list('second').length, a.list('good').length], [1, 2]);
  a.stop();
  assert.equal('first' in JSON.parse(fs.readFileSync(file, 'utf8')).sessions, false);
});
