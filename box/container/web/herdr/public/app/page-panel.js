// The Studio's own pages in a side panel (a full-screen sheet on a phone): the usage (/usage) and the previews (/previews),
// opened by their buttons of the Studio's toolbar (the dock at the bottom left), Alt+U / Alt+P or the palette, shown with ?embed=1
// in a frame. A page polls only while its panel is open (the frame goes back to about:blank on close). ↗ (or a
// Ctrl/Cmd/middle click on a button) opens the page in a browser tab of its own.
//
// A preview opened from the previews page shows in the panel too, one level down: its own frame (the gallery's stays loaded
// behind it), ‹ back to the gallery, its address, reload, and a desktop or phone width. ↗ then opens the preview itself.
//
// In the installed app a link to a preview of the box opens here without the gallery: the link sheet (`site`, link-router.js),
// the preview full screen under a slim bar of its name and address, reload, ↗ (the system browser) and ×. It stands above the file
// drawer (a link of a Markdown file opens over it), and the system's Back (Android's button, a swipe) closes it: it adds one
// history entry while it is open.
//
// The embedded page talks back with postMessage: { type: 'panel:close' }, { type: 'panel:newtab' }, and from /previews
// { type: 'panel:preview', url, title }. A `bare` page (the browser) draws its own ↗ and × in its own top bar, so the panel's head
// is hidden for it: one bar, not two.
//
// Behind a login (a tunnel, a cloud) a preview's address has a sign-in of its own, which no frame can show: the panel then shows a card
// that takes the window to it and back (preview-signin.js), instead of a blank frame.
//
// While a frame loads, a line says so; when it fails (an error page instead of the Studio's own page, or no `load` within
// FRAME_TIMEOUT_MS), a sentence and Retry show instead of a blank frame.

import { state } from './state.js';
import { t } from './i18n.js';
import { boxFetch } from './box-call.js';
import { openDialog, closeDialog } from './dialog-focus.js';
import { checkFrame, mayNeedSignIn, startSignIn, takeReturn } from './preview-signin.js';

export const PAGES = {
  usage: { url: '/usage', title: 'page.usage_panel', wide: true },
  previews: { url: '/previews', title: 'page.previews', wide: true },
  browser: { url: '/browser', title: 'page.browser_panel', wide: true, bare: true },
  site: { url: '', title: 'page.link_panel', wide: true, site: true },
};

let bound = false;
const byId = (id) => (typeof document !== 'undefined' ? document.getElementById(id) : null);
const buttons = (name) => (typeof document !== 'undefined' && document.querySelectorAll
  ? Array.from(document.querySelectorAll(`[data-panel="${name}"]`)) : []);
const mark = (name, on) => {
  for (const b of buttons(name)) {
    b.classList.toggle('active', on);
    b.setAttribute?.('aria-pressed', on ? 'true' : 'false');
  }
};
const show = (id, on) => byId(id)?.classList.toggle('hidden', !on);

export const FRAME_TIMEOUT_MS = 10000;
// The load of each frame: '' (none shown), 'loading', 'ok', 'failed' or (a preview) 'signin'; `page` is the panel's own page, `site` a preview in it.
const load = { page: '', site: '', timer: { page: null, site: null }, seq: { page: 0, site: 0 } };
export const frameLoad = () => ({ page: load.page, site: load.site });
const frameOf = (which) => byId(which === 'site' ? 'page-panel-site' : 'page-panel-frame');

// setFrame(which, url): the frame shows `url` in a new iframe element. A change of an iframe's src adds an entry to the window's
// history, so the system's Back (Android's button) stepped through blank pages after a panel closed; a new iframe's first page
// adds none. The page's own navigation inside the frame still adds its entries, as in a browser.
function setFrame(which, url) {
  const old = frameOf(which);
  if (!old) return null;
  if (typeof old.cloneNode !== 'function' || typeof old.replaceWith !== 'function') {
    old.src = url;
    return old;
  }
  const next = old.cloneNode(false);
  next.src = url;
  next.addEventListener('load', () => frameLoaded(which));
  old.replaceWith(next);
  return next;
}

// The line under the panel's head: a status, so its words are announced; built once, shown with `hidden`.
function loadNote() {
  let note = byId('page-panel-load');
  if (note) return note;
  const panel = byId('page-panel');
  if (!panel || typeof document === 'undefined' || typeof document.createElement !== 'function') return null;
  note = document.createElement('div');
  note.id = 'page-panel-load';
  note.setAttribute('role', 'status');
  note.hidden = true;
  const line = document.createElement('div');
  line.className = 's-note';
  const words = document.createElement('span');
  words.id = 'page-panel-load-words';
  const retry = document.createElement('button');
  retry.type = 'button';
  retry.className = 'conn-retry';
  retry.id = 'btn-panel-retry';
  retry.hidden = true;
  retry.addEventListener('click', retryFrame);
  line.append(words, retry);
  note.append(line);
  panel.insertBefore(note, byId('page-panel-frame'));
  return note;
}

// What the line says for the frame on show: the preview's when one is open, else the page's.
function paintLoad() {
  const status = state.pagePanelPreview ? load.site : load.page;
  const note = loadNote();
  if (!note) return;
  const words = byId('page-panel-load-words');
  const retry = byId('btn-panel-retry');
  note.hidden = status !== 'loading' && status !== 'failed';
  if (words) words.textContent = status === 'failed' ? t('page.panel_failed') : status === 'loading' ? t('page.panel_loading') : '';
  if (retry) {
    retry.textContent = t('page.panel_retry');
    retry.hidden = status !== 'failed';
  }
}

function settle(which, status) {
  if (load.timer[which]) clearTimeout(load.timer[which]);
  load.timer[which] = null;
  load[which] = status;
  // a failed frame goes blank (not the browser's error page, nor half a page) under the sentence; Retry loads it again
  if (status === 'failed') setFrame(which, 'about:blank');
  paintLoad();
}

// A frame is given an address: it loads until its `load`, its failure, or the timeout.
function watchLoad(which, url) {
  const seq = ++load.seq[which];
  settle(which, url ? 'loading' : '');
  if (!url) return;
  // A preview is of another origin, which the Studio's page may not fetch (its CSP has connect-src 'self'): no probe of its
  // server. A shared port with no server behind it answers the preview proxy's own page, which says so in the frame.
  load.timer[which] = setTimeout(() => { if (load.seq[which] === seq && load[which] === 'loading') frameFailed(which); }, FRAME_TIMEOUT_MS);
}

// The preview's sign-in check: '' (none), 'pending', or its answer; `loaded` is the frame's own `load`, `tried` the address whose
// sign-in just ended, so a card that comes again says that it did not help.
const signIn = { check: '', loaded: false, stop: null, tried: '' };

function loadSite(url) {
  const frame = setFrame('site', url || 'about:blank');
  watchLoad('site', url);
  signIn.stop?.();
  signIn.stop = null;
  signIn.loaded = false;
  signIn.check = url && mayNeedSignIn(url) ? 'pending' : '';
  paintSignIn();
  if (signIn.check) signIn.stop = checkSite(url);
  return frame;
}

function checkSite(url) {
  const seq = load.seq.site;
  return checkFrame(url, byId('page-panel-site-wrap'), (word) => { if (load.seq.site === seq) siteChecked(word); });
}

async function siteChecked(word) {
  signIn.stop = null;
  if (load.site !== 'loading') return;
  if (word === 'out') {
    // the box may be away, which is the connection card's to say: the preview then loads again once it answers
    const seq = load.seq.site;
    const asked = Date.now();
    try { await boxFetch('/api/health', { cache: 'no-store' }); } catch (_) { /* the card below says enough */ }
    if (load.seq.site !== seq || load.site !== 'loading') return;
    if (Date.now() - asked >= AWAY_MS) {
      reloadPreview();
      return;
    }
    signIn.check = word;
    setFrame('site', 'about:blank');
    settle('site', 'signin');
    paintSignIn();
    return;
  }
  signIn.check = word;
  if (word === 'in') signIn.tried = '';
  paintSignIn();
  if (signIn.loaded) settle('site', 'ok');
}

const originOf = (url) => { try { return new URL(url).origin; } catch (_) { return ''; } };

// The sign-in card over the preview's place, and the frame out of sight until the box has answered in it (no white flash before the card).
function paintSignIn() {
  const wrap = byId('page-panel-site-wrap');
  const on = load.site === 'signin';
  wrap?.classList.toggle('checking', signIn.check === 'pending');
  wrap?.classList.toggle('signin', on);
  const card = byId('panel-signin');
  if (!card) return;
  const had = !card.hidden;
  card.hidden = !on;
  const go = byId('btn-panel-signin');
  go?.classList.remove('is-busy');
  go?.removeAttribute('aria-busy');
  if (!on) return;
  const { url } = state.pagePanelPreview;
  const again = signIn.tried === originOf(url);
  const word = (id, key) => {
    const el = byId(id);
    el.setAttribute('data-i18n', key);
    el.textContent = t(key);
  };
  word('panel-signin-title', again ? 'page.signin_failed_title' : 'page.signin_title');
  word('panel-signin-text', again ? 'page.signin_failed_text' : 'page.signin_text');
  word('btn-panel-signin', again ? 'page.signin_again' : 'page.signin_go');
  const out = byId('btn-panel-signin-browser');
  out.href = url;
  // after a sign-in that did not help, the browser is the way that works: it takes the first place
  card.classList.toggle('again', again);
  go.className = again ? 'sbtn-ghost' : 'sbtn-primary';
  out.className = again ? 'sbtn-primary' : 'sbtn-ghost';
  if (!had) byId('panel-signin-title').focus?.({ preventScroll: true });
}

function goSignIn() {
  if (!state.pagePanelPreview || load.site !== 'signin') return;
  const go = byId('btn-panel-signin');
  if (go?.classList.contains('is-busy')) return;
  go?.classList.add('is-busy');
  go?.setAttribute('aria-busy', 'true');
  startSignIn({ ...state.pagePanelPreview, panel: state.pagePanel });
}

// Back at the Studio with the card on show (signed in elsewhere, or the window came back by its own Back): the preview shows by itself
// when its address answers now, and nothing moves when it does not.
function recheckSignIn() {
  if (load.site !== 'signin' || !state.pagePanelPreview || document.visibilityState === 'hidden') return;
  paintSignIn();
  signIn.stop?.();
  const seq = load.seq.site;
  signIn.stop = checkFrame(state.pagePanelPreview.url, byId('page-panel-site-wrap'), (word) => {
    signIn.stop = null;
    if (word === 'in' && load.seq.site === seq && load.site === 'signin') reloadPreview();
  });
}

// On the Studio's start: the preview whose sign-in just ended opens where it was asked for.
export function resumePreview() {
  const back = takeReturn();
  if (!back || !previewUrlOk(back.url)) return false;
  signIn.tried = originOf(back.url);
  if (back.panel === 'previews') openPanel('previews');
  return openSite(back.url, back.title);
}

// A frame did not load: for want of the box (then the connection card speaks, and the frame loads again once it answers), or for a reason
// of its own, which the sentence and Retry tell.
const AWAY_MS = 1000;
async function frameFailed(which) {
  const seq = load.seq[which];
  const asked = Date.now();
  setFrame(which, 'about:blank');   // not the browser's error page, while the box is asked
  try { await boxFetch('/api/health', { cache: 'no-store' }); } catch (_) { /* no card on this page: the sentence says it */ }
  if (load.seq[which] !== seq || load[which] !== 'loading') return;
  if (Date.now() - asked >= AWAY_MS) retryFrame();
  else settle(which, 'failed');
}

// The panel's own page is of this origin: an error page (the Studio's server down) leaves no document of ours to read, and an
// error answer says so in its navigation entry.
export function pageLoadFailed(frame) {
  try {
    const doc = frame.contentDocument;
    if (!doc) return true;
    const nav = frame.contentWindow?.performance?.getEntriesByType?.('navigation')?.[0];
    return Boolean(nav && nav.responseStatus >= 400);
  } catch (_) {
    return true;
  }
}

// A frame's `load` (bound by initPagePanel): about:blank is a close or a reload's first step, never the end of a load.
export function frameLoaded(which) {
  const frame = frameOf(which);
  if (!frame || load[which] !== 'loading' || String(frame.src).startsWith('about:')) return;
  if (which === 'site') signIn.loaded = true;
  if (which === 'site' && signIn.check === 'pending') return;   // the check says whether this is the preview (siteChecked)
  if (which === 'page' && pageLoadFailed(frame)) frameFailed(which);
  else settle(which, 'ok');
}

export function retryFrame() {
  if (state.pagePanelPreview) {
    reloadPreview();
    return;
  }
  const page = PAGES[state.pagePanel];
  if (!page || !byId('page-panel-frame')) return;
  setFrame('page', `${page.url}?embed=1`);
  watchLoad('page', `${page.url}?embed=1`);
}

// The panel's head and new-tab link for what it shows: the page, or the preview opened in it.
function paintHead() {
  const page = PAGES[state.pagePanel];
  if (!page) return;
  const sub = state.pagePanelPreview;
  const title = byId('page-panel-title');
  if (title) title.textContent = sub ? sub.title : t(page.title);
  const crumb = byId('page-panel-crumb');
  if (crumb) crumb.textContent = sub && !page.site ? `${t(page.title)} ›` : '';
  show('page-panel-crumb', Boolean(sub) && !page.site);
  show('btn-panel-back', Boolean(sub) && !page.site);
  // the link sheet's head says where the frame is (its host, beside the name) and has the reload the gallery's bar has
  const host = byId('page-panel-host');
  const where = sub ? shortAddress(sub.url) : '';
  if (host) {
    host.textContent = page.site && where !== sub?.title ? where : '';
    host.title = page.site && sub ? sub.url : '';
  }
  show('page-panel-host', Boolean(page.site && host?.textContent));
  show('btn-panel-site-reload', Boolean(page.site));
  const newtab = byId('btn-panel-newtab');
  if (newtab) {
    newtab.href = sub ? sub.url : page.url;
    // in the link sheet ↗ leaves the app for the system browser, and says so
    const key = page.site ? 'page.panel_browser' : 'page.panel_newtab';
    newtab.setAttribute?.('data-i18n-title', key);
    newtab.setAttribute?.('data-i18n-aria-label', key);
    newtab.title = t(key);
    newtab.setAttribute?.('aria-label', t(key));
  }
}

const shortAddress = (url) => String(url || '').replace(/^https?:\/\//, '').replace(/\/$/, '');

export function openPanel(name) {
  const page = PAGES[name];
  if (page && page.site) return false;   // the link sheet opens with its address (openSite)
  const backdrop = byId('page-panel-backdrop');
  const frame = byId('page-panel-frame');
  if (!page || !backdrop || !frame) return false;
  if (state.pagePanel === name && !state.pagePanelPreview) return true;
  if (state.pagePanel && state.pagePanel !== name) mark(state.pagePanel, false);
  if (state.pagePanelPreview) closePreview();
  const shown = state.pagePanel !== name ? setFrame('page', `${page.url}?embed=1`) : byId('page-panel-frame');
  if (state.pagePanel !== name) watchLoad('page', `${page.url}?embed=1`);
  state.pagePanel = name;
  shown.title = t(page.title);
  paintHead();
  byId('page-panel')?.classList.toggle('wide', page.wide);
  byId('page-panel')?.classList.toggle('bare', Boolean(page.bare));
  siteLook(false);
  backdrop.classList.remove('hidden');
  mark(name, true);
  openDialog(backdrop, { initial: page.bare ? shown : byId('btn-panel-close') });
  return true;
}

export function closePanel() {
  if (!state.pagePanel) return;
  mark(state.pagePanel, false);
  if (state.pagePanelPreview) dropPreview();
  state.pagePanel = '';
  const backdrop = byId('page-panel-backdrop');
  closeDialog(backdrop);
  backdrop?.classList.add('hidden');
  siteLook(false);
  leaveHistory();
  setFrame('page', 'about:blank');
  watchLoad('page', '');
}

export function togglePanel(name) {
  if (state.pagePanel === name) closePanel();
  else openPanel(name);
}

export function openPanelInNewTab() {
  const url = state.pagePanelPreview ? state.pagePanelPreview.url : PAGES[state.pagePanel]?.url;
  closePanel();
  if (url && typeof window !== 'undefined' && typeof window.open === 'function') window.open(url, '_blank', 'noopener');
}

// A preview's address is a web one of another origin than the Studio's (a preview is served on a host of its own), so the
// sandboxed frame that shows it, allowed its scripts and its origin, can never reach the Studio.
export function previewUrlOk(url) {
  let u;
  try { u = new URL(url); } catch (_) { return false; }
  if (u.protocol !== 'http:' && u.protocol !== 'https:') return false;
  return typeof location === 'undefined' || u.origin !== location.origin;
}

export function openPreview(url, title) {
  const site = byId('page-panel-site');
  if (state.pagePanel !== 'previews' || !site || !previewUrlOk(url)) return false;
  return showSite(url, title);
}

function showSite(url, title) {
  state.pagePanelPreview = { url, title: String(title || '').slice(0, 120) || url };
  const site = loadSite(url);
  site.title = state.pagePanelPreview.title;
  const link = byId('page-panel-url');
  if (link) {
    link.href = url;
    link.textContent = url.replace(/^https?:\/\//, '').replace(/\/$/, '');
  }
  // the link sheet shows the page at the width it has (no desktop/phone choice: that is the gallery bar's)
  const sheet = state.pagePanel === 'site';
  if (sheet) byId('page-panel-site-wrap')?.classList.toggle('phone', false);
  else setPreviewSize(state.pagePanelPreviewSize || 'desktop');
  byId('page-panel-frame')?.classList.add('hidden');
  show('page-panel-site-wrap', true);
  show('page-panel-bar', !sheet);
  paintHead();
  return true;
}

// openSite(url, title): a preview in the link sheet, full screen on a phone. From the previews panel it is that panel's preview
// (‹ goes back to the gallery); else whatever panel is open gives way to the sheet.
export function openSite(url, title) {
  const site = byId('page-panel-site');
  const backdrop = byId('page-panel-backdrop');
  const frame = byId('page-panel-frame');
  if (!site || !backdrop || !frame || !previewUrlOk(url)) return false;
  if (state.pagePanel === 'previews') return openPreview(url, title);
  const reopen = state.pagePanel === 'site';
  if (state.pagePanel && !reopen) {
    mark(state.pagePanel, false);
    if (state.pagePanelPreview) dropPreview();
    setFrame('page', 'about:blank');
    watchLoad('page', '');
  }
  state.pagePanel = 'site';
  byId('page-panel-frame').title = '';
  byId('page-panel')?.classList.add('wide');
  byId('page-panel')?.classList.remove('bare');
  siteLook(true);
  showSite(url, title);
  backdrop.classList.remove('hidden');
  if (!reopen) {
    // the focus starts on its name (a heading out of the Tab order): no ring on × after a tap, where the terminal's text field
    // had the focus; Tab goes on to reload, ↗ and ×, and Esc closes from anywhere
    openDialog(backdrop, { initial: byId('page-panel-title') });
    enterHistory();
  }
  return true;
}

// The link sheet's look: no gallery bar (its name, address and reload are in the head), above the file drawer.
function siteLook(on) {
  byId('page-panel')?.classList.toggle('site', on);
  byId('page-panel-backdrop')?.classList.toggle('site', on);
}

// One history entry while the link sheet is open, so the system's Back closes it instead of leaving the app; × takes it back.
// A page the preview opened inside its frame adds entries after it (Back steps back in the preview first, as in a browser), so ×
// goes back to the entry before the sheet's with the Navigation API where there is one (Chrome, Android), else one step.
let historyEntry = false;
let entryBefore = '';
const navApi = () => (typeof navigation !== 'undefined' && navigation && typeof navigation.traverseTo === 'function' ? navigation : null);
const onSheetEntry = () => Boolean(typeof history !== 'undefined' && history.state && history.state.sbLinkSheet);
function enterHistory() {
  if (historyEntry || typeof history === 'undefined' || typeof history.pushState !== 'function') return;
  try {
    entryBefore = navApi()?.currentEntry?.key || '';
    history.pushState({ ...(history.state || {}), sbLinkSheet: true }, '');
    historyEntry = true;
  } catch (_) { /* no history: Back leaves as before */ }
}
function leaveHistory() {
  if (!historyEntry) return;
  historyEntry = false;
  try {
    const nav = navApi();
    if (nav && entryBefore && nav.entries().some((e) => e.key === entryBefore)) {
      nav.traverseTo(entryBefore).finished?.catch?.(() => {});
    } else if (onSheetEntry()) {
      history.back();
    }
  } catch (_) {}
}
// popstate: the system's Back left the sheet's entry (a step back inside the preview's frame stays on it)
export function onHistoryBack() {
  if (!historyEntry || onSheetEntry()) return;
  historyEntry = false;   // the entry is behind us already: closing must not go back once more
  if (state.pagePanel === 'site') closePanel();
}

function dropPreview() {
  state.pagePanelPreview = null;
  loadSite('');
  show('page-panel-site-wrap', false);
  show('page-panel-bar', false);
}

// Back to the gallery, which stayed loaded behind the preview; the link sheet has no gallery: it closes.
export function closePreview() {
  if (!state.pagePanelPreview) return;
  if (state.pagePanel === 'site') {
    closePanel();
    return;
  }
  dropPreview();
  byId('page-panel-frame')?.classList.remove('hidden');
  paintHead();
}

export function reloadPreview() {
  if (!state.pagePanelPreview || !byId('page-panel-site')) return;
  const { url, title } = state.pagePanelPreview;
  loadSite(url).title = title;
}

export function setPreviewSize(size) {
  state.pagePanelPreviewSize = size === 'phone' ? 'phone' : 'desktop';
  byId('page-panel-site-wrap')?.classList.toggle('phone', state.pagePanelPreviewSize === 'phone');
  const group = typeof document !== 'undefined' && document.querySelectorAll
    ? document.querySelectorAll('.page-panel-sizes [data-size]') : [];
  for (const b of group) {
    const on = b.dataset.size === state.pagePanelPreviewSize;
    b.classList.toggle('is-on', on);
    b.setAttribute('aria-pressed', on ? 'true' : 'false');
  }
}

// A message of the embedded page. Only the panel's frame, of this origin, counts.
export function handlePanelMessage(ev) {
  const frame = byId('page-panel-frame');
  if (!frame || ev.source !== frame.contentWindow) return;
  if (typeof location !== 'undefined' && ev.origin !== location.origin) return;
  const d = ev.data || {};
  if (d.type === 'panel:close') closePanel();
  else if (d.type === 'panel:newtab') openPanelInNewTab();
  else if (d.type === 'panel:preview' && typeof d.url === 'string') openPreview(d.url, d.title);
}

// Esc: back to the gallery from a preview, else close the panel.
export function panelEscape() {
  if (state.pagePanelPreview) closePreview();
  else closePanel();
}

export function initPagePanel() {
  const backdrop = byId('page-panel-backdrop');
  if (bound || !backdrop) return;
  bound = true;
  // A plain click opens the panel; a Ctrl/Cmd/Shift or middle click keeps the link's own new browser tab.
  for (const name of Object.keys(PAGES)) {
    for (const b of buttons(name)) {
      b.addEventListener('click', (ev) => {
        if (ev.button !== 0 || ev.ctrlKey || ev.metaKey || ev.shiftKey || ev.altKey) return;
        ev.preventDefault();
        togglePanel(name);
      });
    }
  }
  backdrop.addEventListener('click', (ev) => { if (ev.target === backdrop) closePanel(); });
  byId('btn-panel-close')?.addEventListener('click', closePanel);
  byId('btn-panel-back')?.addEventListener('click', closePreview);
  byId('btn-panel-reload')?.addEventListener('click', reloadPreview);
  byId('btn-panel-site-reload')?.addEventListener('click', reloadPreview);
  byId('page-panel-frame')?.addEventListener('load', () => frameLoaded('page'));
  byId('page-panel-site')?.addEventListener('load', () => frameLoaded('site'));
  byId('btn-panel-newtab')?.addEventListener('click', (ev) => {
    ev.preventDefault();
    openPanelInNewTab();
  });
  if (typeof document !== 'undefined' && document.querySelectorAll) {
    for (const b of document.querySelectorAll('.page-panel-sizes [data-size]')) {
      b.addEventListener('click', () => setPreviewSize(b.dataset.size));
    }
  }
  window.addEventListener('message', handlePanelMessage);
  window.addEventListener('popstate', onHistoryBack);
  byId('btn-panel-signin')?.addEventListener('click', goSignIn);
  document.addEventListener('visibilitychange', recheckSignIn);
  window.addEventListener('pageshow', (ev) => { if (ev.persisted) recheckSignIn(); });
}
