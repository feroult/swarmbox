// The mobile side's authentication (mobile/docs/architecture/06-auth-and-security.md §6.2–6.3; the contract's pairing and
// signing rules in contracts/README.md). A device holds an ECDSA P-256 key; it pairs once, without a code, then logs in
// by signing a nonce, for an opaque access token of 15 minutes. Nonces and tokens live in this process only: a restart of
// the gateway means one more challenge. Node's WebCrypto only, no package.
import { createHash, randomBytes, timingSafeEqual, webcrypto } from 'node:crypto';

const { subtle } = webcrypto;

export const CHALLENGE_SECONDS = 60;
export const TOKEN_SECONDS = 15 * 60;
export const MAX_CHALLENGES = 1000;
export const TOKENS_PER_DEVICE = 8;
// The box's administration (m-v1 1.14): a paired phone's by default, as the Studio's Settings are the logged-in browser's (the
// phone came through the same Access login and holds its own key); every call with it needs step-up, and the owner takes it
// from one phone, or gives it back, with `swarmbox-mobile admin DEVICE off|on`.
export const ADMIN_SCOPE = 'box.admin';
export const DEFAULT_SCOPES = ['read', 'goal', 'approve', 'approve.high', 'terminal.read', 'terminal.write', 'agents.manage', 'files.read', ADMIN_SCOPE];

const B64U = /^[A-Za-z0-9_-]+$/;

// Signed commands (contracts/README.md, signed commands; box/docs/sysop-first-design.md §11).
export const SIGNATURE_SKEW_SECONDS = 60;
export const SIGNATURE_KEY_KEPT_MS = 10 * 60 * 1000;
export const MAX_SEEN_KEYS = 10_000;
export const STEP_UP_LEASE_MS = 30_000;
export const MAX_STEP_UP_LEASES = 1000;
// v1 ts=<unix seconds> key=<22 base64url> [step_up=1] sig=<P1363, 64 bytes as 86 base64url>: the one spelling, nothing else.
const SIGNATURE_HEADER = /^v1 ts=(0|[1-9][0-9]{0,11}) key=([A-Za-z0-9_-]{22})( step_up=1)? sig=([A-Za-z0-9_-]{86})$/;

/** The X-SB-Signature header's parts, or null when it is not the contract's spelling. */
export function parseSignatureHeader(value) {
  const m = typeof value === 'string' ? SIGNATURE_HEADER.exec(value) : null;
  return m ? { ts: Number(m[1]), key: m[2], stepUp: Boolean(m[3]), sig: m[4] } : null;
}

/** The text a command's signature is over: method, path with its query as sent, sha256 hex of the body, key, ts, device, box. */
export function commandSignedText({ method, path, body, key, ts, deviceId, boxId }) {
  const hash = createHash('sha256').update(body || Buffer.alloc(0)).digest('hex');
  return [method, path, hash, key, String(ts), deviceId, boxId].join('\n');
}

/** A refusal with the contract's error code (04 §4.1) and its HTTP status. */
export class AuthError extends Error {
  constructor(status, code, message, { retryable = false, retryAfter = null } = {}) {
    super(message);
    this.status = status;
    this.code = code;
    this.retryable = retryable;
    this.retryAfter = retryAfter;
  }
}

/** Whether `signature` (P1363, base64url) is `message` signed by `publicKey` (SPKI DER, base64url): ECDSA P-256 / SHA-256. */
export async function verifySignature(publicKey, message, signature) {
  if (typeof publicKey !== 'string' || typeof signature !== 'string' || !B64U.test(publicKey) || !B64U.test(signature)) {
    return false;
  }
  const sig = Buffer.from(signature, 'base64url');
  if (sig.length !== 64) return false;
  let key;
  try {
    key = await subtle.importKey('spki', Buffer.from(publicKey, 'base64url'), { name: 'ECDSA', namedCurve: 'P-256' }, false, [
      'verify',
    ]);
  } catch (_) {
    return false;
  }
  return subtle.verify({ name: 'ECDSA', hash: 'SHA-256' }, key, sig, new TextEncoder().encode(message));
}

/** Whether `publicKey` is an ECDSA P-256 public key the gateway can use. */
export async function isP256PublicKey(publicKey) {
  if (typeof publicKey !== 'string' || !B64U.test(publicKey)) return false;
  try {
    await subtle.importKey('spki', Buffer.from(publicKey, 'base64url'), { name: 'ECDSA', namedCurve: 'P-256' }, false, ['verify']);
    return true;
  } catch (_) {
    return false;
  }
}

/** A budget of `limit` uses per `windowMs`. */
export function createRateLimit({ limit, windowMs, now = () => Date.now() }) {
  let start = now();
  let used = 0;
  const roll = () => {
    const t = now();
    if (t - start >= windowMs) {
      start = t;
      used = 0;
    }
  };
  return {
    /** Uses one: whether it was still in the budget. */
    take() {
      roll();
      used += 1;
      return used <= limit;
    },
    /** Whether the budget is used up (without using it). */
    spent() {
      roll();
      return used >= limit;
    },
    retryAfterSeconds() {
      return Math.max(1, Math.ceil((start + windowMs - now()) / 1000));
    },
  };
}

/**
 * Behind the voice front every call comes from 127.0.0.1, so no budget is an address's. A wrong guess (a code, a device, a
 * challenge, a signature) is charged to one shared budget of failures, so a flood of them slows guessing without costing
 * anything to calls that succeed; a paired device's own logins have a budget of their own, which a stranger's flood never
 * touches. The maps a stranger can grow (challenges) are capped; a device keeps its last TOKENS_PER_DEVICE tokens.
 */
export function createMobileAuth({ store, now = () => Date.now(), log = () => {} }) {
  const challenges = new Map(); // nonce -> { deviceId, expires }
  const tokens = new Map(); // token -> { deviceId, scopes, expires }
  const failures = createRateLimit({ limit: 30, windowMs: 60_000, now });
  // New devices, shared: pairing needs no code, so this keeps a looping client from filling devices.json.
  const pairings = createRateLimit({ limit: 30, windowMs: 60_000, now });
  const perDevice = new Map(); // deviceId -> budget of its challenges and logins
  const seenKeys = new Map(); // `${deviceId} ${key}` -> when it may be used again (a signed command's key, once)
  const stepUpLeases = new Map(); // `${deviceId}\0${agentId}` -> expires ms (strictly for terminal.write / dialog on that pair; NEVER approve.high)
  const PER_DEVICE = { limit: 30, windowMs: 60_000, now };

  function dropDeviceLeases(deviceId) {
    const prefix = `${deviceId}\0`;
    for (const k of stepUpLeases.keys()) if (k.startsWith(prefix)) stepUpLeases.delete(k);
  }

  function sweep() {
    const t = now();
    for (const [k, v] of challenges) if (v.expires <= t) challenges.delete(k);
    for (const [k, v] of tokens) if (v.expires <= t) tokens.delete(k);
    for (const id of perDevice.keys()) if (!store.device(id)) perDevice.delete(id);
    for (const [k, until] of seenKeys) if (until <= t) seenKeys.delete(k);
    for (const [k, until] of stepUpLeases) {
      const sep = k.indexOf('\0');
      const devId = sep >= 0 ? k.slice(0, sep) : '';
      if (until <= t || !store.device(devId)) stepUpLeases.delete(k);
    }
  }

  const busy = (budget, why) =>
    new AuthError(429, 'rate_limited', why, { retryable: true, retryAfter: budget.retryAfterSeconds() });

  /** A refusal for a wrong guess: charged to the failures' budget. */
  function failed(err) {
    failures.take();
    return err;
  }

  /** The guesser's gate: refuses at once while the failures' budget is spent. */
  function gate() {
    if (failures.spent()) throw busy(failures, 'too many failed calls: wait');
  }

  function deviceBudget(deviceId) {
    let budget = perDevice.get(deviceId);
    if (!budget) perDevice.set(deviceId, (budget = createRateLimit(PER_DEVICE)));
    if (!budget.take()) throw busy(budget, 'too many logins for this device: wait');
  }

  return {
    /**
     * POST /pair: a P-256 key, no code (m-v1 1.8), with the `person` Access let through when it came that way (checked by
     * the caller, mobile-access.mjs); the device record.
     */
    async pair({ device_public_key: publicKey, device_name: name, platform }, person = null) {
      gate();
      if (!(await isP256PublicKey(publicKey))) {
        throw failed(new AuthError(400, 'bad_body', 'device_public_key is not a P-256 SPKI key'));
      }
      // The same key again (an app that lost the answer, or paired twice): the device it already is, not one more toward
      // MAX_DEVICES. A revoked device's key pairs anew (devices() keeps only the paired ones).
      const again = store.devices().find((d) => d.public_key === publicKey);
      if (again) {
        log(`mobile: ${again.device_id} paired again with the same key; unpair: swarmbox mobile revoke ${again.device_id}`);
        return again;
      }
      if (!pairings.take()) throw busy(pairings, 'too many new devices: wait');
      const through = person ? { pairedBy: 'access', email: person.email || person.sub } : { pairedBy: 'local' };
      let device;
      try {
        device = store.addDevice({ name, platform, publicKey, scopes: DEFAULT_SCOPES, ...through });
      } catch (err) {
        if (err.code !== 'device_cap') throw err;
        // 04 §4.1's 422 (show, never retry): waiting does not help, revoking an old phone does.
        throw new AuthError(422, 'blocked_action',
          'the box has as many paired devices as it keeps: revoke an old one first (swarmbox mobile revoke <device>)');
      }
      const who = person ? ` through Access as ${JSON.stringify(through.email)}` : '';
      log(`mobile: paired ${device.device_id} (${JSON.stringify(name)}, ${platform})${who}; unpair: swarmbox mobile revoke ${device.device_id}`);
      return device;
    },

    /** POST /auth/challenge: a nonce for a paired device, once, for CHALLENGE_SECONDS. */
    challenge(deviceId) {
      sweep();
      if (!store.device(deviceId)) {
        gate();
        throw failed(new AuthError(403, 'device_revoked', 'this device is not paired with the box'));
      }
      deviceBudget(deviceId);
      if (challenges.size >= MAX_CHALLENGES) throw busy(failures, 'too many open challenges: wait');
      const nonce = randomBytes(16).toString('base64url');
      challenges.set(nonce, { deviceId, expires: now() + CHALLENGE_SECONDS * 1000 });
      return { nonce, expires_in: CHALLENGE_SECONDS };
    },

    /** POST /auth/token: the nonce signed with the device key, for an access token. */
    async token({ device_id: deviceId, nonce, signature }) {
      sweep();
      const pending = challenges.get(nonce);
      challenges.delete(nonce); // once, whatever happens next
      if (!pending || pending.deviceId !== deviceId) {
        gate();
        throw failed(new AuthError(401, 'bad_challenge', 'no such challenge: ask for a new one'));
      }
      const device = store.device(deviceId);
      if (!device) throw new AuthError(403, 'device_revoked', 'this device is not paired with the box');
      deviceBudget(deviceId);
      const message = `${nonce}.${deviceId}.${store.boxId()}`;
      if (!(await verifySignature(device.public_key, message, signature))) {
        throw failed(new AuthError(403, 'bad_signature', 'the signature is not this device key\'s'));
      }
      const token = randomBytes(32).toString('base64url');
      tokens.set(token, { deviceId, scopes: device.scopes, expires: now() + TOKEN_SECONDS * 1000 });
      const mine = [...tokens].filter(([, v]) => v.deviceId === deviceId);
      for (const [old] of mine.slice(0, Math.max(0, mine.length - TOKENS_PER_DEVICE))) tokens.delete(old);
      try {
        store.touch(deviceId);
      } catch (_) {
        // last_seen is a convenience: a busy state file never refuses a login.
      }
      return { access_token: token, expires_in: TOKEN_SECONDS, scopes: device.scopes };
    },

    /** The device a request is from (Authorization: Bearer), still paired, with the scope it needs; or an AuthError. */
    authenticate(req, scope = 'read') {
      const header = req.headers.authorization || '';
      const given = header.startsWith('Bearer ') ? header.slice(7) : '';
      if (!given) throw new AuthError(401, 'bad_token', 'an access token is needed (POST /m/v1/auth/token)');
      sweep();
      let found = null;
      const candidate = Buffer.from(given);
      for (const [token, value] of tokens) {
        const known = Buffer.from(token);
        if (known.length === candidate.length && timingSafeEqual(known, candidate)) found = value;
      }
      if (!found) throw new AuthError(401, 'token_expired', 'the access token is unknown or ended: log in again');
      const device = store.device(found.deviceId);
      if (!device) {
        for (const [token, value] of tokens) if (value.deviceId === found.deviceId) tokens.delete(token);
        dropDeviceLeases(found.deviceId);
        throw new AuthError(403, 'device_revoked', 'this device was unpaired');
      }
      // box.admin is the device's as the box holds it now (given or taken back with swarmbox-mobile admin), not as at its login
      const has = scope === ADMIN_SCOPE ? Array.isArray(device.scopes) && device.scopes.includes(scope) : found.scopes.includes(scope);
      if (!has) throw new AuthError(403, 'scope_denied', `this device may not ${scope}`);
      return { deviceId: found.deviceId, scopes: found.scopes, expires: found.expires };
    },

    /**
     * A signed command (X-SB-Signature) of `who` (authenticate's answer): its signature over the method, the raw path with
     * its query, the raw body's SHA-256, its key, its ts, the device and the box. A missing or garbled header or a wrong
     * signature is 403 bad_signature (charged to the failures' budget); a ts more than a minute off 401 stale_signature; a
     * key this device used in the last 10 minutes 409 idempotency_conflict. Answers whether the app attested a step-up.
     */
    async verifyCommand(req, who, body) {
      gate();
      const header = parseSignatureHeader(req.headers['x-sb-signature']);
      if (!header) {
        throw failed(new AuthError(403, 'bad_signature', 'a command needs X-SB-Signature: v1 ts=<s> key=<22 b64u> sig=<b64u>'));
      }
      if (Math.abs(now() / 1000 - header.ts) > SIGNATURE_SKEW_SECONDS) {
        throw new AuthError(401, 'stale_signature', 'the signature\'s time is more than a minute from the box\'s clock');
      }
      const device = store.device(who.deviceId);
      if (!device) throw new AuthError(403, 'device_revoked', 'this device was unpaired');
      const text = commandSignedText({
        method: req.method,
        path: req.url,
        body,
        key: header.key,
        ts: header.ts,
        deviceId: who.deviceId,
        boxId: store.boxId(),
      });
      if (!(await verifySignature(device.public_key, text, header.sig))) {
        throw failed(new AuthError(403, 'bad_signature', 'the signature is not this device key\'s'));
      }
      sweep();
      const seen = `${who.deviceId} ${header.key}`;
      if (seenKeys.has(seen)) throw new AuthError(409, 'idempotency_conflict', 'this command was already taken (its key was used)');
      // Bounded: the oldest go first (a key older than the skew is refused by its ts anyway).
      while (seenKeys.size >= MAX_SEEN_KEYS) seenKeys.delete(seenKeys.keys().next().value);
      seenKeys.set(seen, now() + SIGNATURE_KEY_KEPT_MS);
      return { stepUp: header.stepUp };
    },

    /**
     * Grants a 30s step-up lease scoped strictly to (deviceId, agentId).
     * Accepted ONLY for terminal.write / dialog/:option_id on that same pair; NEVER for approve.high.
     */
    grantStepUpLease(deviceId, agentId) {
      if (typeof deviceId !== 'string' || !deviceId || typeof agentId !== 'string' || !agentId) return;
      sweep();
      const k = `${deviceId}\0${agentId}`;
      stepUpLeases.delete(k);
      while (stepUpLeases.size >= MAX_STEP_UP_LEASES) stepUpLeases.delete(stepUpLeases.keys().next().value);
      stepUpLeases.set(k, now() + STEP_UP_LEASE_MS);
    },

    /** Whether (deviceId, agentId) holds an active, non-expired step-up lease and the device is still paired. */
    hasStepUpLease(deviceId, agentId) {
      if (typeof deviceId !== 'string' || !deviceId || typeof agentId !== 'string' || !agentId) return false;
      sweep();
      if (!store.device(deviceId)) {
        dropDeviceLeases(deviceId);
        return false;
      }
      const until = stepUpLeases.get(`${deviceId}\0${agentId}`);
      return typeof until === 'number' && until > now();
    },

    /** Revokes step-up lease(s) for an agent (or a specific (deviceId, agentId) pair). */
    revokeStepUpLease(agentId, deviceId = null) {
      if (typeof agentId !== 'string' || !agentId) return;
      if (deviceId) {
        stepUpLeases.delete(`${deviceId}\0${agentId}`);
        return;
      }
      const suffix = `\0${agentId}`;
      for (const k of stepUpLeases.keys()) if (k.endsWith(suffix)) stepUpLeases.delete(k);
    },
  };
}
