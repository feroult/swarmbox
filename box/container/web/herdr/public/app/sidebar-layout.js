// The user's hand on the agent list (docs/sidebar-order.md): moving a card or a group (drag, Alt+↑/↓, the menus), folding a card or a
// group, undoing the last of these, and when the user last looked at each tab (a quiet card folds some minutes after that). The rules
// are in sidebar-order.js; the order itself is the server's (PATCH /api/layout), which every page follows.
//
// A change shows at once (the page's copy of the layout changes first), then goes to the server; its answer, or the `layout` message
// every page gets, is the order from then on.

import { state, dom } from './state.js';
import { t as tr } from './i18n.js';
import { showActionToast, showTermToast } from './ui-chrome.js';
import { moveKey, placeLive, cardKey, FOLD_DEFAULT } from './sidebar-order.js';

let render = () => {};
let hold = () => {};
const undoStack = [];
const UNDO_MAX = 20;

// --- what the layout says ----------------------------------------------------------------------------------------------------

export function foldAfterMin() {
  const v = state.layout && state.layout.prefs && state.layout.prefs.fold_after_min;
  return typeof v === 'number' ? v : FOLD_DEFAULT;
}

export function isCollapsed(groupKey) {
  return Boolean(state.layout && Array.isArray(state.layout.collapsed) && state.layout.collapsed.includes(groupKey));
}

// The user's fold of a card: true (folded), false (kept open), or null (it folds by itself)
export function foldOverride(t) {
  const v = state.layout && state.layout.folded && state.layout.folded[cardKey(t)];
  return typeof v === 'boolean' ? v : null;
}

// The page's copy of the layout, changed as the server will change it (the lists sent are whole lists)
function applyLocal(p) {
  const l = state.layout;
  if (!l) return;
  const next = {
    groups: Array.isArray(p.groups) ? p.groups.slice() : l.groups.slice(),
    cards: { ...l.cards },
    collapsed: l.collapsed.slice(),
    folded: { ...l.folded },
    accents: { ...(l.accents || {}) },
    prefs: { ...l.prefs, ...(p.prefs || {}) },
  };
  for (const [g, list] of Object.entries(p.cards || {})) if (next.cards[g]) next.cards[g] = list.slice();
  for (const [g, v] of Object.entries(p.collapsed || {})) {
    next.collapsed = next.collapsed.filter((x) => x !== g);
    if (v) next.collapsed.push(g);
  }
  for (const [k, v] of Object.entries(p.folded || {})) {
    if (v === null) delete next.folded[k];
    else next.folded[k] = v;
  }
  state.layout = next;
}

// The changes go to the server one after the other, in the order they were made (two quick ones, a fold then an open, must not
// arrive the other way round), and the layout the server answers is taken only once none is still on its way: until then the
// page's own copy, with every change in it, is the one drawn (a snapshot or a `layout` message meanwhile is older than it).
let queue = Promise.resolve();
let inFlight = 0;
export const layoutPending = () => inFlight > 0;

async function send(p) {
  try {
    const r = await fetch('/api/layout', { method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(p) });
    const d = r.ok ? await r.json().catch(() => null) : null;
    return d && d.layout ? d.layout : null;
  } catch (_) {
    return null;
  }
}

// patchLayout(p, { undo, toast }): change the layout here and on the server. undo: the patch that puts it back (kept for Ctrl+Z and
// the toast's Undo); toast: what the toast says
export function patchLayout(p, { undo = null, toast = '' } = {}) {
  if (!state.layout) return Promise.resolve();
  applyLocal(p);
  render(true);
  if (undo) {
    undoStack.push(undo);
    if (undoStack.length > UNDO_MAX) undoStack.shift();
  }
  if (toast) showActionToast(toast, undo ? [{ label: tr('tabs.layout_undo'), onClick: undoLast }] : [], 6000);
  inFlight += 1;
  queue = queue.then(() => send(p)).then((layout) => {
    inFlight -= 1;
    if (!layout) showTermToast(tr('tabs.layout_save_failed'), 'warn', 5000);
    if (inFlight > 0 || !layout) return;
    if (JSON.stringify(layout) !== JSON.stringify(state.layout)) {
      state.layout = layout;
      render();
    }
  });
  return queue;
}

// Undo the last move or fold (Ctrl+Z in the list, or the toast's Undo)
export function undoLast() {
  const u = undoStack.pop();
  if (!u) return false;
  patchLayout(u, { toast: tr('tabs.layout_undone') });
  return true;
}

// --- moves -------------------------------------------------------------------------------------------------------------------

// moveCard(t, how, keys, groupKey, name): move a card in its group. keys: the group's cards as shown (card keys, in order); how: -1 /
// +1, 'top', 'bottom' or { before: key }
export function moveCard(t, how, keys, groupKey, name) {
  const k = cardKey(t);
  const now = moveKey(keys, k, how);
  if (now === keys) return false;
  patchLayout({ cards: { [groupKey]: now } }, { undo: { cards: { [groupKey]: keys.slice() } }, toast: tr('tabs.layout_moved', { name }) });
  return true;
}

// moveCardKeys(groupKey, keys, now, name): a card group in a new order (a drop)
export function setCardOrder(groupKey, keys, now, name) {
  if (now.length === keys.length && now.every((k, i) => k === keys[i])) return false;
  patchLayout({ cards: { [groupKey]: now } }, { undo: { cards: { [groupKey]: keys.slice() } }, toast: tr('tabs.layout_moved', { name }) });
  return true;
}

// moveGroup(groupKey, how, liveKeys, name): move a group among the ones on screen; the places of the empty ones stay
export function moveGroup(groupKey, how, liveKeys, name) {
  const now = moveKey(liveKeys, groupKey, how);
  if (now === liveKeys) return false;
  return setGroupOrder(liveKeys, now, name);
}

export function setGroupOrder(liveKeys, nowLive, name) {
  if (!state.layout) return false;
  if (nowLive.length === liveKeys.length && nowLive.every((k, i) => k === liveKeys[i])) return false;
  const before = state.layout.groups.slice();
  patchLayout({ groups: placeLive(before, nowLive) }, { undo: { groups: before }, toast: tr('tabs.layout_group_moved', { name }) });
  return true;
}

export function setCollapsed(groupKey, collapsed) {
  if (isCollapsed(groupKey) === collapsed) return;
  patchLayout({ collapsed: { [groupKey]: collapsed } });
}

// setCollapsedMany({ group: bool }): fold or open several groups at once (Alt+[ / Alt+], "Collapse the others")
export function setCollapsedMany(map) {
  const changed = Object.fromEntries(Object.entries(map).filter(([g, v]) => isCollapsed(g) !== v));
  if (Object.keys(changed).length) patchLayout({ collapsed: changed });
}

// setFolded(t, folded, name, { quiet }): the user folds a card (true) or keeps it open (false); null gives it back to folding by
// itself. quiet: no toast and nothing to undo (opening a folded card's tab opens the card)
export function setFolded(t, folded, name, { quiet = false } = {}) {
  const k = cardKey(t);
  const was = foldOverride(t);
  if (was === folded) return;
  if (quiet) { patchLayout({ folded: { [k]: folded } }); return; }
  patchLayout({ folded: { [k]: folded } }, {
    undo: { folded: { [k]: was } },
    toast: folded === true ? tr('tabs.layout_folded', { name }) : folded === false ? tr('tabs.layout_kept_open', { name }) : '',
  });
}

// --- when the user last looked at each tab -----------------------------------------------------------------------------------
// A quiet card folds some minutes after the later of its last change of state and the last time the user was on it. Kept in the
// browser (each page folds by what it was shown), pruned to the live tabs.

const SEEN_KEY = 'swarmbox-herdr-seen';
let seen = null;
let seenActive = '';

function loadSeen() {
  if (seen) return seen;
  seen = new Map();
  try {
    const raw = JSON.parse(localStorage.getItem(SEEN_KEY) || '{}');
    for (const [k, v] of Object.entries(raw)) if (Number.isFinite(v)) seen.set(k, v);
  } catch (_) {}
  return seen;
}

function saveSeen() {
  try { localStorage.setItem(SEEN_KEY, JSON.stringify(Object.fromEntries(seen))); } catch (_) {}
}

// noteSeen(activeId, liveAddrs, now): called on every redraw; the tab the user leaves is seen until now
export function noteSeen(activeId, liveAddrs, now = Date.now()) {
  const m = loadSeen();
  const visible = typeof document === 'undefined' || document.visibilityState !== 'hidden';
  let changed = false;
  if (seenActive && seenActive !== activeId) { m.set(seenActive, now); changed = true; }
  if (activeId && visible) { m.set(activeId, now); if (seenActive !== activeId) changed = true; }
  seenActive = activeId || '';
  for (const k of [...m.keys()]) if (!liveAddrs.has(k)) { m.delete(k); changed = true; }
  if (changed) saveSeen();
}

export function lastSeenMs(address) {
  return loadSeen().get(address) || 0;
}

// --- drag ----------------------------------------------------------------------------------------------------------------------
// A card moves in its group, a group among the groups: pressed and moved 5 px with a mouse, or held still for a moment on a touch
// screen (a swipe scrolls the list). The others make room as it passes; the drop is the new order. Buttons never start a drag.

const DRAG_PX = 5;
const HOLD_MS = 320;
let drag = null;
let swallowClick = false;

function dragItems(container, item) {
  const cls = item.classList.contains('repo-group') ? 'repo-group' : 'agent-card';
  return [...container.children].filter((x) => x !== item && x.classList.contains(cls));
}

function startDrag(d) {
  d.active = true;
  d.top = d.item.offsetTop;
  d.grab = d.y - d.item.getBoundingClientRect().top; // where the item was taken: that point follows the pointer
  d.item.classList.add('is-dragging');
  document.body.classList.add('is-dragging-list');
  hold(true);
  if (d.touch && navigator.vibrate) { try { navigator.vibrate(8); } catch (_) {} }
  try { d.item.setPointerCapture(d.pointerId); } catch (_) {}
}

function moveDrag(d, y) {
  const want = d.top + (y - d.y);
  // the place is where the pointer is (a tall group taken by its header goes where its header is put), not the item's middle
  const point = want + d.grab;
  const others = dragItems(d.container, d.item);
  let before = null;
  for (const s of others) {
    if (point < s.offsetTop + s.offsetHeight / 2) { before = s; break; }
  }
  let next = d.item.nextElementSibling;
  while (next && !others.includes(next)) next = next.nextElementSibling;
  if (before !== next && others.length) {
    const tops = new Map(others.map((s) => [s, s.getBoundingClientRect().top]));
    if (before) d.container.insertBefore(d.item, before);
    else others[others.length - 1].after(d.item);
    for (const s of others) {
      const dy = tops.get(s) - s.getBoundingClientRect().top;
      if (dy && s.animate) s.animate([{ transform: `translateY(${dy}px)` }, { transform: 'none' }], { duration: 160, easing: 'cubic-bezier(.22,1,.36,1)' });
    }
  }
  d.item.style.transform = `translateY(${want - d.item.offsetTop}px)`;
}

function endDrag(d, cancelled) {
  d.item.classList.remove('is-dragging');
  d.item.style.transform = '';
  document.body.classList.remove('is-dragging-list');
  swallowClick = true;
  setTimeout(() => { swallowClick = false; }, 0);
  const isGroup = d.item.classList.contains('repo-group');
  const keys = [...d.container.children].filter((x) => x.classList.contains(isGroup ? 'repo-group' : 'agent-card'))
    .map((x) => (isGroup ? x.dataset.group : x.dataset.cardKey));
  hold(false);
  if (cancelled) { render(true); return; }
  if (isGroup) setGroupOrder(d.startKeys, keys, d.item.dataset.groupName || '');
  else setCardOrder(d.container.dataset.group, d.startKeys, keys, d.item.dataset.cardName || '');
  render(true);
}

function onPointerDown(e) {
  if (drag || e.button > 0 || !state.layout) return;
  const target = e.target;
  if (!target || !target.closest || target.closest('button, input, a, .agent-card-reply')) return;
  const card = target.closest('.repo-group-cards > .agent-card');
  const head = !card && target.closest('.repo-group-head');
  const item = card || (head && head.closest('.repo-group'));
  if (!item || !item.parentElement) return;
  const container = item.parentElement;
  const isGroup = !card;
  const startKeys = [...container.children].filter((x) => x.classList.contains(isGroup ? 'repo-group' : 'agent-card'))
    .map((x) => (isGroup ? x.dataset.group : x.dataset.cardKey));
  if (startKeys.length < 2) return;
  const d = { item, container, startKeys, x: e.clientX, y: e.clientY, pointerId: e.pointerId, touch: e.pointerType === 'touch', active: false, dead: false, timer: 0 };
  drag = d;
  if (d.touch) d.timer = setTimeout(() => { if (!d.dead && drag === d) startDrag(d); }, HOLD_MS);
  const move = (ev) => {
    if (ev.pointerId !== d.pointerId) return;
    if (!d.active) {
      const far = Math.hypot(ev.clientX - d.x, ev.clientY - d.y);
      if (d.touch) { if (far > 8) { d.dead = true; clearTimeout(d.timer); finish(); } return; }
      if (far < DRAG_PX) return;
      startDrag(d);
    }
    ev.preventDefault();
    moveDrag(d, ev.clientY);
  };
  const up = (ev) => { if (ev.pointerId === d.pointerId) finish(ev.type === 'pointercancel'); };
  const key = (ev) => { if (ev.key === 'Escape' && d.active) { ev.preventDefault(); ev.stopPropagation(); finish(true); } };
  const touchMove = (ev) => { if (d.active) ev.preventDefault(); };
  function finish(cancelled = false) {
    clearTimeout(d.timer);
    document.removeEventListener('pointermove', move, true);
    document.removeEventListener('pointerup', up, true);
    document.removeEventListener('pointercancel', up, true);
    document.removeEventListener('keydown', key, true);
    document.removeEventListener('touchmove', touchMove, { capture: true });
    if (drag === d) drag = null;
    if (d.active) endDrag(d, cancelled);
  }
  document.addEventListener('pointermove', move, true);
  document.addEventListener('pointerup', up, true);
  document.addEventListener('pointercancel', up, true);
  document.addEventListener('keydown', key, true);
  document.addEventListener('touchmove', touchMove, { capture: true, passive: false });
}

export const isDragging = () => Boolean(drag && drag.active);

// initSidebarLayout({ render, hold }): render(force) redraws the lists; hold(on) keeps background redraws away while a drag lasts
export function initSidebarLayout(opts = {}) {
  if (typeof opts.render === 'function') render = opts.render;
  if (typeof opts.hold === 'function') hold = opts.hold;
  const list = dom.sidebarAgentsEl;
  if (!list || list.dataset.layoutBound) return;
  list.dataset.layoutBound = '1';
  list.addEventListener('pointerdown', onPointerDown);
  // the click that ends a drag opens nothing
  list.addEventListener('click', (e) => { if (swallowClick) { e.stopPropagation(); e.preventDefault(); swallowClick = false; } }, true);
}
