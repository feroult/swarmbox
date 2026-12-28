// agents.mjs: the agent registry of SwarmBox for Node (the gateway server.mjs, hc-client.mjs, the cockpit). The twin of
// container/scripts/swarmbox_agents.py: the same reading of the same files, checked against the same vectors
// (tests/support/fixtures/agents/cases.json). An addon is a coding agent if and only if it has agent/agent.conf
// (docs/addons.md, "Agent addons"); this module is the only place in Node that knows which programs are agents.
//
// The format of agent.conf, the two addon levels and what "installed" means are described in swarmbox_agents.py.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));

export const SCHEMA = 1;
export const PSEUDO_AGENTS = new Set(['shell', 'yolo']);
// The names of a plain shell process (the foreground of a tab that runs no program): one list for every reader.
export const SHELL_NAMES = new Set(['bash', 'sh', 'zsh', 'dash', 'fish', 'ash', 'ksh', 'nu', 'nushell', 'busybox', 'login',
  '-bash', '-sh', '-zsh', '-dash', '-fish', '-ksh']);

const ID_RE = /^[a-z0-9][a-z0-9_-]*$/;
const KEY_RE = /^[A-Z][A-Z0-9_]*$/;
const BAD_VALUE_RE = /["$\\`]/;

export const TERM_DEFAULTS = Object.freeze({
  resize_quiet_ms: 900, resize_cap_ms: 3500, resize_client_fallback_ms: 4200,
  hydrate_gap_ms: 60, hydrate_min_bytes: 256, hydrate_flush_ms: 460, hydrate_cap_ms: 1400,
  late_redraw_ms: 2500, settle_ms: 650,
  copy_prompt_glyphs: '❯', copy_gutter_glyphs: '│┃║▕▎▏', image_paste: 'path',
});
const TERM_INT_KEYS = ['resize_quiet_ms', 'resize_cap_ms', 'resize_client_fallback_ms', 'hydrate_gap_ms', 'hydrate_min_bytes',
  'hydrate_flush_ms', 'hydrate_cap_ms', 'late_redraw_ms', 'settle_ms'];
const HOOKS = { screen: 'screen.py', history: 'history.py', usage: 'usage.py', brain: 'brain.py', shell: 'shell.sh', mcp: 'mcp.sh', statusline: 'statusline.sh', chat: 'chat.mjs',
  terminal: 'terminal.mjs', icon: 'icon.svg', settings: 'settings.json', trust: 'trust.sh', power: 'power.py' };

// parseConf(text) -> { values, problems }: the KEY=value pairs of an agent.conf text (same rules as parse_conf in Python).
export function parseConf(text) {
  const values = {};
  const problems = [];
  String(text || '').split('\n').forEach((raw, i) => {
    const line = raw.trim();
    if (!line || line.startsWith('#')) return;
    const eq = line.indexOf('=');
    const k = eq > 0 ? line.slice(0, eq) : '';
    if (!k || !KEY_RE.test(k)) { problems.push(`line ${i + 1} is not KEY=value`); return; }
    let v = line.slice(eq + 1);
    if (v.length >= 2 && v[0] === '"' && v[v.length - 1] === '"') v = v.slice(1, -1);
    if (BAD_VALUE_RE.test(v)) { problems.push(`line ${i + 1} (${k}): a value has no quotes inside, no $, no backslash and no backtick`); return; }
    values[k] = v.trim();
  });
  return { values, problems };
}

function xdg(v, fallback) {
  const base = typeof v === 'string' && v.startsWith('/') ? v : fallback;
  return path.join(base.replace(/\/+$/, '') || '/', 'swarmbox');
}

function homeOf(env) {
  return env.HOME || os.homedir() || '/home/agent';
}

export function imageAddonsDir(env = process.env) {
  if (env.SWARMBOX_TEST_IMAGE_ADDONS) return env.SWARMBOX_TEST_IMAGE_ADDONS;
  if (env.SWARMBOX_IMAGE_ADDONS_DIR) return env.SWARMBOX_IMAGE_ADDONS_DIR;
  const repo = path.resolve(HERE, '..', '..', 'addons');
  try { if (fs.statSync(repo).isDirectory()) return repo; } catch (_) {}
  return '/usr/local/lib/swarmbox/addons';
}

export function userAddonsDir(env = process.env) {
  if (env.SWARMBOX_TEST_USER_ADDONS) return env.SWARMBOX_TEST_USER_ADDONS;
  return path.join(xdg(env.XDG_CONFIG_HOME, path.join(homeOf(env), '.config')), 'addons');
}

function readText(p) {
  try { return fs.readFileSync(p, 'utf8'); } catch (_) { return null; }
}

function addonConf(dir) {
  const txt = readText(path.join(dir, 'addon.conf'));
  if (txt === null) return null;
  const out = {};
  for (const raw of txt.split('\n')) {
    const ln = raw.trim();
    if (!ln || ln.startsWith('#')) continue;
    const eq = ln.indexOf('=');
    if (eq <= 0) continue;
    let v = ln.slice(eq + 1).trim();
    if (v.length >= 2 && v[0] === v[v.length - 1] && (v[0] === '"' || v[0] === "'")) v = v.slice(1, -1);
    out[ln.slice(0, eq).trim()] = v;
  }
  return out.NAME ? out : null;
}

function isFile(p) {
  try { return fs.statSync(p).isFile(); } catch (_) { return false; }
}

function installed(addon, conf, cmd, env) {
  const home = homeOf(env);
  const data = xdg(env.XDG_DATA_HOME, path.join(home, '.local', 'share'));
  const imageState = env.SWARMBOX_TEST_IMAGE_STATE || '/opt/swarmbox/addons';
  const self = conf.UPDATE === 'self';
  for (const root of [path.join(data, 'addons'), imageState]) {
    if (isFile(path.join(root, addon, self ? 'self' : 'current', '.swarmbox-env'))) return true;
  }
  if (self) {
    const p = path.join(home, '.local', 'bin', cmd);
    try { fs.accessSync(p, fs.constants.X_OK); return isFile(p); } catch (_) { return false; }
  }
  return false;
}

const words = (v) => (v ? String(v).split(/\s+/).filter(Boolean) : []);
// SECRET_FILES: paths under the home; PATH:KEY,KEY names the top-level keys of a JSON file that hold the login (swarmbox_agents.py)
function secretFiles(v) {
  const files = [];
  const file_keys = {};
  for (const w of words(v)) {
    const i = w.indexOf(':');
    const path = i < 0 ? w : w.slice(0, i);
    files.push(path);
    if (i >= 0) file_keys[path] = w.slice(i + 1).split(',').filter(Boolean);
  }
  return { files, file_keys };
}
const int = (v, d) => (/^[0-9]+$/.test(String(v || '')) ? parseInt(v, 10) : d);

function agentFrom(dir, level, conf, values, env) {
  const adir = path.join(dir, 'agent');
  const id = values.ID || '';
  const cmd = values.CMD || id;
  const aliases = [];
  for (let w of [conf.NAME, cmd, ...words(values.ALIASES)]) {
    w = String(w).toLowerCase();
    if (w !== id && !aliases.includes(w)) aliases.push(w);
  }
  const term = { ...TERM_DEFAULTS };
  for (const k of TERM_INT_KEYS) {
    const v = values[`TERM_${k.toUpperCase()}`];
    if (v) term[k] = int(v, term[k]);
  }
  for (const k of ['copy_prompt_glyphs', 'copy_gutter_glyphs', 'image_paste']) {
    const v = values[`TERM_${k.toUpperCase()}`];
    if (v) term[k] = v;
  }
  const hooks = {};
  for (const [h, f] of Object.entries(HOOKS)) hooks[h] = isFile(path.join(adir, f));
  hooks.shell = hooks.shell || isFile(path.join(dir, 'shell.sh'));
  return {
    id,
    cmd,
    label: values.LABEL || id,
    aliases,
    color: values.COLOR || '',
    addon: conf.NAME,
    level,
    dir: adir,
    installed: installed(conf.NAME, conf, cmd, env),
    yolo_args: words(values.YOLO_ARGS),
    yolo_env: words(values.YOLO_ENV),
    mcp_args: words(values.MCP_ARGS),
    context_args: words(values.CONTEXT_ARGS),
    passthrough: words(values.PASSTHROUGH),
    print_flags: words(values.PRINT_FLAGS),
    resume: { args: words(values.RESUME_ARGS), fast_fail_s: int(values.RESUME_FAST_FAIL_S, 4), scope: values.RESUME_SCOPE || 'cwd' },
    status: values.STATUS || 'osc7501',
    idle_msg: values.IDLE_MSG || '',
    reserved_prefixes: 'RESERVED_PREFIXES' in values ? words(values.RESERVED_PREFIXES) : ['/', '!'],
    answer: { allow: words(values.ANSWER_ALLOW), deny: words(values.ANSWER_DENY) },
    history: { kind: values.HISTORY || '', file: values.HISTORY_FILE || '', file_env: values.HISTORY_FILE_ENV || '', fields: words(values.HISTORY_FIELDS) },
    reply: { format: values.REPLY || '', dir: values.REPLY_DIR || '', dir_env: values.REPLY_DIR_ENV || '' },
    namer: values.NAMER || '',
    brain: values.BRAIN || '',
    brain_opts: { format: values.BRAIN_FORMAT || 'text', resume: values.BRAIN_RESUME || '', stop: values.BRAIN_STOP || 'TERM',
      home_env: values.BRAIN_HOME_ENV || '', login_failure: values.BRAIN_LOGIN_FAILURE || '' },
    brain_connect: { cmd: values.BRAIN_CONNECT || '', token: values.BRAIN_CONNECT_TOKEN || '', env: values.BRAIN_CONNECT_ENV || '' },
    auth_device_cmd: values.AUTH_DEVICE_CMD || '',
    auth_oauth_cmd: values.AUTH_OAUTH_CMD || '',
    auth_oauth_enter: int(values.AUTH_OAUTH_ENTER, 0),
    auth_custom_config: values.AUTH_CUSTOM_CONFIG || '',
    auth_order: int(values.AUTH_ORDER, 999),
    digest: values.DIGEST || '',
    login_hint: values.LOGIN_HINT || '',
    brain_models: words(values.BRAIN_MODELS),
    model: values.MODEL || '',
    namer_model: values.NAMER_MODEL || '',
    digest_model: values.DIGEST_MODEL || '',
    secrets: { env: words(values.SECRET_ENV), ...secretFiles(values.SECRET_FILES) },
    settings_file: values.SETTINGS_FILE || '',
    term,
    hooks,
  };
}

function stampOf(dirs) {
  const parts = [];
  for (const d of dirs) {
    let names = [];
    try { names = fs.readdirSync(d).sort(); } catch (_) { continue; }
    for (const n of names) {
      for (const rel of ['addon.conf', 'agent', path.join('agent', 'agent.conf'), 'shell.sh']) {
        try {
          const st = fs.statSync(path.join(d, n, rel));
          parts.push(`${d}|${n}|${rel}|${st.mtimeMs}|${st.size}`);
        } catch (_) {}
      }
    }
  }
  return parts.join('\n');
}

// The folders an install or a remove changes (the install records, ~/.local/bin of a self-updating agent): `installed` follows at once.
function installStampOf(env) {
  const home = homeOf(env);
  const data = path.join(xdg(env.XDG_DATA_HOME, path.join(home, '.local', 'share')), 'addons');
  const bin = path.join(home, '.local', 'bin');
  const parts = [];
  for (const root of [data, env.SWARMBOX_TEST_IMAGE_STATE || '/opt/swarmbox/addons', bin]) {
    let names = [];
    if (root !== bin) { try { names = fs.readdirSync(root).sort(); } catch (_) {} }
    for (const p of [root, ...names.map((n) => path.join(root, n))]) {
      try { parts.push(`${p}|${fs.statSync(p).mtimeMs}`); } catch (_) {}
    }
  }
  return parts.join('\n');
}

const CACHE = new Map();

// loadRegistry(env) -> { agents: [...] (sorted by id), byName: Map(name -> id) }. Cached while no manifest changes.
export function loadRegistry(env = process.env) {
  const levels = [['image', imageAddonsDir(env)], ['user', userAddonsDir(env)]];
  const key = [...levels.map((l) => l[1]), env.HOME || '', env.XDG_DATA_HOME || '', env.XDG_CONFIG_HOME || ''].join('\0');
  const stamp = stampOf(levels.map((l) => l[1])) + '\n' + installStampOf(env);
  const hit = CACHE.get(key);
  if (hit && hit.stamp === stamp && Date.now() - hit.at < 5000) return hit.reg;
  const found = new Map();
  for (const [level, root] of levels) {
    let names = [];
    try { names = fs.readdirSync(root).sort(); } catch (_) { continue; }
    for (const n of names) {
      const d = path.join(root, n);
      const conf = addonConf(d);
      if (!conf) continue;
      const txt = readText(path.join(d, 'agent', 'agent.conf'));
      if (txt === null) { found.delete(conf.NAME); continue; }
      const { values } = parseConf(txt);
      if (!ID_RE.test(values.ID || '') || PSEUDO_AGENTS.has(values.ID) || values.ID === 'sysop') continue;
      found.set(conf.NAME, agentFrom(d, level, conf, values, env));
    }
  }
  const agents = Array.from(found.values()).sort((a, b) => (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
  const byName = new Map();
  for (const a of agents) if (!byName.has(a.id)) byName.set(a.id, a.id);
  for (const a of agents) for (const al of a.aliases) if (!byName.has(al)) byName.set(al, a.id);
  const reg = { agents, byName };
  CACHE.set(key, { stamp, reg, at: Date.now() });
  return reg;
}

export function listAgents(env = process.env, { installedOnly = false } = {}) {
  return loadRegistry(env).agents.filter((a) => a.installed || !installedOnly);
}

export function getAgent(id, env = process.env) {
  return loadRegistry(env).agents.find((a) => a.id === id) || null;
}

// resolveAgent(name) -> the agent id of a name (an id, a command, an alias), or ''. A path is reduced to its last part and a login
// shell's leading '-' is dropped. Pseudo-agents (shell, yolo) give ''.
export function resolveAgent(name, env = process.env) {
  const n = path.basename(String(name || '').trim()).toLowerCase().replace(/^-+/, '');
  if (!n) return '';
  return loadRegistry(env).byName.get(n) || '';
}

export function isAgent(name, env = process.env) {
  return Boolean(resolveAgent(name, env));
}

// The box's own choice of default agent (Settings > This box in the app, m-v1 1.12): `default_agent` in
// $XDG_CONFIG_HOME/swarmbox/session-prefs.json, honoured while it names an installed agent; '' otherwise (then the host's AGENT decides).
export function sessionPrefsFile(env = process.env) {
  const xdg = env.XDG_CONFIG_HOME;
  const base = typeof xdg === 'string' && xdg.startsWith('/') ? xdg.replace(/\/+$/, '') : path.join(env.HOME || os.homedir(), '.config');
  return path.join(base, 'swarmbox', 'session-prefs.json');
}

export function boxDefaultAgent(env = process.env) {
  let doc = null;
  try {
    doc = JSON.parse(fs.readFileSync(sessionPrefsFile(env), 'utf8'));
  } catch (_) {
    return '';
  }
  const id = doc && typeof doc.default_agent === 'string' ? resolveAgent(doc.default_agent, env) : '';
  return id && listAgents(env, { installedOnly: true }).some((a) => a.id === id) ? id : '';
}

// The default agent of the box: the box's own choice (boxDefaultAgent), else AGENT if it names an agent, else the first WITH entry
// that is an agent, else the first installed agent.
export function defaultAgent(env = process.env) {
  const own = boxDefaultAgent(env);
  if (own) return own;
  const a = resolveAgent(env.SWARMBOX_AGENT, env);
  if (a) return a;
  for (const tok of String(env.SWARMBOX_WITH || '').replace(/,/g, ' ').split(/\s+/).filter(Boolean)) {
    const b = resolveAgent(tok, env);
    if (b) return b;
  }
  const inst = listAgents(env, { installedOnly: true });
  return inst.length ? inst[0].id : '';
}

function bareShell(argv, fg) {
  const list = Array.isArray(argv) ? argv : [];
  const f = path.basename(String(fg || '')).toLowerCase();
  return list.length <= 2 && (!f || SHELL_NAMES.has(f));
}

// detectAgent(term, { live }) -> the agent a terminal runs: OSC 7501 app, then the foreground process, then (not when live) the
// swarmbox.agent label, trusted only when the terminal was not a bare login shell. Never the tab name.
export function detectAgent(term, { live = false } = {}, env = process.env) {
  if (!term || typeof term !== 'object') return '';
  const st = term.status;
  if (st && typeof st === 'object') {
    const a = resolveAgent(st.app, env);
    if (a) return a;
  }
  const fg = term.foreground && typeof term.foreground === 'object' ? term.foreground.name : term.cmd;
  const b = resolveAgent(fg, env);
  if (b || live) return b;
  const lbl = term.labels && typeof term.labels === 'object' ? term.labels['swarmbox.agent'] : term.agent;
  if (typeof lbl === 'string' && resolveAgent(lbl, env)) {
    if (!bareShell(term.argv, fg)) return resolveAgent(lbl, env);
  }
  return '';
}

// effectiveStatus(status) -> the OSC 7501 status as the box reads it (effective_status in Python): a `working` whose `msg` is all of the
// IDLE_MSG of the agent that reported it (its `app`) is `idle`, its msg kept; the numbers in that msg, added up, are how many background
// tasks the turn left that the agent awaits (`background`). Claude Code says `working` with "1 shell still running" or "1 shell, 1 monitor
// still running" after such a turn: the agent waits for the user (docs/power.md, "What was measured"). Anything else is returned as it is.
const idleRes = new Map();
export function effectiveStatus(status, env = process.env) {
  if (!status || typeof status !== 'object' || status.state !== 'working' || !status.msg) return status;
  const reg = loadRegistry(env);
  const id = reg.byName.get(path.basename(String(status.app || '').trim()).toLowerCase());
  const a = id ? reg.agents.find((x) => x.id === id) : null;
  const pat = a ? a.idle_msg : '';
  if (!pat) return status;
  if (!idleRes.has(pat)) {
    let re = null;
    try { re = new RegExp(`^(?:${pat})$`, 'i'); } catch (_) {}
    idleRes.set(pat, re);
  }
  const re = idleRes.get(pat);
  const msg = String(status.msg).trim();
  if (!re || !re.test(msg)) return status;
  const out = { ...status, state: 'idle' };
  const n = (msg.match(/[0-9]+/g) || []).reduce((sum, x) => sum + Number(x), 0);
  if (n > 0) out.background = n;
  return out;
}

// ---- the stuck detector (docs/stuck-detector.md): the twin of stuck_threshold_ms, transcript_mtime_ms and stuck_of in Python, checked
// against the same vectors (tests/support/fixtures/stuck/cases.json). A working agent whose status and transcript have not moved for
// SWARMBOX_STUCK_MINUTES (default 10, 0 = off) is "possibly stuck": a state shown to the user, never an automatic action.
export const DEFAULT_STUCK_MINUTES = 10;
const TAB_ID_RE = /^[A-Za-z0-9_.:@-]{1,64}$/;

export function stuckThresholdMs(env = process.env, minutes = undefined) {
  const raw = minutes !== undefined && minutes !== null ? minutes : env.SWARMBOX_STUCK_MINUTES;
  const s = raw === undefined || raw === null ? '' : String(raw).trim();
  let v = s === '' ? DEFAULT_STUCK_MINUTES : Number(s);
  if (!Number.isFinite(v)) v = DEFAULT_STUCK_MINUTES;
  return v > 0 ? Math.trunc(v * 60000) : 0;
}

export function transcriptMtimeMs(tab, env = process.env) {
  if (!tab || !TAB_ID_RE.test(String(tab))) return null;
  const p = path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'tabs', `${tab}.session.json`);
  try {
    const d = JSON.parse(fs.readFileSync(p, 'utf8'));
    const tp = d && typeof d === 'object' ? d.transcript_path : null;
    if (typeof tp !== 'string' || !tp.startsWith('/')) return null;
    return Math.trunc(fs.statSync(tp).mtimeMs);
  } catch (_) {
    return null;
  }
}

// statusFingerprint(status) -> what moves an agent's status: its state, progress and message, as one string (status_fingerprint's twin)
export function statusFingerprint(status) {
  if (!status || typeof status !== 'object' || Array.isArray(status)) return '';
  const p = status.progress;
  const prog = typeof p === 'number' && Number.isFinite(p) ? String(Math.trunc(p)) : '';
  return [String(status.state || ''), prog, String(status.msg || '')].join('\x1f');
}

// nextSeen(prev, status, statusMs, nowMs) -> { fp, ms }: when the status fingerprint last changed. herdr-core's status_ms moves only with
// the state (a new progress or message leaves it), and it reports every OSC 7501 even when nothing changed: so the time is the moment a
// new fingerprint was first seen; the first one seen takes herdr-core's status_ms (when it reported it), else nowMs (next_seen's twin).
export function nextSeen(prev, status, statusMs, nowMs) {
  const fp = statusFingerprint(status);
  const ok = prev && typeof prev === 'object' && typeof prev.fp === 'string';
  if (ok && prev.fp === fp && Number.isInteger(prev.ms)) return prev;
  const sms = typeof statusMs === 'number' && Number.isFinite(statusMs) && statusMs > 0 ? Math.trunc(statusMs) : null;
  return { fp, ms: !ok && sms ? sms : Math.trunc(nowMs) };
}

function seenPath(tab, env) {
  return path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'tabs', `${tab}.status-seen.json`);
}

// statusSeen(tab, status, statusMs, nowMs, env, cache) -> when the status of the agent in `tab` last moved (ms), kept in
// <run>/tabs/<tab>.status-seen.json (written atomically, only when the fingerprint changes), the file swarmbox-tabs keeps too
// (status_seen's twin). `cache` (a Map) spares the read while the Studio runs; null for a bad tab id.
export function statusSeen(tab, status, statusMs, nowMs, env = process.env, cache = null) {
  if (!tab || !TAB_ID_RE.test(String(tab))) return null;
  const p = seenPath(tab, env);
  let prev = cache ? cache.get(tab) : undefined;
  if (prev === undefined) {
    try { prev = JSON.parse(fs.readFileSync(p, 'utf8')); } catch (_) { prev = null; }
  }
  const seen = nextSeen(prev, status, statusMs, nowMs);
  if (seen !== prev) {
    try {
      fs.mkdirSync(path.dirname(p), { recursive: true, mode: 0o700 });
      const tmp = `${p}.${process.pid}.tmp`;
      fs.writeFileSync(tmp, JSON.stringify(seen));
      fs.renameSync(tmp, p);
    } catch (_) {}
  }
  if (cache) cache.set(tab, seen);
  return seen.ms;
}

export function stuckOf(status, statusMs, activityMs, nowMs, thresholdMs, seenMs = null) {
  if (!thresholdMs || thresholdMs <= 0 || !status || typeof status !== 'object' || status.state !== 'working') return null;
  const times = [statusMs, activityMs, seenMs].filter((x) => typeof x === 'number' && Number.isFinite(x) && x > 0).map(Math.trunc);
  if (times.length === 0) return null;
  const last = Math.max(...times);
  const idle = Math.trunc(nowMs) - last;
  if (idle < thresholdMs) return null;
  return { since_ms: last, idle_s: Math.floor(idle / 1000) };
}

function shq(w) {
  return /^[A-Za-z0-9_./=:,+@%-]+$/.test(w) ? w : `'${String(w).replace(/'/g, "'\\''")}'`;
}

// launchScript(id, { resume }) -> the bash -lic script that starts agent `id` in a tab (same text as launch_script in Python).
export function launchScript(id, { resume = true, context = true } = {}, env = process.env) {
  const a = getAgent(id, env);
  if (!a) return 'exec /bin/bash -l';
  // SWARMBOX_CONTEXT=0: this session starts without the sysop's repository context (the launcher's _sb_agent_run reads it)
  const cmd = context ? shq(a.cmd) : `SWARMBOX_CONTEXT=0 ${shq(a.cmd)}`;
  const rargs = a.resume.args.map(shq).join(' ');
  if (resume && rargs) {
    return `_sb_t0=$(date +%s); SWARMBOX_WORKTREE_GUARD=0 ${cmd} ${rargs}; _sb_rc=$?; ` +
      `if [ "$_sb_rc" -ne 0 ] && [ $(( $(date +%s) - _sb_t0 )) -lt ${a.resume.fast_fail_s} ]; then ` +
      `printf '\\n[swarmbox] %s ended at once (exit %s): starting a new conversation\\n' ${shq(`${a.cmd} ${a.resume.args.join(' ')}`)} "$_sb_rc" >&2; ` +
      `SWARMBOX_WORKTREE_GUARD=0 ${cmd}; fi; exec /bin/bash -l`;
  }
  return `SWARMBOX_WORKTREE_GUARD=0 ${cmd}; exec /bin/bash -l`;
}

// buildAgentArgv(agent, resume) -> the argv of a terminal that runs `agent` (same rules as build_argv in Python). `context: false`
// starts the session without the repository context (the Web Studio's New agent box; Python has no such option).
export function buildAgentArgv(agent, resume = 'continue', env = process.env, { context = true } = {}) {
  const name = String(agent || 'shell').trim().toLowerCase();
  let id;
  if (name === 'yolo') {
    id = defaultAgent(env);
    if (!id) return ['/bin/bash', '-lic', 'SWARMBOX_WORKTREE_GUARD=0 yolo; exec /bin/bash -l'];
  } else {
    id = resolveAgent(name, env);
  }
  if (!id) return ['/bin/bash', '-l'];
  return ['/bin/bash', '-lic', launchScript(id, { resume: resume === 'continue', context }, env)];
}

// publicAgent(a): an agent as the browser sees it (no file system paths).
export function publicAgent(a) {
  const { dir, ...rest } = a;
  return rest;
}

export function registryJson(env = process.env) {
  return { schema: SCHEMA, default: defaultAgent(env), shell_names: [...SHELL_NAMES].sort(), agents: listAgents(env).map(publicAgent) };
}

// browserRegistry(env): what the page receives (window.SWARMBOX_AGENTS, /api/agents): the registry with each agent's icon inlined as
// icon_svg (its icon.svg, checked by swarmbox-addon validate: small, one <svg>, no script). An agent without one gets ''.
export function browserRegistry(env = process.env) {
  const reg = registryJson(env);
  for (const a of reg.agents) {
    const p = agentIconPath(a.id, env);
    let svg = '';
    if (p) {
      try {
        const txt = fs.readFileSync(p, 'utf8');
        if (txt.length <= 16384 && /^\s*<svg[\s>]/.test(txt) && !/<script|\son[a-z]+\s*=|javascript:/i.test(txt)) svg = txt.trim();
      } catch (_) {}
    }
    a.icon_svg = svg;
  }
  return reg;
}

// agentIconPath(id) -> the icon.svg of agent `id`, or '' when it has none.
export function agentIconPath(id, env = process.env) {
  const a = getAgent(id, env);
  return a && a.hooks.icon ? path.join(a.dir, 'icon.svg') : '';
}
