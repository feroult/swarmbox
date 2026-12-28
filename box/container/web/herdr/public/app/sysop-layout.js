// Desktop Sysop panel layout helpers: width clamping, persistence, and default sizing.
// Pure functions so Node unit tests can exercise them without a DOM.

export const SYSOP_DEFAULT_WIDTH = 316;
export const SYSOP_MIN_WIDTH = 280;
export const SYSOP_MIN_STAGE_WIDTH = 360;
export const SIDEBAR_WIDTH = 262;
export const SYSOP_WIDTH_KEY = 'swarmbox-herdr-sysop-width';

// the widest the panel may be: the stage keeps its SYSOP_MIN_STAGE_WIDTH even when that leaves less than SYSOP_MIN_WIDTH for the
// panel (a window that narrow is a phone's layout by then: the mobile breakpoint of app.css takes over)
export function maxSysopWidth(viewportWidth, sidebarOpen, scale = 1) {
  const vw = Number(viewportWidth);
  if (!Number.isFinite(vw) || vw <= 0) return SYSOP_DEFAULT_WIDTH;
  const sb = sidebarOpen ? SIDEBAR_WIDTH * scale : 0;
  return Math.max(0, Math.floor(vw - sb - SYSOP_MIN_STAGE_WIDTH));
}

export function clampSysopWidth(width, viewportWidth, sidebarOpen, scale = 1) {
  const w = Number(width);
  const raw = Number.isFinite(w) ? Math.round(w) : SYSOP_DEFAULT_WIDTH;
  const maxW = maxSysopWidth(viewportWidth, sidebarOpen, scale);
  return Math.min(Math.max(raw, SYSOP_MIN_WIDTH), maxW);
}

export function readSavedSysopWidth(storage) {
  if (!storage || typeof storage.getItem !== 'function') return null;
  try {
    const raw = storage.getItem(SYSOP_WIDTH_KEY);
    if (raw == null || raw === '') return null;
    const n = Number(raw);
    if (!Number.isFinite(n) || n < SYSOP_MIN_WIDTH) return null;
    return Math.round(n);
  } catch (_) {
    return null;
  }
}

export function saveSysopWidth(storage, width) {
  if (!storage || typeof storage.setItem !== 'function') return;
  const n = Number(width);
  if (!Number.isFinite(n) || n < SYSOP_MIN_WIDTH) return;
  try {
    storage.setItem(SYSOP_WIDTH_KEY, String(Math.round(n)));
  } catch (_) {}
}

// The Sysop panel's situation, from what the page already has: the sysop snapshot's `up` (its service runs) and `bus` (its goal stream:
// connected, down while it reconnects, stopped while it ends) and the box config's install state of the addon (true, false, or null
// while the config is not loaded yet). Each situation says what the panel shows, as catalog keys: the empty conversation's title,
// body and button, whether the composer takes a goal (and why not: its placeholder and the accessible description of Send and Speak),
// whether the suggestion chips show, the word of the phone capsule and the header dot, and the Events tab's empty state.
const PANEL_STATES = {
  running: { canSend: true, chips: true, title: '', body: '', action: '', reason: '', word: '', eventsEmpty: '' },
  // running, but its brain has no login (a hermetic brain sees no login made in a tab) and its agent can be connected here: every goal
  // would fail, so the panel says so and the way out is Connect (sysop-connect.js)
  connect: {
    canSend: false, chips: false, action: 'connect',
    title: 'sysop.panel_connect_title', body: 'sysop.panel_connect_body',
    reason: 'sysop.composer_connect', word: 'sysop.word_connect', eventsEmpty: '',
  },
  reconnecting: {
    canSend: false, chips: false, action: '',
    title: 'sysop.panel_reconnecting_title', body: 'sysop.panel_reconnecting_body',
    reason: 'sysop.composer_reconnecting', word: 'sysop.word_reconnecting', eventsEmpty: '',
  },
  stopped: {
    canSend: false, chips: false, action: 'settings',
    title: 'sysop.panel_stopped_title', body: 'sysop.panel_stopped_body',
    reason: 'sysop.composer_stopped', word: 'sysop.word_offline', eventsEmpty: 'sysop.ev_empty_offline',
  },
  absent: {
    canSend: false, chips: false, action: 'settings',
    title: 'sysop.panel_absent_title', body: 'sysop.empty_install',
    reason: 'sysop.composer_absent', word: 'sysop.word_absent', eventsEmpty: 'sysop.ev_empty_absent',
  },
  // installed and down, its watcher starting it again (G30): the conversation stays, the composer keeps what is typed for when it is back
  restarting: {
    canSend: false, chips: false, action: '',
    title: 'sysop.panel_restarting_title', body: 'sysop.panel_restarting_body',
    reason: 'sysop.composer_restarting', word: 'sysop.word_restarting', eventsEmpty: 'sysop.ev_empty_offline',
  },
  // installed and down, its watcher gave up after five crashes in a minute: what to run, and its log
  crashloop: {
    canSend: false, chips: false, action: 'log',
    title: 'sysop.panel_crashloop_title', body: 'sysop.panel_crashloop_body',
    reason: 'sysop.composer_crashloop', word: 'sysop.word_crashloop', eventsEmpty: 'sysop.ev_empty_offline',
  },
  // down, and the config that says whether it is installed is still on its way
  offline: {
    canSend: false, chips: false, action: 'settings',
    title: 'sysop.empty_offline', body: '',
    reason: 'sysop.composer_offline', word: 'sysop.word_offline', eventsEmpty: 'sysop.ev_empty_offline',
  },
};

// the situations of a Sysop that is installed but cannot work (down, or its brain not connected): the header dot and the session dots are --warn (G30)
export const DOWN_PANELS = new Set(['stopped', 'restarting', 'crashloop', 'connect']);

// the brain has no login and Connect would give it one (the snapshot's `login`, sysop-store.mjs readSysopLogin)
export function needsConnect(sysop) {
  const login = sysop && sysop.login;
  return Boolean(login && login.connect && login.via === 'none');
}

export function sysopPanelState(sysop, installed) {
  const up = Boolean(sysop && sysop.up);
  const bus = up ? String((sysop && sysop.bus) || '') : '';
  let name;
  // (a watcher or its crashloop file is there only when the addon is: neither is ever "not installed")
  const down = up ? '' : String((sysop && sysop.down) || '');
  if (up && bus === 'down') name = 'reconnecting';
  else if (up && bus !== 'stopped') name = needsConnect(sysop) ? 'connect' : 'running';
  else if (down === 'crashloop') name = 'crashloop';
  else if (down === 'restarting') name = 'restarting';
  else if (installed === false) name = 'absent';
  else if (installed === true || up) name = 'stopped';
  else name = 'offline';
  return { name, ...PANEL_STATES[name] };
}

// The composer's words fit its box, whatever the language and however wide the panel is (316 px on a 1280 screen, narrower than a
// phone): pickPlaceholder gives the longest of "long (Alt+G)", "long" and "short" that fits one line, by fits(text).
export function pickPlaceholder(fits, long, short, keyHint = '') {
  const tries = [keyHint ? `${long} ${keyHint}` : '', long, short].filter(Boolean);
  return tries.find((s) => fits(s)) || short || long;
}

// fitsOneLine(el) -> (text) => whether text fits one line of the text box el, measured in its own font, its padding left out. A box
// that cannot be measured (not laid out yet: the panel is closed) takes the long words; fitComposer's ResizeObserver measures it
// again once it has a width.
let measureCanvas = null;
export function fitsOneLine(el) {
  const cs = el && typeof getComputedStyle === 'function' ? getComputedStyle(el) : null;
  const width = cs ? el.clientWidth - (parseFloat(cs.paddingLeft) || 0) - (parseFloat(cs.paddingRight) || 0) : 0;
  if (!(width > 0) || typeof document === 'undefined') return () => true;
  measureCanvas = measureCanvas || document.createElement('canvas');
  const ctx = measureCanvas.getContext && measureCanvas.getContext('2d');
  if (!ctx) return () => true;
  ctx.font = cs.font || `${cs.fontSize} ${cs.fontFamily}`;
  return (text) => ctx.measureText(text).width <= width;
}

// A hint that does not fit is not cut ("Enter to se…"): it shows whole or not at all (.is-cut hides it and keeps its place). An element
// with fitChoices (its words, longest first) shows the first of them that fits
export function fitWhole(el) {
  if (!el) return;
  el.classList.remove('is-cut');
  const fits = () => el.scrollWidth <= el.clientWidth + 1;
  for (const words of el.fitChoices || []) {
    if (el.textContent !== words) el.textContent = words;
    if (fits()) return;
  }
  if (el.textContent && !fits()) el.classList.add('is-cut');
}
