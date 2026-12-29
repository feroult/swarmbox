// The paired devices: who they are, what each may do, and whether a request is really of one (contracts/gateway-v1). Nothing here knows an address of the
// other APIs: that is rights.mjs.
import fs from 'node:fs';
import path from 'node:path';
import { Lines, readJson, writeJson } from '../api/files.mjs';
import { newId } from '../api/ids.mjs';
import { Refusal, badRequest, notFound } from '../api/refusal.mjs';
import { time } from '../api/words.mjs';
import { holds, isKey, onceOf, read, signedText } from './keys.mjs';

export const ALL = ['see', 'talk', 'approve', 'files', 'terminals', 'manage'];
const MOST = 20;
const SKEW_MS = 60000;
const SEEN_EVERY_MS = 300000;
const MINUTE = 60000;
const TRIES = 30;      // wrong signatures, or new devices, in a minute, from everybody together: behind a tunnel nobody has an address of their own

/** `take()`: whether there was still one in this minute. */
function budget(now) {
  let since = -Infinity;
  let used = 0;
  const roll = () => { if (now() - since >= MINUTE) { since = now(); used = 0; } };
  return { take() { roll(); used += 1; return used <= TRIES; }, spent() { roll(); return used >= TRIES; } };
}
const tooMany = (why) => new Refusal('too_many', why, 429, true);

export class Devices {
  /** `box()`: { id, name } of this box, or null while the core never said it. */
  constructor({ dir, box, now = Date.now, log = () => {} }) {
    Object.assign(this, { file: path.join(dir, 'devices.json'), box, now, log, wrong: budget(now), fresh: budget(now), open: new Map() });
    fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
    const kept = readJson(this.file);
    if (!kept && fs.existsSync(this.file)) { // never written over: it says who was let in
      const aside = `${this.file}.damaged-${now()}`;
      fs.renameSync(this.file, aside);
      log(`the list of devices could not be read; it is kept as ${path.basename(aside)}, and each device must pair again`);
    }
    // on the disk too: a signature is good for a minute, and the gateway starts again in one second
    this.taken = new Lines(path.join(dir, 'signatures.jsonl'));
    this.used = new Map(this.taken.read().filter((x) => Array.isArray(x) && x[1] >= now()));
    this.taken.replace([...this.used]);
    this.written = this.used.size;
    this.all = new Map(((kept && kept.devices) || []).map((d) => [d.id, d]));
  }

  save() { writeJson(this.file, { devices: [...this.all.values()] }); }

  /** What anybody may know of one: neither its key nor where its notices go. */
  view(d) {
    return {
      id: d.id, name: d.name, platform: d.platform, permissions: d.permissions, paired_at: time(d.paired_at), seen_at: d.seen_at ? time(d.seen_at) : null,
      online: Boolean((this.open.get(d.id) || new Set()).size), notices: d.notices ? { about: d.notices.about, language: d.notices.language } : null,
    };
  }

  list() { return [...this.all.values()].map((d) => this.view(d)); }
  get(id) { const d = this.all.get(id); if (!d) throw notFound('device'); return d; }

  async pair({ public_key: key, name, platform }) {
    if (!this.box()) throw new Refusal('unavailable', 'the box is starting', 503, true);
    if (!await isKey(key)) throw badRequest('public_key is not a P-256 key');
    let d = [...this.all.values()].find((x) => x.public_key === key);
    if (!d) {
      if (!this.fresh.take()) throw tooMany('too many new devices: wait a minute');
      if (this.all.size >= MOST) throw new Refusal('too_many_devices', `the box keeps ${MOST} devices: revoke one first`, 409);
      d = { id: newId('dev'), name, platform, public_key: key, permissions: [...ALL], paired_at: this.now(), seen_at: null, notices: null };
      this.all.set(d.id, d);
      this.save();
      this.log(`paired ${d.id} (${JSON.stringify(name)}, ${platform})`);
    }
    return { device: this.view(d), box_id: this.box().id };
  }

  /** Who says that they signed, before anything of what they send is read: { device, ts, confirmed, sig }. */
  claim(signature) {
    if (!this.box()) throw new Refusal('unavailable', 'the box is starting', 503, true);
    const s = read(signature);
    if (!s) throw new Refusal('unsigned', 'this needs the signature of a paired device', 401);
    if (this.wrong.spent()) throw tooMany('too many wrong signatures: wait a minute');
    if (!this.all.has(s.device)) { this.wrong.take(); throw new Refusal('unpaired', 'this device is not paired with the box', 403); }
    if (Math.abs(this.now() - s.ts) > SKEW_MS) throw new Refusal('stale', 'the signature is more than a minute from the clock of the box', 401, true);
    return s;
  }

  /** Whether they did: { device, confirmed }. `url`: as it was sent, without the signature. */
  async prove(s, { method, url, body }) {
    const d = this.all.get(s.device);
    const good = d && await holds(d.public_key, signedText({ method, url, body, ts: s.ts, device: d.id, box: this.box().id, confirmed: s.confirmed }), s.sig);
    if (!this.all.has(s.device)) throw new Refusal('unpaired', 'this device is not paired with the box', 403); // revoked meanwhile
    if (!good) { this.wrong.take(); throw new Refusal('unsigned', 'the signature is not of this device, or not of this request', 401); }
    this.once(onceOf(s.sig));
    if (!d.seen_at || this.now() - d.seen_at > SEEN_EVERY_MS) { d.seen_at = this.now(); this.save(); }
    return { device: d, confirmed: s.confirmed };
  }

  once(sig) {
    for (const [other, until] of this.used) { if (until >= this.now()) break; this.used.delete(other); } // in the order they came
    if (this.used.has(sig)) throw new Refusal('stale', 'this signature was used: sign again', 401, true);
    const until = this.now() + 2 * SKEW_MS;
    this.used.set(sig, until);
    try {
      if (this.written > 2 * this.used.size + 1000) { this.taken.replace([...this.used]); this.written = this.used.size; } else { this.taken.add([sig, until]); this.written += 1; }
    } catch (err) { if (this.full !== err.code) this.log(`the signatures that were used are only in memory: ${err.message}`); this.full = err.code; } // a full disk shuts nobody out
  }

  /** `by`: the device that asks for it, null for the owner. */
  change(id, { name, permissions, notices }, by) {
    const d = this.get(id);
    if (by && (by.id !== id || permissions)) throw new Refusal('forbidden', 'a device does not give permissions', 403);
    if (!by && notices) throw badRequest('only the device knows where its notices go');
    if (name !== undefined) d.name = name;
    if (permissions) d.permissions = ALL.filter((p) => permissions.includes(p));
    if (notices !== undefined) d.notices = notices;
    this.save();
    if (permissions && !permissions.includes('see')) this.drop(id);
    return this.view(d);
  }

  revoke(id, by) {
    const d = this.get(id);
    if (by && by.id !== id) throw new Refusal('forbidden', 'a device revokes only itself', 403);
    this.all.delete(id);
    this.save();
    this.drop(id);
    this.log(`revoked ${id} (${JSON.stringify(d.name)})`);
  }

  /** What a device has open, so that it falls with the device. */
  hold(id, socket) {
    if (!this.open.has(id)) this.open.set(id, new Set());
    const mine = this.open.get(id);
    mine.add(socket);
    socket.on('close', () => { mine.delete(socket); if (!mine.size) this.open.delete(id); });
  }

  drop(id) { for (const s of [...(this.open.get(id) || [])]) s.destroy(); }
}
