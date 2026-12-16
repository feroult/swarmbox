// The terminal size log (pty-size.log in the box's state folder): who attached to which terminal, from where, at what size,
// who took the size of the PTY and what it changed to, who left. A PTY has one size for all its clients, so when a window
// shows the wrong number of columns this log says which client set it. One line per event, local time with its offset:
//   2026-12-02T23:05:01.123-03:00 attach term=t4z client=c1a2b3#4 want=180x50 pty=58x40->180x50 owner=yes clients=2 ...
// It grows to `maxBytes` and then moves to pty-size.log.1 (one old file kept).

import fs from 'node:fs';
import path from 'node:path';

function localStamp(d = new Date()) {
  const pad = (n, w = 2) => String(n).padStart(w, '0');
  const off = -d.getTimezoneOffset();
  const sign = off >= 0 ? '+' : '-';
  const a = Math.abs(off);
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}:`
    + `${pad(d.getSeconds())}.${pad(d.getMilliseconds(), 3)}${sign}${pad(Math.floor(a / 60))}:${pad(a % 60)}`;
}

function fieldValue(v) {
  const s = String(v).replace(/[\r\n\t]+/g, ' ');
  return /[\s"=]/.test(s) || s === '' ? JSON.stringify(s) : s;
}

export function formatSizeLine(event, fields = {}, when = new Date()) {
  const parts = [localStamp(when), event];
  for (const [k, v] of Object.entries(fields)) {
    if (v === undefined || v === null || v === '') continue;
    parts.push(`${k}=${fieldValue(v)}`);
  }
  return parts.join(' ');
}

// createSizeLog(file): log(event, fields); a no-op without a file, and it never throws (a full disk must not break a terminal).
export function createSizeLog(file, { maxBytes = 2 * 1024 * 1024 } = {}) {
  if (!file) return () => {};
  let size = -1;
  return function log(event, fields) {
    try {
      const line = formatSizeLine(event, fields) + '\n';
      if (size < 0) {
        fs.mkdirSync(path.dirname(file), { recursive: true });
        try { size = fs.statSync(file).size; } catch (_) { size = 0; }
      }
      if (size + line.length > maxBytes) {
        try { fs.renameSync(file, `${file}.1`); } catch (_) {}
        size = 0;
      }
      fs.appendFileSync(file, line);
      size += Buffer.byteLength(line);
    } catch (_) {}
  };
}

// The short user agent of a browser: "Chrome 131 macOS". Enough to tell the Mac from the phone; not the whole string.
export function shortAgent(ua) {
  const s = String(ua || '');
  if (!s) return '';
  const os = /iPhone|iPad/.test(s) ? 'iOS' : /Android/.test(s) ? 'Android' : /Mac OS X|Macintosh/.test(s) ? 'macOS'
    : /Windows/.test(s) ? 'Windows' : /Linux/.test(s) ? 'Linux' : '';
  const b = /Edg(?:iOS|A)?\/(\d+)/.exec(s) ? ['Edge', /Edg(?:iOS|A)?\/(\d+)/.exec(s)[1]]
    : /CriOS\/(\d+)/.exec(s) ? ['Chrome', /CriOS\/(\d+)/.exec(s)[1]]   // Chrome on an iPhone: WebKit inside, no "Chrome/" in its string
    : /Firefox\/(\d+)/.exec(s) ? ['Firefox', /Firefox\/(\d+)/.exec(s)[1]]
    : /(?:HeadlessChrome|Chrome)\/(\d+)/.exec(s) ? [/HeadlessChrome/.test(s) ? 'HeadlessChrome' : 'Chrome', /(?:HeadlessChrome|Chrome)\/(\d+)/.exec(s)[1]]
    : /Version\/(\d+).*Safari/.exec(s) ? ['Safari', /Version\/(\d+)/.exec(s)[1]]
    : null;
  return [b ? `${b[0]} ${b[1]}` : s.slice(0, 40), os].filter(Boolean).join(' ');
}

// Where a connection came from: the address Cloudflare saw (through the tunnel), else the socket's own address.
export function clientOrigin(req) {
  if (!req) return {};
  const h = req.headers || {};
  const cf = typeof h['cf-connecting-ip'] === 'string' ? h['cf-connecting-ip'] : '';
  const xff = typeof h['x-forwarded-for'] === 'string' ? h['x-forwarded-for'].split(',')[0].trim() : '';
  const sock = req.socket && req.socket.remoteAddress ? String(req.socket.remoteAddress).replace(/^::ffff:/, '') : '';
  return {
    via: cf ? 'tunnel' : 'direct',
    ip: cf || xff || sock,
    ua: shortAgent(h['user-agent']),
  };
}
