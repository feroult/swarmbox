// Session lifecycle, herdr-core attachment, tab/theme/sysop actions, and open-url bridge
// for the SwarmBox Terminal Cockpit.

import fs from 'node:fs';
import path from 'node:path';
import xtermHeadless from '@xterm/headless';
import {
  HERDR_THEMES,
  HOME,
  THEME_ORDER,
  buildAgentArgv,
  readSavedTheme,
  resolveDefaultAgent,
  uniqueTabName,
  writeActiveTab,
} from './hc-client.mjs';
import { choose } from './blocks.mjs';
import { ESC, RESET } from './cockpit-ansi.mjs';
import { setBotName, t } from './cockpit-i18n.mjs';

const HeadlessTerminal = xtermHeadless.Terminal || xtermHeadless.default?.Terminal;

export function getRunDir() {
  return process.env.SB_RUN_DIR || process.env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox';
}

// A failure as a sentence: what happened (`what`, an i18n key), then why and what to do. A known cause gets its own words; anything
// else keeps a short tail of the raw text, so it can still be searched for.
const CAUSES = [
  ['cause.tabs_cmd', (s) => /swarmbox-tabs|\bno_backend\b|\bno_session\b/.test(s)],
  ['cause.daemon', (s) => /not connected|hc disconnected|hc connect|core_disconnected|herdr-core/i.test(s)],
  ['cause.tab_gone', (s) => /\bnot_found\b|no such (terminal|tab)|no_such_tab|\bno terminal\b|has finished|\bfinished\b/i.test(s)],
  ['cause.timeout', (s) => /timed out/i.test(s)],
];
// what the bot refuses says its code (bots-link.mjs)
const REFUSALS = { not_installed: 'cause.sysop_missing', unavailable: 'cause.sysop_down', not_waiting: 'cause.nothing_waiting', already_answered: 'cause.expired' };
const TAIL = 48;

export function wordFailure(what, raw) {
  const text = String((raw && raw.message) || raw || '').replace(/\s+/g, ' ').trim();
  const refused = raw && REFUSALS[raw.code];
  const hit = refused ? [refused] : CAUSES.find(([, test]) => test(text));
  if (hit) return `${t(what)} ${t(hit[0])}`;
  if (!text) return t(what);
  const tail = text.length > TAIL ? `…${text.slice(-TAIL + 1)}` : text;
  return `${t(what)} ${t('cause.unknown', { tail })}`;
}

// The daemon connection (HerdrClient reconnects by itself): while it is down the pane shows a bar, and a stand-in stream refuses what is
// typed with one toast, so no keystroke is dropped without a word; when it is back a toast says so and the active tab is attached again.
function refusingStream(ctx) {
  return {
    refusing: true,
    write() {
      if (ctx.refusedToastShown) return;
      ctx.refusedToastShown = true;
      ctx.setToast(t('toast.refused'), 4000);
    },
    resize() {},
    focus() {},
    close() {},
    pause() {},
    resume() {},
  };
}

export function connectionLost(ctx) {
  if (ctx.closed || ctx.hcDown) return;
  ctx.hcDown = true;
  ctx.refusedToastShown = false;
  if (ctx.stream && !ctx.stream.refusing) {
    try { ctx.stream.close(); } catch (_) {}
  }
  ctx.attachedAddr = null;
  ctx.stream = refusingStream(ctx);
  ctx.scheduleRender();
}

export function connectionBack(ctx) {
  if (!ctx.hcDown) return;
  ctx.hcDown = false;
  ctx.refusedToastShown = false;
  if (ctx.stream && ctx.stream.refusing) ctx.stream = null;
  ctx.setToast(t('toast.reconnected'));
}

// HerdrClient's own state: no process, or one that has not answered hello yet (a reconnect in progress). A test double without these
// fields is always up.
function hcIsDown(hc) {
  return hc.proc === null || hc.framed === false;
}

export function readOpenUrlEvent(ctx) {
  try {
    const raw = fs.readFileSync(path.join(ctx._runDir(), 'open-url.json'), 'utf8');
    const data = JSON.parse(raw);
    if (!data || typeof data.id !== 'string' || typeof data.url !== 'string') return null;
    if (!/^https?:\/\/[^\x00-\x1f\x7f\s]+$/i.test(data.url)) return null;
    return data;
  } catch (_) {
    return null;
  }
}

export function pollOpenUrl(ctx) {
  const ev = ctx._readOpenUrlEvent();
  if (!ev || ev.id === ctx.lastOpenUrlId) return false;
  ctx.lastOpenUrlId = ev.id;
  try {
    const b64 = Buffer.from(ev.url, 'utf8').toString('base64');
    ctx.stdout.write(`\x1b]52;c;${b64}\x07`);
  } catch (_) {}
  let label = ev.url;
  try {
    const u = new URL(ev.url);
    label = u.host + (u.pathname && u.pathname !== '/' ? u.pathname : '');
  } catch (_) {}
  ctx.setToast(t('toast.open_url', { url: label }), 12000, ev.url);
  return true;
}

/** What the bot of the panel is doing now, and its name in every text. */
export function lookAtBot(ctx) {
  ctx.sysop = ctx.bots.panel(ctx.terminals);
  setBotName(ctx.sysop.bot.name);
}

export async function startCockpit(ctx) {
  ctx.hc.on('snapshot', (list) => ctx._onTerminals(list));
  ctx.hc.on('hc-event', ({ terminals }) => ctx._onTerminals(terminals));

  ctx.bots.changed = () => { lookAtBot(ctx); ctx.scheduleRender(); };
  ctx.bots.start();
  await ctx.hc.start();

  if (ctx.stdin.isTTY && typeof ctx.stdin.setRawMode === 'function') {
    ctx.stdin.setRawMode(true);
  }
  ctx.stdin.resume();
  ctx.stdin.on('data', ctx._onDataBound);
  ctx.stdout.on('resize', ctx._onResizeBound);

  // Enter alternate screen, enable SGR mouse tracking, hide cursor until first paint
  ctx.stdout.write(`${ESC}[?1049h${ESC}[?1000h${ESC}[?1006h${ESC}[?25l${ESC}[2J`);

  ctx.terminals = ctx.hc.listSnapshot();
  await ctx._ensureActiveAttached();

  // Register live cockpit marker for swarmbox-open and seed current open-url id
  try {
    const rdir = ctx._runDir();
    fs.mkdirSync(rdir, { recursive: true });
    ctx._markerPath = path.join(rdir, `cockpit.${process.pid}`);
    fs.writeFileSync(ctx._markerPath, `${process.pid}\n`);
  } catch (_) {
    ctx._markerPath = '';
  }
  const existingOpen = ctx._readOpenUrlEvent();
  if (existingOpen) ctx.lastOpenUrlId = existingOpen.id;

  // The shared theme file (stays synced with the Web UI), the clock, and what only time changes of the bot: a countdown, a turn that ended
  let pollTick = 0;
  let lastClockMin = new Date().getMinutes();
  ctx.pollTimer = setInterval(() => {
    if (ctx.closed) return;
    if (hcIsDown(ctx.hc)) connectionLost(ctx);
    const diskTheme = readSavedTheme();
    let dirty = false;
    if (diskTheme === ctx.themeAsked) ctx.themeAsked = '';
    if (diskTheme !== ctx.themeName && !ctx.themeAsked) {
      ctx.themeName = diskTheme;
      ctx.prevRows = [];
      dirty = true;
    }
    const curMin = new Date().getMinutes();
    if (curMin !== lastClockMin) {
      lastClockMin = curMin;
      dirty = true;
    }
    pollTick = (pollTick + 1) % 5;
    if (pollTick === 0 && typeof ctx.hc.refreshTerminals === 'function') {
      ctx.hc.refreshTerminals();
    }
    const { state: was, pending } = ctx.sysop;
    lookAtBot(ctx);
    if ((pending && pending.deadline) || ctx.sysop.state !== was) dirty = true;
    if (ctx._pollOpenUrl()) dirty = true;
    if (dirty) ctx.scheduleRender();
  }, 500);
  if (ctx.pollTimer.unref) ctx.pollTimer.unref();

  ctx.scheduleRender(true);
}

export function shutdownCockpit(ctx, code = 0) {
  if (ctx.closed) return;
  ctx.closed = true;
  if (ctx.pollTimer) clearInterval(ctx.pollTimer);
  if (ctx.prefixTimer) clearTimeout(ctx.prefixTimer);
  if (ctx.toastTimer) clearTimeout(ctx.toastTimer);
  if (ctx._markerPath) {
    try { fs.unlinkSync(ctx._markerPath); } catch (_) {}
    ctx._markerPath = '';
  }
  ctx.stdin.off('data', ctx._onDataBound);
  ctx.stdout.off('resize', ctx._onResizeBound);
  if (ctx.stream) {
    try { ctx.stream.close(); } catch (_) {}
    ctx.stream = null;
  }
  if (ctx.xterm) {
    try { ctx.xterm.dispose(); } catch (_) {}
    ctx.xterm = null;
  }
  ctx.bots.close();
  ctx.hc.close();
  if (ctx.stdin.isTTY && typeof ctx.stdin.setRawMode === 'function') {
    try { ctx.stdin.setRawMode(false); } catch (_) {}
  }
  try {
    ctx.stdout.write(`${ESC}[?1006l${ESC}[?1000l${ESC}[?25h${RESET}${ESC}[?1049l`);
  } catch (_) {}
  if (code !== null) process.exit(code);
}

export function syncPaneSize(ctx) {
  const L = ctx.layout();
  const c = L.pane.innerW;
  const r = L.pane.h;
  if (ctx.xterm && (ctx.xtermCols !== c || ctx.xtermRows !== r)) {
    ctx.xtermCols = c;
    ctx.xtermRows = r;
    try { ctx.xterm.resize(c, r); } catch (_) {}
    if (ctx.stream) {
      try { ctx.stream.resize(c, r); } catch (_) {}
    }
  }
}

export function onTerminals(ctx, list) {
  // a snapshot comes only from a live connection: after a drop, it is the reconnect
  if (ctx.hcDown && !hcIsDown(ctx.hc)) connectionBack(ctx);
  ctx.terminals = Array.isArray(list) ? list : [];
  lookAtBot(ctx);
  const hasActive = ctx.terminals.some((t) => t.address === ctx.activeAddr);
  if (!hasActive) {
    ctx.activeAddr = ctx.terminals[0]?.address || null;
    ctx._ensureActiveAttached().catch(() => {});
  } else if (ctx.attachedAddr !== ctx.activeAddr) {
    ctx._ensureActiveAttached().catch(() => {});
  }
  ctx.scheduleRender();
}

export async function ensureActiveAttached(ctx) {
  if (ctx.closed) return;
  if (ctx.terminals.length === 0) {
    try {
      const created = await ctx.hc.call('terminal.run', {
        argv: ['/bin/bash', '-l'],
        name: uniqueTabName('shell', 'shell', ctx.terminals),
        cwd: HOME,
        keep: true,
        no_parent: true,
      });
      const addr = created?.terminal?.address || created?.address;
      if (addr) {
        ctx.activeAddr = addr;
        ctx.terminals = ctx.hc.listSnapshot();
      }
    } catch (err) {
      ctx.setToast(wordFailure('fail.shell', err), 6000);
      return;
    }
  }
  if (!ctx.activeAddr || !ctx.terminals.some((t) => t.address === ctx.activeAddr)) {
    ctx.activeAddr = ctx.terminals[0]?.address || null;
  }
  if (!ctx.activeAddr || ctx.attachedAddr === ctx.activeAddr) return;
  await ctx._attachTo(ctx.activeAddr);
}

export async function attachTo(ctx, addr) {
  if (ctx.closed || !addr) return;
  if (ctx.hcDown) {
    // nothing to attach to yet: the choice is kept, and the reconnect attaches it (the stand-in stream keeps refusing keys)
    ctx.activeAddr = addr;
    ctx.setToast(wordFailure('fail.attach', 'core_disconnected'), 6000);
    return;
  }
  if (ctx.stream) {
    try { ctx.stream.close(); } catch (_) {}
    ctx.stream = null;
  }
  if (ctx.xterm) {
    try { ctx.xterm.dispose(); } catch (_) {}
    ctx.xterm = null;
  }
  ctx.attachedAddr = addr;
  ctx.activeAddr = addr;
  ctx.scrollOffset = 0;
  writeActiveTab(addr);

  const L = ctx.layout();
  ctx.xtermCols = L.pane.innerW;
  ctx.xtermRows = L.pane.h;
  const term = new HeadlessTerminal({
    cols: ctx.xtermCols,
    rows: ctx.xtermRows,
    scrollback: 2000,
    allowProposedApi: true,
  });
  ctx.xterm = term;
  ctx.prevRows = [];

  try {
    const stream = await ctx.hc.attach(
      addr,
      ctx.xtermCols,
      ctx.xtermRows,
      {
        onData: (buf) => {
          if (ctx.xterm !== term || ctx.closed) return;
          term.write(buf, () => ctx.scheduleRender());
        },
        onClose: (info) => {
          if (info && info.reason === 'core_disconnected') {
            if (ctx.attachedAddr === addr) connectionLost(ctx);
            return;
          }
          if (ctx.attachedAddr === addr) {
            ctx.attachedAddr = null;
            ctx.stream = null;
            ctx.scheduleRender();
          }
        },
      },
      400,
    );
    if (ctx.attachedAddr !== addr || ctx.closed) {
      stream.close();
      return;
    }
    ctx.stream = stream;
    stream.focus(true);
    ctx.scheduleRender(true);
  } catch (err) {
    if (ctx.attachedAddr === addr) ctx.attachedAddr = null;
    ctx.setToast(wordFailure('fail.attach', err), 6000);
  }
}

export async function createTab(ctx, preset) {
  const cwd = HOME;
  let argv = ['/bin/bash', '-l'];
  let prefix = 'shell';
  if (preset === 'agent') {
    const cmd = resolveDefaultAgent() || 'yolo';
    argv = buildAgentArgv(cmd, 'fresh');
    prefix = cmd === 'yolo' ? 'agent' : cmd;
  }
  try {
    const created = await ctx.hc.call('terminal.run', {
      argv,
      name: uniqueTabName(prefix, prefix, ctx.terminals),
      cwd,
      keep: true,
      no_parent: true,
    });
    const addr = created?.terminal?.address || created?.address;
    if (addr) {
      ctx.setToast(t('toast.opened', { name: (created.terminal && created.terminal.name) || created.name || preset }));
      await ctx._attachTo(addr);
    }
  } catch (err) {
    ctx.setToast(wordFailure('fail.new_tab', err), 6000);
  }
}

export async function closeActiveTab(ctx) {
  if (ctx.terminals.length <= 1) {
    ctx.setToast(t('toast.last_tab'));
    return;
  }
  const target = ctx.activeAddr;
  if (!target) return;
  const tab = ctx.terminals.find((x) => x.address === target);
  const name = (tab && (tab.name || tab.title)) || target;
  try {
    await ctx.hc.call('terminal.kill', { terminal: target });
    ctx.hc.call('terminal.rm', { terminal: target }).catch(() => {});
    ctx.setToast(t('toast.closed', { name }));
  } catch (err) {
    ctx.setToast(wordFailure('fail.close', err), 6000);
  }
}

export function switchIndex(ctx, idx) {
  if (idx < 0 || idx >= ctx.terminals.length) return;
  const t = ctx.terminals[idx];
  if (t && t.address !== ctx.activeAddr) {
    ctx._attachTo(t.address).catch(() => {});
  }
}

export function cycleTab(ctx, delta) {
  if (ctx.terminals.length <= 1) return;
  const cur = Math.max(0, ctx.terminals.findIndex((t) => t.address === ctx.activeAddr));
  const next = (cur + delta + ctx.terminals.length) % ctx.terminals.length;
  ctx._switchIndex(next);
}

export function cycleTheme(ctx) {
  const i = THEME_ORDER.indexOf(ctx.themeName);
  const next = THEME_ORDER[(i + 1) % THEME_ORDER.length];
  ctx.themeName = next;
  choose({ theme: next }, { client: 'cockpit' }).catch(() => {}); // it stays here at least
  ctx.themeAsked = next;
  ctx.prevRows = [];
  ctx.setToast(t('toast.theme', { name: HERDR_THEMES[next].label }));
}

export function toggleSidebar(ctx) {
  const cur = ctx.layout().sidebar !== null;
  ctx.sidebarPref = !cur;
  ctx.layoutPriority = 'sidebar';
  ctx.prevRows = [];
  ctx._syncPaneSize();
  ctx.scheduleRender(true);
}

export function toggleSysop(ctx) {
  const cur = ctx.layout().sysop !== null;
  ctx.sysopPref = !cur;
  ctx.layoutPriority = 'sysop';
  if (!ctx.sysopPref && ctx.focus === 'goal') ctx.focus = 'terminal';
  ctx.prevRows = [];
  ctx._syncPaneSize();
  ctx.scheduleRender(true);
}

export function focusGoal(ctx) {
  ctx.sysopPref = true;
  ctx.layoutPriority = 'sysop';
  ctx.focus = 'goal';
  ctx.goalCursor = Array.from(ctx.goalDraft).length;
  ctx.prevRows = [];
  ctx._syncPaneSize();
  ctx.scheduleRender(true);
}

export async function submitGoal(ctx) {
  const goal = ctx.goalDraft.trim();
  ctx.goalDraft = '';
  ctx.goalCursor = 0;
  ctx.focus = 'terminal';
  ctx.scheduleRender();
  if (!goal) return;
  if (ctx.activeAddr) writeActiveTab(ctx.activeAddr);
  ctx.setToast(t('toast.goal_sending'));
  try {
    await ctx.bots.ask('POST', `/threads/${threadOf(ctx)}/messages`, { text: goal, spoken: false, command: null });
    ctx.setToast(t('toast.goal_queued'));
  } catch (err) {
    ctx.setToast(refused(ctx, 'fail.goal', err), 6000);
  }
  lookAtBot(ctx);
  ctx.scheduleRender();
}

const threadOf = (ctx) => (ctx.sysop.sessions[0] || { id: 'default' }).id;
// "is not running" says nothing to who never installed it
const refused = (ctx, what, err) => wordFailure(what, err.code === 'unavailable' && ctx.sysop.bot.id && !ctx.sysop.bot.installed ? { code: 'not_installed' } : err);

export async function sysopAction(ctx, action) {
  if (action === 'approve' && !ctx.sysop.pending && ctx.sysop.blocked.length > 0) {
    const b = ctx.sysop.blocked[0];
    await ctx.hc.call('terminal.send', { terminal: b.terminal, text: 'y', force: true }).catch(() => {});
    ctx.setToast(t('toast.allowed', { name: b.name }));
    return;
  }
  if (action === 'veto' && !ctx.sysop.pending && ctx.sysop.blocked.length > 0) {
    const b = ctx.sysop.blocked[0];
    await ctx.hc.call('terminal.send', { terminal: b.terminal, text: 'n', force: true }).catch(() => {});
    ctx.setToast(t('toast.denied', { name: b.name }));
    return;
  }
  const { pending } = ctx.sysop;
  // a veto with nothing waiting stops what runs
  const stops = action === 'stop' || (action === 'veto' && !pending);
  try {
    if (stops) await ctx.bots.ask('POST', `/threads/${threadOf(ctx)}/actions`, { action: 'stop', turn_id: null });
    else if (!pending) throw Object.assign(new Error('nothing is waiting'), { code: 'not_waiting' });
    else await ctx.bots.ask('POST', '/answers', { ask_id: pending.id, decision: action === 'approve' ? 'allow' : 'deny' });
    ctx.setToast(t(stops ? 'toast.sysop_stop' : action === 'approve' ? 'toast.sysop_approve' : 'toast.sysop_veto'));
  } catch (err) {
    ctx.setToast(refused(ctx, 'fail.sysop', err), 6000);
  }
  lookAtBot(ctx);
  ctx.scheduleRender();
}
