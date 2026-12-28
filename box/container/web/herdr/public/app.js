// Web Studio composition root: wires all ES modules under ./app/, layout controls, shortcuts, gestures, and events WebSocket.

import { t, errorText } from './app/i18n.js';
import { getActiveSessionId, initActiveSessionId, cycleSysopSession } from './app/sysop-sessions.js';
import {
  STUDIO_CLIENT_ID,
  dom,
  state,
  registerActions,
  actions,
  activeSession,
  dismissBoot,
  refreshAgentRegistry,
} from './app/state.js';
import { uiScale } from './app/ui-scale.js';
import { initChat } from './app/chat.js';
import { viewFollowing, viewOf, viewUp, viewsRowsChanged } from './app/tab-views.js';
import { initConnectionCard, noteTypingHeld, restartConnClock, setConnProbe, syncConnection } from './app/connection.js';
import { boxFetch, boxNow, cancelBoxCalls, initBoxCalls, noteBoxHeard, retryBoxCalls } from './app/box-call.js';
import {
  THEMES,
  THEME_KEYS,
  savedTheme,
  adjustFontOffset,
  applyTheme,
} from './app/themes.js';
import {
  showTermToast,
  requestTab,
  onOpenUrlEvent,
  startInlineRename,
  closeCardMenu,
  initUiChrome,
  closePopover,
} from './app/ui-chrome.js';
import {
  getFileViewer,
  closeFileDrawer,
  initFilePreview,
  terminalCwdFor,
  openFilePreview,
  openFileDrawerInline,
  openLogInDrawer,
  openDiffInDrawer,
} from './app/file-preview.js';
import { attachTouchScroll } from './app/touch-scroll.js';
import { attachTerminalTap } from './app/terminal-tap.js';
import {
  syncJumpLive,
  syncStageLoader,
  beginResizeCycle,
  fitAndResize,
  scheduleFit,
  syncMobileKeys,
  syncViewport,
  focusTerminalIfDesktop,
  sendPtyInput,
  disposeSession,
  connectPty,
  ensureConnectionsAlive,
  openSessionSocket,
  probeTerminal,
  initTerminal,
  eventsRetryDelay,
  pasteFromClipboard,
  jumpToLive,
} from './app/terminal.js';
import { attachLongPress, onTabSwitched as termSelectTabSwitched } from './app/term-select.js';
import { openNewAgentPopover } from './app/new-agent.js';
import {
  openCollisionPopover,
  openWorktreePopover,
  openPendingWorktreesPopover,
  requestCloseTab,
} from './app/worktrees.js';
import { initTabs, renderTabs as renderTabCards, goToNextAttention, revealTab, wakeAll, openMobileSessionSheet, drawerOpening } from './app/tabs.js';
import { layoutPending, skippedRemoteLayout } from './app/sidebar-layout.js';
import { initAskBar, renderAskBar, toggleHistory as toggleAskHistory } from './app/ask-bar.js';
import { tabState, tabTitleParts, tabAgentKind } from './app/icons.js';
import { createDocTitle } from './app/doc-title.js';
import {
  getLastCtxTabsKey,
  ctxSessionFor,
  ctxRepoForGroup,
  makeNewAgentCtxRow,
  ctxSessionWhy,
  makeCtxChip,
  openSessionContextPopover,
  renderTopbarCtx,
  makeRepoCtxPill,
  initSysopContext,
} from './app/sysop-context.js';
import {
  setSysopView,
  showSysopEvents,
  toggleSysopNow,
  initSysopEvents,
} from './app/sysop-events.js';
import {
  getKnownTab,
  rememberTabs,
  tabChip,
  onSysopEvents,
  stopSysop,
  composerEscape,
  renderSysop,
  showVoiceNote,
  clearOpenTurnActions,
  initSysopChat,
} from './app/sysop-chat.js';
import {
  SYSOP_DEFAULT_WIDTH,
  clampSysopWidth,
  readSavedSysopWidth,
  saveSysopWidth,
} from './app/sysop-layout.js';
import { initVoice } from './app/voice.js';
import { initSysopZoom } from './app/sysop-zoom.js';
import { initCommandPalette, isPaletteKey, openCommandPalette, toggleCommandPalette, parkTab } from './app/palette.js';
import { matchShortcut } from './app/shortcuts.js';
import { maybeStartTour } from './app/tour.js';
import { fetchAgentAuth, openAgentAuthSheet, openAgentConnect, disconnectAgentAuth, maybeOpenAgentAuth, isAgentAuthOpen } from './app/agent-auth.js';
import { composerSender } from './app/composer-send.js';
import { initPagePanel, resumePreview, openPanel, closePanel, togglePanel, panelEscape } from './app/page-panel.js';
import { bindLinkClicks } from './app/link-router.js';
import { initStudioDock } from './app/studio-dock.js';
import { initBoxUpdate } from './app/box-update.js';
import { initStorageNotice } from './app/storage-notice.js';
import { followsActive } from './app/follow-tab.js';
import { backgroundUrl, inputGap, watchInput } from './app/background.js';
import { CONNECT_MS, createConnProbe, inputWorthAProbe } from './app/conn-probe.js';
import { openDialog, closeDialog, initClosedDialog } from './app/dialog-focus.js';
import { agentLocale, reportBrowserLanguage } from './app/language.js';
import { openSysopConnect, isSysopConnectOpen } from './app/sysop-connect.js';
import {
  openSettings,
  closeSettings,
  toggleSettings,
  initSettings,
  renderSettingsBody,
  showSaving,
} from './app/settings.js';

// The page title follows the active tab and the agents that need you (app/doc-title.js): every redraw of the tabs asks for it, and
// it is written at most once a second
const scheduleDocTitle = createDocTitle(
  () => ({ terminals: state.terminals, activeId: state.activeId }),
  { tabState, tabName: (tab) => tabTitleParts(tab).title, isAgent: (tab) => Boolean(tabAgentKind(tab)), tr: t },
);
function renderTabs(force = false) {
  renderTabCards(force);
  scheduleDocTitle();
}

const {
  appEl,
  sidebarPendingWtEl,
  btnNewAgent,
  topbarWtBtnEl,
  mobileWtBtnEl,
  popoverBackdropEl,
  popoverEl,
  mobileSwitcherBtn,
  mobileSessionBtn,
  sessionsSheetEl,
  sessionsSheetHandleEl,
  sessionsSheetHeadEl,
  btnSessionsClose,
  btnMobileNewAgent,
  btnMobileNewShell,
  mobileSysopBtn,
  btnMobileKeys,
  btnSheetSend,
  btnToggleSysop,
  sysopFeedEl,
  btnSysopStop,
  btnSysopNew,
  btnMobileLiveStop,
  btnMobileDockStop,
  goalInputEl,
  termWrapEl,
  composerEl,
  sheetBackdropEl,
  sheetHandleEl,
  sysopPanelEl,
  sysopResizerEl,
  sysopResizerReadoutEl,
  btnSysopFocus,
  btnSysopSidebarOpen,
  btnSendGoal,
  touchKeysEl,
} = dom;

// ---- Global Keyboard Shortcuts --------------------------------------------------------------
// The Alt keys and their actions are the table of app/shortcuts.js (also the cheat sheet, the status hint and the tooltips).
function matchAltShortcut(e) {
  return matchShortcut(e);
}

function runAltShortcut(sc) {
  if (!sc) return;
  if (sc.action === 'settings') { toggleSettings(); return; }
  if (state.settingsOpen) return;
  if (sc.action === 'panel') { togglePanel(sc.name); return; }
  if (sc.action === 'palette') { toggleCommandPalette(); return; }
  if (sc.action === 'tab') {
    // the Nth tab as the sidebar shows them (its order is the user's: sidebar-order.js)
    const order = state.visualOrder.length ? state.visualOrder : state.terminals.map((x) => x.address);
    const addr = order[sc.idx];
    if (addr && state.terminals.some((x) => x.address === addr)) {
      exitSysopFocus();
      revealTab(addr); // its group opens if it was collapsed, its card opens if the user folded it
      if (state.activeId !== addr) connectPty(addr);
      else focusTerminalIfDesktop();
    }
    return;
  }
  if (sc.action === 'attention') { goToNextAttention(); return; }
  if (sc.action === 'wake') { wakeAll(); return; }
  if (sc.action === 'new-shell') { spawnTab('shell'); return; }
  if (sc.action === 'new-agent') { openNewAgentPopover(false, '', { showProjectPicker: true }); return; }
  if (sc.action === 'rename') { if (state.activeId) startInlineRename(state.activeId); return; }
  if (sc.action === 'sysop') { toggleDesktopSysop(); return; }
  if (sc.action === 'sysop-focus') { toggleDesktopSysopFocus(); return; }
  if (sc.action === 'sysop-now') { toggleSysopNow(); return; }
  if (sc.action === 'sysop-reset-width') { resetDesktopSysopWidth(); return; }
  if (sc.action === 'sidebar') { toggleSidebar(); return; }
  if (sc.action === 'prompts') { toggleAskHistory(); return; }
  if (sc.action === 'goal') {
    if (window.innerWidth > 860 && appEl.dataset.sysopOpen !== '1') toggleDesktopSysop();
    else if (window.innerWidth <= 860) setMobileSysop(true);
    goalInputEl.focus();
    return;
  }
  if (sc.action === 'theme') {
    const idx = THEME_KEYS.indexOf(state.currentThemeKey);
    applyTheme(THEME_KEYS[(idx + 1) % THEME_KEYS.length], true);
    focusTerminalIfDesktop();
    return;
  }
  if (sc.action === 'font') {
    adjustFontOffset(sc.delta);
  }
}

function isRealFormField(el) {
  if (!el || !el.tagName) return false;
  if (el.dataset && el.dataset.chatInput) return false; // the composer of a chat is to its tab what the terminal is: Alt+keys work in it
  if (el.tagName === 'TEXTAREA') return !el.classList?.contains('xterm-helper-textarea');
  return el.tagName === 'INPUT' || el.tagName === 'SELECT';
}

window.addEventListener('keydown', (e) => {
  // Sysop › Connect and Connect Agents keep their own keys (Esc closes them): nothing under them acts on them
  if (isSysopConnectOpen() || isAgentAuthOpen()) return;
  if (state.pagePanel) {
    const sc = e.altKey && !e.ctrlKey && !e.metaKey ? matchAltShortcut(e) : null;
    if (e.key === 'Escape') {
      e.preventDefault();
      e.stopPropagation();
      panelEscape();
    } else if (sc && sc.action === 'panel') {
      e.preventDefault();
      e.stopPropagation();
      togglePanel(sc.name);
    }
    return;
  }
  if (state.fileDrawerOpen) {
    const viewer = getFileViewer();
    if (e.key === 'Escape') {
      e.preventDefault();
      e.stopPropagation();
      // Esc leaves the viewer's full screen first, then closes the drawer
      if (viewer && viewer.isFocused()) viewer.setFocus(false);
      else closeFileDrawer();
      return;
    }
    if (viewer) viewer.handleKey(e);
    return;
  }
  if (state.popoverOpen) {
    if (e.key === 'Escape') {
      e.preventDefault();
      e.stopPropagation();
      closePopover();
      return;
    }
    if (state.popoverKeyHandler && state.popoverKeyHandler(e) === true) {
      return;
    }
    return;
  }
  if (state.settingsOpen) {
    if (e.key === 'Escape') {
      e.preventDefault();
      e.stopPropagation();
      // a menu open inside Settings (the Box card's ⋯) closes first; the next Esc closes Settings
      if (typeof actions.settingsEscape === 'function' && actions.settingsEscape()) return;
      closeSettings();
      return;
    }
    if (e.altKey && !e.ctrlKey && !e.metaKey) {
      const sc = matchAltShortcut(e);
      if (sc && sc.action === 'settings') {
        e.preventDefault();
        e.stopPropagation();
        closeSettings();
      }
    }
    return;
  }

  // Ctrl/Cmd+K: the command palette (app/palette.js), from anywhere but a terminal's Ctrl+K (the shell's kill-line)
  if (isPaletteKey(e)) {
    e.preventDefault();
    e.stopPropagation();
    openCommandPalette();
    return;
  }

  const inUiField = isRealFormField(e.target);
  if (e.altKey && !e.ctrlKey && !e.metaKey) {
    if (inUiField) return;
    const sc = matchAltShortcut(e);
    if (sc) {
      e.preventDefault();
      e.stopPropagation();
      runAltShortcut(sc);
    }
    return;
  }

  // Gentle focus-rescue on desktop: if focus slipped to document.body (e.g. clicked empty chrome),
  // rescue regular typing straight back into the terminal without losing the keystroke.
  if (window.innerWidth > 860 && !inUiField && !e.metaKey && !e.altKey && document.activeElement === document.body) {
    if (e.ctrlKey && (e.key.toLowerCase() === 'c' || e.key.toLowerCase() === 'v')) return;
    if (e.key.length === 1 || e.key === 'Enter' || e.key === 'Backspace') {
      const sess = activeSession();
      const view = viewUp();
      if (view) view.focus(); else if (sess) sess.term.focus();
    }
  }
}, true);

// ---- Gateway Events WebSocket & Core Actions ------------------------------------------------
// A socket that closes is opened again by a timer: after 1.2 s, then twice as long each time it fails, up to a minute
// (eventsRetryDelay). That reopen is a background request (app/background.js), so a host's front door does not wake a sleeping VM
// for it, and its presence says "still here", not "changed now" (a foreground that comes back by itself is not a person). The page
// loading, the tab showing again, the window's focus, a key or a click open it at once, without the mark.
let eventsRetryTimer = null;
let eventsFailures = 0;

// Back to the page (shown, focused, or a key or a click after a quiet spell): a ping on the events socket, and the connection
// card if none comes (app/conn-probe.js, app/connection.js). No answer in GIVE_UP_MS: that socket is let go, without waiting for its
// close, and a new one opens. The active terminal's socket is asked too (terminal.js probeTerminal).
const connProbe = createConnProbe({
  socket: () => state.eventsWs,
  onStart: (at) => setConnProbe(at),
  onEnd: () => setConnProbe(null),
  onGiveUp: (ws) => {
    if (state.eventsWs !== ws) return;
    letEventsGo();
    eventsFailures = 0;
    connectEvents();
  },
});
// Lets the events socket go without waiting for its close (one that hangs may take minutes to say it)
function letEventsGo() {
  const ws = state.eventsWs;
  if (!ws) return;
  ws.onopen = null;
  ws.onclose = null;
  ws.onmessage = null;
  try { ws.close(); } catch (_) {}
  state.eventsWs = null;
  state.eventsConnected = false;
  syncConnection();
}
function probeConnection() {
  connProbe.probe();
  probeTerminal();
}
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') probeConnection(); });
window.addEventListener('focus', probeConnection);
watchInput(() => { if (inputWorthAProbe(inputGap())) probeConnection(); });
function connectEvents({ background = false } = {}) {
  if (eventsRetryTimer) { clearTimeout(eventsRetryTimer); eventsRetryTimer = null; }
  if (state.eventsWs && (state.eventsWs.readyState === 0 || state.eventsWs.readyState === 1)) return;
  const proto = location.protocol === 'https:' ? 'wss:' : 'ws:';
  const url = `${proto}//${location.host}/ws/events?clientId=${encodeURIComponent(STUDIO_CLIENT_ID)}`;
  const ws = new WebSocket(background ? backgroundUrl(url) : url);
  state.eventsWs = ws;
  // one that never opens is taken as closed: the browser alone would wait for minutes
  const opening = setTimeout(() => {
    if (state.eventsWs !== ws || ws.readyState !== 0) return;
    const lost = ws.onclose;
    ws.onclose = null;
    try { ws.close(); } catch (_) {}
    lost.call(ws);
  }, CONNECT_MS);

  ws.onopen = () => {
    clearTimeout(opening);
    if (state.eventsWs !== ws) return;
    probeTerminal();   // what cut the events socket may have cut the terminal's too, without a word
    eventsFailures = 0;
    state.eventsConnected = true;
    syncConnection();
    if (document.visibilityState === 'visible') {
      const payload = { type: 'presence', state: 'foreground' };
      if (state.activeId) payload.agent_id = state.activeId;
      if (background) payload.quiet = true;
      try { ws.send(JSON.stringify(payload)); } catch (_) {}
    }
  };
  ws.onclose = () => {
    clearTimeout(opening);
    if (state.eventsWs !== ws) return;
    connProbe.drop();
    state.eventsWs = null;
    state.eventsConnected = false;
    syncConnection();
    eventsRetryTimer = setTimeout(() => connectEvents({ background: true }), eventsRetryDelay(eventsFailures));
    eventsFailures += 1;
  };
  ws.onmessage = (ev) => {
    if (state.eventsWs !== ws) return;
    noteBoxHeard();
    connProbe.heard();   // any message: the box answers (app/conn-probe.js)
    let msg;
    try { msg = JSON.parse(ev.data); } catch (_) { return; }
    if (msg && msg.type === 'pong') return;
    if (msg && msg.type === 'sysop_events') { onSysopEvents(msg); return; }
    if (msg && msg.type === 'open_url') { onOpenUrlEvent(msg.url); return; }
    // A notice from the box (the outcome of a Commit & merge, worktree-ops.mjs)
    if (msg && msg.type === 'toast') { if (typeof msg.message === 'string') showTermToast(msg.message, msg.kind === 'error' ? 'error' : 'ok', 4200); return; }
    // swarmbox-open <file>: the file in the drawer of the Studio (the same viewer a click on a path opens)
    if (msg && msg.type === 'open_file') { if (typeof msg.path === 'string' && msg.path.startsWith('/') && document.visibilityState !== 'hidden') openFilePreview(msg.path, {}); return; }
    if (msg.theme && THEMES[msg.theme] && msg.theme !== state.currentThemeKey) {
      applyTheme(msg.theme, false);
    }
    if (Array.isArray(msg.pins)) state.pins = msg.pins;
    if (Array.isArray(msg.worktrees)) state.pendingWorktrees = msg.worktrees;
    if (msg.repo_statuses && typeof msg.repo_statuses === 'object') state.repoStatuses = msg.repo_statuses;
    if (msg.worktree_prefs && typeof msg.worktree_prefs === 'object') state.worktreePrefs = msg.worktree_prefs;
    if (msg.session_prefs && typeof msg.session_prefs === 'object') state.sessionPrefs = msg.session_prefs;
    if (msg.summaries && typeof msg.summaries === 'object') state.summaries = msg.summaries;
    if (msg.sentinel && typeof msg.sentinel === 'object') state.sentinel = msg.sentinel;
    if (msg.stuck && typeof msg.stuck === 'object') state.stuck = msg.stuck;
    if (msg.prompts && typeof msg.prompts === 'object') { state.prompts = msg.prompts; renderAskBar(); }
    // the agent list's order (a move on another page comes as a `layout` message) and the quiet agents' last answers
    // (not while a change of this page is on its way: its answer is newer than this)
    if (msg.layout && typeof msg.layout === 'object' && !layoutPending()) {
      const changed = JSON.stringify(msg.layout) !== JSON.stringify(state.layout);
      state.layout = msg.layout;
      if (changed && msg.type === 'layout') renderTabs();
    } else if (msg.layout && msg.type === 'layout') skippedRemoteLayout();
    if (msg.replies && typeof msg.replies === 'object') state.replies = msg.replies;
    if (typeof msg.stuck_minutes === 'number') state.stuckMinutes = msg.stuck_minutes;
    if (msg.stack_loading && typeof msg.stack_loading === 'object') {
      const k = JSON.stringify(msg.stack_loading);
      if (k !== JSON.stringify(state.stackLoading)) {
        state.stackLoading = msg.stack_loading;
        syncStageLoader();
        renderTabs();
      }
    }
    if (Array.isArray(msg.installed_agents)) {
      state.installedAgents = msg.installed_agents;
      // an agent addon installed since the page loaded: fetch the registry again (its name, colour, icon)
      if (state.installedAgents.some((a) => a && a.id && !state.agentReg.byId.has(a.id))) {
        refreshAgentRegistry().then(() => renderTabs(true));
      }
    }
    if (typeof msg.home === 'string' && msg.home) state.serverHomeDir = msg.home;
    if (typeof msg.chat === 'boolean') state.chatOn = msg.chat;
    if (Array.isArray(msg.terminals)) {
      state.terminals = msg.terminals;
      rememberTabs();
      const liveAddrs = new Set(state.terminals.map((t) => t.address));
      for (const addr of Array.from(state.tabSessions.keys())) {
        if (!liveAddrs.has(addr)) disposeSession(addr);
      }
      viewsRowsChanged();
      const view = viewUp();
      if (view && view.away()) {
        renderTabs(); // its tabs are not gone: it stays on the screen until they are back
      } else if (!state.activeId || !liveAddrs.has(state.activeId)) {
        // a conversation that went from the Chat to a terminal, or back, stays on the screen
        const preferred = viewFollowing(state.activeId) || (msg.active && liveAddrs.has(msg.active)
          ? msg.active
          : state.terminals[0] && state.terminals[0].address);
        if (preferred) connectPty(preferred, { passive: document.visibilityState === 'hidden' });
        else { state.activeId = null; state.ptyConnected = false; syncConnection(); renderTabs(); dismissBoot(); }
      } else {
        // If events reconnected after a brief blip and the active PTY socket died, heal it automatically
        const sess = activeSession();
        if (viewOf(state.activeId)) {
          if (!view) connectPty(state.activeId, { silent: true, passive: true }); // a view heals its own connection
          renderTabs();
        } else if (!sess || !sess.ws || sess.ws.readyState === 2 || sess.ws.readyState === 3) {
          // as a reconnect, not a switch (connectPty): nobody chose this tab now, so it takes neither the size nor the active tab
          // from the page in use (a phone that wakes pulled every other page to its tab)
          if (sess) ensureConnectionsAlive();
          else connectPty(state.activeId, { silent: true, passive: true });
          renderTabs();
        } else {
          renderTabs();
        }
      }
    }
    // The active tab moved elsewhere: the page follows it, unless another page moved it while the person types here (app/follow-tab.js)
    if (typeof msg.active === 'string' && msg.active) {
      const follow = followsActive({
        active: msg.active,
        by: typeof msg.active_by === 'string' ? msg.active_by : '',
        last: state.lastServerActive,
        activeId: state.activeId,
        known: state.terminals.some((t) => t.address === msg.active),
        writing: Boolean(document.activeElement?.matches('[data-chat-input]') && document.activeElement.value.trim()),
        switchedMs: state.lastLocalTabSwitchMs,
        typedMs: state.lastTerminalKeyMs,
      });
      state.lastServerActive = msg.active;
      if (follow) connectPty(msg.active, { passive: true });
    }
    if (msg.sysop) renderSysop(msg.sysop);
  };
}

async function spawnTab(preset, opts = {}) {
  const payload = { preset };
  if (opts.cwd) {
    payload.cwd = opts.cwd;
  } else if (preset === 'agent') {
    const cur = state.terminals.find((t) => t.address === state.activeId);
    const curCwd = (cur && cur.foreground && cur.foreground.cwd) || (cur && cur.cwd) || '';
    if (curCwd && curCwd.startsWith('/')) payload.cwd = curCwd;
  }
  if (opts.agent) payload.agent = opts.agent;
  if (opts.worktree_choice) payload.worktree_choice = opts.worktree_choice;
  if (opts.context === false) payload.context = false;
  if (opts.view === 'chat') payload.view = 'chat';
  if (opts.resume_id) payload.resume_id = opts.resume_id;

  const res = await requestTab(payload);
  if (!res) return;
  const { data } = res;
  if (res.status === 409) {
    openCollisionPopover({
      kind: 'tab',
      preset,
      agent: data.agent || opts.agent,
      cwd: data.cwd || payload.cwd,
      collision: data.collision,
      context: payload.context,
      view: payload.view,
    });
    return;
  }
  const addr = (data.terminal && data.terminal.address) || data.address;
  if (addr) setTimeout(() => connectPty(addr), 100);
  if (data.worktree) {
    const dirty = Boolean(data.worktree.uncommitted_in_source);
    showTermToast(t(dirty ? 'chrome.isolated_worktree_dirty' : 'chrome.isolated_worktree', { branch: data.worktree.branch }), dirty ? 'warn' : 'ok', 5000);
  }
}

// POST the goal: { ok } when the Sysop took it, else { ok: false, reason } in the page's words
async function postGoal(goal, opts = {}) {
  const payload = { goal, terminal: state.activeId };
  if (opts && typeof opts === 'object') {
    if (opts.source) payload.source = String(opts.source);
    if (opts.label) payload.label = String(opts.label);
    const lang = opts.lang !== undefined
      ? opts.lang
      : (payload.source === 'ui' ? (agentLocale() || (typeof navigator !== 'undefined' ? navigator.language || '' : '')) : '');
    if (lang) payload.lang = String(lang);
  }
  // a goal sent again from its lost turn (sysop-chat.js) goes to that turn's session, even if another one is open now
  const sid = opts && opts.session ? String(opts.session) : getActiveSessionId();
  if (sid && sid !== 'default') payload.session = sid;
  const r = await boxFetch('/api/sysop/goal', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload),
  });
  if (!r.ok) {
    const data = await r.json().catch(() => ({}));
    return { ok: false, reason: errorText(data, t('chrome.goal_unsent_status', { status: r.status })) };
  }
  return { ok: true };
}

// The composer's own send (app/composer-send.js): the text stays until the Sysop took it; a failure says why inline, with Retry
const goalUnsentEl = document.getElementById('goal-unsent');
const composerSend = composerSender({
  input: goalInputEl,
  line: goalUnsentEl,
  lineText: document.getElementById('goal-unsent-text'),
  buttons: () => [btnSendGoal, btnSheetSend, document.getElementById('goal-unsent-retry')],
  head: () => t('chrome.goal_unsent'),
  post: (goal) => postGoal(goal),
});

// true when the Sysop took the goal. Without text it sends the composer's (kept on a failure, with the inline line); a caller's
// text (voice, chips, worktrees, a lost turn's Send again) shows its failure as a note in the conversation. opts.session sends it
// to that session.
async function sendGoal(text, opts = {}) {
  if (text === undefined) {
    // the Sysop can't take a goal (down, not installed): the text stays in the composer, which says why (G30)
    if (state.sysopPanel && !state.sysopPanel.canSend) return false;
    if (composerSend.pending || !goalInputEl.value.trim()) return false;
    setSysopView('chat');
    showSysopReplyOnMobile();
    const ok = await composerSend.send();
    syncSendReady();
    autosizeGoalInput();
    return ok;
  }
  const goal = String(text).trim();
  if (!goal) return false;
  setSysopView('chat');
  showSysopReplyOnMobile();
  const r = await postGoal(goal, opts);
  if (!r.ok) showVoiceNote(r.reason, 'error', 6000);
  return r.ok;
}

// a lost turn's Edit (sysop-chat.js) put its words in the composer: the page catches up as if they were typed
function composerFilled() {
  setSysopView('chat');
  showSysopReplyOnMobile();
  composerSend.edited();
  syncSendReady();
  autosizeGoalInput();
}

async function handleApproval(decision) {
  if (!state.currentApproval) return;
  const route = decision === 'allow' ? '/api/sysop/approve' : '/api/sysop/veto';
  const payload = state.currentApproval.id ? { id: state.currentApproval.id } : {};
  const sid = getActiveSessionId();
  if (sid && sid !== 'default') payload.session = sid;
  // without its id a late answer could go to another question: now or not at all
  const r = await (payload.id ? boxFetch : boxNow)(route, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) });
  if (!r.ok) showTermToast(errorText(await r.json().catch(() => ({})), t('sysop.answer_not_waiting')), 'error', 4000);
}

// ---- Layout Controls ----------------------------------------------------------------------
// Responsive default: keep Sysop closed on narrower desktop/laptop widths (< 1360px) so the
// terminal gets full room; open automatically on wide screens unless user manually toggled it.
// Persist explicit desktop panel visibility across reloads so refresh keeps exact PTY width.
const SYSOP_WIDE_PX = 1360;
const SIDEBAR_OPEN_KEY = 'swarmbox-herdr-sidebar-open';
const SYSOP_OPEN_KEY = 'swarmbox-herdr-sysop-open';
let sysopUserToggled = false;
let sysopPreferredWidth = SYSOP_DEFAULT_WIDTH;

function applySysopWidthCss(width) {
  // the panel grows with the interface until a person drags it to a width of their own
  const scale = uiScale();
  const clamped = clampSysopWidth(width === SYSOP_DEFAULT_WIDTH ? width * scale : width, window.innerWidth, appEl.dataset.sidebarOpen === '1', scale);
  appEl.style.setProperty('--sysop-w', `${clamped}px`);
  if (sysopResizerReadoutEl) sysopResizerReadoutEl.textContent = `${clamped}px`;
  return clamped;
}

function syncSysopFocusButton() {
  if (!btnSysopFocus) return;
  const focused = appEl.dataset.sysopFocus === '1';
  btnSysopFocus.setAttribute('aria-pressed', focused ? 'true' : 'false');
  const titleKey = focused ? 'page.restore_sysop_title' : 'page.focus_sysop_title';
  const labelKey = focused ? 'page.restore_sysop' : 'page.focus_sysop';
  btnSysopFocus.dataset.i18nTitle = titleKey;
  btnSysopFocus.dataset.i18nAriaLabel = labelKey;
  btnSysopFocus.title = t(titleKey);
  btnSysopFocus.setAttribute('aria-label', t(labelKey));
}

(() => {
  try {
    const savedSb = localStorage.getItem(SIDEBAR_OPEN_KEY);
    if (savedSb === '0' || savedSb === '1') {
      appEl.dataset.sidebarOpen = savedSb;
    }
    const savedSys = localStorage.getItem(SYSOP_OPEN_KEY);
    if (savedSys === '0' || savedSys === '1') {
      sysopUserToggled = true;
      appEl.dataset.sysopOpen = savedSys;
      if (btnToggleSysop) btnToggleSysop.dataset.on = savedSys;
    }
    const savedW = readSavedSysopWidth(localStorage);
    if (savedW != null) sysopPreferredWidth = savedW;
  } catch (_) {}
  applySysopWidthCss(sysopPreferredWidth);
  syncSysopFocusButton();
})();

function applyResponsiveSysopDefault() {
  if (sysopUserToggled || window.innerWidth <= 860) return;
  const want = window.innerWidth >= SYSOP_WIDE_PX ? '1' : '0';
  if (appEl.dataset.sysopOpen !== want) {
    appEl.dataset.sysopOpen = want;
    btnToggleSysop.dataset.on = want;
  }
}
applyResponsiveSysopDefault();
window.addEventListener('resize', () => {
  const before = appEl.dataset.sysopOpen;
  applyResponsiveSysopDefault();
  if (window.innerWidth <= 860 && appEl.dataset.sysopFocus === '1') {
    appEl.dataset.sysopFocus = '0';
    syncSysopFocusButton();
  }
  applySysopWidthCss(sysopPreferredWidth);
  if (appEl.dataset.sysopOpen !== before) scheduleFit();
});

function applyDesktopPanelToggle(applyDomChange, { focusTerminal = true } = {}) {
  const active = activeSession();
  const canMask = Boolean(
    active &&
    !active.hydrating &&
    window.innerWidth > 860 &&
    active.ws &&
    active.ws.readyState === 1
  );
  if (canMask) {
    // Instant 0ms SwarmBox stage loader BEFORE changing grid columns so zero stale-width frames paint
    beginResizeCycle(active);
  }
  applyDomChange();
  if (canMask) {
    // Synchronously lay out & dispatch resize on the exact same click tick (zero 1-frame gap)
    void termWrapEl.offsetWidth;
    fitAndResize();
  } else {
    scheduleFit();
  }
  if (focusTerminal) requestAnimationFrame(focusTerminalIfDesktop);
}

function setDesktopSidebar(open) {
  const next = open ? '1' : '0';
  if (appEl.dataset.sidebarOpen === next) {
    if (appEl.dataset.sysopFocus !== '1') requestAnimationFrame(focusTerminalIfDesktop);
    return;
  }
  try { localStorage.setItem(SIDEBAR_OPEN_KEY, next); } catch (_) {}
  if (appEl.dataset.sysopFocus === '1') {
    appEl.dataset.sidebarOpen = next;
    applySysopWidthCss(sysopPreferredWidth);
    return;
  }
  applyDesktopPanelToggle(() => {
    appEl.dataset.sidebarOpen = next;
    applySysopWidthCss(sysopPreferredWidth);
  });
}

function toggleSidebar() {
  setDesktopSidebar(appEl.dataset.sidebarOpen !== '1');
}

function setDesktopSysop(open) {
  sysopUserToggled = true;
  const next = open ? '1' : '0';
  if (appEl.dataset.sysopOpen === next) {
    if (appEl.dataset.sysopFocus !== '1') requestAnimationFrame(focusTerminalIfDesktop);
    return;
  }
  try { localStorage.setItem(SYSOP_OPEN_KEY, next); } catch (_) {}
  applyDesktopPanelToggle(() => {
    appEl.dataset.sysopOpen = next;
    if (!open) appEl.dataset.sysopFocus = '0';
    btnToggleSysop.dataset.on = next;
    syncSysopFocusButton();
  });
}

function toggleDesktopSysop() {
  setDesktopSysop(appEl.dataset.sysopOpen !== '1');
}

function setDesktopSysopFocus(focused) {
  if (window.innerWidth <= 860) return;
  const next = focused ? '1' : '0';
  if (appEl.dataset.sysopFocus === next && (!focused || appEl.dataset.sysopOpen === '1')) {
    if (focused && goalInputEl) goalInputEl.focus();
    return;
  }
  if (focused) {
    sysopUserToggled = true;
    try { localStorage.setItem(SYSOP_OPEN_KEY, '1'); } catch (_) {}
    appEl.dataset.sysopOpen = '1';
    if (btnToggleSysop) btnToggleSysop.dataset.on = '1';
    appEl.dataset.sysopFocus = '1';
    syncSysopFocusButton();
    if (goalInputEl) requestAnimationFrame(() => goalInputEl.focus());
    return;
  }
  applyDesktopPanelToggle(() => {
    appEl.dataset.sysopFocus = '0';
    applySysopWidthCss(sysopPreferredWidth);
    syncSysopFocusButton();
  });
}

function toggleDesktopSysopFocus() {
  setDesktopSysopFocus(appEl.dataset.sysopFocus !== '1');
}

function exitSysopFocus() {
  if (appEl.dataset.sysopFocus === '1') setDesktopSysopFocus(false);
}

function resetDesktopSysopWidth() {
  if (window.innerWidth <= 860) return;
  sysopPreferredWidth = SYSOP_DEFAULT_WIDTH;
  saveSysopWidth(localStorage, sysopPreferredWidth);
  if (appEl.dataset.sysopFocus === '1') {
    applySysopWidthCss(sysopPreferredWidth);
    return;
  }
  applyDesktopPanelToggle(() => {
    applySysopWidthCss(sysopPreferredWidth);
  }, { focusTerminal: false });
}

function setMobileSessions(open) {
  const val = open ? '1' : '0';
  if (open && appEl.dataset.mobileSysop === '1') setMobileSysop(false);
  if (!open) closeCardMenu();
  const was = appEl.dataset.mobileSessions === '1';
  if (open && !was) drawerOpening();
  appEl.dataset.mobileSessions = val;
  if (mobileSwitcherBtn) mobileSwitcherBtn.setAttribute('aria-expanded', open ? 'true' : 'false');
  // focus on the sheet's title when it opens, back to the switcher when it closes; closed, inert and hidden after its slide
  if (open && !was) openDialog(sessionsSheetEl, { initial: () => document.getElementById('sessions-sheet-title') });
  else if (!open && was) closeDialog(sessionsSheetEl, { hideAfter: 280 });
}

function setMobileSysop(open) {
  const val = open ? '1' : '0';
  if (open && appEl.dataset.mobileSessions === '1') setMobileSessions(false);
  appEl.dataset.mobileSysop = val;
  if (mobileSysopBtn) mobileSysopBtn.dataset.on = val;
  if (!open && document.activeElement === goalInputEl) goalInputEl.blur();
  syncMobileKeys();
  if (open) requestAnimationFrame(() => { sysopFeedEl.scrollTop = sysopFeedEl.scrollHeight; });
  requestAnimationFrame(scheduleFit);
}

// Mobile V5: Terminal dock keeps [Sysop ⌃] + [Speak] (unmistakably Sysop, never confused with the
// active agent prompt); pulling Sysop up covers the dock to bottom: 0 with a WhatsApp-style composer.
const mobileMq = window.matchMedia('(max-width: 860px)');
function isMobileLayout() { return mobileMq.matches; }
function autosizeGoalInput() {
  if (!isMobileLayout()) { goalInputEl.style.height = ''; return; }
  goalInputEl.style.height = 'auto';
  goalInputEl.style.height = `${Math.min(goalInputEl.scrollHeight, 108)}px`;
}
function syncComposerLayout() {
  goalInputEl.rows = isMobileLayout() ? 1 : 2;
  autosizeGoalInput();
  syncMobileKeys();
}
// On mobile a goal sent by text or voice opens the sheet in full; the keyboard drops.
function showSysopReplyOnMobile() {
  if (!isMobileLayout()) return;
  if (document.activeElement === goalInputEl) goalInputEl.blur();
  setMobileSysop(true);
}

// askSysop(text): the user tapped an "Ask sysop" action (a stuck card): open the sysop's chat with `text` in the composer, for the
// user to read, change and send. Nothing is sent, and no tab is switched. A draft already there is kept, the text goes under it.
function askSysop(text) {
  if (isMobileLayout()) setMobileSysop(true);
  else if (appEl.dataset.sysopOpen !== '1') setDesktopSysop(true);
  setSysopView('chat');
  const draft = goalInputEl.value.trim();
  goalInputEl.value = draft && draft !== text ? `${draft}\n${text}` : text;
  goalInputEl.dispatchEvent(new Event('input', { bubbles: true }));
  // after the panel's own focus hand-off (a frame later), so the composer keeps it
  requestAnimationFrame(() => {
    if (goalInputEl.disabled) return;
    goalInputEl.focus({ preventScroll: true });
    goalInputEl.setSelectionRange(goalInputEl.value.length, goalInputEl.value.length);
  });
}

document.getElementById('btn-connect-agents')?.addEventListener('click', () => { openAgentAuthSheet(); });

// ---- Register Cross-Module Actions (strict DAG wiring) -------------------------------------
registerActions({
  askSysop,
  openSysopConnect,
  openAgentAuthSheet,
  openAgentConnect,
  disconnectAgentAuth,
  fetchAgentAuth,
  // the sysop's or agent's login changed (Connect, Disconnect): Settings says it at once
  loginChanged: () => { fetchAgentAuth(); if (state.settingsOpen) renderSettingsBody(); },
  closeFileDrawer,
  closePanel,
  openPanel,
  maybeStartTour: () => {
    fetchAgentAuth();
    const started = maybeStartTour({
      onClose: () => { maybeOpenAgentAuth({ afterTour: true }); },
    });
    if (!started) maybeOpenAgentAuth({ afterTour: false });
  },
  connectEvents,
  probeConnection,
  connectPty,
  ctxRepoForGroup,
  ctxSessionFor,
  ctxSessionWhy,
  fitAndResize,
  focusTerminalIfDesktop,
  jumpToLive,
  revealTab,
  getFileViewer,
  getKnownTab,
  getLastCtxTabsKey,
  isMobileLayout,
  isSysopShown: () => (isMobileLayout() ? appEl.dataset.mobileSysop === '1' : appEl.dataset.sysopOpen === '1'),
  makeCtxChip,
  makeNewAgentCtxRow,
  makeRepoCtxPill,
  matchAltShortcut,
  openDiffInDrawer,
  openFileDrawerInline,
  openFilePreview,
  openLogInDrawer,
  openPendingWorktreesPopover,
  openSessionContextPopover,
  openSettings,
  openWorktreePopover,
  parkTab,
  renderSettingsBody,
  renderTabs,
  renderTopbarCtx,
  requestCloseTab,
  sendGoal,
  composerFilled,
  sendPtyInput,
  setDesktopSidebar,
  setDesktopSysop,
  setDesktopSysopFocus,
  exitSysopFocus,
  resetDesktopSysopWidth,
  setMobileSessions,
  setMobileSysop,
  showSysopEvents,
  showSysopReplyOnMobile,
  spawnTab,
  syncJumpLive,
  syncStageLoader,
  tabChip,
  terminalCwdFor,
});

// ---- Initialize Modules & Bind Top-Level Chrome Controls -----------------------------------
setTimeout(dismissBoot, 4500);
applyTheme(savedTheme, false);
initUiChrome();
initFilePreview();
// the dialogs closed in the page's markup are inert from the start (none of their controls in the Tab order)
for (const id of ['settings-overlay', 'studio-popover-backdrop', 'page-panel-backdrop', 'file-drawer-backdrop', 'sessions-sheet']) {
  initClosedDialog(document.getElementById(id));
}
attachTouchScroll();
attachTerminalTap();
attachLongPress();
actions.termTabSwitched = termSelectTabSwitched;
initTerminal();
initTabs();
initAskBar();
initSysopContext();
initSysopEvents();
initSysopChat();
initSysopZoom(sysopFeedEl);
initCommandPalette({ runAltShortcut });
initPagePanel();
bindLinkClicks();
initStudioDock({ closeSheet: () => setMobileSessions(false) });
initVoice();
initSettings();
initBoxUpdate();
initStorageNotice();
resumePreview();

syncComposerLayout();
if (mobileMq.addEventListener) mobileMq.addEventListener('change', () => { syncComposerLayout(); scheduleFit(); });
goalInputEl.addEventListener('focus', () => syncViewport());
goalInputEl.addEventListener('blur', () => setTimeout(syncViewport, 60));

// Topbar minimalist keys toggle: pins/unpins Esc·Tab·^C·arrows cleanly without stealing focus.
if (btnMobileKeys) {
  btnMobileKeys.addEventListener('pointerdown', (e) => e.preventDefault());
  btnMobileKeys.addEventListener('mousedown', (e) => e.preventDefault());
  btnMobileKeys.addEventListener('click', () => {
    if (appEl.dataset.mobileSysop === '1') setMobileSysop(false);
    const currentlyShown = appEl.dataset.mobileKeys === '1';
    if (currentlyShown) {
      state.mobileKeysPinned = false;
      if (state.mobileKbOpen) state.mobileKeysDismissedForKb = true;
    } else {
      state.mobileKeysPinned = true;
      state.mobileKeysDismissedForKb = false;
    }
    syncMobileKeys();
    requestAnimationFrame(scheduleFit);
  });
}

const btnNewShell = document.getElementById('btn-new-shell');
initChat();
if (dom.btnChatSysop) dom.btnChatSysop.addEventListener('click', () => { if (dom.mobileSysopBtn) dom.mobileSysopBtn.click(); });
if (btnNewShell) btnNewShell.addEventListener('click', () => { spawnTab('shell'); focusTerminalIfDesktop(); });
if (btnNewAgent) btnNewAgent.addEventListener('click', () => { openNewAgentPopover(false, '', { showProjectPicker: true }); });
if (sidebarPendingWtEl) sidebarPendingWtEl.addEventListener('click', openPendingWorktreesPopover);
if (topbarWtBtnEl) topbarWtBtnEl.addEventListener('click', () => { if (state.activeId) openWorktreePopover(state.activeId); });
if (mobileWtBtnEl) mobileWtBtnEl.addEventListener('click', () => { if (state.activeId) openWorktreePopover(state.activeId); });
if (popoverBackdropEl) {
  popoverBackdropEl.addEventListener('click', (e) => {
    if (e.target === popoverBackdropEl) closePopover();
  });
}

// Swipe-to-dismiss on the mobile popover sheet (from its drag handle or its header).
if (popoverBackdropEl && popoverEl) {
  let pDrag = null;

  const endPDrag = (cancel) => {
    if (!pDrag) return;
    const d = pDrag;
    pDrag = null;
    popoverEl.classList.remove('is-dragging');
    popoverEl.style.transform = '';
    popoverBackdropEl.style.opacity = '';
    if (!d.moved) return;
    const dismissDist = Math.min(110, d.sheetH * 0.26);
    const freshVy = (performance.now() - d.lastT) < 90 ? d.vy : 0;
    if (!cancel && (d.offset > dismissDist || (freshVy > 0.45 && d.offset > 30))) closePopover();
  };

  popoverEl.addEventListener('pointerdown', (e) => {
    if (!isMobileLayout() || !state.popoverOpen) return;
    if (e.button !== undefined && e.button !== 0) return;
    const t = e.target;
    if (!t || !t.closest) return;
    if (t.closest('button, a, input, textarea, select, [contenteditable="true"]')) return;
    const zone = t.closest('.spop-handle, .spop-head');
    if (!zone || !popoverEl.contains(zone)) return;
    const now = performance.now();
    pDrag = {
      id: e.pointerId,
      startY: e.clientY,
      lastY: e.clientY,
      lastT: now,
      offset: 0,
      vy: 0,
      moved: false,
      sheetH: popoverEl.getBoundingClientRect().height || 360,
    };
    try { popoverEl.setPointerCapture(e.pointerId); } catch (_) {}
  });

  popoverEl.addEventListener('pointermove', (e) => {
    if (!pDrag || e.pointerId !== pDrag.id) return;
    const dy = e.clientY - pDrag.startY;
    if (!pDrag.moved) {
      if (Math.abs(dy) < 6) return;
      pDrag.moved = true;
      popoverEl.classList.add('is-dragging');
    }
    const now = performance.now();
    const dt = Math.max(1, now - pDrag.lastT);
    pDrag.vy = (e.clientY - pDrag.lastY) / dt;
    pDrag.lastY = e.clientY;
    pDrag.lastT = now;
    pDrag.offset = dy >= 0 ? dy : dy * 0.18;
    popoverEl.style.transform = `translateY(${Math.round(pDrag.offset)}px)`;
    const p = Math.max(0, Math.min(1, pDrag.offset / Math.max(160, pDrag.sheetH)));
    popoverBackdropEl.style.opacity = String(1 - p * 0.85);
  });

  const onPUp = (e) => {
    if (!pDrag || e.pointerId !== pDrag.id) return;
    endPDrag(e.type === 'pointercancel');
    try { popoverEl.releasePointerCapture(e.pointerId); } catch (_) {}
  };
  popoverEl.addEventListener('pointerup', onPUp);
  popoverEl.addEventListener('pointercancel', onPUp);
  // Hiding the sheet mid-drag (Esc, an action that closes it) drops the capture without a pointerup:
  // reset, or the next popover opens shifted.
  popoverEl.addEventListener('lostpointercapture', (e) => {
    if (pDrag && e.pointerId === pDrag.id) endPDrag(true);
  });
}

document.getElementById('btn-sidebar-close').addEventListener('click', () => {
  setDesktopSidebar(false);
});
document.getElementById('btn-sidebar-open').addEventListener('click', () => {
  setDesktopSidebar(true);
});
if (btnSysopSidebarOpen) {
  btnSysopSidebarOpen.addEventListener('click', () => setDesktopSidebar(true));
}
if (btnSysopFocus) {
  btnSysopFocus.addEventListener('click', toggleDesktopSysopFocus);
}
if (sysopResizerEl) {
  let rDrag = null;
  const endResize = (commit) => {
    if (!rDrag) return;
    const d = rDrag;
    rDrag = null;
    appEl.dataset.sysopResizing = '0';
    if (commit && d.moved) {
      sysopPreferredWidth = d.width;
      saveSysopWidth(localStorage, sysopPreferredWidth);
      const active = activeSession();
      if (active && !active.hydrating && active.ws && active.ws.readyState === 1) {
        fitAndResize();
      } else {
        scheduleFit();
      }
    } else {
      // the fits held during the drag (scheduleFit) happen now
      scheduleFit();
    }
  };
  sysopResizerEl.addEventListener('pointerdown', (e) => {
    if (window.innerWidth <= 860 || appEl.dataset.sysopFocus === '1' || appEl.dataset.sysopOpen !== '1') return;
    if (e.button !== undefined && e.button !== 0) return;
    rDrag = { id: e.pointerId, startX: e.clientX, width: sysopPreferredWidth, moved: false };
    appEl.dataset.sysopResizing = '1';
    try { sysopResizerEl.setPointerCapture(e.pointerId); } catch (_) {}
    e.preventDefault();
  });
  sysopResizerEl.addEventListener('pointermove', (e) => {
    if (!rDrag || e.pointerId !== rDrag.id) return;
    if (!rDrag.moved && Math.abs(e.clientX - rDrag.startX) < 2) return;
    rDrag.moved = true;
    rDrag.width = applySysopWidthCss(window.innerWidth - e.clientX);
  });
  const onRUp = (e) => {
    if (!rDrag || e.pointerId !== rDrag.id) return;
    endResize(e.type !== 'pointercancel');
    try { sysopResizerEl.releasePointerCapture(e.pointerId); } catch (_) {}
  };
  sysopResizerEl.addEventListener('pointerup', onRUp);
  sysopResizerEl.addEventListener('pointercancel', onRUp);
  sysopResizerEl.addEventListener('lostpointercapture', (e) => {
    if (rDrag && e.pointerId === rDrag.id) endResize(true);
  });
  sysopResizerEl.addEventListener('dblclick', (e) => {
    e.preventDefault();
    resetDesktopSysopWidth();
  });
}
btnToggleSysop.addEventListener('click', toggleDesktopSysop);
document.getElementById('btn-sysop-close').addEventListener('click', () => {
  if (window.innerWidth <= 860) setMobileSysop(false);
  else toggleDesktopSysop();
});
mobileSysopBtn.addEventListener('click', () => setMobileSysop(appEl.dataset.mobileSysop !== '1'));
const sysopHeadEl = sysopPanelEl ? sysopPanelEl.querySelector('.sysop-head') : null;
if (sheetBackdropEl) {
  sheetBackdropEl.addEventListener('click', () => {
    setMobileSysop(false);
    setMobileSessions(false);
  });
}

// Mobile Menu Button (☰): opens the Left Slide-Over Drawer (Tide/Focus/All + Inbox + Compact Studio Dock).
if (mobileSwitcherBtn) {
  mobileSwitcherBtn.addEventListener('click', () => {
    setMobileSessions(appEl.dataset.mobileSessions !== '1');
  });
}

// Mobile Center Session Trigger: tap opens active session actions; horizontal swipe switches adjacent tabs.
if (mobileSessionBtn) {
  let pillSwipe = null;
  let suppressPillClick = false;
  mobileSessionBtn.addEventListener('pointerdown', (e) => {
    if (!isMobileLayout() || (e.button !== undefined && e.button !== 0)) return;
    pillSwipe = { id: e.pointerId, startX: e.clientX, startY: e.clientY, handled: false };
  });
  mobileSessionBtn.addEventListener('pointermove', (e) => {
    if (!pillSwipe || e.pointerId !== pillSwipe.id || pillSwipe.handled) return;
    const dx = e.clientX - pillSwipe.startX;
    const dy = e.clientY - pillSwipe.startY;
    if (Math.abs(dx) >= 36 && Math.abs(dx) > Math.abs(dy) * 1.4 && state.terminals.length > 1) {
      pillSwipe.handled = true;
      suppressPillClick = true;
      setTimeout(() => { suppressPillClick = false; }, 260);
      const curIdx = state.terminals.findIndex((t) => t.address === state.activeId);
      const base = curIdx >= 0 ? curIdx : 0;
      const nextIdx = dx < 0
        ? (base + 1) % state.terminals.length
        : (base - 1 + state.terminals.length) % state.terminals.length;
      const target = state.terminals[nextIdx];
      if (target && target.address !== state.activeId) {
        mobileSessionBtn.classList.remove('swipe-left', 'swipe-right');
        void mobileSessionBtn.offsetWidth;
        mobileSessionBtn.classList.add(dx < 0 ? 'swipe-left' : 'swipe-right');
        connectPty(target.address);
      }
    }
  });
  const clearPillSwipe = () => { pillSwipe = null; };
  mobileSessionBtn.addEventListener('pointerup', clearPillSwipe);
  mobileSessionBtn.addEventListener('pointercancel', clearPillSwipe);
  mobileSessionBtn.addEventListener('click', () => {
    if (suppressPillClick) return;
    openMobileSessionSheet();
  });
}
if (btnSessionsClose) {
  btnSessionsClose.addEventListener('click', () => setMobileSessions(false));
}
if (btnMobileNewAgent) {
  btnMobileNewAgent.addEventListener('click', () => {
    setMobileSessions(false);
    openNewAgentPopover(false, '', { showProjectPicker: true });
  });
}
if (btnMobileNewShell) {
  btnMobileNewShell.addEventListener('click', () => {
    setMobileSessions(false);
    spawnTab('shell');
  });
}
document.addEventListener('keydown', (e) => {
  // Esc closes the dialog on top: Settings, a popover, a panel or the drawer opened from the sheet first
  const above = state.settingsOpen || state.popoverOpen || state.pagePanel || state.fileDrawerOpen;
  if (e.key === 'Escape' && appEl.dataset.mobileSessions === '1' && !above) {
    e.preventDefault();
    setMobileSessions(false);
  }
});

// Native-feeling horizontal swipe-to-dismiss on the mobile Left Drawer (and left-edge swipe to open).
if (sessionsSheetEl) {
  let dDrag = null;
  const endDDrag = (cancel) => {
    if (!dDrag) return;
    const d = dDrag;
    dDrag = null;
    sessionsSheetEl.classList.remove('is-dragging');
    if (sheetBackdropEl) {
      sheetBackdropEl.classList.remove('is-dragging');
      sheetBackdropEl.style.opacity = '';
    }
    sessionsSheetEl.style.transform = '';
    if (!d.moved) return;
    const dismissDist = Math.min(110, d.drawerW * 0.30);
    const freshVx = (performance.now() - d.lastT) < 90 ? d.vx : 0;
    const shouldClose = !cancel && (d.offset < -dismissDist || (freshVx < -0.45 && d.offset < -24));
    if (shouldClose) setMobileSessions(false);
  };

  sessionsSheetEl.addEventListener('pointerdown', (e) => {
    if (!isMobileLayout() || appEl.dataset.mobileSessions !== '1') return;
    if (e.button !== undefined && e.button !== 0) return;
    if (e.target && e.target.closest('button, a, input')) return;
    const now = performance.now();
    dDrag = {
      id: e.pointerId,
      startX: e.clientX,
      startY: e.clientY,
      lastX: e.clientX,
      lastT: now,
      offset: 0,
      vx: 0,
      moved: false,
      locked: false,
      drawerW: sessionsSheetEl.getBoundingClientRect().width || 320,
    };
  });
  sessionsSheetEl.addEventListener('pointermove', (e) => {
    if (!dDrag || e.pointerId !== dDrag.id) return;
    const dx = e.clientX - dDrag.startX;
    const dy = e.clientY - dDrag.startY;
    if (!dDrag.locked) {
      if (Math.abs(dx) < 8 && Math.abs(dy) < 8) return;
      if (Math.abs(dy) > Math.abs(dx) * 1.1 || dx > 0) { dDrag = null; return; }
      dDrag.locked = true;
      dDrag.moved = true;
      sessionsSheetEl.classList.add('is-dragging');
      if (sheetBackdropEl) sheetBackdropEl.classList.add('is-dragging');
      try { sessionsSheetEl.setPointerCapture(e.pointerId); } catch (_) {}
    }
    const now = performance.now();
    const dt = Math.max(1, now - dDrag.lastT);
    dDrag.vx = (e.clientX - dDrag.lastX) / dt;
    dDrag.lastX = e.clientX;
    dDrag.lastT = now;
    dDrag.offset = Math.min(0, dx);
    sessionsSheetEl.style.transform = `translateX(${Math.round(dDrag.offset)}px)`;
    if (sheetBackdropEl) {
      const p = Math.max(0, Math.min(1, Math.abs(dDrag.offset) / Math.max(160, dDrag.drawerW)));
      sheetBackdropEl.style.opacity = String(1 - p * 0.85);
    }
  });
  const onDUp = (e) => {
    if (!dDrag || e.pointerId !== dDrag.id) return;
    try { sessionsSheetEl.releasePointerCapture(e.pointerId); } catch (_) {}
    endDDrag(e.type === 'pointercancel');
  };
  sessionsSheetEl.addEventListener('pointerup', onDUp);
  sessionsSheetEl.addEventListener('pointercancel', onDUp);
}
if (termWrapEl) {
  let edgeSwipe = null;
  termWrapEl.addEventListener('pointerdown', (e) => {
    if (!isMobileLayout() || appEl.dataset.mobileSessions === '1' || appEl.dataset.mobileSysop === '1') return;
    if (e.clientX <= 18) edgeSwipe = { id: e.pointerId, x: e.clientX, y: e.clientY };
  }, { passive: true });
  termWrapEl.addEventListener('pointermove', (e) => {
    if (!edgeSwipe || e.pointerId !== edgeSwipe.id) return;
    const dx = e.clientX - edgeSwipe.x;
    const dy = e.clientY - edgeSwipe.y;
    if (Math.abs(dy) > 24 && Math.abs(dy) > Math.abs(dx)) { edgeSwipe = null; return; }
    if (dx > 32 && dx > Math.abs(dy) * 1.4) {
      edgeSwipe = null;
      setMobileSessions(true);
    }
  }, { passive: true });
  const clearEdge = () => { edgeSwipe = null; };
  termWrapEl.addEventListener('pointerup', clearEdge, { passive: true });
  termWrapEl.addEventListener('pointercancel', clearEdge, { passive: true });
}

// Native-feeling swipe-to-dismiss on mobile Sysop sheet (from top drag handle or header bar).
if (sysopPanelEl && sheetHandleEl) {
  let drag = null;
  let suppressHandleClick = false;
  const grabZones = [sheetHandleEl, sysopHeadEl].filter(Boolean);

  const endDrag = (cancel) => {
    if (!drag) return;
    const d = drag;
    drag = null;
    sysopPanelEl.classList.remove('is-dragging');
    if (sheetBackdropEl) {
      sheetBackdropEl.classList.remove('is-dragging');
      sheetBackdropEl.style.opacity = '';
    }
    sysopPanelEl.style.transform = '';
    if (!d.moved) return;
    suppressHandleClick = true;
    setTimeout(() => { suppressHandleClick = false; }, 220);
    const dismissDist = Math.min(130, d.sheetH * 0.28);
    const freshVy = (performance.now() - d.lastT) < 90 ? d.vy : 0;
    const shouldClose = !cancel && (d.offset > dismissDist || (freshVy > 0.45 && d.offset > 32));
    if (shouldClose) setMobileSysop(false);
  };

  const onDown = (e) => {
    if (!isMobileLayout() || appEl.dataset.mobileSysop !== '1') return;
    if (e.button !== undefined && e.button !== 0) return;
    if (e.target && e.target.closest('button')) return;
    const now = performance.now();
    drag = {
      id: e.pointerId,
      target: e.currentTarget,
      startY: e.clientY,
      lastY: e.clientY,
      lastT: now,
      offset: 0,
      vy: 0,
      moved: false,
      sheetH: sysopPanelEl.getBoundingClientRect().height || 500,
    };
    try { e.currentTarget.setPointerCapture(e.pointerId); } catch (_) {}
  };

  const onMove = (e) => {
    if (!drag || e.pointerId !== drag.id) return;
    const dy = e.clientY - drag.startY;
    if (!drag.moved) {
      if (Math.abs(dy) < 6) return;
      drag.moved = true;
      sysopPanelEl.classList.add('is-dragging');
      if (sheetBackdropEl) sheetBackdropEl.classList.add('is-dragging');
    }
    const now = performance.now();
    const dt = Math.max(1, now - drag.lastT);
    drag.vy = (e.clientY - drag.lastY) / dt;
    drag.lastY = e.clientY;
    drag.lastT = now;
    drag.offset = dy >= 0 ? dy : dy * 0.18;
    sysopPanelEl.style.transform = `translateY(${Math.round(drag.offset)}px)`;
    if (sheetBackdropEl) {
      const p = Math.max(0, Math.min(1, drag.offset / Math.max(180, drag.sheetH)));
      sheetBackdropEl.style.opacity = String(1 - p * 0.85);
    }
  };

  const onUp = (e) => {
    if (!drag || e.pointerId !== drag.id) return;
    try { drag.target.releasePointerCapture(e.pointerId); } catch (_) {}
    endDrag(e.type === 'pointercancel');
  };

  for (const zone of grabZones) {
    zone.addEventListener('pointerdown', onDown);
    zone.addEventListener('pointermove', onMove);
    zone.addEventListener('pointerup', onUp);
    zone.addEventListener('pointercancel', onUp);
  }
  sheetHandleEl.addEventListener('click', () => {
    if (suppressHandleClick) return;
    setMobileSysop(false);
  });
}

initActiveSessionId();
btnSysopNew.addEventListener('click', async () => {
  clearOpenTurnActions();
  await boxFetch('/api/sysop/new', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ session: getActiveSessionId() }) }).catch(() => {});
});
window.addEventListener('keydown', (e) => {
  if (e.altKey && !e.ctrlKey && !e.metaKey && (e.key === '[' || e.key === ']')) {
    e.preventDefault();
    cycleSysopSession(e.key === ']' ? 1 : -1);
  }
});

if (btnSysopStop) btnSysopStop.addEventListener('click', () => stopSysop());
if (btnMobileLiveStop) btnMobileLiveStop.addEventListener('click', () => stopSysop());
if (btnMobileDockStop) btnMobileDockStop.addEventListener('click', () => stopSysop());

document.getElementById('btn-interrupt').addEventListener('click', async () => {
  if (!state.activeId) return;
  const r = await boxNow(`/api/tabs/${encodeURIComponent(state.activeId)}/interrupt`, { method: 'POST' });
  if (r.status === 499) noteTypingHeld();
  focusTerminalIfDesktop();
});

function syncSendReady() {
  const ready = goalInputEl.value.trim() ? '1' : '0';
  btnSendGoal.dataset.ready = ready;
  if (composerEl) composerEl.dataset.ready = ready;
}
syncSendReady();
goalInputEl.addEventListener('input', () => { composerSend.edited(); syncSendReady(); autosizeGoalInput(); });
const btnGoalRetry = document.getElementById('goal-unsent-retry');
if (btnGoalRetry) {
  btnGoalRetry.addEventListener('click', async () => {
    await sendGoal();
    // the line went with the failure: the focus goes back to the text, not to the page
    if (document.activeElement === btnGoalRetry || document.activeElement === document.body) {
      if (!isMobileLayout()) goalInputEl.focus();
    }
  });
}
// after a send the composer keeps the focus on desktop, for the follow-up (Esc goes back to the terminal)
btnSendGoal.addEventListener('click', () => { sendGoal(); syncSendReady(); autosizeGoalInput(); if (!isMobileLayout()) goalInputEl.focus(); });
if (btnSheetSend) {
  btnSheetSend.addEventListener('pointerdown', (e) => e.preventDefault());
  btnSheetSend.addEventListener('click', () => { sendGoal(); syncSendReady(); autosizeGoalInput(); });
}
goalInputEl.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') {
    e.preventDefault();
    if (composerEscape(goalInputEl.value)) return;
    if (isMobileLayout()) { goalInputEl.value = ''; syncSendReady(); autosizeGoalInput(); }
    goalInputEl.blur();
    focusTerminalIfDesktop();
    return;
  }
  if (e.key === 'Enter' && !e.shiftKey) {
    e.preventDefault();
    sendGoal();
    syncSendReady();
    autosizeGoalInput();
  }
});

document.getElementById('btn-allow').addEventListener('click', () => { handleApproval('allow'); focusTerminalIfDesktop(); });
document.getElementById('btn-cancel').addEventListener('click', () => { handleApproval('cancel'); focusTerminalIfDesktop(); });
document.getElementById('btn-mobile-allow').addEventListener('click', () => handleApproval('allow'));
document.getElementById('btn-mobile-cancel').addEventListener('click', () => handleApproval('cancel'));

if (touchKeysEl) {
  // Prevent tapping Esc/Tab/^C/arrows from blurring the terminal or collapsing the OS keyboard.
  touchKeysEl.addEventListener('pointerdown', (e) => e.preventDefault());
  touchKeysEl.addEventListener('mousedown', (e) => e.preventDefault());
  touchKeysEl.addEventListener('click', async (e) => {
    // Paste: the clipboard's read starts in the tap itself (iOS refuses one made later)
    if (e.target.closest('button[data-act=paste]')) {
      pasteFromClipboard();
      return;
    }
    const btn = e.target.closest('button[data-key]');
    if (!btn || !state.activeId) return;
    const r = await boxNow(`/api/tabs/${encodeURIComponent(state.activeId)}/keys`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ keys: [btn.dataset.key] }),
    });
    if (r.status === 499) noteTypingHeld();   // as a key typed on the keyboard: not kept, and the card says so
  });
}

// Retry now (the connection card): drop an attempt that hangs, or an open socket that a probe found silent (a tunnel can hold one
// open), connect the events and the active terminal at once, also one that looks connected, and start the terminal's back-off over
function retryConnection() {
  retryBoxCalls();
  if (connProbe.pending() || (state.eventsWs && state.eventsWs.readyState === 0)) {
    letEventsGo();
    connProbe.drop();
  }
  eventsFailures = 0;
  connectEvents();
  const sess = activeSession();
  if (sess) {
    sess.reconnectDelay = 400;
    openSessionSocket(sess, { silent: true, reset: true, reconnect: true });
  }
  restartConnClock();
}
initConnectionCard({ retry: retryConnection, cancel: cancelBoxCalls });
initBoxCalls({ onPending: showSaving });

connectEvents();
reportBrowserLanguage();
