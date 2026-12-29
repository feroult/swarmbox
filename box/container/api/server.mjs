// The door of a block with an API of its own (swarmbox-core, swarmbox-bots): HTTP with JSON and one WebSocket on a unix socket that only the
// box's own user can open. What it answers is the block's; how it answers, refuses and listens is the same for all.
import http from 'node:http';
import { listen } from './listen.mjs';
import { Refusal, badRequest, refusalOf } from './refusal.mjs';
import { accept } from './ws.mjs';

const MAX_BODY = 40 << 20;
const REQUEST = /^req_[0-9A-HJKMNP-TV-Z]{10,26}$/;

/** All that was sent, as bytes. */
export async function bytesOf(req) {
  const parts = [];
  let size = 0;
  for await (const c of req) {
    size += c.length;
    if (size > MAX_BODY) throw new Refusal('too_big', 'the request is too big', 413);
    parts.push(c);
  }
  return Buffer.concat(parts);
}
export function jsonOf(bytes) { try { return JSON.parse(bytes.toString('utf8')); } catch (_) { throw badRequest('the body is not JSON'); } }
/** The words of an address, as a block reads them: what is sent on is written again from these, so that nobody reads it in another way. */
export const wordsOf = (pathname) => pathname.split('/').map((p) => { try { return decodeURIComponent(p); } catch (_) { throw badRequest('the address cannot be read'); } });
/** The name of a request that has one. */
export const nameOf = (o) => (REQUEST.test(o?.request?.id) ? o.request.id : null);

export function give(res, o) {
  if (o && o.stream !== undefined) { // { status, headers, stream }: a file, sent once it is open
    if (!o.stream) { res.writeHead(o.status, o.headers); res.end(); return; }
    const from = o.stream();
    from.on('error', (err) => { if (res.headersSent) res.destroy(); else { res.writeHead(['EACCES', 'EPERM'].includes(err.code) ? 403 : 404, { 'Content-Length': 0 }); res.end(); } });
    from.once('open', () => { res.writeHead(o.status, o.headers); from.pipe(res); });
    res.on('close', () => from.destroy());
    return;
  }
  if (o && o.raw) {
    res.writeHead(200, { 'Content-Type': o.type, 'Content-Length': o.raw.length });
    res.end(o.raw);
    return;
  }
  res.writeHead(200, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
  res.end(JSON.stringify(o));
}

export function refuse(req, res, err, { request = null, log = () => {} } = {}) {
  const r = refusalOf(err);
  if (r.status >= 500 && r.code === 'internal') log(err.stack || String(err));
  if (res.headersSent) { res.destroy(); return; }
  res.writeHead(r.status, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store', ...(req.complete ? {} : { Connection: 'close' }) });
  res.end(JSON.stringify({ error: { code: r.code, message: r.message || r.code, retryable: r.retryable, request_id: request, ...(r.fields ? { fields: r.fields } : {}) } }));
}

/**
 * `answer({ method, parts, query, body })`: `parts` are the words of the address after /v1; `body(schema)` is what was sent, checked. It gives an
 * object, { type, raw } for bytes, or { status, headers, stream } for a file. `sockets({ parts, query, req })`: what an upgraded connection at another address is given to: `(ws) => …`,
 * { joins } for one that is joined as it is to another server, or null.
 * `channels`: what the WebSocket gives besides the events of `journal` (listen.mjs); without a journal there is no WebSocket.
 */
export function createServer({ answer, journal, check, channels = {}, listening = {}, sockets = () => null, log = () => {} }) {
  async function take(req, given) {
    const url = new URL(req.url, 'http://box');
    const [, v, ...parts] = wordsOf(url.pathname);
    if (v !== 'v1') throw new Refusal('not_found', 'no such address', 404);
    const body = async (schema) => {
      const o = jsonOf(await bytesOf(req));
      given.request = nameOf(o);
      const wrong = check(schema, o);
      if (wrong) throw badRequest(wrong);
      return o;
    };
    return answer({ method: req.method, parts, query: url.searchParams, body, headers: req.headers });
  }

  const server = http.createServer(async (req, res) => {
    const given = { request: null };
    try { give(res, await take(req, given)); } catch (err) { refuse(req, res, err, { ...given, log }); }
  });
  server.requestTimeout = 120000;
  function upgraded(req) {
    const url = new URL(req.url, 'http://box');
    const [, v, ...parts] = wordsOf(url.pathname);
    const to = v !== 'v1' ? null : journal && parts.length === 1 && parts[0] === 'listen' ? (ws) => listen(ws, { journal, channels, check, ...listening }) : sockets({ parts, query: url.searchParams, req });
    if (!to) throw new Refusal('not_found', 'no such address', 404);
    return to;
  }
  server.on('upgrade', (req, socket, head) => {
    socket.on('error', () => {});
    let to;
    const failed = (err) => {
      const { code, message, status, retryable } = refusalOf(err);
      if (code === 'internal') log(err.stack || String(err));
      const body = JSON.stringify({ error: { code, message, retryable, request_id: null } });
      socket.end(`HTTP/1.1 ${status} ${http.STATUS_CODES[status]}\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: ${Buffer.byteLength(body)}\r\n\r\n${body}`);
    };
    try { to = upgraded(req); } catch (err) { failed(err); return; }
    if (to.joins) { to.joins({ req, socket, head, failed }); return; }
    if (head.length) socket.unshift(head);
    const ws = accept(req, socket, { bytes: to.bytes });
    if (ws) to(ws);
  });
  return server;
}
