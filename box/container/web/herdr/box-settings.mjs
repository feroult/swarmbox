// The settings chosen in the box (Settings of the Web Studio): the host keys whose effect stays inside the box, set without a host
// command. They win over the host's values, which stay the defaults of a new box (as models.* do, swarmbox_models/params.py), and
// apply at once: each change restarts only what reads it (docs/design.md, "Settings chosen in the box").
//
//   $XDG_CONFIG_HOME/swarmbox/box-settings.json   {"settings": {"KEY": "value", ...}, "updated_at": 1766000000}
//   $XDG_CONFIG_HOME/swarmbox/box-settings.env    the same as `export NAME='value'` lines, sourced where processes start: the
//                                                 entrypoint (every start), `swarmbox-web run` (the Web Studio and the voice front) and
//                                                 the shells (bashrc), so a restart of any of them takes the box's values
//
// The creation settings (WEB, WEB_PORT, HOSTNAME, HOST_ACCESS and the others) are not here: only the host creates the container, and
// the box never writes the host's config (docs/warden-design.md, non-goals). The sysop's settings the phone also sets (autonomy, brain,
// model, countdown, autoname, autocontext) live in <state>/sysop/config.json (sysop-store.mjs writeSysopConfig), which the service
// reads by itself; the rest of sysop.* comes through here.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { writeFileAtomic, writeJsonAtomic } from './state-file.mjs';

const TOPIC_RE = /^[a-z0-9][a-z0-9._-]{0,62}$/;
const ADDON_RE = /^[a-z0-9][a-z0-9_-]*$/;
const intIn = (v, lo, hi) => /^(0|[1-9][0-9]{0,4})$/.test(v) && Number(v) >= lo && Number(v) <= hi;
const isPort = (v) => intIn(v, 1, 65535);

// key -> { env: the variable the programs read, def: the default, check(v): null when valid else the rule, apply: what to restart }.
// The checks are those of `swarmbox config set` (swarmbox-host, validate_value). single: ONE setting, the one Settings shows and changes,
// with no "back to the host's" (the host's value only starts a new box with it): an empty value is held too (an empty vocabulary).
export const BOX_KEYS = {
  AGENT: {
    env: 'SWARMBOX_AGENT', def: '', apply: 'env',
    check: (v) => (!ADDON_RE.test(v) ? 'one addon name: lower-case letters, digits, _ and -' : v === 'yolo' ? 'yolo runs the default agent; it cannot be the agent' : null),
  },
  YOLO: { env: 'SWARMBOX_YOLO', def: '1', apply: 'env', check: (v) => (v === '0' || v === '1' ? null : '0 or 1') },
  TZ: {
    env: 'TZ', def: 'local', apply: 'env',
    check: (v) => (/^[A-Za-z][A-Za-z0-9_+/-]*$/.test(v) && !/\/\/|\/$|\.\./.test(v) ? null : "local, off or a zone name such as Europe/Lisbon"),
  },
  WITH: {
    env: 'SWARMBOX_WITH', def: '', apply: 'with',
    check: (v) => (v.split(',').every((x) => ADDON_RE.test(x)) ? null : 'a comma list, without spaces, of addon names'),
  },
  BROWSER_URL: {
    env: 'SWARMBOX_BROWSER_URL', def: '', apply: 'env',
    check: (v) => {
      if (/\s/.test(v)) return 'no blanks';
      if (/^https?:\/\/./.test(v)) return null;
      if (/^[0-9]+$/.test(v)) return isPort(v) ? null : 'a bare number is a port from 1 to 65535';
      const i = v.lastIndexOf(':');
      return i > 0 && isPort(v.slice(i + 1)) ? null : 'a port number, HOST:PORT or an http(s) URL';
    },
  },
  'sysop.max_steps': { def: '0', apply: 'sysop', check: (v) => (intIn(v, 0, 500) ? null : '0 (unlimited) or a whole number from 1 to 500') },
  'sysop.max_seconds': {
    def: '0', apply: 'sysop', check: (v) => (v === '0' || intIn(v, 10, 3600) ? null : '0 (unlimited) or whole seconds from 10 to 3600'),
  },
  'sysop.topic': { def: 'goal', apply: 'sysop', check: (v) => (TOPIC_RE.test(v) ? null : 'a bus topic name: a-z 0-9 . _ -, at most 63') },
  'sysop.group': { def: 'sysop', apply: 'sysop', check: (v) => (TOPIC_RE.test(v) ? null : 'a group name: a-z 0-9 . _ -, at most 63') },
  'voice.language': {
    def: 'auto', apply: 'web', check: (v) => (v === 'auto' || /^[a-z]{2,3}$/.test(v) ? null : 'auto or a Whisper code such as pt (no pt-br)'),
  },
  'voice.stt.model': {
    def: 'parakeet-v3', apply: 'web',
    check: (v) => (/^[a-z0-9][a-z0-9._-]*$/.test(v) && !v.endsWith('.en') ? null : 'a multilingual model name such as small (never *.en)'),
  },
  'voice.stt.device': { def: 'auto', apply: 'web', check: (v) => (['auto', 'gpu', 'cpu'].includes(v) ? null : 'auto, gpu or cpu') },
  'voice.stt.vocabulary': { def: '', apply: 'web', single: true, check: (v) => (v.length <= 500 ? null : 'at most 500 characters') },
  'voice.web': { def: '1', apply: 'web', check: (v) => (v === '0' || v === '1' ? null : '0 or 1') },
  'chat.enabled': { def: '0', apply: 'chat-view', check: (v) => (v === '0' || v === '1' ? null : '0 or 1') },
  'chat.keep_days': { def: '30', apply: 'chat', check: (v) => (intIn(v, 0, 3650) ? null : 'whole days from 0 (deleted when closed) to 3650') },
  'voice.topic': { def: 'goal', apply: 'web', check: (v) => (TOPIC_RE.test(v) ? null : 'a bus topic name: a-z 0-9 . _ -, at most 63') },
};
for (const [k, spec] of Object.entries(BOX_KEYS)) if (!spec.env) spec.env = `SWARMBOX_${k.toUpperCase().replace(/\./g, '_')}`;

// The sysop's keys kept in <state>/sysop/config.json (sysop-store.mjs SYSOP_FILE_CHECKS): the form that file holds them in.
export const SYSOP_FILE_KEYS = {
  'sysop.autonomy': { file: 'autonomy', to: (v) => v },
  'sysop.brain': { file: 'brain', to: (v) => v },
  'sysop.model': { file: 'model', to: (v) => v },
  'sysop.countdown': { file: 'countdown', to: (v) => (/^(0|[1-9][0-9]?)$/.test(v) && Number(v) <= 30 ? Number(v) : NaN) },
  'sysop.autoname': { file: 'autoname', to: (v) => (v === '1' ? true : v === '0' ? false : null) },
  'sysop.autocontext': { file: 'autocontext', to: (v) => (v === '1' ? true : v === '0' ? false : null) },
};

function configDir(env = process.env) {
  const xdg = env.XDG_CONFIG_HOME;
  const base = typeof xdg === 'string' && xdg.startsWith('/') ? xdg.replace(/\/+$/, '') : path.join(env.HOME || os.homedir(), '.config');
  return path.join(base, 'swarmbox');
}
export const settingsFile = (env = process.env) => path.join(configDir(env), 'box-settings.json');
export const envFile = (env = process.env) => path.join(configDir(env), 'box-settings.env');

/** The box's settings that hold ({KEY: value}): a key unknown or a value its check refuses is left out, never guessed. */
export function readBoxSettings(env = process.env) {
  let d = null;
  try { d = JSON.parse(fs.readFileSync(settingsFile(env), 'utf8')); } catch (_) { d = null; }
  const src = d && typeof d === 'object' && d.settings && typeof d.settings === 'object' && !Array.isArray(d.settings) ? d.settings : {};
  const out = {};
  for (const [k, v] of Object.entries(src)) {
    if (BOX_KEYS[k] && typeof v === 'string' && (v !== '' || BOX_KEYS[k].single) && !BOX_KEYS[k].check(v)) out[k] = v;
  }
  return out;
}

// The host's values: the environment the host created the box with (its PID 1's), which no change in the box alters. Off a box, or
// from a process with another HOME than the box's (a test's stack inside a box), the given environment stands for it: for this
// process's own, as it was when this module loaded (applyToEnv changes it later).
const START_ENV = { ...process.env };
export function hostEnviron(env = process.env) {
  const given = () => (env === process.env ? { ...START_ENV } : { ...env });
  const file = env.SWARMBOX_TEST_HOST_ENVIRON || '/proc/1/environ';
  try {
    const out = {};
    for (const item of fs.readFileSync(file, 'utf8').split('\0')) {
      const i = item.indexOf('=');
      if (i > 0) out[item.slice(0, i)] = item.slice(i + 1);
    }
    if (!env.SWARMBOX_TEST_HOST_ENVIRON && out.HOME !== (env.HOME || os.homedir())) return given();
    return out;
  } catch (_) {
    return given();
  }
}

// The value a program gets for a box value: BROWSER_URL as the host would pass it (a bare number is a port of the host).
export function envValue(key, value) {
  if (key !== 'BROWSER_URL') return value;
  if (/^https?:\/\//.test(value)) return value;
  return /^[0-9]+$/.test(value) ? `http://host.containers.internal:${value}` : `http://${value}`;
}

const shq = (s) => `'${String(s).replace(/'/g, "'\\''")}'`;

/**
 * Sets the box's values `changes` ({KEY: text, or null / '' to go back to the host's; for a single key '' is held and only null forgets}), after checking every one: throws an Error with
 * `.key` and `.rule` on the first refused, and writes nothing then. Writes the JSON and the env file, and answers the settings now held.
 */
export function writeBoxSettings(changes, env = process.env, now = () => Date.now()) {
  const next = readBoxSettings(env);
  for (const [k, raw] of Object.entries(changes || {})) {
    const spec = BOX_KEYS[k];
    if (!spec) throw Object.assign(new Error(`${k} is not a setting of the box`), { key: k, rule: 'unknown' });
    const v = raw === null || raw === undefined ? '' : String(raw).trim();
    if (/[\n\r\0]/.test(v)) throw Object.assign(new Error(`${k}: no line breaks`), { key: k, rule: 'no line breaks' });
    if (v === '' && !(spec.single && raw === '')) { delete next[k]; continue; }   // a single key holds an empty value; null still forgets it
    const rule = spec.check(v);
    if (rule) throw Object.assign(new Error(`${k}: ${rule}`), { key: k, rule });
    next[k] = v;
  }
  const dir = configDir(env);
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  writeJsonAtomic(settingsFile(env), { settings: next, updated_at: Math.floor(now() / 1000) });
  const lines = ['# Written by the Web Studio (Settings): the settings chosen in the box, over the host\'s. Do not edit; see box-settings.json.'];
  for (const k of Object.keys(next).sort()) lines.push(`export ${BOX_KEYS[k].env}=${shq(envValue(k, next[k]))}`);
  writeFileAtomic(envFile(env), `${lines.join('\n')}\n`, { mode: 0o600 });
  return next;
}

/**
 * Lays the box's values over `target` (the Web Studio's own process.env, which its children inherit): a key the box holds gets its
 * value, one it gave back gets the host's again (or goes, when the host has none).
 */
export function applyToEnv(target = process.env, env = process.env, host = hostEnviron(env)) {
  const box = readBoxSettings(env);
  for (const [k, spec] of Object.entries(BOX_KEYS)) {
    if (box[k] !== undefined) target[spec.env] = envValue(k, box[k]);
    else if (host[spec.env] !== undefined) target[spec.env] = host[spec.env];
    else delete target[spec.env];
  }
  return box;
}

/** The field of a key for Settings: { value, default, custom, box } (box: the value is the box's own, over the host's). */
export function boxField(key, env = process.env, host = hostEnviron(env), box = readBoxSettings(env)) {
  const spec = BOX_KEYS[key];
  const hostRaw = typeof host[spec.env] === 'string' ? host[spec.env].trim() : '';
  const value = box[key] !== undefined ? box[key] : hostRaw || spec.def;
  return { value, default: spec.def, custom: value !== spec.def, box: box[key] !== undefined };
}

/** What a change of these keys needs: 'sysop' (the service starts again), 'web' (the Web Studio and the voice front), 'chat' (its engine), 'chat-view' (what the Web Studio shows), 'with'. */
export function appliesOf(keys) {
  return [...new Set(keys.map((k) => BOX_KEYS[k] && BOX_KEYS[k].apply).filter((a) => a && a !== 'env'))];
}
