// What the engine of goals leaves on disk, read again only when it changed.
import fs from 'node:fs';
import path from 'node:path';

const CHUNK = 64 * 1024;

/** The last `limit` lines of a file, whatever its size. */
function tail(file, size, limit) {
  const fd = fs.openSync(file, 'r');
  try {
    let pos = size;
    let text = Buffer.alloc(0);
    let lines = 0;
    while (pos > 0 && lines <= limit) {
      const n = Math.min(CHUNK, pos);
      const part = Buffer.alloc(n);
      fs.readSync(fd, part, 0, n, pos - n);
      for (const b of part) if (b === 10) lines += 1;
      text = Buffer.concat([part, text]);
      pos -= n;
    }
    return (pos > 0 ? text.subarray(text.indexOf(10) + 1) : text).toString('utf8');
  } finally { fs.closeSync(fd); }
}

const parse = (line) => { try { const o = JSON.parse(line.replace(/^\0+/, '')); return o && typeof o === 'object' ? o : null; } catch (_) { return null; } }; // a crash can leave NULs before a line

export class Files {
  constructor() { this.kept = new Map(); this.used = new Set(); }

  /** `read(stat)` once for each state of the file; null when it is not there or cannot be read. */
  once(file, name, read) {
    const id = `${name}\n${file}`;
    this.used.add(id);
    try {
      const st = fs.statSync(file);
      const key = `${st.mtimeMs}:${st.size}:${st.ino}`;
      const was = this.kept.get(id);
      if (was && was.key === key) return was.value;
      const value = read(st);
      this.kept.set(id, { key, value });
      return value;
    } catch (_) { this.kept.delete(id); return null; }
  }

  json(file) { return this.once(file, 'json', () => { const o = JSON.parse(fs.readFileSync(file, 'utf8')); return o && typeof o === 'object' ? o : null; }); }
  lines(file, limit) { return this.once(file, `lines ${limit}`, (st) => tail(file, st.size, limit).split('\n').filter(Boolean).slice(-limit).map(parse).filter(Boolean)) || []; }
  text(file) { return this.once(file, 'text', () => fs.readFileSync(file, 'utf8')); }
  has(file) { return fs.existsSync(file); }
  names(dir) { try { return fs.readdirSync(dir).sort(); } catch (_) { return []; } }
  changed(file) { try { return fs.statSync(file).mtimeMs; } catch (_) { return 0; } }

  /** What was not read since the last time is forgotten. */
  forget() {
    for (const id of this.kept.keys()) if (!this.used.has(id)) this.kept.delete(id);
    this.used.clear();
  }
}

export function alive(pid) {
  if (!Number.isInteger(pid) || pid <= 0) return false;
  try { process.kill(pid, 0); return true; } catch (err) { return err.code === 'EPERM'; }
}
export const pidIn = (dir, name) => { try { return Number.parseInt(fs.readFileSync(path.join(dir, name), 'utf8'), 10) || 0; } catch (_) { return 0; } };
