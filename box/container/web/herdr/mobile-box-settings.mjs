// The mobile API's box settings (contracts/m-v1 1.12, capability box.settings): GET /box/settings and PATCH /box/settings, the
// part of the Studio's Settings that matters on a phone. The same files as the Studio, so both always agree: the two languages are
// language.json (agent-language.mjs), the worktree mode is worktree-prefs.json (pins-store.mjs; ask, auto as `new`, off as `same`),
// and the default agent is the box's own choice, `default_agent` in session-prefs.json (agents.mjs boxDefaultAgent, which wins over
// the host's AGENT). The read-only facts come from box-config.mjs and, cached for a minute, from swarmbox-stack, swarmbox-models and
// swarmbox-box (each null when it cannot tell). Only mobile-commands.mjs calls this, with its signing and audit helpers.
import path from 'node:path';

import { readLanguagePrefs, writeLanguagePrefs } from './agent-language.mjs';
import { listAgents, resolveAgent, sessionPrefsFile } from './agents.mjs';
import { listAddonsSnapshot, readBuildCommit } from './box-config.mjs';
import { ADDON_BIN, runCommand } from './hc-client.mjs';
import { AuthError } from './mobile-auth.mjs';
import { listInstalledAgents, readWorktreePrefs, writeWorktreePrefs } from './pins-store.mjs';
import { readStateJson, writeJsonAtomic } from './state-file.mjs';

const LANGUAGES = new Set(['auto', 'en-US', 'pt-BR']);
const AGENT_ID = /^[a-z0-9][a-z0-9-]{0,31}$/;
const WIRE_MODE = { ask: 'ask', auto: 'new', off: 'same' };
const BOX_MODE = { ask: 'ask', new: 'auto', same: 'off' };
const FIELDS = ['agent_language', 'ui_language', 'default_agent', 'worktree_mode'];
const FACTS_TTL_MS = 60_000;
const SLOW_MS = 8000;

const STACK_BIN = () => process.env.SWARMBOX_TEST_STACK_BIN || 'swarmbox-stack';
const BOX_BIN = () => process.env.SWARMBOX_TEST_BOX_BIN || 'swarmbox-box';

let slowFacts = null; // { at, value: { packages, local_models, image } }

const json = (r) => {
  try {
    return r && r.ok ? JSON.parse(r.stdout) : null;
  } catch (_) {
    return null;
  }
};
const shortText = (v, max) => (typeof v === 'string' && v.trim() && v.trim().length <= max ? v.trim() : null);

async function modelsCount(env) {
  const bin = env.SWARMBOX_TEST_MODELS_BIN !== undefined
    ? env.SWARMBOX_TEST_MODELS_BIN
    : (await runCommand(ADDON_BIN, ['where', 'local-models', 'swarmbox-models'], null, SLOW_MS)).stdout?.trim();
  if (!bin || !path.isAbsolute(bin)) return null;
  const st = json(await runCommand(bin, ['status', '--json'], null, SLOW_MS));
  return st && Array.isArray(st.models) ? st.models.filter((x) => x && x.downloaded).length : null;
}

/** The facts that need a program each: the packages of the whole box, the local models downloaded, the image. Cached. */
async function readSlowFacts(env, now) {
  if (slowFacts && now - slowFacts.at < FACTS_TTL_MS) return slowFacts.value;
  const [pk, models, box] = await Promise.all([
    runCommand(STACK_BIN(), ['global', 'list', '--json'], null, SLOW_MS).then(json, () => null),
    modelsCount(env).catch(() => null),
    runCommand(BOX_BIN(), ['status', '--json', '--cached'], null, SLOW_MS).then(json, () => null),
  ]);
  const value = {
    packages: pk && Array.isArray(pk.packages) ? pk.packages.length : null,
    local_models: models,
    image: shortText(box && box.status && box.status.image && box.status.image.current, 256),
  };
  slowFacts = { at: now, value };
  return value;
}

const installedIds = (env) => new Set(listAgents(env, { installedOnly: true }).map((a) => a.id));

/** The settings as the contract's box-settings, without the envelope. */
export async function readBoxSettings({ env = process.env, now = Date.now(), version = 'dev' } = {}) {
  const lang = readLanguagePrefs(env);
  const installed = installedIds(env);
  // the choices: the agents installed (a WITH entry not installed yet cannot be the box's choice), and the default whatever it is
  const agents = listInstalledAgents(env)
    .filter((a) => AGENT_ID.test(a.id) && (a.default || installed.has(a.id)))
    .map((a) => ({ id: a.id, name: shortText(a.name, 64) || a.id, default: a.default }));
  const addons = listAddonsSnapshot(env).filter((a) => a.installed);
  const has = (name) => addons.some((a) => a.name === name);
  const slow = await readSlowFacts(env, now);
  return {
    agent_language: lang.agent,
    ui_language: lang.ui,
    default_agent: (agents.find((a) => a.default) || agents[0] || { id: null }).id,
    agents: agents.map(({ id, name }) => ({ id, name })),
    worktree_mode: WIRE_MODE[readWorktreePrefs().mode] || 'ask',
    facts: {
      version: shortText(version, 64) || 'dev',
      commit: shortText(readBuildCommit(), 80),
      image: slow.image,
      voice_model: has('voice') ? shortText(env.SWARMBOX_VOICE_STT_MODEL, 128) || 'parakeet-v3' : null,
      packages: slow.packages,
      local_models: has('local-models') ? slow.local_models : null,
      addons: addons.length,
    },
  };
}

/** The box's own default agent, written to session-prefs.json beside what the Studio keeps there. */
function writeDefaultAgent(id, env) {
  const file = sessionPrefsFile(env);
  const r = readStateJson(file);
  if (r.state === 'damaged') throw r.error;
  writeJsonAtomic(file, { ...(r.data || {}), default_agent: id });
}

/** GET and PATCH /box/settings; false for any other route. */
export async function handleMobileBoxSettings(req, method, pathname, { m, send, envelope, helpers, env = process.env }) {
  if (pathname !== '/box/settings') return false;
  if (method === 'GET') {
    m.auth.authenticate(req, 'read');
    return send(200, { ...envelope(), ...(await readBoxSettings({ env, now: m.now(), version: m.version })) });
  }
  if (method !== 'PATCH') return false;
  const { signed, auditOrFail, jsonObject, only } = helpers;
  const { who, raw } = await signed('agents.manage');
  const body = jsonObject(raw);
  const keys = Object.keys(body);
  if (keys.length === 0 || !only(body, FIELDS) ||
    (body.agent_language !== undefined && !LANGUAGES.has(body.agent_language)) ||
    (body.ui_language !== undefined && !LANGUAGES.has(body.ui_language)) ||
    (body.default_agent !== undefined && (typeof body.default_agent !== 'string' || !AGENT_ID.test(body.default_agent))) ||
    (body.worktree_mode !== undefined && !Object.hasOwn(BOX_MODE, body.worktree_mode))) {
    throw new AuthError(400, 'bad_body', 'box settings take some of {agent_language, ui_language: auto|en-US|pt-BR, default_agent, worktree_mode: ask|new|same}');
  }
  if (body.default_agent !== undefined) {
    const id = resolveAgent(body.default_agent, env);
    if (!id || id !== body.default_agent || !installedIds(env).has(id)) {
      throw new AuthError(400, 'unknown_agent', `${body.default_agent} is not an agent installed in this box`);
    }
  }
  auditOrFail('mobile.box.settings', { device_id: who.deviceId, ...body });
  if (body.agent_language !== undefined || body.ui_language !== undefined) {
    writeLanguagePrefs({ agent: body.agent_language, ui: body.ui_language }, env);
  }
  if (body.worktree_mode !== undefined) writeWorktreePrefs({ mode: BOX_MODE[body.worktree_mode] });
  if (body.default_agent !== undefined) writeDefaultAgent(body.default_agent, env);
  return send(200, { ...envelope(), ...(await readBoxSettings({ env, now: m.now(), version: m.version })) });
}
