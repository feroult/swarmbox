// The programs of the box in python without the start of python at each call (warm.py), until the end of this process.
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { fileURLToPath } from 'node:url';

/** Puts each program of `scripts` ({ name: path }) in `dir`. */
export async function warm(dir, scripts) {
  const p = spawn('python3', ['-S', fileURLToPath(new URL('warm.py', import.meta.url)), dir, ...Object.entries(scripts).map(([name, file]) => `${name}=${file}`)], { stdio: ['pipe', 'pipe', 'inherit'] });
  const [said] = await Promise.race([once(p.stdout, 'data'), once(p, 'exit').then(() => ['it ended'])]);
  if (String(said) !== 'ready\n') throw new Error(`warm.py did not start: ${said}`);
  for (const x of [p, p.stdin, p.stdout]) x.unref();
  process.on('exit', () => p.kill()); // a process that is killed itself takes its input along, and it ends too
}
