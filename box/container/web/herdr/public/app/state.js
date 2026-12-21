// Shared reactive state, DOM element cache, late-bound action registry, boot/connection helpers, and agent registry.

import { t } from './i18n.js';

export const STUDIO_CLIENT_ID = (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function')
  ? crypto.randomUUID()
  : `sb-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}`;

export const MAX_TAB_SESSIONS = 8;

const byId = (id) => (typeof document !== 'undefined' ? document.getElementById(id) : null);

export const dom = {
  appEl: byId('app'),
  sidebarTabsEl: byId('sidebar-tabs'),
  sidebarAgentsSectionEl: byId('sidebar-agents-section'),
  sidebarAgentsEl: byId('sidebar-agents'),
  sidebarParkedSectionEl: byId('sidebar-parked-section'),
  sidebarParkedEl: byId('sidebar-parked'),
  parkedCountEl: byId('parked-count'),
  sidebarPendingWtEl: byId('sidebar-pending-wt'),
  pendingWtCountEl: byId('pending-wt-count'),
  sidebarShellsSectionEl: byId('sidebar-shells-section'),
  btnNewAgent: byId('btn-new-agent'),
  topbarWtBtnEl: byId('topbar-wt-btn'),
  topbarCtxBtnEl: byId('topbar-ctx-btn'),
  mobileCtxBtnEl: byId('mobile-ctx-btn'),
  mobileWtBtnEl: byId('mobile-wt-btn'),
  popoverBackdropEl: byId('studio-popover-backdrop'),
  popoverEl: byId('studio-popover'),
  agentsBusyCountEl: byId('agents-busy-count'),
  topbarTabsEl: byId('topbar-tabs'),
  mobileSwitcherBtn: byId('btn-mobile-switcher'),
  mobileSessionBtn: byId('btn-mobile-session'),
  mobileSwitcherIcoEl: byId('mobile-switcher-ico'),
  mobileSwitcherCountEl: byId('mobile-switcher-count'),
  mobileActiveStateEl: byId('mobile-active-state'),
  mobileSessionSepEl: byId('mobile-session-sep'),
  mobileActiveWtEl: byId('mobile-active-wt'),
  mobileConnPillEl: byId('mobile-conn-pill'),
  mobileConnTextEl: byId('mobile-conn-text'),
  sessionsSheetEl: byId('sessions-sheet'),
  sessionsSheetHandleEl: byId('sessions-sheet-handle'),
  sessionsSheetHeadEl: byId('sessions-sheet-head'),
  sessionsSheetBodyEl: byId('sessions-sheet-body'),
  mobileSessionsBusyEl: byId('mobile-sessions-busy'),
  btnSessionsClose: byId('btn-sessions-close'),
  btnMobileNewAgent: byId('btn-mobile-new-agent'),
  btnMobileNewShell: byId('btn-mobile-new-shell'),
  tabCountEl: byId('tab-count'),
  activeDotEl: byId('active-dot'),
  activeNameEl: byId('active-name'),
  activeAgentEl: byId('active-agent'),
  activeStatusEl: byId('active-status'),
  termCtxIconEl: byId('term-ctx-icon'),
  termCtxTitleEl: byId('term-ctx-title'),
  termCtxStateEl: byId('term-ctx-state'),
  statusbarSummaryEl: byId('statusbar-summary'),
  connPillEl: byId('conn-pill'),
  connTextEl: byId('conn-text'),
  connBannerEl: byId('conn-banner'),
  connBannerTextEl: byId('conn-banner-text'),
  connBannerHintEl: byId('conn-banner-hint'),
  connRetryEl: byId('conn-retry'),
  sysopDotEl: byId('sysop-dot'),
  mobileSysopBtn: byId('btn-mobile-sysop'),
  mobileSysopTextEl: byId('mobile-sysop-text'),
  btnMobileKeys: byId('btn-mobile-keys'),
  btnSheetMic: byId('btn-sheet-mic'),
  btnSheetSend: byId('btn-sheet-send'),
  btnToggleSysop: byId('btn-toggle-sysop'),
  sysopFeedEl: byId('sysop-feed'),
  sysopEventsEl: byId('sysop-events'),
  sysopTabChatEl: byId('sysop-tab-chat'),
  sysopTabEventsEl: byId('sysop-tab-events'),
  sysopTabNowEl: byId('sysop-tab-now'),
  sysopNowEl: byId('sysop-now'),
  sysopEventsBadgeEl: byId('sysop-events-badge'),
  btnSysopStop: byId('btn-sysop-stop'),
  btnSysopNew: byId('btn-sysop-new'),
  sysopSessionBarEl: byId('sysop-session-bar'),
  sysopFocusRailEl: byId('sysop-focus-rail'),
  sysopModelPillEl: byId('sysop-model-pill'),
  sysopQueueBarEl: byId('sysop-queue-bar'),
  sysopLiveStripEl: byId('sysop-live-strip'),
  sysopLiveStripTextEl: byId('sysop-live-strip-text'),
  btnMobileLiveStop: byId('btn-mobile-live-stop'),
  btnMobileDockStop: byId('btn-mobile-dock-stop'),
  sendLabelEl: byId('send-label'),
  approvalCardEl: byId('approval-card'),
  approvalBadgeEl: byId('approval-badge'),
  approvalTabEl: byId('approval-tab'),
  approvalTextEl: byId('approval-text'),
  approvalBarEl: byId('approval-bar'),
  approvalBarFillEl: byId('approval-bar-fill'),
  mobileApprovalEl: byId('mobile-approval'),
  mobileApprovalBadgeEl: byId('mobile-approval-badge'),
  mobileApprovalMsgEl: byId('mobile-approval-msg'),
  questionCardEl: byId('question-card'),
  questionTextEl: byId('question-text'),
  questionOptionsEl: byId('question-options'),
  questionLeftEl: byId('question-left'),
  questionFreeEl: byId('question-free'),
  questionInputEl: byId('question-input'),
  voiceHintEl: byId('voice-hint'),
  micLabelEl: byId('mic-label'),
  goalInputEl: byId('goal-input'),
  btnMic: byId('btn-mic'),
  btnMobileMic: byId('btn-mobile-mic'),
  termWrapEl: byId('term-wrap'),
  termStageLoaderEl: byId('term-stage-loader'),
  stageLoaderCtxEl: byId('stage-loader-ctx'),
  stageLoaderCtxTitleEl: byId('stage-loader-ctx-title'),
  stageLoaderCtxSubEl: byId('stage-loader-ctx-sub'),
  stageLoaderCtxSkipEl: byId('stage-loader-ctx-skip'),
  stageLoaderOfflineEl: byId('stage-loader-offline'),
  stageLoaderOfflineTabEl: byId('stage-loader-offline-tab'),
  stageLoaderOfflineWhyEl: byId('stage-loader-offline-why'),
  termDropOverlayEl: byId('term-drop-overlay'),
  termToastEl: byId('term-toast'),
  btnJumpLive: byId('btn-jump-live'),
  settingsOverlayEl: byId('settings-overlay'),
  settingsNavEl: byId('settings-nav'),
  settingsVersionEl: byId('settings-version'),
  settingsTitleEl: byId('settings-title'),
  settingsSubEl: byId('settings-sub'),
  settingsBodyEl: byId('settings-body'),
  terminalHostEl: byId('terminal'),
  stageEmptyEl: byId('stage-empty'),
  fileDrawerBackdropEl: byId('file-drawer-backdrop'),
  fileDrawerEl: byId('file-drawer'),
  composerEl: byId('sysop-composer'),
  sheetBackdropEl: byId('sheet-backdrop'),
  sheetHandleEl: byId('sheet-handle'),
  sysopPanelEl: byId('sysop-panel'),
  sysopResizerEl: byId('sysop-resizer'),
  sysopResizerReadoutEl: byId('sysop-resizer-readout'),
  btnSysopFocus: byId('btn-sysop-focus'),
  btnSysopSidebarOpen: byId('btn-sysop-sidebar-open'),
  btnSendGoal: byId('btn-send-goal'),
  touchKeysEl: byId('touch-keys'),
  btnInterruptEl: byId('btn-interrupt'),
};

export const state = {
  bootDismissed: false,
  mobileSessionsFilter: 'all',
  sysopRunning: false,
  sysopRunningId: '',     // the goal that runs now in the shown session (a timer run's Stop is on its row)
  sysopOwnRunning: false, // the goal that runs is the user's own, not a timer run: the composer's Stop and Esc follow only this
  terminals: [],
  pins: [],
  pendingWorktrees: [],
  repoStatuses: {},
  worktreePrefs: { mode: 'ask', copy_env: true },
  sessionPrefs: { boot_mode: 'autostart' },
  language: { ui: 'auto', agent: 'auto', detected: null, resolved: null, supported: ['en-US', 'pt-BR'] },
  installedAgents: [],
  agentReg: { list: [], byId: new Map(), byName: new Map(), shellNames: new Set() },
  agentAuth: null,
  editingTabId: null,
  popoverOpen: false,
  popoverKeyHandler: null,
  // The open git popover's live refresh ({ sig, run }): re-fetches and re-renders only when status changed
  gitPopRefresh: null,
  activeId: null,
  lastServerActive: null,
  lastLocalTabSwitchMs: 0,
  currentThemeKey: 'catppuccin',
  tabSessions: new Map(),
  eventsWs: null,
  eventsConnected: false,
  ptyConnected: false,
  currentApproval: null,
  voiceAddonAvailable: false,
  // what /voice/health says besides ok: where Whisper would run (gpu, cpu, none when it cannot; '' not asked yet), the box's voice.language
  // and vocabulary
  voiceBox: { runsOn: '', recognizer: '', language: '', vocabulary: '' },
  // the browser's on-device recognition for a language (speech.js probeDevice): available | downloadable | downloading | unavailable
  voiceDevice: { lang: '', status: 'unavailable' },
  countdownTimer: null,
  settingsOpen: false,
  settingsSection: 'appearance',
  boxConfig: null,
  boxConfigLoading: false,
  boxConfigError: '',
  pendingBoxSettings: new Map(),   // settings sent to the box and not answered yet (settings.js applyBoxSettings)
  installingAddons: new Set(),
  addonMessages: new Map(),
  stacks: null,          // GET /api/stacks: the state, store and projects of Settings > Stacks
  stacksError: '',
  stacksBusy: '',        // 'setup' | 'gc' while one runs
  stacksMessage: null,   // { tone, text } of the last action
  stacksProjectBusy: '', // the path of the project an action runs on
  stacksProgress: '',    // the last line the running stack action wrote
  packages: null,        // GET /api/packages: the packages of the whole box (Settings > Packages)
  packagesError: '',
  packagesQuery: '',     // the search as typed, its results ({ query, total, results }), and what a failed one said
  packagesResults: null,
  packagesSearching: false,
  packagesSearchMsg: '',
  packagesBusy: null,    // { action, names } while a job of the packages runs
  packagesProgress: '',  // the last line it wrote
  packagesMessage: null, // { tone, text } of the last one
  containers: null,      // GET /api/containers: what the nested Podman holds (Settings > Containers)
  containersError: '',
  containersBusy: null,  // { action, target } while a job of the containers runs (target: a prune's kind, or kind:name)
  containersProgress: '', // the last line it wrote
  containersMessage: null, // { tone, text } of the last one
  containersShowAll: new Set(), // the lists (containers, images, volumes) shown whole
  containersApiSaving: false, // a change of the API service's mode is on its way
  containersApiMessage: null, // { tone, text } of the last change
  storage: null,         // GET /api/storage: disk usage & cleanup targets (Settings > Storage)
  storageError: '',
  storageBusy: null,     // { target } while a storage cleanup job runs
  storageProgress: '',   // the last line it wrote
  storageMessage: null,  // { tone, text } of the last action
  models: null,          // GET /api/models: Settings > Local models
  modelsError: '',
  modelsBusy: '',        // the model a download or a delete runs on
  modelsAction: '',      // fetch | remove: which one
  modelsProgress: '',    // the last line it wrote
  modelsMsg: new Map(),  // model -> { tone, text } of its last action
  modelsAddRef: '',      // Add from Hugging Face: the address typed, the name, what the last add said
  modelsAddName: '',
  modelsAddMsg: null,
  modelsEngineMsg: null, // what the last engine update or reset said
  modelsEngineJob: null, // the running engine update job (with live detail for the progress bar)
  modelsSearchQ: '',     // Add from Hugging Face: the search typed, its answer ({results} or {error}), whether it runs
  modelsSearch: null,
  modelsSearching: false,
  modelsFilesRepo: '',   // the repository whose models are open, their answer ({models, recommended} or {error}), loading
  modelsFiles: null,
  modelsFilesLoading: false,
  modelsOpen: '',        // the model whose Parameters panel is open
  modelsDraft: {},       // its parameters as typed (key -> text; '' is auto)
  modelsParamsMsg: null, // what the last save, reset or tune of it said
  modelsHeadroom: null,
  modelsSettingsDraft: {}, // models.context / models.idle as typed
  modelsSettingsMsg: null,
  modelsJob: null,         // the tuning job while it runs (its id, to cancel it)
  modelsTune: null,        // { target, detail }: the state of the last tuning (swarmbox-models tune --progress-json)
  modelsCancelling: false,  // what the last apply of a setting said  // the headroom as typed (null: as the box has it)
  stacksProjectMsg: new Map(), // path -> { tone, text } of its last action
  stacksReview: null,    // { project, files } of the project being reviewed before Trust
  fontOffset: 0,
  lineHeightPreset: '',
  cursorStyle: 'block',
  cursorBlink: true,
  scrollbackLines: 3000,
  serverHomeDir: '',
  mobileKeysPinned: false,
  mobileKeysDismissedForKb: false,
  mobileKbOpen: false,
  fileDrawerOpen: false,
  pagePanel: '',        // the page in the side panel (page-panel.js): 'usage', 'previews' or '' when closed
  pagePanelPreview: null, // a preview opened in the previews panel: { url, title }, or null for the gallery
  pagePanelPreviewSize: 'desktop', // the width that preview is shown at: 'desktop' or 'phone'
  sysopContext: null,
  sysopView: 'chat',
  lastSysopSnap: null,
  summaries: {},
  sentinel: { dialogs: {}, stalled: {}, pulses: {} },
  // the tabs whose shell is loading a project's environment (devenv): { <address>: { project, at } } (stack-loading.mjs)
  stackLoading: {},
  // the working agents silent for too long: { <address>: { since_ms } } and the threshold in minutes (docs/stuck-detector.md)
  stuck: {},
  stuckMinutes: 0,
  // the newest prompt the user sent to each agent tab: { <address>: { text, at, src, n } } (prompt-store.mjs, ask-bar.js)
  prompts: {},
  // the order of the agent list, kept by the server: { groups, cards, collapsed, folded, prefs } (layout-store.mjs, sidebar-order.js);
  // null until the first snapshot
  layout: null,
  // the last answer of each quiet agent: { <address>: { text, at } } (last-reply.mjs)
  replies: {},
  // the tabs in the order the sidebar shows them (addresses): Alt+1..9 and the top tabs follow it (renderTabs keeps it)
  visualOrder: [],
};

// Late-bound cross-domain callbacks wired by public/app.js so modules form a strict DAG with zero circular imports.
export const actions = {};

export function registerActions(map) {
  Object.assign(actions, map);
}

export function activeSession() {
  return state.activeId ? (state.tabSessions.get(state.activeId) || null) : null;
}

// The connection as the page shows it, a pure function of what is up and since when (tests/fast/test_conn_state.py):
//   banner   'none' | 'lost' (the events socket is gone) | 'stuck' (gone for CONN_HINT_AFTER_MS: say what to check, offer Retry)
//            | 'back' (it returned less than CONN_BACK_MS ago) | 'waiting' (it is open, but a probe sent CONN_WAIT_MS ago, as the page
//            came back into view, has no answer yet: the box is slow to answer, for a reason the page cannot know; conn-probe.js);
//   pill     the desk sidebar's compact pill: 'warn' while only the active terminal reconnects, else 'ok' (the banner speaks);
//   terminal 'offline' when the active tab's terminal is down (at once with the events, after PTY_GRACE_MS alone, so a tab switch
//            never flashes it), else 'live'.
// s: { eventsUp, everUp, ptyUp, hasActive, eventsDownAt, ptyDownAt, backAt, probeAt } (times in ms, null when not set)
export const CONN_HINT_AFTER_MS = 10000;
export const CONN_BACK_MS = 2000;
export const PTY_GRACE_MS = 1500;
export const CONN_WAIT_MS = 1500;

export function connView(s, now) {
  const since = (at) => (typeof at === 'number' ? now - at : 0);
  let banner = 'none';
  if (!s.eventsUp) {
    // before the first connection the boot screen speaks; the banner comes once it was up, or after the grace of a slow start
    if (s.everUp || since(s.eventsDownAt) >= PTY_GRACE_MS * 2) banner = since(s.eventsDownAt) >= CONN_HINT_AFTER_MS ? 'stuck' : 'lost';
  } else if (typeof s.probeAt === 'number' && since(s.probeAt) >= CONN_WAIT_MS) {
    banner = 'waiting';
  } else if (typeof s.backAt === 'number' && since(s.backAt) < CONN_BACK_MS) {
    banner = 'back';
  }
  const ptyDown = Boolean(s.hasActive && !s.ptyUp);
  const terminal = ptyDown && ((!s.eventsUp && s.everUp) || since(s.ptyDownAt) >= PTY_GRACE_MS) ? 'offline' : 'live';
  const pill = ptyDown && s.eventsUp ? 'warn' : 'ok';
  return { banner, pill, terminal };
}

// When connView's answer can next change on its own (a hint, the end of "Back online", the PTY grace), or null when it is steady
export function connNextChangeIn(s, now) {
  const since = (at) => (typeof at === 'number' ? now - at : 0);
  const waits = [];
  if (!s.eventsUp) {
    for (const at of [PTY_GRACE_MS * 2, CONN_HINT_AFTER_MS]) if (since(s.eventsDownAt) < at) waits.push(at - since(s.eventsDownAt));
  } else {
    if (typeof s.probeAt === 'number' && since(s.probeAt) < CONN_WAIT_MS) waits.push(CONN_WAIT_MS - since(s.probeAt));
    if (typeof s.backAt === 'number' && since(s.backAt) < CONN_BACK_MS) waits.push(CONN_BACK_MS - since(s.backAt));
  }
  if (s.hasActive && !s.ptyUp && since(s.ptyDownAt) < PTY_GRACE_MS) waits.push(PTY_GRACE_MS - since(s.ptyDownAt));
  return waits.length ? Math.max(50, Math.min(...waits)) : null;
}

// The timestamps connView needs, kept as the sockets go up and down
const conn = { everUp: false, eventsDownAt: Date.now(), ptyDownAt: null, backAt: null, probeAt: null, shown: { banner: '', terminal: '' },
  timer: null };

// A probe of the events socket started (conn-probe.js; at: when, in ms) or ended (null): its banner, 'waiting', shows CONN_WAIT_MS on
export function setConnProbe(at) {
  conn.probeAt = typeof at === 'number' ? at : null;
  syncConnPill();
}

// Retry now: the events and the active terminal start again at once (app.js registers actions.retryConnection); the hint waits anew
export function restartConnClock() {
  if (!state.eventsConnected) conn.eventsDownAt = Date.now();
  syncConnPill();
}

export function connSnapshot(now = Date.now()) {
  return {
    eventsUp: state.eventsConnected,
    everUp: conn.everUp,
    ptyUp: state.ptyConnected,
    hasActive: Boolean(state.activeId),
    eventsDownAt: conn.eventsDownAt,
    ptyDownAt: conn.ptyDownAt,
    backAt: conn.backAt,
    probeAt: conn.probeAt,
    now,
  };
}

export function syncConnPill() {
  const now = Date.now();
  if (state.eventsConnected) {
    if (conn.eventsDownAt !== null && conn.everUp) conn.backAt = now;
    conn.eventsDownAt = null;
    conn.everUp = true;
  } else if (conn.eventsDownAt === null) {
    conn.eventsDownAt = now;
    conn.backAt = null;
  }
  if (state.activeId && !state.ptyConnected) {
    if (conn.ptyDownAt === null) conn.ptyDownAt = now;
  } else {
    conn.ptyDownAt = null;
  }
  const snap = connSnapshot(now);
  const view = connView(snap, now);
  const pillClass = `conn-pill ${view.pill}`;
  const pillText = t(view.pill === 'warn' ? 'chrome.conn_reconnecting_terminal' : 'chrome.conn_live');
  if (dom.connPillEl && dom.connTextEl) {
    dom.connPillEl.className = pillClass;
    dom.connTextEl.textContent = pillText;
  }
  if (dom.mobileConnPillEl && dom.mobileConnTextEl) {
    dom.mobileConnPillEl.className = pillClass;
    dom.mobileConnTextEl.textContent = pillText;
  }
  renderConnBanner(view.banner);
  renderSysopDotConn(state.eventsConnected);
  if (view.terminal !== conn.shown.terminal) {
    conn.shown.terminal = view.terminal;
    if (dom.termWrapEl) dom.termWrapEl.classList.toggle('term-offline', view.terminal === 'offline');
    if (typeof actions.syncStageLoader === 'function') actions.syncStageLoader();
  }
  if (conn.timer) { clearTimeout(conn.timer); conn.timer = null; }
  const wait = connNextChangeIn(snap, now);
  if (wait !== null && typeof setTimeout === 'function') conn.timer = setTimeout(() => { conn.timer = null; syncConnPill(); }, wait);
}

// The Sysop's header dot while the events socket is down: --warn, titled Offline (no snapshot reaches the page, so the dot's last
// state would claim a ready Sysop); back up, the dot gets its own title again until the next snapshot redraws it
function renderSysopDotConn(up) {
  const el = dom.sysopDotEl;
  if (!el || !el.dataset) return;
  const down = !up;
  if (down === (el.dataset.conn === 'down')) return;
  if (down) {
    el.dataset.conn = 'down';
    el.dataset.titleUp = el.title || '';
    el.title = t('chrome.sysop_offline');
  } else {
    delete el.dataset.conn;
    // a snapshot that came first already said the Sysop's state: keep its words
    if (el.title === t('chrome.sysop_offline')) el.title = el.dataset.titleUp || '';
    delete el.dataset.titleUp;
  }
  el.setAttribute('aria-label', el.title);
}

// The banner under the top bar (desk and phone): one polite live region whose words change only when its state does, so a screen
// reader hears each state once
function renderConnBanner(banner) {
  const el = dom.connBannerEl;
  if (!el || banner === conn.shown.banner) return;
  conn.shown.banner = banner;
  el.dataset.state = banner;
  const text = { lost: 'chrome.conn_lost', stuck: 'chrome.conn_lost', back: 'chrome.conn_back', waiting: 'chrome.conn_waiting' }[banner];
  if (dom.connBannerTextEl) dom.connBannerTextEl.textContent = text ? t(text) : '';
  if (dom.connBannerHintEl) {
    dom.connBannerHintEl.textContent = banner === 'stuck' ? t('chrome.conn_stuck_hint') : '';
    dom.connBannerHintEl.hidden = banner !== 'stuck';
  }
  if (dom.connRetryEl) dom.connRetryEl.hidden = banner !== 'stuck';
}

export function dismissBoot() {
  if (state.bootDismissed) return;
  state.bootDismissed = true;
  if (typeof document !== 'undefined') {
    document.documentElement.classList.add('swarmbox-ready');
    // Hidden is not stopped: the splash's loops would run for the whole session. Remove it once its fade ends (or soon after, when it
    // was already hidden and no transition runs).
    const boot = document.getElementById('sb-boot');
    if (boot) {
      const drop = () => boot.remove();
      boot.addEventListener('transitionend', (e) => { if (e.target === boot && e.propertyName === 'opacity') drop(); });
      setTimeout(drop, 400);
    }
  }
  if (typeof actions.syncStageLoader === 'function') actions.syncStageLoader();
  if (typeof actions.maybeStartTour === 'function') actions.maybeStartTour();
}

// The agents of the box (the registry, docs/addons.md): window.SWARMBOX_AGENTS, set by /agents.js before this script, and
// refreshed from /api/agents. Ids, names, labels, colours and icons come from each agent's addon: nothing in this page names an agent.
export function setAgentRegistry(data) {
  const list = data && Array.isArray(data.agents) ? data.agents.filter((a) => a && typeof a.id === 'string' && a.id) : [];
  const byId = new Map();
  const byName = new Map();
  for (const a of list) { byId.set(a.id, a); byName.set(a.id, a.id); }
  for (const a of list) for (const al of a.aliases || []) if (!byName.has(al)) byName.set(al, a.id);
  const shellNames = new Set(data && Array.isArray(data.shell_names) ? data.shell_names : ['bash', 'sh', 'zsh', 'dash', 'fish', '-bash', '-sh', '-zsh']);
  const defaultAgent = (data && typeof data.default === 'string') ? data.default : '';
  state.agentReg = { list, byId, byName, shellNames, defaultAgent };
}

if (typeof window !== 'undefined') {
  setAgentRegistry(window.SWARMBOX_AGENTS);
}

export function refreshAgentRegistry() {
  return fetch('/api/agents', { cache: 'no-store' })
    .then((r) => (r.ok ? r.json() : null))
    .then((d) => { if (d) { window.SWARMBOX_AGENTS = d; setAgentRegistry(d); } })
    .catch(() => {});
}

// The agent id of a name (an id, a command, an alias such as the OSC 7501 app it reports), or ''
export function resolveAgentName(raw) {
  let n = String(raw || '').trim().toLowerCase();
  n = n.slice(n.lastIndexOf('/') + 1).replace(/^-+/, '');
  return (n && state.agentReg.byName.get(n)) || '';
}

export function isAgentId(id) {
  return Boolean(id) && state.agentReg.byId.has(id);
}

export function agentLabel(id) {
  if (!id || id === 'shell') return 'Shell';
  const a = state.agentReg.byId.get(id);
  return a ? a.label || a.id : id;
}

// The card colours of an agent, from its COLOR: border, strong form, background tint, scene and accent
export function applyAgentColor(el, id) {
  const a = state.agentReg.byId.get(id);
  const m = a && /^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i.exec(a.color || '');
  for (const v of ['--ac-border', '--ac-strong', '--ac-bg', '--ac-scene', '--ac-accent']) el.style.removeProperty(v);
  if (!m) return;
  const [r, g, b] = [m[1], m[2], m[3]].map((x) => parseInt(x, 16));
  const mix = (c, base, k) => Math.round(base + (c - base) * k);
  el.style.setProperty('--ac-border', `rgba(${r}, ${g}, ${b}, 0.36)`);
  el.style.setProperty('--ac-strong', `rgba(${r}, ${g}, ${b}, 0.74)`);
  el.style.setProperty('--ac-bg', `rgba(${r}, ${g}, ${b}, 0.09)`);
  el.style.setProperty('--ac-scene', `rgb(${mix(r, 12, 0.08)}, ${mix(g, 11, 0.08)}, ${mix(b, 16, 0.08)})`);
  el.style.setProperty('--ac-accent', a.color);
}
