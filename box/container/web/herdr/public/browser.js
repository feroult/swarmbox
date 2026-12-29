// The Browser page (/browser, browser.html; docs/browser.md): the box's shared Chromium, watched and driven, beside the steps the
// agents asked of it. Alone in a browser tab, or in the Studio's side panel (?embed=1, page-panel.js).
//
// - The browser starts when the page opens (the core's group `browser`) and the state and tabs are polled while the page is visible. Hidden, the page closes its websocket, so the supervisor can stop Chromium when nobody else uses it.
// - The page shows one tab through /ws/browser/<target> (routes-browser.mjs): CDP's Page.startScreencast, at the size of this screen
//   and its pixel density (Emulation.setDeviceMetricsOverride), JPEG while it moves, a lossless screenshot once it is still; the
//   screencast sends frames only on a repaint, so a screenshot is taken at once too. Pointer, wheel, touch and keys go back as
//   Input.dispatch* events; on a phone the Keyboard button focuses a hidden text area whose input is sent as Input.insertText.
//   A paste (Cmd+V, Ctrl+V) carries this device's clipboard: the page gets a paste event, then the text unless it took the event.
// - The agents' steps come from the group's view `activity` (the journal of `swarmbox-browser mcp`), named by their tab (GET /api/tabs).

import { el } from './app/dom.js';
import { applyI18n, t } from './app/i18n.js';
import { backgroundUrl } from './app/background.js';
import { initPageBox, pageRead } from './app/page-box.js';
import { actGroup, readGroup } from './app/box-api.js';

const POLL_MS = 2000;
const ACTIVITY_MS = 1500;
const NAMES_MS = 10000;
const STILL_MS = 500;
const RECENT_MS = 20000;
const POPUP_MS = 6000;   // a tab that shows up this soon after the tab on show asked for a new window is that window   // a step this recent (or still running) shows the "is using the browser" note
const EMBED = document.body.classList.contains('embed');
const $ = (id) => document.getElementById(id);
const SHELLS = new Set(['bash', 'sh', 'zsh', 'fish', 'dash', 'login']);

const S = {
  status: null, tabs: [], tab: '', ws: null, seq: 0, pending: new Map(), size: null,
  frames: 0, lastAt: performance.now(), stillTimer: 0, stillSeq: 0, castSeq: 0, settling: false, castQuietUntil: 0,
  steps: new Map(), since: 0, names: new Map(), started: false, view: 'loading', known: null, popup: null, mainFrame: '',
  loading: false, dialog: null, answers: true, page: '', probing: null, cast: '', still: '', imageOf: 'still', refit: false, fitting: 0,
};

// ---- helpers ---------------------------------------------------------------------------------------------------------------------
// background: a timer's read (app/background.js); without it the call waits for a box that is away, and the connection card says so
async function api(path, { background = false, ...opts } = {}) {
  const init = { cache: 'no-store', ...opts, headers: { 'Content-Type': 'application/json', ...(opts.headers || {}) } };
  const r = await pageRead(path, init, { background });
  let d = null;
  try { d = await r.json(); } catch (_) {}
  if (!r.ok) throw Object.assign(new Error((d && d.message) || `HTTP ${r.status}`), { data: d });
  return d;
}

const by = (background) => (url, init) => pageRead(url, init, { background });
const readBrowser = ({ background = false, ...options } = {}) => readGroup('browser', { ...options, background, by: by(background) });
const act = async (action, target) => (await actGroup('browser', action, target, {}, { by: by(false) })).result;

// The first look stays a ring until the page is drawn at its final size (or there is nothing to draw, or it failed); BOOT_MAX_MS at
// most, so a page that never settles still shows (and CSS alone shows it after 6 s if this script never runs).
const BOOT_MAX_MS = 8000;
function ready() {
  document.body.classList.remove('booting');
}
setTimeout(ready, BOOT_MAX_MS);

// What the stage shows, one state at a time (docs/browser.md, "The Browser page's states"):
//   live          the page
//   loading       no image yet: a small ring and a line (starting the browser, opening a tab)
//   switching     the last image, dimmed, under the ring, while another tab (or the same one, again) gets ready
//   reconnecting  the same: the socket dropped and comes back by itself; with a line once the box is known to answer
//   empty | failed | crashed | blocked   a card: what happened, what to do, one button that does it
const ART = {
  empty: '<svg viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="9" width="36" height="30" rx="4"/><path d="M6 17h36"/><circle cx="11" cy="13" r=".6" fill="currentColor"/><circle cx="15" cy="13" r=".6" fill="currentColor"/><path d="M24 23v10M19 28h10"/></svg>',
  failed: '<svg viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M24 7 4 41h40L24 7z"/><path d="M24 19v10"/><circle cx="24" cy="35" r=".8" fill="currentColor"/></svg>',
  blocked: '<svg viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="9" width="36" height="30" rx="4"/><path d="M6 17h36"/><rect x="15" y="22" width="18" height="11" rx="2"/><path d="M19 27.5h.01M24 27.5h.01M29 27.5h.01"/></svg>',
  crashed: '<svg viewBox="0 0 48 48" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="9" width="36" height="30" rx="4"/><path d="M6 17h36"/><path d="M18 25l4 4M22 25l-4 4M26 25l4 4M30 25l-4 4M19 34c3-2 7-2 10 0"/></svg>',
};
const CARDS = {
  empty: { title: 'browser.empty_title', text: 'browser.empty_text', act: 'browser.new_tab', run: () => newTab() },
  failed: { title: 'browser.failed_title', text: 'browser.failed_text', act: 'browser.retry', run: () => start() },
  crashed: { title: 'browser.crashed_title', text: 'browser.crashed_text', act: 'browser.reload', run: () => reloadCrashed() },
  blocked: { title: 'browser.blocked_title', text: 'browser.blocked_text', act: 'browser.reload', run: () => reloadBlocked() },
};
function view(kind, line = '') {
  S.view = kind;
  const stage = $('b-stage');
  const img = $('b-screen');
  const card = CARDS[kind];
  if (card || kind === 'loading') img.removeAttribute('src');
  stage.classList.toggle('switching', kind === 'switching' || kind === 'reconnecting');
  stage.dataset.view = kind;
  $('b-msg').hidden = !(kind === 'loading' || kind === 'reconnecting');
  $('b-msg').classList.toggle('under', kind === 'reconnecting');
  $('b-msg-text').textContent = line;
  $('b-state').hidden = !card;
  if (card) {
    $('b-state').dataset.kind = kind;
    $('b-state').setAttribute('role', kind === 'empty' ? 'status' : 'alert');
    $('b-state-art').innerHTML = ART[kind];
    $('b-state-title').textContent = t(card.title);
    $('b-state-text').textContent = t(card.text);
    $('b-state-act').textContent = t(card.act);
    paintFoot();
    ready();
  }
  if (kind !== 'live') progress(false);
}

async function syncTheme() {
  try {
    const d = await api('/api/theme');
    if (d && d.theme) {
      document.documentElement.dataset.theme = d.theme;
      try { localStorage.setItem('swarmbox-herdr-theme', d.theme); } catch (_) {}
    }
  } catch (_) {}
}

// ---- the state and the tabs ------------------------------------------------------------------------------------------------------
async function start() {
  if (!S.tab) view('loading', t('browser.starting'));
  try {
    await act('start');
    S.started = true;
    await refresh();
  } catch (_) {
    closeSocket();
    S.tab = '';
    view('failed');
  }
}

// Chromium lists its pages by their last activation, and the page brings the tab it shows to the front: in that order the chosen
// tab would jump to the first place at every switch. Tabs keep the place they first had instead; a new one goes last. The order is
// kept in this browser (localStorage), so it stays when the page opens again.
const ORDER_KEY = 'swarmbox-browser-tab-order';
function stableOrder(tabs) {
  let order = [];
  try { order = JSON.parse(localStorage.getItem(ORDER_KEY) || '[]'); } catch (_) {}
  if (!Array.isArray(order)) order = [];
  const live = new Set(tabs.map((x) => x.id));
  order = order.filter((id) => live.has(id));
  for (const x of tabs) if (!order.includes(x.id)) order.push(x.id);
  try { localStorage.setItem(ORDER_KEY, JSON.stringify(order)); } catch (_) {}
  const place = new Map(order.map((id, i) => [id, i]));
  return [...tabs].sort((a, b) => place.get(a.id) - place.get(b.id));
}

async function refresh({ background = false } = {}) {
  let d;
  try { d = await readBrowser({ background }); } catch (_) { S.answers = false; return; }
  S.answers = true;
  S.status = d;
  const listed = Array.isArray(d.tabs) ? d.tabs : [];
  S.tabs = stableOrder(listed);
  const fresh = S.known ? listed.filter((x) => !S.known.has(x.id)) : [];
  S.known = new Set(listed.map((x) => x.id));
  // a page of the tab on show opened another (a link to a new window, window.open): follow it, as a browser does
  const popup = S.popup && Date.now() - S.popup.at < POPUP_MS && fresh.find((x) => x.url === S.popup.url || fresh.length === 1);
  if (popup) {
    S.popup = null;
    S.tab = popup.id;
    connect(popup.id, { keep: true });
  } else if (!S.tabs.some((x) => x.id === S.tab)) {
    S.tab = listed.length ? listed[0].id : '';   // the one used last (Chromium's first), wherever it sits in the strip
    if (S.tab) connect(S.tab, { keep: true });
    else closeSocket();
  }
  if (S.started && !d.running) {   // stopped meanwhile (idle, or by hand): start it again, since somebody is looking
    S.started = false;
    start();
    return;
  }
  if (!S.tabs.length && d.running && S.view !== 'empty') view('empty');
  paintTabs();
  paintFoot();
  paintMode();
}

const BLANK = (u) => !u || u === 'about:blank';
function tabTitle(x) {
  if (BLANK(x.url) && (!x.title || BLANK(x.title))) return t('browser.new_tab');
  return x.title || x.url;
}

async function closeTab(id) {
  if (id === S.tab) {
    const i = S.tabs.findIndex((x) => x.id === id);
    const next = S.tabs[i + 1] || S.tabs[i - 1];
    S.tabs = S.tabs.filter((x) => x.id !== id);
    S.tab = next ? next.id : '';
    if (next) connect(next.id, { keep: true });
    else { closeSocket(); view('empty'); }
    paintTabs();
  }
  try { await act('close_tab', id); } catch (_) {}
  refresh();
}

async function newTab(url = 'about:blank') {
  try {
    const { tab } = await act('open_tab', url);
    if (tab && tab.id) {
      S.tab = tab.id;
      connect(tab.id, { keep: true });
    }
  } catch (_) {}
  await refresh();
  if (BLANK(url)) setTimeout(() => { $('b-url').value = ''; $('b-url').focus(); }, 50);
}

// a crashed tab comes back by loading its page again (Chromium gives it a new renderer)
// A page that showed a dialog before this socket came is frozen for it: Chromium answers none of its page commands and shows it no
// dialog to answer (a late session gets "No dialog is showing"); only an agent attached before the dialog can answer it. A reload,
// done by the browser itself, dismisses the dialog and frees the page.
const BLOCKED_MS = 1500;
function reloadBlocked() {
  view('loading', t('browser.opening'));
  send('Page.reload');
  setTimeout(() => { if (S.ws && !$('b-screen').getAttribute('src')) startCast(); }, 400);
}

function reloadCrashed() {
  view('switching');
  send('Page.reload');
  setTimeout(() => { if (S.ws) startCast(); }, 400);
}

function paintTabs() {
  const box = $('b-tabs');
  box.replaceChildren(...S.tabs.map((x) => {
    const on = x.id === S.tab;
    const pick = el('button', { type: 'button', class: 'b-pick', role: 'tab', 'aria-selected': on ? 'true' : 'false', title: x.url,
      onClick: () => { if (x.id !== S.tab) { S.tab = x.id; connect(x.id, { keep: true }); paintTabs(); } } },
    el('span', { class: 'b-dot', 'aria-hidden': 'true' }),
    el('span', { class: 'b-title', text: tabTitle(x) }));
    const close = el('button', { type: 'button', class: 'b-ico b-x', title: t('browser.close_tab'), 'aria-label': t('browser.close_tab'),
      onClick: () => closeTab(x.id) });
    close.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg>';
    return el('div', { class: `b-tab${on ? ' on' : ''}` }, pick, close);
  }));
}

function paintFoot() {
  const d = S.status || {};
  const live = S.ws && S.ws.readyState === 1;
  // no tab: nothing to be connected to, which is not "disconnected"
  $('b-live').textContent = S.tab ? `● ${live ? t('browser.live') : t('browser.disconnected')}` : '';
  $('b-live').classList.toggle('off', !live);
  $('b-mem').textContent = d.memory_kb ? t('browser.memory', { mb: Math.round(d.memory_kb / 1024) }) : '';
  $('b-conn').textContent = d.running ? t('browser.connections', { n: d.connections || 0 }) : '';
  $('b-idle').textContent = d.idle_minutes ? t('browser.idle_stop', { n: d.idle_minutes }) : (d.running ? t('browser.idle_never') : '');
}

function paintMode() {
  const d = S.status || {};
  const note = $('b-mode');
  if (d.remote) {
    note.hidden = false;
    $('b-mode-text').textContent = t('browser.remote', { url: d.remote });
  } else if (d.mode === 'isolated') {
    note.hidden = false;
    $('b-mode-text').textContent = t('browser.isolated');   // the mode changes in Settings > Browser only
  } else {
    note.hidden = true;
  }
}

// ---- the screencast ----------------------------------------------------------------------------------------------------------------
function send(method, params = {}) {
  if (!S.ws || S.ws.readyState !== 1) return Promise.resolve({});
  const id = ++S.seq;
  S.ws.send(JSON.stringify({ id, method, params }));
  return new Promise((r) => S.pending.set(id, r));
}

function closeSocket() {
  if (S.ws) {
    const ws = S.ws;
    S.ws = null;
    ws.onclose = null;
    try { ws.close(); } catch (_) {}
  }
  S.pending.clear();
}

function viewport() {
  const r = $('b-stage').getBoundingClientRect();
  const dpr = $('b-hidpi').checked ? Math.min(3, Math.max(1, window.devicePixelRatio || 1)) : 1;
  const width = Math.max(320, Math.round(r.width));
  const height = Math.max(240, Math.round(r.height));
  return { width, height, deviceScaleFactor: dpr, mobile: width < 700 };
}

// ---- the size log ----------------------------------------------------------------------------------------------------------------
// What this viewer sees of the sizes (docs/browser.md, "When the page shows at the wrong size"), written by the box one line per
// change: what was asked of the page (want), what the page has (page: its size, pixel ratio and zoom, read every PROBE_MS), what the
// images are (cast, still), where they show (box) and this window. Sizes only: no address, no text.
const PROBE_MS = 2000;
const VIEWER = Math.random().toString(36).slice(2, 8);
const sizes = { last: '', queue: [] };
const wh = (w, h) => `${Math.round(w)}x${Math.round(h)}`;

function sizeFields() {
  const r = $('b-screen').getBoundingClientRect();
  const stage = $('b-stage').getBoundingClientRect();
  let top = window;
  try { if (window.top.innerWidth) top = window.top; } catch (_) {}   // the panel's frame has no zoom of its own: the Studio's window has
  const v = S.size;
  return {
    want: v ? `${wh(v.width, v.height)}@${v.deviceScaleFactor}` : '', mobile: v && v.mobile ? 'yes' : 'no', page: S.page, cast: S.cast, still: S.still,
    box: wh(r.width, r.height), stage: wh(stage.width, stage.height), window: wh(top.innerWidth, top.innerHeight), outer: wh(top.outerWidth, top.outerHeight),
    dpr: Number(window.devicePixelRatio.toFixed(3)), pinch: Number((top.visualViewport ? top.visualViewport.scale : 1).toFixed(3)),
  };
}

function logSize(event) {
  const f = sizeFields();
  const now = JSON.stringify(f);
  if (event === 'change' && (S.fitting || S.view !== 'live' || now === sizes.last)) return;
  sizes.last = now;
  sizes.queue.push({ event, at: Date.now(), fields: { viewer: VIEWER, tab: S.tab.slice(0, 8), panel: EMBED ? 'yes' : 'no', ...f, conns: (S.status && S.status.connections) || 0 } });
  if (sizes.queue.length > 60) sizes.queue.shift();
}

function flushSizes() {
  if (!sizes.queue.length) return;
  const now = Date.now();
  const entries = sizes.queue.splice(0).map((e) => ({ event: e.event, fields: { ...e.fields, ago: now - e.at } }));   // ago: ms before the line's time
  api('/api/browser/size-log', { method: 'POST', body: JSON.stringify({ entries }), background: true }).catch(() => {});
}

const PAGE_SIZE_JS = '`${innerWidth}x${innerHeight}@${+devicePixelRatio.toFixed(3)}_z${+(window.visualViewport ? visualViewport.scale : 1).toFixed(3)}`';
async function readPageSize() {
  const ws = S.ws;
  const r = await send('Runtime.evaluate', { expression: PAGE_SIZE_JS, returnByValue: true, silent: true });
  const got = r.result && r.result.result && r.result.result.value;
  if (S.ws === ws && typeof got === 'string') S.page = got;
}

async function probeSize() {
  const ws = S.ws;
  if (S.view !== 'live' || !ws || S.probing === ws) return;   // one question at a time: a page held by a dialog answers none
  S.probing = ws;
  await readPageSize();
  if (S.ws !== ws) return;
  S.probing = null;
  logSize('change');
}

// The page's own size right after one was set, in one line; a page held by a dialog does not answer, and the line goes without it
async function logFit() {
  const mine = S.castSeq;
  S.page = '';
  S.fitting = mine;
  await Promise.race([readPageSize(), new Promise((r) => setTimeout(r, 1500))]);
  if (mine !== S.castSeq) return;   // sized again meanwhile: that one writes the line
  S.fitting = 0;
  logSize(S.refit ? 'refitted' : 'fit');
  S.refit = false;
}

// Fit to this screen: the tab on a new socket, whose size wins over any other viewer's (Chromium ignores a size sent twice on one)
function refit() {
  if (!S.tab) return;
  logSize('refit');
  S.refit = true;
  connect(S.tab, { keep: true });
  $('b-screen').focus();
}

function showImage(format, data) {
  $('b-screen').src = `data:image/${format};base64,${data}`;
}

async function still() {
  const r = await send('Page.captureScreenshot', STILL_SHOT);
  if (r.result && r.result.data) showStill(r.result.data);
}

function showStill(data) {
  S.imageOf = 'still';
  showImage('jpeg', data);
}

function scheduleStill() {
  clearTimeout(S.stillTimer);
  if (!$('b-still').checked) return;
  const mine = ++S.stillSeq;
  S.stillTimer = setTimeout(async () => {
    const r = await send('Page.captureScreenshot', STILL_SHOT);
    if (mine === S.stillSeq && r.result && r.result.data) showStill(r.result.data);
  }, STILL_MS);
}

// The page's own next two paints: by then it has laid itself out at the size just set (fonts, media queries, zoom)
const CAST_QUIET_MS = 250;
// The sharp image of a still page, at the viewer's full pixel ratio: a JPEG of high quality, not a PNG. A PNG of a page of photos is
// 1.7 MB at 2x and 3.2 MB at 3x in one websocket message, which a tunnel drops (the page then reconnected forever); this is 4 to 5
// times smaller and still sharp at 2x, captchas included.
const STILL_SHOT = { format: 'jpeg', quality: 92 };
const SETTLE_JS = 'new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(() => r(1))))';

// A new size: frames of the old one are dropped (S.settling) until a screenshot taken after the page laid out again shows; the image
// keeps one box in CSS pixels, so a JPEG frame and a PNG of slightly other sizes show at the same place and scale.
async function startCast() {
  const v = viewport();
  S.size = v;
  const mine = ++S.castSeq;
  S.settling = true;
  const img = $('b-screen');
  img.style.width = `${v.width}px`;
  img.style.height = `${v.height}px`;
  // Chromium answers a socket's commands in order: the size is set before the page's paints are awaited, with no wait between them.
  // The tab comes to the front first: Chromium freezes the ones behind (no paints, so the wait below would last its whole timeout).
  send('Page.bringToFront');
  send('Page.stopScreencast');
  send('Emulation.setDeviceMetricsOverride', v);
  send('Emulation.setTouchEmulationEnabled', { enabled: v.mobile });
  await Promise.race([send('Runtime.evaluate', { expression: SETTLE_JS, awaitPromise: true }), new Promise((r) => setTimeout(r, 1500))]);
  await still();
  if (mine !== S.castSeq) return;
  S.settling = false;
  if (S.view !== 'crashed') view('live');
  logFit();
  S.castQuietUntil = Date.now() + CAST_QUIET_MS;
  await send('Page.startScreencast', { format: 'jpeg', quality: 80, maxWidth: Math.round(v.width * v.deviceScaleFactor),
    maxHeight: Math.round(v.height * v.deviceScaleFactor), everyNthFrame: 1 });
  if (img.getAttribute('src')) requestAnimationFrame(ready);
}

// keep: another tab of the same browser (a switch): the last image stays, dimmed under a ring, until the new tab's first sharp one.
// background: the reconnect of a timer, after the socket closed (a background request, app/background.js)
function connect(id, { keep = false, background = false } = {}) {
  closeSocket();
  hideDialog();
  const img = $('b-screen');
  if (!id) return;
  if (keep && img.getAttribute('src')) view(keep === 'reconnect' ? 'reconnecting' : 'switching', keep === 'reconnect' && S.answers ? t('browser.reconnecting') : '');
  else view('loading', t('browser.opening'));
  if (document.hidden) return;
  const proto = location.protocol === 'https:' ? 'wss' : 'ws';
  const url = `${proto}://${location.host}/ws/browser/${encodeURIComponent(id)}`;
  const ws = new WebSocket(background ? backgroundUrl(url) : url);
  S.ws = ws;
  ws.onopen = async () => {
    S.retryMs = 0;
    paintFoot();
    // sent together, not one after the other: through a tunnel each wait is a round trip
    const enabled = send('Page.enable');
    // Page.enable unanswered while the browser itself answers: the page is held (a dialog from before, or a busy script)
    Promise.race([enabled.then(() => 'ok'), new Promise((r) => setTimeout(() => r('held'), BLOCKED_MS))]).then(async (how) => {
      if (how !== 'held' || S.ws !== ws) return;
      const h = await Promise.race([send('Page.getNavigationHistory'), new Promise((r) => setTimeout(() => r(null), 1000))]);
      if (h && S.ws === ws && S.view !== 'live') view('blocked');
    });
    send('Inspector.enable');
    send('Page.getFrameTree').then((r) => { S.mainFrame = r.result ? r.result.frameTree.frame.id : ''; });
    send('Page.getNavigationHistory').then((h) => {
      if (h.result && document.activeElement !== $('b-url')) $('b-url').value = h.result.entries[h.result.currentIndex].url;
      paintNav(h.result);
    });
    await startCast();
  };
  ws.onmessage = (ev) => {
    let m;
    try { m = JSON.parse(ev.data); } catch (_) { return; }
    if (m.id && S.pending.has(m.id)) { S.pending.get(m.id)(m); S.pending.delete(m.id); return; }
    if (m.method === 'Page.screencastFrame') {
      send('Page.screencastFrameAck', { sessionId: m.params.sessionId });
      // drawn at the size before the last change, or the frame Chromium sends as the cast starts, of a page that did not change: at
      // 1x (its frames always are), it would blur the sharp screenshot just shown
      if (S.settling || Date.now() < S.castQuietUntil) return;
      S.frames++;
      S.imageOf = 'cast';
      scheduleStill();
      showImage('jpeg', m.params.data);
    } else if (m.method === 'Inspector.targetCrashed') {
      view('crashed');
    } else if (m.method === 'Page.javascriptDialogOpening') {
      showDialog(m.params);
    } else if (m.method === 'Page.javascriptDialogClosed') {
      hideDialog();
      // the page was held while the screencast began (its commands waited behind the dialog): begin it again, on the page now free
      if (!$('b-screen').getAttribute('src')) startCast();
    } else if (m.method === 'Page.frameStartedLoading' && m.params.frameId === S.mainFrame) {
      progress(true);
    } else if (m.method === 'Page.frameStoppedLoading' && m.params.frameId === S.mainFrame) {
      progress(false);
    } else if (m.method === 'Page.windowOpen') {
      S.popup = { url: m.params.url, at: Date.now() };
      setTimeout(refresh, 250);
      setTimeout(refresh, 1200);
    } else if (m.method === 'Page.frameNavigated' && !m.params.frame.parentId) {
      S.mainFrame = m.params.frame.id;
      if (document.activeElement !== $('b-url')) $('b-url').value = m.params.frame.url;
      $('b-url-form').classList.toggle('secure', m.params.frame.url.startsWith('https:'));
      send('Page.getNavigationHistory').then((h) => paintNav(h.result));
      setTimeout(refresh, 300);
    }
  };
  ws.onclose = (e) => {
    if (S.ws !== ws) return;
    S.ws = null;
    paintFoot();
    if (S.view === 'live') view('reconnecting');   // with no words yet: the box may be away, which the connection card says
    // 400 ms, then twice as long after each socket that closes without opening, 30 s at most: a box that is away (a VM that sleeps)
    // is not knocked on every 400 ms
    S.retryMs = Math.min(S.retryMs ? S.retryMs * 2 : 400, 30000);
    setTimeout(async () => {
      await refresh({ background: true });
      if (!S.ws && S.tab === id && !document.hidden) connect(id, { keep: 'reconnect', background: true });
    }, S.retryMs);
  };
}

function showDialog(p) {
  S.dialog = p;
  let host = '';
  try { host = new URL(p.url).host; } catch (_) {}
  $('b-dialog-title').textContent = host ? t('browser.dialog_from', { host }) : t('browser.dialog_page');
  $('b-dialog-text').textContent = p.message || '';
  const input = $('b-dialog-input');
  input.hidden = p.type !== 'prompt';
  input.value = p.defaultPrompt || '';
  $('b-dialog-cancel').hidden = p.type === 'alert';
  $('b-dialog').hidden = false;
  ready();
  setTimeout(() => (p.type === 'prompt' ? input : $('b-dialog-ok')).focus(), 0);
}

function hideDialog() {
  S.dialog = null;
  $('b-dialog').hidden = true;
}

function answerDialog(accept) {
  if (!S.dialog) return;
  const promptText = S.dialog.type === 'prompt' ? $('b-dialog-input').value : undefined;
  send('Page.handleJavaScriptDialog', { accept, promptText });
  hideDialog();
  $('b-screen').focus();
}

// the page loading: a thin bar under the address, and Reload turns into Stop
function progress(on) {
  S.loading = on;
  $('b-progress').hidden = !on;
  const b = $('b-reload');
  b.classList.toggle('stop', on);
  const word = t(on ? 'browser.stop' : 'browser.reload');
  b.title = word;
  b.setAttribute('aria-label', word);
}

function paintNav(h) {
  $('b-back').disabled = !(h && h.currentIndex > 0);
  $('b-fwd').disabled = !(h && h.currentIndex < h.entries.length - 1);
}

async function go(delta) {
  const h = (await send('Page.getNavigationHistory')).result;
  const e = h && h.entries[h.currentIndex + delta];
  if (e) send('Page.navigateToHistoryEntry', { entryId: e.id });
}

// What was typed in the address bar, as an address: a scheme is kept; a host (a dot, or localhost, or an IP, with no space) gets
// https:// (http:// for this machine's own addresses); anything else is searched for.
export function toUrl(s) {
  const u = s.trim();
  if (/^(https?|about|data|file|chrome):/i.test(u)) return u;
  if (/^(localhost|127\.\d+\.\d+\.\d+|\[::1\])(:\d+)?(\/|$)/i.test(u)) return `http://${u}`;
  if (!/\s/.test(u) && /^[^/?#]+\.[a-z]{2,}(:\d+)?([/?#]|$)/i.test(u)) return `https://${u}`;
  if (!/\s/.test(u) && /^\d+\.\d+\.\d+\.\d+(:\d+)?([/?#]|$)/.test(u)) return `http://${u}`;
  return `https://www.google.com/search?q=${encodeURIComponent(u)}`;
}

// ---- input -------------------------------------------------------------------------------------------------------------------------
function point(e) {
  const r = $('b-screen').getBoundingClientRect();
  const v = S.size || viewport();
  return { x: (e.clientX - r.left) * v.width / r.width, y: (e.clientY - r.top) * v.height / r.height };
}
const BUTTON = (e) => (e.button === 2 ? 'right' : e.button === 1 ? 'middle' : 'left');
const KEYS = { Enter: 13, Backspace: 8, Tab: 9, Escape: 27, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, Delete: 46,
  Home: 36, End: 35, PageUp: 33, PageDown: 34 };

function key(e) {
  const code = KEYS[e.key];
  if (!code) return false;
  const k = { key: e.key, code: e.code || e.key, windowsVirtualKeyCode: code, nativeVirtualKeyCode: code };
  send('Input.dispatchKeyEvent', { type: 'rawKeyDown', ...k });
  if (e.key === 'Enter') send('Input.dispatchKeyEvent', { type: 'char', text: '\r', ...k });
  send('Input.dispatchKeyEvent', { type: 'keyUp', ...k });
  return true;
}

// The mouse pointer over the page: a screencast carries no cursor, so the page is asked what is under the pointer (at most one
// question at a time, the latest point wins) and the image takes the same cursor: a hand over a link, a caret over text.
const CURSOR_JS = `((x, y) => {
  const el = Document.prototype.elementFromPoint.call(document, x, y);
  if (!el) return 'default';
  const c = getComputedStyle(el).cursor;
  if (c && c !== 'auto') return c;
  if (el.closest('a[href], area[href], [onclick]')) return 'pointer';
  if (el.closest('input:not([type=button]):not([type=submit]):not([type=checkbox]):not([type=radio]), textarea, [contenteditable=""], [contenteditable=true]')) return 'text';
  return 'default';
})`;
const CURSORS = /^(default|pointer|text|move|grab|grabbing|not-allowed|crosshair|help|wait|progress|zoom-in|zoom-out|copy|cell|col-resize|row-resize|[nsew]{1,2}-resize|vertical-text|context-menu|none)$/;
const cursor = { busy: false, next: null };
function askCursor(p) {
  cursor.next = p;
  if (cursor.busy || !S.ws) return;
  cursor.busy = true;
  const q = cursor.next;
  cursor.next = null;
  const ws = S.ws;
  const done = (c) => {
    if (!cursor.busy) return;
    cursor.busy = false;
    if (typeof c === 'string' && S.ws === ws) $('b-screen').style.cursor = CURSORS.test(c) ? c : 'default';
    if (cursor.next) askCursor(cursor.next);
  };
  // a page held by a dialog answers nothing: the next question goes after a while
  setTimeout(() => done(null), 1000);
  send('Runtime.evaluate', { expression: `${CURSOR_JS}(${q.x}, ${q.y})`, returnByValue: true, silent: true })
    .then((r) => done(r.result && r.result.result && r.result.result.value));
}

// Paste this device's text where the page's focus is. The page first gets a paste event of its own (an editor, or a code split over
// several boxes, takes it itself: then it answers true); else the text is typed there. A frame of another site cannot be reached by
// the event and gets the text alone.
const PASTE_JS = `((text) => {
  let el = document.activeElement;
  for (;;) {
    let inner = null;
    try { inner = (el.shadowRoot && el.shadowRoot.activeElement) || (el.contentDocument && el.contentDocument.activeElement); } catch (_) {}
    if (!inner) break;
    el = inner;
  }
  if (!el) return false;
  const data = new DataTransfer();
  data.setData('text/plain', text);
  return !el.dispatchEvent(new ClipboardEvent('paste', { clipboardData: data, bubbles: true, cancelable: true, composed: true }));
})`;
async function paste(text) {
  const ws = S.ws;
  const r = await send('Runtime.evaluate', { expression: `${PASTE_JS}(${JSON.stringify(text)})`, returnByValue: true, silent: true, userGesture: true });
  const taken = r && r.result && r.result.result && r.result.result.value === true;
  if (!taken && S.ws === ws) send('Input.insertText', { text });   // not in another tab, when the switch came first
}

function bindInput() {
  const img = $('b-screen');
  // each kind of image has a size that stays the same while nothing is wrong: a new one is a line of the size log
  img.addEventListener('load', () => {
    S[S.imageOf === 'cast' ? 'cast' : 'still'] = wh(img.naturalWidth, img.naturalHeight);
    if (!S.settling) logSize('change');
  });
  img.addEventListener('contextmenu', (e) => e.preventDefault());
  img.addEventListener('pointerdown', (e) => {
    if (e.pointerType === 'touch') return;   // a touch is a tap or a scroll, decided at its end
    img.focus();
    img.setPointerCapture(e.pointerId);
    send('Input.dispatchMouseEvent', { type: 'mousePressed', ...point(e), button: BUTTON(e), clickCount: 1 });
  });
  img.addEventListener('pointerup', (e) => {
    if (e.pointerType === 'touch') return;
    send('Input.dispatchMouseEvent', { type: 'mouseReleased', ...point(e), button: BUTTON(e), clickCount: 1 });
  });
  img.addEventListener('pointermove', (e) => {
    if (e.pointerType === 'touch') return;
    const p = point(e);
    send('Input.dispatchMouseEvent', { type: 'mouseMoved', ...p, button: e.buttons ? 'left' : 'none' });
    if (!e.buttons) askCursor(p);
  });
  img.addEventListener('wheel', (e) => {
    e.preventDefault();
    send('Input.dispatchMouseEvent', { type: 'mouseWheel', ...point(e), deltaX: e.deltaX, deltaY: e.deltaY });
  }, { passive: false });
  // touch: a short touch that hardly moved is a tap (a click where it began), else it scrolled the page as it went
  let touch = null;
  const stage = $('b-stage');
  stage.addEventListener('touchstart', (e) => {
    const p = e.touches[0];
    touch = { x: p.clientX, y: p.clientY, lastY: p.clientY, lastX: p.clientX, at: Date.now(), moved: false };
  }, { passive: true });
  stage.addEventListener('touchmove', (e) => {
    if (!touch) return;
    const p = e.touches[0];
    if (Math.abs(p.clientX - touch.x) + Math.abs(p.clientY - touch.y) > 8) touch.moved = true;
    if (touch.moved) {
      send('Input.dispatchMouseEvent', { type: 'mouseWheel', ...point(p), deltaX: (touch.lastX - p.clientX) * 2, deltaY: (touch.lastY - p.clientY) * 2 });
      touch.lastX = p.clientX;
      touch.lastY = p.clientY;
    }
  }, { passive: true });
  stage.addEventListener('touchend', () => {
    if (touch && !touch.moved && Date.now() - touch.at < 500) {
      const at = point({ clientX: touch.x, clientY: touch.y });
      send('Input.dispatchMouseEvent', { type: 'mousePressed', ...at, button: 'left', clickCount: 1 });
      send('Input.dispatchMouseEvent', { type: 'mouseReleased', ...at, button: 'left', clickCount: 1 });
    }
    touch = null;
  }, { passive: true });
  const kbd = $('b-kbd');
  img.addEventListener('keydown', (e) => {
    // the browser pastes for sure only where text can go: the hidden text area takes the focus for the paste, which gives it back
    if ((e.metaKey || e.ctrlKey) && !e.altKey && e.key.toLowerCase() === 'v') kbd.focus({ preventScroll: true });
    if (e.metaKey || e.ctrlKey) return;
    if (key(e)) e.preventDefault();
    else if (e.key.length === 1) { e.preventDefault(); send('Input.insertText', { text: e.key }); }
  });
  // the phone's keyboard: what is typed in the hidden text area goes to the page, the area stays empty
  kbd.addEventListener('keydown', (e) => { if (key(e)) e.preventDefault(); });
  kbd.addEventListener('input', () => {
    if (kbd.value) send('Input.insertText', { text: kbd.value });
    kbd.value = '';
  });
  $('b-kbd-btn').addEventListener('click', () => kbd.focus());
  for (const target of [img, kbd]) {
    target.addEventListener('paste', (e) => {
      const text = (e.clipboardData && e.clipboardData.getData('text/plain')) || '';
      e.preventDefault();
      if (text) paste(text);
      if (!matchMedia('(pointer: coarse)').matches) img.focus();   // on a phone the text area keeps its keyboard up
    });
  }
}

// ---- the agents' steps -----------------------------------------------------------------------------------------------------------
async function loadNames({ background = false } = {}) {
  try {
    const d = await api('/api/tabs', { background });
    // a terminal's id is its address (t12), as HC_TERMINAL_ID names it in the journal
    S.names = new Map((d.terminals || []).map((x) => {
      const labels = x.labels || {};
      const fg = String((x.foreground && x.foreground.name) || '');
      const agent = labels['swarmbox.agent'] || (x.status && x.status.app) || (SHELLS.has(fg) ? '' : fg);
      return [x.address || x.id, { agent: String(agent || ''), title: String(labels['swarmbox.title'] || x.name || '') }];
    }));
  } catch (_) {}
}

function who(e) {
  const n = S.names.get(e.term);
  const folder = String(e.cwd || '').replace(/\/+$/, '').split('/').pop();
  return { agent: (n && (n.agent || n.title)) || folder || e.term || 'agent', where: (n && n.title) || folder || e.term || '' };
}

// A step's arguments in one line: its main one first (an address, a value typed, an element), then the others as key=value;
// pageId, which every call of chrome-devtools-mcp carries, is left out.
const MAIN_ARGS = ['url', 'value', 'text', 'key', 'uid'];
const QUIET_ARGS = new Set(['pageId']);
export function argsText(a) {
  if (!a || typeof a !== 'object') return '';
  const mainKey = MAIN_ARGS.find((k) => typeof a[k] === 'string' && a[k]);
  const rest = Object.entries(a).filter(([k]) => k !== mainKey && !QUIET_ARGS.has(k))
    .map(([k, v]) => `${k}=${typeof v === 'string' ? v : JSON.stringify(v)}`).join(' ');
  return [mainKey ? a[mainKey] : '', rest].filter(Boolean).join('  ');
}

async function loadActivity({ background = false } = {}) {
  let d;
  try { d = await readBrowser({ view: 'activity', query: { since: S.since }, background }); } catch (_) { return; }
  for (const e of d.steps) {
    S.since = Math.max(S.since, Number(e.at) || 0);
    const k = `${e.pid}:${JSON.stringify(e.id)}`;
    const step = S.steps.get(k) || {};
    if (e.kind === 'call') Object.assign(step, { call: e });
    else if (e.kind === 'result') Object.assign(step, { result: e });
    S.steps.set(k, step);
  }
  while (S.steps.size > 200) S.steps.delete(S.steps.keys().next().value);
  paintSteps();
}

function paintSteps() {
  const list = [...S.steps.values()].filter((s) => s.call).sort((a, b) => b.call.at - a.call.at);
  const box = $('b-steps');
  if (!list.length) {
    box.replaceChildren(el('p', { class: 'b-empty', text: t('browser.activity_empty') }));
  } else {
    const now = Date.now();
    box.replaceChildren(...list.slice(0, 120).map((s) => {
      const w = who(s.call);
      const time = new Date(s.call.at).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' });
      const res = s.result
        ? el('span', { class: `res ${s.result.ok ? 'ok' : 'bad'}`, text: [s.result.text, t('browser.activity_ms', { ms: s.result.ms })].filter(Boolean).join(' · ') })
        : el('span', { class: 'res', text: t('browser.activity_running') });
      return el('div', { class: `b-step${now - s.call.at < RECENT_MS ? ' fresh' : ''}`, title: w.where },
        el('span', { class: 'who', text: w.agent }), el('span', { class: 'tool', text: s.call.tool }), el('span', { class: 'when', text: time }),
        el('span', { class: 'args', text: argsText(s.call.args) }), res);
    }));
  }
  const last = list[0];
  const busy = last && (!last.result || Date.now() - last.call.at < RECENT_MS);
  $('b-agent').hidden = !busy;
  if (busy) {
    $('b-agent-text').replaceChildren(
      t('browser.using', { agent: who(last.call).agent }), ' · ',
      t('browser.last_step', { step: '' }), el('code', { text: `${last.call.tool} ${argsText(last.call.args)}`.trim().slice(0, 90) }));
  }
}

// ---- wiring ----------------------------------------------------------------------------------------------------------------------
function bind() {
  $('b-state-act').addEventListener('click', () => { const c = CARDS[S.view]; if (c) c.run(); });
  $('b-new').addEventListener('click', () => newTab());
  $('b-dialog-ok').addEventListener('click', () => answerDialog(true));
  $('b-dialog-cancel').addEventListener('click', () => answerDialog(false));
  $('b-dialog').addEventListener('keydown', (e) => {
    if (e.key === 'Enter') { e.preventDefault(); answerDialog(true); }
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); answerDialog(S.dialog && S.dialog.type === 'alert'); }
  });
  $('b-url-form').addEventListener('submit', (e) => {
    e.preventDefault();
    let u = $('b-url').value.trim();
    if (!u) return;
    u = toUrl(u);
    if (!S.tab) newTab(u);   // no tab open: the address opens one
    else send('Page.navigate', { url: u });
    $('b-url').blur();
    $('b-screen').focus();
  });
  $('b-back').addEventListener('click', () => go(-1));
  $('b-fwd').addEventListener('click', () => go(1));
  $('b-reload').addEventListener('click', () => send(S.loading ? 'Page.stopLoading' : 'Page.reload'));
  $('b-opts').addEventListener('click', () => {
    const pop = $('b-pop');
    pop.hidden = !pop.hidden;
    $('b-refit').disabled = !S.tab;
    $('b-opts').setAttribute('aria-expanded', pop.hidden ? 'false' : 'true');
  });
  document.addEventListener('click', (e) => {
    if (!e.target.closest('.b-menu')) { $('b-pop').hidden = true; $('b-opts').setAttribute('aria-expanded', 'false'); }
  });
  $('b-refit').addEventListener('click', () => {
    $('b-pop').hidden = true;
    $('b-opts').setAttribute('aria-expanded', 'false');
    refit();
  });
  $('b-hidpi').addEventListener('change', startCast);
  $('b-still').addEventListener('change', () => { if ($('b-still').checked) still(); });
  const side = $('b-side');
  const setSide = (on) => {
    $('b-act').hidden = !on;
    side.classList.toggle('on', on);
    side.setAttribute('aria-pressed', on ? 'true' : 'false');
    try { localStorage.setItem('swarmbox-browser-steps', on ? '1' : '0'); } catch (_) {}
    clearTimeout(S.resizeTimer);
    S.resizeTimer = setTimeout(() => { if (S.ws) startCast(); }, 250);
  };
  let saved = null;
  try { saved = localStorage.getItem('swarmbox-browser-steps'); } catch (_) {}
  setSide(saved ? saved === '1' : window.innerWidth >= 1000);
  side.addEventListener('click', () => setSide($('b-act').hidden));
  window.addEventListener('resize', () => {
    clearTimeout(S.resizeTimer);
    S.resizeTimer = setTimeout(() => { if (S.ws) startCast(); }, 300);
  });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) closeSocket();
    else { refresh(); if (S.tab) connect(S.tab, { keep: true }); }
    paintFoot();
  });
  if (EMBED) {
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && document.activeElement !== $('b-screen') && document.activeElement !== $('b-kbd')) {
        window.parent.postMessage({ type: 'panel:close' }, location.origin);
      }
    });
  }
  bindInput();
}

function tick() {
  const now = performance.now();
  const dt = (now - S.lastAt) / 1000 || 1;
  S.lastAt = now;
  const img = $('b-screen');
  const live = S.ws && S.ws.readyState === 1;
  $('b-fps').textContent = live && img.naturalWidth ? `${t('browser.fps', { fps: (S.frames / dt).toFixed(0) })} · ${img.naturalWidth}×${img.naturalHeight}` : '';
  S.frames = 0;
}

// In the Studio's panel, the panel's own × and ↗ (it has no head of its own for this page): wired first and alone, so that the panel
// always closes, whatever else of the page fails.
function bindPanel() {
  if (!EMBED) return;
  const tell = (type) => window.parent.postMessage({ type }, location.origin);
  $('b-close')?.addEventListener('click', () => tell('panel:close'));
  $('b-popout')?.addEventListener('click', (e) => {
    if (e.button !== 0 || e.ctrlKey || e.metaKey || e.shiftKey) return;   // a modified click keeps the link's own new tab
    e.preventDefault();
    tell('panel:newtab');
  });
}

bindPanel();
applyI18n(document);
initPageBox({ retry: () => refresh() });
syncTheme();
bind();
paintSteps();
start();
loadNames();
loadActivity();
setInterval(() => { if (!document.hidden) refresh({ background: true }); }, POLL_MS);
setInterval(() => { if (!document.hidden) loadActivity({ background: true }); }, ACTIVITY_MS);
setInterval(() => { if (!document.hidden) loadNames({ background: true }); }, NAMES_MS);
setInterval(tick, 1000);
setInterval(() => { if (!document.hidden) { probeSize(); flushSizes(); } }, PROBE_MS);
