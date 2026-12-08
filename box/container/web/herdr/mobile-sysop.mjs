// The sysop's settings on the mobile API (contracts/m-v1 1.14; 04-contracts §4.11): what meta.sysop reports and what PATCH
// /sysop/config may change. The settings are the Studio's (SWARMBOX_SYSOP_*, swarmbox_sysop/config.py), with the app's choices in
// <state>/sysop/config.json over them (sysop-store.mjs writeSysopConfig, readSysopFileSettings), which the sysop service honours
// itself. A brain the Studio set as a command template reads as `custom`: shown, never chosen here.
import { listAgents } from './agents.mjs';
import { AUTONOMY_LEVELS, SYSOP_SUMMARIES, readSysopFileSettings } from './sysop-store.mjs';

const BRAIN_NAME_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
const MODEL_RE = /^[A-Za-z0-9][A-Za-z0-9._:/-]{0,99}$/;
export const SYSOP_COUNTDOWN_MAX = 30; // what the app sets, in whole seconds (the box holds 0-60)

const envText = (env, key) => (typeof env[key] === 'string' ? env[key].trim() : '');

function envFlag(env, key) {
  const v = envText(env, key).toLowerCase();
  return v === '' ? true : v === '1' || v === 'true';
}

function envCountdown(env) {
  const raw = envText(env, 'SWARMBOX_SYSOP_COUNTDOWN');
  const n = raw === '' ? 4 : Number(raw);
  return Number.isFinite(n) && n >= 0 && n <= 60 ? n : 4;
}

/** The brains and models this box offers the sysop: auto first, then the installed agents that declare a brain and their models. */
export function sysopOffer(env = process.env) {
  const agents = listAgents(env, { installedOnly: true }).filter((a) => a && (a.brain || (a.hooks && a.hooks.brain)) && BRAIN_NAME_RE.test(a.id));
  const brains = ['auto', ...agents.map((a) => a.id).filter((id) => id !== 'auto' && id !== 'custom')];
  const models = ['auto'];
  for (const a of agents) {
    const list = [a.model, ...(Array.isArray(a.brain_models) ? a.brain_models : [])];
    for (const m of list) if (m && MODEL_RE.test(m) && !models.includes(m)) models.push(m);
  }
  return { brains: [...new Set(brains)], models };
}

/** meta.sysop (1.14): the settings in use, and the brains and models the box offers. */
export function mobileSysopSettings({ env = process.env, file } = {}) {
  const chosen = readSysopFileSettings(...(file ? [file] : []));
  const envBrain = envText(env, 'SWARMBOX_SYSOP_BRAIN') || 'auto';
  const brain = chosen.brain ?? (BRAIN_NAME_RE.test(envBrain) && envBrain !== 'custom' ? envBrain : 'custom');
  const envModel = envText(env, 'SWARMBOX_SYSOP_MODEL') || 'auto';
  const model = chosen.model ?? (MODEL_RE.test(envModel) ? envModel : 'auto');
  const envAutonomy = envText(env, 'SWARMBOX_SYSOP_AUTONOMY');
  const envSummaries = envText(env, 'SWARMBOX_SYSOP_SUMMARIES').toLowerCase();
  const offer = sysopOffer(env);
  if (!offer.models.includes(model)) offer.models.push(model);
  if (brain === 'custom') offer.brains.push('custom');
  return {
    autonomy: chosen.autonomy ?? (AUTONOMY_LEVELS.has(envAutonomy) ? envAutonomy : 'full-auto'),
    brain,
    model,
    countdown: chosen.countdown ?? envCountdown(env),
    autoname: chosen.autoname ?? envFlag(env, 'SWARMBOX_SYSOP_AUTONAME'),
    autocontext: chosen.autocontext ?? envFlag(env, 'SWARMBOX_SYSOP_AUTOCONTEXT'),
    summaries: chosen.summaries ?? (SYSOP_SUMMARIES.has(envSummaries) ? envSummaries : 'auto'),
    brains: offer.brains,
    models: offer.models,
  };
}

/**
 * The fields of a PATCH /sysop/config body, checked (sysop-config-request.schema.json): at least one, nothing else, a brain and a
 * model the box offers (never custom), countdown whole seconds 0-30. The patch for writeSysopConfig, or null with why.
 */
export function sysopConfigPatch(body, env = process.env) {
  const keys = Object.keys(body);
  const known = ['autonomy', 'brain', 'model', 'countdown', 'autoname', 'autocontext', 'summaries'];
  if (keys.length === 0) return { patch: null, why: 'config takes at least one of autonomy, brain, model, countdown, autoname, autocontext, summaries' };
  const unknown = keys.find((k) => !known.includes(k));
  if (unknown) return { patch: null, why: `config has no field ${unknown}` };
  const offer = mobileSysopSettings({ env });
  const checks = {
    autonomy: (v) => typeof v === 'string' && AUTONOMY_LEVELS.has(v),
    brain: (v) => typeof v === 'string' && v !== 'custom' && offer.brains.includes(v),
    model: (v) => typeof v === 'string' && offer.models.includes(v),
    countdown: (v) => Number.isInteger(v) && v >= 0 && v <= SYSOP_COUNTDOWN_MAX,
    autoname: (v) => typeof v === 'boolean',
    autocontext: (v) => typeof v === 'boolean',
    summaries: (v) => typeof v === 'string' && SYSOP_SUMMARIES.has(v),
  };
  const bad = keys.find((k) => !checks[k](body[k]));
  if (bad) {
    const why = {
      autonomy: 'autonomy is confirm-all, confirm-risky, auto or full-auto',
      brain: `brain is one of ${offer.brains.filter((b) => b !== 'custom').join(', ')}`,
      model: `model is one of ${offer.models.join(', ')}`,
      countdown: 'countdown is whole seconds from 0 to 30',
      autoname: 'autoname is true or false',
      autocontext: 'autocontext is true or false',
      summaries: 'summaries is auto, on or off',
    }[bad];
    return { patch: null, why };
  }
  return { patch: Object.fromEntries(keys.map((k) => [k, body[k]])), why: null };
}
