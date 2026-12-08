// Lightweight mobile path guard, paired-device disk probe, and Web Studio watching.json
// lifecycle, kept separate from routes-mobile.mjs so an idle Web Studio never loads the
// mobile API stack until a phone is paired or a /m/v1/* request arrives.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

/** The raw path is the mobile API's: /m/ and below, whatever the case. */
export const isMobilePath = (rawUrl) => /^\/m(\/|$|\?)/i.test(rawUrl || '');

/** How long a revoked device's marker keeps /m/v1 active (matches mobile-store.mjs REVOKED_KEPT_MS). */
const REVOKED_KEPT_MS = 30 * 24 * 3600 * 1000;

/** While a client watches, `watching.json` says so until this many seconds from now. */
export const WATCHING_SECONDS = 30;
export const WATCHING_RENEW_MS = 20_000;

/**
 * Cheap disk probe for whether any paired or recently revoked mobile device exists in
 * `<XDG_STATE_HOME>/swarmbox/mobile/devices.json`, without importing the mobile stack.
 * Fails safe (returns true) if devices.json exists and is unreadable/damaged, matching
 * mobile-store.mjs `active()`.
 */
export function hasMobileDevicesOnDisk(env = process.env, now = () => Date.now()) {
  const xdg = env.XDG_STATE_HOME;
  const base = xdg && path.isAbsolute(xdg) ? xdg : path.join(env.HOME || os.homedir(), '.local', 'state');
  const file = path.join(base, 'swarmbox', 'mobile', 'devices.json');
  let st;
  try {
    st = fs.statSync(file);
  } catch (err) {
    if (err && err.code === 'ENOENT') return false;
    return true;
  }
  if (!st.isFile() || st.size === 0) return false;
  try {
    const doc = JSON.parse(fs.readFileSync(file, 'utf8'));
    if (!doc || typeof doc !== 'object' || Array.isArray(doc)) return true;
    const list = doc.devices;
    if (list === undefined) return false;
    if (!Array.isArray(list)) return true;
    if (list.some((d) => d && typeof d.device_id === 'string' && !d.revoked)) return true;
    const since = new Date(Math.floor((now() - REVOKED_KEPT_MS) / 1000) * 1000).toISOString().replace('.000Z', 'Z');
    return list.some((d) => d && d.revoked === true && typeof d.revoked_at === 'string' && d.revoked_at > since);
  } catch (_) {
    return true;
  }
}

/**
 * Keeps `$SB_RUN_DIR/mobile/watching.json` alive while any Web Studio `/ws/events` client is
 * connected so `summary.py` produces AgentSummary without requiring the mobile stack to be loaded.
 * When the mobile stack loads later, `handoff()` transfers active sockets cleanly without deleting
 * `watching.json`.
 */
export function createStudioWatching({
  env = process.env,
  watchRenewMs = WATCHING_RENEW_MS,
  log = console.log,
} = {}) {
  const runDir = env.SB_RUN_DIR || env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox';
  const watchingFile = path.join(runDir, 'mobile', 'watching.json');
  const sockets = new Set();
  let renew = null;

  const writeWatching = () => {
    try {
      const dir = path.dirname(watchingFile);
      fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
      fs.chmodSync(dir, 0o700);
      const tmp = `${watchingFile}.${process.pid}.tmp`;
      fs.writeFileSync(tmp, `${JSON.stringify({ until: Math.floor(Date.now() / 1000) + WATCHING_SECONDS })}\n`, { mode: 0o600 });
      fs.renameSync(tmp, watchingFile);
    } catch (err) {
      log(`studio: watching.json not written: ${err && err.message ? err.message : err}`);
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

  return {
    watchingFile,
    watch(ws) {
      sockets.add(ws);
      ensureWatching();
    },
    unwatch(ws) {
      sockets.delete(ws);
      if (sockets.size === 0) clearWatching();
    },
    /** Stop managing watching.json (without deleting it) and return tracked sockets for handoff to mobile. */
    handoff() {
      if (renew) clearInterval(renew);
      renew = null;
      const prev = [...sockets];
      sockets.clear();
      return prev;
    },
    stop() {
      const had = sockets.size > 0 || renew !== null;
      sockets.clear();
      if (had) clearWatching();
    },
  };
}
