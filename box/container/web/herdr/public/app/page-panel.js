// The Studio's own pages in a side panel (a full-screen sheet on a phone): the usage (/usage) and the previews (/previews),
// opened by their buttons of the Studio's toolbar (the dock at the bottom left), Alt+U / Alt+P or the palette, shown with ?embed=1
// in a frame. A page polls only while its panel is open (the frame goes back to about:blank on close). ↗ (or a
// Ctrl/Cmd/middle click on a button) opens the page in a browser tab of its own.
//
// A preview opened from the previews page shows in the panel too, one level down: its own frame (the gallery's stays loaded
// behind it), ‹ back to the gallery, its address, reload, and a desktop or phone width. ↗ then opens the preview itself.
//
// The embedded page talks back with postMessage: { type: 'panel:close' }, and from /previews { type: 'panel:preview', url, title }.

import { state, actions } from './state.js';
import { t } from './i18n.js';

export const PAGES = {
  usage: { url: '/usage', title: 'page.usage_panel', wide: true },
  previews: { url: '/previews', title: 'page.previews', wide: true },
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

// A toolbar button keeps no focus ring once what it opened is closed (with no terminal to take the focus, it would stay lit).
export function releaseDockFocus() {
  const a = typeof document !== 'undefined' ? document.activeElement : null;
  if (a && typeof a.closest === 'function' && a.closest('.studio-dock')) a.blur();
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
  if (state.pagePanel !== name) frame.src = `${page.url}?embed=1`;
  state.pagePanel = name;
  frame.title = t(page.title);
  paintHead();
  byId('page-panel')?.classList.toggle('wide', page.wide);
  backdrop.classList.remove('hidden');
  mark(name, true);
  byId('btn-panel-close')?.focus?.();
  return true;
}

export function closePanel() {
  if (!state.pagePanel) return;
  mark(state.pagePanel, false);
  if (state.pagePanelPreview) closePreview();
  state.pagePanel = '';
  byId('page-panel-backdrop')?.classList.add('hidden');
  const frame = byId('page-panel-frame');
  if (frame) frame.src = 'about:blank';
  if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop();
  releaseDockFocus();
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
  show('page-panel-site-wrap', false);
  show('page-panel-bar', false);
  byId('page-panel-frame')?.classList.remove('hidden');
  paintHead();
}

export function reloadPreview() {
  const site = byId('page-panel-site');
  if (!state.pagePanelPreview || !site) return;
  site.src = 'about:blank';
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
