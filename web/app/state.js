// Shared reactive state, DOM element cache, late-bound action registry, boot helpers, and agent registry.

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
  sidebarInboxEl: byId('sidebar-inbox'),
  parkedEls: Object.fromEntries(['interrupted', 'settled'].map((why) => [why, { section: byId(`sidebar-${why}-section`), list: byId(`sidebar-${why}`), count: byId(`${why}-count`) }])),
  sidebarPendingWtEl: byId('sidebar-pending-wt'),
  pendingWtCountEl: byId('pending-wt-count'),
  sidebarShellsSectionEl: byId('sidebar-shells-section'),
  btnNewAgent: byId('btn-new-agent'),
  btnListView: byId('btn-list-view'),
  topbarWtBtnEl: byId('topbar-wt-btn'),
  topbarCtxBtnEl: byId('topbar-ctx-btn'),
  mobileCtxBtnEl: byId('mobile-ctx-btn'),
  mobileWtBtnEl: byId('mobile-wt-btn'),
  popoverBackdropEl: byId('studio-popover-backdrop'),
  popoverEl: byId('studio-popover'),
  topbarTabsEl: byId('topbar-tabs'),
  mobileSwitcherBtn: byId('btn-mobile-switcher'),
  mobileSessionBtn: byId('btn-mobile-session'),
  mobileSwitcherIcoEl: byId('mobile-switcher-ico'),
  mobileSwitcherCountEl: byId('mobile-switcher-count'),
  mobileActiveStateEl: byId('mobile-active-state'),
  mobileSessionSepEl: byId('mobile-session-sep'),
  mobileActiveWtEl: byId('mobile-active-wt'),
  sessionsSheetEl: byId('sessions-sheet'),
  sessionsSheetHandleEl: byId('sessions-sheet-handle'),
  sessionsSheetHeadEl: byId('sessions-sheet-head'),
  sessionsSheetBodyEl: byId('sessions-sheet-body'),
  sessionsFindEl: byId('sessions-find'),
  sessionsInboxEl: byId('sessions-inbox'),
  btnMobileListView: byId('btn-mobile-list-view'),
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
  termCtxRepoEl: byId('term-ctx-repo'),
  termCtxStateEl: byId('term-ctx-state'),
  statusbarSummaryEl: byId('statusbar-summary'),
  connTextEl: byId('conn-text'),
  connCardEl: byId('conn-card'),
  connHintEl: byId('conn-hint'),
  connRetryEl: byId('conn-retry'),
  connReloadEl: byId('conn-reload'),
  connCancelEl: byId('conn-cancel'),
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
  connAloneEl: byId('conn-alone'),
  connAloneTextEl: byId('conn-alone-text'),
  connAloneWhyEl: byId('conn-alone-why'),
  termDropOverlayEl: byId('term-drop-overlay'),
  termToastEl: byId('term-toast'),
  btnJumpLive: byId('btn-jump-live'),
  settingsOverlayEl: byId('settings-overlay'),
  settingsNavEl: byId('settings-nav'),
  settingsVersionEl: byId('settings-version'),
  settingsTitleEl: byId('settings-title'),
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
  chatViewEl: byId('chat-view'),
  btnFilesEl: byId('btn-files'),
  btnUnderEl: byId('btn-under'),
  underEl: byId('under'),
  underHostEl: byId('under-host'),
  btnChatSysop: byId('btn-chat-sysop'),
};

export const state = {
  bootDismissed: false,
  mobileSessionsFilter: '', // the words in the search of the phone's drawer
  sysopRunning: false,
  sysopRunningId: '',     // the goal that runs now in the shown session (a timer run's Stop is on its row)
  sysopOwnRunning: false, // the goal that runs is the user's own, not a timer run: the composer's Stop and Esc follow only this
  terminals: [],
  coming: [],             // the agents being opened, as rows of the list (soon.js), and the one that has the stage
  comingOn: '',
  leavingSoon: new Set(), // the tabs whose worktree is looked at before they close
  chatOn: false,          // the box's Chat is on and its engine answers (box/docs/chat-mode.md)
  parked: [],
  pendingWorktrees: [],
  repoStatuses: {},
  worktreePrefs: { mode: 'ask', copy_env: true },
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
  lastTerminalKeyMs: 0,   // the last key in a terminal of this page (follow-tab.js)
  currentThemeKey: 'catppuccin',
  tabSessions: new Map(),
  underId: '', // the shell in the panel under the tab shown (under.js)
  eventsWs: null,
  eventsConnected: false,
  ptyConnected: false,
  currentApproval: null,
  voiceAddonAvailable: false,
  // what /voice/v1 says: where Whisper would run (gpu, cpu, none when it cannot; '' not asked yet), the box's voice.language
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
  stacks: null,          // GET /box/v1/stacks: the state, store and projects of Settings > Stacks
  stacksError: '',
  stacksBusy: '',        // 'setup' | 'gc' while one runs
  stacksMessage: null,   // { tone, text } of the last action
  stacksProjectBusy: '', // the path of the project an action runs on
  stacksProgress: '',    // the last line the running stack action wrote
  packages: null,        // GET /box/v1/packages: the packages of the whole box (Settings > Packages)
  packagesError: '',
  packagesQuery: '',     // the search as typed, its results ({ query, total, results }), and what a failed one said
  packagesResults: null,
  packagesSearching: false,
  packagesSearchMsg: '',
  packagesBusy: null,    // { action, names } while a job of the packages runs
  packagesProgress: '',  // the last line it wrote
  packagesMessage: null, // { tone, text } of the last one
  containers: null,      // GET /box/v1/containers: what the nested Podman holds (Settings > Containers)
  containersError: '',
  containersBusy: null,  // { action, target } while a job of the containers runs (target: a prune's kind, or kind:name)
  containersProgress: '', // the last line it wrote
  containersMessage: null, // { tone, text } of the last one
  containersShowAll: new Set(), // the lists (containers, images, volumes) shown whole
  containersApiSaving: false, // a change of the API service's mode is on its way
  containersApiMessage: null, // { tone, text } of the last change
  storage: null,         // GET /box/v1/storage: disk usage & cleanup targets (Settings > Storage)
  storageError: '',
  storageBusy: null,     // { target } while a storage cleanup job runs
  storageProgress: '',   // the last line it wrote
  storageMessage: null,  // { tone, text } of the last action
  models: null,          // GET /box/v1/models: Settings > Local models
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
  modelsTune: null,        // { target, detail }: the state of the last tuning (swarmbox model tune --progress-json)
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
  asks: {},             // what each agent that waits asks, in one line: { <address>: text }
  // the tabs whose shell is loading a project's environment (devenv): { <address>: { project, at } } (box-rows.js)
  stackLoading: {},
  // the working agents silent for too long: { <address>: { since_ms } } (box/docs/stuck-detector.md)
  stuck: {},
  // the newest prompt the user sent to each agent tab: { <address>: { text, at, src, n } } (ask-bar.js)
  prompts: {},
  // the order of the agent list, kept by the box: { groups, cards, collapsed, folded, prefs } (layout.js, sidebar-order.js);
  // null until the first snapshot
  layout: null,
  // the last answer of each quiet agent: { <address>: { text, at } } (box-rows.js)
  replies: {},
  // the tabs in the order the sidebar shows them (addresses): Alt+1..9 and the top tabs follow it (renderTabs keeps it)
  visualOrder: [],
};

// Late-bound cross-domain callbacks wired by web/app.js so modules form a strict DAG with zero circular imports.
export const actions = {};

export function registerActions(map) {
  Object.assign(actions, map);
}

export function activeSession() {
  return state.activeId ? (state.tabSessions.get(state.activeId) || null) : null;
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

// The agents of the box (the registry, box/docs/addons.md), as the feed's picture brings them (box-rows.js agentsOf). Ids, names, labels, colours and icons come from each agent's addon: nothing in this page names an agent.
export function setAgentRegistry(data) {
  const list = data && Array.isArray(data.agents) ? data.agents.filter((a) => a && typeof a.id === 'string' && a.id) : [];
  const byId = new Map();
  const byName = new Map();
  for (const a of list) { byId.set(a.id, a); byName.set(a.id, a.id); }
  for (const a of list) for (const al of a.aliases || []) if (!byName.has(al)) byName.set(al, a.id);
  const shellNames = new Set(data && Array.isArray(data.shell_names) ? data.shell_names : ['bash', 'sh', 'zsh', 'dash', 'fish', '-bash', '-sh', '-zsh']);
  const defaultAgent = (data && typeof data.default === 'string') ? data.default : '';
  state.agentReg = { list, byId, byName, shellNames, defaultAgent };
  if (typeof window !== 'undefined') window.SWARMBOX_AGENTS = data; // tabrefs.js, which is no module
}

setAgentRegistry(null);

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
