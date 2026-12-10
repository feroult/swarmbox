// Who paired a phone through Cloudflare Access (plan D-n; mobile/docs/architecture/06-auth-and-security.md §6.2a).
// Behind the tunnel the app comes through the box's own e-mail login (Access's Managed OAuth, D-m), and Access hands the
// box its assertion of the person in Cf-Access-Jwt-Assertion: a JWT signed (RS256) by the team's keys. This module checks
// it, so that POST /m/v1/pair keeps the person (the e-mail) on the device it registers. A header is only a header: anything
// reaching the web port without Access (the host's 127.0.0.1, a LAN) can send one, so the signature, the issuer (the
// team), the audience (an Access application the box was told about) and the times are all checked, and nothing else.
//
// What the box was told is <state>/swarmbox/mobile-access.json, written by the host (`swarmbox remote setup --mobile`,
// plan 3.5): {"team_domain": "<team>.cloudflareaccess.com", "aud": ["<the application's AUD tag>", ...]}. Without it this
// module accepts nobody, and a device is recorded as paired from the box's host. The team's keys are fetched from
// https://<team_domain>/cdn-cgi/access/certs, kept an hour, fetched again for a key id they do not have (at most once a
// minute). Node's crypto only, no package.
import { createPublicKey, verify as cryptoVerify } from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

import { httpRequest } from './http-client.mjs';
import { mobileStateDir } from './mobile-store.mjs';

export const KEYS_TTL_MS = 60 * 60 * 1000;
export const KEYS_RETRY_MS = 60 * 1000;
const LEEWAY_S = 60;
const TEAM = /^[a-z0-9-]{1,63}\.cloudflareaccess\.com$/;
const AUD = /^[A-Za-z0-9_-]{8,128}$/;
const B64U = /^[A-Za-z0-9_-]+$/;

/** Where the host tells the box about its Access application for /m/*. */
export const accessConfigFile = (env = process.env) => path.join(path.dirname(mobileStateDir(env)), 'mobile-access.json');

/** The config as the box trusts it, or null: a team of Cloudflare's and at least one audience. */
export function readAccessConfig(file) {
  let data;
  try {
    data = JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (_) {
    return null;
  }
  const team = data && typeof data.team_domain === 'string' ? data.team_domain.trim().toLowerCase() : '';
  const aud = Array.isArray(data && data.aud) ? data.aud.filter((a) => typeof a === 'string' && AUD.test(a)) : [];
  if (!TEAM.test(team) || aud.length === 0) return null;
  return { team, aud };
}

async function fetchKeys(team) {
  const res = await httpRequest(`https://${team}/cdn-cgi/access/certs`, { timeoutMs: 5000 });
  if (!res.ok) throw new Error(`the team's keys answered ${res.status}`);
  return res.json();
}

function decodePart(part) {
  if (!B64U.test(part)) return null;
  try {
    return JSON.parse(Buffer.from(part, 'base64url').toString('utf8'));
  } catch (_) {
    return null;
  }
}

/**
 * The checker. `file` is the config (read again when it changes); `fetchJwks(team)` the team's key set ({keys: [JWK]}),
 * replaceable in tests.
 */
export function createAccessVerifier({ file = accessConfigFile(), fetchJwks = fetchKeys, now = () => Date.now(), log = () => {} } = {}) {
  let config = { key: null, value: null };
  let keys = { team: null, at: 0, byKid: new Map() };
  let lastFetch = 0;

  function current() {
    let key;
    try {
      const st = fs.statSync(file);
      key = `${st.mtimeMs}:${st.size}`;
    } catch (_) {
      key = 'none';
    }
    if (key !== config.key) config = { key, value: key === 'none' ? null : readAccessConfig(file) };
    return config.value;
  }

  async function keyFor(team, kid) {
    const t = now();
    const fresh = keys.team === team && t - keys.at < KEYS_TTL_MS;
    if (fresh && keys.byKid.has(kid)) return keys.byKid.get(kid);
    if (fresh && t - lastFetch < KEYS_RETRY_MS) return null; // an unknown key id: not a fetch per request
    lastFetch = t;
    try {
      const set = await fetchJwks(team);
      const byKid = new Map();
      for (const jwk of (set && Array.isArray(set.keys) ? set.keys : [])) {
        if (!jwk || jwk.kty !== 'RSA' || typeof jwk.kid !== 'string') continue;
        try {
          byKid.set(jwk.kid, createPublicKey({ key: jwk, format: 'jwk' }));
        } catch (_) {}
      }
      keys = { team, at: t, byKid };
    } catch (err) {
      log(`mobile: Access's keys could not be read (${err && err.message ? err.message : err}): meanwhile a phone that pairs through Access is recorded without who Access let in`);
      if (keys.team !== team) return null;
    }
    return keys.byKid.get(kid) || null;
  }

  return {
    /** Whether the host told the box about an Access application (then /m/v1 is there, for a phone to pair). */
    configured: () => current() !== null,

    /** The person Access let through for this request ({email, sub}), or null. Never throws. */
    async person(req) {
      const cfg = current();
      const token = req.headers['cf-access-jwt-assertion'];
      if (!cfg || typeof token !== 'string' || token.length > 8192) return null;
      const parts = token.split('.');
      if (parts.length !== 3) return null;
      const header = decodePart(parts[0]);
      const claims = decodePart(parts[1]);
      if (!header || !claims || header.alg !== 'RS256' || typeof header.kid !== 'string' || !B64U.test(parts[2])) return null;
      const key = await keyFor(cfg.team, header.kid);
      if (!key) return null;
      let good = false;
      try {
        good = cryptoVerify('RSA-SHA256', Buffer.from(`${parts[0]}.${parts[1]}`), key, Buffer.from(parts[2], 'base64url'));
      } catch (_) {
        good = false;
      }
      if (!good) return null;
      const t = now() / 1000;
      const auds = Array.isArray(claims.aud) ? claims.aud : [claims.aud];
      if (claims.iss !== `https://${cfg.team}`) return null;
      if (!auds.some((a) => cfg.aud.includes(a))) return null;
      if (typeof claims.exp !== 'number' || claims.exp < t - LEEWAY_S) return null;
      if (typeof claims.nbf === 'number' && claims.nbf > t + LEEWAY_S) return null;
      if (typeof claims.iat === 'number' && claims.iat > t + LEEWAY_S) return null;
      const email = typeof claims.email === 'string' ? claims.email.slice(0, 254) : null;
      const sub = typeof claims.sub === 'string' ? claims.sub.slice(0, 128) : null;
      if (!email && !sub) return null;
      return { email, sub };
    },
  };
}
