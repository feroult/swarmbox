// WS /m/v1/events/ws (mobile/docs/architecture/04-contracts.md §4.3): the mobile side's journal, live, for a paired device.
// Apart from routes-mobile.mjs so the HTTP routes need no WebSocket module; server.mjs hands it every upgrade under /m/.
import fs from 'node:fs';
import path from 'node:path';

import { WebSocketServer } from 'ws';

import { SECURITY_HEADERS } from './http-utils.mjs';
import { AuthError } from './mobile-auth.mjs';
import { isoTime, mobileSnapshot } from './mobile-dto.mjs';
import { fromBrowser } from './routes-mobile.mjs';

// Close codes of the events socket (4000-4999 are the application's): the token ended (log in again), the device was
// unpaired, the phone fell silent.
export const CLOSE_TOKEN_ENDED = 4401;
export const CLOSE_REVOKED = 4403;
export const CLOSE_SILENT = 4408;
/** The terminal socket's tab closed (1.13). */
export const CLOSE_TAB_GONE = 4404;
/**
 * A socket whose unsent frames pass this many bytes (a slow phone on the tunnel) is closed with CLOSE_SILENT, as a phone
 * that fell silent: the app reconnects from its last seq and the journal sends the rest, so the box never holds more.
 */
export const MAX_BUFFERED_BYTES = 1024 * 1024;
/**
 * How often an open socket looks at devices.json's mtime (a stat, no read): `swarmbox mobile revoke` is another process, so a
 * revoked phone is cut off within about this long, not at the next heartbeat. Every broadcast looks too.
 */
export const REVOKE_CHECK_MS = 500;

/** Sends `wire` on an open socket, or closes one that does not keep up (MAX_BUFFERED_BYTES). Whether it was sent. */
export function sendOrShed(ws, wire) {
  if (ws.readyState !== 1) return false;
  if (ws.bufferedAmount > MAX_BUFFERED_BYTES) {
    try {
      ws.close(CLOSE_SILENT, 'too_slow');
    } catch (_) {}
    return false;
  }
  try {
    ws.send(wire);
  } catch (_) {
    return false;
  }
  return true;
}

const AGENT_ID_RE = /^t[0-9a-z]+$/;
const PULSE_KINDS = new Set(['edit', 'shell', 'test', 'search', 'think', 'other']);

/** Build a contract-valid non-journalled `agent.pulse` ControlFrame (frame.schema.json), or null if invalid. */
export function formatPulseFrame(agentId, raw) {
  if (typeof agentId !== 'string' || !AGENT_ID_RE.test(agentId) || !raw || typeof raw !== 'object') return null;
  const label = typeof raw.label === 'string' ? raw.label.trim().slice(0, 160) : '';
  if (!label) return null;
  const kind = PULSE_KINDS.has(raw.kind) ? raw.kind : 'other';
  const frame = { type: 'agent.pulse', agent_id: agentId, kind, label };
  if (typeof raw.progress === 'number' && Number.isFinite(raw.progress)) {
    frame.progress = Math.min(100, Math.max(0, Math.round(raw.progress)));
  }
  return frame;
}

/**
 * Broadcasts ephemeral `agent.pulse` ControlFrames directly to connected mobile sockets without touching the journal or
 * incrementing `seq`. Deduplicates repeated polls of the same sentinel.json snapshot.
 */
export function createPulseBroadcaster(m) {
  const seen = new Map();
  return function emitPulses(pulses) {
    const map = pulses && typeof pulses === 'object' && !Array.isArray(pulses) ? pulses : {};
    for (const id of [...seen.keys()]) {
      if (!Object.prototype.hasOwnProperty.call(map, id)) seen.delete(id);
    }
    if (!m || !m.sockets || m.sockets.size === 0) return;
    for (const [id, raw] of Object.entries(map)) {
      const frame = formatPulseFrame(id, raw);
      if (!frame) continue;
      const sig = `${raw && raw.at !== undefined ? raw.at : ''}:${JSON.stringify(frame)}`;
      if (seen.get(id) === sig) continue;
      seen.set(id, sig);
      const wire = JSON.stringify(frame);
      for (const ws of m.sockets) sendOrShed(ws, wire);
    }
  };
}

let mobileWss = null;

const REASONS = { 401: 'Unauthorized', 403: 'Forbidden', 404: 'Not Found', 429: 'Too Many Requests', 500: 'Internal Server Error' };

/**
 * The upgrade's refusal as plain HTTP (the socket is not open yet), as the REST routes answer one (routes-mobile.mjs): the
 * contract's error body with the envelope, the same headers, and Retry-After when the refusal is a budget's.
 */
export function refuseUpgrade(socket, m, { status, code, message, retryable = false, retryAfter = null }) {
  const body = JSON.stringify({ error: { code, message, retryable }, server_time: isoTime(m.now()), seq: m.head() });
  const headers = {
    ...SECURITY_HEADERS,
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    ...(retryAfter ? { 'Retry-After': String(retryAfter) } : {}),
    'Content-Length': String(Buffer.byteLength(body)),
    Connection: 'close',
  };
  const lines = Object.entries(headers).map(([k, v]) => `${k}: ${v}\r\n`).join('');
  socket.write(`HTTP/1.1 ${status} ${REASONS[status] || 'Error'}\r\n${lines}\r\n${body}`);
  socket.destroy();
}

/**
 * WS /m/v1/events/ws?since=<seq> (04 §4.3): a paired device's token (Authorization, or on the web the subprotocols
 * `swarmbox.v1, bearer.<token>`); then hello, the events after `since` or a reset, the live events, and a ping every
 * heartbeat. The socket ends when the token does (log in again), when the device is unpaired, or when the phone is silent
 * for two and a half heartbeats.
 */
export function handleMobileUpgrade(req, socket, head, m, ctx = {}) {
  const notThere = () => {
    socket.write('HTTP/1.1 404 Not Found\r\nConnection: close\r\n\r\n');
    socket.destroy();
  };
  if (!m || !m.enabled || !m.journal) return notThere();
  const url = new URL(req.url, 'http://box');
  if (req.method !== 'GET' || /%|\\/.test(url.pathname)) return notThere();
  const term = /^\/m\/v1\/agents\/(t[0-9a-z]+)\/terminal\/ws$/.exec(url.pathname);
  if (url.pathname !== '/m/v1/events/ws' && !(term && ctx.ptyBridge)) return notThere();
  if (fromBrowser(req)) {
    return refuseUpgrade(socket, m, { status: 403, code: 'bad_origin', message: 'the mobile API is for the app, not for pages' });
  }
  const protocols = String(req.headers['sec-websocket-protocol'] || '').split(',').map((p) => p.trim()).filter(Boolean);
  const bearer = protocols.find((p) => p.startsWith('bearer.'));
  const authorization = req.headers.authorization || (bearer ? `Bearer ${bearer.slice(7)}` : '');
  let who;
  try {
    who = m.auth.authenticate({ headers: { authorization } }, term ? 'terminal.read' : 'read');
    if (term && !agentThere(ctx, m, term[1])) {
      return refuseUpgrade(socket, m, { status: 404, code: 'no_such_agent', message: `no agent ${term[1]}` });
    }
  } catch (err) {
    if (err instanceof AuthError) return refuseUpgrade(socket, m, err);
    // Never the inside of a failure on the wire, as the REST routes: the gateway's log has it.
    m.log(`mobile: events/ws failed: ${err && err.stack ? err.stack : err}`);
    return refuseUpgrade(socket, m, { status: 500, code: 'internal', message: 'the box failed to answer', retryable: true });
  }
  mobileWss ||= new WebSocketServer({
    noServer: true,
    maxPayload: 4 * 1024,
    handleProtocols: (offered) => (offered.has('swarmbox.v1') ? 'swarmbox.v1' : false),
  });
  mobileWss.handleUpgrade(req, socket, head, (ws) => {
    if (term) followTerminal(ws, m, ctx, who, term[1]);
    else followJournal(ws, m, who, url.searchParams.get('since'));
  });
}

/** Whether the box has the tab `agentId` now (the contract's snapshot of the hub). */
function agentThere(ctx, m, agentId) {
  if (!ctx.hub) return true;
  const snap = mobileSnapshot(ctx.hub.buildSnapshot(), { seq: m.head(), now: m.now(), home: process.env.HOME });
  return snap.agents.some((a) => a.agent_id === agentId);
}

/**
 * WS /m/v1/agents/{id}/terminal/ws (1.13, terminal-frame.schema.json): hello, then for each hold of this device's stream
 * of the tab (PUT /agents/{id}/size) a replay frame and the repaint as binary, then the live bytes; size when the PTY
 * takes another size; a ping every heartbeat. Nothing typed is read here. It ends as the events socket does (the token,
 * the device unpaired, silence, too slow) and when the tab closes.
 */
function followTerminal(ws, m, ctx, who, agentId) {
  const sendText = (frame) => sendOrShed(ws, JSON.stringify(frame));
  const sendBytes = (buf) => sendOrShed(ws, buf);
  const end = (code, why) => {
    try {
      ws.close(code, why);
    } catch (_) {}
  };
  sendText({ type: 'hello', agent_id: agentId, heartbeat_s: m.heartbeatS });
  const unwatch = ctx.ptyBridge.watchHeld(agentId, `mobile:${who.deviceId}`, {
    onReplay({ cols, rows, alt, bytes }) {
      if (sendText({ type: 'replay', cols, rows, ...(alt ? { alt_screen: true } : {}) }) && bytes && bytes.length) sendBytes(bytes);
    },
    onData: sendBytes,
    onSize: (cols, rows) => sendText({ type: 'size', cols, rows }),
  });
  let heard = Date.now();
  const beat = setInterval(() => {
    if (!m.store.device(who.deviceId)) return end(CLOSE_REVOKED, 'device_revoked');
    if (m.now() >= who.expires) return end(CLOSE_TOKEN_ENDED, 'token_expired');
    if (Date.now() - heard > m.beatMs * 2.5) return end(CLOSE_SILENT, 'silent');
    if (!agentThere(ctx, m, agentId)) return end(CLOSE_TAB_GONE, 'tab_closed');
    sendText({ type: 'ping' });
  }, m.beatMs);
  if (beat.unref) beat.unref();
  ws.on('message', (raw, isBinary) => {
    heard = Date.now();
    if (isBinary) return;
    let frame = null;
    try {
      frame = JSON.parse(String(raw));
    } catch (_) {
      return;
    }
    if (frame && frame.type === 'ping') sendText({ type: 'pong' });
  });
  ws.on('close', () => {
    clearInterval(beat);
    unwatch();
  });
  ws.on('error', () => {});
}

function followJournal(ws, m, who, since) {
  const journal = m.journal;
  const send = (frame) => sendOrShed(ws, JSON.stringify(frame));
  m.watch(ws);
  journal.update();
  send({ type: 'hello', head_seq: journal.head(), epoch: m.epoch, server_time: isoTime(m.now()), heartbeat_s: m.heartbeatS });
  let stopListening = () => {};
  if (since) {
    const missed = journal.since(since);
    if (missed.reset) send({ type: 'reset', reason: missed.reset });
    else for (const e of missed.events) send(e);
  }
  const end = (code, why) => {
    try {
      ws.close(code, why);
    } catch (_) {}
  };
  // Revoked since the last look: devices.json is read again only when its mtime moved (a stat is cheap).
  const devicesFile = m.store.dir ? path.join(m.store.dir, 'devices.json') : null;
  const stamp = () => {
    try {
      return devicesFile ? fs.statSync(devicesFile).mtimeMs : 0;
    } catch (_) {
      return 0;
    }
  };
  let seenStamp = stamp();
  const revoked = () => {
    const now = stamp();
    if (now === seenStamp) return false;
    seenStamp = now;
    if (m.store.device(who.deviceId)) return false;
    end(CLOSE_REVOKED, 'device_revoked');
    return true;
  };
  // After a reset the app loads /snapshot and opens a new socket from its head: nothing more is sent on this one.
  if (!since || !journal.since(since).reset) {
    stopListening = journal.listen((events) => {
      if (!revoked()) events.forEach(send);
    });
  }
  const watch = setInterval(revoked, REVOKE_CHECK_MS);
  if (watch.unref) watch.unref();

  let heard = Date.now(); // the wall clock: silence is real time, whatever the box's clock says
  const beat = setInterval(() => {
    if (!m.store.device(who.deviceId)) return end(CLOSE_REVOKED, 'device_revoked');
    if (m.now() >= who.expires) return end(CLOSE_TOKEN_ENDED, 'token_expired');
    if (Date.now() - heard > m.beatMs * 2.5) return end(CLOSE_SILENT, 'silent');
    send({ type: 'ping' });
  }, m.beatMs);
  if (beat.unref) beat.unref();
  ws.on('message', (raw) => {
    heard = Date.now();
    let frame = null;
    try {
      frame = JSON.parse(String(raw));
    } catch (_) {
      return;
    }
    if (!frame || typeof frame !== 'object') return;
    if (frame.type === 'ping') {
      send({ type: 'pong' });
      return;
    }
    if (frame.type === 'presence' && (frame.state === 'foreground' || frame.state === 'background')) {
      const agentId = typeof frame.agent_id === 'string' && AGENT_ID_RE.test(frame.agent_id) ? frame.agent_id : null;
      m.attention?.setMobilePresence(ws, { deviceId: who.deviceId, state: frame.state, agentId });
      m.power?.set(ws, { state: frame.state });
      return;
    }
    if (frame.type === 'ack' && typeof frame.seq === 'string') {
      m.attention?.handleMobileAck(ws, { deviceId: who.deviceId, seq: frame.seq });
    }
  });
  ws.on('close', () => {
    clearInterval(beat);
    clearInterval(watch);
    stopListening();
    m.attention?.removeMobileSocket(ws);
    m.power?.remove(ws);
    m.unwatch(ws);
  });
  ws.on('error', () => {});
}
