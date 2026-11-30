// WS /m/v1/events/ws (mobile/docs/architecture/04-contracts.md §4.3): the mobile side's journal, live, for a paired device.
// Apart from routes-mobile.mjs so the HTTP routes need no WebSocket module; server.mjs hands it every upgrade under /m/.
import { WebSocketServer } from 'ws';

import { isoTime } from './mobile-dto.mjs';
import { fromBrowser } from './routes-mobile.mjs';

// Close codes of the events socket (4000-4999 are the application's): the token ended (log in again), the device was
// unpaired, the phone fell silent.
export const CLOSE_TOKEN_ENDED = 4401;
export const CLOSE_REVOKED = 4403;
export const CLOSE_SILENT = 4408;

let mobileWss = null;

/** The upgrade's refusal as plain HTTP (the socket is not open yet): the status and the contract's error code. */
function refuseUpgrade(socket, status, code) {
  const reason = { 401: 'Unauthorized', 403: 'Forbidden', 404: 'Not Found', 429: 'Too Many Requests' }[status] || 'Error';
  const body = JSON.stringify({ error: { code, message: code, retryable: status === 429 } });
  socket.write(
    `HTTP/1.1 ${status} ${reason}\r\nContent-Type: application/json\r\nContent-Length: ${Buffer.byteLength(body)}\r\n` +
      `Connection: close\r\n\r\n${body}`,
  );
  socket.destroy();
}

/**
 * WS /m/v1/events/ws?since=<seq> (04 §4.3): a paired device's token (Authorization, or on the web the subprotocols
 * `swarmbox.v1, bearer.<token>`); then hello, the events after `since` or a reset, the live events, and a ping every
 * heartbeat. The socket ends when the token does (log in again), when the device is unpaired, or when the phone is silent
 * for two and a half heartbeats.
 */
export function handleMobileUpgrade(req, socket, head, m) {
  const notThere = () => {
    socket.write('HTTP/1.1 404 Not Found\r\nConnection: close\r\n\r\n');
    socket.destroy();
  };
  if (!m || !m.enabled || !m.store.active() || !m.journal) return notThere();
  const url = new URL(req.url, 'http://box');
  if (req.method !== 'GET' || url.pathname !== '/m/v1/events/ws' || /%|\\/.test(url.pathname)) return notThere();
  if (fromBrowser(req)) return refuseUpgrade(socket, 403, 'bad_origin');
  const protocols = String(req.headers['sec-websocket-protocol'] || '').split(',').map((p) => p.trim()).filter(Boolean);
  const bearer = protocols.find((p) => p.startsWith('bearer.'));
  const authorization = req.headers.authorization || (bearer ? `Bearer ${bearer.slice(7)}` : '');
  let who;
  try {
    who = m.auth.authenticate({ headers: { authorization } }, 'read');
  } catch (err) {
    return refuseUpgrade(socket, err.status || 401, err.code || 'bad_token');
  }
  mobileWss ||= new WebSocketServer({
    noServer: true,
    maxPayload: 4 * 1024,
    handleProtocols: (offered) => (offered.has('swarmbox.v1') ? 'swarmbox.v1' : false),
  });
  mobileWss.handleUpgrade(req, socket, head, (ws) => followJournal(ws, m, who, url.searchParams.get('since')));
}

function followJournal(ws, m, who, since) {
  const journal = m.journal;
  const send = (frame) => {
    if (ws.readyState === 1) ws.send(JSON.stringify(frame));
  };
  m.sockets.add(ws);
  journal.update();
  send({ type: 'hello', head_seq: journal.head(), epoch: m.epoch, server_time: isoTime(m.now()), heartbeat_s: m.heartbeatS });
  let stopListening = () => {};
  if (since) {
    const missed = journal.since(since);
    if (missed.reset) send({ type: 'reset', reason: missed.reset });
    else for (const e of missed.events) send(e);
  }
  // After a reset the app loads /snapshot and opens a new socket from its head: nothing more is sent on this one.
  if (!since || !journal.since(since).reset) stopListening = journal.listen((events) => events.forEach(send));

  let heard = Date.now(); // the wall clock: silence is real time, whatever the box's clock says
  const end = (code, why) => {
    try {
      ws.close(code, why);
    } catch (_) {}
  };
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
    if (frame && frame.type === 'ping') send({ type: 'pong' });
    // presence and ack: the push dispatcher's (wave 7); read and dropped until then.
  });
  ws.on('close', () => {
    clearInterval(beat);
    stopListening();
    m.sockets.delete(ws);
  });
  ws.on('error', () => {});
}
