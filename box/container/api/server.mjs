// The door of a block with an API of its own (swarmbox-core, swarmbox-bots): HTTP with JSON and one WebSocket on a unix socket that only the
// box's own user can open. What it answers is the block's; how it answers, refuses and listens is the same for all.
import http from 'node:http';
import { listen } from './listen.mjs';
import { Refusal, badRequest, refusalOf } from './refusal.mjs';
import { accept } from './ws.mjs';

const MAX_BODY = 40 << 20;
const REQUEST = /^req_[0-9A-HJKMNP-TV-Z]{10,26}$/;

async function bodyOf(req) {
  const parts = [];
  let size = 0;
  for await (const c of req) {
    size += c.length;
    if (size > MAX_BODY) throw new Refusal('too_big', 'the request is too big', 413);
    parts.push(c);
  }
  try { return JSON.parse(Buffer.concat(parts).toString('utf8')); } catch (_) { throw badRequest('the body is not JSON'); }
}

/** The number `name` of a query, from 1 to `max`, which it also is when it is not given. */
export function numberIn(q, name, max) {
  if (!q.has(name)) return max;
  const n = Number(q.get(name));
  if (!Number.isInteger(n) || n < 1) throw badRequest(`${name} is not a number from 1 on`);
  return Math.min(n, max);
}

/**
 * `answer({ method, parts, query, body })`: `parts` are the words of the address after /v1; `body(schema)` is what was sent, checked. It gives an
 * object, or { type, raw } for bytes. `channels`: what the WebSocket gives besides the events of `journal` (listen.mjs).
 */
export function createServer({ answer, journal, check, channels = {}, listening = {}, log = () => {} }) {
  async function take(req, given) {
    const url = new URL(req.url, 'http://box');
    const [, v, ...parts] = url.pathname.split('/').map((p) => { try { return decodeURIComponent(p); } catch (_) { throw badRequest('the address cannot be read'); } });
    if (v !== 'v1') throw new Refusal('not_found', 'no such address', 404);
    const body = async (schema) => {
      const o = await bodyOf(req);
      if (REQUEST.test(o?.request?.id)) given.request = o.request.id;
      const wrong = check(schema, o);
      if (wrong) throw badRequest(wrong);
      return o;
    };
    return answer({ method: req.method, parts, query: url.searchParams, body });
  }

  const server = http.createServer(async (req, res) => {
    const given = { request: null };
    try {
      const o = await take(req, given);
      if (o && o.raw) {
        res.writeHead(200, { 'Content-Type': o.type, 'Content-Length': o.raw.length });
        res.end(o.raw);
        return;
      }
      res.writeHead(200, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
      res.end(JSON.stringify(o));
    } catch (err) {
      const r = refusalOf(err);
      if (r.status >= 500 && r.code === 'internal') log(err.stack || String(err));
      if (res.headersSent) { res.destroy(); return; }
      res.writeHead(r.status, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store', ...(req.complete ? {} : { Connection: 'close' }) });
      res.end(JSON.stringify({ error: { code: r.code, message: r.message || r.code, retryable: r.retryable, request_id: given.request, ...(r.fields ? { fields: r.fields } : {}) } }));
    }
  });
  server.requestTimeout = 120000;
  server.on('upgrade', (req, socket, head) => {
    socket.on('error', () => {});
    if (new URL(req.url, 'http://box').pathname !== '/v1/listen') { socket.end('HTTP/1.1 404 Not Found\r\nConnection: close\r\nContent-Length: 0\r\n\r\n'); return; }
    if (head.length) socket.unshift(head);
    const ws = accept(req, socket);
    if (ws) listen(ws, { journal, channels, check, ...listening });
  });
  return server;
}
