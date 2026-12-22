// Shared HTTP/security helpers, static/vendor file serving, image paste storage, and worktree target resolution.

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';
import { detectLocale, readLanguagePrefs } from './agent-language.mjs';
import { SB_RUN_DIR, terminalCwd } from './hc-client.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
export const PUBLIC_DIR = path.join(__dirname, 'public');
export const FONTS_DIR = path.join(__dirname, 'fonts');
export const NODE_MODULES = path.join(__dirname, 'node_modules');
export const VENDOR_DIR = path.join(__dirname, 'vendor');

// Local xterm.js, Mermaid & full JetBrains Mono + Noto Symbols + Nerd Font vendor bundles (zero CDN dependency)
export const VENDOR_ASSETS = new Map([
  ['/vendor/xterm.js', path.join(NODE_MODULES, '@xterm/xterm/lib/xterm.js')],
  ['/vendor/xterm.css', path.join(NODE_MODULES, '@xterm/xterm/css/xterm.css')],
  ['/vendor/addon-fit.js', path.join(NODE_MODULES, '@xterm/addon-fit/lib/addon-fit.js')],
  ['/vendor/addon-web-links.js', path.join(NODE_MODULES, '@xterm/addon-web-links/lib/addon-web-links.js')],
  ['/vendor/addon-canvas.js', path.join(NODE_MODULES, '@xterm/addon-canvas/lib/addon-canvas.js')],
  ['/vendor/addon-unicode11.js', path.join(NODE_MODULES, '@xterm/addon-unicode11/lib/addon-unicode11.js')],
  ['/vendor/mermaid.js', path.join(VENDOR_DIR, 'mermaid.min.js')],
  ['/vendor/fonts/JetBrainsMono-Regular.woff2', path.join(FONTS_DIR, 'JetBrainsMono-Regular.woff2')],
  ['/vendor/fonts/JetBrainsMono-SemiBold.woff2', path.join(FONTS_DIR, 'JetBrainsMono-SemiBold.woff2')],
  ['/vendor/fonts/JetBrainsMono-Bold.woff2', path.join(FONTS_DIR, 'JetBrainsMono-Bold.woff2')],
  ['/vendor/fonts/JetBrainsMono-Italic.woff2', path.join(FONTS_DIR, 'JetBrainsMono-Italic.woff2')],
  ['/vendor/fonts/noto-symbols-braille.woff2', path.join(NODE_MODULES, '@fontsource/noto-sans-symbols-2/files/noto-sans-symbols-2-braille-400-normal.woff2')],
  ['/vendor/fonts/noto-symbols-math.woff2', path.join(NODE_MODULES, '@fontsource/noto-sans-symbols-2/files/noto-sans-symbols-2-math-400-normal.woff2')],
  ['/vendor/fonts/noto-symbols.woff2', path.join(NODE_MODULES, '@fontsource/noto-sans-symbols-2/files/noto-sans-symbols-2-symbols-400-normal.woff2')],
  ['/vendor/fonts/nerd-symbols.woff2', path.join(NODE_MODULES, '@azurity/pure-nerd-font/PureNerdFont.woff2')],
]);

// The headers server.mjs sets on every answer of the Studio before any route runs (a preview's answer has its own:
// preview-proxy.mjs, which adds these only to the pages it writes itself).
// - No other origin may frame a page of the Studio: a click in a frame would press a button of the page.
// - Referrer-Policy: a link out of the Studio (a terminal URL, a preview opened in a tab) does not tell that site the Studio's
//   address or path; the Studio's own requests keep it.
// - Permissions-Policy: the Studio uses the microphone (voice) and nothing else that asks a permission, so the rest is shut for it
//   and every frame. Clipboard and fullscreen are left at their default (the Studio's own origin): naming them here would take away
//   what the Previews panel's iframe delegates to a preview with its allow attribute (index.html).
// - Cross-Origin-Opener-Policy: same-origin puts a page opened from another origin in its own browsing context group, so it can
//   never reach the Studio through window.opener. Every window.open and target=_blank of the Studio already says noopener, and the
//   panels talk with postMessage to their parent frame (not an opener), so nothing the Studio does relies on an opener.
export const STUDIO_FRAME = {
  'Content-Security-Policy': "frame-ancestors 'self'",
  'X-Frame-Options': 'SAMEORIGIN',
  'Referrer-Policy': 'same-origin',
  'Permissions-Policy': 'microphone=(self), camera=(), geolocation=(), payment=(), usb=(), serial=(), hid=(), bluetooth=(), '
    + 'midi=(), display-capture=(), magnetometer=(), gyroscope=(), accelerometer=(), browsing-topics=()',
  'Cross-Origin-Opener-Policy': 'same-origin',
};

export const SECURITY_HEADERS = {
  ...STUDIO_FRAME,
  'X-Content-Type-Options': 'nosniff',
};

// The policy of the Studio's own pages (/, /previews, /usage, /view: serveFile below gives it to every .html of public/). Every
// script is a file of the Studio (no inline script, no eval), and it adds only what the pages use:
// - connect-src: the Studio's API and its websockets, on the host the page was asked for ('self' alone does not cover ws:/wss:
//   in every browser);
// - img-src: data: and blob: for pasted images, icons and the viewer's previews;
// - media-src: the viewer's audio and video, served by the Studio (voice takes the microphone as a stream, which no policy names);
// - frame-src: the Studio's own panels (Previews, Usage, the viewer's PDF and HTML frames) and a shared preview, which is
//   another origin of the box chosen at run time (<name>.localhost at home, a name of the tunnel's domain), shown in a sandboxed
//   frame, so any web address;
// - style-src 'unsafe-inline': xterm, Mermaid and the Studio set inline styles.
// The 404 page (NOT_FOUND_CSP) and a raw file of the viewer (file-preview.mjs) have their own, stricter policies, and a preview's
// answer keeps its app's own (preview-proxy.mjs).
const HOST_RE = /^[a-z0-9.-]+(:\d{1,5})?$|^\[[0-9a-f:.]+\](:\d{1,5})?$/i;

export function studioPageCsp(hostHeader) {
  const host = String(hostHeader || '').trim();
  const ws = HOST_RE.test(host) ? ` ws://${host} wss://${host}` : '';
  return [
    "default-src 'self'",
    "script-src 'self'",
    "object-src 'none'",
    "base-uri 'none'",
    "form-action 'self'",
    "frame-ancestors 'self'",
    `connect-src 'self'${ws}`,
    "img-src 'self' data: blob:",
    "media-src 'self'",
    "frame-src 'self' http: https:",
    "style-src 'self' 'unsafe-inline'",
  ].join('; ');
}

// The answer to a path nothing serves. A browser that navigates (Accept: text/html) gets a small page in the Studio's colours with
// a way back, in the Studio's language; an API caller gets what it parses: JSON under /api/, plain text under /m/ (the mobile
// side's shut answer must look exactly like a missing file, routes-mobile.mjs) and for anything that does not ask for HTML.
const NOT_FOUND_WORDS = {
  'en-US': { title: 'Page not found', text: 'Nothing here answers to', back: 'Back to the Web Studio' },
  'pt-BR': { title: 'Página não encontrada', text: 'Nada aqui responde por', back: 'Voltar ao Web Studio' },
};
// Its own policy: no script, no request of any kind, only the inline style below.
const NOT_FOUND_CSP = "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'self'";

function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

function notFoundLocale(req) {
  const prefs = readLanguagePrefs();
  if (prefs.ui !== 'auto') return prefs.ui;
  return detectLocale(req.headers['accept-language']) || 'en-US';
}

export function notFoundPage(pathname, locale = 'en-US') {
  const w = NOT_FOUND_WORDS[locale] || NOT_FOUND_WORDS['en-US'];
  let shown = pathname; // as the person typed it (decoded), so it is escaped below and never markup
  try { shown = decodeURIComponent(pathname); } catch (_) {}
  return `<!doctype html>
<html lang="${locale}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="dark"><meta name="theme-color" content="#11111b"><title>${escapeHtml(w.title)} · SwarmBox</title>
<style>
*{box-sizing:border-box}
html,body{margin:0;min-height:100%;background:#11111b;color:#cdd6f4;font:15px/1.55 Inter,-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif}
body{display:flex;align-items:center;justify-content:center;min-height:100vh;padding:24px 16px}
main{width:100%;max-width:30rem;background:#181825;border:1px solid rgba(203,166,247,.14);border-radius:14px;padding:28px 24px}
.code{margin:0;color:#cba6f7;font:600 13px/1 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;letter-spacing:.12em}
h1{margin:10px 0 8px;font-size:1.35rem;line-height:1.3}
p{margin:0 0 22px;color:#a6adc8}
code{display:block;margin-top:6px;padding:8px 10px;background:#11111b;border-radius:8px;color:#cdd6f4;font:13px/1.4 ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;overflow-wrap:anywhere}
a{display:inline-block;padding:10px 16px;border-radius:10px;background:#8839ef;color:#fff;text-decoration:none;font-weight:600}
a:hover{background:#9a52f2}
a:focus-visible{outline:2px solid #f5c2e7;outline-offset:3px}
</style></head>
<body><main>
<p class="code">404</p>
<h1>${escapeHtml(w.title)}</h1>
<p>${escapeHtml(w.text)}<code>${escapeHtml(shown)}</code></p>
<a href="/">${escapeHtml(w.back)}</a>
</main></body></html>
`;
}

// Chosen on the raw path, before any decoding or dot-segment folding (as routes-mobile.mjs's isMobilePath): /m/v1/%2e%2e/api/x is
// a /m/ path, so it gets the missing-file answer, never the API's.
export function sendNotFound(req, res) {
  const headers = { ...SECURITY_HEADERS, 'Cache-Control': 'no-store' };
  const pathname = String(req.url || '/').split('?')[0];
  const api = pathname.startsWith('/api/') || pathname === '/api';
  const mobile = /^\/m(\/|$)/i.test(pathname); // the test of isMobilePath (routes-mobile.mjs imports this file, not the other way)
  if (api) return sendJson(res, 404, { error: 'not_found', message: 'no such route' });
  if (!mobile && /\btext\/html\b/i.test(String(req.headers.accept || ''))) {
    const body = notFoundPage(pathname, notFoundLocale(req));
    res.writeHead(404, { ...headers, 'Content-Security-Policy': NOT_FOUND_CSP, 'Content-Type': 'text/html; charset=utf-8',
      'Content-Length': Buffer.byteLength(body) });
    return res.end(req.method === 'HEAD' ? undefined : body);
  }
  res.writeHead(404, { ...headers, 'Content-Type': 'text/plain; charset=utf-8' });
  return res.end('Not found');
}

export const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.map': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.webmanifest': 'application/manifest+json',
  '.woff2': 'font/woff2',
};

export function checkSameOrigin(req) {
  const origin = req.headers.origin;
  if (!origin) return true;
  const host = (req.headers.host || '').trim().toLowerCase();
  if (!host) return false;
  try {
    return new URL(origin).host.toLowerCase() === host;
  } catch (_) {
    return false;
  }
}

export function isLoopbackAddress(addr) {
  const ip = String(addr || '').trim().toLowerCase();
  return ip === '127.0.0.1' || ip === '::1' || ip === '::ffff:127.0.0.1';
}

export function validateOpenUrl(raw) {
  if (typeof raw !== 'string') return null;
  const url = raw.trim();
  if (!url || url.length > 4096) return null;
  if (/[\x00-\x1f\x7f\s]/.test(url)) return null;
  try {
    const parsed = new URL(url);
    if ((parsed.protocol !== 'http:' && parsed.protocol !== 'https:') || !parsed.host) return null;
    return url;
  } catch (_) {
    return null;
  }
}

export function sendJson(res, code, data) {
  res.writeHead(code, {
    ...SECURITY_HEADERS,
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
  });
  res.end(JSON.stringify(data));
}

// A failure with its own status and `error` code: a route or readBody throws it, and the catch-all of http-routes.mjs answers
// {error, message} with that status instead of 500 internal.
export class ApiError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

// The reply body of a failed worktree command (runWorktreeCmd in pins-store.mjs): its code and message once, as {error, message},
// with the rest of what the script said (conflict files, the branch...). The script's own {err, msg} are those two again, left out.
export function worktreeErrorBody(err, fallbackCode) {
  const { err: _code, msg: _msg, ...data } = (err && err.data) || {};
  return { error: (err && err.code) || fallbackCode, message: err && err.message, ...data };
}

// A JSON body of at most `limit` bytes ({} when empty). Malformed JSON is 400 bad_json; a larger body is 413 too_large, and the
// rest of it is read and dropped, so the client gets that answer instead of a reset connection.
export function readBody(req, limit = 256 * 1024) {
  if (req.rawBody) {   // read already (box-actions.mjs)
    if (req.rawBody.length > limit) return Promise.reject(new ApiError(413, 'too_large', 'the body is too large'));
    try {
      return Promise.resolve(req.rawBody.length ? JSON.parse(req.rawBody.toString('utf8')) : {});
    } catch (_) {
      return Promise.reject(new ApiError(400, 'bad_json', 'invalid JSON body'));
    }
  }
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    let done = false;
    req.on('data', (c) => {
      if (done) return;
      size += c.length;
      if (size > limit) {
        done = true;
        reject(new ApiError(413, 'too_large', 'the body is too large'));
        req.resume();
      } else chunks.push(c);
    });
    req.on('end', () => {
      if (done) return;
      done = true;
      if (!size) return resolve({});
      try {
        resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
      } catch (e) {
        reject(new ApiError(400, 'bad_json', 'invalid JSON body'));
      }
    });
    req.on('error', (err) => {
      if (done) return;
      done = true;
      reject(err);
    });
  });
}

export const MAX_IMAGE_BYTES = 20 * 1024 * 1024;
const MAX_PASTED_IMAGES = 40;
// The largest message the Studio's websocket takes (server.mjs): what a browser sends there is typed or pasted input, and the
// largest paste the Studio accepts anywhere is an image (MAX_IMAGE_BYTES, by POST), so a text paste up to that size plus room
// for its framing passes. A larger frame closes that socket with 1009 (message too big); the server and every other socket stay.
export const WS_MAX_PAYLOAD = MAX_IMAGE_BYTES + 4 * 1024 * 1024;

export function detectImageFormat(buf) {
  if (!Buffer.isBuffer(buf) || buf.length < 12) return null;
  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (
    buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4e && buf[3] === 0x47 &&
    buf[4] === 0x0d && buf[5] === 0x0a && buf[6] === 0x1a && buf[7] === 0x0a
  ) return { ext: 'png', mime: 'image/png' };
  // JPEG: FF D8 FF
  if (buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) {
    return { ext: 'jpg', mime: 'image/jpeg' };
  }
  // GIF: GIF87a / GIF89a
  if (
    buf[0] === 0x47 && buf[1] === 0x49 && buf[2] === 0x46 && buf[3] === 0x38 &&
    (buf[4] === 0x37 || buf[4] === 0x39) && buf[5] === 0x61
  ) return { ext: 'gif', mime: 'image/gif' };
  // WebP: RIFF....WEBP
  if (
    buf[0] === 0x52 && buf[1] === 0x49 && buf[2] === 0x46 && buf[3] === 0x46 &&
    buf[8] === 0x57 && buf[9] === 0x45 && buf[10] === 0x42 && buf[11] === 0x50
  ) return { ext: 'webp', mime: 'image/webp' };
  // BMP: BM
  if (buf[0] === 0x42 && buf[1] === 0x4d) {
    return { ext: 'bmp', mime: 'image/bmp' };
  }
  return null;
}

export function readBinaryBody(req, limit = MAX_IMAGE_BYTES) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    let aborted = false;
    req.on('data', (chunk) => {
      if (aborted) return;
      total += chunk.length;
      if (total > limit) {
        aborted = true;
        const err = new Error('image exceeds 20 MB limit');
        err.status = 413;
        reject(err);
        req.resume();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      if (!aborted) resolve(Buffer.concat(chunks, total));
    });
    req.on('error', (err) => {
      if (!aborted) reject(err);
    });
  });
}

function pruneOldPastedImages(dir) {
  try {
    const entries = fs.readdirSync(dir)
      .filter((n) => n.startsWith('img-'))
      .map((name) => {
        const full = path.join(dir, name);
        let mtimeMs = 0;
        try { mtimeMs = fs.statSync(full).mtimeMs; } catch (_) {}
        return { full, mtimeMs };
      })
      .sort((a, b) => b.mtimeMs - a.mtimeMs);
    for (const old of entries.slice(MAX_PASTED_IMAGES)) {
      try { fs.unlinkSync(old.full); } catch (_) {}
    }
  } catch (_) {}
}

export function savePastedImage(buf, pasteDir = path.join(SB_RUN_DIR, 'paste')) {
  const fmt = detectImageFormat(buf);
  if (!fmt) return null;
  fs.mkdirSync(pasteDir, { recursive: true, mode: 0o700 });
  const now = new Date();
  const stamp = [
    String(now.getHours()).padStart(2, '0'),
    String(now.getMinutes()).padStart(2, '0'),
    String(now.getSeconds()).padStart(2, '0'),
  ].join('');
  const rand = crypto.randomBytes(2).toString('hex');
  const name = `img-${stamp}-${rand}.${fmt.ext}`;
  const filePath = path.join(pasteDir, name);
  fs.writeFileSync(filePath, buf, { mode: 0o600 });
  pruneOldPastedImages(pasteDir);
  return { path: filePath, name, bytes: buf.length, mime: fmt.mime };
}

// Static files over the tunnel: a strong ETag (the content's hash) and Last-Modified on each answer, so a reload asks "still this?"
// and gets a 304 with no body; text answers compressed (br, else gzip) when the browser accepts it. Only small metadata
// ({ mtimeMs, size, etag, lastModified }, bounded to STATIC_CACHE_MAX) is kept in RAM — file bodies and compressed bytes are
// streamed directly from disk (preferring fresh build-time .br/.gz sidecars, falling back to streaming zlib). Pages (.html) stay
// no-store (they name the scripts to load); vendor assets keep max-age; every other file is no-cache (revalidated each time).
const COMPRESSIBLE = new Set(['.js', '.mjs', '.css', '.html', '.svg', '.json', '.map']);
const MIN_COMPRESS_BYTES = 1024;
export const STATIC_CACHE_MAX = 256;
export const staticCache = new Map(); // filePath -> { mtimeMs, size, etag, lastModified }

function hashFile(filePath, cb) {
  const hash = crypto.createHash('sha256');
  const rs = fs.createReadStream(filePath);
  let done = false;
  const finish = (err, etag) => {
    if (done) return;
    done = true;
    cb(err, etag);
  };
  rs.on('data', (chunk) => hash.update(chunk));
  rs.on('error', (err) => finish(err));
  rs.on('end', () => finish(null, hash.digest('base64url').slice(0, 27)));
}

function staticEntry(filePath, cb) {
  fs.stat(filePath, (err, st) => {
    if (err || !st.isFile()) {
      staticCache.delete(filePath);
      return cb(null);
    }
    const hit = staticCache.get(filePath);
    if (hit && hit.mtimeMs === st.mtimeMs && hit.size === st.size) {
      staticCache.delete(filePath);
      staticCache.set(filePath, hit);
      return cb(hit);
    }
    hashFile(filePath, (err2, etag) => {
      if (err2) return cb(null);
      const entry = {
        mtimeMs: st.mtimeMs,
        size: st.size,
        etag,
        lastModified: new Date(Math.floor(st.mtimeMs / 1000) * 1000).toUTCString(),
      };
      staticCache.delete(filePath);
      if (staticCache.size >= STATIC_CACHE_MAX) {
        staticCache.delete(staticCache.keys().next().value);
      }
      staticCache.set(filePath, entry);
      cb(entry);
    });
  });
}

// The encoding to send: br when accepted, else gzip, else none ('identity'); an encoding given q=0 is refused.
function pickEncoding(acceptEncoding) {
  const accepted = new Set();
  for (const part of String(acceptEncoding || '').split(',')) {
    const [name, ...params] = part.trim().toLowerCase().split(';');
    const q = params.map((x) => x.trim()).find((x) => x.startsWith('q='));
    if (name && !(q && Number(q.slice(2)) === 0)) accepted.add(name);
  }
  if (accepted.has('br')) return 'br';
  if (accepted.has('gzip')) return 'gzip';
  return 'identity';
}

// Whether the browser's copy is still this file: If-None-Match wins over If-Modified-Since (RFC 9110 13.2.2).
function notModified(req, entry) {
  const inm = req && req.headers['if-none-match'];
  if (inm) {
    return inm.split(',').some((tag) => {
      const t = tag.trim().replace(/^W\//, '');
      return t === '*' || t.replace(/^"|"$/g, '').replace(/\.(br|gz)$/, '') === entry.etag;
    });
  }
  const ims = req && Date.parse(req.headers['if-modified-since'] || '');
  return Number.isFinite(ims) && Date.parse(entry.lastModified) <= ims;
}

function streamFile(res, filePath, headers, makeCompressor) {
  const rs = fs.createReadStream(filePath);
  let compressor = null;
  const cleanup = () => {
    if (!rs.destroyed) rs.destroy();
    if (compressor && !compressor.destroyed) compressor.destroy();
  };
  res.once('close', cleanup);
  rs.once('error', () => {
    cleanup();
    if (!res.headersSent) {
      res.writeHead(404, SECURITY_HEADERS);
      res.end('Not found');
    } else if (!res.destroyed) {
      res.destroy();
    }
  });
  rs.once('open', () => {
    if (res.destroyed || res.writableEnded) {
      cleanup();
      return;
    }
    if (makeCompressor) {
      compressor = makeCompressor();
      compressor.once('error', () => {
        cleanup();
        if (!res.destroyed) res.destroy();
      });
    }
    res.writeHead(200, headers);
    if (compressor) {
      rs.pipe(compressor).pipe(res);
    } else {
      rs.pipe(res);
    }
  });
}

// The entry scripts the image bundles into public/dist/ (npm run build): /app.js and /viewer.js are then one request each instead
// of one per module; a checkout without a build serves the modular source unchanged.
export const BUNDLED_ENTRIES = new Set(['/app.js', '/viewer.js', '/previews.js', '/browser.js']);

// The file a URL of public/ is served from: the bundle when there is one, else the file itself.
export function publicFile(pathname) {
  if (BUNDLED_ENTRIES.has(pathname)) {
    const bundled = path.join(PUBLIC_DIR, 'dist', pathname.slice(1));
    if (fs.existsSync(bundled)) return bundled;
  }
  return path.join(PUBLIC_DIR, pathname.replace(/^\/+/, ''));
}

// Pages name their own scripts and styles by the digest of what is served (src="/app.js?v=…"). The page itself is never cached
// (no-store) and always asked for again, but its scripts are only no-cache, and two things can hand back an old copy without
// asking: a tunnel in front of the box that rewrites no-cache into hours of caching, and a phone's browser bringing back a tab it
// had dropped (a history navigation may reuse cached files unchecked). The page was then new and its scripts old: the new
// labels showed as their raw keys (page.settings_all). A new script is now a new address.
const PAGE_ASSET = /\b(src|href)="(\/[\w./-]+\.(?:js|css))"/g;
const assetDigests = new Map(); // file -> { key, v }
const pageCache = new Map();    // page file -> { key, html, br, gzip }

function assetVersion(file) {
  let st;
  try { st = fs.statSync(file); } catch (_) { return ''; }
  if (!st.isFile()) return '';
  const key = `${st.mtimeMs}:${st.size}`;
  const hit = assetDigests.get(file);
  if (hit && hit.key === key) return hit.v;
  const v = crypto.createHash('sha256').update(fs.readFileSync(file)).digest('base64url').slice(0, 12);
  assetDigests.set(file, { key, v });
  return v;
}

// The page's HTML with each script and style of public/ named by its digest (a vendor file, served from elsewhere, is left as it is).
export function versionedPage(pageFile) {
  const html = fs.readFileSync(pageFile, 'utf8');
  const versions = new Map();
  for (const m of html.matchAll(PAGE_ASSET)) {
    if (!versions.has(m[2]) && !m[2].startsWith('/vendor/')) versions.set(m[2], assetVersion(publicFile(m[2])));
  }
  const key = html.length + ':' + crypto.createHash('sha256').update(html).digest('base64url') + ':' + [...versions.values()].join(',');
  const hit = pageCache.get(pageFile);
  if (hit && hit.key === key) return hit;
  const entry = { key, html: Buffer.from(html.replace(PAGE_ASSET, (all, attr, url) => (versions.get(url) ? `${attr}="${url}?v=${versions.get(url)}"` : all))) };
  pageCache.set(pageFile, entry);
  return entry;
}

// A page (.html): no-store, the Studio's CSP, its assets versioned (versionedPage), compressed as a static file is.
export function servePage(res, pageFile) {
  const req = res.req;
  let entry;
  try { entry = versionedPage(pageFile); } catch (_) {
    res.writeHead(404, SECURITY_HEADERS);
    res.end('Not found');
    return;
  }
  const headers = {
    ...SECURITY_HEADERS,
    'Content-Type': MIME['.html'],
    'Cache-Control': 'no-store',
    'Content-Security-Policy': studioPageCsp(req && req.headers.host),
    Vary: 'Accept-Encoding',
  };
  const encoding = entry.html.length >= MIN_COMPRESS_BYTES ? pickEncoding(req && req.headers['accept-encoding']) : 'identity';
  let body = entry.html;
  if (encoding !== 'identity') {
    entry[encoding] ||= encoding === 'br'
      ? zlib.brotliCompressSync(entry.html, { params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 6 } })
      : zlib.gzipSync(entry.html, { level: 6 });
    body = entry[encoding];
    headers['Content-Encoding'] = encoding;
  }
  headers['Content-Length'] = body.length;
  res.writeHead(200, headers);
  res.end(req && req.method === 'HEAD' ? undefined : body);
}

export function serveFile(res, filePath, cacheable = false) {
  const req = res.req;
  const ext = path.extname(filePath).toLowerCase();
  if (ext === '.html') return servePage(res, filePath);
  // Pre-compressed sidecars (.br / .gz) are internal transport variants, never served as direct paths.
  if (ext === '.br' || ext === '.gz') {
    res.writeHead(404, SECURITY_HEADERS);
    res.end('Not found');
    return;
  }
  staticEntry(filePath, (entry) => {
    if (res.destroyed || res.writableEnded) return;
    if (!entry) {
      res.writeHead(404, SECURITY_HEADERS);
      res.end('Not found');
      return;
    }
    const page = ext === '.html';
    const isHead = Boolean(req && req.method === 'HEAD');
    const headers = {
      ...SECURITY_HEADERS,
      'Content-Type': MIME[ext] || 'application/octet-stream',
      'Cache-Control': cacheable ? 'public, max-age=3600' : page ? 'no-store' : 'no-cache',
    };
    if (page) headers['Content-Security-Policy'] = studioPageCsp(req && req.headers.host);
    const compressible = COMPRESSIBLE.has(ext);
    if (compressible) headers.Vary = 'Accept-Encoding';
    const encoding = compressible && entry.size >= MIN_COMPRESS_BYTES
      ? pickEncoding(req && req.headers['accept-encoding'])
      : 'identity';
    if (!page) {
      headers.ETag = `"${entry.etag}${encoding === 'br' ? '.br' : encoding === 'gzip' ? '.gz' : ''}"`;
      headers['Last-Modified'] = entry.lastModified;
      if (notModified(req, entry)) {
        res.writeHead(304, headers);
        res.end();
        return;
      }
    }
    if (encoding === 'identity') {
      headers['Content-Length'] = entry.size;
      if (isHead) {
        res.writeHead(200, headers);
        res.end();
        return;
      }
      streamFile(res, filePath, headers, null);
      return;
    }
    headers['Content-Encoding'] = encoding;
    const sidecarPath = `${filePath}.${encoding === 'br' ? 'br' : 'gz'}`;
    fs.lstat(sidecarPath, (err, st) => {
      if (res.destroyed || res.writableEnded) return;
      if (!err && st.isFile() && st.mtimeMs >= entry.mtimeMs && st.size > 0) {
        headers['Content-Length'] = st.size;
        if (isHead) {
          res.writeHead(200, headers);
          res.end();
          return;
        }
        streamFile(res, sidecarPath, headers, null);
        return;
      }
      if (isHead) {
        res.writeHead(200, headers);
        res.end();
        return;
      }
      const makeCompressor = encoding === 'br'
        ? () => zlib.createBrotliCompress({
            params: {
              [zlib.constants.BROTLI_PARAM_QUALITY]: 4,
              [zlib.constants.BROTLI_PARAM_SIZE_HINT]: entry.size,
            },
          })
        : () => zlib.createGzip({ level: 6 });
      streamFile(res, filePath, headers, makeCompressor);
    });
  });
}

export function resolveWorktreeTarget(reqPath, tid, hc) {
  const explicit = String(reqPath || '');
  const terminal = tid ? hc.terminals.get(tid) : null;
  if (explicit) return { target: explicit, terminal };
  if (terminal) {
    return {
      target: (terminal.labels && terminal.labels['swarmbox.worktree']) || terminalCwd(terminal),
      terminal,
    };
  }
  return { target: '', terminal };
}
