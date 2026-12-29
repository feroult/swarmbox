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
// another origin than the Studio, so its scripts cannot call /api/* with the Studio's origin, nor open its websockets.
//
// Two paths of a served preview are the box's, not its app's, for the login that may stand in front of the box (Cloudflare Access, a
// cloud's own), which is kept per address and which no frame can show (public/app/preview-signin.js):
//   /__swarmbox/frame                 a page that tells the Studio framing it that this address answers in a frame
//   /__swarmbox/return?studio=<host>  back to the Studio at <host>, one that may frame this preview: the window came here to sign in
//
// What is shared, and under which names and domains, is the core's to say (preview-routes.mjs).
//
// Flat previews (opt-in): a Studio host S = <label>.<parent> in the `flat` list of the routes also answers <N>-<label>.<parent> and <name>-<label>.<parent>: one level below
// the parent, so one wildcard certificate (*.<parent>) covers the Studio and its previews. The preview part is what comes before
// the last -<label>; the parent and the label are compared exactly. A flat host is a Studio host too (never a preview, and it may
// frame its previews). A host of that shape whose preview part is not a registered port or name is refused, never the Studio's.

import crypto from 'node:crypto';
import http from 'node:http';
import net from 'node:net';
import { STUDIO_FRAME } from './http-utils.mjs';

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

const HOP_BY_HOP = new Set([
  'connection', 'keep-alive', 'proxy-connection', 'transfer-encoding', 'te', 'trailer', 'upgrade', 'proxy-authorization',
]);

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
// - a page of the Studio: the Studio only (STUDIO_FRAME of http-utils.mjs, set by server.mjs on every answer of the Studio);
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

function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

// sendPage(res, status, title, text, frameOrigins): a page of the proxy's own. A refused address may be framed by nothing else; the
// page of a shared preview whose server is down or slow (frameOrigins: the Studios that may frame that preview) shows in the
// Studio's frame as the preview would, instead of the browser's broken-frame page.
function sendPage(res, status, title, text, frameOrigins = null) {
  const body = `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">`
    + `<title>${escapeHtml(title)}</title><body style="font:15px/1.5 system-ui,sans-serif;max-width:40rem;margin:3rem auto;padding:0 16px">`
    + `<h1 style="font-size:1.2rem">${escapeHtml(title)}</h1><p>${text}</p></body>`;
  const frame = { ...STUDIO_FRAME };
  if (frameOrigins) {
    frame['Content-Security-Policy'] = ["frame-ancestors 'self'"].concat(frameOrigins).join(' ');
    delete frame['X-Frame-Options'];
  }
  res.writeHead(status, {
    ...frame,
    'Content-Type': 'text/html; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(body);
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

function code(s) {
  return `<code>${escapeHtml(s)}</code>`;
}

// How long a preview's app has: to accept the connection, then to send its response's headers (a dev server's first compile can
// take a while). Once the headers arrive, an open response (server-sent events, a long poll) has no cutoff.
export const CONNECT_TIMEOUT_MS = 10000;
export const HEADER_TIMEOUT_MS = 60000;

// createPreviewProxy({ routes, reservedPorts }): { find(req), handleRequest(req, res, m), handleUpgrade(req, socket, head, m) }.
// find() answers null for a request of the Studio, { ok: true, port, host } for a preview it serves, { ok: false, ... } for a
// preview name it refuses (the Studio never answers it). `routes`: preview-routes.mjs.
export function createPreviewProxy(options = {}) {
  const { routes } = options;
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
      return sendPage(res, 503, 'The box is starting', 'It does not know its previews yet. Reload in a moment.');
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

  function handleRequest(req, res, m) {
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
          `A server is listening on ${code(`127.0.0.1:${m.port}`)} inside the box, but it sent no answer within ${Math.round(headerTimeoutMs / 1000)} seconds. If it is still starting, wait for it and reload.`, origins);
      }
      sendPage(res, 502, `Nothing answers on port ${m.port}`,
        `Port ${m.port} is shared, but no server answers on ${code(`127.0.0.1:${m.port}`)} inside the box. Start it (bound to 127.0.0.1 or 0.0.0.0) and reload.`, origins);
    });
    req.on('aborted', () => up.destroy());
    req.pipe(up);
  }

  function handleUpgrade(req, socket, head, m) {
    if (!m.ok) {
      socket.end('HTTP/1.1 404 Not Found\r\nConnection: close\r\nContent-Length: 0\r\n\r\n');
      return;
    }
    const upstream = net.connect({ host: '127.0.0.1', port: m.port });
    const fail = () => {
      if (!socket.destroyed) socket.end('HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\nContent-Length: 0\r\n\r\n');
      upstream.destroy();
    };
    upstream.setTimeout(connectTimeoutMs, fail);
    upstream.once('error', fail);
    upstream.once('connect', () => {
      upstream.setTimeout(0);
      upstream.removeListener('error', fail);
      const headers = upstreamHeaders(req, m, { keepUpgrade: true });
      let headText = `${req.method} ${req.url} HTTP/1.1\r\n`;
      for (const [k, v] of Object.entries(headers)) {
        for (const one of Array.isArray(v) ? v : [v]) headText += `${k}: ${String(one).replace(/[\r\n]/g, '')}\r\n`;
      }
      upstream.write(headText + '\r\n');
      if (head && head.length) upstream.write(head);
      upstream.pipe(socket);
      socket.pipe(upstream);
      const close = () => { upstream.destroy(); socket.destroy(); };
      upstream.on('error', close);
      socket.on('error', close);
      upstream.on('close', () => socket.destroy());
      socket.on('close', () => upstream.destroy());
    });
  }

  return { find, handleRequest, handleUpgrade };
}
