// The mobile side's state on disk, shared with swarmbox-mobile (container/scripts/swarmbox-mobile.py): <state>/mobile/, 0700,
// each file 0600 and written atomically (a temporary file, then rename), because the command and the gateway are separate
// processes. box.json is the box's id; devices.json the paired phones (a pairing.json of the former pairing codes is left
// unread). Every read-modify-write holds <state>/mobile/.lock, made exclusively (O_EXCL) by either side, so a revoke and a
// pairing never undo each other; a lock older than LOCK_STALE_MS is a crashed holder's and is broken. A devices.json that is not a
// devices file (not JSON, no "devices" list, a newer schema) is never rewritten (as swarmbox-mobile promises): reading it throws
// DamagedStateFile, so no phone is told it was unpaired and no pairing replaces the file; the user moves it away.
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { readStateJson, writeJsonAtomic } from './state-file.mjs';

export function mobileStateDir(env = process.env) {
  const xdg = env.XDG_STATE_HOME;
  const base = xdg && path.isAbsolute(xdg) ? xdg : path.join(env.HOME || os.homedir(), '.local', 'state');
  return path.join(base, 'swarmbox', 'mobile');
}

export const LOCK_STALE_MS = 10_000;
/** How long a revoked device's marker keeps /m/v1 there, to tell that phone it was unpaired (as swarmbox-mobile). */
export const REVOKED_KEPT_MS = 30 * 24 * 3600 * 1000;
/** The most phones paired at once: a new one needs an old one revoked first (`swarmbox mobile revoke`). */
export const MAX_DEVICES = 20;
const LOCK_WAIT_MS = 2_000;
const DEVICES_SCHEMA = 1;
const ADMIN_PAIRING = 'admin-pairing.json';
const pause = (ms) => Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);

export function createMobileStore({ dir = mobileStateDir(), now = () => Date.now() } = {}) {
  const file = (name) => path.join(dir, name);

  /** Runs `fn` holding the state's lock (shared with swarmbox-mobile). Throws when the lock stays held. */
  function locked(fn) {
    fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
    const lock = file('.lock');
    const until = Date.now() + LOCK_WAIT_MS;
    for (;;) {
      try {
        fs.closeSync(fs.openSync(lock, 'wx', 0o600));
        break;
      } catch (err) {
        if (err.code !== 'EEXIST') throw err;
        try {
          if (Date.now() - fs.statSync(lock).mtimeMs > LOCK_STALE_MS) fs.rmSync(lock, { force: true });
        } catch (_) {}
        if (Date.now() > until) throw new Error('the mobile state is locked');
        pause(10);
      }
    }
    try {
      return fn();
    } finally {
      fs.rmSync(lock, { force: true });
    }
  }

  function read(name, fallback) {
    try {
      return JSON.parse(fs.readFileSync(file(name), 'utf8'));
    } catch (_) {
      return fallback;
    }
  }

  function write(name, data) {
    fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
    fs.chmodSync(dir, 0o700);
    writeJsonAtomic(file(name), data, { indent: 1, fsync: true });
  }

  /** devices.json as it is on disk ({} when missing), with its every key; throws DamagedStateFile when it is not a devices file. */
  function devicesDoc() {
    const r = readStateJson(file('devices.json'), {
      knownSchema: DEVICES_SCHEMA,
      check: (d) => d.devices === undefined || Array.isArray(d.devices),
    });
    if (r.state === 'damaged') throw r.error;
    return r.data || {};
  }

  function writeDevices(doc, list) {
    write('devices.json', { ...doc, schema: DEVICES_SCHEMA, devices: list });
  }

  const iso = (ms) => new Date(Math.floor(ms / 1000) * 1000).toISOString().replace('.000Z', 'Z');

  /** Whether the owner opened the admin pairing (admin-pairing.json, written by swarmbox-mobile) and it has not ended. */
  function adminPairingOpen() {
    const open = read(ADMIN_PAIRING, null);
    const until = open && typeof open.until === 'string' ? Date.parse(open.until) : NaN;
    return Number.isFinite(until) && until > now();
  }

  function devices() {
    const list = devicesDoc().devices;
    return Array.isArray(list) ? list.filter((d) => d && typeof d.device_id === 'string' && !d.revoked) : [];
  }

  return {
    dir,

    /** The box's id, made once by whichever side comes first. */
    boxId() {
      const box = read('box.json', {});
      if (typeof box.box_id === 'string') return box.box_id;
      return locked(() => {
        const again = read('box.json', {});
        if (typeof again.box_id === 'string') return again.box_id;
        const made = { box_id: `bx_${randomBytes(6).toString('hex')}`, created_at: iso(now()) };
        write('box.json', made);
        return made.box_id;
      });
    },

    devices,

    device(deviceId) {
      return devices().find((d) => d.device_id === deviceId) || null;
    },

    /**
     * Whether the mobile side is in use: a phone is paired, or one was unpaired in the last REVOKED_KEPT_MS (so it still
     * hears device_revoked). The journal follows the box only then.
     */
    active() {
      let list;
      try {
        if (devices().length > 0) return true;
        list = devicesDoc().devices;
      } catch (_) {
        return true; // a damaged devices.json may still name phones: keep following the box for them
      }
      const since = iso(now() - REVOKED_KEPT_MS);
      return Array.isArray(list) && list.some((d) => d && d.revoked === true && typeof d.revoked_at === 'string' && d.revoked_at > since);
    },

    /**
     * Registers a paired phone and answers its record; throws an Error of code 'device_cap' past MAX_DEVICES. `adminScope`: the
     * scope it also gets when the owner opened the box's admin pairing (`swarmbox-mobile admin allow`: admin-pairing.json, until a
     * moment), which this pairing then closes; never otherwise.
     */
    addDevice({ name, platform, publicKey, scopes, pairedBy = 'local', email = null, adminScope = null }) {
      const record = {
        device_id: `d_${randomBytes(8).toString('hex')}`,
        name,
        platform,
        public_key: publicKey,
        scopes,
        paired_at: iso(now()),
        paired_by: pairedBy, // 'access' (the e-mail login, plan D-n) or 'local' (the box's host); 'code' before m-v1 1.8
        email, // who Access let through, for a device paired that way
        last_seen: null,
      };
      locked(() => {
        if (devices().length >= MAX_DEVICES) {
          throw Object.assign(new Error(`${MAX_DEVICES} devices are paired already`), { code: 'device_cap' });
        }
        const doc = devicesDoc();
        if (adminScope && adminPairingOpen()) {
          record.scopes = [...scopes, adminScope];
          fs.rmSync(file(ADMIN_PAIRING), { force: true }); // one phone per opening
        }
        writeDevices(doc, [...(Array.isArray(doc.devices) ? doc.devices : []), record]);
      });
      return record;
    },

    /** Notes when a device last logged in (for spotting one nobody knows: `swarmbox mobile devices`). */
    touch(deviceId) {
      locked(() => {
        const doc = devicesDoc();
        if (!Array.isArray(doc.devices)) return;
        writeDevices(doc, doc.devices.map((d) => (d && d.device_id === deviceId ? { ...d, last_seen: iso(now()) } : d)));
      });
    },
  };
}
