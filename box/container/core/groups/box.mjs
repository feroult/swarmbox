// The box itself, from inside: restarting, resetting, updating and rebuilding it through the warden of its host (docs/warden-design.md), and
// whether a newer release is out.
import fs from 'node:fs';
import path from 'node:path';
import { readJson, writeJson } from '../../api/files.mjs';
import { jsonOf, lastLines } from '../../api/run.mjs';
import { Refusal } from '../../api/refusal.mjs';
import { line, refuse } from './programs.mjs';

const BIN = 'swarmbox-box';
const MINUTE = 60000;
const LASTS = { restart: 10 * MINUTE, reset: 10 * MINUTE, release: 10 * MINUTE, update: 40 * MINUTE, rebuild: 120 * MINUTE };
const VERSION = /^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$/;
const NOTHING = { current: null, latest: null, newer: false, checked: null, error: 'the check failed', notes: [] };
const FIRST_MS = MINUTE;
const EVERY_MS = 60 * MINUTE;

const HERE = '/usr/local/share/swarmbox';
const read = (f) => { try { return fs.readFileSync(f, 'utf8').trim(); } catch (_) { return ''; } };

export default (box) => {
  const file = path.join(box.stateDir, 'updates.json');
  const settings = () => { const o = readJson(file) || {}; return { auto: o.auto !== false, skip: VERSION.test(o.skip || '') ? o.skip : null }; };
  /** A check that failed still says what the last good one found. */
  async function check(mode) {
    const o = jsonOf(await box.run(BIN, ['check', '--json', ...(mode ? [`--${mode}`] : [])], { ms: MINUTE }));
    return { ...(o || NOTHING), settings: settings() };
  }
  const verb = (name, argsOf = () => []) => async (_, given) => {
    const args = [name, ...argsOf(given)];
    return {
      outlives: true, // it ends when the box comes back
      async work(job) {
        const r = await box.run(BIN, args, { ms: LASTS[name], ...job });
        if (!r.ok) throw new Refusal({ 3: 'box_no_warden', 4: 'box_busy' }[r.code] || `box_${name}_failed`, lastLines(r, 6) || `${name} failed`, 502);
        // the warden may end with nothing to do: then the box does not go away
        return { message: lastLines(r, 6), result: { unchanged: /^swarmbox-box: unchanged: /m.test(r.err) } };
      },
    };
  };
  return {
    /** `run`: another one means that the box restarted. Asking the host itself (`?fresh=1`) may wake it, so that is only on demand. */
    async read(q) {
      const r = await box.run(BIN, ['status', '--json', ...(q.get('fresh') === '1' ? [] : ['--cached'])], { ms: 40000 });
      const o = jsonOf(r) || refuse(502, 'box_status_failed', lastLines(r, 6) || 'the box cannot be asked');
      return { ...o, run: box.boxRun, updates: settings() };
    },
    views: {
      updates: () => check('cached'),
      /** What it is, for a person: its version, what is not well in it, and the key it signs in to other machines with. */
      about: () => ({
        version: read(path.join(HERE, 'host', 'VERSION')) || 'dev', commit: read(path.join(HERE, 'COMMIT')) || null,
        health: read(path.join(path.dirname(box.stateDir), 'health')).split('\n').map((l) => l.trim()).filter(Boolean),
        public_key: ['id_ed25519.pub', 'id_rsa.pub'].map((f) => read(path.join(box.home, '.ssh', f))).find(Boolean) || null,
      }),
    },
    actions: {
      restart: verb('restart'), reset: verb('reset'), release: verb('release'), update: verb('update'),
      rebuild: verb('rebuild', ({ from = '', no_cache: whole = false }) => {
        const at = line(from, 1024);
        if (from && (!at || at.startsWith('-'))) refuse(400, 'bad_box_path', 'give the path of a checkout of SwarmBox in the box');
        return [...(at ? ['--from', at] : []), ...(whole === true ? ['--no-cache'] : [])];
      }),
      check: () => check('force'),
      /** `auto`: whether the box looks by itself. `skip`: the release that is no news any more, on every device. */
      updates(_, { auto, skip }) {
        if (auto === undefined && skip === undefined) refuse(400, 'bad_update_prefs', 'give auto or skip');
        if (auto !== undefined && typeof auto !== 'boolean') refuse(400, 'bad_update_prefs', 'auto is true or false');
        if (skip !== undefined && skip !== null && !VERSION.test(skip)) refuse(400, 'bad_update_prefs', 'skip is a version (X.Y.Z) or null');
        writeJson(file, { ...settings(), ...(auto === undefined ? {} : { auto }), ...(skip === undefined ? {} : { skip }) });
        return check('cached');
      },
    },
    /** The box looks by itself; swarmbox-box asks the registry only when its last answer is some hours old. */
    start() {
      const look = () => { if (settings().auto) check('').catch(() => {}); };
      const timers = [setTimeout(look, FIRST_MS), setInterval(look, EVERY_MS)];
      for (const t of timers) t.unref();
      return () => { clearTimeout(timers[0]); clearInterval(timers[1]); };
    },
  };
};
