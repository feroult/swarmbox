// Shared UI chrome: terminal toasts, open-url toast, popovers, inline/popover rename, and card context menu.

import { forgetParked, renameTab } from './box-tabs.js';
import { state, dom, actions } from './state.js';
import { ICO_BRANCH_SVG, ICO_PENCIL_SVG, ICO_MB_X_SVG, tabDisplayName, shortDisplayPath } from './icons.js';
import { t } from './i18n.js';
import { formatShortcut } from './shortcuts.js';
import { openDialog, closeDialog } from './dialog-focus.js';
import { openLink } from './link-router.js';

// Bring el into view by scrolling only container, the nearest edge on each axis (scrollIntoView's 'nearest'). scrollIntoView
// scrolls every scrollable ancestor too: from a list inside the phone's sheet that moved #app and left a black band (G67, G70).
// The one place the app brings a row into view; a guard test refuses scrollIntoView anywhere else.
export function scrollWithin(container, el) {
  if (!container || !el || !container.contains || !container.contains(el) || !el.getBoundingClientRect) return;
  const c = container.getBoundingClientRect();
  const r = el.getBoundingClientRect();
  const top = c.top + (container.clientTop || 0);
  const left = c.left + (container.clientLeft || 0);
  const h = container.clientHeight || 0;
  const w = container.clientWidth || 0;
  // a row taller or wider than the box shows its start
  if (h > 0) {
    if (r.top < top) container.scrollTop += r.top - top;
    else if (r.bottom > top + h) container.scrollTop += Math.min(r.bottom - top - h, r.top - top);
  }
  if (w > 0) {
    if (r.left < left) container.scrollLeft += r.left - left;
    else if (r.right > left + w) container.scrollLeft += Math.min(r.right - left - w, r.left - left);
  }
}

// a label inside markup built here: the text of the last span of the item
const setLabel = (root, sel, text) => { const n = root.querySelector(sel); if (n) n.textContent = text; };

// The toast at the foot of the terminal. Its timer stops while the pointer is over it or the focus is in it, and goes on (never
// for less than TOAST_RESUME_MS) when both leave. An error or a warning wraps and has its own ×; Esc closes any toast when the
// focus is in it, or when no dialog is open. A visible error is replaced only by another error: anything else shown meanwhile
// waits for it to close (the latest one, if still recent), so a confirmation never hides why something failed.
const TOAST_RESUME_MS = 1500;
const TOAST_WAIT_MS = 6000;
let toastWaiting = null; // { msg, tone, ms, at }
let termToastTimer = null;
let toastLeft = 0;      // ms the visible toast has left (0: it stays until closed)
let toastDue = 0;       // when its running timer fires
let toastHover = false;
let toastFocus = false;
let toastBound = false;

const toastHeld = () => toastHover || toastFocus;
const toastVisible = () => Boolean(dom.termToastEl && dom.termToastEl.classList.contains('visible'));
const dialogOpen = () => Boolean(state.settingsOpen || state.popoverOpen || state.pagePanel || state.fileDrawerOpen
  || (typeof document !== 'undefined' && document.getElementById && document.getElementById('app')?.dataset?.mobileSessions === '1'));

export function hideTermToast() {
  clearTimeout(termToastTimer);
  termToastTimer = null;
  toastLeft = 0;
  const el = dom.termToastEl;
  if (!el) return;
  const hadFocus = typeof document !== 'undefined' && el.contains(document.activeElement);
  el.classList.remove('visible', 'interactive');
  toastHover = false;
  toastFocus = false;
  const next = toastWaiting;
  toastWaiting = null;
  if (next && Date.now() - next.at < TOAST_WAIT_MS) showTermToast(next.msg, next.tone, next.ms);
  if (hadFocus) {
    if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop();
    if (el.contains(document.activeElement) && document.activeElement.blur) document.activeElement.blur();
  }
}

function runToastTimer(ms) {
  clearTimeout(termToastTimer);
  termToastTimer = null;
  toastLeft = ms > 0 ? ms : 0;
  if (!toastLeft || toastHeld()) return;
  toastDue = Date.now() + toastLeft;
  termToastTimer = setTimeout(hideTermToast, toastLeft);
}

function holdToast() {
  if (!termToastTimer) return;
  clearTimeout(termToastTimer);
  termToastTimer = null;
  toastLeft = Math.max(1, toastDue - Date.now());
}

function releaseToast() {
  if (toastHeld() || !toastLeft || termToastTimer || !toastVisible()) return;
  runToastTimer(Math.max(toastLeft, TOAST_RESUME_MS));
}

function bindToast() {
  const el = dom.termToastEl;
  if (toastBound || !el || typeof document === 'undefined') return;
  toastBound = true;
  el.addEventListener('pointerenter', () => { toastHover = true; holdToast(); });
  el.addEventListener('pointerleave', () => { toastHover = false; releaseToast(); });
  el.addEventListener('focusin', () => { toastFocus = true; holdToast(); });
  el.addEventListener('focusout', (e) => {
    if (e && e.relatedTarget && el.contains(e.relatedTarget)) return;
    toastFocus = false;
    releaseToast();
  });
  // capture: a toast the focus is in takes its Esc before a dialog or the terminal does; from elsewhere Esc still goes on
  document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape' || !toastVisible()) return;
    const inToast = el.contains(document.activeElement);
    if (!inToast && dialogOpen()) return;
    if (inToast) { e.preventDefault(); e.stopPropagation(); }
    hideTermToast();
  }, true);
}

const toastClose = () => {
  const closeBtn = document.createElement('button');
  closeBtn.type = 'button';
  closeBtn.className = 'term-toast-close';
  closeBtn.setAttribute('aria-label', t('chrome.dismiss'));
  closeBtn.title = t('chrome.dismiss');
  closeBtn.textContent = '×';
  closeBtn.addEventListener('click', () => hideTermToast());
  return closeBtn;
};

export function showTermToast(msg, tone = '', ms = 2600) {
  const el = dom.termToastEl;
  if (!el) return;
  if (!msg) { toastWaiting = null; hideTermToast(); return; }
  if (tone !== 'error' && toastVisible() && el.dataset.tone === 'error') {
    toastWaiting = { msg, tone, ms, at: Date.now() };
    return;
  }
  toastWaiting = null;
  bindToast();
  el.classList.remove('interactive');
  el.textContent = msg;
  el.dataset.tone = tone;
  if (tone === 'error' || tone === 'warn') el.appendChild(toastClose());
  el.classList.add('visible');
  runToastTimer(ms);
}

/** What a person asked of the box, with a word when it was refused: what it gave, or null. */
export async function tried(does, fallbackKey, ms = 6000) {
  try { return (await does()) ?? true; } catch (err) {
    showTermToast((err?.data?.error && err.message) || t(fallbackKey), 'error', ms);
    return null;
  }
}

let lastOpenUrl = '';
let lastOpenUrlMs = 0;
export function showOpenUrlToast(url) {
  const el = dom.termToastEl;
  if (!el) return;
  bindToast();
  let label = url;
  try {
    const u = new URL(url);
    label = u.host + (u.pathname && u.pathname !== '/' ? u.pathname : '');
  } catch (_) {}
  if (label.length > 52) label = label.slice(0, 51) + '…';

  el.textContent = '';
  el.dataset.tone = '';
  el.classList.add('interactive', 'visible');

  const text = document.createElement('span');
  text.className = 'term-toast-label';
  text.textContent = label;
  text.title = url;

  const openLink = document.createElement('a');
  openLink.className = 'term-toast-btn term-toast-btn-primary';
  openLink.href = url;
  openLink.target = '_blank';
  openLink.rel = 'noopener noreferrer';
  openLink.textContent = t('chrome.open');
  openLink.addEventListener('click', () => hideTermToast());

  // Copy says it worked on its own label, and Open stays for a second thought
  const copyBtn = document.createElement('button');
  copyBtn.type = 'button';
  copyBtn.className = 'term-toast-btn';
  copyBtn.textContent = t('chrome.copy');
  copyBtn.addEventListener('click', () => {
    if (!navigator.clipboard) return;
    navigator.clipboard.writeText(url).then(() => {
      copyBtn.textContent = t('chrome.copied');
      setTimeout(() => { copyBtn.textContent = t('chrome.copy'); }, 2000);
    }).catch(() => {});
  });

  el.append(text, openLink, copyBtn, toastClose());
  runToastTimer(15000);
}

// A toast with buttons: `actions` are { label, primary, onClick }; each one closes the toast, then runs its onClick. It stays `ms`
// (held while the pointer or the focus is in it), and Esc or × closes it.
export function showActionToast(msg, actions = [], ms = 15000) {
  const el = dom.termToastEl;
  if (!el) return;
  bindToast();
  el.textContent = '';
  el.dataset.tone = '';
  el.classList.add('interactive', 'visible');
  const text = document.createElement('span');
  text.className = 'term-toast-label';
  text.textContent = msg;
  el.appendChild(text);
  for (const a of actions) {
    const b = document.createElement('button');
    b.type = 'button';
    b.className = a.primary ? 'term-toast-btn term-toast-btn-primary' : 'term-toast-btn';
    b.textContent = a.label;
    b.addEventListener('click', () => { hideTermToast(); if (typeof a.onClick === 'function') a.onClick(); });
    el.appendChild(b);
  }
  el.appendChild(toastClose());
  runToastTimer(ms);
}

export function onOpenUrlEvent(url) {
  if (typeof url !== 'string' || !/^https?:\/\//i.test(url)) return;
  const now = Date.now();
  if (url === lastOpenUrl && now - lastOpenUrlMs < 400) return;
  lastOpenUrl = url;
  lastOpenUrlMs = now;
  if (document.visibilityState === 'hidden') return;
  // in the installed app a preview of the box opens in its link sheet (link-router.js), else in a new browser tab
  const opened = openLink(url);
  if (opened === 'app') return;
  if (opened) {
    let host = url;
    try { host = new URL(url).host; } catch (_) {}
    showTermToast(t('chrome.opened', { host }), 'ok', 2200);
  } else {
    showOpenUrlToast(url);
  }
}

export function openRenamePopover(address) {
  const term = state.terminals.find((t) => t.address === address);
  if (!term) return;
  const current = tabDisplayName(term);
  const wrap = document.createElement('div');
  wrap.style.display = 'flex';
  wrap.style.flexDirection = 'column';
  wrap.style.gap = '10px';

  const head = document.createElement('div');
  head.className = 'spop-head';
  head.innerHTML = `<span style="display:inline-flex;align-items:center;gap:6px">${ICO_PENCIL_SVG}<span></span></span>`;
  setLabel(head, ':scope > span > span', t('chrome.rename_session'));

  const inp = document.createElement('input');
  inp.type = 'text';
  inp.className = 'spop-rename-input';
  inp.value = current;
  inp.maxLength = 60;
  inp.placeholder = t('chrome.session_title_placeholder');

  const rowActions = document.createElement('div');
  rowActions.className = 'spop-rename-actions';
  const cancelBtn = document.createElement('button');
  cancelBtn.type = 'button';
  cancelBtn.className = 'spop-btn secondary';
  cancelBtn.textContent = t('chrome.cancel');
  const saveBtn = document.createElement('button');
  saveBtn.type = 'button';
  saveBtn.className = 'spop-btn primary';
  saveBtn.textContent = t('chrome.save');

  const submit = () => {
    const val = inp.value.trim();
    closePopover();
    if (val && val !== current) commitInlineRename(address, val);
  };
  cancelBtn.addEventListener('click', closePopover);
  saveBtn.addEventListener('click', submit);
  inp.addEventListener('keydown', (e) => {
    if (e.key === 'Enter') { e.preventDefault(); submit(); }
    else if (e.key === 'Escape') { e.preventDefault(); closePopover(); }
  });

  rowActions.append(cancelBtn, saveBtn);
  wrap.append(head, inp, rowActions);
  openPopover(wrap);
  requestAnimationFrame(() => {
    inp.focus();
    inp.select();
  });
}

export function startInlineRename(address) {
  if (!address || !state.terminals.some((t) => t.address === address)) return;
  if (window.innerWidth <= 860) {
    openRenamePopover(address);
    return;
  }
  if (dom.appEl && dom.appEl.dataset.sidebarOpen !== '1') {
    if (typeof actions.setDesktopSidebar === 'function') actions.setDesktopSidebar(true);
  }
  state.editingTabId = address;
  if (typeof actions.renderTabs === 'function') actions.renderTabs();
  requestAnimationFrame(() => {
    const inp = document.querySelector(`.inline-rename-input[data-tab="${CSS.escape(address)}"]`);
    if (inp) {
      inp.focus();
      inp.select();
    }
  });
}

const retitled = (address, title) => {
  state.terminals = state.terminals.map((x) => (x.address === address ? { ...x, labels: { ...x.labels, 'swarmbox.title': title } } : x));
};

export async function commitInlineRename(address, nextTitle) {
  const clean = String(nextTitle || '').trim();
  const had = ((state.terminals.find((x) => x.address === address) || {}).labels || {})['swarmbox.title'];
  state.editingTabId = null;
  // the new name shows at once, and the old one again if the box refuses it
  if (clean) retitled(address, clean);
  if (typeof actions.renderTabs === 'function') actions.renderTabs();
  if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop();
  if (!clean || await tried(() => renameTab(address, clean), 'chrome.rename_failed')) return;
  retitled(address, had);
  if (typeof actions.renderTabs === 'function') actions.renderTabs();
}

/** A parked session is let go. */
export async function forgetSession(id) {
  if (await tried(() => forgetParked(id), 'chrome.forget_failed')) showTermToast(t('chrome.session_forgotten'));
}

let openCardMenuEl = null;
let openCardMenuCard = null;
let cardMenuShade = null; // on a phone: what is behind the menu, a press on it closes it
let cardMenuListenersBound = false;

export function closeCardMenu() {
  if (openCardMenuEl) {
    openCardMenuEl.remove();
    openCardMenuEl = null;
  }
  if (cardMenuShade) { cardMenuShade.remove(); cardMenuShade = null; }
  if (openCardMenuCard) {
    delete openCardMenuCard.dataset.menuOpen;
    openCardMenuCard = null;
  }
}

// A redraw of the list replaced the tile an open menu hangs from: the new one takes its place (its next press closes the menu)
export function keepMenuAnchor() {
  const old = openCardMenuCard;
  if (!old || old.isConnected || !old.dataset.tileFor) return;
  const now = [...document.querySelectorAll('[data-tile-for]')].find((x) => x.dataset.tileFor === old.dataset.tileFor);
  if (!now) { closeCardMenu(); return; }
  now.dataset.menuOpen = '1';
  openCardMenuCard = now;
}

export function initUiChrome() {
  if (cardMenuListenersBound || typeof document === 'undefined') return;
  cardMenuListenersBound = true;
  document.addEventListener('pointerdown', (e) => {
    // a press on the button the menu hangs from is that button's: it closes it
    const own = openCardMenuCard && openCardMenuCard.dataset.menuAnchor && openCardMenuCard.contains(e.target);
    // (on a phone the shade takes the whole tap: closed at its start, its end would press what is behind)
    if (openCardMenuEl && !own && e.target !== cardMenuShade && !openCardMenuEl.contains(e.target)) closeCardMenu();
  }, true);
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && openCardMenuEl) {
      e.stopPropagation();
      closeCardMenu();
    }
  }, true);
  window.addEventListener('resize', closeCardMenu);
  // an open git or worktree popover follows the repository: every 4 s while the page is visible, and when the window gets focus
  setInterval(refreshGitPopover, 4000);
  window.addEventListener('focus', refreshGitPopover);
  if (dom.sidebarAgentsEl && dom.sidebarAgentsEl.parentElement && dom.sidebarAgentsEl.parentElement.parentElement) {
    dom.sidebarAgentsEl.parentElement.parentElement.addEventListener('scroll', closeCardMenu, { passive: true });
  }
}

export function openCardMenu(term, anchor, cardEl = null) {
  closeCardMenu();
  if (!term || !term.address) return;
  const wtBranch = term.labels && term.labels['swarmbox.worktree'] ? (term.labels['swarmbox.branch'] || 'worktree') : '';
  const wtBase = (term.labels && term.labels['swarmbox.base']) || 'main';
  const menu = document.createElement('div');
  menu.className = 'card-ctx-menu';
  menu.setAttribute('role', 'menu');

  if (wtBranch) {
    const head = document.createElement('div');
    head.className = 'card-ctx-head';
    head.innerHTML = '<span></span><span class="card-ctx-branch"></span>';
    const kind = cardEl && cardEl.dataset.kindLabel;
    head.firstChild.textContent = kind ? `${kind} · ${t('chrome.menu_worktree')}` : t('chrome.menu_worktree');
    head.querySelector('.card-ctx-branch').textContent = `${wtBranch} → ${wtBase}`;
    menu.appendChild(head);

    const mItem = document.createElement('button');
    mItem.type = 'button';
    mItem.className = 'card-ctx-item is-wt';
    mItem.setAttribute('role', 'menuitem');
    mItem.innerHTML = `<span class="card-ctx-item-l">${ICO_BRANCH_SVG}<span></span></span><span class="card-ctx-kbd">↵</span>`;
    setLabel(mItem, '.card-ctx-item-l > span:last-child', t('chrome.menu_merge_status'));
    mItem.addEventListener('click', (e) => {
      e.stopPropagation();
      closeCardMenu();
      if (typeof actions.openWorktreePopover === 'function') actions.openWorktreePopover(term.address);
    });
    menu.appendChild(mItem);
  }

  // a card and a row show their agent by its icon only: their menu names it
  if (!wtBranch && cardEl && cardEl.dataset.kindLabel) {
    const head = document.createElement('div');
    head.className = 'card-ctx-head';
    head.textContent = cardEl.dataset.kindLabel;
    menu.appendChild(head);
  }

  // a stuck card's other action (its primary is "Ask sysop"): open the tab, only on this tap
  if (cardEl && cardEl.dataset.axis === 'stuck') {
    const oItem = document.createElement('button');
    oItem.type = 'button';
    oItem.className = 'card-ctx-item';
    oItem.setAttribute('role', 'menuitem');
    oItem.dataset.openFor = term.address;
    oItem.innerHTML = '<span class="card-ctx-item-l"><span class="card-ctx-ico" aria-hidden="true">↗</span><span></span></span><span class="card-ctx-kbd">↵</span>';
    setLabel(oItem, '.card-ctx-item-l > span:last-child', t('tabs.stuck_open'));
    oItem.addEventListener('click', (e) => {
      e.stopPropagation();
      closeCardMenu();
      if (typeof actions.exitSysopFocus === 'function') actions.exitSysopFocus();
      if (state.activeId !== term.address && typeof actions.connectPty === 'function') actions.connectPty(term.address);
      if (typeof actions.setMobileSessions === 'function' && dom.appEl && dom.appEl.dataset.mobileSessions === '1') actions.setMobileSessions(false);
    });
    menu.appendChild(oItem);
  }

  const rItem = document.createElement('button');
  rItem.type = 'button';
  rItem.className = 'card-ctx-item';
  rItem.setAttribute('role', 'menuitem');
  rItem.innerHTML = `<span class="card-ctx-item-l">${ICO_PENCIL_SVG}<span></span></span><span class="card-ctx-kbd">${formatShortcut('rename')}</span>`;
  setLabel(rItem, '.card-ctx-item-l > span:last-child', t('chrome.menu_rename'));
  rItem.addEventListener('click', (e) => {
    e.stopPropagation();
    closeCardMenu();
    startInlineRename(term.address);
  });
  menu.appendChild(rItem);

  if (term.cwd) {
    const pItem = document.createElement('button');
    pItem.type = 'button';
    pItem.className = 'card-ctx-item';
    pItem.setAttribute('role', 'menuitem');
    pItem.innerHTML = '<span class="card-ctx-item-l"><svg viewBox="0 0 16 16" width="11" height="11" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="5" y="5" width="8.5" height="8.5" rx="1.6"/><path d="M11 5V3.6A1.6 1.6 0 0 0 9.4 2H3.6A1.6 1.6 0 0 0 2 3.6v5.8A1.6 1.6 0 0 0 3.6 11H5"/></svg><span></span></span>';
    setLabel(pItem, '.card-ctx-item-l > span:last-child', t('chrome.menu_copy_path'));
    pItem.addEventListener('click', async (e) => {
      e.stopPropagation();
      closeCardMenu();
      try { await navigator.clipboard.writeText(term.cwd); } catch (_) {}
      showTermToast(t('chrome.copied_path', { path: shortDisplayPath(term.cwd) }));
    });
    menu.appendChild(pItem);
  }

  // its folder, and its conversation in the other view (under.js, chat.js)
  for (const it of typeof actions.cardMenuPlaces === 'function' ? actions.cardMenuPlaces(term) : []) menu.appendChild(menuItem(it));

  // a sidebar card's own items (tabs.js cardMenuExtras): move it, keep it awake
  const extras = typeof actions.cardMenuExtras === 'function' ? actions.cardMenuExtras(term, cardEl) || [] : [];
  if (extras.length) {
    const xsep = document.createElement('div');
    xsep.className = 'card-ctx-sep';
    menu.appendChild(xsep);
    for (const it of extras) menu.appendChild(menuItem(it));
  }

  const sep = document.createElement('div');
  sep.className = 'card-ctx-sep';
  menu.appendChild(sep);

  const cItem = document.createElement('button');
  cItem.type = 'button';
  cItem.className = 'card-ctx-item is-danger';
  cItem.setAttribute('role', 'menuitem');
  cItem.innerHTML = `<span class="card-ctx-item-l"><span class="card-ctx-x">${ICO_MB_X_SVG}</span><span></span></span>`;
  setLabel(cItem, '.card-ctx-item-l > span:last-child', t('chrome.menu_close_tab'));
  cItem.addEventListener('click', async (e) => {
    e.stopPropagation();
    closeCardMenu();
    await actions.requestCloseTab(term.address);
  });
  menu.appendChild(cItem);

  showMenu(menu, anchor, cardEl);
}

// One item of a menu: { label, kbd, onClick } (closes the menu first), checked (one of a choice), { sep: true } or { head: words }
function menuItem(it) {
  if (it.head) {
    const h = document.createElement('div');
    h.className = 'card-ctx-title';
    h.textContent = it.head;
    return h;
  }
  if (it.sep) {
    const sep = document.createElement('div');
    sep.className = 'card-ctx-sep';
    return sep;
  }
  const b = document.createElement('button');
  b.type = 'button';
  b.className = 'card-ctx-item';
  b.setAttribute('role', it.checked === undefined ? 'menuitem' : 'menuitemradio');
  if (it.checked !== undefined) b.setAttribute('aria-checked', it.checked ? 'true' : 'false');
  if (it.title) b.title = it.title;
  if (it.data) Object.assign(b.dataset, it.data);
  if (it.disabled) b.disabled = true;
  if (it.view) b.dataset.view = it.view;
  b.innerHTML = '<span class="card-ctx-item-l"><span></span></span>';
  setLabel(b, '.card-ctx-item-l > span', it.label);
  if (typeof it.ico === 'string') b.firstChild.insertAdjacentHTML('afterbegin', it.ico);
  else if (it.ico) b.firstChild.prepend(it.ico);
  if (it.kbd) {
    const k = document.createElement('span');
    k.className = 'card-ctx-kbd';
    k.textContent = it.kbd;
    b.appendChild(k);
  }
  b.addEventListener('click', (e) => {
    e.stopPropagation();
    closeCardMenu();
    if (typeof it.onClick === 'function') it.onClick();
  });
  return b;
}

// openItemsMenu(items, anchor, ownerEl, { label }): a menu of plain items (a sidebar group's), placed as the card menu is; ownerEl
// is marked while it is open. Its first item takes the focus when it opens from the keyboard.
export function openItemsMenu(items, anchor, ownerEl = null, { label = '', under = false } = {}) {
  closeCardMenu();
  const menu = document.createElement('div');
  menu.className = 'card-ctx-menu';
  menu.setAttribute('role', 'menu');
  if (label) {
    const head = document.createElement('div');
    head.className = 'card-ctx-head';
    head.textContent = label;
    menu.appendChild(head);
  }
  for (const it of items || []) menu.appendChild(menuItem(it));
  showMenu(menu, anchor, ownerEl, under);
}

// On a phone a menu comes up from the bottom, under the thumb: the name of what it is for, then its items, without the keys of a keyboard
const KEYS = /^(?:(?:Alt|Ctrl|Shift|Cmd|Meta)\+.+|[⌥⌘⌃⇧].*|[←→↑↓↵]|F\d+)$/;
function menuAsSheet(menu, cardEl) {
  menu.classList.add('is-sheet');
  for (const k of menu.querySelectorAll('.card-ctx-kbd')) if (KEYS.test(k.textContent)) k.remove();
  if (cardEl && cardEl.dataset.cardName) {
    const name = document.createElement('div');
    name.className = 'card-ctx-name';
    name.textContent = cardEl.dataset.cardName;
    menu.prepend(name);
  }
  cardMenuShade = document.createElement('div');
  cardMenuShade.className = 'card-ctx-shade';
  cardMenuShade.addEventListener('click', closeCardMenu);
  document.body.insertBefore(cardMenuShade, menu);
}

// under: below its anchor, from its left edge (else beside the sidebar, in line with the card)
function showMenu(menu, anchor, cardEl, under = false) {
  document.body.appendChild(menu);
  openCardMenuEl = menu;
  openCardMenuCard = cardEl;
  if (cardEl) cardEl.dataset.menuOpen = '1';
  if (window.innerWidth <= 860) { menuAsSheet(menu, cardEl); return; }

  const mw = menu.offsetWidth || 214;
  const mh = menu.offsetHeight || 140;
  let x = 12;
  let y = 12;
  if (under && anchor && typeof anchor.getBoundingClientRect === 'function') {
    const rect = anchor.getBoundingClientRect();
    x = rect.left - 4;
    y = rect.bottom + 6;
    if (y + mh > window.innerHeight - 8 && rect.top > mh + 14) y = rect.top - mh - 6;
  } else if (cardEl && anchor && typeof anchor.getBoundingClientRect === 'function') {
    const sbEl = document.getElementById('sidebar');
    const cardRect = cardEl.getBoundingClientRect();
    const sbRect = sbEl ? sbEl.getBoundingClientRect() : cardRect;
    x = sbRect.right + 6;
    y = cardRect.top;
  } else if (anchor && typeof anchor.getBoundingClientRect === 'function') {
    const rect = anchor.getBoundingClientRect();
    x = rect.right - mw + 6;
    y = rect.bottom + 6;
    if (x < 10) x = rect.left;
  } else if (anchor && typeof anchor.x === 'number') {
    x = anchor.x;
    y = anchor.y;
  }
  x = Math.max(8, Math.min(x, window.innerWidth - mw - 8));
  y = Math.max(8, Math.min(y, window.innerHeight - mh - 8));
  menu.style.left = `${Math.round(x)}px`;
  menu.style.top = `${Math.round(y)}px`;
}

// What the popover that is open asked for when it closes (openPopover's onClose), taken once.
let popoverOnClose = null;

export function closePopover() {
  if (!dom.popoverBackdropEl) return;
  const onClose = popoverOnClose;
  popoverOnClose = null;
  state.popoverOpen = false;
  state.popoverKeyHandler = null;
  // focus back to the opener (or the terminal) before the content goes
  closeDialog(dom.popoverBackdropEl);
  dom.popoverBackdropEl.classList.add('hidden');
  if (dom.popoverEl) dom.popoverEl.innerHTML = '';
  if (onClose) { try { onClose(); } catch (_) {} }
}

// Every popover closes from one control at the right of its head: the Esc capsule is a button (Esc × on desktop, × on mobile)
export function makeEscClose(onClick) {
  const btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'esc-close';
  btn.title = t('chrome.close_esc');
  btn.setAttribute('aria-label', t('chrome.close'));
  btn.innerHTML = '<span class="esc-close-key">Esc</span><span class="esc-close-x" aria-hidden="true">×</span>';
  btn.addEventListener('click', (e) => { e.stopPropagation(); onClick(); });
  return btn;
}

export function addPopoverEscBadge() {
  const head = dom.popoverEl && dom.popoverEl.querySelector('.spop-head');
  if (!head || head.querySelector('.esc-close')) return;
  const btn = makeEscClose(closePopover);
  const hint = Array.from(head.querySelectorAll('.wt-kbd')).find((k) => k.textContent.trim() === 'Esc');
  if (hint) { hint.replaceWith(btn); return; }
  let right = head.querySelector(':scope > .spop-head-right');
  if (!right) {
    right = document.createElement('span');
    right.className = 'spop-head-right';
    while (head.children.length > 1) right.appendChild(head.children[1]);
    head.appendChild(right);
  }
  right.appendChild(btn);
}

// What a git popover shows, for its live refresh to tell a change: a commit's "12 seconds ago" moves on every fetch and is no change
export function gitPopSig(value) {
  return JSON.stringify(value, (k, v) => (k === 'rel_time' ? undefined : v));
}

export function refreshGitPopover() {
  const r = state.gitPopRefresh;
  if (!r || !state.popoverOpen || r.busy || document.visibilityState !== 'visible') return;
  const ae = document.activeElement;
  if (ae && dom.popoverEl && dom.popoverEl.contains(ae) && ae.matches('input, textarea, select')) return;
  r.busy = true;
  Promise.resolve().then(() => r.run(r)).catch(() => {}).finally(() => { r.busy = false; });
}

// opts.label: the dialog's accessible name (else none); opts.onClose: called once when it closes, after the focus went back.
export function openPopover(node, onKeyDown = null, opts = {}) {
  if (!dom.popoverBackdropEl || !dom.popoverEl) return;
  dom.popoverEl.innerHTML = '';
  if (opts.label) dom.popoverEl.setAttribute?.('aria-label', opts.label);
  else dom.popoverEl.removeAttribute?.('aria-label');
  popoverOnClose = typeof opts.onClose === 'function' ? opts.onClose : null;
  const handle = document.createElement('div');
  handle.className = 'sheet-handle mobile-only spop-handle';
  handle.setAttribute('aria-hidden', 'true');
  handle.innerHTML = '<span></span>';
  dom.popoverEl.appendChild(handle);
  dom.popoverEl.appendChild(node);
  addPopoverEscBadge();
  state.gitPopRefresh = null;
  state.popoverOpen = true;
  state.popoverKeyHandler = typeof onKeyDown === 'function' ? onKeyDown : null;
  dom.popoverBackdropEl.classList.remove('hidden');
  // the focus goes in: its main action, else its first control but the Esc close (a field the popover focuses itself takes it after)
  openDialog(dom.popoverBackdropEl, {
    initial: () => dom.popoverEl.querySelector('.nag-cta, .spop-btn.primary, .spop-btn.green, .spop-btn.amber')
      || Array.from(dom.popoverEl.querySelectorAll?.('input, textarea, select, button, a[href]') || []).find((n) => !n.closest('.esc-close') && !n.disabled),
  });
}
