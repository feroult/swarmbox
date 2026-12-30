// Previews: a port of the box, reached through the web port by its own name (docs/previews.md).
//
//   http://3030.localhost:7681          (at home: browsers resolve *.localhost to the loopback)
//   https://3030.example.com            (the tunnel: `swarmbox remote setup --previews` routes *.example.com to the web port)
//   https://hello.example.com           (the name given with `swarmbox preview share 3030 --name hello`)
//   https://3030-mybox.example.com      (flat, opt-in: one wildcard level for a Studio at mybox.example.com)
//   https://hello-mybox.example.com     (flat, by name)
//
// A request whose Host is <N>.<parent> never reaches a route of the Studio: it is proxied to 127.0.0.1:<N>
// when the port is shared and the parent is `localhost` or a domain of the previews, and refused otherwise. A request whose first
// label is the name of a shared port is proxied to it; any other name is the Studio's, as are the hosts the pages of the box are
// reached at, which no preview can take. A preview is
// another origin than the Studio, so its scripts cannot call the APIs of the box with the Studio's origin, nor open its websockets.
//
// Two paths of a served preview are the box's, not its app's, for the login that may stand in front of the box (Cloudflare Access, a
// cloud's own), which is kept per address and which no frame can show (web/app/preview-signin.js):
//   /__swarmbox/frame                 a page that tells the Studio framing it that this address answers in a frame
//   /__swarmbox/return?studio=<host>  back to the Studio at <host>, one that may frame this preview: the window came here to sign in
//
// The page of an addon may have a door of its own behind that login (`door` in the routes). Who asks for its first page and is not let in yet gets its link for one device: whoever reaches a
// preview reaches the Studio too, which can do more.
//
// What is shared, and under which names and domains, is the core's to say (routes.mjs).
//
// Flat previews (opt-in): a Studio host S = <label>.<parent> in the `flat` list of the routes also answers <N>-<label>.<parent> and <name>-<label>.<parent>: one level below
// the parent, so one wildcard certificate (*.<parent>) covers the Studio and its previews. The preview part is what comes before
// the last -<label>; the parent and the label are compared exactly. A flat host is a Studio host too (never a preview, and it may
// frame its previews). A host of that shape whose preview part is not a registered port or name is refused, never the Studio's.

import crypto from 'node:crypto';
import http from 'node:http';
import { HOP_BY_HOP, join } from './blocks.mjs';
import { escapeHtml, sendPage } from './page.mjs';

const PORT_LABEL_RE = /^(\d{1,5})$/;
const FLAT_PORT_RE = /^[1-9]\d{0,4}$/;
// A name of a preview: one part of an address that is not a port.
const NAME_LABEL_RE = /^[a-z](?:[a-z0-9-]{0,38}[a-z0-9])?$/;

function splitHost(hostHeader) {
  const raw = String(hostHeader || '').trim().toLowerCase();
  if (!raw || raw.startsWith('[')) return null;
  const host = raw.replace(/:\d+$/, '').replace(/\.$/, '');
  if (/^[\d.]+$/.test(host)) return null;               // an IPv4 address (127.0.0.1:7681) is the Studio, never port 127
  const dot = host.indexOf('.');
  if (dot <= 0 || dot === host.length - 1) return null;
  return { label: host.slice(0, dot), parent: host.slice(dot + 1), host };
}

// parsePreviewHost('3030.example.com:443') -> { port: 3030, parent: 'example.com', host: '3030.example.com' }, else null. A name
// (hello.example.com) is matched against the routes by match().
export function parsePreviewHost(hostHeader) {
  const h = splitHost(hostHeader);
  if (!h) return null;
  const m = PORT_LABEL_RE.exec(h.label);
  if (!m) return null;
  const port = Number(m[1]);
  if (!Number.isInteger(port) || port < 1 || port > 65535 || String(port) !== m[1]) return null;
  return { port, parent: h.parent, host: h.host };
}

// parseFlatHost('3030-mybox.example.com', reg) with mybox.example.com a flat Studio host -> { port: 3030, parent: 'example.com',
// host, studio: 'mybox.example.com' }; 'hello-mybox.example.com' -> { port, name: 'hello', ... } when hello is shared, else
// { name: 'hello', ... } with no port (a preview name nothing has: refused). null when the host is not of that shape: another parent
// (3030-mybox.example.com.evil.org), another label (3030-myboxx.example.com), the Studio host itself (mybox.example.com).
export function parseFlatHost(hostHeader, reg) {
  const h = splitHost(hostHeader);
  if (!h || !reg.flat) return null;
  let best = null;
  for (const [studioHost, f] of reg.flat) {
    if (f.parent !== h.parent || h.label.length <= f.label.length + 1 || !h.label.endsWith(`-${f.label}`)) continue;
    if (!best || f.label.length > best.f.label.length) best = { studioHost, f };
  }
  if (!best) return null;
  const part = h.label.slice(0, h.label.length - best.f.label.length - 1);
  const base = { parent: h.parent, host: h.host, studio: best.studioHost };
  if (FLAT_PORT_RE.test(part)) {
    const port = Number(part);
    if (port <= 65535) return { port, ...base };
  }
  if (NAME_LABEL_RE.test(part) && reg.names.has(part)) return { port: reg.names.get(part), name: part, ...base };
  return { name: part, ...base };
}

// The Cloudflare Access login is the box's, not the app's: neither its cookie nor its assertion goes to the preview.
function stripAccessCookie(value) {
  const kept = String(value || '').split(';').map((s) => s.trim()).filter((s) => s && !/^CF_Authorization=/i.test(s));
  return kept.join('; ');
}

function rewriteOriginLike(value, publicOrigins, upstream) {
  if (typeof value !== 'string') return value;
  for (const o of publicOrigins) {
    if (value === o) return upstream;
    if (value.startsWith(o + '/')) return upstream + value.slice(o.length);
  }
  return value;
}

// The headers sent to the app: Host, Origin and Referer name 127.0.0.1:<port> (what a dev server allows by default: Vite's
// allowedHosts, Flutter's web server), the public name goes in X-Forwarded-Host.
export function upstreamHeaders(req, match, { keepUpgrade = false } = {}) {
  const upstream = `http://127.0.0.1:${match.port}`;
  const fwdProto = String(req.headers['x-forwarded-proto'] || '').split(',')[0].trim() || (req.socket && req.socket.encrypted ? 'https' : 'http');
  const publicHost = String(req.headers.host || match.host);
  const publicOrigins = [`http://${publicHost}`, `https://${publicHost}`];
  const out = {};
  for (const [name, value] of Object.entries(req.headers)) {
    const k = name.toLowerCase();
    if (HOP_BY_HOP.has(k) && !(keepUpgrade && (k === 'connection' || k === 'upgrade'))) continue;
    if (k === 'host' || k === 'cf-access-jwt-assertion' || k.startsWith('x-forwarded-')) continue;
    if (k === 'cookie') {
      const c = stripAccessCookie(value);
      if (c) out.cookie = c;
      continue;
    }
    if (k === 'origin' || k === 'referer') {
      out[k] = rewriteOriginLike(value, publicOrigins, upstream);
      continue;
    }
    out[k] = value;
  }
  out.host = `127.0.0.1:${match.port}`;
  out['x-forwarded-host'] = publicHost;
  out['x-forwarded-proto'] = fwdProto;
  const remote = req.socket && req.socket.remoteAddress;
  const prior = req.headers['x-forwarded-for'];
  out['x-forwarded-for'] = [prior, remote].filter(Boolean).join(', ');
  return out;
}

// Who may frame what (the web server decides it for every answer it gives; nothing in front of it changes that):
// - a page of the Studio: the Studio only (the Studio says it on each of its answers);
// - a preview: itself and the Studio, whose Previews panel shows it (studioFrameOrigins). At home a preview is
//   <name>.localhost:<web port>, so the Studio is localhost or 127.0.0.1 on that port; through the tunnel, the hosts of
//   the routes. With none told, only the preview itself.
const HOST_RE = /^[a-z0-9-]+(?:\.[a-z0-9-]+)+$/;

function hostAndPort(hostHeader) {
  const m = /^([^:]*)(?::(\d{1,5}))?$/.exec(String(hostHeader || '').trim().toLowerCase().replace(/\.$/, ''));
  return m ? { host: m[1].replace(/\.$/, ''), port: m[2] || '' } : { host: '', port: '' };
}

export function studioFrameOrigins(hostHeader, match, reg) {
  if (match.parent === 'localhost') {
    const { port } = hostAndPort(hostHeader);
    const p = port ? `:${port}` : '';
    return [`http://localhost${p}`, `http://127.0.0.1${p}`];
  }
  return [...(reg.studio || [])].filter((h) => HOST_RE.test(h)).slice(0, 8).map((h) => `https://${h}`);
}

// The headers of a preview's answer: the app's own, with one more Content-Security-Policy beside the app's (a browser applies
// each one) that names who may frame it.
export function withPreviewFrame(headers, origins) {
  const csp = ["frame-ancestors 'self'"].concat(origins).join(' ');
  const prior = headers['content-security-policy'];
  return { ...headers, 'content-security-policy': prior === undefined ? csp : [].concat(prior, csp) };
}

// A redirect to the app's own loopback address is made relative, so it stays on the public name.
export function rewriteLocation(location, port) {
  if (typeof location !== 'string') return location;
  for (const h of [`127.0.0.1:${port}`, `localhost:${port}`]) {
    for (const scheme of ['http://', 'https://']) {
      const o = scheme + h;
      if (location === o) return '/';
      if (location.startsWith(o + '/') || location.startsWith(o + '?')) return location.slice(o.length);
    }
  }
  return location;
}

export const FRAME_PATH = '/__swarmbox/frame';
export const RETURN_PATH = '/__swarmbox/return';
// It says nothing but that it is there, and only the Studio may frame it (frame-ancestors): any parent may hear it.
const FRAME_SCRIPT = "parent.postMessage({ type: 'swarmbox:preview-frame' }, '*')";
const FRAME_BODY = `<!doctype html><meta charset="utf-8"><title>SwarmBox</title><script>${FRAME_SCRIPT}</script>`;
const FRAME_SCRIPT_HASH = crypto.createHash('sha256').update(FRAME_SCRIPT).digest('base64');

// answerOwnPath(req, res, origins): whether the request was one of the box's two paths of a preview, now answered. `origins` are the
// Studios that may frame it, and the only places the return goes to.
function answerOwnPath(req, res, origins) {
  if (req.method !== 'GET' && req.method !== 'HEAD') return false;
  const q = req.url.indexOf('?');
  const pathname = q < 0 ? req.url : req.url.slice(0, q);
  if (pathname === FRAME_PATH) {
    res.writeHead(200, {
      'Content-Type': 'text/html; charset=utf-8',
      'Content-Length': Buffer.byteLength(FRAME_BODY),
      'Content-Security-Policy': [`default-src 'none'; script-src 'sha256-${FRAME_SCRIPT_HASH}'; base-uri 'none'; form-action 'none'; frame-ancestors 'self'`]
        .concat(origins).join(' '),
      'Cache-Control': 'no-store',
      'X-Content-Type-Options': 'nosniff',
    });
    res.end(req.method === 'HEAD' ? undefined : FRAME_BODY);
    return true;
  }
  if (pathname === RETURN_PATH) {
    const host = new URLSearchParams(q < 0 ? '' : req.url.slice(q)).get('studio') || '';
    const studio = origins.find((o) => new URL(o).host === host.toLowerCase());
    if (!studio) {
      sendPage(res, 404, 'Unknown Studio', 'This address goes back to the Web Studio of this box only. Open the Studio again and choose the preview there.');
      return true;
    }
    res.writeHead(302, { Location: `${studio}/?preview=signed-in`, 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer', 'Content-Length': 0 });
    res.end();
    return true;
  }
  return false;
}

// Whether a person opens a page: a page of another place that only asks (fetch, an image, a frame) does not.
const opensPage = ({ method, headers: h }) => method === 'GET' && (h['sec-fetch-mode'] ? h['sec-fetch-mode'] === 'navigate' && h['sec-fetch-dest'] === 'document' : /\btext\/html\b/.test(h.accept || ''));
const DOOR_MS = 3000;

/** Whether the page on `port` says at its `door` that who sends `cookie` is not let in. Anything else there says no. */
function shut(port, door, cookie) {
  return new Promise((resolve) => {
    const req = http.get({ host: '127.0.0.1', port, path: door.path, timeout: DOOR_MS, headers: cookie ? { cookie } : {} }, (res) => {
      let text = '';
      res.setEncoding('utf8').on('data', (d) => { text += d; if (text.length > 1 << 16) req.destroy(); });
      res.on('error', () => resolve(false)).on('end', () => {
        try { resolve(JSON.parse(text)[door.field] === false); } catch (_) { resolve(false); }
      });
    });
    req.on('timeout', () => req.destroy()).on('error', () => resolve(false)).on('close', () => resolve(false));
  });
}

function code(s) {
  return `<code>${escapeHtml(s)}</code>`;
}

// How long a preview's app has: to accept the connection, then to send its response's headers (a dev server's first compile can
// take a while). Once the headers arrive, an open response (server-sent events, a long poll) has no cutoff.
export const CONNECT_TIMEOUT_MS = 10000;
export const HEADER_TIMEOUT_MS = 60000;

// `link(addon)` gives the address that lets one device in the page of that addon.
// createPreviewProxy({ routes, reservedPorts, link }): { find(req), handleRequest(req, res, m), handleUpgrade(req, socket, head, m) }.
// find() answers null for a request of the Studio, { ok: true, port, host } for a preview it serves, { ok: false, ... } for a
// preview name it refuses (the Studio never answers it). `routes`: routes.mjs.
export function createPreviewProxy(options = {}) {
  const { routes, link = null } = options;
  const reserved = new Set((options.reservedPorts || []).map(Number));
  const connectTimeoutMs = options.connectTimeoutMs || CONNECT_TIMEOUT_MS;
  const headerTimeoutMs = options.headerTimeoutMs || HEADER_TIMEOUT_MS;

  // A name is a preview's only when its port is shared, and never on a host of the Studio: anything else is the Studio's.
  function matchName(h, reg) {
    if (!reg.names.has(h.label) || reg.studio.has(h.host) || !reg.domains.has(h.parent)) return null;
    return { port: reg.names.get(h.label), parent: h.parent, host: h.host, name: h.label };
  }

  function match(req, reg) {
    const flat = parseFlatHost(req.headers.host, reg);
    if (flat) {
      if (flat.port === undefined) return { ok: false, reason: 'name', ...flat };
      if (reserved.has(flat.port)) return { ok: false, reason: 'reserved', ...flat };
      if (!reg.ports.has(flat.port)) return { ok: false, reason: 'unshared', ...flat };
      return { ok: true, ...flat };
    }
    const parsed = parsePreviewHost(req.headers.host) || matchName(splitHost(req.headers.host), reg);
    if (!parsed || reg.studio.has(parsed.host)) return null;
    if (!reg.domains.has(parsed.parent)) return { ok: false, reason: 'domain', ...parsed };
    if (reserved.has(parsed.port)) return { ok: false, reason: 'reserved', ...parsed };
    if (!reg.ports.has(parsed.port)) return { ok: false, reason: 'unshared', ...parsed };
    return { ok: true, ...parsed };
  }

  async function find(req) {
    const h = splitHost(req.headers.host);
    if (!h) return null;    // localhost:7681, 127.0.0.1:7681: the Studio
    const reg = routes.now();
    const m = match(req, reg);
    // Not known: it may have been shared a moment ago. A name of a preview domain that nobody has is the Studio's only when it still is after that.
    if (m ? m.ok || m.reason === 'reserved' : reg.studio.has(h.host) || (routes.known() && !reg.domains.has(h.parent))) return m;
    await routes.read();
    const again = match(req, routes.now());
    return again && !again.ok && again.reason !== 'reserved' && !routes.known() ? { ...again, reason: 'starting' } : again;
  }

  function refuse(res, m) {
    if (m.reason === 'starting') {
      return sendPage(res, 503, 'The box is starting', 'It does not know its previews yet. This page opens by itself in a moment.', { again: 2 });
    }
    if (m.reason === 'name') {
      return sendPage(res, 404, `${m.name} is not shared`,
        `No port of the box is shared by the name ${code(m.name)}. Inside the box: ${code(`swarmbox preview share <port> --name ${m.name}`)}`);
    }
    if (m.reason === 'domain') {
      return sendPage(res, 404, 'Unknown preview domain',
        `${code(m.parent)} is not a preview domain of this box. Inside the box: ${code(`swarmbox preview domain add ${m.parent}`)}`);
    }
    if (m.reason === 'reserved') {
      return sendPage(res, 403, 'Not a preview', `Port ${m.port} is the web port of the box itself and is never shared as a preview.`);
    }
    return sendPage(res, 404, `Port ${m.port} is not shared`,
      `Nothing is shared on port ${m.port}. Inside the box: ${code(`swarmbox preview share ${m.port}`)} (the server must listen on ${code(`127.0.0.1:${m.port}`)}).`);
  }

  /** The first page of an addon for who is not let in yet: its link, at the address that was asked. With no link its own page comes, which asks for one. */
  async function letIn(req, res, m, door) {
    if (await shut(m.port, door, stripAccessCookie(req.headers.cookie))) {
      const at = await link(door.addon).then((to) => new URL(to), () => null);
      if (at) {
        res.writeHead(302, { Location: `${at.pathname}${at.search}${at.hash}`, 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer', 'Content-Length': 0 });
        res.end();
        return;
      }
    }
    if (!res.destroyed) proxied(req, res, m);
  }

  function handleRequest(req, res, m) {
    const door = m.ok && link && req.url === '/' && opensPage(req) ? routes.now().doors.get(m.port) : null;
    if (door) return letIn(req, res, m, door);
    return proxied(req, res, m);
  }

  function proxied(req, res, m) {
    if (!m.ok) return refuse(res, m);
    if (req.url.startsWith('/__swarmbox/') && answerOwnPath(req, res, studioFrameOrigins(req.headers.host, m, routes.now()))) return;
    const up = http.request({
      host: '127.0.0.1',
      port: m.port,
      method: req.method,
      path: req.url,
      headers: upstreamHeaders(req, m),
    });
    let answered = false;
    let slow = false;
    let timer = setTimeout(() => up.destroy(new Error('connect timeout')), connectTimeoutMs);
    const waitForHeaders = () => {
      clearTimeout(timer);
      timer = setTimeout(() => { slow = true; up.destroy(new Error('header timeout')); }, headerTimeoutMs);
    };
    up.on('socket', (sock) => {
      if (sock.connecting) sock.once('connect', waitForHeaders);
      else waitForHeaders();
    });
    up.on('close', () => clearTimeout(timer));
    up.on('response', (upRes) => {
      answered = true;
      clearTimeout(timer);
      const headers = {};
      for (const [k, v] of Object.entries(upRes.headers)) {
        if (HOP_BY_HOP.has(k)) continue;
        headers[k] = k === 'location' ? rewriteLocation(v, m.port) : v;
      }
      res.writeHead(upRes.statusCode || 502, upRes.statusMessage,
        withPreviewFrame(headers, studioFrameOrigins(req.headers.host, m, routes.now())));
      upRes.pipe(res);
    });
    up.on('error', () => {
      clearTimeout(timer);
      if (answered || res.headersSent) { res.destroy(); return; }
      const origins = studioFrameOrigins(req.headers.host, m, routes.now());
      if (slow) {
        return sendPage(res, 504, `Port ${m.port} answers too slowly`,
          `A server is listening on ${code(`127.0.0.1:${m.port}`)} inside the box, but it sent no answer within ${Math.round(headerTimeoutMs / 1000)} seconds. If it is still starting, wait for it and reload.`, { frame: origins });
      }
      sendPage(res, 502, `Nothing answers on port ${m.port}`,
        `Port ${m.port} is shared, but no server answers on ${code(`127.0.0.1:${m.port}`)} inside the box. Start it (bound to 127.0.0.1 or 0.0.0.0) and reload.`, { frame: origins });
    });
    req.on('aborted', () => up.destroy());
    req.pipe(up);
  }

  function handleUpgrade(req, socket, head, m) {
    if (!m.ok) {
      socket.end('HTTP/1.1 404 Not Found\r\nConnection: close\r\nContent-Length: 0\r\n\r\n');
      return;
    }
    const failed = () => { up.destroy(); if (!socket.destroyed) socket.end('HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\nContent-Length: 0\r\n\r\n'); };
    const up = join({ to: { host: '127.0.0.1', port: m.port }, method: req.method, url: req.url, headers: upstreamHeaders(req, m, { keepUpgrade: true }), socket, head, failed });
    up.setTimeout(connectTimeoutMs, failed);
    up.once('connect', () => up.setTimeout(0));
  }

  return { find, handleRequest, handleUpgrade };
}
