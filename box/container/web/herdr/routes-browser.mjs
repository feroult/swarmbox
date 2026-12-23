// The Browser page (/browser, docs/browser.md): the box's shared headless Chromium, watched and driven from the Studio. Its state and
// its start, stop and mode go through `swarmbox-browser`; the tabs through Chromium's own DevTools HTTP endpoints on 127.0.0.1; the
// screencast through a websocket, /ws/browser/<target>, that this module pipes to Chromium's /devtools/page/<target>. The agents'
// browser tool calls come from the journal that `swarmbox-browser mcp` writes (activity.jsonl).
//
// Opening the page starts the browser (POST /api/browser/start), and so does a websocket: nothing runs before somebody looks or an
// agent calls a browser tool, and the supervisor stops Chromium once nobody is connected (its idle minutes).
//
// The websocket pipe sends Chromium no Origin, Cookie or forwarded header: Chromium refuses a client with an Origin it was not told
// to allow, which keeps any web page off its DevTools port, and the Studio's own same-origin check (server.mjs) runs before this.

import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { runCommand } from './hc-client.mjs';
import { httpRequest } from './http-client.mjs';
import { PUBLIC_DIR, readBody, sendJson, servePage } from './http-utils.mjs';
import { clientOrigin, createSizeLog } from './size-log.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const STATUS_TTL_MS = 1000;
const START_TIMEOUT_MS = 30000;
const MODE_TIMEOUT_MS = 200000;   // the mode runs `swarmbox-mcp sync`, which prepares every agent
const JOURNAL_TAIL = 256 * 1024;  // bytes of activity.jsonl read for the page
const ACTIVITY_MAX = 300;         // entries of the journal answered at most
export const TARGET_RE = /^[A-Za-z0-9-]{8,64}$/;

export function browserBin() {
  if (process.env.SWARMBOX_BROWSER_BIN) return process.env.SWARMBOX_BROWSER_BIN;
  if (fs.existsSync('/usr/local/bin/swarmbox-browser')) return '/usr/local/bin/swarmbox-browser';
  return path.resolve(HERE, '..', '..', 'scripts', 'swarmbox-browser.py');
}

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

let cached = null;   // { at, value }

async function status(fresh = false) {
  if (!fresh && cached && Date.now() - cached.at < STATUS_TTL_MS) return cached.value;
  const r = await runCommand(browserBin(), ['status', '--json'], null, 15000);
  let value = null;
  try { value = JSON.parse(String(r.stdout || '').trim()); } catch (_) {}
  if (!r.ok || !value || typeof value !== 'object') return null;
  cached = { at: Date.now(), value };
  return value;
}

async function start() {
  const r = await runCommand(browserBin(), ['start'], null, START_TIMEOUT_MS);
  cached = null;
  return r.ok;
}

async function cdp(port, route, method = 'GET') {
  const r = await httpRequest(`http://127.0.0.1:${port}${route}`, { method, timeoutMs: 5000 });
  if (!r.ok) throw Object.assign(new Error(`chromium answered ${r.status}`), { status: r.status });
  try { return JSON.parse(r.text); } catch (_) { return r.text; }
}

// the page targets: what the tab strip shows (a service worker or an extension is not a tab)
export function pageTabs(list) {
  return (Array.isArray(list) ? list : [])
    .filter((t) => t && t.type === 'page' && TARGET_RE.test(String(t.id || '')))
    .map((t) => ({ id: t.id, title: String(t.title || ''), url: String(t.url || '') }));
}

// The address a new tab opens: http(s) or about:blank, else nothing.
export function tabUrl(raw) {
  const u = String(raw || '').trim();
  if (!u || u === 'about:blank') return 'about:blank';
  try {
    const p = new URL(u);
    return p.protocol === 'http:' || p.protocol === 'https:' ? p.href : null;
  } catch (_) {
    return null;
  }
}

// The journal's last entries after `since` (ms), oldest first: each line a JSON object of swarmbox-browser's Journal.
export function readActivity(file, since = 0, max = ACTIVITY_MAX) {
  let text = '';
  try {
    const fd = fs.openSync(file, 'r');
    try {
      const size = fs.fstatSync(fd).size;
      const len = Math.min(size, JOURNAL_TAIL);
      const buf = Buffer.alloc(len);
      fs.readSync(fd, buf, 0, len, size - len);
      text = buf.toString('utf8');
      if (len < size) text = text.slice(text.indexOf('\n') + 1);   // the first line may be cut
    } finally {
      fs.closeSync(fd);
    }
  } catch (_) {
    return [];
  }
  const out = [];
  for (const line of text.split('\n')) {
    if (!line) continue;
    let e;
    try { e = JSON.parse(line); } catch (_) { continue; }
    if (e && typeof e === 'object' && Number(e.at) > since) out.push(e);
  }
  return out.slice(-max);
}

function publicStatus(st) {
  return {
    mode: st.mode, running: Boolean(st.running), idleMinutes: st.idleMinutes, connections: st.connections || 0,
    rssKB: st.rssKB || 0, remote: st.remote || '', supervised: Boolean(st.supervised),
    profile: st.profile === 'kept' ? 'kept' : 'fresh', runningProfile: String(st.runningProfile || ''), port: st.port,
  };
}

export async function handleBrowserRoutes(req, res, url, pathname) {
  if (pathname === '/browser' && (req.method === 'GET' || req.method === 'HEAD')) {
    // Its script is named by its digest, as every page's is (servePage in http-utils.mjs).
    const page = path.join(PUBLIC_DIR, 'browser.html');
    if (!fs.existsSync(page)) return sendJson(res, 500, { error: 'browser_page_missing', message: 'browser.html is missing' }), true;
    servePage(res, page);
    return true;
  }
  if (!pathname.startsWith('/api/browser')) return false;

  if (pathname === '/api/browser' && req.method === 'GET') {
    const st = await status();
    if (!st) return sendJson(res, 503, { error: 'browser_unavailable', message: 'swarmbox-browser did not answer' }), true;
    let tabs = [];
    if (st.running) {
      try { tabs = pageTabs(await cdp(st.port, '/json/list')); } catch (_) {}
    }
    sendJson(res, 200, { ...publicStatus(st), tabs });
    return true;
  }
  if (pathname === '/api/browser/start' && req.method === 'POST') {
    if (!(await start())) return sendJson(res, 502, { error: 'browser_start_failed', message: 'Chromium did not start' }), true;
    const st = await status(true);
    sendJson(res, 200, st ? publicStatus(st) : {});
    return true;
  }
  if (pathname === '/api/browser/stop' && req.method === 'POST') {
    await runCommand(browserBin(), ['stop'], null, 15000);
    cached = null;
    sendJson(res, 200, { ok: true });
    return true;
  }
  if (pathname === '/api/browser/mode' && req.method === 'POST') {
    const body = await readBody(req);
    if (body.mode !== 'shared' && body.mode !== 'isolated') {
      return sendJson(res, 400, { error: 'bad_mode', message: 'mode is shared or isolated' }), true;
    }
    const r = await runCommand(browserBin(), ['mode', body.mode], null, MODE_TIMEOUT_MS);
    cached = null;
    if (!r.ok) return sendJson(res, 502, { error: 'browser_mode_failed', message: 'the mode was not changed' }), true;
    sendJson(res, 200, { mode: body.mode });
    return true;
  }
  // Settings > Browser: {idleMinutes?: 0..1440, profile?: 'fresh'|'kept'}, each through `swarmbox-browser set`; answers the new status
  if (pathname === '/api/browser/settings' && req.method === 'POST') {
    const body = await readBody(req);
    const sets = [];
    if (body.idleMinutes !== undefined) {
      if (!Number.isInteger(body.idleMinutes) || body.idleMinutes < 0 || body.idleMinutes > 1440) {
        return sendJson(res, 400, { error: 'bad_idle_minutes', message: 'idleMinutes is a whole number from 0 to 1440' }), true;
      }
      sets.push(['idle-minutes', String(body.idleMinutes)]);
    }
    if (body.profile !== undefined) {
      if (body.profile !== 'fresh' && body.profile !== 'kept') {
        return sendJson(res, 400, { error: 'bad_profile', message: 'profile is fresh or kept' }), true;
      }
      sets.push(['profile', body.profile]);
    }
    if (!sets.length) return sendJson(res, 400, { error: 'no_setting', message: 'give idleMinutes or profile' }), true;
    for (const [key, value] of sets) {
      const r = await runCommand(browserBin(), ['set', key, value], null, 15000);
      cached = null;
      if (!r.ok) return sendJson(res, 502, { error: 'browser_setting_failed', message: 'the setting was not saved' }), true;
    }
    const st = await status(true);
    sendJson(res, 200, st ? publicStatus(st) : {});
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
  if (pathname === '/api/browser/activity' && req.method === 'GET') {
    const st = await status();
    const since = Number(url.searchParams.get('since')) || 0;
    sendJson(res, 200, { entries: st && st.journal ? readActivity(st.journal, since) : [] });
    return true;
  }
  if (pathname === '/api/browser/tabs' && req.method === 'POST') {
    const body = await readBody(req);
    const target = tabUrl(body.url);
    if (!target) return sendJson(res, 400, { error: 'bad_url', message: 'a tab opens an http(s) address or about:blank' }), true;
    if (!(await start())) return sendJson(res, 502, { error: 'browser_start_failed', message: 'Chromium did not start' }), true;
    const st = await status(true);
    const made = await cdp(st.port, `/json/new?${encodeURIComponent(target)}`, 'PUT');
    sendJson(res, 200, pageTabs([made])[0] || {});
    return true;
  }
  const m = /^\/api\/browser\/tabs\/([^/]+)$/.exec(pathname);
  if (m && req.method === 'DELETE') {
    if (!TARGET_RE.test(m[1])) return sendJson(res, 400, { error: 'bad_target', message: 'not a tab id' }), true;
    const st = await status();
    if (!st || !st.running) return sendJson(res, 404, { error: 'browser_not_running', message: 'the browser is not running' }), true;
    try {
      await cdp(st.port, `/json/close/${m[1]}`);
    } catch (e) {
      return sendJson(res, e.status === 404 ? 404 : 502, { error: 'tab_close_failed', message: 'the tab was not closed' }), true;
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
    let st = await status();
    if (!st || !st.running) {
      if (!(await start())) return refuse('502 Bad Gateway');
      st = await status(true);
    }
    if (!st || socket.destroyed) return refuse('502 Bad Gateway');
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
