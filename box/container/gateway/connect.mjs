// The second door of the box, for who comes through `swarmbox connect` (docs/connect.md): a socket that the connector of the host is joined to, and nobody
// else. The port has no login of its own, because what stands before it has one; here every request must bring a session that the service signed for this
// very host, and only then goes on to the door of the port, as if it had been asked there under its public name.
//
// It is off until `box.json` is there. The box holds public keys and a credential that trades tickets and asks which sessions stand: it signs nothing.
import crypto from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { httpRequest } from '../api/http.mjs';
import { sendPage } from './page.mjs';

export const COOKIE = '__Host-swarmbox';
const SESSION = 'x-swarmbox-session';
const HOST = 'x-swarmbox-host';
const TICKET = '/__swarmbox/connect';
const READY = '/__swarmbox/ready';
const ISSUER = 'swarmbox-connect';
const MOST_BODY = 8192;
const MOST_ENTERING = 20; // bodies read at once from who has no session yet
const BOX_ID = /^b[a-z0-9]{8}$/;

/** What `swarmbox connect` left, or null when it is not whole: half a setting opens nothing. */
export function settingOf(o) {
  if (!o || o.v !== 1 || !BOX_ID.test(o.box) || typeof o.credential !== 'string' || !o.credential) return null;
  if (typeof o.host !== 'string' || !/^[a-z0-9-]+(\.[a-z0-9-]+)+$/.test(o.host) || !o.host.startsWith(`${o.box}.`)) return null;
  let service;
  try { service = new URL(o.service); } catch (_) { return null; }
  if (service.origin !== o.service || (service.protocol !== 'https:' && service.hostname !== '127.0.0.1')) return null;
  const keys = keysOf(o.keys);
  return keys.size ? { box: o.box, host: o.host, service: o.service, credential: o.credential, keys } : null;
}

/** The public keys by their names. One that could sign, or of another kind, is not taken. */
export function keysOf(jwks) {
  const keys = new Map();
  for (const k of Array.isArray(jwks?.keys) ? jwks.keys : []) {
    if (k.kty !== 'OKP' || k.crv !== 'Ed25519' || typeof k.kid !== 'string' || 'd' in k) continue;
    try { keys.set(k.kid, crypto.createPublicKey({ key: { kty: k.kty, crv: k.crv, x: k.x }, format: 'jwk' })); } catch (_) {}
  }
  return keys;
}

/** The name of the key that a token says it was signed with, or null. It proves nothing. */
function kidOf(token) {
  if (typeof token !== 'string' || token.length > 2048) return null;
  try { const { kid } = JSON.parse(Buffer.from(token.split('.')[0], 'base64url').toString('utf8')); return typeof kid === 'string' ? kid : null; } catch (_) { return null; }
}

const text = (v) => typeof v === 'string' && v.length > 0;
/** The session a token says, or null: not signed by the service, for another host or box, over, or not whole. */
export function sessionOf(token, { keys, host, box, now }) {
  if (!text(token) || token.length > 2048) return null;
  const [head, body, sig, more] = token.split('.');
  if (!head || !body || !sig || more !== undefined) return null;
  try {
    const h = JSON.parse(Buffer.from(head, 'base64url'));
    const key = h.alg === 'EdDSA' && h.crit === undefined && keys.get(h.kid);
    if (!key || !crypto.verify(null, Buffer.from(`${head}.${body}`), key, Buffer.from(sig, 'base64url'))) return null;
    const p = JSON.parse(Buffer.from(body, 'base64url'));
    if (p.iss !== ISSUER || p.aud !== host || p.box !== box || !text(p.jti) || !text(p.sub) || !Number.isFinite(p.exp) || p.exp * 1000 <= now) return null;
    return { sid: p.jti, role: p.role, client: p.client, exp: p.exp * 1000 };
  } catch (_) { return null; }
}

const cookies = (header) => String(header || '').split(';').map((s) => s.trim()).filter(Boolean);
const named = (list, name) => list.find((c) => c.startsWith(`${name}=`))?.slice(name.length + 1);
/** Where to go in the box once signed in: a path of the same host, never another place. */
export const pathIn = (p) => (typeof p === 'string' && p.length < 2000 && /^\/(?![/\\])[\x21-\x7e]*$/.test(p) && !p.includes('\\') && !p.startsWith(TICKET) ? p : '/');

/**
 * `door`: the server of the port, which is given what may pass. `ask(setting, call, body)`: the service. A session is asked about again when what is known
 * of it is older than `freshMs`; with the service silent, one that stood keeps standing for `silentMs`, and it is asked again after `againMs`.
 */
export function createConnect({ door, ask = askService, now = Date.now, freshMs = 30000, silentMs = 300000, againMs = 10000, bodyMs = 10000, log = () => {} }) {
  let setting = null;
  let entering = 0;
  let asking = null;
  let after = null;
  let failedAt = -Infinity;
  let learning = null;
  let learnedAt = -Infinity;
  const wanted = new Set();
  const stood = new Map();   // sid -> when the service last said that it stands
  const open = new Map();    // sid -> what is open now: { end, until }

  const hold = (session, thing, end) => {
    if (!open.has(session.sid)) open.set(session.sid, new Set());
    const one = { end, until: session.exp };
    open.get(session.sid).add(one);
    thing.on('close', () => { const all = open.get(session.sid); if (all?.delete(one) && !all.size) open.delete(session.sid); });
  };
  const drop = (sid) => { stood.delete(sid); for (const one of [...(open.get(sid) || [])]) one.end(); };

  /** One question: what is open, and what is wanted now. */
  async function question() {
    const mine = setting;
    const sids = [...new Set([...open.keys(), ...wanted])];
    wanted.clear();
    if (!mine || !sids.length || now() - failedAt < againMs) return;
    let o;
    try {
      o = await ask(mine, 'sessions/check', { sessions: sids });
      if (!Array.isArray(o?.standing)) throw new Error('an answer that is not one');
    } catch (err) {
      if (mine !== setting) return;
      if (err.refused) { log('connect: the service does not know this box any more'); for (const sid of new Set([...stood.keys(), ...open.keys()])) drop(sid); return; }
      failedAt = now();
      log(`connect: the service does not answer: ${err.message}`);
      for (const sid of [...open.keys()]) if (now() - (stood.get(sid) ?? -Infinity) > silentMs) drop(sid);
      return;
    }
    if (mine !== setting) return;
    const good = new Set(o.standing);
    for (const sid of sids) if (good.has(sid)) stood.set(sid, now()); else drop(sid);
    const keys = keysOf(o.keys);
    if (keys.size) mine.keys = keys;
  }
  /** Asks, one question at a time: who comes during one is in the next, with all who came meanwhile. */
  function look(sid) {
    if (sid) wanted.add(sid);
    const go = () => { const mine = question().finally(() => { if (asking === mine) asking = null; }); asking = mine; return mine; };
    if (!asking) return go();
    return (after ||= asking.then(() => { after = null; return go(); }));
  }

  async function stands(session) {
    if (now() - (stood.get(session.sid) ?? -Infinity) <= freshMs) return true;
    await look(session.sid);
    return now() - (stood.get(session.sid) ?? -Infinity) <= silentMs;
  }

  /**
   * The service may have changed its key while nobody was in, and then nothing had told the box. So a token by a key that is not known makes it ask which keys
   * are good, once in a while at most: the answer is the service's, and what the token says is still judged with it.
   */
  async function learn(token) {
    const mine = setting;
    const kid = mine && kidOf(token);
    if (!kid || mine.keys.has(kid)) return;
    if (!learning && now() - learnedAt >= freshMs) {
      learnedAt = now();
      learning = (async () => {
        try {
          const keys = keysOf((await ask(mine, 'sessions/check', { sessions: [] })).keys);
          if (keys.size) mine.keys = keys;
        } catch (err) { log(`connect: could not ask for the keys: ${err.message}`); }
      })().finally(() => { learning = null; });
    }
    await learning;
  }

  /** The session of a request, or null. What the edge says of it is not believed: it is judged here again. */
  async function judge(req) {
    const host = String(req.headers[HOST] || '').toLowerCase();
    if (!setting || !(host === setting.host || host.endsWith(`-${setting.host}`))) return { host: null, session: null };
    const token = req.headers[SESSION] ?? named(cookies(req.headers.cookie), COOKIE);
    await learn(token);
    return { host, session: setting && sessionOf(token, { ...setting, host, now: now() }) };
  }
  /** Nothing of the login goes on: not to the box, and not to what runs behind a preview. */
  function cleaned(req, host) {
    const h = req.headers;
    const rest = cookies(h.cookie).filter((c) => !c.startsWith(`${COOKIE}=`));
    if (rest.length) h.cookie = rest.join('; '); else delete h.cookie;
    delete h[SESSION];
    delete h[HOST];
    h.host = host;
    h['x-forwarded-proto'] = 'https';
    req.previewOnly = host !== setting.host; // while the previews are not known yet, such a host would be taken for the Studio's
  }

  const say = (res, status, title, words) => sendPage(res, status, title, words);
  async function enter(req, res, host) {
    if (req.headers.origin !== setting.service) return say(res, 403, 'Not from here', 'Open this box from your account.');
    if (entering >= MOST_ENTERING) return say(res, 503, 'Too many at once', 'Try again in a moment.');
    let size = 0;
    const parts = [];
    entering += 1;
    const late = setTimeout(() => req.destroy(), bodyMs);
    try {
      for await (const d of req) { size += d.length; if (size > MOST_BODY) return say(res, 413, 'Too much', 'That is not a ticket.'); parts.push(d); }
    } catch (_) { return res.destroy(); } finally { clearTimeout(late); entering -= 1; }
    const form = new URLSearchParams(Buffer.concat(parts).toString('utf8'));
    let o;
    try { o = await ask(setting, 'sessions/trade', { ticket: form.get('ticket') || '', host }); } catch (err) {
      return err.refused ? say(res, 403, 'This link was used or is too old', 'Open the box again from your account.') : say(res, 503, 'The service does not answer', 'Try again in a moment.');
    }
    await learn(o.session);
    const session = setting && sessionOf(o.session, { ...setting, host, now: now() });
    if (!session || session.role !== 'owner') return say(res, 403, 'Not let in', 'The service gave a session that is not for this box.');
    stood.set(session.sid, now());
    res.writeHead(303, { Location: pathIn(form.get('next')), 'Set-Cookie': `${COOKIE}=${o.session}; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=${Math.floor((session.exp - now()) / 1000)}`, 'Cache-Control': 'no-store', 'Content-Length': 0 });
    res.end();
  }

  const server = http.createServer({ requestTimeout: 0, headersTimeout: 60000 }, async (req, res) => {
    res.setHeader('X-SwarmBox-Door', '1');
    try {
      const { host, session } = await judge(req);
      if (!host) return say(res, 404, 'No box here', 'This address is not of this box.');
      if (req.url.split('?')[0] === TICKET) return req.method === 'POST' ? await enter(req, res, host) : say(res, 405, 'Not this way', 'Open this box from your account.');
      if (session?.role === 'check' && req.url === READY) { res.writeHead(204, { 'Cache-Control': 'no-store' }); return res.end(); }
      if (!session || session.role !== 'owner' || !(await stands(session))) return say(res, 401, 'Signed out', 'Open this box again from your account.');
      if (res.destroyed) return undefined;
      hold(session, res, () => res.destroy());
      cleaned(req, host);
      door.emit('request', req, res);
    } catch (err) {
      log(err.stack || String(err));
      if (res.headersSent) res.destroy(); else say(res, 500, 'Something went wrong', 'The box could not answer.');
    }
    return undefined;
  });
  server.on('upgrade', async (req, socket, head) => {
    socket.on('error', () => {});
    const { host, session } = await judge(req);
    if (!host || !session || session.role !== 'owner' || !(await stands(session))) { socket.end('HTTP/1.1 401 Unauthorized\r\nConnection: close\r\nX-SwarmBox-Door: 1\r\nContent-Length: 0\r\n\r\n'); return; }
    if (socket.destroyed) return;
    hold(session, socket, () => socket.destroy());
    cleaned(req, host);
    door.emit('upgrade', req, socket, head);
  });

  return {
    server,
    host: () => setting?.host ?? null,
    /** Another setting, or none: whoever is in through the old one is out. */
    set(o) {
      setting = settingOf(o);
      for (const sid of [...open.keys()]) drop(sid);
      stood.clear();
      failedAt = -Infinity;
      learnedAt = -Infinity;
      return Boolean(setting);
    },
    /** To be called every now and then: ends what is over, and asks about what is open. */
    async tick() {
      for (const all of [...open.values()]) for (const one of [...all]) if (one.until <= now()) one.end();
      for (const [sid, at] of stood) if (!open.has(sid) && now() - at > silentMs) stood.delete(sid);
      if (open.size) await look();
    },
    about: () => ({ sessions: open.size }),
  };
}

/** One call to the service. `refused` on the error: it answered, and the answer is no. */
export async function askService({ service, credential }, call, body) {
  const res = await httpRequest(`${service}/connect/v1/${call}`, { // a POST: it follows no redirect
    method: 'POST', timeoutMs: 8000, maxBytes: 1 << 20, headers: { 'content-type': 'application/json', authorization: `Bearer ${credential}` }, body: JSON.stringify(body),
  });
  if ([400, 401, 403, 410].includes(res.status)) throw Object.assign(new Error(`refused (${res.status})`), { refused: true });
  if (!res.ok) throw new Error(`status ${res.status}`);
  return res.json();
}

/**
 * Follows `<dir>/box.json` and keeps `<run>/door.sock` open while it is there. `run` is a folder of the host's, mounted here and in the connector: neither can
 * put another in its place. A box made without it has no door.
 */
export function serveConnect({ dir, run, connect, changed = () => {}, log = () => {}, everyMs = 2000, tickMs = 30000 }) {
  const file = path.join(dir, 'box.json');
  const sock = path.join(run, 'door.sock');
  let seen = null;
  let listening = false;
  function look() {
    let now = '';
    try { now = fs.readFileSync(file, 'utf8'); } catch (_) {}
    if (now === seen) return;
    seen = now;
    let o = null;
    try { o = JSON.parse(now); } catch (_) {}
    const on = connect.set(o);
    if (now && !on) log('connect: box.json is not whole; nobody is let in');
    if (on && !listening && !fs.existsSync(run)) log(`connect: this box was made without ${run}; it needs a reset`);
    else if (on && !listening) {
      fs.rmSync(sock, { force: true });
      connect.server.listen(sock, () => { fs.chmodSync(sock, 0o600); log(`connect: open for ${connect.host()}`); });
      listening = true;
    } else if (!on && listening) {
      connect.server.close();
      connect.server.closeAllConnections();
      listening = false;
      log('connect: closed');
    }
    changed();
  }
  connect.server.on('error', (err) => { listening = false; seen = null; log(`connect: cannot listen: ${err.message}`); });
  look();
  const timers = [setInterval(look, everyMs), setInterval(() => connect.tick().catch((err) => log(`connect: ${err.message}`)), tickMs)];
  for (const t of timers) t.unref();
  return { look, stop() { timers.forEach(clearInterval); if (listening) { connect.server.close(); connect.server.closeAllConnections(); } } };
}
