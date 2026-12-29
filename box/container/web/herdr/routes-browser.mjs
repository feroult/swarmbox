// The Browser page (/browser, docs/browser.md): the page itself, its size log, and the picture of a tab, /ws/browser/<tab>, piped to the DevTools of the
// box's Chromium. Its state, its tabs and what the agents did in it are the core's group `browser`, which the page asks (blocks.mjs).
//
// The pipe sends Chromium no Origin, Cookie or forwarded header: Chromium refuses a client with an Origin it was not told to allow, which keeps any
// web page off its DevTools port, and the Studio's own same-origin check (server.mjs) runs before this.

import net from 'node:net';
import path from 'node:path';
import { act, group } from './blocks.mjs';
import { PUBLIC_DIR, readBody, sendJson, servePage } from './http-utils.mjs';
import { clientOrigin, createSizeLog } from './size-log.mjs';

export const TARGET_RE = /^[A-Za-z0-9-]{8,64}$/;

// The size log of the Browser page (docs/browser.md, "When the page shows at the wrong size"): what each viewer saw change. server.mjs
// names its file; without one (the tests) nothing is written.
let sizeLog = () => {};
export function setBrowserSizeLog(file) { sizeLog = createSizeLog(file); }
const SIZE_EVENTS = new Set(['fit', 'change', 'refit', 'refitted']);
const SIZE_BATCH = 60;

// One entry of the page as the log keeps it: known events, short plain values (sizes, numbers), never an address or a text of a site.
export function sizeFields(entry) {
  if (!entry || !SIZE_EVENTS.has(entry.event) || !entry.fields || typeof entry.fields !== 'object') return null;
  const out = {};
  for (const [k, v] of Object.entries(entry.fields).slice(0, 24)) {
    if (/^[a-z]{1,12}$/.test(k) && /^[\w.@-]{1,40}$/.test(String(v))) out[k] = v;
  }
  return out;
}

export async function handleBrowserRoutes(req, res, url, pathname) {
  if (pathname === '/browser' && (req.method === 'GET' || req.method === 'HEAD')) {
    servePage(res, path.join(PUBLIC_DIR, 'browser.html')); // its script is named by its digest, as every page's is
    return true;
  }
  if (pathname === '/api/browser/size-log' && req.method === 'POST') {
    const body = await readBody(req);
    const { via, ua } = clientOrigin(req);
    for (const e of (Array.isArray(body.entries) ? body.entries : []).slice(0, SIZE_BATCH)) {
      const fields = sizeFields(e);
      if (fields) sizeLog(e.event, { ...fields, via, ua });
    }
    sendJson(res, 200, { ok: true });
    return true;
  }
  return false;
}

// The request line and headers Chromium gets for a page's websocket: the client's websocket headers, nothing that names the Studio.
export function upstreamRequest(rawHeaders, port, target) {
  const lines = [`GET /devtools/page/${target} HTTP/1.1`, `Host: 127.0.0.1:${port}`];
  for (let i = 0; i + 1 < rawHeaders.length; i += 2) {
    const k = String(rawHeaders[i]).toLowerCase();
    if (k === 'host' || k === 'origin' || k === 'cookie' || k === 'authorization' || k.startsWith('x-forwarded')
      || k.startsWith('cf-') || k === 'forwarded' || k === 'referer') continue;
    lines.push(`${rawHeaders[i]}: ${rawHeaders[i + 1]}`);
  }
  return lines.join('\r\n') + '\r\n\r\n';
}

// /ws/browser/<target>: true when this module took the socket (piped, or refused with an answer)
export function handleBrowserUpgrade(req, socket, head, url) {
  const m = /^\/ws\/browser\/([^/]+)$/.exec(url.pathname);
  if (!m) return false;
  const refuse = (line) => {
    if (!socket.destroyed) socket.end(`HTTP/1.1 ${line}\r\nConnection: close\r\n\r\n`);
  };
  if (!TARGET_RE.test(m[1])) { refuse('400 Bad Request'); return true; }
  (async () => {
    let st = await group('browser');
    if (!st.running) st = (await act('browser', 'start')).result; // somebody looks
    if (socket.destroyed) return;
    let piped = false;
    const up = net.connect(st.port, '127.0.0.1', () => {
      piped = true;
      up.write(upstreamRequest(req.rawHeaders, st.port, m[1]));
      if (head && head.length) up.write(head);
      up.pipe(socket);
      socket.pipe(up);
    });
    up.on('error', () => (piped ? socket.destroy() : refuse('502 Bad Gateway')));
    socket.on('error', () => up.destroy());
    socket.on('close', () => up.destroy());
    up.on('close', () => socket.destroy());
  })().catch(() => refuse('502 Bad Gateway'));
  return true;
}
