// The blocks of the box behind the Studio's address: /box/v1/... is the core's API and /bots/v1/... the bots' (docs/core.md, docs/bots.md). A page asks
// them itself; nothing is read or changed on the way.
import http from 'node:http';
import path from 'node:path';
import { randomBytes } from 'node:crypto';
import { INSTANCE } from './box-actions.mjs';
import { ApiError, SECURITY_HEADERS, checkSameOrigin, sendJson } from './http-utils.mjs';

const BLOCKS = { box: ['core', 'box.sock'], bots: ['bots', 'bots.sock'] };
export const socketOf = (block, env = process.env) => path.join(env.SB_RUN_DIR || env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox', ...BLOCKS[block]);
const NAMES = { box: 'core of the box', bots: 'bots of the box' };
const no = (res, status, code, message) => sendJson(res, status, { error: { code, message, retryable: status === 503, request_id: null } });

/** True when the address is a block's: it answers. */
export function handleBlocks(req, res) {
  const m = /^\/(box|bots)(\/v1(?:[/?].*)?)$/.exec(req.url);
  if (!m) return false;
  res.setHeader('X-SwarmBox-Instance', INSTANCE); // the box answered, not something before it (box-actions.mjs)
  if (req.method !== 'GET' && !checkSameOrigin(req)) { no(res, 403, 'forbidden', 'cross-origin calls are not allowed'); return true; }
  const headers = Object.fromEntries(['content-type', 'content-length', 'transfer-encoding'].filter((k) => req.headers[k] !== undefined).map((k) => [k, req.headers[k]]));
  const up = http.request({ socketPath: socketOf(m[1]), method: req.method, path: m[2], headers }, (r) => {
    res.writeHead(r.statusCode, { ...SECURITY_HEADERS, 'Content-Type': r.headers['content-type'] || 'application/json', 'Cache-Control': 'no-store' });
    r.pipe(res);
    r.on('error', () => res.destroy());
  });
  up.on('error', () => { if (res.headersSent) res.destroy(); else no(res, 503, 'unavailable', `the ${NAMES[m[1]]} does not answer`); });
  res.on('close', () => up.destroy());
  req.pipe(up);
  return true;
}

const LETTERS = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const request = (client) => ({ id: `req_${[...randomBytes(16)].map((b) => LETTERS[b & 31]).join('')}`, author: { client, device: null, actor: null } });

/** A refusal of the core, or its silence (`unavailable`). */
export class CoreRefusal extends ApiError { constructor(status, { code, message }) { super(status, code, message); } }

/** The core, asked by this server or by the cockpit: the body of its answer. */
export function core(method, where, body, { client = 'studio', ms = 30000 } = {}) {
  return new Promise((resolve, reject) => {
    const data = body === undefined ? null : JSON.stringify({ request: request(client), ...body });
    const away = (why) => reject(new CoreRefusal(503, { code: 'unavailable', message: `the core of the box does not answer: ${why}` }));
    const req = http.request({ socketPath: socketOf('box'), method, path: where, timeout: ms, headers: data ? { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(data) } : {} }, (res) => {
      const parts = [];
      res.on('data', (c) => parts.push(c));
      res.on('error', (err) => away(err.message));
      res.on('end', () => {
        let o;
        try { o = JSON.parse(Buffer.concat(parts).toString('utf8')); } catch (_) { away('not JSON'); return; }
        if (res.statusCode < 300) resolve(o); else reject(new CoreRefusal(res.statusCode, o.error));
      });
    });
    req.on('timeout', () => req.destroy(new Error('no answer in time')));
    req.on('error', (err) => away(err.message));
    req.end(data || undefined);
  });
}
export const group = async (name, view = '') => (await core('GET', `/v1/${name}${view ? `/${view}` : ''}`)).state;
export const act = (name, action, target = null, args = {}, options) => core('POST', `/v1/${name}/actions`, { action, target, args }, options);

/** Settings of the box, changed by this server's own terminal program: the last one wins, as with one hand on one switch. */
export async function choose(values, options) {
  for (let left = 3; ; left -= 1) {
    const { revision } = await group('settings');
    try { return await act('settings', 'set', null, { revision, values }, options); } catch (err) { if (err.code !== 'changed_meanwhile' || !left) throw err; }
  }
}

/** The sessions of the box, and what is done to one. */
export async function sessions() {
  const all = [];
  for (let page = null; ;) {
    const o = await core('GET', `/v1/sessions${page ? `?page=${encodeURIComponent(page)}` : ''}`);
    all.push(...o.sessions);
    page = o.next;
    if (!page) return all;
  }
}
export const actOn = (id, action) => core('POST', `/v1/sessions/${id}/actions`, { action });
