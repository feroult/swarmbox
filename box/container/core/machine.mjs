// What the machine says of the box: its processor, its terminals, its clocks.
import { execFile } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

const HZ = 100;              // the kernel counts the time of a process in hundredths of a second, on every machine a box runs on
const START_MS = 5000;       // a terminal read this soon after it was made is its start, not a person
const numbers = (dir) => { try { return fs.readdirSync(dir).filter((n) => /^\d+$/.test(n)); } catch (_) { return []; } };
const statOf = (proc, pid) => { try { const s = fs.readFileSync(path.join(proc, String(pid), 'stat'), 'utf8'); return s.slice(s.lastIndexOf(')') + 2).split(' '); } catch (_) { return null; } };

export function machineOf({ proc = '/proc', pts = '/dev/pts' } = {}) {
  return {
    /**
     * The time the processes of the box have used the processor (ms), with that of the children they collected; null when it cannot be read. Not the
     * cgroup's count: a box whose cgroup is not its own would read its host's.
     */
    used() {
      let all = null;
      for (const pid of numbers(proc)) { const s = statOf(proc, pid); if (s) all = (all || 0) + s.slice(11, 15).reduce((n, x) => n + Number(x), 0); }
      return all === null ? null : all * (1000 / HZ);
    },
    /** When somebody last typed in a terminal (ms); null: nobody did. */
    typed() {
      let last = null;
      for (const n of numbers(pts)) {
        try {
          const s = fs.statSync(path.join(pts, n));
          if (s.atimeMs > s.ctimeMs + START_MS) last = Math.max(last || 0, s.atimeMs);
        } catch (_) {}
      }
      return last;
    },
    /** How long the machine has slept since it began (ms): one of its clocks counts that time and the other does not. null: it cannot be told. */
    slept() {
      try { return Number(fs.readFileSync(path.join(proc, 'uptime'), 'utf8').split(' ')[0]) * 1000 - Number(process.hrtime.bigint() / 1000000n); } catch (_) { return null; }
    },
    /** When a process began, in the kernel's words, so that another one with its number is not taken for it; null: it is gone. */
    born: (pid) => { const s = statOf(proc, pid); return s && s[0] !== 'Z' ? s[19] : null; },
    /** What is written is on the disk. */
    sync: () => new Promise((ok) => { execFile('sync', { timeout: 30000 }, () => ok()); }),
  };
}
