// Live SwarmBox configuration, addons, MCP, SSH pubkey & health snapshot.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { THEME_ORDER, readSavedTheme } from './themes.mjs';
import { readSysopSnapshot } from './sysop-store.mjs';
import { languageSnapshot } from './agent-language.mjs';
import { listInstalledAgents, readSessionPrefs, readWorktreePrefs } from './pins-store.mjs';
import { boxField, hostEnviron, readBoxSettings } from './box-settings.mjs';
import { readSysopFileSettings } from './sysop-store.mjs';

const HOME = process.env.HOME || os.homedir() || '/home/agent';

function resolveXdg(xdgVar, fallback, sub) {
  const base = typeof xdgVar === 'string' && xdgVar.startsWith('/') ? xdgVar.replace(/\/+$/, '') : fallback;
  return path.join(base, sub);
}

const SB_STATE_DIR = resolveXdg(process.env.XDG_STATE_HOME, path.join(HOME, '.local', 'state'), 'swarmbox');
const SB_DATA_DIR = resolveXdg(process.env.XDG_DATA_HOME, path.join(HOME, '.local', 'share'), 'swarmbox');
const SB_CONFIG_DIR = resolveXdg(process.env.XDG_CONFIG_HOME, path.join(HOME, '.config'), 'swarmbox');

function readTextSafe(filePath) {
  try {
    return fs.readFileSync(filePath, 'utf8').trim();
  } catch (_) {
    return '';
  }
}

// readBuildCommit(): the commit the image was built from (/usr/local/share/swarmbox/COMMIT, written from the SWARMBOX_COMMIT build
// argument), or, with no such file (the gateway run from a checkout), `git rev-parse HEAD` of the folder this module is in, read once;
// '' when neither says. A sha with `-dirty` after it is a build from a checkout with uncommitted changes.
const COMMIT_FILE = '/usr/local/share/swarmbox/COMMIT';
let checkoutCommit = null;
export function readBuildCommit(file = COMMIT_FILE, srcDir = path.dirname(new URL(import.meta.url).pathname)) {
  const baked = readTextSafe(file);
  if (baked) return baked;
  if (checkoutCommit === null) {
    try {
      checkoutCommit = execFileSync('git', ['-C', srcDir, 'rev-parse', 'HEAD'], {
        encoding: 'utf8', timeout: 2000, stdio: ['ignore', 'pipe', 'ignore'],
      }).trim();
    } catch (_) {
      checkoutCommit = '';
    }
  }
  return checkoutCommit;
}

function parseAddonConf(filePath) {
  const txt = readTextSafe(filePath);
  if (!txt) return null;
  const out = {};
  for (const raw of txt.split('\n')) {
    const ln = raw.trim();
    if (!ln || ln.startsWith('#')) continue;
    const eq = ln.indexOf('=');
    if (eq <= 0) continue;
    const k = ln.slice(0, eq).trim();
    let v = ln.slice(eq + 1).trim();
    if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) {
      v = v.slice(1, -1);
    }
    out[k] = v;
  }
  return out.NAME ? out : null;
}

// installedOf(dir, item): where the complete install of the addon in the state folder `dir` is, by the record swarmbox-addon writes
// last (its is_installed): `current/.swarmbox-env` for a managed addon, `self/.swarmbox-env` for one that updates itself (UPDATE=self,
// no `current` link). Answers { version: the link's target (a pinned version, or `latest`) or VERSION, cmd: the path of its first
// command (real_command_at) }, or null.
function installedOf(dir, item, home) {
  const base = path.join(dir, item.name);
  const first = item.commands[0];
  if (item.update === 'self') {
    if (!fs.existsSync(path.join(base, 'self', '.swarmbox-env'))) return null;
    const h = dir === home.baked ? path.join(base, 'home') : home.user;
    return { version: item.manifestVersion || 'latest', cmd: first ? path.join(h, '.local', 'bin', first) : '' };
  }
  if (!fs.existsSync(path.join(base, 'current', '.swarmbox-env'))) return null;
  let version = '';
  try { version = path.basename(fs.readlinkSync(path.join(base, 'current'))); } catch (_) {}
  return { version, cmd: first ? path.join(base, 'current', 'bin', first) : '' };
}

// reportedVersion(cmd): the version a floating install's program reports (`CMD --version`: the first thing on its standard output
// that looks like a version, `2.1.332 (Claude Code)` -> 2.1.332), or ''. It runs with a scratch HOME (a program may create its folders
// on a first run) and a timeout, and is kept until the program's file changes: an update of itself replaces it (a new link target, a
// new file), so the version shown follows it without asking again on every read.
const reportedCache = new Map();
function reportedVersion(cmd) {
  let st;
  let real;
  try { real = fs.realpathSync(cmd); st = fs.statSync(real); } catch (_) { return ''; }
  if (!st.isFile()) return '';
  const key = `${real}:${st.mtimeMs}:${st.size}`;
  if (reportedCache.get(cmd)?.key === key) return reportedCache.get(cmd).version;
  let version = '';
  let scratch = '';
  try {
    scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'swarmbox-version-'));
    const out = execFileSync(cmd, ['--version'], {
      env: { ...process.env, HOME: scratch }, cwd: scratch, timeout: 5000, stdio: ['ignore', 'pipe', 'ignore'], encoding: 'utf8',
    });
    const m = String(out).match(/\d+\.\d+(?:\.\d+)*(?:[-+][0-9A-Za-z.]+)?/);
    version = m ? m[0] : '';
  } catch (_) {
    version = '';
  } finally {
    if (scratch) fs.rmSync(scratch, { recursive: true, force: true });
  }
  reportedCache.set(cmd, { key, version });
  return version;
}

export function listAddonsSnapshot(env = process.env) {
  const imageDir = env.SWARMBOX_IMAGE_ADDONS_DIR || '/usr/local/lib/swarmbox/addons';
  const userDir = path.join(SB_CONFIG_DIR, 'addons');
  const dataDir = path.join(SB_DATA_DIR, 'addons');
  const bakedDir = env.SWARMBOX_TEST_IMAGE_STATE || '/opt/swarmbox/addons';
  const byName = new Map();

  for (const [level, dir] of [['image', imageDir], ['user', userDir]]) {
    let entries = [];
    try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch (_) {}
    for (const ent of entries) {
      if (!ent.isDirectory()) continue;
      const addonDir = path.join(dir, ent.name);
      const conf = parseAddonConf(path.join(addonDir, 'addon.conf'));
      if (!conf) continue;
      byName.set(conf.NAME, {
        name: conf.NAME,
        description: conf.DESCRIPTION || '',
        manifestVersion: conf.VERSION || '',
        commands: (conf.COMMANDS || '').split(/\s+/).filter(Boolean),
        update: conf.UPDATE || 'managed',
        level,
        isAgent: fs.existsSync(path.join(addonDir, 'agent', 'agent.conf')),
        // a prepare.sh runs at its install (and at every box start): it (re)starts what the addon serves
        hasPrepare: fs.existsSync(path.join(addonDir, 'prepare.sh')),
        // a newest.sh says whether its vendor has a newer release: serve brings a `latest` addon to it (swarmbox-addon refresh)
        hasNewest: fs.existsSync(path.join(addonDir, 'newest.sh')),
      });
    }
  }

  const out = [];
  const home = { user: HOME, baked: bakedDir };
  for (const item of Array.from(byName.values()).sort((a, b) => a.name.localeCompare(b.name))) {
    let installed = false;
    let installedVersion = '';
    let location = '';
    let cmd = '';
    for (const [loc, dir] of [['workspace', dataDir], ['image', bakedDir]]) {
      const got = installedOf(dir, item, home);
      if (got === null) continue;
      installed = true;
      installedVersion = got.version;
      cmd = got.cmd;
      location = loc;
      break;
    }
    // a floating install (`latest`) shows the version its program reports; a pinned one is the version it names
    const pinnedBehind = installed && item.update !== 'self' && installedVersion !== 'latest' && !!item.manifestVersion
      && installedVersion !== item.manifestVersion;
    const reported = installed && cmd && installedVersion === 'latest' ? reportedVersion(cmd) : '';
    out.push({
      ...item,
      installed,
      installedVersion: reported || installedVersion,
      channel: installedVersion,
      selfUpdate: item.update === 'self',
      // who brings a new version: `self` (the program, its own updater), `latest` (Update installs the newest release again) or `image`
      // (pinned: the version follows the image, and the box start updates it by itself, swarmbox-addon sync)
      updatePolicy: item.update === 'self' ? 'self' : (item.manifestVersion || 'latest') === 'latest' ? 'latest' : 'image',
      // a new version comes without a click: its own updater, or for a `latest` addon with a newest.sh the box (at start and once a
      // day, unless addons.auto_update is 0)
      autoUpdate: item.update === 'self'
        || (item.hasNewest && (item.manifestVersion || 'latest') === 'latest' && env.SWARMBOX_ADDONS_AUTO_UPDATE !== '0'),
      location,
      // Update installs a managed addon again: a floating one (`latest`) gets the newest release, a pinned one the version the image
      // names, offered only when that differs from the installed one (a newer image whose update has not run or failed). One that
      // updates itself is never offered.
      updateAvailable: pinnedBehind,
      canUpdate: installed && item.update !== 'self' && (installedVersion === 'latest' || pinnedBehind),
      // `swarmbox-addon remove` deletes the workspace's install; one baked into the image stays
      canRemove: installed && location === 'workspace',
    });
  }
  return out;
}

function listMcpServers() {
  const names = new Set();
  for (const dir of ['/etc/swarmbox/mcp', path.join(SB_CONFIG_DIR, 'mcp')]) {
    try {
      for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
        if (!ent.isDirectory()) continue;
        if (fs.existsSync(path.join(dir, ent.name, 'config.json'))) names.add(ent.name);
      }
    } catch (_) {}
  }
  return Array.from(names).sort();
}

function envField(envKey, defVal, env = process.env) {
  const raw = env[envKey];
  const has = typeof raw === 'string' && raw.trim() !== '';
  const value = has ? raw.trim() : defVal;
  return { value, default: defVal, custom: has && value !== defVal };
}

export function readBoxConfigSnapshot(terminals = [], env = process.env) {
  const version = readTextSafe('/usr/local/share/swarmbox/host/VERSION') || 'dev';
  const sysopSnap = readSysopSnapshot(terminals);
  const pubkey = readTextSafe(path.join(HOME, '.ssh', 'id_ed25519.pub'))
    || readTextSafe(path.join(HOME, '.ssh', 'id_rsa.pub'))
    || '';
  const healthRaw = readTextSafe(path.join(SB_STATE_DIR, 'health'));
  const health = healthRaw ? healthRaw.split('\n').map((s) => s.trim()).filter(Boolean) : [];
  const addons = listAddonsSnapshot(env);
  const installedAgents = listInstalledAgents(env);

  // the settings chosen in the box (box-settings.mjs) over the host's; the creation settings are the host's only (hostOnly)
  // the host's values are PID 1's environment; an environment given explicitly (a caller's, a test's) stands for them
  const host = env === process.env ? hostEnviron(env) : env;
  const chosen = readBoxSettings(env === process.env ? env : { ...process.env, ...env });
  const field = (key) => boxField(key, env, host, chosen);
  const hostOnly = (f) => ({ ...f, hostOnly: true });
  const box = {
    NAME: hostOnly(envField('SWARMBOX_NAME', 'swarmbox', env)),
    AGENT: field('AGENT'),
    YOLO: field('YOLO'),
    WEB: hostOnly(envField('SWARMBOX_WEB', '1', env)),
    WEB_PORT: hostOnly(envField('SWARMBOX_WEB_PORT', '7681', env)),
    TZ: field('TZ'),
    HOSTNAME: hostOnly({ value: os.hostname() || 'swarmbox', default: 'swarmbox', custom: Boolean(os.hostname() && os.hostname() !== 'swarmbox') }),
    HOST_ACCESS: hostOnly(envField('SWARMBOX_HOST_ACCESS', '0', env)),
    WITH: field('WITH'),
    'chat.enabled': field('chat.enabled'),
    'chat.keep_days': field('chat.keep_days'),
    BROWSER_URL: field('BROWSER_URL'),
  };

  // the sysop's settings the phone also sets are in <state>/sysop/config.json, which the service lays over its variables itself
  const sysopFile = readSysopFileSettings();
  const fromFile = (envKey, def, fileKey) => {
    const f = envField(envKey, def, host);
    if (sysopFile[fileKey] === undefined) return f;
    const v = sysopFile[fileKey];
    const value = typeof v === 'boolean' ? (v ? '1' : '0') : String(v);
    return { value, default: def, custom: value !== def, box: true };
  };
  const sysopSettings = {
    'sysop.autonomy': fromFile('SWARMBOX_SYSOP_AUTONOMY', 'full-auto', 'autonomy'),
    'sysop.autoname': fromFile('SWARMBOX_SYSOP_AUTONAME', '1', 'autoname'),
    'sysop.autocontext': fromFile('SWARMBOX_SYSOP_AUTOCONTEXT', '1', 'autocontext'),
    'sysop.summaries': fromFile('SWARMBOX_SYSOP_SUMMARIES', 'auto', 'summaries'),
    'sysop.brain': fromFile('SWARMBOX_SYSOP_BRAIN', 'auto', 'brain'),
    'sysop.model': fromFile('SWARMBOX_SYSOP_MODEL', 'auto', 'model'),
    'sysop.countdown': fromFile('SWARMBOX_SYSOP_COUNTDOWN', '4', 'countdown'),
    'sysop.max_steps': field('sysop.max_steps'),
    'sysop.max_seconds': field('sysop.max_seconds'),
    'sysop.topic': field('sysop.topic'),
    'sysop.group': field('sysop.group'),
  };

  const voiceSettings = {
    'voice.language': field('voice.language'),
    'voice.stt.model': field('voice.stt.model'),
    'voice.stt.device': field('voice.stt.device'),
    'voice.stt.vocabulary': field('voice.stt.vocabulary'),
    'voice.web': field('voice.web'),
    'voice.topic': field('voice.topic'),
  };

  const modelsSettings = {
    'models.model': envField('SWARMBOX_MODELS_MODEL', 'auto', env),
    'models.device': envField('SWARMBOX_MODELS_DEVICE', 'auto', env),
    'models.context': envField('SWARMBOX_MODELS_CONTEXT', 'auto', env),
    'models.idle': envField('SWARMBOX_MODELS_IDLE', '600', env),
    'models.vision': envField('SWARMBOX_MODELS_VISION', 'on', env),
  };

  return {
    version,
    commit: readBuildCommit(),
    theme: readSavedTheme(),
    themes: THEME_ORDER,
    box,
    sysop: {
      up: sysopSnap.up,
      state: sysopSnap.state,
      settings: sysopSettings,
    },
    voice: {
      settings: voiceSettings,
    },
    models: {
      settings: modelsSettings,
    },
    addons,
    installed_agents: installedAgents,
    mcp: listMcpServers(),
    pubkey,
    health,
    worktree_prefs: readWorktreePrefs(),
    session_prefs: readSessionPrefs(),
    language: languageSnapshot(),
  };
}
