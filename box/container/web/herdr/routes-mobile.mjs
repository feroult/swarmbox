// The mobile API /m/v1 (mobile/docs/architecture/04-contracts.md; the contract in contracts/m-v1): the façade the app talks
// to, beside the Studio's /api/* and never through it. A phone pairs without a code (m-v1 1.8): whatever reaches the web
// port passed the box's Cloudflare Access login (whose person mobile-access.mjs reads, for the device record) or is on the
// box's own host, where the Studio opens without a login anyway. Off with mobile.enabled=0: then /m/v1 is not there, as on
// a box without it. Every route but meta, pair and the two of /auth needs a device's access token; a browser is refused (an Origin or any Sec-Fetch-* header:
// native apps send neither, so this keeps the Studio's pages, any other site and a DNS-rebound page out); answers carry the
// contract's envelope and error body. The router hands every raw path under /m/ here and nowhere else (http-routes.mjs).
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

import { SECURITY_HEADERS } from './http-utils.mjs';
import { buildBriefing, createAttentionEngine } from './attention-engine.mjs';
import { accessConfigFile, createAccessVerifier } from './mobile-access.mjs';
import { AuthError, createMobileAuth } from './mobile-auth.mjs';
import { isoTime, mobileSnapshot, mobileTheme } from './mobile-dto.mjs';
import { createVoiceProbe, handleMobileCommand, voiceAddress } from './mobile-commands.mjs';
import { createJournal } from './mobile-journal.mjs';
import { handleMobileReads } from './mobile-reads.mjs';
import { mobileSysopSettings } from './mobile-sysop.mjs';
import { createMobileStore } from './mobile-store.mjs';
import { readLanguagePrefs } from './agent-language.mjs';
import { DEFAULT_THEME, readSavedTheme } from './themes.mjs';

export const API_VERSION = '1.18';
export const HEARTBEAT_S = 25;
const JOURNAL_DEBOUNCE_MS = 150;

export const MIN_APP_VERSION = '0.1.0';
// Fields on their way out (04 §4.5), announced in /meta until /m/v2.
const DEPRECATIONS = [{ field: 'pair-request.code', since: '1.8', note: 'pairing needs no code: the box ignores it' }];
/** While a phone watches, `watching.json` says so until this many seconds from now, renewed every WATCHING_RENEW_MS. */
export const WATCHING_SECONDS = 30;
export const WATCHING_RENEW_MS = 20_000;
const PREFIX = '/m/v1/';

/** The mobile side of a gateway: its state, its authentication, its journal's epoch, its budgets. */
export function createMobileSide({
  env = process.env,
  store,
  access,
  now = () => Date.now(),
  version,
  log = console.log,
  heartbeatS = HEARTBEAT_S,
  beatMs, // the heartbeat's real interval: heartbeatS's, shorter in the tests
  watchRenewMs = WATCHING_RENEW_MS,
  p1GraceMs,
  p2CoalesceMs,
  longTaskMs,
  relayUrl,
  onPush,
} = {}) {
  const box = store || createMobileStore({ now });
  const sockets = new Set();
  const studioSockets = new Set();
  let journal = null;
  let stopAttentionListen = () => {};
  let pending = null;
  let renew = null;
  // $SB_RUN_DIR/mobile/watching.json: kept alive while any Mobile (/m/v1/events/ws) or Web Studio (/ws/events) client
  // watches so summary.py produces AgentSummary for both surfaces; an `until` in the past stops spending within WATCHING_SECONDS.
  const runDir = env.SB_RUN_DIR || env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox';
  const watchingFile = path.join(runDir, 'mobile', 'watching.json');
  const writeWatching = () => {
    try {
      const dir = path.dirname(watchingFile);
      fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
      fs.chmodSync(dir, 0o700);
      const tmp = `${watchingFile}.${process.pid}.tmp`;
      fs.writeFileSync(tmp, `${JSON.stringify({ until: Math.floor(Date.now() / 1000) + WATCHING_SECONDS })}\n`, { mode: 0o600 });
      fs.renameSync(tmp, watchingFile);
    } catch (err) {
      log(`mobile: watching.json not written: ${err && err.message ? err.message : err}`);
    }
  };
  const ensureWatching = () => {
    if (renew) return;
    writeWatching();
    renew = setInterval(writeWatching, watchRenewMs);
    if (renew.unref) renew.unref();
  };
  const clearWatching = () => {
    if (renew) clearInterval(renew);
    renew = null;
    try {
      fs.rmSync(watchingFile, { force: true });
    } catch (_) {}
  };
  const maybeClearWatching = () => {
    if (sockets.size === 0 && studioSockets.size === 0) clearWatching();
  };
  const side = {
    enabled: env.SWARMBOX_MOBILE_ENABLED !== '0',
    name: (env.SWARMBOX_NAME || 'swarmbox').slice(0, 64),
    version: version || readVersion(),
    store: box,
    auth: createMobileAuth({ store: box, now, log }),
    // Who Access let through (Cf-Access-Jwt-Assertion): a device paired that way keeps the person's e-mail (plan D-n)
    access: access || createAccessVerifier({ file: accessConfigFile(env), now, log }),
    // The voice service (the voice addon's, on loopback) for POST /voice/audio, and whether it answers, for meta.
    voice: voiceAddress(env),
    voiceUp: null,
    /** Whether the mobile side is in use (a phone paired, or one unpaired lately): the journal follows the hub only then. */
    inUse: () => box.active(),
    log,
    // The journal's epoch: one per gateway process (the journal lives in memory), so a restart tells the app to reload.
    epoch: `g${randomBytes(4).toString('hex')}`,
    now,
    heartbeatS,
    beatMs: beatMs || heartbeatS * 1000,
    sockets,
    get journal() {
      return journal;
    },
    head: () => (journal ? journal.head() : `${side.epoch}:0`),

    /** Follows `hub` (session-hub): the journal reads its snapshot as the contract's. */
    attach(hub) {
      stopAttentionListen();
      journal = createJournal({
        epoch: side.epoch,
        now,
        log,
        read: (seq) =>
          mobileSnapshot(hub.buildSnapshot(), {
            seq,
            now: now(),
            home: env.HOME || process.env.HOME,
            readState: side.attention.getReadState(),
          }),
      });
      stopAttentionListen = journal.listen((events) => side.attention.onJournalEvents(events));
    },

    /** The hub broadcast a change: journal it soon (one update for a burst), only while the mobile side is in use. */
    changed() {
      if (!journal || pending || !side.enabled || !side.inUse()) return;
      pending = setTimeout(() => {
        pending = null;
        journal.update();
      }, JOURNAL_DEBOUNCE_MS);
      if (pending.unref) pending.unref();
    },

    /** Whether a phone follows the box now (the hub keeps polling the sysop and the repositories for it). */
    watching: () => sockets.size > 0,
    watchingFile,

    /** An events socket opened: the first one writes watching.json and keeps renewing it. */
    watch(ws) {
      sockets.add(ws);
      ensureWatching();
    },

    /** An events socket closed: when neither Mobile nor Web Studio watches, watching.json goes. */
    unwatch(ws) {
      sockets.delete(ws);
      maybeClearWatching();
    },

    /** A Web Studio /ws/events client connected: keep watching.json alive for AgentSummary parity. */
    watchStudio(ws) {
      studioSockets.add(ws);
      ensureWatching();
    },

    /** A Web Studio /ws/events client disconnected. */
    unwatchStudio(ws) {
      studioSockets.delete(ws);
      maybeClearWatching();
    },

    stop() {
      if (pending) clearTimeout(pending);
      stopAttentionListen();
      side.attention.stop();
      studioSockets.clear();
      clearWatching();
      for (const ws of sockets) {
        try {
          ws.close(1001, 'the box stops');
        } catch (_) {}
      }
    },
  };
  side.attention = createAttentionEngine({
    env,
    now,
    log,
    p1GraceMs,
    p2CoalesceMs,
    longTaskMs,
    relayUrl,
    onPush,
    getBoxId: () => box.boxId(),
    getMobileSockets: () => sockets,
    getHeadSeq: () => side.head(),
  });
  side.voiceUp = createVoiceProbe({ address: side.voice });
  return side;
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

/** A browser's request: an Origin or any fetch metadata (Sec-Fetch-*). Native apps send neither. */
export const fromBrowser = (req) => req.headers.origin !== undefined || Object.keys(req.headers).some((h) => h.startsWith('sec-fetch-'));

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

/** What this box can do now (meta): the sysop, its summaries while it is up and they are not off, worktrees/agents/dialogs/briefing/push.relay, speech. */
async function capabilities(snapshot, m) {
  // the sysop's activity: events, automations, notes; repos.context: the sysop's digests (1.14, mobile-activity.mjs, mobile-context.mjs)
  const out = snapshot.sysop ? ['sysop', 'sysop.activity', 'repos.context'] : [];
  const sysop = snapshot.sysop;
  if (sysop && sysop.up === true && !(sysop.settings && sysop.settings.summaries === 'off')) out.push('summaries');
  out.push('terminal.size', 'terminal.stream');
  if (Array.isArray(snapshot.worktrees)) out.push('worktrees', 'worktrees.detail', 'worktrees.push', 'worktrees.commit', 'repos.main');
  out.push('agents.manage', 'agents.new_folder'); // 1.18: POST /agents with new_folder (new-folder.mjs)
  out.push('dialogs');
  out.push('briefing');
  out.push('push.relay');
  out.push('files', 'previews', 'usage', 'previews.manage', 'agents.park');
  out.push('box.settings');
  out.push('box.admin'); // jobs, restart, stacks, packages, addons, local models (1.14): scope box.admin, step-up always
  try {
    if (await m.voiceUp()) {
      out.push('voice.box_stt');
      out.push('voice.transcribe');
    }
  } catch (_) {}
  return out;
}

export async function handleMobileRoutes(req, res, url, pathname, ctx) {
  const m = ctx.mobile;
  if (!m || !m.enabled || !pathname.startsWith(PREFIX)) return false;
  // Only plain paths: an escaped dot, slash or backslash never reaches a route (no /m/v1/%2e%2e/api/...).
  if (/%2e|%2f|%5c|\\/i.test(req.url.split('?')[0])) return false;
  const seq = m.head();
  const envelope = () => ({ server_time: isoTime(m.now()), seq });
  const send = (status, body, headers = {}) => {
    res.writeHead(status, { ...SECURITY_HEADERS, 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', ...headers });
    res.end(JSON.stringify(body));
    return true;
  };
  const fail = (status, code, message, { retryable = false, headers } = {}) =>
    send(status, { error: { code, message, retryable }, ...envelope() }, headers);

  if (fromBrowser(req)) return fail(403, 'bad_origin', 'the mobile API is for the app, not for pages');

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
          head_seq: m.head(),
          capabilities: await capabilities(snapshot, m),
          min_app_version: MIN_APP_VERSION,
          ...(snapshot.sysop ? { sysop: mobileSysopSettings() } : {}), // its settings and what the box offers (1.14)
          ui_language: readLanguagePrefs().ui,
          theme: mobileTheme(readSavedTheme()) || DEFAULT_THEME, // the Studio's and the cockpit's family (1.12)
          deprecations: DEPRECATIONS,
        });
      }
      case 'POST /pair': {
        const body = await readObject(req, 8 * 1024);
        if ((body.code !== undefined && (typeof body.code !== 'string' || !B64U22.test(body.code))) ||
          typeof body.device_name !== 'string' || !body.device_name.trim() || !SHOWN_NAME.test(body.device_name) ||
          !PLATFORMS.has(body.platform)) {
          return fail(400, 'bad_body', 'pair takes device_public_key, device_name and platform');
        }
        // No code (1.8; an old app's `code` is ignored). Through Access the device keeps who it was (mobile-access.mjs).
        const person = await m.access.person(req);
        const device = await m.auth.pair(body, person);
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
        if (m.journal) return send(200, m.journal.snapshot());
        return send(
          200,
          mobileSnapshot(ctx.hub.buildSnapshot(), {
            seq,
            now: m.now(),
            home: process.env.HOME,
            readState: m.attention.getReadState(),
          }),
        );
      }
      case 'GET /briefing': {
        m.auth.authenticate(req, 'read');
        const since = url.searchParams.get('since');
        if (since !== null && !/^[a-z0-9]{1,16}:\d+$/.test(since)) {
          return fail(400, 'bad_request', 'since must be a valid seq (<epoch>:<n>)');
        }
        const snap = m.journal
          ? m.journal.snapshot()
          : mobileSnapshot(ctx.hub.buildSnapshot(), {
              seq,
              now: m.now(),
              home: process.env.HOME,
              readState: m.attention.getReadState(),
            });
        return send(200, buildBriefing(snap, { sinceSeq: since, now: m.now(), seq: snap.head_seq || m.head() }));
      }
      case 'POST /push/register': {
        const who = m.auth.authenticate(req, 'read');
        const body = await readObject(req, 4 * 1024);
        if (typeof body.token !== 'string' || !body.token.trim() || body.token.length > 512) {
          return fail(400, 'bad_body', 'push register takes {token, platform?, endpoint?, dnd?}');
        }
        if (body.platform !== undefined && !PLATFORMS.has(body.platform)) {
          return fail(400, 'bad_body', 'invalid platform');
        }
        if (body.endpoint !== undefined && (typeof body.endpoint !== 'string' || body.endpoint.length > 1024)) {
          return fail(400, 'bad_body', 'invalid endpoint');
        }
        m.attention.registerPushTarget({
          deviceId: who.deviceId,
          token: body.token.trim(),
          platform: body.platform || 'other',
          endpoint: body.endpoint ? body.endpoint.trim() : null,
          dnd: body.dnd === true,
        });
        return send(200, { ...envelope(), ok: true, registered: true });
      }
      default:
        if (await handleMobileReads(req, res, url, route, { m, ctx, send, envelope })) return true;
        if (await handleMobileCommand(req, res, url, route, { m, ctx, send, envelope })) return true;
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
