// The Web Studio's own files on disk: a temporary file in the same folder, fsync when asked, then rename. The temporary file is removed
// when any step fails, so a full disk or a read-only folder leaves nothing behind.
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

/** The JSON of a file; null for one that is missing or cannot be read. */
export function readJsonSafe(file) {
  try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch (_) { return null; }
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
