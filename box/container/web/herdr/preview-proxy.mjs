// Previews: a port of the box, reached through the web port by its own name (docs/previews.md).
//
//   http://port3030.localhost:7681      (at home: browsers resolve *.localhost to the loopback)
//   https://port3030.example.com         (the tunnel: `swarmbox remote setup --previews` routes *.example.com to the web port)
//
// A request whose Host is port<N>.<parent> never reaches a route of the Studio: it is proxied to 127.0.0.1:<N> when the port is
// registered (swarmbox-preview N) and the parent is `localhost` or a domain the registry names, and refused otherwise. A preview is
// another origin than the Studio, so its scripts cannot call /api/* with the Studio's origin, nor open its websockets.
//
// The registry is $XDG_STATE_HOME/swarmbox/previews.json, written by swarmbox-preview and read here on change:
//   {"domains": ["example.com"], "ports": {"3030": {"name": "hello", "added": 1764500000}}}
// and, beside it, previews-host.json ({"domains": [...]}), which `swarmbox remote setup` writes from the host into the workspace:
// its domains count as well, so nothing is to be run inside the box.

import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';

const HOME = process.env.HOME || os.homedir() || '/home/agent';

export function defaultRegistryPath(env = process.env) {
  const xdg = env.XDG_STATE_HOME;
  const base = typeof xdg === 'string' && xdg.startsWith('/') ? xdg.replace(/\/+$/, '') : path.join(HOME, '.local', 'state');
  return path.join(base, 'swarmbox', 'previews.json');
}

const PREVIEW_LABEL_RE = /^port(\d{1,5})$/;

// parsePreviewHost('port3030.example.com:443') -> { port: 3030, parent: 'example.com', host: 'port3030.example.com' }, else null.
export function parsePreviewHost(hostHeader) {
  const raw = String(hostHeader || '').trim().toLowerCase();
  if (!raw || raw.startsWith('[')) return null;
  const host = raw.replace(/:\d+$/, '').replace(/\.$/, '');
  const dot = host.indexOf('.');
  if (dot <= 0) return null;
  const m = PREVIEW_LABEL_RE.exec(host.slice(0, dot));
  if (!m) return null;
  const port = Number(m[1]);
  if (!Number.isInteger(port) || port < 1 || port > 65535 || String(port) !== m[1]) return null;
  const parent = host.slice(dot + 1);
  if (!parent) return null;
  return { port, parent, host };
}

function normalizeRegistry(data, hostData) {
  const domains = new Set(['localhost']);
  const ports = new Map();
  for (const src of [data, hostData]) {
    if (!src || typeof src !== 'object') continue;
    for (const d of Array.isArray(src.domains) ? src.domains : []) {
      if (typeof d === 'string' && /^[a-z0-9.-]+$/i.test(d)) domains.add(d.toLowerCase().replace(/\.$/, ''));
    }
  }
  if (data && typeof data === 'object') {
    const p = data.ports && typeof data.ports === 'object' ? data.ports : {};
    for (const [k, v] of Object.entries(p)) {
      const n = Number(k);
      if (Number.isInteger(n) && n >= 1 && n <= 65535) ports.set(n, v && typeof v === 'object' ? v : {});
    }
  }
  return { domains, ports };
}

function statKey(file) {
  try {
    const st = fs.statSync(file);
    return `${st.mtimeMs}:${st.size}:${st.ino}`;
  } catch (_) {
    return 'missing';
  }
}

function readJson(file, key) {
  if (key === 'missing') return null;
  try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch (_) { return null; }
}

export function createRegistryReader(file = defaultRegistryPath()) {
  const hostFile = path.join(path.dirname(file), 'previews-host.json');
  let cache = { key: null, value: normalizeRegistry(null, null) };
  return function read() {
    const k1 = statKey(file);
    const k2 = statKey(hostFile);
    const key = `${k1}|${k2}`;
    if (key === cache.key) return cache.value;
    cache = { key, value: normalizeRegistry(readJson(file, k1), readJson(hostFile, k2)) };
    return cache.value;
  };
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

function sendPage(res, status, title, text) {
  const body = `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">`
    + `<title>${escapeHtml(title)}</title><body style="font:15px/1.5 system-ui,sans-serif;max-width:40rem;margin:3rem auto;padding:0 16px">`
    + `<h1 style="font-size:1.2rem">${escapeHtml(title)}</h1><p>${text}</p></body>`;
  res.writeHead(status, {
    'Content-Type': 'text/html; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(body);
}

function code(s) {
  return `<code>${escapeHtml(s)}</code>`;
}

// createPreviewProxy({ reservedPorts }): { match(req), handleRequest(req, res, m), handleUpgrade(req, socket, head, m) }.
// match() answers null for a request of the Studio, { ok: true, port, host } for a preview it serves, { ok: false, ... } for a
// preview name it refuses (the Studio never answers it).
export function createPreviewProxy(options = {}) {
  const readRegistry = options.readRegistry || createRegistryReader(options.registryFile);
  const reserved = new Set((options.reservedPorts || []).map(Number));
  const connectTimeoutMs = options.connectTimeoutMs || 10000;

  function match(req) {
    const parsed = parsePreviewHost(req.headers.host);
    if (!parsed) return null;
    const reg = readRegistry();
    if (!reg.domains.has(parsed.parent)) return { ok: false, reason: 'domain', ...parsed };
    if (reserved.has(parsed.port)) return { ok: false, reason: 'reserved', ...parsed };
    if (!reg.ports.has(parsed.port)) return { ok: false, reason: 'unregistered', ...parsed };
    return { ok: true, ...parsed };
  }

  function refuse(res, m) {
    if (m.reason === 'domain') {
      return sendPage(res, 404, 'Unknown preview domain',
        `${code(m.parent)} is not a preview domain of this box. Inside the box: ${code(`swarmbox-preview domain add ${m.parent}`)}`);
    }
    if (m.reason === 'reserved') {
      return sendPage(res, 403, 'Not a preview', `Port ${m.port} is the web port of the box itself and is never shared as a preview.`);
    }
    return sendPage(res, 404, `Port ${m.port} is not shared`,
      `Nothing is shared on port ${m.port}. Inside the box: ${code(`swarmbox-preview ${m.port}`)} (the server must listen on ${code(`127.0.0.1:${m.port}`)}).`);
  }

  function handleRequest(req, res, m) {
    if (!m.ok) return refuse(res, m);
    const up = http.request({
      host: '127.0.0.1',
      port: m.port,
      method: req.method,
      path: req.url,
      headers: upstreamHeaders(req, m),
      timeout: connectTimeoutMs,
    });
    let answered = false;
    up.on('response', (upRes) => {
      answered = true;
      const headers = {};
      for (const [k, v] of Object.entries(upRes.headers)) {
        if (HOP_BY_HOP.has(k)) continue;
        headers[k] = k === 'location' ? rewriteLocation(v, m.port) : v;
      }
      res.writeHead(upRes.statusCode || 502, upRes.statusMessage, headers);
      upRes.pipe(res);
    });
    up.on('timeout', () => up.destroy(new Error('timeout')));
    up.on('error', () => {
      if (answered || res.headersSent) { res.destroy(); return; }
      sendPage(res, 502, `Nothing answers on port ${m.port}`,
        `Port ${m.port} is shared, but no server answers on ${code(`127.0.0.1:${m.port}`)} inside the box. Start it (bound to 127.0.0.1 or 0.0.0.0) and reload.`);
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

  return { match, handleRequest, handleUpgrade };
}
