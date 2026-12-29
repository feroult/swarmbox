// What the core keeps on disk.
import fs from 'node:fs';
import path from 'node:path';

export function readJson(file) { try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch (_) { return null; } }

/** Whole or not at all, whenever the process dies. Its folder is made; nothing half written is left on a full disk. */
export function writeWhole(file, text) {
  const tmp = `${file}.${process.pid}.tmp`;
  fs.mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 });
  try {
    fs.writeFileSync(tmp, text, { mode: 0o600 });
    fs.renameSync(tmp, file);
  } catch (err) { fs.rmSync(tmp, { force: true }); throw err; }
}
export const writeJson = (file, value) => writeWhole(file, `${JSON.stringify(value)}\n`);

/** A file of lines that only grows. A line cut by a crash is dropped when it is read, and one that could not be written whole is taken back. */
export class Lines {
  constructor(file) {
    this.file = file;
    fs.mkdirSync(path.dirname(file), { recursive: true, mode: 0o700 });
  }

  read() {
    let buf;
    try { buf = fs.readFileSync(this.file); } catch (_) { buf = Buffer.alloc(0); }
    this.size = buf.lastIndexOf(10) + 1;
    this.whole = this.size === buf.length;
    if (!this.whole) fs.truncateSync(this.file, this.size);
    const out = [];
    for (const line of buf.subarray(0, this.size).toString('utf8').split('\n')) {
      if (!line) continue;
      try { out.push(JSON.parse(line)); } catch (_) { this.whole = false; }
    }
    return out;
  }

  add(value) {
    const line = Buffer.from(`${JSON.stringify(value)}\n`);
    try { fs.appendFileSync(this.file, line, { mode: 0o600 }); } catch (err) {
      try { fs.truncateSync(this.file, this.size); } catch (_) {}
      throw err;
    }
    this.size += line.length;
  }

  replace(values) {
    const text = values.map((v) => `${JSON.stringify(v)}\n`).join('');
    writeWhole(this.file, text);
    this.size = Buffer.byteLength(text);
  }

  /** On the disk for good, before the machine goes down. */
  sync() {
    try { const fd = fs.openSync(this.file, 'r+'); fs.fsyncSync(fd); fs.closeSync(fd); } catch (_) {}
  }
}
