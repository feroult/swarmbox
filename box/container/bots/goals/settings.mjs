// The settings of the engine of goals: what each one takes, where its value comes from, and the file of those chosen in the box, which the
// engine reads by itself (addons/sysop, config.py file_settings).
import { readFileSync } from 'node:fs';
import { writeJson } from '../../api/files.mjs';
import { hashOf } from '../../api/ids.mjs';
import { Refusal, badRequest } from '../../api/refusal.mjs';

const NAME = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
const MODEL = /^[A-Za-z0-9][A-Za-z0-9._:/-]{0,99}$/;
const choice = (id, value, choices) => ({ id, type: 'choice', default: value, choices });
const toggle = (id) => ({ id, type: 'toggle', default: true });
const number = (id, value, min, max, also = null) => ({ id, type: 'number', default: value, min, max, also });
const words = (id, takes) => ({ id, type: 'text', default: 'auto', takes });

const ALL = [
  choice('autonomy', 'full-auto', ['confirm-all', 'confirm-risky', 'auto', 'full-auto']), number('countdown', 4, 0, 30), words('brain', (v) => NAME.test(v) && v !== 'custom'), words('model', (v) => MODEL.test(v)),
  number('max_steps', 0, 0, 500), number('max_seconds', 0, 10, 3600, 0), toggle('autoname'), toggle('autocontext'), choice('summaries', 'auto', ['auto', 'on', 'off']),
];

function takes(s, v) {
  switch (s.type) {
    case 'choice': return s.choices.includes(v);
    case 'toggle': return typeof v === 'boolean';
    case 'number': return Number.isInteger(v) && (v === s.also || (v >= s.min && v <= s.max));
    default: return typeof v === 'string' && s.takes(v);
  }
}

/** The value of the host's variable as the setting takes it; undefined when there is none. A brain may be a whole command there: its first word says which. */
function ofHost(s, env) {
  const raw = (env[`SWARMBOX_SYSOP_${s.id.toUpperCase()}`] || '').trim();
  if (!raw) return undefined;
  if (s.type === 'number') return Number.isFinite(Number(raw)) ? Number(raw) : undefined;
  if (s.type === 'toggle') return ['1', 'true'].includes(raw.toLowerCase());
  return s.id === 'brain' ? raw.split(/\s+/)[0] : raw;
}

export class Settings {
  constructor(file, env) { Object.assign(this, { file, env }); }

  /** What the file says: {} when there is none, null when it cannot be read as one. */
  chosen() {
    let raw;
    try { raw = readFileSync(this.file, 'utf8'); } catch (err) { return err.code === 'ENOENT' ? {} : null; }
    try { const o = JSON.parse(raw); return o && typeof o === 'object' && !Array.isArray(o) ? o : null; } catch (_) { return null; }
  }

  read() {
    const chosen = this.chosen() || {};
    const items = ALL.map((s) => {
      const host = ofHost(s, this.env);
      const here = takes(s, chosen[s.id]);
      return {
        id: s.id, type: s.type, value: here ? chosen[s.id] : host ?? s.default, default: s.default, from: here ? 'box' : host === undefined ? 'default' : 'host',
        choices: s.choices || null, min: s.min ?? null, max: s.max ?? null, also: s.also ?? null,
      };
    });
    return { revision: hashOf(items.map((i) => [i.id, i.value, i.from])).slice(0, 16), items };
  }

  change(revision, values, now) {
    const chosen = this.chosen();
    if (!chosen) throw new Refusal('damaged_file', 'the file of its settings is damaged: look at it, or move it away', 409);
    if (revision !== this.read().revision) throw new Refusal('changed_meanwhile', 'somebody changed the settings since they were read', 409);
    for (const [id, v] of Object.entries(values)) {
      const s = ALL.find((x) => x.id === id);
      if (!s) throw badRequest(`no setting ${id}`);
      if (v === null) { delete chosen[id]; continue; }
      if (!takes(s, v)) throw badRequest(`${id} does not take ${JSON.stringify(v)}`);
      chosen[id] = v;
    }
    writeJson(this.file, { ...chosen, updated_at: Math.floor(now / 1000) });
  }
}
