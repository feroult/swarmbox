// The holder of an agent (container/chat/hold.mjs) and the fake agent in the process of the test: the same log, the same socket and the same rules,
// with no program started. What it cannot show is that they outlive the engine and die by a signal: the tests that ask for `real` do.
import { spawn } from 'node:child_process';
import { EventEmitter } from 'node:events';
import fs from 'node:fs';
import path from 'node:path';
import { PassThrough } from 'node:stream';
import { fileURLToPath } from 'node:url';
import { hold } from '../../../container/chat/hold.mjs';
import { lineReader } from '../../../container/chat/lines.mjs';
import { agent } from './fake_agent.mjs';

const FAKE_AGENT = path.join(path.dirname(fileURLToPath(import.meta.url)), 'fake_agent.mjs');
const FIRST = 1 << 23; // no process of the machine has such a number (Linux: 2^22 at most), so a signal sent to one reaches nobody
let last = FIRST;
const alive = new Set();

/** Is this holder there, a process or one of these? */
export function there(pid) {
  if (pid >= FIRST) return alive.has(pid);
  try { process.kill(pid, 0); return true; } catch (_) { return false; }
}

// A child of node:child_process, as far as hold.mjs uses one.
function start(cmd, args, options) {
  if (cmd !== FAKE_AGENT) return spawn(cmd, args, options);
  const child = Object.assign(new EventEmitter(), {
    pid: last += 1, stdin: new PassThrough(), stdout: new PassThrough(), stderr: new PassThrough(), exitCode: null, signalCode: null,
  });
  let gone = false;
  const end = (code, signal) => {
    if (gone) return;
    gone = true;
    Object.assign(child, { exitCode: code, signalCode: signal });
    let open = 2;
    for (const s of [child.stdout, child.stderr]) s.on('end', () => { open -= 1; if (!open) child.emit('close', code, signal); }).end();
  };
  child.kill = (signal) => end(null, signal);
  const a = agent({
    env: options.env, cwd: options.cwd, pid: child.pid, gone: () => gone,
    out: (t) => { if (!gone) child.stdout.write(t); }, err: (t) => { if (!gone) child.stderr.write(t); }, exit: (code) => end(code, null), die: () => end(null, 'SIGKILL'),
  });
  child.stdin.on('data', lineReader((line) => { if (!gone) a.hear(line); }));
  child.stdin.on('end', () => { if (!gone) a.end(); });
  return child;
}

/** For createEngine({ holder }). */
export function memoryHolder(dir, env) {
  const p = new EventEmitter();
  const pid = last += 1;
  alive.add(pid);
  const { server } = hold(dir, {
    spawn: start, env, pid,
    termMs: Number(env.SWARMBOX_TEST_CHAT_TERM_MS || 400), killMs: Number(env.SWARMBOX_TEST_CHAT_KILL_MS || 3000),
    leave: (s, fd) => s.close(() => { fs.closeSync(fd); alive.delete(pid); p.emit('exit', 0); }),
  });
  server.unref(); // one that a test forgot does not keep its process
  return p;
}
