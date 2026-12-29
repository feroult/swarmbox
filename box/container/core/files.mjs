// The files of the box as a client sees them (box-v1, `files`): only those of the home folder and of /tmp, never a login or a key, and nothing is written but
// the pictures a person pastes.
import { execFile } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { Refusal, badRequest } from '../api/refusal.mjs';
import { time } from '../api/words.mjs';

const TEXT_BYTES = 2 << 20;
const ENTRIES = 500;
const NAMES = 20000;       // read of one folder
const FOUND = 20;
const WALKED = 20000;
const PICTURES = 50;

const TYPES = [
  ['image', { png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', gif: 'image/gif', webp: 'image/webp', svg: 'image/svg+xml', bmp: 'image/bmp', ico: 'image/x-icon', avif: 'image/avif' }],
  ['markdown', { md: 'text/markdown', markdown: 'text/markdown', mdx: 'text/markdown' }],
  ['html', { html: 'text/html', htm: 'text/html' }],
  ['pdf', { pdf: 'application/pdf' }],
  ['video', { mp4: 'video/mp4', webm: 'video/webm', mov: 'video/quicktime', ogv: 'video/ogg' }],
  ['audio', { mp3: 'audio/mpeg', wav: 'audio/wav', ogg: 'audio/ogg', m4a: 'audio/mp4', flac: 'audio/flac' }],
  ['json', { json: 'application/json', jsonl: 'application/x-ndjson', jsonc: 'text/plain' }],
  ['text', { js: 'text/javascript', mjs: 'text/javascript', cjs: 'text/javascript', css: 'text/css', csv: 'text/csv', xml: 'application/xml', yaml: 'text/yaml', yml: 'text/yaml' }],
  ['binary', { woff2: 'font/woff2', woff: 'font/woff', ttf: 'font/ttf', zip: 'application/zip' }],
];
const BY_END = new Map(TYPES.flatMap(([category, ends]) => Object.entries(ends).map(([end, mime]) => [end, { category, mime: /^text\/|javascript|json|xml/.test(mime) ? `${mime}; charset=utf-8` : mime }])));
const PLAIN = { category: 'text', mime: 'text/plain; charset=utf-8' };
const BINARY = { category: 'binary', mime: 'application/octet-stream' };

// What an agent logs in with, the keys of a person, and the devices that may enter this box: whoever asks. Folders end with a slash.
const SECRET = ['.ssh/', '.gnupg/', '.aws/credentials', '.netrc', '.npmrc', '.git-credentials', '.docker/config.json', '.kube/config', '.config/gh/hosts.yml', '.swarmbox/env', '.config/swarmbox/env',
  '.claude/.credentials.json', '.codex/auth.json', '.grok/auth.json', '.copilot/config.json', '.local/share/opencode/auth.json', '.local/state/swarmbox/gateway/'];

const PICTURE = [['png', 0, '89504e470d0a1a0a'], ['jpg', 0, 'ffd8ff'], ['gif', 0, '474946383761'], ['gif', 0, '474946383961'], ['webp', 8, '57454250'], ['bmp', 0, '424d']];

const real = (p) => { try { return fs.realpathSync(p); } catch (_) { return path.resolve(p); } };
const within = (p, root) => p === root || p.startsWith(root === '/' ? root : `${root}/`);
const notThere = () => new Refusal('not_found', 'no such file or folder', 404);
const refusal = (err) => (['ENOENT', 'ENOTDIR'].includes(err.code) ? notThere() : ['EACCES', 'EPERM'].includes(err.code) ? new Refusal('permission_denied', 'it cannot be read: permission denied', 403) : err);
const isBinary = (b) => b.subarray(0, 4096).includes(0);
const kindOf = (st) => (st.isDirectory() ? 'dir' : st.isFile() ? 'file' : 'other'); // a FIFO or a device is never opened: that may wait for ever

function head(file, n) {
  const fd = fs.openSync(file, 'r');
  try { const b = Buffer.alloc(n); return b.subarray(0, fs.readSync(fd, b, 0, n, 0)); } finally { fs.closeSync(fd); }
}

/** A link that leads nowhere, to itself or where nobody may look is no reason to refuse the folder it is in. */
const leadsToFolder = (p) => { try { return fs.statSync(p).isDirectory(); } catch (_) { return false; } };

export class Files {
  constructor({ home, run, now = Date.now }) {
    Object.assign(this, { home, pictures: path.join(run, 'paste'), now, roots: [...new Set([real(home), real('/tmp')])] });
  }

  isSecret(p) {
    const [home] = this.roots;
    const rel = `${path.relative(home, p).toLowerCase()}/`;
    return within(p, home) && SECRET.some((s) => rel.startsWith(s.endsWith('/') ? s : `${s}/`));
  }

  /** The real place of a path as a person writes it: absolute, from `~`, or relative to `base`. Refused outside, and where there is a secret. */
  place(given, base = '') {
    const at = (p) => (p === '~' || p.startsWith('~/') ? path.join(this.home, p.slice(1)) : p);
    if (!given || /\u0000/.test(given + base)) throw badRequest('give a path');
    const p = path.resolve(at(base) || this.home, at(given));
    let found;
    try { found = fs.realpathSync(p); } catch (err) { throw refusal(err); }
    if (!this.roots.some((r) => within(found, r))) throw new Refusal('outside', 'only the files of the home folder and of /tmp are shown', 403);
    if (this.isSecret(found)) throw new Refusal('secret', 'this file has a key or a login: it is not shown', 403);
    return found;
  }

  typeOf(p, st) {
    if (st.isDirectory()) return { category: 'dir', mime: 'inode/directory' };
    return BY_END.get(path.extname(p).slice(1).toLowerCase()) || null;
  }

  about(p, st = fs.statSync(p)) {
    const kind = kindOf(st);
    let type = this.typeOf(p, st);
    if (!type && kind === 'file') { try { type = isBinary(head(p, Math.min(4096, st.size))) ? BINARY : PLAIN; } catch (_) {} }
    return { path: p, name: path.basename(p) || p, kind, size: kind === 'dir' ? 0 : st.size, modified_at: time(st.mtimeMs), ...(type || BINARY) };
  }

  stat(given, base) { return this.about(this.place(given, base)); }

  /** Folders first. A folder of any size takes no longer than NAMES of it. */
  list(given, base) {
    const dir = this.place(given, base);
    const names = [];
    let more = false;
    let open;
    try {
      open = fs.opendirSync(dir);
      for (let e = open.readSync(); e; e = open.readSync()) {
        if (names.length >= NAMES) { more = true; break; }
        const full = path.join(dir, e.name);
        names.push({ name: e.name, full, isDir: e.isDirectory() || (e.isSymbolicLink() && leadsToFolder(full)) });
      }
    } catch (err) { throw err.code === 'ENOTDIR' ? badRequest('it is not a folder') : refusal(err); } finally { open?.closeSync(); }
    names.sort((a, b) => b.isDir - a.isDir || a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: 'base' }));
    const entries = [];
    let i = 0;
    for (; i < names.length && entries.length < ENTRIES; i++) {
      const { name, full } = names[i];
      try {
        const st = fs.statSync(full);
        if (this.isSecret(fs.realpathSync(full))) continue;
        const kind = kindOf(st);
        entries.push({ name, path: full, kind, size: kind === 'dir' ? 0 : st.size, modified_at: time(st.mtimeMs), category: (this.typeOf(full, st) || (kind === 'file' ? PLAIN : BINARY)).category });
      } catch (_) {} // gone meanwhile, or a link to nothing
    }
    const up = path.dirname(dir);
    return { path: dir, parent: up !== dir && this.roots.some((r) => within(up, r)) ? up : null, entries, truncated: more || i < names.length };
  }

  text(given, base) {
    const o = this.file(this.place(given, base));
    let b;
    try { b = head(o.path, Math.min(o.size, TEXT_BYTES)); } catch (err) { throw refusal(err); }
    const binary = isBinary(b);
    return { ...o, content: binary ? '' : b.toString('utf8'), truncated: o.size > TEXT_BYTES, binary };
  }

  file(p) {
    const o = this.about(p);
    if (o.kind !== 'file') throw badRequest(o.kind === 'dir' ? 'it is a folder' : 'it is not a regular file');
    return o;
  }

  /** The files of a folder with these letters in their path, the shortest first: those git knows, or all of them where there is no git. */
  async find(base, letters) {
    const dir = this.place(base || '~');
    const listed = await new Promise((done) => { execFile('git', ['-C', dir, 'ls-files', '-co', '--exclude-standard'], { maxBuffer: 64 << 20, timeout: 5000 }, (err, out) => done(err ? null : out.split('\n').filter(Boolean))); });
    const q = letters.toLowerCase();
    return (listed || await walk(dir)).filter((f) => f.toLowerCase().includes(q)).sort((a, b) => a.length - b.length || a.localeCompare(b)).slice(0, FOUND);
  }

  /** Keeps a pasted picture, and only the last ones. */
  keep(b) {
    const [end] = PICTURE.find(([, at, hex]) => b.subarray(at, at + hex.length / 2).toString('hex') === hex) || [];
    if (!end || b.length < 12) throw new Refusal('not_a_picture', 'give a PNG, JPEG, WebP, GIF or BMP', 415);
    fs.mkdirSync(this.pictures, { recursive: true, mode: 0o700 });
    const name = `img-${new Date(this.now()).toTimeString().slice(0, 8).replace(/:/g, '')}-${randomBytes(3).toString('hex')}.${end}`;
    const file = path.join(this.pictures, name);
    fs.writeFileSync(file, b, { mode: 0o600 });
    const old = fs.readdirSync(this.pictures).filter((n) => n.startsWith('img-') && n !== name).map((n) => { const p = path.join(this.pictures, n); return { p, at: fs.statSync(p, { throwIfNoEntry: false })?.mtimeMs || 0 }; });
    for (const { p } of old.sort((x, y) => y.at - x.at).slice(PICTURES - 1)) fs.rmSync(p, { force: true });
    return { path: file };
  }

  /** The bytes of a file as an answer of HTTP: { status, headers, stream }. A page made by somebody else runs in a sandbox, with no way to the box. */
  bytes(p, { range = '', download = false } = {}) {
    const o = this.file(this.place(p));
    const page = o.category === 'html' || o.mime.startsWith('image/svg');
    const headers = {
      'Content-Type': o.mime, 'Accept-Ranges': 'bytes', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', 'X-Frame-Options': 'SAMEORIGIN',
      'Content-Security-Policy': download ? "default-src 'none'; sandbox" : page
        ? "sandbox allow-scripts; default-src 'none'; img-src * data: blob:; media-src * data: blob:; font-src * data:; style-src * 'unsafe-inline'; script-src * 'unsafe-inline' 'unsafe-eval'; frame-ancestors 'self'"
        : "frame-ancestors 'self'",
      ...(download ? { 'Content-Disposition': `attachment; filename*=UTF-8''${encodeURIComponent(o.name).replace(/['()*]/g, (c) => `%${c.charCodeAt(0).toString(16)}`)}` } : {}),
    };
    const [, a, z] = /^bytes=(\d*)-(\d*)$/.exec(range) || [];
    if (!o.size || (!a && !z)) return { status: 200, headers: { ...headers, 'Content-Length': o.size }, stream: () => fs.createReadStream(o.path) };
    const start = a ? Number(a) : Math.max(0, o.size - Number(z));
    const end = a && z ? Math.min(o.size - 1, Number(z)) : o.size - 1;
    if (start > end) return { status: 416, headers: { ...headers, 'Content-Range': `bytes */${o.size}`, 'Content-Length': 0 }, stream: null };
    return { status: 206, headers: { ...headers, 'Content-Range': `bytes ${start}-${end}/${o.size}`, 'Content-Length': end - start + 1 }, stream: () => fs.createReadStream(o.path, { start, end }) };
  }
}

async function walk(root) {
  const out = [];
  for (const queue = ['']; queue.length && out.length < WALKED;) {
    const dir = queue.shift();
    for (const f of await fs.promises.readdir(path.join(root, dir), { withFileTypes: true }).catch(() => [])) {
      if (f.name.startsWith('.') || f.name === 'node_modules') continue;
      if (f.isDirectory()) queue.push(path.join(dir, f.name)); else out.push(path.join(dir, f.name));
    }
  }
  return out;
}
