// The only port of the box: who asks, and what of the box they may reach (contracts/gateway-v1). A preview is chosen by the name it is asked at, before any
// address is looked at; then come the devices, the APIs for the pages of the box, and the Studio with all the rest.
import http from 'node:http';
import { Refusal, badRequest, refusalOf } from '../api/refusal.mjs';
import { bytesOf, give, jsonOf, nameOf, refuse, wordsOf } from '../api/server.mjs';
import { NAMES, join, pass, without } from './blocks.mjs';
import { PARAMETER, parted } from './keys.mjs';
import { PAGE_HEADERS, sendPage } from './page.mjs';
import { judge, mustBeInside } from './rights.mjs';

const API = /^\/(box|bots|voice|gateway)\/v1(?=[/?]|$)/;
const DEVICE = /^\/device(?=[/?]|$)/;
const BLOCK = new Set(['box', 'bots', 'voice', 'gateway']);
// "The box answered, and not something before it": what a page waits for after a silence (public/app/box-call.js)
const INSTANCE = 'gateway';
const isRead = (method) => method === 'GET' || method === 'HEAD';
const FILE_HEADERS = ['content-type', 'content-length', 'content-range', 'accept-ranges', 'content-security-policy', 'x-frame-options', 'content-disposition'];
const CLIENT = 'x-swarmbox-client'; // where a request to the Studio came from: a unix socket does not say it

/** A page of another place may not ask here with the person's browser. The scheme is not looked at: a tunnel changes it. */
export function sameOrigin({ headers: { origin, host = '' } }) {
  if (!origin) return true;
  try { return new URL(origin).host === new URL(`http://${host}`).host || new URL(origin).host === host.toLowerCase(); } catch (_) { return false; }
}

/** `check`: of the requests of gateway-v1. `visited()`: a person opened a preview. `requestMs`: how long a whole request may take to come. */
export function createDoor({ blocks, devices, api, check, previews, visited = () => {}, log = () => {}, requestMs = 300000 }) {
  const missing = (block) => new Refusal('unavailable', `${NAMES[block]} does not answer`, 503, true);

  /** An address after its door: { block, parts, url } as the block will read it. */
  function addressed(url) {
    const u = new URL(url, 'http://box');
    const [, block, v, ...parts] = wordsOf(u.pathname);
    if (!BLOCK.has(block) || v !== 'v1') throw new Refusal('not_found', 'no such address', 404);
    u.searchParams.delete(PARAMETER);
    return { block, parts, query: u.searchParams, url: `/v1${parts.map((p) => `/${encodeURIComponent(p)}`).join('')}${u.search}` };
  }

  /** What was sent, with its author as the gateway knows it. */
  function signed(call, by) {
    if (isRead(call.method) || call.block === 'voice') return call;
    const body = jsonOf(call.bytes);
    if (body && body.request && typeof body.request === 'object') {
      const actor = by.device ? null : (body.request.author || {}).actor ?? null;
      body.request.author = { client: by.device ? 'app' : 'studio', device: by.device ? by.device.id : null, actor };
    }
    return { ...call, body, bytes: Buffer.from(JSON.stringify(body)) };
  }

  async function answer(req, res, { url, by, bytes, confirmed }, given) {
    const at = addressed(url);
    if (at.block === 'gateway') {
      const body = async (schema) => {
        const o = jsonOf(bytes || await bytesOf(req));
        given.request = nameOf(o);
        const wrong = check(schema, o);
        if (wrong) throw badRequest(wrong);
        return o;
      };
      give(res, await api({ method: req.method, parts: at.parts, body, by }));
      return;
    }
    const call = signed({ ...at, method: req.method, bytes: bytes || await bytesOf(req) }, by);
    given.request = nameOf(call.body);
    mustBeInside(call);
    if (by.device) await judge(call, { device: by.device, confirmed }, blocks);
    const type = req.headers['content-type'];
    const up = blocks.send(call.block, req, { url: call.url, headers: { ...(type ? { 'Content-Type': type } : {}), ...(req.headers.range ? { Range: req.headers.range } : {}), 'Content-Length': call.bytes.length }, body: call.bytes });
    pass(up, res, {
      // a file says itself how a browser may treat it: a page made by an agent runs in a sandbox
      kept: (h) => (h['content-security-policy'] ? { ...PAGE_HEADERS, ...Object.fromEntries(Object.entries(h).filter(([k]) => FILE_HEADERS.includes(k))) } : { ...PAGE_HEADERS, 'Content-Type': h['content-type'] || 'application/json', ...(h['content-length'] ? { 'Content-Length': h['content-length'] } : {}) }),
      failed: () => refuse(req, res, missing(call.block), given),
    });
  }

  /** Who signed it, and what: { url, by, bytes, confirmed }. */
  async function fromDevice(req) {
    if (!sameOrigin(req)) throw new Refusal('forbidden', 'a page of another place may not ask here', 403);
    const [url, parameter] = parted(req.url);
    const inner = url.slice('/device'.length) || '/';
    const signature = req.headers['swarmbox-signature'] || parameter;
    const { block, parts } = addressed(inner);
    const open = block === 'gateway' && ((req.method === 'GET' && !parts.length) || (req.method === 'POST' && parts.length === 1 && parts[0] === 'devices'));
    if (!signature && open) return { url: inner, by: { as: 'nobody', device: null }, bytes: null, confirmed: false };
    const claim = devices.claim(signature);
    const bytes = await bytesOf(req);
    const { device, confirmed } = await devices.prove(claim, { method: req.method, url, body: bytes });
    return { url: inner, by: { as: 'device', device }, bytes, confirmed };
  }

  const toStudio = (req) => ({ ...without(req.headers, [CLIENT]), [CLIENT]: String(req.socket.remoteAddress || '').replace(/^::ffff:/, '') });
  function studioAway(req, res) {
    const json = req.url.startsWith('/api/');
    if (!json && /\btext\/html\b/.test(req.headers.accept || '')) { sendPage(res, 503, 'The Web Studio is starting', 'This page opens by itself in a moment.', { again: 2 }); return; }
    res.writeHead(503, { ...PAGE_HEADERS, 'Content-Type': json ? 'application/json' : 'text/plain; charset=utf-8', 'Retry-After': '2' });
    res.end(json ? JSON.stringify({ error: 'unavailable', message: 'the Web Studio is starting' }) : 'The Web Studio is starting');
  }

  // A page asks for a person. What a page goes on asking by itself, a socket that comes back among it, does not say that anybody is there.
  const opened = (req) => !['GET', 'HEAD'].includes(req.method) || (req.headers['sec-fetch-mode'] ? req.headers['sec-fetch-mode'] === 'navigate' : /\btext\/html\b/.test(req.headers.accept || ''));

  const server = http.createServer({ requestTimeout: requestMs, headersTimeout: Math.min(60000, requestMs), connectionsCheckingInterval: Math.min(30000, requestMs) }, async (req, res) => {
    const given = { request: null, log };
    try {
      const m = await previews.find(req);
      if (m) { if (m.ok && opened(req)) visited(); previews.handleRequest(req, res, m); return; }
      if (DEVICE.test(req.url)) { await answer(req, res, await fromDevice(req), given); return; }
      if (API.test(req.url)) {
        res.setHeader('X-SwarmBox-Instance', INSTANCE);
        if (req.method !== 'GET' && !sameOrigin(req)) throw new Refusal('forbidden', 'cross-origin calls are not allowed', 403);
        await answer(req, res, { url: req.url, by: { as: 'owner', device: null }, bytes: null, confirmed: false }, given);
        return;
      }
      pass(blocks.send('studio', req, { url: req.url, headers: toStudio(req) }), res, { failed: () => studioAway(req, res) });
    } catch (err) { refuse(req, res, err, given); }
  });

  server.on('upgrade', async (req, socket, head) => {
    socket.on('error', () => {});
    socket.setNoDelay(true);
    const say = (err) => {
      const { code, message, status, retryable } = refusalOf(err);
      if (code === 'internal') log(err.stack || String(err));
      const body = JSON.stringify({ error: { code, message, retryable, request_id: null } });
      if (!socket.destroyed) socket.end(`HTTP/1.1 ${status} ${http.STATUS_CODES[status]}\r\nConnection: close\r\nContent-Type: application/json\r\nContent-Length: ${Buffer.byteLength(body)}\r\nDate: ${new Date().toUTCString()}\r\n\r\n${body}`);
    };
    const on = (block, url, headers) => join({ to: blocks.sockets[block], url, headers, socket, head, failed: () => say(missing(block)) });
    const upgrading = { ...toStudio(req), connection: 'Upgrade', upgrade: req.headers.upgrade };
    try {
      const m = await previews.find(req);
      if (!sameOrigin(req)) throw new Refusal('forbidden', 'cross-origin calls are not allowed', 403);
      if (m) { previews.handleUpgrade(req, socket, head, m); return; }
      const outside = DEVICE.test(req.url);
      if (!outside && !API.test(req.url)) { on('studio', req.url, { ...toStudio(req), connection: 'Upgrade', upgrade: req.headers.upgrade }); return; }
      const { url, by, confirmed } = outside ? await fromDevice(req) : { url: req.url, by: { as: 'owner' } };
      const at = addressed(url);
      if (at.block === 'gateway') throw new Refusal('not_found', 'no such address', 404);
      if (by.device) {
        await judge({ ...at, method: 'GET' }, { device: by.device, confirmed }, blocks);
        devices.hold(by.device.id, socket);
      }
      on(at.block, at.url, upgrading);
    } catch (err) { say(err); }
  });
  return server;
}
