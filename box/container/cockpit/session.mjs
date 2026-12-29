// What the cockpit does: it follows the terminals of the box, shows one of them, opens and closes, and asks the bot of its panel.
import xtermHeadless from '@xterm/headless';
import { ESC, RESET } from './ansi.mjs';
import { THEMES, THEME_ORDER, themeOf } from './themes.mjs';
import { resolveLocale, setBotName, setLocale, t } from './words.mjs';

const HeadlessTerminal = xtermHeadless.Terminal || xtermHeadless.default?.Terminal;
const LOOK_MS = 250;            // a countdown, the clock, a turn that ended a moment ago
const TYPING_MS = 30000;        // since the last key: the person is still at this terminal
const TAIL = 48;

const CAUSES = {
  unavailable: 'cause.daemon', not_found: 'cause.tab_gone', closed: 'cause.tab_gone', timeout: 'cause.timeout', not_installed: 'cause.bot_missing', bot_away: 'cause.bot_down',
  not_waiting: 'cause.nothing_waiting', already_answered: 'cause.expired', no_answer_keys: 'cause.no_keys',
};

/** A failure as a sentence: what happened (`what`, a key), then why and what to do. A cause without words of its own keeps the end of what was said, to be
 * searched for. */
export function wordFailure(what, err) {
  if (CAUSES[err.code]) return `${t(what)} ${t(CAUSES[err.code])}`;
  const text = String(err.message || '').replace(/\s+/g, ' ').trim();
  if (!text) return t(what);
  return `${t(what)} ${t('cause.unknown', { tail: text.length > TAIL ? `…${text.slice(-TAIL + 1)}` : text })}`;
}

// While the box is away the pane says so in a bar, and what is typed is refused with one toast: no key is lost without a word.
const refusing = (ctx) => ({
  refusing: true,
  write() {
    if (ctx.refusedToastShown) return;
    ctx.refusedToastShown = true;
    ctx.setToast(t('toast.refused'), 4000);
  },
  resize() {},
  close() {},
});

export function connectionLost(ctx) {
  if (ctx.closed || ctx.hcDown) return;
  ctx.hcDown = true;
  ctx.awaySince = Date.now();
  ctx.refusedToastShown = false;
  if (ctx.stream) ctx.stream.close();
  ctx.attached = null;
  ctx.held = [];
  ctx.stream = refusing(ctx);
  ctx.scheduleRender();
}

export function connectionBack(ctx) {
  ctx.awaySince = 0;
  if (!ctx.hcDown) return;
  ctx.hcDown = false;
  ctx.stream = null;
  ctx.againAt = 0;
  ctx.setToast(t('toast.reconnected'));
}

/** What the bot of the panel is doing now, and its name in every text. */
export function lookAtBot(ctx) {
  ctx.panel = ctx.bots.panel(ctx.terminals);
  setBotName(ctx.panel.bot.name);
}

/** An address or a file a program of the box asks to open: it is on the person's clipboard, and a press away. */
export function show(ctx, target, href = '') {
  ctx.stdout.write(`${ESC}]52;c;${Buffer.from(target, 'utf8').toString('base64')}\x07`);
  let label = target;
  if (href) { const u = new URL(href); label = u.host + (u.pathname !== '/' ? u.pathname : ''); }
  ctx.setToast(t(href ? 'toast.open_url' : 'toast.open_file', { url: label }), 12000, href);
}

function settings(ctx, values) {
  if (!ctx.choosing) ctx.themeName = themeOf(values.theme);
  setLocale(resolveLocale(values['language.people'], ctx.env));
  ctx.scheduleRender(true);
}

export async function startCockpit(ctx) {
  ctx.box.on('up', () => connectionBack(ctx));
  ctx.box.on('down', () => connectionLost(ctx));
  ctx.box.on('terminals', (list) => ctx._onTerminals(list));
  ctx.box.on('front', (front) => follow(ctx, front));
  ctx.box.on('settings', (values) => settings(ctx, values));
  ctx.box.on('url', (url) => show(ctx, url, url));
  ctx.box.on('file', (path) => show(ctx, path));
  ctx.bots.changed = () => { lookAtBot(ctx); ctx.scheduleRender(); };

  if (ctx.stdin.isTTY) ctx.stdin.setRawMode(true);
  ctx.stdin.resume();
  ctx.stdin.on('data', ctx._onDataBound);
  ctx.stdout.on('resize', ctx._onResizeBound);
  // the alternate screen, the mouse (SGR), no cursor until the first drawing
  ctx.stdout.write(`${ESC}[?1049h${ESC}[?1000h${ESC}[?1006h${ESC}[?25l${ESC}[2J`);
  ctx.scheduleRender(true);

  ctx.bots.start();
  ctx.pollTimer = setInterval(() => {
    const was = ctx.panel.state;
    const minute = new Date().getMinutes();
    lookAtBot(ctx);
    if ((ctx.panel.pending && ctx.panel.pending.deadline) || ctx.panel.state !== was || minute !== ctx.minute || ctx.unanswered() !== ctx.saidUnanswered) ctx.scheduleRender();
    ctx.minute = minute;
    ctx.saidUnanswered = ctx.unanswered();
    ctx._ensureAttached();
  }, LOOK_MS);
  await ctx.box.start();
}

export function shutdownCockpit(ctx, code = 0) {
  if (ctx.closed) return;
  ctx.closed = true;
  clearInterval(ctx.pollTimer);
  clearTimeout(ctx.prefixTimer);
  clearTimeout(ctx.toastTimer);
  clearTimeout(ctx.resizeTimer);
  ctx.stdin.off('data', ctx._onDataBound);
  ctx.stdout.off('resize', ctx._onResizeBound);
  if (ctx.stream) ctx.stream.close();
  if (ctx.xterm) ctx.xterm.dispose();
  ctx.bots.close();
  ctx.box.end();
  if (ctx.stdin.isTTY) { try { ctx.stdin.setRawMode(false); } catch (_) {} }
  ctx.stdout.write(`${ESC}[?1006l${ESC}[?1000l${ESC}[?25h${RESET}${ESC}[?1049l`);
  if (code !== null) process.exit(code);
}

export function syncPaneSize(ctx) {
  const { innerW: c, h: r } = ctx.layout().pane;
  if (!ctx.xterm || (ctx.xtermCols === c && ctx.xtermRows === r)) return;
  ctx.xtermCols = c;
  ctx.xtermRows = r;
  ctx.xterm.resize(c, r);
  if (ctx.stream) ctx.stream.resize(c, r);
}

export function onTerminals(ctx, list) {
  ctx.terminals = list;
  lookAtBot(ctx);
  if (!ctx.active || !list.some((x) => x.tab === ctx.active)) ctx.active = (list.find((x) => x.active) || list[0] || { tab: null }).tab;
  ctx._ensureAttached();
  ctx.scheduleRender();
}

/** A program of the box puts a terminal before the person: they go there, unless they are typing here. A page of the Studio moves only itself. */
function follow(ctx, { tab, by }) {
  if (by !== null || !tab || tab === ctx.active || Date.now() - ctx.typedAt < TYPING_MS || !ctx.terminals.some((x) => x.tab === tab)) return;
  ctx._attachTo(tab, { told: true });
}

/** The terminal in front is shown, and there is one: a box with none gets a shell. */
export function ensureAttached(ctx) {
  if (ctx.closed || ctx.hcDown || !ctx.box.up || ctx.opening || Date.now() < ctx.againAt) return;
  if (ctx.terminals.length) { if (ctx.attached !== ctx.active) ctx._attachTo(ctx.active, { told: true }); return; }
  ctx._createTab('shell', 'fail.shell');
}

/** What is typed goes to the terminal in front. One that is on its way (just chosen, or being opened) gets it when it is here: never the one before it. */
export function type(ctx, bytes) {
  if (ctx.stream && !ctx.opening) ctx.stream.write(bytes); else ctx.held.push(Buffer.from(bytes));
}

/** `told`: the box knows already that this one is in front. */
export async function attachTo(ctx, tab, { told = false } = {}) {
  if (ctx.closed || !tab) return;
  ctx.active = tab;
  ctx.scheduleRender();
  if (ctx.hcDown) { ctx.setToast(wordFailure('fail.attach', { code: 'unavailable' }), 6000); return; } // shown when the box is back
  const one = ctx.terminals.find((x) => x.tab === tab);
  if (!one || ctx.attached === tab) return;
  if (ctx.stream) ctx.stream.close();
  if (ctx.xterm) ctx.xterm.dispose();
  const { innerW: cols, h: rows } = ctx.layout().pane;
  const term = new HeadlessTerminal({ cols, rows, scrollback: 2000, allowProposedApi: true });
  Object.assign(ctx, { stream: null, attached: tab, scrollOffset: 0, xtermCols: cols, xtermRows: rows, xterm: term, prevRows: [] });
  if (!told) ctx.box.focus(one.session).catch(() => {}); // the pages of the box go on where they are
  const here = () => ctx.xterm === term && !ctx.closed;
  const lost = () => { if (here() && !ctx.hcDown) { ctx.attached = null; ctx.held = []; ctx.stream = refusing(ctx); ctx.refusedToastShown = false; ctx.againAt = Date.now() + ctx.againMs; ctx.scheduleRender(); } };
  try {
    const stream = await ctx.box.attach(one.session, cols, rows, {
      data: (bytes) => { if (here()) term.write(bytes, () => ctx.scheduleRender()); },
      size: (c, r) => { if (here() && (term.cols !== c || term.rows !== r)) { term.resize(c, r); ctx.scheduleRender(); } },
      over: lost,
    });
    if (!here() || ctx.hcDown) { stream.close(); return; }
    ctx.stream = stream;
    for (const bytes of ctx.held.splice(0)) stream.write(bytes);
    if (ctx.xtermCols !== cols || ctx.xtermRows !== rows) stream.resize(ctx.xtermCols, ctx.xtermRows); // the window changed meanwhile
    ctx.scheduleRender(true);
  } catch (err) {
    if (!here() || ctx.hcDown) return;
    lost();
    ctx.setToast(wordFailure('fail.attach', err), 6000);
  }
}

export async function createTab(ctx, what, fail = 'fail.new_tab') {
  if (ctx.opening) return;
  ctx.opening = true;
  try {
    const { id } = await ctx.box.open(what === 'agent');
    // its terminal is told of a moment later than it is opened
    for (let i = 0; i < 100 && !ctx.closed; i += 1) {
      const one = ctx.terminals.find((x) => x.session === id);
      if (one) { ctx.setToast(t('toast.opened', { name: one.title || one.name })); await ctx._attachTo(one.tab); return; }
      await new Promise((ok) => { setTimeout(ok, 50); });
    }
  } catch (err) { ctx.againAt = Date.now() + ctx.againMs; ctx.setToast(wordFailure(fail, err), 6000); } finally {
    ctx.opening = false;
    if (ctx.stream) ctx.held = []; // it did not open: they were not for the one that is still here
  }
}

export async function closeActiveTab(ctx) {
  if (ctx.terminals.length <= 1) { ctx.setToast(t('toast.last_tab')); return; }
  const one = ctx.terminals.find((x) => x.tab === ctx.active);
  if (!one) return;
  try {
    await ctx.box.close(one.session);
    ctx.setToast(t('toast.closed', { name: one.title || one.name }));
  } catch (err) { ctx.setToast(wordFailure('fail.close', err), 6000); }
}

export function switchIndex(ctx, idx) {
  const one = ctx.terminals[idx];
  if (one && one.tab !== ctx.active) ctx._attachTo(one.tab);
}

export function cycleTab(ctx, delta) {
  const n = ctx.terminals.length;
  if (n > 1) ctx._switchIndex((Math.max(0, ctx.terminals.findIndex((x) => x.tab === ctx.active)) + delta + n) % n);
}

export function cycleTheme(ctx) {
  const next = THEME_ORDER[(THEME_ORDER.indexOf(ctx.themeName) + 1) % THEME_ORDER.length];
  ctx.themeName = next;
  ctx.choosing += 1; // what the box says meanwhile is older than this
  ctx.box.choose({ theme: next }).then(() => true, () => false).then((kept) => { ctx.choosing -= 1; if (kept) ctx.box.settings(); }); // refused, it stays here at least
  ctx.prevRows = [];
  ctx.setToast(t('toast.theme', { name: THEMES[next].label }));
}

function relayout(ctx) {
  ctx.prevRows = [];
  ctx._syncPaneSize();
  ctx.scheduleRender(true);
}

export function toggleSidebar(ctx) {
  ctx.sidebarPref = !ctx.layout().sidebar;
  ctx.layoutPriority = 'sidebar';
  relayout(ctx);
}

export function togglePanel(ctx) {
  ctx.panelPref = !ctx.layout().panel;
  ctx.layoutPriority = 'panel';
  if (!ctx.panelPref && ctx.focus === 'goal') ctx.focus = 'terminal';
  relayout(ctx);
}

export function focusGoal(ctx) {
  ctx.panelPref = true;
  ctx.layoutPriority = 'panel';
  ctx.focus = 'goal';
  ctx.goalCursor = Array.from(ctx.goalDraft).length;
  relayout(ctx);
}

/** "It is not running" says nothing to who never installed it. */
const ofBot = (ctx, err) => (err.code !== 'unavailable' ? err : { code: ctx.panel.bot.id && !ctx.panel.bot.installed ? 'not_installed' : 'bot_away' });

export async function submitGoal(ctx) {
  const goal = ctx.goalDraft.trim();
  Object.assign(ctx, { goalDraft: '', goalCursor: 0, focus: 'terminal' });
  ctx.scheduleRender();
  if (!goal) return;
  ctx.setToast(t('toast.goal_sending'));
  try {
    const one = ctx.terminals.find((x) => x.tab === ctx.active);
    if (one) await ctx.box.focus(one.session).catch(() => {}); // what it says is about the terminal before it
    await ctx.bots.say(ctx.panel.thread, goal);
    ctx.setToast(t('toast.goal_queued'));
  } catch (err) { ctx.setToast(wordFailure('fail.goal', ofBot(ctx, err)), 6000); }
}

/** `action`: approve, veto (which stops what runs when nothing waits), stop. What waits on the person comes first: of the bot, then of an agent. */
export async function decide(ctx, action) {
  const { pending, blocked: [b] } = ctx.panel;
  try {
    if (action !== 'stop' && !pending && b) {
      await ctx.box.answer(b.session, action === 'approve' ? 'allow' : 'deny');
      ctx.setToast(t(action === 'approve' ? 'toast.allowed' : 'toast.denied', { name: b.name }));
      return;
    }
  } catch (err) { ctx.setToast(wordFailure('fail.answer', err), 6000); return; }
  try {
    if (action === 'stop' || (action === 'veto' && !pending)) {
      await ctx.bots.stop(ctx.panel.thread);
      ctx.setToast(t('toast.bot_stop'));
    } else if (!pending) ctx.setToast(wordFailure('fail.bot', { code: 'not_waiting' }), 6000);
    else {
      await ctx.bots.decide(pending.id, action === 'approve' ? 'allow' : 'deny');
      ctx.setToast(t(action === 'approve' ? 'toast.bot_approve' : 'toast.bot_veto'));
    }
  } catch (err) { ctx.setToast(wordFailure('fail.bot', ofBot(ctx, err)), 6000); }
}
