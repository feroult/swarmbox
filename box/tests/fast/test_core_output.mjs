// What the bytes of a terminal say (container/core/terminals/output.mjs), and the lines a trace has (container/core/traces.mjs).
import test from 'node:test';
import { Modes, Pictures } from '../../container/core/terminals/output.mjs';
import { Traces, browserOf, lineOf, originOf } from '../../container/core/traces.mjs';
import { assert, fs, tempDir, until } from '../support/core/kit.mjs';

const [B, E] = ['\x1b[?2026h', '\x1b[?2026l'];
function pictures(o) { const got = []; const p = new Pictures((b) => got.push(b.toString()), o); return { got, push: (s) => p.push(Buffer.from(s)) }; }

test('a picture is given whole, and what is complete before the next one is not held', async () => {
  const p = pictures({ ms: 20 });
  p.push('plain');
  p.push(`${B}one`);
  p.push(' more');
  assert.deepEqual(p.got, ['plain']);
  p.push(`${E}${B}two`);
  assert.deepEqual(p.got.join(''), `plain${B}one more${E}`);
  p.push(`${E}after`);
  assert.equal(p.got.at(-1), `${B}two${E}after`);
  p.push(`${B}never ends`);
  await until(() => p.got.at(-1) === `${B}never ends`);
});

test('a picture too big to hold is let go', () => {
  const p = pictures({ bytes: 10 });
  p.push(`${B}`.slice(0, 8));
  p.push('123456');
  assert.equal(p.got.join(''), `${B}123456`);
});

test('the marks of a program that takes the screen or the mouse are read, also when cut in two', () => {
  const m = new Modes();
  const after = (...parts) => { for (const s of parts) m.push(Buffer.from(s)); return m.whole; };
  assert.equal(after('text'), false);
  assert.equal(after('\x1b[?10', '49h'), true);
  assert.equal(after('\x1b[?1000;1049l'), false);
  assert.equal(after('\x1b[?1002;1006h'), true);
  assert.equal(after('\x1b', 'c'), false);
});

test('a trace has one line for each thing, and one old file', (t) => {
  const dir = tempDir(t);
  const x = new Traces({ dir, most: 200 });
  x.write('terminal', 'attach', { term: 't1', view: 'a b', none: null, bad: 'x\ny' });
  const file = x.file('terminal');
  assert.match(fs.readFileSync(file, 'utf8'), /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}[+-]\d\d:\d\d attach term=t1 view="a b" bad="x y"\n$/);
  const zone = process.env.TZ;
  for (const tz of ['UTC', 'America/St_Johns', 'Asia/Kolkata']) {
    process.env.TZ = tz;
    assert.equal(Date.parse(lineOf('x', {}, new Date(1767000000123)).split(' ')[0]), 1767000000123, `its time is right in ${tz}`);
  }
  if (zone === undefined) delete process.env.TZ; else process.env.TZ = zone;
  for (let i = 0; i < 9; i++) x.write('terminal', 'size', { i });
  assert.deepEqual(fs.readdirSync(dir).sort(), ['terminal.log', 'terminal.log.1']);
  assert.ok(fs.statSync(file).size <= 200);
  const again = new Traces({ dir, most: 200 }); // the core began again: what is there counts
  for (let i = 0; i < 9; i++) again.write('terminal', 'size', { i });
  assert.ok(fs.statSync(file).size <= 200 && fs.statSync(`${file}.1`).size <= 200);
});

test('a request is said to come from where the first who passed it on says', () => {
  const from = (headers) => { const o = originOf({ headers }); return [o.via, o.ip]; };
  assert.deepEqual([from({ 'cf-connecting-ip': '1.1.1.1', 'x-forwarded-for': '2.2.2.2' }), from({ 'x-forwarded-for': '2.2.2.2, 3.3.3.3', 'x-swarmbox-client': '4.4.4.4' }), from({ 'x-swarmbox-client': '4.4.4.4' })], [['tunnel', '1.1.1.1'], ['direct', '2.2.2.2'], ['direct', '4.4.4.4']]);
  assert.equal(originOf({ headers: { 'user-agent': 'curl/8.1 (Linux)' } }).ua, 'curl/8.1 (Linux) Linux');
});

test('Chrome on an iPhone is Chrome', () => {
  const iphone = 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)';
  assert.equal(browserOf(`${iphone} CriOS/120.0.6099.119 Mobile/15E148 Safari/604.1`), 'Chrome 120 iOS');
  assert.equal(browserOf(`${iphone} Version/17.0 Mobile/15E148 Safari/604.1`), 'Safari 17 iOS');
});
