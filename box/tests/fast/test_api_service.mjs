// A block as a process of the box (container/api/service.mjs): what it writes in its log, who may use its socket, and how it leaves. What it does when another
// one runs, and when it is killed, is in test_core_fall.mjs.
// Run with: node --test tests/fast/test_api_service.mjs
import { spawn } from 'node:child_process';
import test from 'node:test';
import { assert, blockOf, fs, path, tempDir, until } from '../support/api/kit.mjs';

/** A block that does `body` once it listens: { p, gone, out }. */
async function block(t, body = '', { dir = tempDir(t) } = {}) {
  const file = path.join(dir, 'block.mjs');
  fs.writeFileSync(file, `import http from 'node:http';
import { serve } from '${blockOf('api')}/service.mjs';
await serve({ name: 'demo', sock: '${dir}/run/box.sock', make: async () => ({ server: http.createServer((_, res) => res.end()), about: () => 'all well', stop: () => new Promise((ok) => { setTimeout(ok, 20); }).then(() => console.log('stopped')), start() {
${body}
} }) });
`);
  const p = spawn(process.execPath, [file], { stdio: ['ignore', 'pipe', 'pipe'] });
  t.after(() => p.kill('SIGKILL'));
  const b = { p, dir, sock: `${dir}/run/box.sock`, out: '', gone: new Promise((ok) => { p.on('close', (code, signal) => ok(signal || code)); }) };
  p.stdout.on('data', (d) => { b.out += d; });
  p.stderr.resume();
  return b;
}
const lines = (b) => b.out.trim().split('\n').map((l) => l.replace(/^\S+ demo\[\d+\]: /, ''));

test('it says when and where it listens, only its own user may ask it, and it leaves when what it does is over', async (t) => {
  const dir = tempDir(t);
  fs.mkdirSync(`${dir}/run`);
  fs.writeFileSync(`${dir}/run/box.sock`, ''); // what a fall left
  const b = await block(t, '', { dir });
  await until(() => b.out.includes('listening'));
  const [, at] = /^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d) demo\[\d+\]: listening on \S+\/run\/box\.sock, all well\n$/.exec(b.out) || [];
  assert.ok(Math.abs(new Date(at) - Date.now()) < 20000, `the local time: ${b.out}`);
  assert.equal(fs.statSync(b.sock).mode & 0o777, 0o600);
  b.p.kill('SIGTERM');
  b.p.kill('SIGINT');
  assert.equal(await b.gone, 0);
  assert.deepEqual([lines(b).slice(1), fs.existsSync(b.sock)], [['stopped'], false]);
});

test('a fall leaves one line with what and where, whatever was thrown; a promise nobody waited for is written down and ends nothing', async (t) => {
  const [error, word, nothing, promise] = await Promise.all(["setTimeout(() => { throw new TypeError('no such\\nthing'); })", "setTimeout(() => { throw 'a word'; })", 'setTimeout(() => { throw null; })', "Promise.reject(new Error('later')); Promise.reject('soon'); Promise.reject(null);"].map((body) => block(t, body)));
  for (const b of [error, word, nothing]) assert.notEqual(await b.gone, 0);
  assert.match(lines(error).at(-1), /^uncaught TypeError: no such \(at .*block\.mjs:\d+:\d+\)+$/);
  assert.deepEqual([lines(word).at(-1), lines(nothing).at(-1)], ['uncaught Error: a word', 'uncaught Error: null']);
  await until(() => lines(promise).length >= 4 && promise.out.includes('unhandled: null'));
  assert.match(promise.out, /unhandled: Error: later\n\s+at /);
  assert.match(promise.out, /unhandled: soon\n/);
  assert.equal(promise.p.exitCode, null);
});
