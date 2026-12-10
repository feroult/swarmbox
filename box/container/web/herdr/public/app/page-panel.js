// The Studio's own pages in a side panel (a full-screen sheet on a phone): the usage (/usage) and the previews (/previews),
// opened by their buttons of the Studio's toolbar (the dock at the bottom left), Alt+U / Alt+P or the palette, shown with ?embed=1
// in a frame. A page polls only while its panel is open (the frame goes back to about:blank on close). ↗ (or a
// Ctrl/Cmd/middle click on a button) opens the page in a browser tab of its own.
//
// A preview opened from the previews page shows in the panel too, one level down: its own frame (the gallery's stays loaded
// behind it), ‹ back to the gallery, its address, reload, and a desktop or phone width. ↗ then opens the preview itself.
//
// The embedded page talks back with postMessage: { type: 'panel:close' }, { type: 'panel:newtab' }, and from /previews
// { type: 'panel:preview', url, title }. A `bare` page (the browser) draws its own ↗ and × in its own top bar, so the panel's head
// is hidden for it: one bar, not two.
//
// While a frame loads, a line says so; when it fails (an error page instead of the Studio's own page, a preview whose server does
// not answer, or no `load` within FRAME_TIMEOUT_MS), a sentence and Retry show instead of a blank frame.

import { state } from './state.js';
import { t } from './i18n.js';
import { openDialog, closeDialog } from './dialog-focus.js';

export const PAGES = {
  usage: { url: '/usage', title: 'page.usage_panel', wide: true },
  previews: { url: '/previews', title: 'page.previews', wide: true },
  browser: { url: '/browser', title: 'page.browser_panel', wide: true, bare: true },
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
// The load of each frame: '' (none shown), 'loading', 'ok' or 'failed'; `page` is the panel's own page, `site` a preview in it.
const load = { page: '', site: '', timer: { page: null, site: null }, seq: { page: 0, site: 0 } };
export const frameLoad = () => ({ page: load.page, site: load.site });
const frameOf = (which) => byId(which === 'site' ? 'page-panel-site' : 'page-panel-frame');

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
  const frame = status === 'failed' ? frameOf(which) : null;
  if (frame) frame.src = 'about:blank';
  paintLoad();
}

// A frame is given an address: it loads until its `load`, its failure, or the timeout.
function watchLoad(which, url) {
  const seq = ++load.seq[which];
  settle(which, url ? 'loading' : '');
  if (!url) return;
  load.timer[which] = setTimeout(() => { if (load.seq[which] === seq && load[which] === 'loading') settle(which, 'failed'); },
    FRAME_TIMEOUT_MS);
  // A preview is of another origin, whose error page cannot be told from its own: ask its server whether it answers at all.
  if (which === 'site' && typeof fetch === 'function') {
    fetch(url, { method: 'HEAD', mode: 'no-cors', cache: 'no-store', credentials: 'omit' })
      .catch(() => { if (load.seq[which] === seq) settle(which, 'failed'); });
  }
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
  settle(which, which === 'page' && pageLoadFailed(frame) ? 'failed' : 'ok');
}

export function retryFrame() {
  if (state.pagePanelPreview) {
    reloadPreview();
    return;
  }
  const page = PAGES[state.pagePanel];
  const frame = byId('page-panel-frame');
  if (!page || !frame) return;
  frame.src = `${page.url}?embed=1`;
  watchLoad('page', frame.src);
}

// The panel's head and new-tab link for what it shows: the page, or the preview opened in it.
function paintHead() {
  const page = PAGES[state.pagePanel];
  if (!page) return;
  const sub = state.pagePanelPreview;
  const title = byId('page-panel-title');
  if (title) title.textContent = sub ? sub.title : t(page.title);
  const crumb = byId('page-panel-crumb');
  if (crumb) crumb.textContent = sub ? `${t(page.title)} ›` : '';
  show('page-panel-crumb', Boolean(sub));
  show('btn-panel-back', Boolean(sub));
  const newtab = byId('btn-panel-newtab');
  if (newtab) newtab.href = sub ? sub.url : page.url;
}

export function openPanel(name) {
  const page = PAGES[name];
  const backdrop = byId('page-panel-backdrop');
  const frame = byId('page-panel-frame');
  if (!page || !backdrop || !frame) return false;
  if (state.pagePanel === name && !state.pagePanelPreview) return true;
  if (state.pagePanel && state.pagePanel !== name) mark(state.pagePanel, false);
  if (state.pagePanelPreview) closePreview();
  if (state.pagePanel !== name) {
    frame.src = `${page.url}?embed=1`;
    watchLoad('page', frame.src);
  }
  state.pagePanel = name;
  frame.title = t(page.title);
  paintHead();
  byId('page-panel')?.classList.toggle('wide', page.wide);
  byId('page-panel')?.classList.toggle('bare', Boolean(page.bare));
  backdrop.classList.remove('hidden');
  mark(name, true);
  openDialog(backdrop, { initial: page.bare ? frame : byId('btn-panel-close') });
  return true;
}

export function closePanel() {
  if (!state.pagePanel) return;
  mark(state.pagePanel, false);
  if (state.pagePanelPreview) closePreview();
  state.pagePanel = '';
  const backdrop = byId('page-panel-backdrop');
  closeDialog(backdrop);
  backdrop?.classList.add('hidden');
  const frame = byId('page-panel-frame');
  if (frame) frame.src = 'about:blank';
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
  state.pagePanelPreview = { url, title: String(title || '').slice(0, 120) || url };
  site.src = url;
  watchLoad('site', url);
  site.title = state.pagePanelPreview.title;
  const link = byId('page-panel-url');
  if (link) {
    link.href = url;
    link.textContent = url.replace(/^https?:\/\//, '').replace(/\/$/, '');
  }
  setPreviewSize(state.pagePanelPreviewSize || 'desktop');
  byId('page-panel-frame')?.classList.add('hidden');
  show('page-panel-site-wrap', true);
  show('page-panel-bar', true);
  paintHead();
  return true;
}

// Back to the gallery, which stayed loaded behind the preview.
export function closePreview() {
  if (!state.pagePanelPreview) return;
  state.pagePanelPreview = null;
  const site = byId('page-panel-site');
  if (site) site.src = 'about:blank';
  watchLoad('site', '');
  show('page-panel-site-wrap', false);
  show('page-panel-bar', false);
  byId('page-panel-frame')?.classList.remove('hidden');
  paintHead();
}

export function reloadPreview() {
  const site = byId('page-panel-site');
  if (!state.pagePanelPreview || !site) return;
  site.src = 'about:blank';
  watchLoad('site', state.pagePanelPreview.url);
  setTimeout(() => { if (state.pagePanelPreview) site.src = state.pagePanelPreview.url; }, 0);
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
}
