// What the Studio reads of a tab (its agent, its title, its folder), the agents it offers, swarmbox-worktree and the tab events of the bus.

import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawn } from 'node:child_process';
import {
  buildAgentArgv as registryBuildAgentArgv,
  defaultAgent,
  detectAgent,
  listAgents,
  resolveAgent,
} from './agents.mjs';
import { runCommandEnv } from './commands.mjs';
import { installStates } from './addons-status.mjs';
import { settingOf } from './settings-file.mjs';

const __clientDir = path.dirname(fileURLToPath(import.meta.url));
export const HOME = process.env.HOME || os.homedir() || '/home/agent';

const BUS_BIN = process.env.SWARMBOX_TEST_BUS_BIN || 'swarmbox-bus';
const WORKTREE_BIN = process.env.SWARMBOX_TEST_WORKTREE_BIN || '';

// The agent id of a name: an agent command, or another name of it (the OSC 7501 app it reports, its addon name). '' for anything
// else, `yolo` included: yolo is the shell function that runs the default agent, not an agent. The registry (agents.mjs) answers.
export function normalizeAgentName(raw) {
  return resolveAgent(raw);
}

// The default agent of the box: AGENT if it names an agent, else the first agent of WITH, else the first installed agent, else ''.
// The same answer for every place that starts or offers the default agent: New agent, worktree open, the cockpit, the launcher.
export function resolveDefaultAgent(env = process.env) {
  return defaultAgent(env);
}

// A tab title as every path stores it (a rename, the Sysop's auto-namer): what it shows is what it says.
// Controls (C0, C1, line and paragraph separators) become spaces; invisible format characters go: bidi overrides, embeddings,
// isolates and marks, zero-width spaces and joiners, the BOM, all of Unicode's Cf. A joiner inside an emoji sequence (woman, ZWJ, laptop) and
// the tag characters of a subdivision flag stay, as they draw one picture. Lone surrogates go, the text is NFC, whitespace is one
// space, and the cap counts graphemes, so a cut never splits an emoji, a flag or a letter from its accent. No "…" is added: every
// place that shows a title ellipsizes it to its own width.
const TITLE_MAX_GRAPHEMES = 60;
const TITLE_CONTROLS = /[\p{Cc}\p{Zl}\p{Zp}]/gu;
const TITLE_LONE_SURROGATES = /[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]/g;
const TITLE_FORMAT = /\p{Cf}/gu;
const EMOJI_BEFORE_JOINER = /\p{Extended_Pictographic}[\u{fe0f}\u{1f3fb}-\u{1f3ff}]?$/u;
const EMOJI_AFTER_JOINER = /^\p{Extended_Pictographic}/u;
const FLAG_TAGS_BEFORE = /\u{1f3f4}[\u{e0020}-\u{e007e}]*$/u;
const graphemes = new Intl.Segmenter('en', { granularity: 'grapheme' });

function keepsFormatChar(ch, at, s) {
  const cp = ch.codePointAt(0);
  if (cp === 0x200d) return EMOJI_BEFORE_JOINER.test(s.slice(0, at)) && EMOJI_AFTER_JOINER.test(s.slice(at + 1));
  if (cp >= 0xe0020 && cp <= 0xe007f) return FLAG_TAGS_BEFORE.test(s.slice(0, at));
  return false;
}

export function cleanSessionTitle(raw) {
  const s = String(raw || '')
    .replace(TITLE_LONE_SURROGATES, '')
    .replace(TITLE_CONTROLS, ' ')
    .replace(TITLE_FORMAT, (ch, at, all) => (keepsFormatChar(ch, at, all) ? ch : ''))
    .normalize('NFC')
    .replace(/\s+/g, ' ')
    .trim();
  if (s.length <= TITLE_MAX_GRAPHEMES) return s;
  let out = '';
  let n = 0;
  for (const { segment } of graphemes.segment(s)) {
    if (++n > TITLE_MAX_GRAPHEMES) break;
    out += segment;
  }
  return out.trimEnd();
}

export function defaultTitleForPath(cwd, agent = 'shell') {
  const clean = String(cwd || '').replace(/\/+$/, '');
  const home = HOME.replace(/\/+$/, '');
  if (clean && clean !== '/' && clean !== home) {
    const base = path.basename(clean);
    if (base) return cleanSessionTitle(base);
  }
  return agent && agent !== 'shell' ? agent : 'shell';
}

export function terminalCwd(term) {
  const c = (term && term.foreground && term.foreground.cwd) || (term && term.cwd) || HOME;
  return typeof c === 'string' && c.startsWith('/') ? c : HOME;
}

// The agent a terminal runs, by the registry's one detection order: OSC 7501 app, foreground process, then the swarmbox.agent label
// while the terminal is not a bare login shell. Never the tab name.
export function detectTerminalAgent(term) {
  return detectAgent(term);
}

// The agent a terminal is running right now, from live signals only (OSC 7501 status or the foreground
// process). Unlike detectTerminalAgent it ignores labels, so a plain shell tab still carrying an old
// `swarmbox.agent` label is not mistaken for a running agent.
export function detectLiveAgent(term) {
  return detectAgent(term, { live: true });
}

// The argv of a terminal that runs `agent` (shell, yolo or an agent): the registry's, the twin of build_argv in swarmbox_agents.py.
export function buildAgentArgv(agent, resume = 'continue', env = process.env, opts = {}) {
  return registryBuildAgentArgv(agent, resume, env, opts);
}

// The agents offered by the Web Studio (launcher, settings): the installed agents and those of WITH (installed at startup), the default
// agent first and marked; with no default agent, the first one is marked. One of WITH still on its way carries `install`: queued,
// installing or failed (addons-status.mjs).
export function listInstalledAgents(env = process.env) {
  const withIds = new Set(String(env.SWARMBOX_WITH || '').replace(/,/g, ' ').split(/\s+/).filter(Boolean).map((t) => resolveAgent(t, env)));
  const def = defaultAgent(env);
  const all = listAgents(env);
  const pending = installStates(env, all);
  const found = all
    .filter((a) => a.installed || withIds.has(a.id))
    .map((a) => (pending.has(a.id)
      ? { id: a.id, name: a.label, default: a.id === def, install: pending.get(a.id) }
      : { id: a.id, name: a.label, default: a.id === def }));
  found.sort((a, b) => (a.default === b.default ? 0 : a.default ? -1 : 1));
  if (found.length > 0 && !found.some((x) => x.default)) found[0].default = true;
  return found;
}

/** When an agent about to work where another one works gets a folder of its own, and whether that one brings the .env files. */
export const readWorktreePrefs = () => ({ mode: settingOf('worktrees.when', 'ask'), copy_env: settingOf('worktrees.copy_env', true) });

function resolveWorktreeCommand() {
  if (WORKTREE_BIN) return [WORKTREE_BIN, []];
  const sibling = path.resolve(__clientDir, '..', '..', 'scripts', 'swarmbox-worktree.py');
  if (fs.existsSync(sibling)) return ['python3', [sibling]];
  return ['swarmbox-worktree', []];
}

// The most of stdout a worktree command's JSON report may take: `diff` keeps up to 256 KiB of diff, and JSON escaping
// (\n, \", \uXXXX) can make that several times longer; a report cut at its start no longer parses.
export const WORKTREE_OUTPUT_MAX = 8 * 1024 * 1024;

// opts.onStderr(text): what the command prints on stderr, as it comes (push --stream copies git's and the hook's output there)
export async function runWorktreeCmd(args, timeoutMs = 20000, opts = {}) {
  const [bin, prefix] = resolveWorktreeCommand();
  const r = await runCommandEnv(bin, [...prefix, ...args], process.env, timeoutMs, null, opts.onStderr || null, null, WORKTREE_OUTPUT_MAX);
  let data = null;
  if (r.stdout) {
    try { data = JSON.parse(r.stdout); } catch (_) {}
  }
  if (r.ok && data === null && r.stdout.trim()) {
    // a success whose report does not parse is not a success: the caller would answer `null`
    const err = new Error(`worktree ${args[0] || ''} printed a report that is not JSON`);
    err.code = 'worktree_bad_output';
    err.data = {};
    throw err;
  }
  if (!r.ok) {
    const err = new Error((data && data.msg) || r.stderr || r.stdout || `worktree ${args[0] || ''} failed`);
    err.code = (data && data.err) || 'worktree_error';
    err.data = data || {};
    throw err;
  }
  return data;
}

export function publishTabEvent(payload) {
  if (!payload || typeof payload !== 'object') return;
  try {
    const p = spawn(BUS_BIN, ['pub', '--allow-none', '--source', 'gateway', 'tab.events', '-'], {
      stdio: ['pipe', 'ignore', 'ignore'],
      env: process.env,
    });
    p.on('error', () => {});
    p.stdin.on('error', () => {});
    p.stdin.end(JSON.stringify(payload) + '\n');
  } catch (_) {}
}
