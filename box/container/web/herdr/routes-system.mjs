// HTTP routes for health, theme, open-url, image paste, agent registry, config/addons,
// touch debug, Sysop controls/context, and read-only local file preview (/api/files/*).

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { agentIconPath, browserRegistry, resolveAgent } from './agents.mjs';
import { installStates } from './addons-status.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
function agentAuthBin() {
  if (process.env.SWARMBOX_AGENT_AUTH_BIN) return process.env.SWARMBOX_AGENT_AUTH_BIN;
  if (fs.existsSync('/usr/local/bin/swarmbox-agent-auth')) return '/usr/local/bin/swarmbox-agent-auth';
  return path.resolve(HERE, '..', '..', 'scripts', 'swarmbox-agent-auth.py');
}
import {
  ADDON_BIN,
  HERDR_THEMES,
  HOME,
  SB_RUN_DIR,
  SB_STATE_DIR,
  readBoxConfigSnapshot,
  runCommand,
  runCommandEnv,
  saveTheme,
} from './hc-client.mjs';
import {
  decodeRawPath,
  listDirectory,
  readTextFile,
  resolveAndStat,
  sandboxHeadersForRaw,
} from './file-preview.mjs';
import {
  MAX_IMAGE_BYTES,
  SECURITY_HEADERS,
  isLoopbackAddress,
  readBinaryBody,
  readBody,
  savePastedImage,
  sendJson,
  serveFile,
  validateOpenUrl,
} from './http-utils.mjs';

import { botsOf } from './bots-link.mjs';
import { cancelJob, getJob, listJobs, sendJob } from './jobs.mjs';
import { voiceEventLine, voiceEventLog } from './voice-events.mjs';
import {
  OpError,
  applyBoxSettings,
  restartWebSoon,
  engineReset,
  knownStackProject,
  modelsBin,
  modelsLastLine,
  modelsSearch,
  modelsStatusView,
  modelsUnload,
  modelsUse,
  packagesList,
  packagesSearch,
  scanWorktrees,
  containersStatus,
  setContainersApi,
  startAddonJob,
  startContainersPruneJob,
  startContainersRemoveJob,
  startEngineUpdateJob,
  startModelAddJob,
  startModelJob,
  startPackagesJob,
  startStackJob,
  startStackProjectJob,
  startStorageCleanJob,
  stackStatus,
  storageStatus,
} from './admin-ops.mjs';
import { languageSnapshot, resolveAgentLocale, writeLanguagePrefs } from './agent-language.mjs';
import { writeFileAtomic } from './state-file.mjs';
import { detectTerminalAgent, terminalCwd } from './hc-client.mjs';
import { readPins, runWorktreeCmd } from './pins-store.mjs';
import { discoverProjects, stackParts } from './repo-discovery.mjs';

// The usage page (/usage): `swarmbox-usage --json --timeline` (the agents' tokens and estimated cost per worktree, from its ledger of
// their transcripts); USAGE_SWEEP_MS: how often the Web Studio copies what is new into that ledger (server.mjs)
const USAGE_BIN = process.env.SWARMBOX_TEST_USAGE_BIN || 'swarmbox-usage';
// The most of the usage report the server reads: all time with its hourly timeline grows by some kilobytes a day
const USAGE_OUTPUT_MAX = 32 * 1024 * 1024;
const USAGE_SINCE = new Set(['24h', '7d', '30d']);
// or a moment with its offset: the page asks from a local midnight, so a period is whole days of the user's own calendar
const USAGE_SINCE_AT_RE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2})$/;
const USAGE_BY = new Set(['worktree', 'agent', 'model', 'session']);
export const USAGE_SWEEP_MS = 3600e3;
export { USAGE_BIN };

// The run of `swarmbox-usage --json --timeline` behind /api/usage /usage (mobile-reads.mjs), its arguments
// already checked: the timeline per agent whatever the rows are grouped by (the panel draws its columns per agent and lists the
// worktrees), and the whole report, however long (all time with its hourly timeline passes the 256 KiB tail of an ordinary command).
// The result of runCommandEnv: code 127 when the box has no swarmbox-usage.
export function usageReport({ since = '', by = 'worktree', days = '', worktree = '' } = {}) {
  return runCommandEnv(USAGE_BIN, ['--json', '--timeline', '--timeline-by', 'agent', '--by', by, ...(since ? ['--since', since] : []),
    ...(days ? ['--compare-days', days] : []), ...(worktree ? ['--worktree', worktree] : [])], process.env, 60000, null, null, null, USAGE_OUTPUT_MAX);
}
const MODEL_PARAMS = new Set(['context', 'n_cpu_moe', 'ubatch', 'kv', 'mtp']);
const STACK_REVIEW_FILES = ['.envrc', 'devenv.nix', 'devenv.yaml', 'devenv.local.nix'];
const STACK_REVIEW_MAX = 64 * 1024;

/** An operation's refusal (admin-ops.mjs) as the Studio's error body; anything else is thrown on. */
function sendOpError(res, e) {
  if (!(e instanceof OpError)) throw e;
  sendJson(res, e.status, { error: e.code, message: e.message, ...e.extra });
  return true;
}

export async function handleSystemRoutes(req, res, url, pathname, { hc, hub, runWt = runWorktreeCmd }) {
  // Health & state
  if (pathname === '/api/health' && req.method === 'GET') {
    const snap = hub.buildSnapshot();
    sendJson(res, 200, {
      ok: true,
      mux: 'herdr',
      herdr: Boolean(hc.proc),
      tabs: snap.terminals.length,
      bot_up: snap.sysop.up,
      theme: hub.getTheme(),
      home: HOME,
    });
    return true;
  }

  if (pathname === '/api/language' && req.method === 'GET') {
    sendJson(res, 200, { ...languageSnapshot(), bot: botsOf(hc).panel().bot.name }); // the page says the bot's name in its first words already
    return true;
  }
  // PATCH { ui?, agent?: 'auto' | 'en-US' | 'pt-BR', detected?: navigator.languages }: the page reports its browser's languages at
  // load, and Settings -> Box -> Language changes the two choices.
  if (pathname === '/api/language' && req.method === 'PATCH') {
    const body = await readBody(req, 16 * 1024);
    try {
      const patch = {};
      if (body && body.ui !== undefined) patch.ui = body.ui;
      if (body && body.agent !== undefined) patch.agent = body.agent;
      if (body && body.detected !== undefined) {
        patch.detected = Array.isArray(body.detected) ? body.detected.slice(0, 16).map(String) : String(body.detected);
      }
      sendJson(res, 200, { ok: true, ...languageSnapshot(writeLanguagePrefs(patch)) });
    } catch (err) {
      sendJson(res, 400, { error: 'bad_language', message: err.message });
    }
    return true;
  }

  // POST { event, engine?, error?, permission?, app?, health? }: one line of the page's Speak in voice-client.log (voice-events.mjs)
  if (pathname === '/api/voice/event' && req.method === 'POST') {
    const line = voiceEventLine(await readBody(req, 4 * 1024));
    if (!line) { sendJson(res, 400, { error: 'bad_event' }); return true; }
    voiceEventLog(SB_STATE_DIR)(req, line);
    sendJson(res, 200, { ok: true });
    return true;
  }

  if (pathname === '/api/theme' && req.method === 'GET') {
    const theme = hub.refreshTheme();
    sendJson(res, 200, { theme, themes: Object.keys(HERDR_THEMES) });
    return true;
  }
  if (pathname === '/api/theme' && req.method === 'POST') {
    const body = await readBody(req);
    const name = String(body.theme || '');
    if (!HERDR_THEMES[name]) { sendJson(res, 400, { error: 'unknown_theme' }); return true; }
    hub.setTheme(name);
    saveTheme(name);
    hub.broadcast(hub.buildSnapshot({ type: 'theme' }));
    sendJson(res, 200, { ok: true, theme: hub.getTheme() });
    return true;
  }

  if (pathname === '/api/open-url' && req.method === 'POST') {
    const remote = req.socket && req.socket.remoteAddress;
    if (!isLoopbackAddress(remote)) {
      sendJson(res, 403, { error: 'forbidden', message: 'loopback only' });
      return true;
    }
    const body = await readBody(req, 16 * 1024);
    // swarmbox-open <file>: an absolute path of a file of the box opens in the Studio's viewer
    if (body && typeof body.path === 'string') {
      const info = resolveAndStat(body.path, { homeDir: HOME });
      if (!body.path.startsWith('/') || !info.ok || info.kind !== 'file') {
        sendJson(res, 400, { error: 'invalid_path', message: 'an absolute path of an existing file is required' });
        return true;
      }
      let delivered = 0;
      for (const ws of hub.eventClients) {
        if (ws.readyState === 1) delivered += 1;
      }
      if (delivered > 0) hub.broadcast({ type: 'open_file', path: info.path, ts: Date.now() });
      sendJson(res, 200, { ok: true, delivered });
      return true;
    }
    const targetUrl = validateOpenUrl(body && body.url);
    if (!targetUrl) {
      sendJson(res, 400, { error: 'invalid_url', message: 'only http:// and https:// URLs are supported' });
      return true;
    }
    let delivered = 0;
    for (const ws of hub.eventClients) {
      if (ws.readyState === 1) delivered += 1;
    }
    if (delivered > 0) {
      hub.broadcast({ type: 'open_url', url: targetUrl, ts: Date.now() });
    }
    sendJson(res, 200, { ok: true, delivered });
    return true;
  }

  if (pathname === '/api/paste-image' && req.method === 'POST') {
    let buf;
    try {
      buf = await readBinaryBody(req, MAX_IMAGE_BYTES);
    } catch (err) {
      sendJson(res, err.status || 400, { error: 'upload_failed', message: err.message });
      return true;
    }
    if (!buf || buf.length === 0) {
      sendJson(res, 400, { error: 'empty_image', message: 'no image data received' });
      return true;
    }
    const saved = savePastedImage(buf);
    if (!saved) {
      sendJson(res, 415, { error: 'unsupported_image', message: 'supported formats: PNG, JPEG, WebP, GIF, BMP' });
      return true;
    }
    sendJson(res, 200, { ok: true, ...saved });
    return true;
  }

  // The agent registry for the page (docs/addons.md): /agents.js sets window.SWARMBOX_AGENTS before app.js runs, so the first
  // render already knows which tabs are agents; /api/agents refreshes it; /agents/<id>/icon.svg is an agent's icon as a file.
  if (pathname === '/agents.js' && req.method === 'GET') {
    const body = `window.SWARMBOX_AGENTS = ${JSON.stringify(browserRegistry()).replace(/</g, '\\u003c')};\n`;
    res.writeHead(200, { ...SECURITY_HEADERS, 'Content-Type': 'text/javascript; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(body);
    return true;
  }
  if (pathname === '/api/agents' && req.method === 'GET') {
    sendJson(res, 200, browserRegistry());
    return true;
  }
  {
    const m = /^\/agents\/([a-z0-9][a-z0-9_-]*)\/icon\.svg$/.exec(pathname);
    if (m && req.method === 'GET') {
      const icon = resolveAgent(m[1]) === m[1] ? agentIconPath(m[1]) : '';
      if (!icon) { sendJson(res, 404, { error: 'no_icon', message: 'no such agent or it has no icon' }); return true; }
      serveFile(res, icon, false);
      return true;
    }
  }

  if (pathname === '/api/config' && req.method === 'GET') {
    const theme = hub.refreshTheme();
    const cfg = readBoxConfigSnapshot(botsOf(hc));
    cfg.theme = theme;
    sendJson(res, 200, cfg);
    return true;
  }

  // The settings chosen in the box (box-settings.mjs): checked, kept, applied at once (the sysop and the Web Studio start again with them)
  if (pathname === '/api/box-settings' && req.method === 'POST') {
    const body = await readBody(req);
    try {
      const out = await applyBoxSettings(body, { hc, hub });
      sendJson(res, 200, out);
      if (out.restart_web) restartWebSoon();
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }

  // Settings > Stacks (docs/stacks-design.md): the state of `swarmbox-stack status --json` (doctor's state, the programs, the store,
  // the known projects), and the two actions that need no project: set up (install Nix and the stack programs) and gc (free the store
  // of what no project uses). The actions on one project are below (/api/stacks/review and /api/stacks/project).
  if (pathname === '/api/stacks' && req.method === 'GET') {
    try {
      sendJson(res, 200, await stackStatus(hc.listSnapshot(), runWt));
    } catch (_) {
      sendJson(res, 502, { error: 'stack_status_failed', message: 'swarmbox-stack status gave no JSON' });
    }
    return true;
  }
  // The actions on one project (a known one only: the path must be in the status list). Trusting runs the project's code when it
  // loads, so the page shows what it declares first (GET review: its environment files, as text) and asks before it runs.
  if ((pathname === '/api/stacks/review' && req.method === 'GET') || (pathname === '/api/stacks/project' && req.method === 'POST')) {
    const body = req.method === 'POST' ? await readBody(req) : {};
    const want = String((req.method === 'POST' ? body.path : url.searchParams.get('path')) || '');
    let proj;
    try {
      proj = await knownStackProject(hc.listSnapshot(), runWt, want);
      if (req.method === 'POST') sendJob(res, sendJson, startStackProjectJob(proj, String(body.action || '')));
    } catch (e) {
      return sendOpError(res, e);
    }
    if (req.method === 'POST') return true;
    const files = [];
    for (const name of STACK_REVIEW_FILES) {
      try {
        const st = fs.statSync(path.join(proj.path, name));
        if (!st.isFile()) continue;
        const fd = fs.openSync(path.join(proj.path, name), 'r');
        const buf = Buffer.alloc(Math.min(st.size, STACK_REVIEW_MAX));
        fs.readSync(fd, buf, 0, buf.length, 0);
        fs.closeSync(fd);
        files.push({ name, text: buf.toString('utf8'), truncated: st.size > STACK_REVIEW_MAX });
      } catch (_) {}
    }
    sendJson(res, 200, { project: proj, files });
    return true;
  }
  // An orphan folder of the worktree root (what a removed worktree left; `swarmbox-worktree scan` says which): deleted with its
  // pins. Only a folder the scan calls an orphan, which swarmbox-worktree checks again.
  if (pathname === '/api/stacks/orphan' && req.method === 'POST') {
    const body = await readBody(req);
    const want = String(body.path || '');
    if (!(await scanWorktrees(runWt)).orphans.includes(want)) {
      sendJson(res, 404, { error: 'not_an_orphan', message: `not an orphan folder: ${want}` });
      return true;
    }
    try {
      sendJson(res, 200, await runWt(['remove-orphan', want], 120000));
    } catch (e) {
      sendJson(res, 500, { error: e.code || 'remove_orphan_failed', message: e.message });
    }
    return true;
  }
  const stackMatch = pathname.match(/^\/api\/stacks\/(setup|gc)$/);
  if (stackMatch && req.method === 'POST') {
    sendJob(res, sendJson, startStackJob(stackMatch[1], [stackMatch[1]]));
    return true;
  }

  // Settings > Containers (docs/nested-podman.md, "Freeing space"): what the nested Podman holds (`swarmbox-podman status
  // --json`), and freeing it: a prune of one kind, or removing images, containers or volumes by name. Each is THE job of the containers;
  // swarmbox-podman never removes what runs or is in use.
  if (pathname === '/api/containers' && req.method === 'GET') {
    try {
      sendJson(res, 200, await containersStatus());
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  // how the API service runs (on-demand | always): saved and applied at once by swarmbox-podman api
  if (pathname === '/api/containers/api' && req.method === 'POST') {
    const body = await readBody(req);
    try {
      sendJson(res, 200, { api: await setContainersApi(String(body.mode || '')) });
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  if ((pathname === '/api/containers/prune' || pathname === '/api/containers/remove') && req.method === 'POST') {
    const body = await readBody(req);
    try {
      sendJob(res, sendJson, pathname.endsWith('/prune')
        ? startContainersPruneJob(String(body.what || ''))
        : startContainersRemoveJob(String(body.kind || ''), body.names));
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }

  // Settings > Storage: disk usage breakdown (`swarmbox-disk status --json`) and cleanup (`swarmbox-disk clean TARGET`) as THE job
  // of storage (jobs.mjs key `storage`).
  if (pathname === '/api/storage' && req.method === 'GET') {
    try {
      sendJson(res, 200, await storageStatus());
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  if (pathname === '/api/storage/clean' && req.method === 'POST') {
    const body = await readBody(req);
    try {
      sendJob(res, sendJson, startStorageCleanJob(String((body && body.target) || '')));
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }

  // Settings > Packages (docs/stacks.md): the nixpkgs packages of the whole box (`swarmbox-stack global`). The list and a search of the
  // package index are reads (the first search downloads the index: about 10 MB, a few seconds); installing, removing, updating and
  // downloading a newer index are THE job of the stacks, since they share the Nix store, with the target PACKAGES_TARGET.
  if (pathname === '/api/packages' && req.method === 'GET') {
    try {
      sendJson(res, 200, await packagesList());
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  // The usage page (/usage, the Studio's Usage panel): the report of swarmbox-usage with its hourly timeline, for a period (24h, 7d,
  // 30d, from a moment, or all time), compared with the same span `days` earlier, of one folder (`worktree`) or all, and a grouping
  // it knows, nothing else
  if (pathname === '/api/usage' && req.method === 'GET') {
    const since = String(url.searchParams.get('since') || '');
    const by = String(url.searchParams.get('by') || 'worktree');
    const days = String(url.searchParams.get('days') || '');
    const worktree = String(url.searchParams.get('worktree') || '');
    if ((since && !USAGE_SINCE.has(since) && !(USAGE_SINCE_AT_RE.test(since) && Number.isFinite(Date.parse(since)))) || !USAGE_BY.has(by)
        || (days && (!since || !/^[1-9]\d{0,2}$/.test(days))) || worktree.length > 4096 || /[\0\n]/.test(worktree) || worktree.startsWith('-')) {
      sendJson(res, 400, { error: 'bad_usage_query', message: 'since is 24h, 7d, 30d or a time with its offset; days 1-999 with a since; by is worktree, agent, model or session' });
      return true;
    }
    const r = await usageReport({ since, by, days, worktree });
    if (r.code === 127) { sendJson(res, 200, { available: false }); return true; }
    try {
      sendJson(res, 200, { available: true, ...JSON.parse(r.stdout) });
    } catch (_) {
      sendJson(res, 502, { error: 'usage_failed', message: r.cut ? 'swarmbox-usage gave a report too long to read'
        : (r.stderr || '').split('\n').filter(Boolean).slice(-3).join('\n') || 'swarmbox-usage gave no JSON' });
    }
    return true;
  }
  if (pathname === '/api/packages/search' && req.method === 'GET') {
    try {
      sendJson(res, 200, await packagesSearch(url.searchParams.get('q')));
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  const pkgMatch = pathname.match(/^\/api\/packages\/(add|remove|update|refresh)$/);
  if (pkgMatch && req.method === 'POST') {
    const body = await readBody(req);
    const names = Array.isArray(body.packages) ? body.packages.map(String) : [];
    try {
      sendJob(res, sendJson, startPackagesJob(pkgMatch[1], names));
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }

  // The install of an addon, from its own page of Settings (Agents, Models, Sysop, Voice; the others under System): install, update and
  // remove (the install only, never its settings). Update of a floating addon installs it again (`install --force`: the newest
  // release); of a pinned one, offered only when the image names another version than the workspace holds (the box start does it by
  // itself, `swarmbox-addon sync`, so this is the retry), it is `install` without --force, which is that update: its data kept, the
  // old version deleted. One that updates itself is not offered.
  // A job of the addon (jobs.mjs): what is refused is refused at once, the rest answers 202 and the page follows the job.
  const addonMatch = pathname.match(/^\/api\/addons\/([a-z0-9][a-z0-9_-]{0,40})\/(install|update|remove)$/);
  if (addonMatch && req.method === 'POST') {
    const [, addonName, action] = addonMatch;
    try {
      sendJob(res, sendJson, startAddonJob(addonName, action, { hc, hub }));
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }

  // Settings > Local models (docs/local-models.md): the status of the addon (its settings, the GPU, the engines, the catalogue with what
  // is downloaded, the service), and downloading or deleting one model of the catalogue as THE job of the models (one at a time). The
  // model the settings use now cannot be deleted here. Its settings are host keys (models.*): the page stages them like the others.
  if (pathname === '/api/models' && req.method === 'GET') {
    try {
      sendJson(res, 200, await modelsStatusView());
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  // A .gguf of Hugging Face added to the catalogue of the box (swarmbox-models add: pinned to the commit, checked, then downloaded)
  if (pathname === '/api/models/add' && req.method === 'POST') {
    const body = await readBody(req);
    try {
      sendJob(res, sendJson, await startModelAddJob(body.ref, body.name));
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  // Update an inference engine (llamacpp or basalt) independently of the box image (SHA-256 verified GitHub release) or reset/remove it
  if (pathname === '/api/models/engine/update' && req.method === 'POST') {
    const body = await readBody(req);
    try {
      sendJob(res, sendJson, await startEngineUpdateJob(body.backend, body.version));
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  if (pathname === '/api/models/engine/reset' && req.method === 'POST') {
    const body = await readBody(req);
    try {
      sendJson(res, 200, await engineReset(body.backend));
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  if (pathname === '/api/models/unload' && req.method === 'POST') {
    try {
      sendJson(res, 200, await modelsUnload());
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  // A search of Hugging Face's GGUF repositories, ranked, and the models of one of them with how each fits this box (admin-ops.mjs)
  if ((pathname === '/api/models/search' || pathname === '/api/models/files') && req.method === 'GET') {
    const search = pathname.endsWith('/search');
    try {
      sendJson(res, 200, await modelsSearch(search ? 'search' : 'files', url.searchParams.get(search ? 'q' : 'repo')));
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  // The models.* settings chosen in the box (swarmbox-models use): over the host keys, applied now, no reset (admin-ops.mjs)
  if (pathname === '/api/models/settings' && req.method === 'POST') {
    const body = await readBody(req);
    try {
      sendJson(res, 200, await modelsUse(body));
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }
  // The GPU memory every plan leaves free (swarmbox-models params --headroom): kept in the box, so no reset
  if (pathname === '/api/models/headroom' && req.method === 'POST') {
    const body = await readBody(req);
    const v = body.headroom_mb === null || body.headroom_mb === 'auto' ? 'auto' : String(body.headroom_mb);
    if (!/^(auto|\d{1,5})$/.test(v)) { sendJson(res, 400, { error: 'bad_model_params', message: `the headroom is auto or a number of MB: ${v}` }); return true; }
    const bin = await modelsBin();
    if (!bin) { sendJson(res, 409, { error: 'models_not_installed', message: 'the local-models addon is not installed' }); return true; }
    const r = await runCommand(bin, ['params', '--headroom', v], null, 20000);
    if (!r.ok) { sendJson(res, 400, { error: 'bad_model_params', message: `not accepted: ${modelsLastLine(r)}` }); return true; }
    sendJson(res, 200, JSON.parse(r.stdout));
    return true;
  }
  // The parameters of one model (context, n_cpu_moe, ubatch, kv, mtp; auto when unset), or all back to auto (reset): kept in the box,
  // the next load uses them. Answers the parameters and the plan they give.
  const paramsMatch = pathname.match(/^\/api\/models\/([a-z0-9][a-z0-9._-]{0,40})\/params$/);
  if (paramsMatch && req.method === 'POST') {
    const name = paramsMatch[1];
    const body = await readBody(req);
    const args = ['params', name];
    if (body.reset === true) args.push('--reset');
    const given = body.params && typeof body.params === 'object' ? body.params : {};
    for (const [k, v] of Object.entries(given)) {
      const value = v === null ? 'auto' : String(v);
      if (!MODEL_PARAMS.has(k) || !/^[a-z0-9_]{1,10}$/.test(value)) {
        sendJson(res, 400, { error: 'bad_model_params', message: `not a parameter: ${k}` });
        return true;
      }
      args.push('--set', `${k}=${value}`);
    }
    const bin = await modelsBin();
    if (!bin) { sendJson(res, 409, { error: 'models_not_installed', message: 'the local-models addon is not installed' }); return true; }
    const r = await runCommand(bin, args, null, 20000);
    if (!r.ok) {
      const msg = modelsLastLine(r);
      sendJson(res, /unknown model/.test(msg) ? 404 : 400, { error: /unknown model/.test(msg) ? 'unknown_model' : 'bad_model_params', message: msg });
      return true;
    }
    sendJson(res, 200, JSON.parse(r.stdout));
    return true;
  }
  const modelMatch = pathname.match(/^\/api\/models\/([a-z0-9][a-z0-9._-]{0,40})\/(fetch|remove|tune)$/);
  // Tune says each step as `@tune {json}` (the job's detail, the page's table) and stops cleanly on Cancel (SIGTERM)
  if (modelMatch && req.method === 'POST') {
    const [, name, action] = modelMatch;
    try {
      sendJob(res, sendJson, await startModelJob(name, action));
    } catch (e) {
      return sendOpError(res, e);
    }
    return true;
  }

  // The jobs of Settings (jobs.mjs): one, or all this process knows (a page opened again picks up what still runs)
  if (pathname === '/api/jobs' && req.method === 'GET') {
    sendJson(res, 200, { jobs: listJobs() });
    return true;
  }
  const jobMatch = pathname.match(/^\/api\/jobs\/([0-9a-f-]{36})$/);
  if (jobMatch && req.method === 'GET') {
    const job = getJob(jobMatch[1]);
    if (!job) sendJson(res, 404, { error: 'job_lost', message: 'no such job (the Web Studio restarted?)' });
    else sendJson(res, 200, job);
    return true;
  }
  // Cancel a job that can be stopped (a tuning): its command gets SIGTERM and ends as failed with job_cancelled
  const cancelMatch = pathname.match(/^\/api\/jobs\/([0-9a-f-]{36})\/cancel$/);
  if (cancelMatch && req.method === 'POST') {
    const job = cancelJob(cancelMatch[1]);
    if (!job) sendJson(res, 409, { error: 'job_not_cancellable', message: 'that job is not running, or cannot be cancelled' });
    else sendJson(res, 200, job);
    return true;
  }

  // Lightweight mobile touch/scroll/zoom gesture diagnostic log (bounded to 250 lines in SB_RUN_DIR)
  const touchLogPath = path.join(SB_RUN_DIR, 'touch-debug.jsonl');
  if (pathname === '/api/debug/touch' && req.method === 'GET') {
    let lines = [];
    try {
      lines = fs.readFileSync(touchLogPath, 'utf8').split('\n').filter(Boolean).slice(-250).map((l) => {
        try { return JSON.parse(l); } catch (_) { return { raw: l }; }
      });
    } catch (_) {}
    sendJson(res, 200, { path: touchLogPath, count: lines.length, events: lines });
    return true;
  }
  if (pathname === '/api/debug/touch' && req.method === 'POST') {
    const body = await readBody(req, 16 * 1024);
    try {
      fs.mkdirSync(SB_RUN_DIR, { recursive: true, mode: 0o700 });
      const rec = { ts: new Date().toISOString(), ...(body && typeof body === 'object' ? body : {}) };
      let existing = [];
      try { existing = fs.readFileSync(touchLogPath, 'utf8').split('\n').filter(Boolean); } catch (_) {}
      existing.push(JSON.stringify(rec));
      if (existing.length > 250) existing = existing.slice(-250);
      writeFileAtomic(touchLogPath, existing.join('\n') + '\n');
    } catch (_) {}
    sendJson(res, 200, { ok: true });
    return true;
  }

  // Unified per-agent authentication (swarmbox-agent-auth): status for all declared agents, plus start/code/cancel/apikey/disconnect.
  if (pathname === '/api/agents/auth' && req.method === 'GET') {
    const r = await runCommand(agentAuthBin(), ['status']);
    if (!r.ok) {
      sendJson(res, 503, { error: 'agent_auth_unavailable', message: (r.stderr || r.stdout || 'unavailable').trim().slice(0, 300) });
      return true;
    }
    let data = null;
    try { data = JSON.parse(r.stdout || '{}'); } catch (_) { data = null; }
    if (!data || !Array.isArray(data.agents)) {
      sendJson(res, 500, { error: 'agent_auth_bad_output', message: 'invalid status' });
      return true;
    }
    // an agent of WITH that box start is still installing (or could not install) says so: the sheet shows it, not an empty grid
    const pending = installStates();
    for (const a of data.agents) if (a && !a.installed && pending.has(a.id)) a.install = pending.get(a.id);
    sendJson(res, 200, data);
    return true;
  }

  if (pathname === '/api/agents/auth' && req.method === 'POST') {
    const body = await readBody(req, 8192).catch(() => ({}));
    const agent = body && typeof body.agent === 'string' ? body.agent.trim().toLowerCase() : '';
    const action = body && typeof body.action === 'string' ? body.action.trim() : '';
    if (!/^[a-z0-9][a-z0-9_-]*$/.test(agent)) {
      sendJson(res, 400, { error: 'bad_agent', message: 'invalid agent id' });
      return true;
    }
    const bin = agentAuthBin();
    let r;
    if (action === 'start') {
      r = await runCommand(bin, ['start', agent]);
    } else if (action === 'cancel') {
      r = await runCommand(bin, ['cancel', agent]);
    } else if (action === 'disconnect') {
      r = await runCommand(bin, ['disconnect', agent]);
    } else if (action === 'code') {
      const code = body && typeof body.code === 'string' ? body.code.trim() : '';
      if (!code || code.length > 512 || /[\u0000-\u001f\u007f]/.test(code)) {
        sendJson(res, 400, { error: 'bad_code', message: 'that is not a code' });
        return true;
      }
      r = await runCommand(bin, ['code', agent], code + '\n');
    } else if (action === 'apikey') {
      const key = body && typeof body.key === 'string' ? body.key.trim() : '';
      const envVar = body && typeof body.env === 'string' ? body.env.trim() : '';
      if (!key || key.length > 4096 || /[\u0000-\u001f\u007f]/.test(key)) {
        sendJson(res, 400, { error: 'bad_key', message: 'invalid api key' });
        return true;
      }
      if (envVar && !/^[A-Z_][A-Z0-9_]{0,63}$/.test(envVar)) {
        sendJson(res, 400, { error: 'bad_env', message: 'invalid env var' });
        return true;
      }
      const args = envVar ? ['apikey', agent, envVar] : ['apikey', agent];
      r = await runCommand(bin, args, key + '\n');
    } else if (action === 'custom_endpoint') {
      const urlVal = body && typeof body.url === 'string' ? body.url.trim() : '';
      const modelVal = body && typeof body.model === 'string' ? body.model.trim() : '';
      const keyVal = body && typeof body.key === 'string' ? body.key.trim() : '';
      if (!urlVal || !/^https?:\/\/[^\s\u0000-\u001f\u007f]+$/.test(urlVal)) {
        sendJson(res, 400, { error: 'invalid_url', message: 'invalid server url' });
        return true;
      }
      if (!modelVal || modelVal.length > 256 || /[\u0000-\u001f\u007f]/.test(modelVal)) {
        sendJson(res, 400, { error: 'bad_model_name', message: 'invalid model name' });
        return true;
      }
      if (keyVal.length > 4096 || /[\u0000-\u001f\u007f]/.test(keyVal)) {
        sendJson(res, 400, { error: 'bad_key', message: 'invalid api key' });
        return true;
      }
      r = await runCommand(bin, ['custom', agent, urlVal, modelVal], keyVal + '\n');
    } else {
      sendJson(res, 400, { error: 'bad_action', message: 'action is start, code, cancel, apikey or disconnect' });
      return true;
    }
    const st = await runCommand(bin, ['status']);
    let data = { agents: [], any_connected: false };
    try { const parsed = JSON.parse(st.stdout || '{}'); if (parsed && Array.isArray(parsed.agents)) data = parsed; } catch (_) {}
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) {
      if (action === 'code') sendJson(res, 409, { error: 'connect_not_waiting', message: 'not waiting for a code', ...data });
      else if (action === 'cancel' || action === 'disconnect') sendJson(res, 200, { ok: true, ...data });
      else sendJson(res, 409, { error: 'connect_failed', message: (r.stderr || r.stdout || '').trim().slice(0, 300), ...data });
      return true;
    }
    sendJson(res, 200, { ok: true, ...data });
    return true;
  }

  // -------------------------------------------------------------------------
  // Local File Preview API (read-only, rooted at HOME and /tmp)
  // -------------------------------------------------------------------------
  if (pathname === '/api/files/stat' && req.method === 'GET') {
    const p = url.searchParams.get('path') || '';
    const cwd = url.searchParams.get('cwd') || '';
    const fallbackDir = url.searchParams.get('fallbackDir') || '';
    const info = resolveAndStat(p, { cwd, fallbackDir, homeDir: HOME });
    if (!info.ok) { sendJson(res, info.status || 404, { ok: false, error: info.error, message: info.message }); return true; }
    sendJson(res, 200, info);
    return true;
  }

  if (pathname === '/api/files/list' && req.method === 'GET') {
    const p = url.searchParams.get('path') || '';
    const cwd = url.searchParams.get('cwd') || '';
    const fallbackDir = url.searchParams.get('fallbackDir') || '';
    const info = resolveAndStat(p, { cwd, fallbackDir, homeDir: HOME });
    if (!info.ok) { sendJson(res, info.status || 404, { ok: false, error: info.error, message: info.message }); return true; }
    if (info.kind !== 'dir') {
      sendJson(res, 400, { ok: false, error: 'not_a_directory', message: 'target is not a directory' });
      return true;
    }
    const listing = listDirectory(info.path, HOME);
    sendJson(res, 200, { ...info, ...listing });
    return true;
  }

  if (pathname === '/api/files/read' && req.method === 'GET') {
    const p = url.searchParams.get('path') || '';
    const cwd = url.searchParams.get('cwd') || '';
    const fallbackDir = url.searchParams.get('fallbackDir') || '';
    const info = resolveAndStat(p, { cwd, fallbackDir, homeDir: HOME });
    if (!info.ok) { sendJson(res, info.status || 404, { ok: false, error: info.error, message: info.message }); return true; }
    if (info.kind !== 'file') {
      sendJson(res, 400, { ok: false, ...notAFile(info) });
      return true;
    }
    let read;
    try {
      read = readTextFile(info.path);
    } catch (err) {
      const e = fileErrorBody(err);
      sendJson(res, e.status, { ok: false, error: e.error, message: e.message });
      return true;
    }
    sendJson(res, 200, { ...info, content: read.content, truncated: read.truncated, binary: read.binary });
    return true;
  }

  if (pathname.startsWith('/api/files/raw/') && (req.method === 'GET' || req.method === 'HEAD')) {
    const decoded = decodeRawPath(pathname.slice('/api/files/raw/'.length));
    const info = resolveAndStat(decoded, { homeDir: HOME });
    if (!info.ok) {
      res.writeHead(info.status || 404, { ...SECURITY_HEADERS, 'Content-Type': 'text/plain; charset=utf-8' });
      res.end(info.message || 'Not found');
      return true;
    }
    if (info.kind !== 'file') {
      sendJson(res, 400, notAFile(info));
      return true;
    }
    const forceDownload = url.searchParams.get('download') === '1';
    const headers = {
      ...sandboxHeadersForRaw(info.category, info.name, forceDownload),
      'Content-Type': info.mime || 'application/octet-stream',
      'Accept-Ranges': 'bytes',
    };
    const total = info.size;
    const range = req.headers.range;
    if (range && /^bytes=\d*-\d*$/.test(range) && total > 0) {
      const [startStr, endStr] = range.slice(6).split('-');
      const start = startStr ? parseInt(startStr, 10) : Math.max(0, total - parseInt(endStr, 10));
      const end = endStr ? Math.min(total - 1, parseInt(endStr, 10)) : total - 1;
      if (Number.isNaN(start) || Number.isNaN(end) || start > end || start >= total) {
        res.writeHead(416, { ...headers, 'Content-Range': `bytes */${total}` });
        res.end();
        return true;
      }
      const partial = {
        ...headers,
        'Content-Range': `bytes ${start}-${end}/${total}`,
        'Content-Length': String(end - start + 1),
      };
      if (req.method === 'HEAD') { res.writeHead(206, partial); res.end(); return true; }
      streamFile(res, info.path, 206, partial, { start, end });
      return true;
    }
    if (req.method === 'HEAD') { res.writeHead(200, { ...headers, 'Content-Length': String(total) }); res.end(); return true; }
    streamFile(res, info.path, 200, { ...headers, 'Content-Length': String(total) });
    return true;
  }

  return false;
}

// What a refused read says: a folder is one, anything else that is not a file (a FIFO, a socket, a device) is never opened.
function notAFile(info) {
  return { error: 'not_a_file', message: info.kind === 'dir' ? 'target is a directory' : 'target is not a regular file' };
}

// A file that could not be read after its stat (deleted since, no permission): the status and code by its errno, never its path.
export function fileErrorBody(err) {
  const errno = err && err.code;
  if (errno === 'ENOENT' || errno === 'ENOTDIR') return { status: 404, error: 'not_found', message: 'file or directory not found' };
  if (errno === 'EACCES' || errno === 'EPERM') return { status: 403, error: 'forbidden', message: 'the file cannot be read: permission denied' };
  return { status: 500, error: 'internal', message: 'the file could not be read' };
}

// Send a file once it is open: a failure to open it is an {error, message} reply; a failure while sending ends the response.
export function streamFile(res, filePath, status, headers, range = undefined) {
  const stream = fs.createReadStream(filePath, range);
  stream.on('error', (err) => {
    if (res.headersSent) { res.destroy(); return; }
    const e = fileErrorBody(err);
    sendJson(res, e.status, { error: e.error, message: e.message });
  });
  stream.once('open', () => {
    res.writeHead(status, headers);
    stream.pipe(res);
  });
  res.on('close', () => stream.destroy());
}
