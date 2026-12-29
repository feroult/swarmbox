// A program of the box, run to its end: what it printed (only the end of it, however long it prints), whatever happens to it.
import { spawn } from 'node:child_process';

/** `env` for what is not a part of the box (an agent, T3 Code): the box's own programs are not on its PATH. */
export function outside(env) {
  const own = env.SWARMBOX_BIN_DIR || '/usr/local/lib/swarmbox/bin';
  return { ...env, PATH: (env.PATH || '/usr/bin:/bin').split(':').filter((d) => d !== own).join(':') };
}

export const TAIL = 256 << 10; // characters kept of each output; a program that prints for hours does not grow the block

function tail(keep) {
  let text = '';
  let cut = false;
  return {
    add(c) { text += c; if (text.length > 2 * keep) { text = text.slice(-keep); cut = true; } },
    get text() { return text.length > keep ? text.slice(-keep) : text; },
    get cut() { return cut || text.length > keep; },
  };
}

/**
 * -> { ok, code, out, err, cut }. code 127: there is no such program; 124: it took longer than `ms` and was told to stop. `stdin`: what it reads;
 * `said(text)`: each piece of its standard error as it comes; `signal` stops it (SIGTERM: it may clean up and say so); `keep`: how much of its
 * output is kept, for a caller that reads all of it; `began(pid)` once it runs.
 */
export function run(bin, args, { env = process.env, cwd, ms = 15000, stdin = null, said = null, signal = null, began = null, keep = TAIL } = {}) {
  return new Promise((resolve) => {
    const out = tail(keep);
    const err = tail(TAIL);
    let over = false;
    const p = spawn(bin, args, { env, cwd, stdio: ['pipe', 'pipe', 'pipe'] });
    const stop = () => { try { p.kill('SIGTERM'); } catch (_) {} };
    const end = (code, why) => {
      if (over) return;
      over = true;
      clearTimeout(timer);
      if (signal) signal.removeEventListener('abort', stop);
      resolve({ ok: code === 0, code, out: out.text.trim(), err: (why ?? err.text).trim(), cut: out.cut });
    };
    const timer = setTimeout(() => { stop(); end(124, 'it took too long'); }, ms);
    if (signal) { if (signal.aborted) stop(); else signal.addEventListener('abort', stop, { once: true }); }
    p.stdout.setEncoding('utf8').on('data', out.add);
    p.stderr.setEncoding('utf8').on('data', (c) => { err.add(c); if (said) said(c); });
    p.on('error', (e) => end(127, e.message));
    p.on('close', (code) => end(code ?? 1));
    if (began && p.pid) began(p.pid);
    p.stdin.on('error', () => {});
    p.stdin.end(stdin ?? undefined);
  });
}

/** What it printed as JSON (the last line, or all of it), or null. */
export function jsonOf(r) {
  for (const text of [r.out, r.out.slice(r.out.lastIndexOf('\n') + 1)]) {
    try { const v = JSON.parse(text); if (v && typeof v === 'object') return v; } catch (_) {}
  }
  return null;
}

/** The last `n` lines it said, without its own name before each. */
export function lastLines(r, n = 3) {
  return (r.err || r.out).split('\n').filter(Boolean).slice(-n).join('\n').replace(/^swarmbox-[a-z-]+: /gm, '');
}
