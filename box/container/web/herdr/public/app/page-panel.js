// The Studio's own pages in a side panel (a full-screen sheet on a phone): the swarm overview (/swarm) and the usage (/usage), each
// opened by its top-bar button or the palette, shown with ?embed=1 in a frame. A page polls only while its panel is open (the frame
// goes back to about:blank on close). ↗ (or a Ctrl/Cmd/middle click on the button) opens the page in a browser tab of its own.
// The embedded page talks back with postMessage: { type: 'panel:close' }, or { type: 'panel:open-tab', id } to open an agent's tab
// here (the panel closes).

import { state, actions } from './state.js';
import { t } from './i18n.js';

export const PAGES = {
  swarm: { url: '/swarm', button: 'btn-swarm', title: 'page.swarm', wide: false },
  usage: { url: '/usage', button: 'btn-usage', title: 'page.usage_panel', wide: true },
};

let bound = false;
const byId = (id) => (typeof document !== 'undefined' ? document.getElementById(id) : null);

export function openPanel(name) {
  const page = PAGES[name];
  const backdrop = byId('page-panel-backdrop');
  const frame = byId('page-panel-frame');
  if (!page || !backdrop || !frame) return false;
  if (state.pagePanel === name) return true;
  if (state.pagePanel) byId(PAGES[state.pagePanel].button)?.classList.remove('active');
  state.pagePanel = name;
  frame.src = `${page.url}?embed=1`;
  const title = byId('page-panel-title');
  if (title) title.textContent = t(page.title);
  frame.title = t(page.title);
  const newtab = byId('btn-panel-newtab');
  if (newtab) newtab.href = page.url;
  byId('page-panel')?.classList.toggle('wide', page.wide);
  backdrop.classList.remove('hidden');
  byId(page.button)?.classList.add('active');
  byId('btn-panel-close')?.focus();
  return true;
}

export function closePanel() {
  if (!state.pagePanel) return;
  byId(PAGES[state.pagePanel].button)?.classList.remove('active');
  state.pagePanel = '';
  byId('page-panel-backdrop')?.classList.add('hidden');
  const frame = byId('page-panel-frame');
  if (frame) frame.src = 'about:blank';
  if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop();
}

export function togglePanel(name) {
  if (state.pagePanel === name) closePanel();
  else openPanel(name);
}

export function openPanelInNewTab() {
  const page = PAGES[state.pagePanel];
  closePanel();
  if (page && typeof window !== 'undefined' && typeof window.open === 'function') window.open(page.url, '_blank', 'noopener');
}

// A message of the embedded page. Only the panel's frame, of this origin, counts.
export function handlePanelMessage(ev) {
  const frame = byId('page-panel-frame');
  if (!frame || ev.source !== frame.contentWindow) return;
  if (typeof location !== 'undefined' && ev.origin !== location.origin) return;
  const d = ev.data || {};
  if (d.type === 'panel:close') closePanel();
  else if (d.type === 'panel:open-tab' && typeof d.id === 'string' && d.id) {
    closePanel();
    if (typeof actions.connectPty === 'function') actions.connectPty(d.id);
  }
}

export function initPagePanel() {
  const backdrop = byId('page-panel-backdrop');
  if (bound || !backdrop) return;
  bound = true;
  // A plain click opens the panel; a Ctrl/Cmd/Shift or middle click keeps the link's own new browser tab.
  for (const [name, page] of Object.entries(PAGES)) {
    byId(page.button)?.addEventListener('click', (ev) => {
      if (ev.button !== 0 || ev.ctrlKey || ev.metaKey || ev.shiftKey || ev.altKey) return;
      ev.preventDefault();
      togglePanel(name);
    });
  }
  backdrop.addEventListener('click', (ev) => { if (ev.target === backdrop) closePanel(); });
  byId('btn-panel-close')?.addEventListener('click', closePanel);
  byId('btn-panel-newtab')?.addEventListener('click', (ev) => {
    ev.preventDefault();
    openPanelInNewTab();
  });
  window.addEventListener('message', handlePanelMessage);
}
