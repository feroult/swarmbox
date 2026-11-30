// The mobile API /m/v1 (mobile/docs/architecture/04-contracts.md; the contract in contracts/m-v1): the façade the app talks
// to, beside the Studio's /api/* and never through it. It is inert until a phone is paired or a pairing code is open
// (swarmbox mobile pair), and off with mobile.enabled=0: then /m/v1 is not there, as on a box without it. Every route but
// meta, pair and the two of /auth needs a device's access token; a browser is refused (an Origin or any Sec-Fetch-* header:
// native apps send neither, so this keeps the Studio's pages, any other site and a DNS-rebound page out); answers carry the
// contract's envelope and error body. The router hands every raw path under /m/ here and nowhere else (http-routes.mjs).
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';

import { SECURITY_HEADERS } from './http-utils.mjs';
import { AuthError, createMobileAuth } from './mobile-auth.mjs';
import { isoTime, mobileSnapshot } from './mobile-dto.mjs';
import { createMobileStore } from './mobile-store.mjs';

export const API_VERSION = '1.0';
export const MIN_APP_VERSION = '0.1.0';
const PREFIX = '/m/v1/';

/** The mobile side of a gateway: its state, its authentication, its journal's epoch, its budgets. */
export function createMobileSide({ env = process.env, store, now = () => Date.now(), version, log = console.log } = {}) {
  const box = store || createMobileStore({ now });
  return {
    enabled: env.SWARMBOX_MOBILE_ENABLED !== '0',
    name: (env.SWARMBOX_NAME || 'swarmbox').slice(0, 64),
    version: version || readVersion(),
    store: box,
    auth: createMobileAuth({ store: box, now, log }),
    log,
    // No journal yet (wave 3, step 4): one epoch per gateway process, at seq 0. A restart is a new epoch.
    epoch: `g${randomBytes(4).toString('hex')}`,
    now,
  };
}

function readVersion() {
  try {
    return fs.readFileSync('/usr/local/share/swarmbox/host/VERSION', 'utf8').trim() || 'dev';
  } catch (_) {
    return 'dev';
  }
}

const B64U22 = /^[A-Za-z0-9_-]{22}$/;
const DEVICE = /^d_[0-9a-f]{8,32}$/;
const PLATFORMS = new Set(['ios', 'android', 'web', 'linux', 'other']);
// A device's name is shown in a terminal and on screens: no control or format character (a cursor move, a bidi override).
const SHOWN_NAME = /^[^\p{Cc}\p{Cf}]{1,64}$/u;

/** The raw path is the mobile API's: /m/ and below, whatever the case. */
export const isMobilePath = (rawUrl) => /^\/m(\/|$|\?)/i.test(rawUrl || '');

/** A JSON object body of at most `limit` bytes; a refusal the contract names otherwise. */
function readObject(req, limit) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let size = 0;
    let done = false;
    const stop = (err) => {
      if (done) return;
      done = true;
      reject(err);
    };
    req.on('data', (c) => {
      size += c.length;
      if (size > limit) {
        stop(new AuthError(413, 'too_large', 'the body is too large'));
        req.resume();
      } else if (!done) chunks.push(c);
    });
    req.on('end', () => {
      if (done) return;
      done = true;
      let body;
      try {
        body = JSON.parse(Buffer.concat(chunks).toString('utf8'));
      } catch (_) {
        return reject(new AuthError(400, 'bad_body', 'the body is not JSON'));
      }
      if (!body || typeof body !== 'object' || Array.isArray(body)) {
        return reject(new AuthError(400, 'bad_body', 'the body is not a JSON object'));
      }
      resolve(body);
    });
    req.on('error', () => stop(new AuthError(400, 'bad_body', 'the body did not arrive')));
  });
}

export async function handleMobileRoutes(req, res, url, pathname, ctx) {
  const m = ctx.mobile;
  if (!m || !m.enabled || !pathname.startsWith(PREFIX) || !m.store.active()) return false;
  // Only plain paths: an escaped dot, slash or backslash never reaches a route (no /m/v1/%2e%2e/api/...).
  if (/%2e|%2f|%5c|\\/i.test(req.url)) return false;
  const seq = `${m.epoch}:0`;
  const envelope = () => ({ server_time: isoTime(m.now()), seq });
  const send = (status, body, headers = {}) => {
    res.writeHead(status, { ...SECURITY_HEADERS, 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...headers });
    res.end(JSON.stringify(body));
    return true;
  };
  const fail = (status, code, message, { retryable = false, headers } = {}) =>
    send(status, { error: { code, message, retryable }, ...envelope() }, headers);

  const fromBrowser = req.headers.origin !== undefined || Object.keys(req.headers).some((h) => h.startsWith('sec-fetch-'));
  if (fromBrowser) return fail(403, 'bad_origin', 'the mobile API is for the app, not for pages');

  const route = `${req.method} ${pathname.slice(PREFIX.length - 1)}`;
  try {
    switch (route) {
      case 'GET /meta': {
        const snapshot = ctx.hub.buildSnapshot();
        return send(200, {
          ...envelope(),
          api_version: API_VERSION,
          box_version: m.version,
          box_id: m.store.boxId(),
          name: m.name,
          epoch: m.epoch,
          head_seq: seq,
          capabilities: snapshot.sysop ? ['sysop'] : [],
          min_app_version: MIN_APP_VERSION,
        });
      }
      case 'POST /pair': {
        const body = await readObject(req, 8 * 1024);
        if (typeof body.code !== 'string' || !B64U22.test(body.code) || typeof body.device_name !== 'string' ||
          !body.device_name.trim() || !SHOWN_NAME.test(body.device_name) || !PLATFORMS.has(body.platform)) {
          return fail(400, 'bad_body', 'pair takes code, device_public_key, device_name and platform');
        }
        const device = await m.auth.pair(body);
        return send(200, { ...envelope(), device_id: device.device_id, box_id: m.store.boxId(), scopes: device.scopes });
      }
      case 'POST /auth/challenge': {
        const body = await readObject(req, 4 * 1024);
        if (typeof body.device_id !== 'string' || !DEVICE.test(body.device_id)) return fail(400, 'bad_body', 'challenge takes device_id');
        return send(200, { ...envelope(), ...m.auth.challenge(body.device_id) });
      }
      case 'POST /auth/token': {
        const body = await readObject(req, 4 * 1024);
        if (typeof body.device_id !== 'string' || !DEVICE.test(body.device_id) || typeof body.nonce !== 'string' ||
          !B64U22.test(body.nonce) || typeof body.signature !== 'string') {
          return fail(400, 'bad_body', 'token takes device_id, nonce and signature');
        }
        return send(200, { ...envelope(), ...(await m.auth.token(body)) });
      }
      case 'GET /snapshot': {
        m.auth.authenticate(req, 'read');
        return send(200, mobileSnapshot(ctx.hub.buildSnapshot(), { seq, now: m.now(), home: process.env.HOME }));
      }
      default:
        return fail(404, 'not_found', `no route ${route}`);
    }
  } catch (err) {
    if (err instanceof AuthError) {
      const headers = err.retryAfter ? { 'Retry-After': String(err.retryAfter) } : undefined;
      return fail(err.status, err.code, err.message, { retryable: err.retryable, headers });
    }
    // Never the inside of a failure on the wire: the gateway's log has it.
    m.log(`mobile: ${route} failed: ${err && err.stack ? err.stack : err}`);
    return fail(500, 'internal', 'the box failed to answer', { retryable: true });
  }
}
