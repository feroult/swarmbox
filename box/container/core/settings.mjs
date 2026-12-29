// The settings of the box (contracts/box-v1, "Settings"): each one described here, kept in one file that only the core writes.
//
//   <config>/swarmbox/settings.json   { values: { ID: value }, env: { VARIABLE: text } }: what was chosen in the box. The programs of the box read it.
//   <config>/swarmbox/settings.env    `env` for a shell, sourced where programs start
//
// What was chosen here wins over what the host said when it made the box (the environment of its first process), which stays the start of a new one.
import fs from 'node:fs';
import path from 'node:path';
import { writeJson, writeWhole } from '../api/files.mjs';
import { hashOf } from '../api/ids.mjs';
import { Refusal } from '../api/refusal.mjs';

const NAME = /^[a-z0-9][a-z0-9_-]*$/;
const port = (v) => /^[1-9][0-9]{0,4}$/.test(v) && Number(v) <= 65535;
const text = (id, rule, good, more = {}) => ({ id, type: 'text', default: '', rule, good, ...more });
const toggle = (id, on, more = {}) => ({ id, type: 'toggle', default: on, ...more });
const choice = (id, choices, more = {}) => ({ id, type: 'choice', choices, default: choices[0], ...more });
const whole = (id, min, max, value, more = {}) => ({ id, type: 'number', min, max, default: value, ...more });
const LANGUAGES = ['en-US', 'pt-BR'];

// `effect`: who starts again with the new value. next: only what is opened from now on; now: whoever shows it; the others are named in the README.
// The names in capitals and those of `voice` and `chat` are the ones `swarmbox config` has on the host.
const SETTINGS = [
  text('AGENT', 'the name of an agent: lowercase letters, digits, _ and -; yolo is not one', (v) => NAME.test(v) && v !== 'yolo', { effect: 'next' }),
  toggle('YOLO', true, { effect: 'chat' }),
  text('TZ', 'local, off or the name of a zone, such as Europe/Lisbon', (v) => /^[A-Za-z][A-Za-z0-9_+/-]*$/.test(v) && !/\/\/|\/$/.test(v), { default: 'local', effect: 'next', env: 'TZ' }),
  text('WITH', 'names of addons with commas between them, without spaces', (v) => v.split(',').every((x) => NAME.test(x)), { effect: 'addons' }),
  text('BROWSER_URL', 'a port, HOST:PORT or an http(s) address', (v) => !/\s/.test(v) && (/^https?:\/\/./.test(v) || port(v) || (/^[^:]+:/.test(v) && port(v.slice(v.lastIndexOf(':') + 1)))), {
    effect: 'next', said: (v) => (/^https?:\/\//.test(v) ? v : port(v) ? `http://host.containers.internal:${v}` : `http://${v}`),
  }),
  toggle('chat.enabled', false, { effect: 'now' }),
  whole('chat.keep_days', 0, 3650, 30, { effect: 'chat' }),
  choice('sessions.at_start', ['autostart', 'parked'], { effect: 'now' }),
  choice('worktrees.when', ['ask', 'auto', 'off'], { effect: 'next' }),
  toggle('worktrees.copy_env', true, { effect: 'next' }),
  text('theme', 'the name of a theme', (v) => NAME.test(v), { effect: 'now' }),
  choice('language.people', ['auto', ...LANGUAGES], { effect: 'now' }),
  choice('language.agents', ['auto', ...LANGUAGES], { effect: 'next' }),
  choice('language.seen', ['none', ...LANGUAGES], { effect: 'next' }), // of the browser that opened the box last: what `auto` is
  text('voice.language', 'auto or the code of a language, such as pt', (v) => v === 'auto' || /^[a-z]{2,3}$/.test(v), { default: 'auto', effect: 'voice' }),
  text('voice.stt.model', 'the name of a model of many languages, such as small', (v) => /^[a-z0-9][a-z0-9._-]*$/.test(v) && !v.endsWith('.en'), { default: 'parakeet-v3', effect: 'voice' }),
  choice('voice.stt.device', ['auto', 'gpu', 'cpu'], { effect: 'voice' }),
  text('voice.stt.vocabulary', 'at most 500 characters', (v) => v.length <= 500, { effect: 'voice', empty: true }), // an empty one is a choice too
  toggle('voice.web', true, { effect: 'voice' }),
  // what made the box: only the host changes it
  text('NAME', '', null, { default: 'swarmbox', effect: 'host' }),
  toggle('WEB', true, { effect: 'host' }),
  whole('WEB_PORT', 1, 65535, 7681, { effect: 'host' }),
  text('HOSTNAME', '', null, { default: 'swarmbox', effect: 'host', env: 'HOSTNAME' }),
  toggle('HOST_ACCESS', false, { effect: 'host' }),
].map((s) => ({ choices: null, min: null, max: null, rule: null, env: `SWARMBOX_${s.id.toUpperCase().replaceAll('.', '_')}`, ...s }));
const BY_ID = new Map(SETTINGS.map((s) => [s.id, s]));

/** A text of the environment as the value of a setting, or undefined. */
function read(s, said) {
  const v = String(said ?? '').trim();
  if (v === '') return undefined;
  const value = s.type === 'toggle' ? { 1: true, 0: false }[v] : s.type === 'number' ? (/^\d+$/.test(v) ? Number(v) : undefined) : v;
  return wrong(s, value) ? undefined : value;
}
/** What is wrong with a value, or null. */
function wrong(s, v) {
  if (s.type === 'toggle') return typeof v === 'boolean' ? null : 'true or false';
  if (s.type === 'number') return Number.isInteger(v) && v >= s.min && v <= s.max ? null : `a whole number from ${s.min} to ${s.max}`;
  if (s.type === 'choice') return s.choices.includes(v) ? null : `one of: ${s.choices.join(', ')}`;
  if (typeof v !== 'string' || /[\u0000-\u001f\u007f]/.test(v)) return 'one line of text';
  return (v !== '' || s.empty) && (!s.good || v === '' || s.good(v)) ? null : s.rule || 'not empty';
}
const said = (s, v) => (s.type === 'toggle' ? (v ? '1' : '0') : s.said ? s.said(v) : String(v));
const quoted = (v) => `'${v.replaceAll("'", "'\\''")}'`;

/** What the host said: the environment of the first process of the box, or this one's outside a box. */
export function hostEnv(env, file = '/proc/1/environ') {
  try {
    const all = Object.fromEntries(fs.readFileSync(file, 'utf8').split('\0').filter((x) => x.includes('=')).map((x) => [x.slice(0, x.indexOf('=')), x.slice(x.indexOf('=') + 1)]));
    if (all.HOME === env.HOME) return all;
  } catch (_) {}
  return { ...env };
}

export const configDirOf = (env) => path.join((env.XDG_CONFIG_HOME || '').startsWith('/') ? env.XDG_CONFIG_HOME : path.join(env.HOME || '/', '.config'), 'swarmbox');

export class Settings {
  /** `env`: what the programs that the core starts are given; it always has the values of now. */
  constructor({ env, host = hostEnv(env, env.SWARMBOX_TEST_HOST_ENVIRON), dir = configDirOf(env) }) {
    Object.assign(this, { env, host, dir, file: path.join(dir, 'settings.json') });
    this.load();
    if (Object.keys(this.values).length && !this.damaged) this.forShells(); // a fall may have come between the two files
    this.lay();
  }

  load() {
    this.values = {};
    this.damaged = false;
    let raw;
    try { raw = fs.readFileSync(this.file, 'utf8'); } catch (_) { return; }
    let given = null;
    try { given = JSON.parse(raw).values; } catch (_) {}
    if (!given || typeof given !== 'object') { this.damaged = true; return; }
    for (const [id, v] of Object.entries(given)) { const s = BY_ID.get(id); if (s && s.effect !== 'host' && !wrong(s, v)) this.values[id] = v; }
  }

  ofHost(s) { return read(s, this.host[s.env]); }

  get(id) { const s = BY_ID.get(id); return this.values[id] ?? this.ofHost(s) ?? s.default; }

  /** Another one for other values: who writes says which one it had read. */
  get revision() { return hashOf(this.values).slice(0, 16); }

  shown() {
    return {
      revision: this.revision,
      items: SETTINGS.map((s) => ({
        id: s.id, type: s.type, value: this.get(s.id), default: s.default, from: s.id in this.values ? 'box' : this.ofHost(s) !== undefined ? 'host' : 'default',
        choices: s.choices, min: s.min, max: s.max, rule: s.rule || null, empty: Boolean(s.empty), effect: s.effect,
      })),
    };
  }

  /** Writes all of them or none, and gives the ones whose value is another now. null: back to what the host said. */
  set(revision, given) {
    if (this.damaged) throw new Refusal('damaged_file', `this file is damaged, and is left as it is: ${this.file}`, 409);
    const next = { ...this.values };
    for (const [id, v] of Object.entries(given)) {
      const s = BY_ID.get(id);
      if (!s) throw new Refusal('unknown_setting', `no setting ${id}`, 404, false, { setting: id });
      if (s.effect === 'host') throw new Refusal('set_on_the_host', `${id} is set on the host: it made the box`, 409, false, { setting: id });
      if (v === null) { delete next[id]; continue; }
      const why = wrong(s, v);
      if (why) throw new Refusal('bad_setting', `${id}: ${why}`, 400, false, { setting: id, rule: why });
      next[id] = v;
    }
    if (hashOf(next) === hashOf(this.values)) return []; // also one that was cut after it was written, and comes again
    if (revision !== this.revision) throw new Refusal('changed_meanwhile', 'the settings changed since they were read', 409, true);
    const before = Object.fromEntries(SETTINGS.map((s) => [s.id, this.get(s.id)]));
    fs.mkdirSync(this.dir, { recursive: true, mode: 0o700 });
    this.values = next;
    writeJson(this.file, { values: next, env: this.chosen() });
    this.forShells();
    this.lay();
    return SETTINGS.filter((s) => this.get(s.id) !== before[s.id]);
  }

  chosen() { return Object.fromEntries(Object.entries(this.values).map(([id, v]) => [BY_ID.get(id).env, said(BY_ID.get(id), v)])); }

  forShells() {
    const lines = Object.entries(this.chosen()).map(([k, v]) => `export ${k}=${quoted(v)}\n`);
    writeWhole(path.join(this.dir, 'settings.env'), `# Written by the core of the box: what was chosen in it (settings.json). Do not edit.\n${lines.join('')}`);
  }

  /** The environment of the programs to come. */
  lay() {
    for (const s of SETTINGS) {
      if (s.effect === 'host') continue;
      const v = s.id in this.values ? said(s, this.values[s.id]) : this.host[s.env];
      if (v === undefined) delete this.env[s.env]; else this.env[s.env] = v;
    }
  }
}
