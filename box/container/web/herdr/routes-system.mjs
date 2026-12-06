// HTTP routes for health, theme, open-url, image paste, agent registry, config/addons,
// touch debug, Sysop controls/context, and read-only local file preview (/api/files/*).

import fs from 'node:fs';
import path from 'node:path';
import { agentIconPath, browserRegistry, resolveAgent } from './agents.mjs';
import {
  ADDON_BIN,
  HERDR_THEMES,
  HOME,
  SB_RUN_DIR,
  SYSOP_BIN,
  contextRepoTop,
  readBoxConfigSnapshot,
  readContextText,
  readSysopSnapshot,
  runCommand,
  runCommandEnv,
  saveTheme,
  startNewConversation,
  writeActiveTab,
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

import { cancelJob, getJob, listJobs, sendJob, startJob } from './jobs.mjs';
import { languageSnapshot, resolveAgentLocale, writeLanguagePrefs } from './agent-language.mjs';
import { writeFileAtomic } from './state-file.mjs';
import { detectTerminalAgent, terminalCwd } from './hc-client.mjs';
import { readPins, runWorktreeCmd } from './pins-store.mjs';
import { discoverProjects, stackParts } from './repo-discovery.mjs';

const SYSOP_SOURCE_RE = /^[a-z][a-z0-9_-]{0,31}$/;
const BCP47_LANG_RE = /^[A-Za-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$/;

// boxLocale: the box's language for agents (agent-language.mjs), which wins over the browser's `lang` of the button.
export function formatSysopGoalPayload(body, boxLocale = null) {
  const goal = String((body && body.goal) || '').trim();
  const rawSource = typeof (body && body.source) === 'string' ? body.source.trim() : '';
  const source = SYSOP_SOURCE_RE.test(rawSource) ? rawSource : 'web';
  if (!goal) return { goal: '', source, text: '' };
  if (source === 'ui') {
    const label = typeof body.label === 'string'
      ? body.label.replace(/[\r\n]+/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 200).trim()
      : '';
    if (label) {
      const rawLang = boxLocale || (typeof body.lang === 'string' ? body.lang.trim() : '');
      const lang = BCP47_LANG_RE.test(rawLang) ? rawLang : '';
      const header = lang ? `[ui-action lang=${lang}: ${label}]` : `[ui-action: ${label}]`;
      return { goal, source, text: `${header}\n${goal}` };
    }
  }
  return { goal, source, text: goal };
}

const STACK_BIN = process.env.SWARMBOX_TEST_STACK_BIN || 'swarmbox-stack';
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

// The run of `swarmbox-usage --json --timeline` behind /api/usage and the mobile API's /usage (mobile-reads.mjs), its arguments
// already checked: the timeline per agent whatever the rows are grouped by (the panel draws its columns per agent and lists the
// worktrees), and the whole report, however long (all time with its hourly timeline passes the 256 KiB tail of an ordinary command).
// The result of runCommandEnv: code 127 when the box has no swarmbox-usage.
export function usageReport({ since = '', by = 'worktree', days = '', worktree = '' } = {}) {
  return runCommandEnv(USAGE_BIN, ['--json', '--timeline', '--timeline-by', 'agent', '--by', by, ...(since ? ['--since', since] : []),
    ...(days ? ['--compare-days', days] : []), ...(worktree ? ['--worktree', worktree] : [])], process.env, 60000, null, null, null, USAGE_OUTPUT_MAX);
}
// An install may download gigabytes (local-models: an engine and a model of several GB): it runs as a job, with this much time
const ADDON_INSTALL_MS = 90 * 60000;
const STACK_ACTION_MS = 60 * 60000;
// One stack action at a time, of the box or of any project: they share the Nix store, and a first build is a heavy job
const STACK_JOB = 'stacks';

// Settings > Local models: the program of the local-models addon, by where swarmbox-addon says it is installed (never the shim on
// PATH, which would install the addon on first use); null when it is not installed. SWARMBOX_TEST_MODELS_BIN replaces it in tests.
async function modelsBin() {
  if (process.env.SWARMBOX_TEST_MODELS_BIN !== undefined) return process.env.SWARMBOX_TEST_MODELS_BIN || null;
  const r = await runCommand(ADDON_BIN, ['where', 'local-models', 'swarmbox-models'], null, 10000);
  const p = r.ok ? r.stdout.trim() : '';
  return p && path.isAbsolute(p) ? p : null;
}

const MODEL_PARAMS = new Set(['context', 'n_cpu_moe', 'ubatch', 'kv', 'mtp']);

function lastLine(r) {
  return (r.stderr || r.stdout || '').split('\n').filter(Boolean).slice(-1).join('').replace(/^swarmbox-models: /, '');
}

async function modelsStatus(bin) {
  const r = await runCommand(bin, ['status', '--json'], null, 20000);
  if (!r.ok) throw new Error((r.stderr || '').trim() || 'swarmbox-models status failed');
  return JSON.parse(r.stdout);
}

// stackJob(res, action, args, target): `swarmbox-stack ARGS` as the job of the stacks, on the project `target` ('' for the box); its
// message is the last lines it wrote
function stackJob(res, action, args, target = '') {
  sendJob(res, sendJson, startJob(STACK_JOB, action, async (progress) => {
    const r = await runCommand(STACK_BIN, args, null, STACK_ACTION_MS, progress);
    const tail = (r.stderr || r.stdout || '').split('\n').filter(Boolean).slice(-3).join('\n');
    if (!r.ok) return { ok: false, error: `stack_${action}_failed`, message: tail || `swarmbox-stack ${action} failed` };
    return { ok: true, message: tail || `swarmbox-stack ${action}: done` };
  }, target));
}
// the target of a job of Settings > Packages (not a project's path, which always starts with /)
const PACKAGES_TARGET = '@packages';
// a nixpkgs attribute, as swarmbox-stack's PKG_RE: google-cloud-sdk, python3Packages.requests
const PKG_NAME_RE = /^[A-Za-z_][A-Za-z0-9_+-]*(\.[A-Za-z_][A-Za-z0-9_+-]*)*$/;
const SEARCH_WORD_RE = /^[A-Za-z0-9._+-]{1,60}$/;
const lastLines = (r) => (r.stderr || r.stdout || '').split('\n').filter(Boolean).slice(-3).join('\n').replace(/^swarmbox-stack: /gm, '');
const STACK_REVIEW_FILES = ['.envrc', 'devenv.nix', 'devenv.yaml', 'devenv.local.nix'];
const STACK_REVIEW_MAX = 64 * 1024;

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
async function scanWorktrees(runWt) {
  try {
    const r = await runWt(['scan']);
    if (r && Array.isArray(r.worktrees) && Array.isArray(r.orphans)) return r;
  } catch (_) {}
  return { worktrees: [], orphans: [] };
}

const underDir = (p, dir) => p === dir || p.startsWith(`${dir}/`);

async function stackStatus(terminals, runWt) {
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

/** A goal for the sysop, as the Studio sends it (also the mobile API's): `terminal` first becomes the active tab. */
export function runSysopGoal(text, source, terminal = '', clientId = '') {
  if (terminal) writeActiveTab(terminal);
  const args = ['goal', '--source', source];
  if (clientId) args.push('--client-id', clientId);
  args.push('--', '-');
  return runCommand(SYSOP_BIN, args, text + '\n');
}

/** Why swarmbox-sysop refused a goal, in one line a person can read: a traceback's last line, otherwise the first line it printed,
 * without the program's prefix, cut short, and with anything shaped like a secret masked. Never its whole stderr. */
export function sysopFailureReason(r) {
  const lines = String(r.stderr || r.stdout || '').split('\n').map((l) => l.trim()).filter(Boolean);
  let line = (lines.some((l) => l.startsWith('Traceback ')) ? lines[lines.length - 1] : lines[0]) || `swarmbox-sysop exited ${r.code}`;
  line = line.replace(/^swarmbox-sysop:\s*/, '').replace(/^error:\s*/i, '')
    .replace(/\b(sk-[\w-]{8,}|gh[pousr]_\w{8,}|xox[a-z]-[\w-]{8,}|AKIA[0-9A-Z]{12,})/g, '***')
    .replace(/\b(bearer\s+)\S+/gi, '$1***')
    .replace(/\b([\w-]*(?:token|secret|password|passwd|api[_-]?key)[\w-]*\s*[=:]\s*)\S+/gi, '$1***');
  return line.length > 200 ? `${line.slice(0, 199)}…` : line;
}

/** The answer to the sysop's question `qid` (q<N>; another id answers the open question), as the Studio sends it. */
export function runSysopAnswer(answer, qid) {
  const args = ['answer'];
  if (/^q\d{1,6}$/.test(qid)) args.push('--id', qid);
  args.push('--', answer);
  return runCommand(SYSOP_BIN, args);
}

export async function handleSystemRoutes(req, res, url, pathname, { hc, hub, mobile, runWt = runWorktreeCmd }) {
  // Health & state
  if (pathname === '/api/health' && req.method === 'GET') {
    const snap = hub.buildSnapshot();
    sendJson(res, 200, {
      ok: true,
      mux: 'herdr',
      herdr: Boolean(hc.proc),
      tabs: snap.terminals.length,
      sysop_up: snap.sysop.up,
      theme: hub.getTheme(),
      home: HOME,
    });
    return true;
  }

  if (pathname === '/api/language' && req.method === 'GET') {
    sendJson(res, 200, languageSnapshot());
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

  // The agent registry for the page (docs/agents-design.md): /agents.js sets window.SWARMBOX_AGENTS before app.js runs, so the first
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
    const cfg = readBoxConfigSnapshot(hc.listSnapshot());
    cfg.theme = theme;
    sendJson(res, 200, cfg);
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
    let status;
    try { status = await stackStatus(hc.listSnapshot(), runWt); } catch (_) { status = { projects: [] }; }
    const proj = (status.projects || []).find((p) => p.path === want);
    if (!proj) { sendJson(res, 404, { error: 'unknown_project', message: `not a known project: ${want}` }); return true; }
    if (proj.orphan && req.method === 'POST') {
      sendJson(res, 409, { error: 'orphan_project', message: `${proj.orphan} is no worktree any more: remove the folder instead` });
      return true;
    }
    if (req.method === 'GET') {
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
    const action = String(body.action || '');
    if (!['trust', 'untrust', 'build', 'upgrade'].includes(action)) {
      sendJson(res, 400, { error: 'bad_action', message: `unknown action: ${action}` });
      return true;
    }
    stackJob(res, action, [action, proj.path], proj.path);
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
    stackJob(res, stackMatch[1], [stackMatch[1]]);
    return true;
  }

  // Settings > Packages (docs/stacks.md): the nixpkgs packages of the whole box (`swarmbox-stack global`). The list and a search of the
  // package index are reads (the first search downloads the index: about 10 MB, a few seconds); installing, removing, updating and
  // downloading a newer index are THE job of the stacks, since they share the Nix store, with the target PACKAGES_TARGET.
  if (pathname === '/api/packages' && req.method === 'GET') {
    const r = await runCommand(STACK_BIN, ['global', 'list', '--json'], null, 30000);
    if (r.code === 127) { sendJson(res, 200, { available: false }); return true; }
    try {
      sendJson(res, 200, { available: true, ...JSON.parse(r.stdout) });
    } catch (_) {
      sendJson(res, 502, { error: 'packages_list_failed', message: lastLines(r) || 'swarmbox-stack global list gave no JSON' });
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
    const words = String(url.searchParams.get('q') || '').split(/\s+/).map((w) => w.replace(/^-+/, '')).filter(Boolean);
    if (!words.length || words.length > 8 || words.some((w) => !SEARCH_WORD_RE.test(w))) {
      sendJson(res, 400, { error: 'bad_search', message: 'search with letters, digits and . _ + -' });
      return true;
    }
    const r = await runCommand(STACK_BIN, ['global', 'search', '--json', '--limit', '12', ...words], null, 180000);
    try {
      sendJson(res, 200, JSON.parse(r.stdout));
    } catch (_) {
      sendJson(res, 502, { error: 'packages_search_failed', message: lastLines(r) || 'swarmbox-stack global search failed' });
    }
    return true;
  }
  const pkgMatch = pathname.match(/^\/api\/packages\/(add|remove|update|refresh)$/);
  if (pkgMatch && req.method === 'POST') {
    const action = pkgMatch[1];
    const body = await readBody(req);
    const names = Array.isArray(body.packages) ? body.packages.map(String) : [];
    if (names.length > 20 || names.some((n) => !PKG_NAME_RE.test(n)) || ((action === 'add' || action === 'remove') && !names.length)
      || (action === 'refresh' && names.length)) {
      sendJson(res, 400, { error: 'bad_packages', message: 'give nixpkgs package names, such as google-cloud-sdk' });
      return true;
    }
    stackJob(res, action, ['global', action, ...names], PACKAGES_TARGET);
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
    const curCfg = readBoxConfigSnapshot(hc.listSnapshot());
    const addon = curCfg.addons.find((a) => a.name === addonName);
    if (!addon) {
      sendJson(res, 404, { error: 'unknown_addon', message: `addon "${addonName}" not found` });
      return true;
    }
    if ((action === 'update' && !addon.canUpdate) || (action === 'remove' && !addon.canRemove)) {
      sendJson(res, 409, { error: `addon_${action}_refused`, message: `${addonName} cannot be ${action === 'update' ? 'updated' : 'removed'} here` });
      return true;
    }
    const update = addon.updatePolicy === 'image' ? ['install', addonName] : ['install', addonName, '--force'];
    const args = { install: ['install', addonName], update, remove: ['remove', addonName] }[action];
    sendJob(res, sendJson, startJob(`addon:${addonName}`, action, async (progress) => {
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
    }));
    return true;
  }

  // Settings > Local models (docs/local-models.md): the status of the addon (its settings, the GPU, the engines, the catalogue with what
  // is downloaded, the service), and downloading or deleting one model of the catalogue as THE job of the models (one at a time). The
  // model the settings use now cannot be deleted here. Its settings are host keys (models.*): the page stages them like the others.
  if (pathname === '/api/models' && req.method === 'GET') {
    const bin = await modelsBin();
    if (!bin) { sendJson(res, 200, { available: false }); return true; }
    try {
      sendJson(res, 200, { available: true, ...(await modelsStatus(bin)) });
    } catch (e) {
      sendJson(res, 502, { error: 'models_status_failed', message: e.message });
    }
    return true;
  }
  // A .gguf of Hugging Face added to the catalogue of the box (swarmbox-models add: pinned to the commit, checked, then downloaded)
  if (pathname === '/api/models/add' && req.method === 'POST') {
    const body = await readBody(req);
    const ref = typeof body.ref === 'string' ? body.ref.trim() : '';
    const name = typeof body.name === 'string' ? body.name.trim() : '';
    if (!ref || ref.length > 600 || /\s/.test(ref)) { sendJson(res, 400, { error: 'bad_model_ref', message: 'give the address of one .gguf file of Hugging Face' }); return true; }
    if (name && !/^[a-z0-9][a-z0-9._-]{0,40}$/.test(name)) { sendJson(res, 400, { error: 'bad_model_name', message: `not a name: ${name}` }); return true; }
    const bin = await modelsBin();
    if (!bin) { sendJson(res, 409, { error: 'models_not_installed', message: 'the local-models addon is not installed' }); return true; }
    const args = ['add', ...(name ? ['--name', name] : []), '--', ref];   // `--`: a reference is never taken for an option
    sendJob(res, sendJson, startJob('models', 'add', async (progress) => {
      const r = await runCommand(bin, args, null, ADDON_INSTALL_MS, progress);
      const lines = (r.stderr || r.stdout || '').split('\n').filter(Boolean);
      if (r.ok) return { ok: true, message: lines.slice(-1).join('') };
      return { ok: false, error: 'model_add_failed', message: `the model could not be added: ${lines.slice(-1).join('') || 'swarmbox-models add failed'}` };
    }, name || ''));
    return true;
  }
  // Update an inference engine (llamacpp or basalt) independently of the box image (SHA-256 verified GitHub release) or reset/remove it
  if (pathname === '/api/models/engine/update' && req.method === 'POST') {
    const body = await readBody(req);
    const backend = typeof body.backend === 'string' && body.backend.trim() ? body.backend.trim() : 'llamacpp';
    const version = typeof body.version === 'string' ? body.version.trim() : '';
    if (!['llamacpp', 'basalt'].includes(backend)) {
      sendJson(res, 400, { error: 'bad_engine_backend', message: `not a backend: ${backend}` });
      return true;
    }
    if (version && !/^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$/.test(version)) {
      sendJson(res, 400, { error: 'bad_engine_version', message: `not a release tag: ${version}` });
      return true;
    }
    const bin = await modelsBin();
    if (!bin) { sendJson(res, 409, { error: 'models_not_installed', message: 'the local-models addon is not installed' }); return true; }
    const args = ['engine', 'update', '--backend', backend, '--progress-json', ...(version ? ['--version', version] : [])];
    sendJob(res, sendJson, startJob('models', 'engine_update', async (progress, signal) => {
      const r = await runCommand(bin, args, null, ADDON_INSTALL_MS, progress, signal);
      const lines = (r.stderr || r.stdout || '').split('\n').filter((l) => l && !/^[\w.-]+: @[a-z]+ \{/.test(l));
      if (r.ok) return { ok: true, message: lines.slice(-1).join('') };
      return { ok: false, error: 'engine_update_failed', message: `the engine could not be updated: ${lines.slice(-1).join('') || 'swarmbox-models engine update failed'}` };
    }, backend, { cancellable: true }));
    return true;
  }
  if (pathname === '/api/models/engine/reset' && req.method === 'POST') {
    const body = await readBody(req);
    const backend = typeof body.backend === 'string' && body.backend.trim() ? body.backend.trim() : 'llamacpp';
    if (!['llamacpp', 'basalt'].includes(backend)) {
      sendJson(res, 400, { error: 'bad_engine_backend', message: `not a backend: ${backend}` });
      return true;
    }
    const bin = await modelsBin();
    if (!bin) { sendJson(res, 409, { error: 'models_not_installed', message: 'the local-models addon is not installed' }); return true; }
    const r = await runCommand(bin, ['engine', 'reset', '--backend', backend], null, 30000);
    if (!r.ok) { sendJson(res, 500, { error: 'engine_reset_failed', message: `the engine could not be reset: ${lastLine(r) || 'swarmbox-models engine reset failed'}` }); return true; }
    sendJson(res, 200, { available: true, ...(await modelsStatus(bin)) });
    return true;
  }
  if (pathname === '/api/models/unload' && req.method === 'POST') {
    const bin = await modelsBin();
    if (!bin) { sendJson(res, 409, { error: 'models_not_installed', message: 'the local-models addon is not installed' }); return true; }
    const r = await runCommand(bin, ['stop'], null, 15000);
    if (!r.ok) { sendJson(res, 500, { error: 'model_unload_failed', message: `the model could not be unloaded: ${lastLine(r) || 'swarmbox-models stop failed'}` }); return true; }
    sendJson(res, 200, { available: true, ...(await modelsStatus(bin)) });
    return true;
  }
  // A search of Hugging Face's GGUF repositories, ranked (swarmbox-models search --json), and the models of one of them with how each
  // fits this box (swarmbox-models files --json): read only, no job; a query or a repository is never taken for an option (`--`)
  if ((pathname === '/api/models/search' || pathname === '/api/models/files') && req.method === 'GET') {
    const search = pathname.endsWith('/search');
    const arg = String(url.searchParams.get(search ? 'q' : 'repo') || '').trim();
    if (search ? !arg || arg.length > 100 : !/^[A-Za-z0-9][A-Za-z0-9._-]{0,95}\/[A-Za-z0-9][A-Za-z0-9._-]{0,95}$/.test(arg)) {
      sendJson(res, 400, { error: 'bad_model_search', message: search ? 'Give what to search for' : 'Give a repository as OWNER/NAME' });
      return true;
    }
    const bin = await modelsBin();
    if (!bin) { sendJson(res, 409, { error: 'models_not_installed', message: 'the local-models addon is not installed' }); return true; }
    const r = await runCommand(bin, [search ? 'search' : 'files', '--json', '--', arg], null, 45000);
    if (!r.ok) { sendJson(res, 502, { error: 'model_search_failed', message: lastLine(r) || 'Hugging Face cannot be reached' }); return true; }
    try { sendJson(res, 200, JSON.parse(r.stdout)); } catch { sendJson(res, 502, { error: 'model_search_failed', message: 'swarmbox-models gave no answer' }); }
    return true;
  }
  // The models.* settings chosen in the box (swarmbox-models use): over the host keys, applied now (the model in memory is unloaded,
  // the endpoint file written again), then the addons are prepared again so that OpenCode's config names the new model. No reset.
  if (pathname === '/api/models/settings' && req.method === 'POST') {
    const body = await readBody(req);
    const args = ['use'];
    for (const key of ['model', 'device', 'context', 'idle']) {
      if (body[key] === undefined) continue;
      const v = body[key] === null ? 'host' : String(body[key]);
      if (!/^[a-z0-9][a-z0-9._-]{0,40}$/.test(v)) { sendJson(res, 400, { error: 'bad_model_params', message: `not a value of models.${key}: ${v}` }); return true; }
      args.push(`--${key}`, v);
    }
    if (args.length === 1) { sendJson(res, 400, { error: 'bad_model_params', message: 'nothing to change' }); return true; }
    const bin = await modelsBin();
    if (!bin) { sendJson(res, 409, { error: 'models_not_installed', message: 'the local-models addon is not installed' }); return true; }
    const r = await runCommand(bin, args, null, 30000);
    if (!r.ok) { sendJson(res, 400, { error: 'bad_model_params', message: `not accepted: ${lastLine(r)}` }); return true; }
    await runCommand(ADDON_BIN, ['prepare'], null, 60000);
    sendJson(res, 200, { available: true, ...(await modelsStatus(bin)) });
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
    if (!r.ok) { sendJson(res, 400, { error: 'bad_model_params', message: `not accepted: ${lastLine(r)}` }); return true; }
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
      const msg = lastLine(r);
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
    const bin = await modelsBin();
    if (!bin) { sendJson(res, 409, { error: 'models_not_installed', message: 'the local-models addon is not installed' }); return true; }
    let st;
    try { st = await modelsStatus(bin); } catch (e) { sendJson(res, 502, { error: 'models_status_failed', message: e.message }); return true; }
    if (!(st.models || []).some((m) => m.name === name)) {
      sendJson(res, 404, { error: 'unknown_model', message: `not a model of the catalogue: ${name}` });
      return true;
    }
    if (action === 'remove' && st.model === name) {
      sendJson(res, 409, { error: 'model_in_use', message: `${name} is the model of the settings` });
      return true;
    }
    const args = action === 'tune' ? ['tune', name, '--progress-json'] : [action, name];
    sendJob(res, sendJson, startJob('models', action, async (progress, signal) => {
      const r = await runCommand(bin, args, null, action === 'remove' ? 60000 : ADDON_INSTALL_MS, progress, signal);
      const lines = (r.stderr || r.stdout || '').split('\n').filter((l) => l && !/^[\w.-]+: @[a-z]+ \{/.test(l));
      if (r.ok) return { ok: true, message: lines.slice(-1).join('') };
      return { ok: false, error: `model_${action}_failed`, message: lines.slice(-(action === 'tune' ? 1 : 3)).join('\n') || `swarmbox-models ${action} failed` };
    }, name, { cancellable: action === 'tune' }));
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

  // Real swarmbox-sysop controls
  if (pathname === '/api/sysop/goal' && req.method === 'POST') {
    const body = await readBody(req);
    const { goal, source, text } = formatSysopGoalPayload(body, resolveAgentLocale());
    if (!goal) { sendJson(res, 400, { error: 'empty_goal', message: 'goal cannot be empty' }); return true; }
    const r = await runSysopGoal(text, source, body.terminal ? String(body.terminal) : '');
    if (!r.ok) {
      if (r.code === 127) sendJson(res, 503, { error: 'sysop_not_installed', message: 'the Sysop is not installed' });
      else sendJson(res, 502, { error: 'sysop_goal_failed', message: `the Sysop could not take the goal: ${sysopFailureReason(r)}` });
      return true;
    }
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    sendJson(res, 200, { ok: true, goal_id: r.stdout, sysop: readSysopSnapshot(hc.listSnapshot()) });
    return true;
  }

  if (pathname === '/api/sysop/approve' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const rawId = body && typeof body.id === 'string' ? body.id.trim() : '';
    const approvalId = /^[A-Za-z0-9._:-]{1,128}$/.test(rawId) ? rawId : '';
    const pendingId = approvalId || hub.buildSnapshot()?.sysop?.pending?.id || '';
    const args = ['approve'];
    if (approvalId) args.push('--id', approvalId);
    args.push('--by', 'web');
    const r = await runCommand(SYSOP_BIN, args);
    if (r.ok && pendingId) {
      mobile?.attention?.revokeNotification('approval', pendingId, { state: 'allowed', decided_by: 'web' });
    }
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) {
      const msg = r.stderr || r.stdout || 'nothing waiting';
      const expired = r.code === 8 || /\bapproval_expired\b/.test(msg);
      sendJson(res, 409, { error: expired ? 'approval_expired' : 'approve_failed', message: msg });
      return true;
    }
    sendJson(res, 200, { ok: true, message: r.stdout || 'allowed' });
    return true;
  }

  if (pathname === '/api/sysop/veto' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const rawId = body && typeof body.id === 'string' ? body.id.trim() : '';
    const approvalId = /^[A-Za-z0-9._:-]{1,128}$/.test(rawId) ? rawId : '';
    const pendingId = approvalId || hub.buildSnapshot()?.sysop?.pending?.id || '';
    const args = ['veto'];
    if (approvalId) args.push('--id', approvalId);
    args.push('--by', 'web');
    const r = await runCommand(SYSOP_BIN, args);
    if (r.ok && pendingId) {
      mobile?.attention?.revokeNotification('approval', pendingId, { state: 'cancelled', decided_by: 'web' });
    }
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) {
      const msg = r.stderr || r.stdout || 'nothing waiting';
      const expired = r.code === 8 || /\bapproval_expired\b/.test(msg);
      sendJson(res, 409, { error: expired ? 'approval_expired' : 'veto_failed', message: msg });
      return true;
    }
    sendJson(res, 200, { ok: true, message: r.stdout || 'cancelled' });
    return true;
  }

  // Repository context (sysop.autocontext): the text a session started with, or the current digest of a repository
  if (pathname === '/api/sysop/context' && req.method === 'GET') {
    const got = readContextText({ tab: url.searchParams.get('tab') || '', key: url.searchParams.get('key') || '' });
    if (!got) { sendJson(res, 404, { error: 'no_context', message: 'no repository context for that' }); return true; }
    sendJson(res, 200, { ok: true, ...got });
    return true;
  }

  // How far the digest is from a folder's commit (the New agent box says whether the session waits for a new one); writes nothing
  if (pathname === '/api/sysop/context/check' && req.method === 'GET') {
    const cwd = url.searchParams.get('cwd') || '';
    if (!cwd.startsWith('/') || !fs.existsSync(cwd)) { sendJson(res, 400, { error: 'bad_arg', message: 'an absolute folder is required' }); return true; }
    const r = await runCommand(SYSOP_BIN, ['context', '--check', cwd], null, 8000);
    let info = null;
    try { info = r.ok ? JSON.parse(r.stdout) : null; } catch (_) { info = null; }
    if (!info || typeof info !== 'object') { sendJson(res, 200, { ok: false }); return true; }
    sendJson(res, 200, {
      ok: true,
      need: typeof info.need === 'string' ? info.need : null,
      wait: info.wait === true,
      changes: Number.isFinite(info.changes) ? info.changes : null,
      at: Number.isFinite(info.at) ? info.at * 1000 : 0,
    });
    return true;
  }

  // Rewrite: the sysop writes the digest of the repository again now (the panel shows the call)
  if (pathname === '/api/sysop/context/rewrite' && req.method === 'POST') {
    const body = await readBody(req);
    const top = contextRepoTop(String(body.key || ''));
    if (!top) { sendJson(res, 404, { error: 'no_repo', message: 'no repository with that digest' }); return true; }
    // the tab that asked rides in the environment: an older sysop ignores it instead of refusing an unknown option
    const tab = String(body.tab || '');
    const env = { ...process.env, SWARMBOX_SYSOP_CONTEXT_TAB: /^[A-Za-z0-9_.:@-]{1,64}$/.test(tab) ? tab : '' };
    runCommandEnv(SYSOP_BIN, ['context', '--force', top], env, 180000).then(() => hub.broadcast(hub.buildSnapshot({ type: 'sysop' })));
    sendJson(res, 202, { ok: true });
    return true;
  }

  // The answer to the question the running goal asks (its brain's `ask`): swarmbox-sysop answer writes it where the goal waits for it
  if (pathname === '/api/sysop/answer' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const answer = String((body && body.answer) || '').trim().slice(0, 1000);
    const qid = String((body && body.id) || '');
    if (!answer) { sendJson(res, 400, { error: 'empty_answer', message: 'the answer is empty' }); return true; }
    const r = await runSysopAnswer(answer, qid);
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) { sendJson(res, 409, { error: 'answer_failed', message: r.stderr || r.stdout || 'no question is waiting' }); return true; }
    sendJson(res, 200, { ok: true });
    return true;
  }

  // Pause, resume or cancel a schedule or a trigger of the sysop
  if (pathname === '/api/sysop/automation' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const id = String((body && body.id) || '');
    const action = String((body && body.action) || '');
    if (!/^a\d{1,6}$/.test(id) || !['pause', 'resume', 'cancel'].includes(action)) {
      sendJson(res, 400, { error: 'bad_arg', message: 'id a<N> and action pause, resume or cancel are required' });
      return true;
    }
    const r = await runCommand(SYSOP_BIN, ['automation', action, id]);
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) { sendJson(res, 409, { error: 'automation_failed', message: r.stderr || r.stdout || 'it could not be changed' }); return true; }
    sendJson(res, 200, { ok: true, message: r.stdout });
    return true;
  }

  // Remove a note the sysop keeps (swarmbox-sysop notes rm NAME)
  if (pathname === '/api/sysop/note' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const name = String((body && body.name) || '');
    if (!/^[a-z0-9][a-z0-9_-]{0,39}$/.test(name) || (body && body.action) !== 'delete') {
      sendJson(res, 400, { error: 'bad_arg', message: 'a note name and action delete are required' });
      return true;
    }
    const r = await runCommand(SYSOP_BIN, ['notes', 'rm', name]);
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) { sendJson(res, 409, { error: 'note_failed', message: r.stderr || r.stdout || 'no such note' }); return true; }
    sendJson(res, 200, { ok: true });
    return true;
  }

  if (pathname === '/api/sysop/new' && req.method === 'POST') {
    startNewConversation();
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    sendJson(res, 200, { ok: true });
    return true;
  }

  if (pathname === '/api/sysop/stop' && req.method === 'POST') {
    const body = await readBody(req).catch(() => ({}));
    const rawId = body && body.goal_id ? String(body.goal_id).trim() : '';
    const goalId = /^[A-Za-z0-9._-]{1,64}$/.test(rawId) ? rawId : '';
    const r = await runCommand(SYSOP_BIN, goalId ? ['stop', goalId] : ['stop']);
    hub.broadcast(hub.buildSnapshot({ type: 'sysop' }));
    if (!r.ok) { sendJson(res, 409, { error: 'stop_failed', message: r.stderr || r.stdout || 'nothing to stop' }); return true; }
    sendJson(res, 200, { ok: true, message: r.stdout || 'stopped' });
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
