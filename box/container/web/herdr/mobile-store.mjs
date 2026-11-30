// The mobile side's state on disk, shared with swarmbox-mobile (container/scripts/swarmbox-mobile.py): <state>/mobile/, 0700,
// each file 0600 and written atomically (a temporary file, then rename), because the command and the gateway are separate
// processes. box.json is the box's id; devices.json the paired phones; pairing.json the open codes as SHA-256 hashes. Every
// read-modify-write holds <state>/mobile/.lock, made exclusively (O_EXCL) by either side, so a revoke and a pairing, or a
// new code and a used one, never undo each other; a lock older than LOCK_STALE_MS is a crashed holder's and is broken.
import { createHash, randomBytes } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

export function mobileStateDir(env = process.env) {
  const xdg = env.XDG_STATE_HOME;
  const base = xdg && path.isAbsolute(xdg) ? xdg : path.join(env.HOME || os.homedir(), '.local', 'state');
  return path.join(base, 'swarmbox', 'mobile');
}

export const LOCK_STALE_MS = 10_000;
/** How long a revoked device's marker keeps /m/v1 there, to tell that phone it was unpaired (as swarmbox-mobile). */
export const REVOKED_KEPT_MS = 30 * 24 * 3600 * 1000;
const LOCK_WAIT_MS = 2_000;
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
    const tmp = file(`.${name}.${randomBytes(6).toString('hex')}`);
    fs.writeFileSync(tmp, `${JSON.stringify(data, null, 1)}\n`, { mode: 0o600 });
    fs.renameSync(tmp, file(name));
  }

  const iso = (ms) => new Date(Math.floor(ms / 1000) * 1000).toISOString().replace('.000Z', 'Z');

  /** The open (not ended) codes' hashes. */
  function openCodes() {
    const t = iso(now());
    const codes = read('pairing.json', {}).codes;
    return (Array.isArray(codes) ? codes : []).filter((c) => c && typeof c.code_sha256 === 'string' && c.expires_at > t);
  }

  function devices() {
    const list = read('devices.json', {}).devices;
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
     * Whether the mobile side is in use: a phone is paired, a code is open, or a phone was unpaired in the last
     * REVOKED_KEPT_MS (so it hears device_revoked). Otherwise /m/v1 is not there.
     */
    active() {
      if (devices().length > 0 || openCodes().length > 0) return true;
      const list = read('devices.json', {}).devices;
      const since = iso(now() - REVOKED_KEPT_MS);
      return Array.isArray(list) && list.some((d) => d && d.revoked === true && typeof d.revoked_at === 'string' && d.revoked_at > since);
    },

    /** Uses a pairing code once: true when it was open, and it is closed from now on. */
    consumeCode(code) {
      if (typeof code !== 'string') return false;
      const hash = createHash('sha256').update(code, 'ascii').digest('hex');
      return locked(() => {
        const open = openCodes();
        if (!open.some((c) => c.code_sha256 === hash)) return false;
        write('pairing.json', { schema: 1, codes: open.filter((c) => c.code_sha256 !== hash) });
        return true;
      });
    },

    /** Registers a paired phone and answers its record. */
    addDevice({ name, platform, publicKey, scopes, pairedBy = 'code', email = null }) {
      const record = {
        device_id: `d_${randomBytes(8).toString('hex')}`,
        name,
        platform,
        public_key: publicKey,
        scopes,
        paired_at: iso(now()),
        paired_by: pairedBy, // 'code', or 'access' (the e-mail login, plan D-n)
        email, // who Access let through, for a device paired that way
        last_seen: null,
      };
      locked(() => {
        const list = read('devices.json', {}).devices;
        write('devices.json', { schema: 1, devices: [...(Array.isArray(list) ? list : []), record] });
      });
      return record;
    },

    /** Notes when a device last logged in (for spotting one nobody knows: `swarmbox mobile devices`). */
    touch(deviceId) {
      locked(() => {
        const list = read('devices.json', {}).devices;
        if (!Array.isArray(list)) return;
        write('devices.json', {
          schema: 1,
          devices: list.map((d) => (d && d.device_id === deviceId ? { ...d, last_seen: iso(now()) } : d)),
        });
      });
    },
  };
}
