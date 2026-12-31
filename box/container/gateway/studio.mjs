// The Web Studio as the box gives it: a folder of finished files, the same for everybody (web/build.mjs makes it). Nothing here knows what a
// page shows: it asks the APIs of the box for all of it, at this same address.
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { Refusal } from '../api/refusal.mjs';
import { PAGE_HEADERS, sendPage } from './page.mjs';

const TYPES = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8', '.js': 'application/javascript; charset=utf-8', '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml', '.png': 'image/png', '.webmanifest': 'application/manifest+json', '.woff2': 'font/woff2',
};
const ENCODINGS = [['br', '.br'], ['gzip', '.gz']]; // the best first
const ADDRESS = /^(?:\/(?!\.)[\w.-]+)+$/; // names of files, and never one that is hidden
const HOST = /^[a-z0-9.-]+(:\d{1,5})?$|^\[[0-9a-f:.]+\](:\d{1,5})?$/i;

// The microphone is for speech to text; nothing else that asks a person is used. Clipboard and fullscreen are not named: a preview in its frame has them.
const HEADERS = {
  ...PAGE_HEADERS,
  'Permissions-Policy': 'microphone=(self), camera=(), geolocation=(), payment=(), usb=(), serial=(), hid=(), bluetooth=(), '
    + 'midi=(), display-capture=(), magnetometer=(), gyroscope=(), accelerometer=(), browsing-topics=()',
};

/**
 * Every script is a file of the Studio. The rest is what its pages use: sockets at the host they were asked at ('self' does not cover them in every
 * browser), pictures made on the page, a preview in a frame (another origin, chosen while it runs), the styles that xterm and Mermaid write.
 */
export function policy(host = '') {
  const sockets = HOST.test(host) ? ` ws://${host} wss://${host}` : '';
  return ["default-src 'self'", "script-src 'self'", "object-src 'none'", "base-uri 'none'", "form-action 'self'", "frame-ancestors 'self'", `connect-src 'self'${sockets}`,
    "img-src 'self' data: blob:", "media-src 'self'", "frame-src 'self' http: https:", "style-src 'self' 'unsafe-inline'"].join('; ');
}

/** What a browser takes, of what there is: a name with q=0 is refused. */
function accepted(header = '') {
  const no = /;\s*q=0(\.0*)?\s*$/;
  return new Set(header.toLowerCase().split(',').filter((one) => !no.test(one)).map((one) => one.split(';')[0].trim()));
}

/** Is what the browser has still this one? A tag is worth more than a date (RFC 9110, 13.2.2). */
function same({ 'if-none-match': tags, 'if-modified-since': since }, { tag, at }) {
  if (tags) return tags.split(',').map((one) => one.trim().replace(/^W\//, '')).some((one) => one === '*' || one.replace(/(\.br|\.gz)?"$/, '"') === `"${tag}"`);
  return Date.parse(since) >= at;
}

const NAMED = /^\/[^?]+\.js\?v=([\w-]{12})$/; // a script as a page names it: by the first of its hash (web/build.mjs)
const RENEW_MS = 30000;

/**
 * What a page of another version gets for its script. A telephone brings back a page it had, and today's script over yesterday's page dies on
 * the first button that is not there: a Studio that is drawn and answers no touch. So the page is asked for again. One that comes back as old
 * (something on the way keeps it), or that cannot remember it was asked, runs the script there is.
 */
export const renewal = (address) => `(() => {
  if (window.swarmboxRenewing) return;
  try {
    const key = 'swarmbox.renewed', last = Number(sessionStorage.getItem(key)), now = Date.now();
    if (!(Math.abs(now - last) < ${RENEW_MS})) {
      sessionStorage.setItem(key, String(now));
      window.swarmboxRenewing = true;
      location.reload();
      return;
    }
  } catch (_) { /* no storage: never a loop */ }
  import(${JSON.stringify(address)});
})();
`;

/** `dir`: the folder, null with the Web Studio off. `give(req, res)` answers whatever is not of an API. */
export function createStudio({ dir }) {
  const known = new Map(); // file -> { key, tag, at, size }: a folder of the image, so there are as many as its files

  async function about(file) {
    const st = await fs.promises.stat(file).catch(() => null);
    if (!st || !st.isFile()) return null;
    const key = `${st.mtimeMs}:${st.size}`;
    const had = known.get(file);
    if (had && had.key === key) return had;
    const now = { key, size: st.size, at: Math.floor(st.mtimeMs / 1000) * 1000, tag: createHash('sha256').update(await fs.promises.readFile(file)).digest('base64url').slice(0, 27) };
    known.set(file, now);
    return now;
  }

  /** An address is a file, or a page without its .html. */
  async function found(address) {
    const at = address === '/' ? '/index.html' : address === '/favicon.ico' ? '/favicon.svg' : address;
    if (!ADDRESS.test(at) || at.endsWith('.br') || at.endsWith('.gz')) return null;
    for (const name of path.extname(at) ? [at] : [`${at}.html`]) {
      const file = path.join(dir, name);
      const it = await about(file);
      if (it) return { file, ...it };
    }
    return null;
  }

  async function send(req, res, it, status = 200) {
    const type = path.extname(it.file);
    const page = type === '.html';
    const headers = { ...HEADERS, 'Content-Type': TYPES[type] || 'application/octet-stream', 'Cache-Control': page ? 'no-store' : req.url.startsWith('/vendor/') ? 'public, max-age=3600' : 'no-cache' };
    if (page) headers['Content-Security-Policy'] = policy(req.headers.host);
    let { file, size } = it;
    let packed = '';
    const takes = accepted(req.headers['accept-encoding']);
    for (const [name, end] of ENCODINGS) {
      const other = await about(file + end);
      if (!other) continue;
      headers.Vary = 'Accept-Encoding';
      if (packed || !takes.has(name)) continue;
      packed = end;
      headers['Content-Encoding'] = name;
      size = other.size;
    }
    file += packed;
    if (!page) {
      Object.assign(headers, { ETag: `"${it.tag}${packed}"`, 'Last-Modified': new Date(it.at).toUTCString() });
      if (same(req.headers, it)) { res.writeHead(304, headers); res.end(); return; }
    }
    res.writeHead(status, { ...headers, 'Content-Length': size });
    if (req.method === 'HEAD') { res.end(); return; }
    const from = fs.createReadStream(file);
    from.on('error', () => res.destroy());
    res.on('close', () => from.destroy());
    from.pipe(res);
  }

  return {
    async give(req, res) {
      const person = /\btext\/html\b/.test(req.headers.accept || '');
      const reads = req.method === 'GET' || req.method === 'HEAD';
      if (dir && reads) {
        const it = await found(req.url.split('?')[0]);
        const asked = it && NAMED.exec(req.url);
        if (asked && !it.tag.startsWith(asked[1])) {
          const body = renewal(req.url.split('?')[0]);
          res.writeHead(200, { ...HEADERS, 'Content-Type': TYPES['.js'], 'Cache-Control': 'no-store', 'Content-Length': Buffer.byteLength(body) });
          return res.end(req.method === 'HEAD' ? undefined : body);
        }
        if (it) return send(req, res, it);
        const lost = person && await found('/not-found');
        if (lost) return send(req, res, lost, 404);
      }
      if (person && !dir) return sendPage(res, 404, 'The Web Studio is off', 'This box gives its APIs only. <code>swarmbox config set WEB 1</code> and <code>swarmbox reset</code>, on its host, turn it on.');
      throw new Refusal('not_found', 'no such address', 404);
    },
  };
}
