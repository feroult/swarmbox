// The settings of the box as its core keeps them (docs/core.md, "Settings"): read here and never written. Changing one is asked of the core.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const file = (env) => {
  const xdg = env.XDG_CONFIG_HOME;
  return path.join(typeof xdg === 'string' && xdg.startsWith('/') ? xdg : path.join(env.HOME || os.homedir(), '.config'), 'swarmbox', 'settings.json');
};
const NONE = { values: {}, env: {} };
let kept = { key: '', doc: NONE };

export function readSettings(env = process.env) {
  const f = file(env);
  let key = `${f} -`;
  try { const s = fs.statSync(f); key = `${f} ${s.ino} ${s.mtimeMs} ${s.size}`; } catch (_) {}
  if (key === kept.key) return kept.doc;
  let doc = NONE;
  try { const o = JSON.parse(fs.readFileSync(f, 'utf8')); if (o && o.values && o.env) doc = o; } catch (_) {}
  kept = { key, doc };
  return doc;
}

/** What was chosen in the box, or `otherwise`. */
export const settingOf = (id, otherwise, env = process.env) => readSettings(env).values[id] ?? otherwise;

/** The environment the host made the box with, which nothing done in the box changes. */
function hostEnviron() {
  try {
    const all = Object.fromEntries(fs.readFileSync('/proc/1/environ', 'utf8').split('\0').filter((x) => x.includes('=')).map((x) => [x.slice(0, x.indexOf('=')), x.slice(x.indexOf('=') + 1)]));
    if (all.HOME === process.env.HOME) return all;
  } catch (_) {}
  return START;
}
const START = { ...process.env };
let laid = null;

/** Lays what was chosen over this process's environment, which its programs inherit; true when it changed since the last time. */
export function followSettings(target = process.env) {
  const { env } = readSettings();
  if (laid === env) return false;
  const host = hostEnviron();
  for (const k of new Set([...Object.keys(laid || {}), ...Object.keys(env)])) {
    const v = env[k] ?? host[k];
    if (v === undefined) delete target[k]; else target[k] = v;
  }
  laid = env;
  return true;
}
