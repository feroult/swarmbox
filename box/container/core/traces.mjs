// What the box and its clients write down of what they did, a file for each kind (<state>/traces/KIND.log), for who looks for what went wrong. One line for
// each thing, with the local time: 2026-12-02T23:05:01.123-03:00 attach term=t4z client=c1a2b3#4 want=180x50. A full file is kept once more, as KIND.log.1.
import fs from 'node:fs';
import path from 'node:path';

const MOST = 2 << 20;
const two = (n, w = 2) => String(n).padStart(w, '0');

function stamp(d) {
  const off = -d.getTimezoneOffset();
  const a = Math.abs(off);
  return `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}T${two(d.getHours())}:${two(d.getMinutes())}:${two(d.getSeconds())}.${two(d.getMilliseconds(), 3)}${off < 0 ? '-' : '+'}${two(Math.floor(a / 60))}:${two(a % 60)}`;
}
function value(v) {
  const s = String(v).replace(/[\u0000-\u001f\u007f]+/g, ' ');
  return s === '' || /[\s"=]/.test(s) ? JSON.stringify(s) : s;
}
export const lineOf = (event, fields = {}, at = new Date()) => [stamp(at), event, ...Object.entries(fields).filter(([, v]) => v !== undefined && v !== null && v !== '').map(([k, v]) => `${k}=${value(v)}`)].join(' ');

export class Traces {
  constructor({ dir, most = MOST, now = Date.now }) { Object.assign(this, { dir, most, now, sizes: new Map() }); }

  file(kind) { return path.join(this.dir, `${kind}.log`); }

  /** It never fails: a full disk must not stop a terminal. */
  write(kind, event, fields) { this.add(kind, [lineOf(event, fields, new Date(this.now()))]); }

  add(kind, lines) {
    const file = this.file(kind);
    const text = lines.map((l) => `${l}\n`).join('');
    const n = Buffer.byteLength(text);
    try {
      if (!this.sizes.has(kind)) { fs.mkdirSync(this.dir, { recursive: true, mode: 0o700 }); this.sizes.set(kind, fs.statSync(file, { throwIfNoEntry: false })?.size || 0); }
      if (this.sizes.get(kind) + n > this.most) { fs.rmSync(`${file}.1`, { force: true }); if (this.sizes.get(kind)) fs.renameSync(file, `${file}.1`); this.sizes.set(kind, 0); }
      fs.appendFileSync(file, text, { mode: 0o600 });
      this.sizes.set(kind, this.sizes.get(kind) + n);
    } catch (_) { this.sizes.delete(kind); }
  }
}

/** A browser in two words: "Chrome 131 macOS". */
export function browserOf(ua) {
  const s = String(ua || '');
  const [os = ''] = [[/iPhone|iPad/, 'iOS'], [/Android/, 'Android'], [/Mac OS X|Macintosh/, 'macOS'], [/Windows/, 'Windows'], [/Linux/, 'Linux']].filter(([re]) => re.test(s)).map(([, name]) => name);
  // CriOS is Chrome on an iPhone, which says neither Chrome/ nor Version/
  for (const [name, re] of [['Edge', /Edg(?:iOS|A)?\/(\d+)/], ['Chrome', /CriOS\/(\d+)/], ['Firefox', /Firefox\/(\d+)/], ['HeadlessChrome', /HeadlessChrome\/(\d+)/], ['Chrome', /Chrome\/(\d+)/], ['Safari', /Version\/(\d+).*Safari/]]) {
    const m = re.exec(s);
    if (m) return `${name} ${m[1]}${os && ` ${os}`}`;
  }
  return [s.slice(0, 40), os].filter(Boolean).join(' ');
}

/** Where a request came from, as the gateway and a tunnel before it say. */
export function originOf({ headers }) {
  const tunnel = headers['cf-connecting-ip'];
  return { via: tunnel ? 'tunnel' : 'direct', ip: tunnel || String(headers['x-forwarded-for'] || '').split(',')[0].trim() || headers['x-swarmbox-client'], ua: browserOf(headers['user-agent']) };
}
