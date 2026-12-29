// Running a command of the box: its result, whatever happens to it, and only the end of what it prints.
import { spawn } from 'node:child_process';

// onStderr(text): called with each piece of stderr as it comes (a long command that reports its progress there)
// signal: an AbortSignal; when it aborts, the command gets SIGTERM (it may clean up and say so on stderr before it ends)
export function runCommand(bin, args, stdinText = null, timeoutMs = 15000, onStderr = null, signal = null) {
  return runCommandEnv(bin, args, process.env, timeoutMs, stdinText, onStderr, signal);
}

// The most of stdout and of stderr a result keeps: the last OUTPUT_TAIL characters of each, so a build that prints for hours does
// not grow the server's memory. A result that lost its start says so with `cut: true`; onStderr still sees every piece.
export const OUTPUT_TAIL = 256 * 1024;

function tailKeeper(keep = OUTPUT_TAIL) {
  let text = '';
  let cut = false;
  return {
    add(c) {
      text += c;
      if (text.length > 2 * keep) { text = text.slice(-keep); cut = true; } // trimmed in steps, not on each piece
    },
    get text() { return text.length > keep ? text.slice(-keep) : text; },
    get cut() { return cut || text.length > keep; },
  };
}

// `keepOut` raises the tail of stdout for a caller that parses all of it (a JSON report), which a cut start would break.
export function runCommandEnv(bin, args, env, timeoutMs = 15000, stdinText = null, onStderr = null, signal = null, keepOut = OUTPUT_TAIL) {
  return new Promise((resolve) => {
    const p = spawn(bin, args, {
      stdio: ['pipe', 'pipe', 'pipe'],
      env,
    });
    const out = tailKeeper(keepOut);
    const err = tailKeeper();
    const cutMark = () => (out.cut || err.cut ? { cut: true } : {});
    let settled = false;
    const timer = setTimeout(() => {
      if (!settled) {
        settled = true;
        try { p.kill('SIGTERM'); } catch (_) {}
        resolve({ ok: false, code: 124, stdout: out.text, stderr: 'command timed out', ...cutMark() });
      }
    }, timeoutMs);

    let stop = null;
    if (signal) {
      stop = () => { try { p.kill('SIGTERM'); } catch (_) {} };
      if (signal.aborted) stop();
      else signal.addEventListener('abort', stop, { once: true });
    }
    // The signal may outlive the command (one per job, or one shared by several calls): its listener goes when the process does.
    const unlisten = () => { if (stop) signal.removeEventListener('abort', stop); };
    p.stdout.setEncoding('utf8');
    p.stdout.on('data', (c) => { out.add(c); });
    p.stderr.setEncoding('utf8');
    p.stderr.on('data', (c) => {
      err.add(c);
      if (onStderr) { try { onStderr(c); } catch (_) {} }
    });
    p.on('error', (e) => {
      unlisten();
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      resolve({ ok: false, code: 127, stdout: out.text, stderr: e.message, ...cutMark() });
    });
    p.on('close', (code) => {
      unlisten();
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      resolve({ ok: code === 0, code: code ?? 1, stdout: out.text.trim(), stderr: err.text.trim(), ...cutMark() });
    });
    if (stdinText !== null) {
      p.stdin.write(stdinText);
    }
    p.stdin.end();
  });
}
