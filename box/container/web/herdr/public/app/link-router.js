// Where a web link opened from the Studio goes. In a browser tab nothing changes: a link opens in a new browser tab, as before.
// In the installed app (a PWA on a phone's Home Screen or a desk's dock: display-mode standalone, or iOS's navigator.standalone)
// a new tab leaves the app for the system browser, so a link to something of the box stays inside instead:
//   - a preview of the box (a server shared with swarmbox-preview) opens in the link sheet, a full-screen frame with a slim bar
//     (reload, ↗ to the system browser, ×): page-panel.js openSite;
//   - a box address on loopback (http://localhost:5173/, as a dev server prints it) is that port's preview when the port is shared;
//   - a page of the Studio itself: /view?path= and /api/files/raw/… in the file viewer, /previews, /usage and /browser in their panel;
//   - any other address (a site on the web, which would refuse a frame anyway) still opens outside.
// A Ctrl/Cmd/Shift or middle click always keeps the browser's new tab.
//
// Who calls it: the terminal's links (terminal.js, the wrapped-URL provider of file-preview.js), the box's open-url event
// (ui-chrome.js onOpenUrlEvent: swarmbox-open, $BROWSER) and a click on a link of the Studio's page that would open a new tab
// (bindLinkClicks: a link in a Markdown file of the viewer, the Open of a toast). A link that is itself an "open outside" button
// (the viewer's new tab, the link sheet's own address) is left alone.
//
// What a preview is comes from GET /api/previews, which studio-dock.js polls for its badge and hands to rememberPreviews: the
// shared ports' addresses, the preview domains, and in_panel (whether the Studio, at the host it was reached at, may frame them).

import { actions } from './state.js';
import { openSite, openPanel, PAGES } from './page-panel.js';

const LOOPBACK = new Set(['localhost', '127.0.0.1', '[::1]', '0.0.0.0']);
const isHome = (host) => LOOPBACK.has(host) || host.endsWith('.localhost');

let known = { inPanel: false, domains: [], previews: [] };

// rememberPreviews(data): the last answer of GET /api/previews (a failed poll keeps the one before)
export function rememberPreviews(data) {
  if (!data || typeof data !== 'object') return;
  known = {
    inPanel: data.in_panel === true,
    domains: Array.isArray(data.domains) ? data.domains.filter((d) => typeof d === 'string' && d) : [],
    previews: Array.isArray(data.previews) ? data.previews.filter((p) => p && p.shared && p.urls) : [],
  };
}
export const knownPreviews = () => known;

export function isInstalledApp(win = typeof window !== 'undefined' ? window : null) {
  if (!win) return false;
  if (win.navigator && win.navigator.standalone === true) return true;
  try {
    return Boolean(win.matchMedia && (win.matchMedia('(display-mode: standalone)').matches
      || win.matchMedia('(display-mode: fullscreen)').matches));
  } catch (_) {
    return false;
  }
}

// The address a preview opens at from this Studio: its local one when the Studio is reached at home, else its public one
// (the rule of the previews page, previews.js bestUrl)
function previewAddress(p, loc) {
  const urls = p.urls || {};
  const local = Array.isArray(urls.local) ? urls.local : [];
  const pub = Array.isArray(urls.public) ? urls.public : [];
  return (isHome(loc.hostname) ? local[0] : pub[0]) || local[0] || pub[0] || '';
}

const previewTitle = (p) => p.name || p.title || `:${p.port}`;
const originOf = (u) => { try { return new URL(u).origin; } catch (_) { return ''; } };
const pathOf = (u) => `${u.pathname === '/' ? '' : u.pathname}${u.search}${u.hash}`;

// routeLink(url, { loc, data, installed }) -> what a link opens:
//   { to: 'site', url, title } | { to: 'file', path, line } | { to: 'panel', name } | { to: 'tab', url }
// `data` is rememberPreviews' state; `loc` the Studio's location. Outside the installed app every web link is 'tab'.
export function routeLink(raw, { loc = location, data = known, installed = isInstalledApp() } = {}) {
  let u;
  try { u = new URL(String(raw), loc.href); } catch (_) { return { to: 'tab', url: String(raw) }; }
  const url = u.href;
  if (!installed || (u.protocol !== 'http:' && u.protocol !== 'https:')) return { to: 'tab', url };

  // a page of the Studio itself
  if (u.origin === loc.origin) {
    if (u.pathname === '/view' && u.searchParams.get('path')) {
      const line = Number(u.searchParams.get('line')) || undefined;
      return { to: 'file', path: u.searchParams.get('path'), line };
    }
    if (u.pathname.startsWith('/api/files/raw/')) {
      try { return { to: 'file', path: decodeURIComponent(u.pathname.slice('/api/files/raw'.length)) }; } catch (_) { return { to: 'tab', url }; }
    }
    const page = Object.keys(PAGES).find((n) => PAGES[n].url && PAGES[n].url === u.pathname.replace(/\/$/, ''));
    return page ? { to: 'panel', name: page } : { to: 'tab', url };
  }
  if (!data.inPanel) return { to: 'tab', url };

  // a port of the box on loopback: its preview, when it is shared (else nothing of the box answers that address on this device)
  if (LOOPBACK.has(u.hostname) && u.port) {
    const p = data.previews.find((x) => String(x.port) === u.port);
    const at = p ? previewAddress(p, loc) : '';
    if (!at) return { to: 'tab', url };
    return { to: 'site', url: at.replace(/\/$/, '') + (pathOf(u) || '/'), title: previewTitle(p) };
  }

  // one of the shared previews' addresses, or an address under a preview domain (a port shared since the last poll)
  const p = data.previews.find((x) => [].concat(x.urls.public || [], x.urls.local || []).some((a) => originOf(a) === u.origin));
  if (p) return { to: 'site', url, title: previewTitle(p) };
  const underDomain = data.domains.some((d) => d !== 'localhost' && u.hostname.endsWith(`.${d}`));
  const localPreview = u.hostname.endsWith('.localhost') && isHome(loc.hostname) && u.port === loc.port;
  if (underDomain || localPreview) return { to: 'site', url, title: u.host };
  return { to: 'tab', url };
}

const modified = (ev) => Boolean(ev && (ev.button === 1 || ev.ctrlKey || ev.metaKey || ev.shiftKey || ev.altKey));

function openTab(url) {
  try { return window.open(url, '_blank', 'noopener,noreferrer'); } catch (_) { return null; }
}

// go(route): opens what routeLink chose inside the app; false when it could not (the caller then opens the tab)
function go(r) {
  if (r.to === 'site') return openSite(r.url, r.title);
  if (r.to === 'panel') return openPanel(r.name);
  if (r.to === 'file' && typeof actions.openFilePreview === 'function') {
    actions.openFilePreview(r.path, r.line ? { line: r.line } : {});
    return true;
  }
  return false;
}

// openLink(url, ev): a web link of the terminal or of the box. Returns 'app' when it opened inside, else what window.open gave
// (null when the browser blocked it).
export function openLink(url, ev = null) {
  const r = modified(ev) ? { to: 'tab' } : routeLink(url);
  if (r.to !== 'tab' && go(r)) return 'app';
  return openTab(url);
}

// A click on a link of the page that opens a new tab (target=_blank), in the installed app: a preview stays inside. Another
// handler that took the click (defaultPrevented: the toolbar's panel buttons, the viewer's own links) keeps it, and so does an
// "open outside" link (data-external, the viewer's new-tab, anything in the page panel or the link sheet).
export function handleLinkClick(ev) {
  if (ev.defaultPrevented || ev.button !== 0 || modified(ev)) return false;
  const a = ev.target && ev.target.closest ? ev.target.closest('a[href]') : null;
  if (!a || a.target !== '_blank' || a.hasAttribute('download')) return false;
  if (a.closest('[data-external], [data-act="new-tab"], #page-panel-backdrop')) return false;
  const r = routeLink(a.href);
  if (r.to !== 'site') return false;
  if (!go(r)) return false;
  ev.preventDefault();
  return true;
}

let bound = false;
export function bindLinkClicks(doc = typeof document !== 'undefined' ? document : null) {
  if (bound || !doc) return;
  bound = true;
  doc.addEventListener('click', handleLinkClick);
}
