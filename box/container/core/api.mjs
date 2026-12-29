// The door of the core: box-v1 (contracts/box-v1/README.md), HTTP and one WebSocket on a unix socket that only the box's own user can open.
import http from 'node:http';
import { listen } from './listen.mjs';
import { Refusal, badRequest, notFound, refusalOf } from './refusal.mjs';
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

const numberIn = (q, name, max) => {
  if (!q.has(name)) return max;
  const n = Number(q.get(name));
  if (!Number.isInteger(n) || n < 1) throw badRequest(`${name} is not a number from 1 on`);
  return Math.min(n, max);
};

/** `core`: core.mjs. */
export function createServer(core, { check, listening = {}, log = () => {} }) {
  const read = {
    '': () => core.hello(),
    sessions: (q) => core.list(q.get('page')),
    events: (q) => core.events(q.get('after'), numberIn(q, 'limit', 1000)),
  };
  const readOne = {
    '': (id) => core.session(id),
    conversation: (id, q) => core.conversation(id, q.get('before')),
  };
  // method and word -> [schema, what the core does]
  const change = {
    'POST messages': ['message', 'message'], 'POST answers': ['answer', 'answer'], 'POST actions': ['action', 'action'], 'PATCH ': ['session-settings', 'settings'],
  };

  async function answer(req, url, given) {
    const [, v, kind = '', id = '', what = '', more = '', rest] = url.pathname.split('/').map((p) => { try { return decodeURIComponent(p); } catch (_) { throw badRequest('the address cannot be read'); } });
    if (v !== 'v1' || rest !== undefined) throw notFound('address');
    if (req.method === 'GET') {
      if (!id && Object.hasOwn(read, kind)) return read[kind](url.searchParams);
      if (kind === 'sessions' && what === 'images' && more) return core.image(id, more);
      if (kind === 'sessions' && id && !more && Object.hasOwn(readOne, what)) return readOne[what](id, url.searchParams);
      throw notFound('address');
    }
    const [schema, name] = (kind === 'sessions' && !more && (id ? change[`${req.method} ${what}`] : req.method === 'POST' ? ['session-open', 'open'] : null)) || [];
    if (!schema) throw notFound('address');
    const body = await bodyOf(req);
    if (REQUEST.test(body?.request?.id)) given.request = body.request.id;
    const wrong = check(schema, body);
    if (wrong) throw badRequest(wrong);
    return core.once({ name, session: id || null, body });
  }

  const server = http.createServer(async (req, res) => {
    const given = { request: null };
    try {
      const o = await answer(req, new URL(req.url, 'http://box'), given);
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
      res.end(JSON.stringify({ error: { code: r.code, message: r.message || r.code, retryable: r.retryable, request_id: given.request } }));
    }
  });
  server.requestTimeout = 120000;
  server.on('upgrade', (req, socket, head) => {
    socket.on('error', () => {});
    if (new URL(req.url, 'http://box').pathname !== '/v1/listen') { socket.end('HTTP/1.1 404 Not Found\r\nConnection: close\r\nContent-Length: 0\r\n\r\n'); return; }
    if (head.length) socket.unshift(head);
    const ws = accept(req, socket);
    if (ws) listen(ws, { journal: core.journal, conversation: (id) => core.talk(id), check, ...listening });
  });
  return server;
}
