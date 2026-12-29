// The box's administration, as the Studio's Settings and the mobile API's box.admin both run it (routes-system.mjs /api/stacks,
// /api/packages, /api/addons, /api/models; mobile-admin.mjs /m/v1/stacks, /packages, /addons, /models): the same commands
// (swarmbox-stack, swarmbox-addon, swarmbox-models), the same checks and the same jobs (jobs.mjs), here once. A refusal is an
// OpError with the Studio's code, which each side puts in its own error body.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { chatsOf } from './chat-link.mjs';
import { BOX_KEYS, SYSOP_FILE_KEYS, appliesOf, applyToEnv, writeBoxSettings } from './box-settings.mjs';
import { SYSOP_FILE_CHECKS, clearSysopConfigKeys, writeSysopConfig } from './sysop-store.mjs';
import { ADDON_BIN, detectTerminalAgent, readBoxConfigSnapshot, runCommand, runCommandEnv, terminalCwd } from './hc-client.mjs';
import { startJob } from './jobs.mjs';
import { readPins } from './pins-store.mjs';
import { discoverProjects, stackParts } from './repo-discovery.mjs';

/** A refusal of an operation: its HTTP status, its code (errors.js), a line for a person, and facts to add to the body. */
export class OpError extends Error {
  constructor(status, code, message, extra = {}) {
    super(message);
    this.status = status;
    this.code = code;
    this.extra = extra;
  }
}

export const STACK_BIN = process.env.SWARMBOX_TEST_STACK_BIN || 'swarmbox-stack';
// An install may download gigabytes (local-models: an engine and a model of several GB): it runs as a job, with this much time
export const ADDON_INSTALL_MS = 90 * 60000;
const STACK_ACTION_MS = 60 * 60000;
// One stack action at a time, of the box or of any project: they share the Nix store, and a first build is a heavy job
export const STACK_JOB = 'stacks';
export const MODELS_JOB = 'models';
// the target of a job of Settings > Packages (not a project's path, which always starts with /)
export const PACKAGES_TARGET = '@packages';
// a nixpkgs attribute, as swarmbox-stack's PKG_RE: google-cloud-sdk, python3Packages.requests
export const PKG_NAME_RE = /^[A-Za-z_][A-Za-z0-9_+-]*(\.[A-Za-z_][A-Za-z0-9_+-]*)*$/;
const SEARCH_WORD_RE = /^[A-Za-z0-9._+-]{1,60}$/;
export const STACK_PROJECT_ACTIONS = ['trust', 'untrust', 'build', 'upgrade'];
export const MODEL_NAME_RE = /^[a-z0-9][a-z0-9._-]{0,40}$/;
export const ENGINE_BACKENDS = ['llamacpp', 'basalt'];
const ENGINE_VERSION_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$/;
export const lastLines = (r) => (r.stderr || r.stdout || '').split('\n').filter(Boolean).slice(-3).join('\n').replace(/^swarmbox-stack: /gm, '');

// ---- stacks

// startStackJob(action, args, target): `swarmbox-stack ARGS` as the job of the stacks, on the project `target` ('' for the box); its
// message is the last lines it wrote
export function startStackJob(action, args, target = '') {
  return startJob(STACK_JOB, action, async (progress) => {
    const r = await runCommand(STACK_BIN, args, null, STACK_ACTION_MS, progress);
    const tail = (r.stderr || r.stdout || '').split('\n').filter(Boolean).slice(-3).join('\n');
    if (!r.ok) return { ok: false, error: `stack_${action}_failed`, message: tail || `swarmbox-stack ${action} failed` };
    return { ok: true, message: tail || `swarmbox-stack ${action}: done` };
  }, target);
}

// Every folder that may be a project with a stack, for `swarmbox-stack status --json DIR...`: the parts of the repositories the
// Studio knows and of the folders under the worktree root (`swarmbox-worktree scan`: the worktrees git knows, each with its record,
// and the orphans, folders git does not know as a worktree). Projects direnv already allows are found by the stack itself; these
// add the ones nobody trusted yet (a clone, a worktree whose environment files changed), so the page can offer to review them.
function stackCandidateDirs(terminals, scan) {
  const out = new Set();
  try {
    for (const p of discoverProjects(terminals, readPins())) for (const part of p.parts || []) out.add(part.path);
  } catch (_) {}
  for (const d of [...(scan.worktrees || []), ...(scan.orphans || [])]) for (const part of stackParts(d)) out.add(part.path);
  return [...out];
}

// scanWorktrees(runWt): `swarmbox-worktree scan`, or nothing known when it fails (the page then shows what the stack lists)
export async function scanWorktrees(runWt) {
  try {
    const r = await runWt(['scan']);
    if (r && Array.isArray(r.worktrees) && Array.isArray(r.orphans)) return r;
  } catch (_) {}
  return { worktrees: [], orphans: [] };
}

const underDir = (p, dir) => p === dir || p.startsWith(`${dir}/`);

/** `swarmbox-stack status --json` over the known folders, each project with agent_active and orphan; { available: false } without it. */
export async function stackStatus(terminals, runWt) {
  const scan = await scanWorktrees(runWt);
  const r = await runCommand(STACK_BIN, ['status', '--json', ...stackCandidateDirs(terminals, scan)], null, 30000);
  if (r.code === 127) return { available: false };
  const data = JSON.parse(r.stdout);
  // a project whose checkout (the worktree, or the main folder) has a live agent: an action there shows up in that agent's git
  const live = terminals.filter((t) => detectTerminalAgent(t)).map((t) => terminalCwd(t)).filter(Boolean);
  for (const p of data.projects || []) {
    const top = p.part && p.path.endsWith(`/${p.part}`) ? p.path.slice(0, -(p.part.length + 1)) : p.path;
    p.agent_active = live.some((c) => c === top || c.startsWith(`${top}/`));
    // in a folder of the worktree root that is no worktree any more: the page offers to remove that folder, not to trust it
    p.orphan = (scan.orphans || []).find((d) => underDir(p.path, d)) || null;
    if (p.orphan && !p.repo) {   // git knows nothing of it: named by where it sits, <root>/<repo>/<folder>/<part>
      Object.assign(p, { repo: path.basename(path.dirname(p.orphan)), worktree: path.basename(p.orphan),
        part: p.path === p.orphan ? null : path.relative(p.orphan, p.path) });
    }
  }
  return { available: true, ...data };
}

/** A known project (its path in the status list): 404 unknown_project otherwise. */
export async function knownStackProject(terminals, runWt, want) {
  let status;
  try { status = await stackStatus(terminals, runWt); } catch (_) { status = { projects: [] }; }
  const proj = (status.projects || []).find((p) => p.path === want);
  if (!proj) throw new OpError(404, 'unknown_project', `not a known project: ${want}`);
  return proj;
}

/** An action on a known project as the job of the stacks: never on an orphan folder (409), only a known action (400). */
export function startStackProjectJob(proj, action) {
  if (proj.orphan) throw new OpError(409, 'orphan_project', `${proj.orphan} is no worktree any more: remove the folder instead`);
  if (!STACK_PROJECT_ACTIONS.includes(action)) throw new OpError(400, 'bad_action', `unknown action: ${action}`);
  return startStackJob(action, [action, proj.path], proj.path);
}

// ---- packages (docs/stacks.md): the nixpkgs packages of the whole box (`swarmbox-stack global`), THE job of the stacks to change

/** `swarmbox-stack global list --json`, { available: false } without it; 502 packages_list_failed when it gives no JSON. */
export async function packagesList() {
  const r = await runCommand(STACK_BIN, ['global', 'list', '--json'], null, 30000);
  if (r.code === 127) return { available: false };
  try {
    return { available: true, ...JSON.parse(r.stdout) };
  } catch (_) {
    throw new OpError(502, 'packages_list_failed', lastLines(r) || 'swarmbox-stack global list gave no JSON');
  }
}

/** A search of the package index (the first one downloads it): 400 bad_search for words it cannot take, 502 when it fails. */
export async function packagesSearch(q, limit = 12) {
  const words = String(q || '').split(/\s+/).map((w) => w.replace(/^-+/, '')).filter(Boolean);
  if (!words.length || words.length > 8 || words.some((w) => !SEARCH_WORD_RE.test(w))) {
    throw new OpError(400, 'bad_search', 'search with letters, digits and . _ + -');
  }
  const r = await runCommand(STACK_BIN, ['global', 'search', '--json', '--limit', String(limit), ...words], null, 180000);
  try {
    return JSON.parse(r.stdout);
  } catch (_) {
    throw new OpError(502, 'packages_search_failed', lastLines(r) || 'swarmbox-stack global search failed');
  }
}

/** add, remove, update or refresh as the job of the stacks: 400 bad_packages for names it cannot take. */
export function startPackagesJob(action, names) {
  if (names.length > 20 || names.some((n) => !PKG_NAME_RE.test(n)) || ((action === 'add' || action === 'remove') && !names.length)
    || (action === 'refresh' && names.length)) {
    throw new OpError(400, 'bad_packages', 'give nixpkgs package names, such as google-cloud-sdk');
  }
  return startStackJob(action, ['global', action, ...names], PACKAGES_TARGET);
}

// ---- containers (docs/nested-podman.md, "Freeing space"): what the nested Podman holds (`swarmbox-podman status --json`) and
// freeing it, as THE job of the containers (one at a time: a prune of thousands of layers is disk-heavy). swarmbox-podman prunes
// only what Podman calls unused and never forces a removal, so nothing that runs or is in use goes.

export const CONTAINERS_BIN = process.env.SWARMBOX_TEST_CONTAINERS_BIN || 'swarmbox-podman';
export const CONTAINERS_JOB = 'containers';
export const CONTAINERS_PRUNE = ['stopped', 'dangling', 'unused', 'volumes', 'all'];
export const CONTAINERS_KINDS = ['image', 'container', 'volume'];
// a name or an ID as swarmbox-podman takes it (its NAME_RE), never an option
const CONTAINER_NAME_RE = /^[A-Za-z0-9][A-Za-z0-9_.:/@+-]{0,254}$/;
const CONTAINERS_ACTION_MS = 60 * 60000;
// thousands of images and containers are some hundred kilobytes of JSON
const CONTAINERS_OUTPUT_MAX = 8 * 1024 * 1024;
const containersTail = (r) => (r.stderr || r.stdout || '').split('\n').filter(Boolean).slice(-3).join('\n').replace(/^swarmbox-podman: /gm, '');

/** `swarmbox-podman status --json`, { available: false } without it (or without podman); 502 containers_status_failed. */
export async function containersStatus() {
  const r = await runCommandEnv(CONTAINERS_BIN, ['status', '--json'], process.env, 60000, null, null, null, CONTAINERS_OUTPUT_MAX);
  if (r.code === 127) return { available: false };
  try {
    const data = JSON.parse(r.stdout);
    if (!data || typeof data !== 'object') throw new Error('no object');
    if (data.available !== false) data.api = await containersApi();
    return data;
  } catch (_) {
    throw new OpError(502, 'containers_status_failed', containersTail(r) || 'swarmbox-podman status gave no JSON');
  }
}

// The API service of the nested Podman (`podman -c <box>` from the host; entrypoint step 8): on demand (the default, ~55 MB less while
// nobody uses it) or always. `swarmbox-podman api` saves the mode and its supervisor applies it at once; the containers keep running.
export const CONTAINERS_API_MODES = ['on-demand', 'always'];

/** `swarmbox-podman api --json`: { mode, running, supervised }, or null when it cannot be read. */
export async function containersApi() {
  const r = await runCommandEnv(CONTAINERS_BIN, ['api', '--json'], process.env, 15000);
  try {
    const data = JSON.parse(r.stdout);
    return data && typeof data === 'object' && CONTAINERS_API_MODES.includes(data.mode) ? data : null;
  } catch (_) {
    return null;
  }
}

/** Choose the mode: 400 bad_api_mode, 502 containers_api_failed; then the new { mode, running, supervised }. */
export async function setContainersApi(mode) {
  if (!CONTAINERS_API_MODES.includes(mode)) throw new OpError(400, 'bad_api_mode', `mode one of: ${CONTAINERS_API_MODES.join(', ')}`);
  const r = await runCommandEnv(CONTAINERS_BIN, ['api', mode], process.env, 15000);
  if (r.code !== 0) throw new OpError(502, 'containers_api_failed', containersTail(r) || 'swarmbox-podman api failed');
  return (await containersApi()) || { mode, running: false, supervised: false };
}

function startContainersCommand(action, args, target) {
  return startJob(CONTAINERS_JOB, action, async (progress) => {
    const r = await runCommand(CONTAINERS_BIN, args, null, CONTAINERS_ACTION_MS, progress);
    const tail = containersTail(r);
    if (!r.ok) return { ok: false, error: `containers_${action}_failed`, message: tail || `swarmbox-podman ${action} failed` };
    // done: what it freed or removed, its last line
    return { ok: true, message: tail.split('\n').pop() || `swarmbox-podman ${action}: done` };
  }, target);
}

/** A prune as the job of the containers: 400 bad_prune for what it does not know. */
export function startContainersPruneJob(what) {
  if (!CONTAINERS_PRUNE.includes(what)) throw new OpError(400, 'bad_prune', `prune one of: ${CONTAINERS_PRUNE.join(', ')}`);
  return startContainersCommand('prune', ['prune', what], what);
}

/** Removing images, containers or volumes by name as the job of the containers: 400 bad_remove for a kind or a name it cannot take. */
export function startContainersRemoveJob(kind, names) {
  if (!CONTAINERS_KINDS.includes(kind) || !Array.isArray(names) || !names.length || names.length > 50
    || names.some((n) => typeof n !== 'string' || !CONTAINER_NAME_RE.test(n))) {
    throw new OpError(400, 'bad_remove', 'give a kind (image, container or volume) and up to 50 names');
  }
  return startContainersCommand('remove', ['rm', kind, ...names], `${kind}:${names.join(',')}`);
}

// ---- storage: disk usage (`swarmbox-disk status --json`) and freeing space (`swarmbox-disk clean TARGET`) as THE job of storage

const ADMIN_HERE = path.dirname(fileURLToPath(import.meta.url));
export const STORAGE_JOB = 'storage';
export const STORAGE_TARGETS = ['containers', 'nix', 'worktrees', 'caches', 'agents', 'safe'];
const STORAGE_ACTION_MS = 60 * 60000;
const STORAGE_OUTPUT_MAX = 4 * 1024 * 1024;
const storageTail = (r) => {
  const src = (r.stderr || '').trim() ? r.stderr : r.stdout;
  return (src || '').split('\n').filter(Boolean).slice(-3).join('\n').replace(/^swarmbox-disk: /gm, '');
};

export function diskBin() {
  if (process.env.SWARMBOX_TEST_DISK_BIN) return process.env.SWARMBOX_TEST_DISK_BIN;
  if (fs.existsSync('/usr/local/bin/swarmbox-disk')) return '/usr/local/bin/swarmbox-disk';
  const local = path.resolve(ADMIN_HERE, '..', '..', 'scripts', 'swarmbox-disk.py');
  if (fs.existsSync(local)) return local;
  return 'swarmbox-disk';
}

/** `swarmbox-disk status --json`, { available: false } without it; 502 storage_status_failed when it gives no JSON. */
export async function storageStatus() {
  const r = await runCommandEnv(diskBin(), ['status', '--json'], process.env, 60000, null, null, null, STORAGE_OUTPUT_MAX);
  if (r.code === 127) return { available: false };
  try {
    const data = JSON.parse(r.stdout);
    if (!data || typeof data !== 'object') throw new Error('no object');
    return { available: true, ...data };
  } catch (_) {
    throw new OpError(502, 'storage_status_failed', storageTail(r) || 'swarmbox-disk status gave no JSON');
  }
}

/** A cleanup target as the job of storage: 400 bad_storage_target for one it does not know. */
export function startStorageCleanJob(target) {
  if (!STORAGE_TARGETS.includes(target)) {
    throw new OpError(400, 'bad_storage_target', `target one of: ${STORAGE_TARGETS.join(', ')}`);
  }
  return startJob(STORAGE_JOB, 'clean', async (progress) => {
    const r = await runCommand(diskBin(), ['clean', target], null, STORAGE_ACTION_MS, progress);
    const tail = storageTail(r);
    if (!r.ok) {
      return { ok: false, error: 'storage_clean_failed', message: tail || `swarmbox-disk clean ${target} failed` };
    }
    return { ok: true, message: tail.split('\n').pop() || `swarmbox-disk clean ${target}: done` };
  }, target);
}

// ---- addons

// The install of an addon: install, update and remove (the install only, never its settings). Update of a floating addon installs it
// again (`install --force`: the newest release); of a pinned one, offered only when the image names another version than the
// workspace holds (the box start does it by itself, `swarmbox-addon sync`, so this is the retry), it is `install` without --force,
// which is that update: its data kept, the old version deleted. One that updates itself is not offered. Refused at once: 404
// unknown_addon, 409 addon_update_refused or addon_remove_refused; the rest is the addon's job.
export function startAddonJob(addonName, action, { hc, hub }) {
  const addon = readBoxConfigSnapshot(hc.listSnapshot()).addons.find((a) => a.name === addonName);
  if (!addon) throw new OpError(404, 'unknown_addon', `addon "${addonName}" not found`);
  if ((action === 'update' && !addon.canUpdate) || (action === 'remove' && !addon.canRemove)) {
    throw new OpError(409, `addon_${action}_refused`, `${addonName} cannot be ${action === 'update' ? 'updated' : 'removed'} here`);
  }
  const update = addon.updatePolicy === 'image' ? ['install', addonName] : ['install', addonName, '--force'];
  const args = { install: ['install', addonName], update, remove: ['remove', addonName] }[action];
  return startJob(`addon:${addonName}`, action, async (progress) => {
    const r = await runCommand(ADDON_BIN, args, null, action === 'remove' ? 180000 : ADDON_INSTALL_MS, progress);
    if (!r.ok) {
      const text = (r.stderr || r.stdout || '').trim();
      return { ok: false, error: `addon_${action}_failed`, message: text.split('\n').slice(-6).join('\n') || `swarmbox-addon ${args.join(' ')} failed` };
    }
    if (action !== 'remove') {
      progress('swarmbox-addon prepare\n');
      await runCommand(ADDON_BIN, ['prepare'], null, 60000);
    }
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    return { ok: true, message: r.stdout || `${addonName}: ${action} done`, result: { addon: addonName, config: readBoxConfigSnapshot(hc.listSnapshot()) } };
  });
}

// ---- local models (docs/local-models.md)

// The program of the local-models addon, by where swarmbox-addon says it is installed (never the shim on PATH, which would install the
// addon on first use); null when it is not installed. SWARMBOX_TEST_MODELS_BIN replaces it in tests.
export async function modelsBin() {
  if (process.env.SWARMBOX_TEST_MODELS_BIN !== undefined) return process.env.SWARMBOX_TEST_MODELS_BIN || null;
  const r = await runCommand(ADDON_BIN, ['where', 'local-models', 'swarmbox-models'], null, 10000);
  const p = r.ok ? r.stdout.trim() : '';
  return p && path.isAbsolute(p) ? p : null;
}

/** modelsBin(), or 409 models_not_installed. */
export async function requireModelsBin() {
  const bin = await modelsBin();
  if (!bin) throw new OpError(409, 'models_not_installed', 'the local-models addon is not installed');
  return bin;
}

export function modelsLastLine(r) {
  return (r.stderr || r.stdout || '').split('\n').filter(Boolean).slice(-1).join('').replace(/^swarmbox-models: /, '');
}

export async function modelsStatus(bin) {
  const r = await runCommand(bin, ['status', '--json'], null, 20000);
  if (!r.ok) throw new Error((r.stderr || '').trim() || 'swarmbox-models status failed');
  return JSON.parse(r.stdout);
}

/** The status of the addon as Settings shows it: { available: false } without it; 502 models_status_failed. */
export async function modelsStatusView() {
  const bin = await modelsBin();
  if (!bin) return { available: false };
  try {
    return { available: true, ...(await modelsStatus(bin)) };
  } catch (e) {
    throw new OpError(502, 'models_status_failed', e.message);
  }
}

// A .gguf of Hugging Face added to the catalogue of the box (swarmbox-models add: pinned to the commit, checked, then downloaded)
export async function startModelAddJob(rawRef, rawName) {
  const ref = typeof rawRef === 'string' ? rawRef.trim() : '';
  const name = typeof rawName === 'string' ? rawName.trim() : '';
  if (!ref || ref.length > 600 || /\s/.test(ref)) throw new OpError(400, 'bad_model_ref', 'give the address of one .gguf file of Hugging Face');
  if (name && !MODEL_NAME_RE.test(name)) throw new OpError(400, 'bad_model_name', `not a name: ${name}`);
  const bin = await requireModelsBin();
  const args = ['add', ...(name ? ['--name', name] : []), '--', ref];   // `--`: a reference is never taken for an option
  return startJob(MODELS_JOB, 'add', async (progress) => {
    const r = await runCommand(bin, args, null, ADDON_INSTALL_MS, progress);
    const lines = (r.stderr || r.stdout || '').split('\n').filter(Boolean);
    if (r.ok) return { ok: true, message: lines.slice(-1).join('') };
    return { ok: false, error: 'model_add_failed', message: `the model could not be added: ${lines.slice(-1).join('') || 'swarmbox-models add failed'}` };
  }, name || '');
}

function engineBackend(raw) {
  const backend = typeof raw === 'string' && raw.trim() ? raw.trim() : 'llamacpp';
  if (!ENGINE_BACKENDS.includes(backend)) throw new OpError(400, 'bad_engine_backend', `not a backend: ${backend}`);
  return backend;
}

// Update an inference engine (llamacpp or basalt) independently of the box image (SHA-256 verified GitHub release): a cancellable job
export async function startEngineUpdateJob(rawBackend, rawVersion) {
  const backend = engineBackend(rawBackend);
  const version = typeof rawVersion === 'string' ? rawVersion.trim() : '';
  if (version && !ENGINE_VERSION_RE.test(version)) throw new OpError(400, 'bad_engine_version', `not a release tag: ${version}`);
  const bin = await requireModelsBin();
  const args = ['engine', 'update', '--backend', backend, '--progress-json', ...(version ? ['--version', version] : [])];
  return startJob(MODELS_JOB, 'engine_update', async (progress, signal) => {
    const r = await runCommand(bin, args, null, ADDON_INSTALL_MS, progress, signal);
    const lines = (r.stderr || r.stdout || '').split('\n').filter((l) => l && !/^[\w.-]+: @[a-z]+ \{/.test(l));
    if (r.ok) return { ok: true, message: lines.slice(-1).join('') };
    return { ok: false, error: 'engine_update_failed', message: `the engine could not be updated: ${lines.slice(-1).join('') || 'swarmbox-models engine update failed'}` };
  }, backend, { cancellable: true });
}

/** Reset (remove) an engine: the status after it; 500 engine_reset_failed. */
export async function engineReset(rawBackend) {
  const backend = engineBackend(rawBackend);
  const bin = await requireModelsBin();
  const r = await runCommand(bin, ['engine', 'reset', '--backend', backend], null, 30000);
  if (!r.ok) throw new OpError(500, 'engine_reset_failed', `the engine could not be reset: ${modelsLastLine(r) || 'swarmbox-models engine reset failed'}`);
  return { available: true, ...(await modelsStatus(bin)) };
}

/** Unload the model in memory (swarmbox-models stop): the status after it; 500 model_unload_failed. */
export async function modelsUnload() {
  const bin = await requireModelsBin();
  const r = await runCommand(bin, ['stop'], null, 15000);
  if (!r.ok) throw new OpError(500, 'model_unload_failed', `the model could not be unloaded: ${modelsLastLine(r) || 'swarmbox-models stop failed'}`);
  return { available: true, ...(await modelsStatus(bin)) };
}

// A search of Hugging Face's GGUF repositories, ranked (swarmbox-models search --json), or the models of one of them with how each
// fits this box (files --json): read only, no job; a query or a repository is never taken for an option (`--`)
export async function modelsSearch(kind, rawArg) {
  const search = kind === 'search';
  const arg = String(rawArg || '').trim();
  if (search ? !arg || arg.length > 100 : !/^[A-Za-z0-9][A-Za-z0-9._-]{0,95}\/[A-Za-z0-9][A-Za-z0-9._-]{0,95}$/.test(arg)) {
    throw new OpError(400, 'bad_model_search', search ? 'Give what to search for' : 'Give a repository as OWNER/NAME');
  }
  const bin = await requireModelsBin();
  const r = await runCommand(bin, [search ? 'search' : 'files', '--json', '--', arg], null, 45000);
  if (!r.ok) throw new OpError(502, 'model_search_failed', modelsLastLine(r) || 'Hugging Face cannot be reached');
  try { return JSON.parse(r.stdout); } catch { throw new OpError(502, 'model_search_failed', 'swarmbox-models gave no answer'); }
}

// The models.* settings chosen in the box (swarmbox-models use): over the host keys, applied now (the model in memory is unloaded,
// the endpoint file written again), then the addons are prepared again so that OpenCode's config names the new model. No reset.
// `settings`: { model, device, context, idle, vision }, each a value, null (back to the host key) or absent.
export async function modelsUse(settings) {
  const args = ['use'];
  for (const key of ['model', 'device', 'context', 'idle', 'vision']) {
    if (settings[key] === undefined) continue;
    const v = settings[key] === null ? 'host' : String(settings[key]);
    if (!MODEL_NAME_RE.test(v)) throw new OpError(400, 'bad_model_params', `not a value of models.${key}: ${v}`);
    args.push(`--${key}`, v);
  }
  if (args.length === 1) throw new OpError(400, 'bad_model_params', 'nothing to change');
  const bin = await requireModelsBin();
  const r = await runCommand(bin, args, null, 30000);
  if (!r.ok) throw new OpError(400, 'bad_model_params', `not accepted: ${modelsLastLine(r)}`);
  await runCommand(ADDON_BIN, ['prepare'], null, 60000);
  return { available: true, ...(await modelsStatus(bin)) };
}

/** A model of the catalogue and the status it was found in: 404 unknown_model, 502 models_status_failed. */
export async function catalogueModel(bin, name) {
  let st;
  try { st = await modelsStatus(bin); } catch (e) { throw new OpError(502, 'models_status_failed', e.message); }
  const model = (st.models || []).find((m) => m.name === name);
  if (!model) throw new OpError(404, 'unknown_model', `not a model of the catalogue: ${name}`);
  return { st, model };
}

// fetch, remove or tune one model of the catalogue as THE job of the models (one at a time); the model the settings use now cannot be
// removed (409 model_in_use). Tune says each step as `@tune {json}` (the job's detail) and stops cleanly on Cancel (SIGTERM).
// `then(bin)`: what runs after the command succeeded, inside the job (the mobile API's load makes the model the one in use).
export async function startModelJob(name, action, { then = null, jobAction = action } = {}) {
  const bin = await requireModelsBin();
  const { st } = await catalogueModel(bin, name);
  if (action === 'remove' && st.model === name) throw new OpError(409, 'model_in_use', `${name} is the model of the settings`);
  const args = action === 'tune' ? ['tune', name, '--progress-json'] : [action, name];
  return startJob(MODELS_JOB, jobAction, async (progress, signal) => {
    const r = await runCommand(bin, args, null, action === 'remove' ? 60000 : ADDON_INSTALL_MS, progress, signal);
    const lines = (r.stderr || r.stdout || '').split('\n').filter((l) => l && !/^[\w.-]+: @[a-z]+ \{/.test(l));
    if (!r.ok) {
      return { ok: false, error: `model_${action}_failed`, message: lines.slice(-(action === 'tune' ? 1 : 3)).join('\n') || `swarmbox-models ${action} failed` };
    }
    if (then) return then(bin, progress, lines);
    return { ok: true, message: lines.slice(-1).join('') };
  }, name, { cancellable: action === 'tune' });
}

// ---- settings chosen in the box (box-settings.mjs): applied at once, no host command

const RUN_DIR = process.env.SB_RUN_DIR || process.env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox';
const IMAGE_ADDONS = process.env.SWARMBOX_IMAGE_ADDONS_DIR || '/usr/local/lib/swarmbox/addons';
const WEB_BIN = process.env.SWARMBOX_TEST_WEB_BIN || 'swarmbox-web';
const alive = (pid) => { try { process.kill(pid, 0); return true; } catch (e) { return e.code === 'EPERM'; } };
const readPid = (file) => { try { const n = Number(fs.readFileSync(file, 'utf8').trim()); return Number.isInteger(n) && n > 1 ? n : 0; } catch (_) { return 0; } };

// The sysop again, with the box's values: its watcher ends (it stops the service first), then the addon's prepare.sh starts both, from
// this server's environment (the box's values laid over it). Nothing when the sysop is not installed or not running.
export async function restartSysop({ runDir = RUN_DIR, addonsDir = IMAGE_ADDONS } = {}) {
  const pid = readPid(path.join(runDir, 'sysop', 'watch.pid')) || readPid(path.join(runDir, 'sysop', 'serve.pid'));
  if (!pid || !alive(pid)) return { ok: true, restarted: false };
  try { process.kill(pid, 'SIGTERM'); } catch (_) {}
  for (let i = 0; i < 150 && alive(pid); i += 1) await new Promise((r) => setTimeout(r, 100));
  const script = path.join(addonsDir, 'sysop', 'prepare.sh');
  if (!fs.existsSync(script)) return { ok: false, restarted: false, message: `no ${script}` };
  const r = await runCommandEnv('bash', [script], { ...process.env, SWARMBOX_ADDON_DIR: path.dirname(script) }, 30000);
  return { ok: r.ok, restarted: r.ok, message: (r.stderr || '').trim().split('\n').slice(-2).join('\n') };
}

// The engine of the Chat with the settings of now: on, off, or other days (scripts/swarmbox-chat.sh). Its agents go on working.
export async function restartChat() {
  const r = await runCommand('swarmbox-chat', ['restart'], null, 10000);
  return { ok: r.ok, message: r.ok ? '' : (r.stderr || r.message || '').trim() };
}

// The Web Studio and the voice front again (`swarmbox-web restart`: the supervisor starts `swarmbox-web run`, which sources the box's
// values): after the answer is sent, since this server is what restarts; the page reconnects by itself.
export function restartWebSoon(delayMs = 600) {
  setTimeout(() => { runCommand(WEB_BIN, ['restart'], null, 10000).catch(() => {}); }, delayMs).unref?.();
}

// The Whisper model `name` downloaded when the box lacks it (swarmbox-voice model fetch), then the Web Studio and the voice front start
// again with it: a job (key voice-model) the page follows. Null when the model is there already (or the addon is not installed).
export async function startVoiceModelJob(name) {
  const where = await runCommand(ADDON_BIN, ['where', 'voice', 'swarmbox-voice'], null, 10000);
  const bin = where.ok ? where.stdout.trim() : '';
  if (!bin) return null;
  const list = await runCommand(bin, ['model', 'list'], null, 15000);
  const row = (list.stdout || '').split('\n').find((l) => l.split(/\s+/)[0] === name);
  if (!row || /\binstalled\s*$/.test(row)) return null;
  return startJob('voice-model', 'fetch', async (progress) => {
    const r = await runCommand(bin, ['model', 'fetch', name], null, 60 * 60000, progress);
    if (!r.ok) return { ok: false, error: 'voice_model_failed', message: lastLines(r) || `swarmbox-voice model fetch ${name} failed` };
    restartWebSoon(300);
    return { ok: true, message: `${name}: downloaded` };
  }, name).job;
}

/**
 * POST /api/box-settings {settings: {KEY: value, or null to go back to the host's}}: every value checked before anything is written; the
 * sysop's keys of its config.json go there, the others to box-settings.json; then what reads them starts again (the sysop now, the Web
 * Studio just after the answer) and the addons a new WITH names are installed. Answers { config, applied, jobs, restart_web }.
 */
export async function applyBoxSettings(body, { hc, hub }, deps = {}) {
  const given = body && typeof body.settings === 'object' && body.settings && !Array.isArray(body.settings) ? body.settings : null;
  if (!given || Object.keys(given).length === 0) throw new OpError(400, 'bad_box_settings', 'settings takes at least one key');
  const sysopPatch = {};
  const sysopClear = [];
  const boxChanges = {};
  for (const [k, raw] of Object.entries(given)) {
    const v = raw === null || raw === undefined ? '' : String(raw).trim();
    if (SYSOP_FILE_KEYS[k]) {
      const { file, to } = SYSOP_FILE_KEYS[k];
      if (v === '') { sysopClear.push(file); continue; }
      const val = to(v);
      if (val === null || Number.isNaN(val) || !SYSOP_FILE_CHECKS[file](val)) {
        throw new OpError(400, 'bad_box_settings', `${k}: not a value the sysop takes: ${v}`, { key: k });
      }
      sysopPatch[file] = val;
    } else if (BOX_KEYS[k]) {
      boxChanges[k] = raw === null || raw === undefined ? null : v;   // null forgets the box's value; '' is held by a single key
      const rule = v === '' ? null : BOX_KEYS[k].check(v);
      if (rule) throw new OpError(400, 'bad_box_settings', `${k}: ${rule}`, { key: k, rule });
    } else {
      throw new OpError(400, 'bad_box_settings', `${k} is set on the host only, not from the box`, { key: k, host_only: true });
    }
  }
  // what the programs read now (the box's value over the host's): a change is what alters it, as clearing a single key the host had set
  const before = Object.fromEntries(Object.keys(boxChanges).map((k) => [k, process.env[BOX_KEYS[k].env] || '']));
  try {
    if (Object.keys(sysopPatch).length) writeSysopConfig(sysopPatch, { by: 'studio' });
    if (sysopClear.length) clearSysopConfigKeys(sysopClear, { by: 'studio' });
  } catch (e) {
    throw new OpError(409, 'sysop_config_damaged', `the sysop's config.json could not be updated: ${e.message}`);
  }
  const applied = [];
  const jobs = [];
  let restartWeb = false;
  if (Object.keys(boxChanges).length) {
    writeBoxSettings(boxChanges);
    applyToEnv(process.env);
    const changed = Object.keys(boxChanges).filter((k) => before[k] !== (process.env[BOX_KEYS[k].env] || ''));
    const needs = appliesOf(changed);
    if (needs.includes('sysop')) {
      const r = await (deps.restartSysop || restartSysop)();
      applied.push({ what: 'sysop', ok: r.ok, restarted: r.restarted, message: r.message || '' });
    }
    if (needs.includes('chat-view')) chatsOf(hc).refresh();
    if (needs.includes('chat')) {
      const r = await (deps.restartChat || restartChat)();
      applied.push({ what: 'chat', ok: r.ok, restarted: r.ok, message: r.message || '' });
    }
    if (needs.includes('with')) {
      const installed = new Set(readBoxConfigSnapshot(hc.listSnapshot()).addons.filter((a) => a.installed).map((a) => a.name));
      for (const name of (process.env.SWARMBOX_WITH || '').split(',').filter(Boolean)) {
        if (installed.has(name)) continue;
        try { jobs.push(startAddonJob(name, 'install', { hc, hub }).job); } catch (e) { applied.push({ what: `addon:${name}`, ok: false, message: e.message }); }
      }
    }
    if (needs.includes('web')) {
      // a Whisper model the box does not have yet is downloaded first (it would fail every recording), then the Web Studio starts again;
      // Parakeet (parakeet-v3, the default when the variable is empty) is fetched by the voice service itself
      const model = changed.includes('voice.stt.model') ? (process.env.SWARMBOX_VOICE_STT_MODEL || 'parakeet-v3') : '';
      const fetchJob = model && model !== 'auto' && model !== 'parakeet-v3' ? await (deps.startVoiceModelJob || startVoiceModelJob)(model) : null;
      if (fetchJob) jobs.push(fetchJob);
      else restartWeb = true;
    }
  }
  return { config: readBoxConfigSnapshot(hc.listSnapshot()), applied, jobs, restart_web: restartWeb };
}
