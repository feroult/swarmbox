// What the box asks of an HTTP server elsewhere (Chromium's DevTools, the registry of MCP servers), with node:http: in `node --lite-mode`, which
// the Studio runs in, fetch does not work.

import http from 'node:http';
import https from 'node:https';

const MAX_BYTES = 8 * 1024 * 1024;
const MAX_REDIRECTS = 3;

/**
 * httpRequest(url, {method, headers, body, timeoutMs, maxBytes}) -> {status, ok, headers, text, json()}
 * Rejects on a network error, on an answer larger than maxBytes, and after timeoutMs (the whole exchange; err.name 'TimeoutError').
 * A GET follows up to three redirects, as fetch does; no other method follows one.
 */
export function httpRequest(url, opts = {}, redirects = 0) {
  const { method = 'GET', headers = {}, body, timeoutMs = 5000, maxBytes = MAX_BYTES } = opts;
  return new Promise((resolve, reject) => {
    let u;
    try { u = new URL(url); } catch (e) { reject(e); return; }
    const mod = u.protocol === 'https:' ? https : u.protocol === 'http:' ? http : null;
    if (!mod) { reject(new Error(`cannot request ${u.protocol} addresses`)); return; }
    const deadline = Date.now() + timeoutMs;
    let done = false;
    const finish = (fn, v) => { if (!done) { done = true; clearTimeout(timer); fn(v); } };
    const payload = body === undefined ? undefined : Buffer.from(body);
    const sent = payload ? { ...headers, 'Content-Length': payload.length } : headers;
    const req = mod.request(u, { method, headers: sent }, (res) => {
      const status = res.statusCode || 0;
      if (method === 'GET' && status >= 300 && status < 400 && res.headers.location && redirects < MAX_REDIRECTS) {
        res.resume();
        const next = new URL(res.headers.location, u).href;
        finish(resolve, httpRequest(next, { ...opts, timeoutMs: Math.max(1, deadline - Date.now()) }, redirects + 1));
        return;
      }
      const chunks = [];
      let size = 0;
      res.on('data', (c) => {
        size += c.length;
        if (done) return;
        if (size > maxBytes) {   // rejected now: the whole answer may be in this chunk, its 'end' already on its way
          finish(reject, new Error('the answer is too large'));
          req.destroy();
          return;
        }
        chunks.push(c);
      });
      res.on('end', () => {
        const text = Buffer.concat(chunks).toString('utf8');
        finish(resolve, { status, ok: status >= 200 && status < 300, headers: res.headers, text, json: () => JSON.parse(text) });
      });
      res.on('error', (e) => finish(reject, e));
    });
    const timer = setTimeout(() => {
      const e = new Error(`no answer from ${u.host} in ${timeoutMs} ms`);
      e.name = 'TimeoutError';
      req.destroy(e);
      finish(reject, e);
    }, timeoutMs);
    req.on('error', (e) => finish(reject, e));
    if (payload) req.write(payload);
    req.end();
  });
}
