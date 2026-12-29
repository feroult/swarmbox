// HTTP routes of the Studio's own server: health, words, theme, open-url, image paste, the agents for the page, the configuration it shows, the
// touch log, and read-only file preview (/api/files/*). What the box itself does is asked of its core (blocks.mjs).

import fs from 'node:fs';
import path from 'node:path';
import { agentIconPath, browserRegistry, resolveAgent } from './agents.mjs';
import {
  HERDR_THEMES,
  HOME,
  SB_RUN_DIR,
  SB_STATE_DIR,
} from './hc-client.mjs';
import {
  decodeRawPath,
  listDirectory,
  readTextFile,
  resolveAndStat,
  sandboxHeadersForRaw,
} from './file-preview.mjs';
import {
  MAX_IMAGE_BYTES,
  SECURITY_HEADERS,
  isLoopbackAddress,
  readBinaryBody,
  readBody,
  savePastedImage,
  sendJson,
  serveFile,
  validateOpenUrl,
} from './http-utils.mjs';

import { botsOf } from './bots-link.mjs';
import { voiceEventLine, voiceEventLog } from './voice-events.mjs';
import { languageSnapshot } from './agent-language.mjs';
import { writeFileAtomic } from './state-file.mjs';

export async function handleSystemRoutes(req, res, url, pathname, { hc, hub }) {
  // Health & state
  if (pathname === '/api/health' && req.method === 'GET') {
    const snap = hub.buildSnapshot();
    sendJson(res, 200, {
      ok: true,
      mux: 'herdr',
      herdr: Boolean(hc.proc),
      tabs: snap.terminals.length,
      bot_up: snap.sysop.up,
      theme: hub.getTheme(),
      home: HOME,
    });
    return true;
  }

  if (pathname === '/api/language' && req.method === 'GET') {
    sendJson(res, 200, { ...languageSnapshot(), bot: botsOf(hc).panel().bot.name }); // the page says the bot's name in its first words already
    return true;
  }
  // POST { event, engine?, error?, permission?, app?, health? }: one line of the page's Speak in voice-client.log (voice-events.mjs)
  if (pathname === '/api/voice/event' && req.method === 'POST') {
    const line = voiceEventLine(await readBody(req, 4 * 1024));
    if (!line) { sendJson(res, 400, { error: 'bad_event' }); return true; }
    voiceEventLog(SB_STATE_DIR)(req, line);
    sendJson(res, 200, { ok: true });
    return true;
  }

  if (pathname === '/api/theme' && req.method === 'GET') {
    const theme = hub.refreshTheme();
    sendJson(res, 200, { theme, themes: Object.keys(HERDR_THEMES) });
    return true;
  }
  if (pathname === '/api/open-url' && req.method === 'POST') {
    const remote = req.socket && req.socket.remoteAddress;
    if (!isLoopbackAddress(remote)) {
      sendJson(res, 403, { error: 'forbidden', message: 'loopback only' });
      return true;
    }
    const body = await readBody(req, 16 * 1024);
    // swarmbox-open <file>: an absolute path of a file of the box opens in the Studio's viewer
    if (body && typeof body.path === 'string') {
      const info = resolveAndStat(body.path, { homeDir: HOME });
      if (!body.path.startsWith('/') || !info.ok || info.kind !== 'file') {
        sendJson(res, 400, { error: 'invalid_path', message: 'an absolute path of an existing file is required' });
        return true;
      }
      let delivered = 0;
      for (const ws of hub.eventClients) {
        if (ws.readyState === 1) delivered += 1;
      }
      if (delivered > 0) hub.broadcast({ type: 'open_file', path: info.path, ts: Date.now() });
      sendJson(res, 200, { ok: true, delivered });
      return true;
    }
    const targetUrl = validateOpenUrl(body && body.url);
    if (!targetUrl) {
      sendJson(res, 400, { error: 'invalid_url', message: 'only http:// and https:// URLs are supported' });
      return true;
    }
    let delivered = 0;
    for (const ws of hub.eventClients) {
      if (ws.readyState === 1) delivered += 1;
    }
    if (delivered > 0) {
      hub.broadcast({ type: 'open_url', url: targetUrl, ts: Date.now() });
    }
    sendJson(res, 200, { ok: true, delivered });
    return true;
  }

  if (pathname === '/api/paste-image' && req.method === 'POST') {
    let buf;
    try {
      buf = await readBinaryBody(req, MAX_IMAGE_BYTES);
    } catch (err) {
      sendJson(res, err.status || 400, { error: 'upload_failed', message: err.message });
      return true;
    }
    if (!buf || buf.length === 0) {
      sendJson(res, 400, { error: 'empty_image', message: 'no image data received' });
      return true;
    }
    const saved = savePastedImage(buf);
    if (!saved) {
      sendJson(res, 415, { error: 'unsupported_image', message: 'supported formats: PNG, JPEG, WebP, GIF, BMP' });
      return true;
    }
    sendJson(res, 200, { ok: true, ...saved });
    return true;
  }

  // The agent registry for the page (docs/addons.md): /agents.js sets window.SWARMBOX_AGENTS before app.js runs, so the first
  // render already knows which tabs are agents; /api/agents refreshes it; /agents/<id>/icon.svg is an agent's icon as a file.
  if (pathname === '/agents.js' && req.method === 'GET') {
    const body = `window.SWARMBOX_AGENTS = ${JSON.stringify(browserRegistry()).replace(/</g, '\\u003c')};\n`;
    res.writeHead(200, { ...SECURITY_HEADERS, 'Content-Type': 'text/javascript; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(body);
    return true;
  }
  if (pathname === '/api/agents' && req.method === 'GET') {
    sendJson(res, 200, browserRegistry());
    return true;
  }
  {
    const m = /^\/agents\/([a-z0-9][a-z0-9_-]*)\/icon\.svg$/.exec(pathname);
    if (m && req.method === 'GET') {
      const icon = resolveAgent(m[1]) === m[1] ? agentIconPath(m[1]) : '';
      if (!icon) { sendJson(res, 404, { error: 'no_icon', message: 'no such agent or it has no icon' }); return true; }
      serveFile(res, icon, false);
      return true;
    }
  }

  // Lightweight mobile touch/scroll/zoom gesture diagnostic log (bounded to 250 lines in SB_RUN_DIR)
  const touchLogPath = path.join(SB_RUN_DIR, 'touch-debug.jsonl');
  if (pathname === '/api/debug/touch' && req.method === 'GET') {
    let lines = [];
    try {
      lines = fs.readFileSync(touchLogPath, 'utf8').split('\n').filter(Boolean).slice(-250).map((l) => {
        try { return JSON.parse(l); } catch (_) { return { raw: l }; }
      });
    } catch (_) {}
    sendJson(res, 200, { path: touchLogPath, count: lines.length, events: lines });
    return true;
  }
  if (pathname === '/api/debug/touch' && req.method === 'POST') {
    const body = await readBody(req, 16 * 1024);
    try {
      fs.mkdirSync(SB_RUN_DIR, { recursive: true, mode: 0o700 });
      const rec = { ts: new Date().toISOString(), ...(body && typeof body === 'object' ? body : {}) };
      let existing = [];
      try { existing = fs.readFileSync(touchLogPath, 'utf8').split('\n').filter(Boolean); } catch (_) {}
      existing.push(JSON.stringify(rec));
      if (existing.length > 250) existing = existing.slice(-250);
      writeFileAtomic(touchLogPath, existing.join('\n') + '\n');
    } catch (_) {}
    sendJson(res, 200, { ok: true });
    return true;
  }

  // -------------------------------------------------------------------------
  // Local File Preview API (read-only, rooted at HOME and /tmp)
  // -------------------------------------------------------------------------
  if (pathname === '/api/files/stat' && req.method === 'GET') {
    const p = url.searchParams.get('path') || '';
    const cwd = url.searchParams.get('cwd') || '';
    const fallbackDir = url.searchParams.get('fallbackDir') || '';
    const info = resolveAndStat(p, { cwd, fallbackDir, homeDir: HOME });
    if (!info.ok) { sendJson(res, info.status || 404, { ok: false, error: info.error, message: info.message }); return true; }
    sendJson(res, 200, info);
    return true;
  }

  if (pathname === '/api/files/list' && req.method === 'GET') {
    const p = url.searchParams.get('path') || '';
    const cwd = url.searchParams.get('cwd') || '';
    const fallbackDir = url.searchParams.get('fallbackDir') || '';
    const info = resolveAndStat(p, { cwd, fallbackDir, homeDir: HOME });
    if (!info.ok) { sendJson(res, info.status || 404, { ok: false, error: info.error, message: info.message }); return true; }
    if (info.kind !== 'dir') {
      sendJson(res, 400, { ok: false, error: 'not_a_directory', message: 'target is not a directory' });
      return true;
    }
    const listing = listDirectory(info.path, HOME);
    sendJson(res, 200, { ...info, ...listing });
    return true;
  }

  if (pathname === '/api/files/read' && req.method === 'GET') {
    const p = url.searchParams.get('path') || '';
    const cwd = url.searchParams.get('cwd') || '';
    const fallbackDir = url.searchParams.get('fallbackDir') || '';
    const info = resolveAndStat(p, { cwd, fallbackDir, homeDir: HOME });
    if (!info.ok) { sendJson(res, info.status || 404, { ok: false, error: info.error, message: info.message }); return true; }
    if (info.kind !== 'file') {
      sendJson(res, 400, { ok: false, ...notAFile(info) });
      return true;
    }
    let read;
    try {
      read = readTextFile(info.path);
    } catch (err) {
      const e = fileErrorBody(err);
      sendJson(res, e.status, { ok: false, error: e.error, message: e.message });
      return true;
    }
    sendJson(res, 200, { ...info, content: read.content, truncated: read.truncated, binary: read.binary });
    return true;
  }

  if (pathname.startsWith('/api/files/raw/') && (req.method === 'GET' || req.method === 'HEAD')) {
    const decoded = decodeRawPath(pathname.slice('/api/files/raw/'.length));
    const info = resolveAndStat(decoded, { homeDir: HOME });
    if (!info.ok) {
      res.writeHead(info.status || 404, { ...SECURITY_HEADERS, 'Content-Type': 'text/plain; charset=utf-8' });
      res.end(info.message || 'Not found');
      return true;
    }
    if (info.kind !== 'file') {
      sendJson(res, 400, notAFile(info));
      return true;
    }
    const forceDownload = url.searchParams.get('download') === '1';
    const headers = {
      ...sandboxHeadersForRaw(info.category, info.name, forceDownload),
      'Content-Type': info.mime || 'application/octet-stream',
      'Accept-Ranges': 'bytes',
    };
    const total = info.size;
    const range = req.headers.range;
    if (range && /^bytes=\d*-\d*$/.test(range) && total > 0) {
      const [startStr, endStr] = range.slice(6).split('-');
      const start = startStr ? parseInt(startStr, 10) : Math.max(0, total - parseInt(endStr, 10));
      const end = endStr ? Math.min(total - 1, parseInt(endStr, 10)) : total - 1;
      if (Number.isNaN(start) || Number.isNaN(end) || start > end || start >= total) {
        res.writeHead(416, { ...headers, 'Content-Range': `bytes */${total}` });
        res.end();
        return true;
      }
      const partial = {
        ...headers,
        'Content-Range': `bytes ${start}-${end}/${total}`,
        'Content-Length': String(end - start + 1),
      };
      if (req.method === 'HEAD') { res.writeHead(206, partial); res.end(); return true; }
      streamFile(res, info.path, 206, partial, { start, end });
      return true;
    }
    if (req.method === 'HEAD') { res.writeHead(200, { ...headers, 'Content-Length': String(total) }); res.end(); return true; }
    streamFile(res, info.path, 200, { ...headers, 'Content-Length': String(total) });
    return true;
  }

  return false;
}

// What a refused read says: a folder is one, anything else that is not a file (a FIFO, a socket, a device) is never opened.
function notAFile(info) {
  return { error: 'not_a_file', message: info.kind === 'dir' ? 'target is a directory' : 'target is not a regular file' };
}

// A file that could not be read after its stat (deleted since, no permission): the status and code by its errno, never its path.
export function fileErrorBody(err) {
  const errno = err && err.code;
  if (errno === 'ENOENT' || errno === 'ENOTDIR') return { status: 404, error: 'not_found', message: 'file or directory not found' };
  if (errno === 'EACCES' || errno === 'EPERM') return { status: 403, error: 'forbidden', message: 'the file cannot be read: permission denied' };
  return { status: 500, error: 'internal', message: 'the file could not be read' };
}

// Send a file once it is open: a failure to open it is an {error, message} reply; a failure while sending ends the response.
export function streamFile(res, filePath, status, headers, range = undefined) {
  const stream = fs.createReadStream(filePath, range);
  stream.on('error', (err) => {
    if (res.headersSent) { res.destroy(); return; }
    const e = fileErrorBody(err);
    sendJson(res, e.status, { error: e.error, message: e.message });
  });
  stream.once('open', () => {
    res.writeHead(status, headers);
    stream.pipe(res);
  });
  res.on('close', () => stream.destroy());
}
