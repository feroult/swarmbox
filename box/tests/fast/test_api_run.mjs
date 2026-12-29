// What the blocks run and write: a program that prints for hours does not grow a block, and a file is whole or not there.
import { test } from 'node:test';
import { getEventListeners } from 'node:events';
import { assert, fs, path, tempDir } from '../support/api/kit.mjs';
import { TAIL, jsonOf, lastLines, outside, run } from '../../container/api/run.mjs';
import { writeJson } from '../../container/api/files.mjs';

const program = (dir, body) => { const f = path.join(dir, 'p'); fs.writeFileSync(f, `#!/bin/sh\n${body}\n`, { mode: 0o755 }); return f; };

test('only the end of what a program prints is kept, and who follows it reads every byte', async (t) => {
  const p = program(tempDir(t), "head -c 20000000 /dev/zero | tr '\\0' x >&2; printf END >&2; echo done");
  let seen = 0;
  const stop = new AbortController();
  const r = await run(p, [], { said: (c) => { seen += c.length; }, signal: stop.signal });
  assert.deepEqual([r.ok, r.out, r.cut, r.err.length, r.err.endsWith('xEND'), seen], [true, 'done', false, TAIL, true, 20000003]);
  assert.equal(getEventListeners(stop.signal, 'abort').length, 0);
});

test('a long report is read whole by who asks for it, and one that is cut is no report', async (t) => {
  const p = program(tempDir(t), `printf '{"a":"'; head -c ${2 * TAIL} /dev/zero | tr '\\0' x; printf '"}'`);
  assert.equal(jsonOf(await run(p, [], { keep: 8 << 20 })).a.length, 2 * TAIL);
  const cut = await run(p, []);
  assert.deepEqual([cut.cut, jsonOf(cut)], [true, null]);
});

test('what is kept of an output is its end, and it is said that the rest is gone', async (t) => {
  const p = program(tempDir(t), 'printf 0123456789; [ -z "$1" ] || printf abc');
  const said = async (keep, ...args) => { const r = await run(p, args, { keep }); return [r.out, r.cut]; };
  assert.deepEqual([await said(10), await said(9), await said(4, 'more'), await said(12, 'more')], [['0123456789', false], ['123456789', true], ['9abc', true], ['123456789abc', true]]);
});

test('a report is all that was printed or its last line, and only an object is one', () => {
  for (const [out, want] of [['{"a": 1}', { a: 1 }], ['working\n{"a": 1}', { a: 1 }], ['{\n"a": 1\n}', { a: 1 }], ['[1]', [1]], ['5', null], ['null', null], ['no', null], ['', null]]) assert.deepEqual(jsonOf({ out }), want, out);
  assert.equal(lastLines({ err: 'swarmbox-disk: one\n\ntwo\nswarmbox-disk: three\n', out: 'x' }, 2), 'two\nthree', 'what went wrong, without who says it');
  assert.equal(lastLines({ err: '', out: 'only this' }), 'only this');
});

test('what is no part of the box does not find the programs of the box', () => {
  assert.deepEqual(outside({ A: '1', PATH: '/mine:/usr/local/lib/swarmbox/bin:/usr/bin' }), { A: '1', PATH: '/mine:/usr/bin' });
  assert.equal(outside({ SWARMBOX_BIN_DIR: '/box/bin', PATH: '/box/bin:/usr/bin' }).PATH, '/usr/bin');
  assert.equal(outside({}).PATH, '/usr/bin:/bin');
});

test('a program that is not there, one that is killed, and one that does not end', async (t) => {
  assert.equal((await run('/nowhere/p', [])).code, 127);
  assert.deepEqual(await run(program(tempDir(t), 'echo half; kill -9 $$'), []).then((r) => [r.ok, r.code, r.out]), [false, 1, 'half']);
  assert.equal((await run(program(tempDir(t), 'exec sleep 30'), [], { ms: 50 })).code, 124);
});

test('a write that fails says so, and leaves nothing of itself', (t) => {
  const dir = tempDir(t);
  const file = path.join(dir, 'settings.json');
  fs.mkdirSync(path.join(file, 'in-the-way'), { recursive: true });
  assert.throws(() => writeJson(file, { a: 1 }));
  assert.deepEqual(fs.readdirSync(dir), ['settings.json']);
});
