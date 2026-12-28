// An action asked for once runs once, however many times its request arrives (docs/web-terminal.md "When the box does not answer").
//
// A page whose connection broke after it sent a POST cannot know whether the box got it. It sends the same request again with the same
// id (X-SwarmBox-Action, one random id per click; public/app/box-call.js), and the box answers with what the first one gave, waiting
// for it when it still runs. The record is in memory, so it lives as long as this process: a repeat also names the process it was first
// sent to (X-SwarmBox-Action-Repeat), and another one, with no record of it, refuses to guess (409 action_unknown).
//
// Every answer under /api/ carries X-SwarmBox-Instance, this process's random id. It says that the box answered, and not something that
// stands before it (a proxy's error, a sign-in page), whatever that is. It tells nothing else about the box.

import crypto from 'node:crypto';
import { checkSameOrigin, sendJson } from './http-utils.mjs';

export const INSTANCE = crypto.randomUUID();
const KEEP = 256;                      // actions remembered; by count, not by age: a machine that slept has a clock that jumps
const MAX_BODY = 4 * 1024 * 1024;      // above any route's own limit, which readBody still applies
const MAX_CHAT = 40 * 1024 * 1024;     // a message with pictures (chat/api.mjs has the same limit)
const ID = /^[\w-]{8,64}$/;

// The request's whole body, or null when it did not all arrive (the action never started: a repeat starts it) or is too large
function wholeBody(req, max) {
  return new Promise((resolve) => {
    const chunks = [];
    let size = 0;
    req.on('data', (c) => { size += c.length; if (size <= max) chunks.push(c); });
    req.on('end', () => resolve(size > max ? { tooLarge: true } : { raw: Buffer.concat(chunks) }));
    req.on('error', () => resolve(null));
    req.on('close', () => resolve(null));   // after 'end' it changes nothing
  });
}

// Resolves with the answer the handler writes to res, which goes out as usual
function recordAnswer(res) {
  return new Promise((resolve) => {
    const { writeHead, write, end } = res;
    const chunks = [];
    let head = { status: 200, headers: {} };
    const keep = (c, enc) => { if (c && typeof c !== 'function') chunks.push(Buffer.isBuffer(c) ? c : Buffer.from(c, typeof enc === 'string' ? enc : 'utf8')); };
    res.writeHead = function (status, ...rest) {
      const headers = rest[rest.length - 1];
      head = { status, headers: headers && typeof headers === 'object' ? headers : {} };
      return writeHead.call(this, status, ...rest);
    };
    res.write = function (c, ...rest) { keep(c, rest[0]); return write.call(this, c, ...rest); };
    res.end = function (c, ...rest) {
      keep(c, rest[0]);
      resolve({ ...head, body: Buffer.concat(chunks) });
      return end.call(this, c, ...rest);
    };
  });
}

/** The HTTP handler with the two headers above: the box's own id on each /api/ answer, and one run per action id. */
export function withActions(handler, { keep = KEEP } = {}) {
  const known = new Map();   // key -> { answer: Promise, over }
  return async (req, res) => {
    const pathname = String(req.url).split('?')[0];
    if (!pathname.startsWith('/api/')) return handler(req, res);
    res.setHeader('X-SwarmBox-Instance', INSTANCE);
    const id = String(req.headers['x-swarmbox-action'] || '');
    if (!ID.test(id) || req.method === 'GET' || req.method === 'HEAD' || !checkSameOrigin(req)) return handler(req, res);

    const body = await wholeBody(req, pathname.startsWith('/api/chat/') ? MAX_CHAT : MAX_BODY);
    if (!body) return undefined;
    if (body.tooLarge) return sendJson(res, 413, { error: 'too_large', message: 'the body is too large' });
    const key = `${id} ${req.method} ${req.url}`;
    const before = known.get(key);
    if (before) {
      const a = await before.answer;
      res.writeHead(a.status, a.headers);
      return res.end(a.body);
    }
    const sentTo = String(req.headers['x-swarmbox-action-repeat'] || '');
    if (sentTo && sentTo !== INSTANCE) {
      return sendJson(res, 409, { error: 'action_unknown', message: 'the box restarted before it said whether this was done: look before you try again' });
    }
    const entry = { answer: recordAnswer(res), over: false };
    known.set(key, entry);
    entry.answer.then(() => {
      entry.over = true;
      for (const [k, e] of known) {
        if (known.size <= keep) break;
        if (e.over) known.delete(k);
      }
    });
    req.rawBody = body.raw;   // readBody (http-utils.mjs) takes it from here: the stream is read
    return handler(req, res);
  };
}
