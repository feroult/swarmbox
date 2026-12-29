// What the blocks run and write: a program that prints for hours does not grow a block, and a file is whole or not there.
import { test } from 'node:test';
import { getEventListeners } from 'node:events';
import { assert, fs, path, tempDir } from '../support/api/kit.mjs';
import { TAIL, jsonOf, run } from '../../container/api/run.mjs';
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

test('a program that is not there, and one that does not end', async (t) => {
  assert.equal((await run('/nowhere/p', [])).code, 127);
  assert.equal((await run(program(tempDir(t), 'exec sleep 30'), [], { ms: 50 })).code, 124);
});

test('a write that fails says so, and leaves nothing of itself', (t) => {
  const dir = tempDir(t);
  const file = path.join(dir, 'settings.json');
  fs.mkdirSync(path.join(file, 'in-the-way'), { recursive: true });
  assert.throws(() => writeJson(file, { a: 1 }));
  assert.deepEqual(fs.readdirSync(dir), ['settings.json']);
});
