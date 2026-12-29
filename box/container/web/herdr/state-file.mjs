// The Web Studio's settings files on disk, one way for all of them (pins.json, the prefs, language.json, devices.json, the theme):
//
// - readStateJson: missing, ok or damaged. A damaged file (not JSON, not an object, or a `schema` newer than the code knows) is
//   never taken for an empty one: a reader degrades, a writer refuses (DamagedStateFile, code state_damaged) and the file stays
//   byte for byte as it was, for the user to look at or move away.
// - writeFileAtomic: a temporary file in the same folder, fsync when asked, then rename; the temporary file is removed when any
//   step fails, so a full disk or a read-only folder leaves nothing behind.
// - withFlock: an advisory flock(2) on a `.lock` file, the same lock the Python side takes with fcntl.flock (swarmbox-pins.py,
//   swarmbox-worktree.py). Node has no flock, so a small `sh` holds it: it opens the lock file, flocks it, says so, and keeps it
//   until it is killed or this process goes away (its stdin then closes).
import { spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

export class DamagedStateFile extends Error {
  constructor(file, why = 'damaged') {
    super(why === 'newer'
      ? `this file was written by a newer version of SwarmBox: ${file}`
      : `this file is damaged: ${file}`);
    this.code = 'state_damaged';
    this.path = file;
  }
}

const isObject = (v) => Boolean(v && typeof v === 'object' && !Array.isArray(v));

/**
 * { state: 'missing' | 'ok' | 'damaged', data, error }. `knownSchema`: the newest `schema` the caller understands; a file that
 * carries a newer one is damaged for it (an older version must not rewrite it). `check(data)`: extra shape a file must have.
 */
export function readStateJson(file, { knownSchema = null, check = null } = {}) {
  let raw;
  try {
    raw = fs.readFileSync(file, 'utf8');
  } catch (err) {
    if (err.code === 'ENOENT') return { state: 'missing', data: null, error: null };
    return { state: 'damaged', data: null, error: new DamagedStateFile(file) };
  }
  let data;
  try {
    data = JSON.parse(raw);
  } catch (_) {
    return { state: 'damaged', data: null, error: new DamagedStateFile(file) };
  }
  if (!isObject(data) || (check && !check(data))) return { state: 'damaged', data: null, error: new DamagedStateFile(file) };
  if (knownSchema !== null && data.schema !== undefined && !(Number.isInteger(data.schema) && data.schema <= knownSchema)) {
    return { state: 'damaged', data: null, error: new DamagedStateFile(file, 'newer') };
  }
  return { state: 'ok', data, error: null };
}

/** The JSON of a file; null for one that is missing or cannot be read. */
export function readJsonSafe(file) {
  try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch (_) { return null; }
}

/** The object a writer starts from: {} for a missing file, the file's own for a good one; throws DamagedStateFile otherwise. */
export function readForWrite(file, opts = {}) {
  const r = readStateJson(file, opts);
  if (r.state === 'damaged') throw r.error;
  return r.data || {};
}

/** Writes `text` to `file` through a temporary file and a rename. Throws; never leaves the temporary file. */
export function writeFileAtomic(file, text, { mode = 0o600, dirMode = 0o700, fsync = false } = {}) {
  const dir = path.dirname(file);
  fs.mkdirSync(dir, { recursive: true, mode: dirMode });
  const tmp = path.join(dir, `.${path.basename(file)}.${process.pid}.${randomBytes(4).toString('hex')}.tmp`);
  let fd = null;
  try {
    fd = fs.openSync(tmp, fs.constants.O_WRONLY | fs.constants.O_CREAT | fs.constants.O_EXCL, mode);
    fs.writeSync(fd, text);
    if (fsync) fs.fsyncSync(fd);
    fs.closeSync(fd);
    fd = null;
    fs.renameSync(tmp, file);
  } catch (err) {
    if (fd !== null) {
      try { fs.closeSync(fd); } catch (_) {}
    }
    try { fs.unlinkSync(tmp); } catch (_) {}
    throw err;
  }
}

export function writeJsonAtomic(file, data, opts = {}) {
  writeFileAtomic(file, `${JSON.stringify(data, null, opts.indent ?? 2)}\n`, opts);
}

const pause = (ms) => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
const HOLDER = 'exec 9>>"$1" || { echo no >"$2"; exit 1; }; if flock -w "$3" 9; then echo ok >"$2"; read _; else echo no >"$2"; fi';

/**
 * Runs `fn` holding an exclusive flock on `lockFile` (made 0600 when missing). Throws an Error of code 'state_locked' when another
 * holder keeps it past `waitMs`.
 */
export function withFlock(lockFile, fn, { waitMs = 5000 } = {}) {
  fs.mkdirSync(path.dirname(lockFile), { recursive: true, mode: 0o700 });
  fs.closeSync(fs.openSync(lockFile, 'a', 0o600));
  const ready = path.join(os.tmpdir(), `swarmbox-flock.${process.pid}.${randomBytes(4).toString('hex')}`);
  const holder = spawn('sh', ['-c', HOLDER, 'sh', lockFile, ready, String(Math.max(1, Math.ceil(waitMs / 1000)))], {
    stdio: ['pipe', 'ignore', 'ignore'],
    detached: false,
  });
  holder.on('error', () => {});
  holder.stdin.on('error', () => {});
  const release = () => {
    try { holder.kill('SIGKILL'); } catch (_) {}
    try { fs.unlinkSync(ready); } catch (_) {}
  };
  const until = Date.now() + waitMs + 2000;
  let said = '';
  for (;;) {
    try { said = fs.readFileSync(ready, 'utf8').trim(); } catch (_) {}
    if (said) break;
    if (holder.exitCode !== null || Date.now() > until) break;
    pause(2);
  }
  if (said !== 'ok') {
    release();
    throw Object.assign(new Error(`${lockFile} is held by another writer: try again`), { code: 'state_locked' });
  }
  try {
    return fn();
  } finally {
    release();
    waitGone(holder);
  }
}

// The lock is the holder's open file: it is free once the holder is gone. A killed process is gone at once, but waiting for it
// keeps a next withFlock of this process from queueing behind its own previous holder.
function waitGone(child) {
  const until = Date.now() + 1000;
  while (Date.now() < until) {
    try {
      process.kill(child.pid, 0);
    } catch (_) {
      return;
    }
    // a zombie answers signal 0 too: /proc says when it is one
    try {
      if (/\)\s+Z\s/.test(fs.readFileSync(`/proc/${child.pid}/stat`, 'utf8'))) return;
    } catch (_) {
      return;
    }
    pause(1);
  }
}
