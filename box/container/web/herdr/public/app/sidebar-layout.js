// The user's hand on the agent list (docs/sidebar-order.md): moving a card or a group (drag, Alt+↑/↓, the menus), folding a card,
// keeping one awake, collapsing a group, the tide's preferences, waking the quiet ones, undoing the last of these; and the clocks of
// the tide: when the user last looked at each tab or woke it, and the time the list is drawn at (it stands still while the pointer is
// on the list, so nothing changes height under it). The rules are in sidebar-order.js; the order itself is the server's (PATCH
// /api/layout), which every page follows.
//
// A change shows at once (the page's copy of the layout changes first), then goes to the server; its answer, or the `layout` message
// every page gets, is the order from then on.

import { boxFetch, boxNow } from './box-call.js';
import { state, dom } from './state.js';
import { t as tr } from './i18n.js';
import { showActionToast, showTermToast } from './ui-chrome.js';
import { moveKey, placeLive, cardKey, readOf, READ_MS, TIDE_DEFAULT, DENSITY_DEFAULT } from './sidebar-order.js';

let render = () => {};
let hold = () => {};
let onRead = () => {};
const undoStack = [];
const UNDO_MAX = 20;

// --- what the layout says ----------------------------------------------------------------------------------------------------

export function isCollapsed(groupKey) {
  return Boolean(state.layout && Array.isArray(state.layout.collapsed) && state.layout.collapsed.includes(groupKey));
}

// foldOverride(t): the user's word on a card: true (folded), false (kept awake), null (it follows the tide)
export function foldOverride(t) {
  const v = state.layout && state.layout.folded && state.layout.folded[cardKey(t)];
  return typeof v === 'boolean' ? v : null;
}

export const isFolded = (t) => foldOverride(t) === true;

// The tide's preferences (the layout's, one for every page): after how many quiet minutes a card dozes, the list's density
export function foldAfterMin() {
  const v = state.layout && state.layout.prefs && state.layout.prefs.fold_after_min;
  return typeof v === 'number' ? v : TIDE_DEFAULT;
}
export function density() {
  const v = state.layout && state.layout.prefs && state.layout.prefs.density;
  return typeof v === 'string' ? v : DENSITY_DEFAULT;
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
    prefs: { ...(l.prefs || {}), ...(p.prefs || {}) },
    seen: { ...(l.seen || {}) },
    woke: { ...(l.woke || {}) },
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
  // seen only goes forward (as on the server); woke is set or, by an undo, put back
  for (const [k, v] of Object.entries(p.seen || {})) if (!(next.seen[k] >= v)) next.seen[k] = v;
  for (const [k, v] of Object.entries(p.woke || {})) {
    if (v === null) delete next.woke[k];
    else next.woke[k] = v;
  }
  state.layout = next;
}

// The changes go to the server one after the other, in the order they were made (two quick ones, a fold then an open, must not
// arrive the other way round), and the layout the server answers is taken only once none is still on its way: until then the
// page's own copy, with every change in it, is the one drawn (a snapshot or a `layout` message meanwhile is older than it).
let queue = Promise.resolve();
let inFlight = 0;
let missedRemote = false;
export const layoutPending = () => inFlight > 0;

// skippedRemoteLayout(): a `layout` message (another page's change) came while a change of this page was on its way, so the page did
// not take it; the answer to its own change may be older than that one, so once none is on its way the page reads the layout again
export function skippedRemoteLayout() {
  missedRemote = true;
}

async function catchUp() {
  try {
    const r = await boxFetch('/api/layout');
    const d = r.ok ? await r.json().catch(() => null) : null;
    if (!d || !d.layout || inFlight > 0) return;
    if (JSON.stringify(d.layout) !== JSON.stringify(state.layout)) {
      state.layout = d.layout;
      render();
    }
  } catch (_) {}
}

async function send(p, now) {
  try {
    const r = await (now ? boxNow : boxFetch)('/api/layout', { method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(p) });
    const d = r.ok ? await r.json().catch(() => null) : null;
    return d && d.layout ? d.layout : null;
  } catch (_) {
    return null;
  }
}

// patchLayout(p, { undo, toast, draw, quiet }): change the layout here and on the server. undo: the patch that puts it back (kept for
// Ctrl+Z and the toast's Undo); toast: what the toast says; draw: false when the caller draws the list itself (a clock, told from a
// redraw); quiet: no warning when the server could not keep it; now: not kept for a box that is away (a clock, told again a minute
// later: nobody asked for it, so the connection card does not name it)
export function patchLayout(p, { undo = null, toast = '', draw = true, quiet = false, now = false } = {}) {
  if (!state.layout) return Promise.resolve();
  applyLocal(p);
  if (draw) render(true);
  if (undo) {
    undoStack.push(undo);
    if (undoStack.length > UNDO_MAX) undoStack.shift();
  }
  if (toast) showActionToast(toast, undo ? [{ label: tr('tabs.layout_undo'), onClick: undoLast }] : [], 6000);
  inFlight += 1;
  queue = queue.then(() => send(p, now)).then((layout) => {
    inFlight -= 1;
    if (!layout && !quiet) showTermToast(tr('tabs.layout_save_failed'), 'warn', 5000);
    if (inFlight > 0 || !layout) return;
    if (missedRemote) { missedRemote = false; catchUp(); return; }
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
  if (typeof u.fn === 'function') {
    u.fn();
    render(true);
    showActionToast(tr('tabs.layout_undone'), [], 3000);
    return true;
  }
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
  return setCardOrder(groupKey, keys, now, name);
}

// setCardOrder(groupKey, keys, now, name): a group's cards on screen in a new order (a drop, a move); the cards not on screen (in the
// dock) keep their places
export function setCardOrder(groupKey, keys, now, name) {
  if (now.length === keys.length && now.every((k, i) => k === keys[i])) return false;
  const full = (state.layout && state.layout.cards && state.layout.cards[groupKey]) || keys;
  patchLayout({ cards: { [groupKey]: placeLive(full, now) } }, { undo: { cards: { [groupKey]: full.slice() } }, toast: tr('tabs.layout_moved', { name }) });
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

// setFolded(t, folded, name, { quiet }): the user folds a card to one line (true) or opens it (false: back to the tide). quiet: no toast
// and nothing to undo (opening a folded card's tab opens the card)
export function setFolded(t, folded, name, { quiet = false } = {}) {
  const k = cardKey(t);
  const was = foldOverride(t);
  if (Boolean(folded) === (was === true)) return;
  const to = folded ? true : null;
  if (quiet) { patchLayout({ folded: { [k]: to } }); return; }
  patchLayout({ folded: { [k]: to } }, {
    undo: { folded: { [k]: was } },
    toast: tr(folded ? 'tabs.layout_folded' : 'tabs.layout_unfolded', { name }),
  });
}

// unfoldMany(terms, toast): the cards the user folded open again ("Unfold every agent"), one step to undo
export function unfoldMany(terms, toast) {
  const ks = (terms || []).filter((t) => isFolded(t)).map((t) => cardKey(t));
  if (!ks.length) return;
  patchLayout({ folded: Object.fromEntries(ks.map((k) => [k, null])) }, {
    undo: { folded: Object.fromEntries(ks.map((k) => [k, true])) },
    toast,
  });
}

// setAwake(t, on, name): the user keeps a quiet card awake (out of the tide until it works again), or gives it back to the tide
export function setAwake(t, on, name) {
  const k = cardKey(t);
  const was = foldOverride(t);
  if (Boolean(on) === (was === false)) return;
  patchLayout({ folded: { [k]: on ? false : null } }, {
    undo: { folded: { [k]: was } },
    toast: tr(on ? 'tabs.layout_awake' : 'tabs.layout_tide', { name }),
  });
}

// setPrefs({ fold_after_min, density }): the tide's preferences, for every page
export function setPrefs(prefs) {
  patchLayout({ prefs });
}

// --- the tide's clocks -----------------------------------------------------------------------------------------------------------
// A quiet card dozes some minutes after the later of its last change of state, the last time the user was on it (its tab, or the card
// itself read for a moment: readOf) and the last time the user woke it. The layout keeps the last two (seen, woke: card key -> this
// page's Date.now()), so every page goes by them. A page tells the server only when something happens: the user leaves a tab or a
// card they read, wakes agents, and, while they stay on a tab or a card, once every BEAT_MS (what another page knows of it).

const BEAT_MS = 60000;
const OLD_SEEN_KEY = 'swarmbox-herdr-seen';
const OLD_WOKE_KEY = 'swarmbox-herdr-woke';
let seenActive = '';
const beats = new Map(); // address -> the last time this page told the server the user is on it
let migrated = false;

const clockOf = (name, t) => {
  const m = state.layout && state.layout[name];
  const v = m && t ? m[cardKey(t)] : 0;
  return Number.isFinite(v) ? v : 0;
};
export const lastSeenMs = (t) => clockOf('seen', t);
export const wokeMs = (t) => clockOf('woke', t);

const termOf = (address) => (address ? state.terminals.find((t) => t.address === address) : null);

// sendSeen({ address: ms }): the user was on these cards then (the server keeps the later of its time and this one)
function sendSeen(stamps) {
  const seen = {};
  for (const [a, ms] of Object.entries(stamps)) {
    const t = termOf(a);
    if (t) { seen[cardKey(t)] = ms; beats.set(a, ms); }
  }
  if (Object.keys(seen).length) patchLayout({ seen }, { draw: false, quiet: true, now: true });
}

// The clocks this browser kept before the layout had them (localStorage, by address): given to the server once, then dropped
function migrateClocks() {
  if (migrated || !state.layout || !state.terminals.length || typeof localStorage === 'undefined') return;
  migrated = true;
  const p = { seen: {}, woke: {} };
  for (const [key, name] of [[OLD_SEEN_KEY, 'seen'], [OLD_WOKE_KEY, 'woke']]) {
    let raw = null;
    try { raw = JSON.parse(localStorage.getItem(key) || 'null'); } catch (_) {}
    try { localStorage.removeItem(key); } catch (_) {}
    for (const [a, v] of Object.entries(raw && typeof raw === 'object' ? raw : {})) {
      const t = termOf(a);
      if (t && Number.isFinite(v) && v > clockOf(name, t)) p[name][cardKey(t)] = v;
    }
  }
  if (Object.keys(p.seen).length || Object.keys(p.woke).length) patchLayout(p, { draw: false, quiet: true });
}

// noteSeen(activeId, now): called on every redraw. The tab the user leaves is seen until now; the open tab and the card they read are
// seen now, told to the server once every BEAT_MS.
export function noteSeen(activeId, now = Date.now()) {
  migrateClocks();
  const visible = typeof document === 'undefined' || document.visibilityState !== 'hidden';
  const stamps = {};
  if (seenActive && seenActive !== activeId) stamps[seenActive] = now;
  if (focusOn && typeof document !== 'undefined' && readCard(document.activeElement) !== focusOn) { focusOn = ''; followReading(); }
  for (const a of [activeId, readOf(reading, now)]) {
    if (a && visible && !(now - (beats.get(a) || 0) < BEAT_MS)) stamps[a] = now;
  }
  seenActive = activeId || '';
  for (const a of [...beats.keys()]) if (!termOf(a)) beats.delete(a);
  sendSeen(stamps);
}

// The card the user reads ({ address, since }): the pointer on a whole card, else the focus on one. Followed by address, not by node,
// so a redraw under the pointer does not start the moment again. Leaving a card read for READ_MS or more sees it until then.
let reading = null;
let readTimer = 0;
let pointerOn = '';
let focusOn = '';

function readCard(el) {
  const card = el && el.closest ? el.closest('#sidebar-agents .agent-card[data-place="card"]') : null;
  return card && !card.classList.contains('is-folded') ? card.dataset.rowFor || '' : '';
}
function followReading() {
  const address = pointerOn || focusOn;
  if ((reading ? reading.address : '') === address) return;
  const read = readOf(reading);
  if (read) sendSeen({ [read]: Date.now() });
  reading = address ? { address, since: Date.now() } : null;
  clearTimeout(readTimer);
  // once read, the card is seen now: its fuse fills again while the user is still on it
  if (reading) readTimer = setTimeout(() => { if (readOf(reading)) onRead(); }, READ_MS + 50);
}
function bindReading(list) {
  list.addEventListener('pointerover', (e) => {
    if (e.pointerType === 'touch') return;
    pointerOn = readCard(e.target);
    followReading();
  });
  list.addEventListener('pointerleave', () => { pointerOn = ''; followReading(); });
  list.addEventListener('focusin', (e) => { focusOn = readCard(e.target); followReading(); });
  list.addEventListener('focusout', (e) => {
    if (!e.relatedTarget || !list.contains(e.relatedTarget)) { focusOn = ''; followReading(); }
  });
}

// wake(terms, toast): the quiet ones become cards again, their clock from now (they doze again after the minutes), on every page; one
// step to undo (Ctrl+Z or the toast's Undo)
export function wake(terms, toast) {
  const list = (terms || []).filter((t) => t && t.address);
  if (!list.length) return false;
  const now = Date.now();
  const woke = {};
  const before = {};
  for (const t of list) {
    const k = cardKey(t);
    woke[k] = now;
    before[k] = clockOf('woke', t) || null;
  }
  patchLayout({ woke }, { undo: { woke: before }, toast });
  return true;
}

// pushUndo(fn, toast): a change the page keeps itself (not the layout), made already: fn puts it back (Ctrl+Z, the toast's Undo)
export function pushUndo(fn, toast) {
  undoStack.push({ fn });
  if (undoStack.length > UNDO_MAX) undoStack.shift();
  render(true);
  if (toast) showActionToast(toast, [{ label: tr('tabs.layout_undo'), onClick: undoLast }], 6000);
}

// tideNow(): the time the tide is drawn at. While the pointer is on the agent list it stands still (nothing dozes or docks under
// it); a moment after the pointer leaves, the list catches up (and slides, see tabs.js).
const HOLD_LEAVE_MS = 500;
let heldAt = 0;
let leaveTimer = 0;
export const tideNow = () => heldAt || Date.now();
export const tideHeld = () => Boolean(heldAt);

function bindTideHold(list) {
  list.addEventListener('pointerenter', (e) => {
    if (e.pointerType === 'touch') return;
    clearTimeout(leaveTimer);
    if (!heldAt) heldAt = Date.now();
  });
  list.addEventListener('pointerleave', (e) => {
    if (e.pointerType === 'touch') return;
    clearTimeout(leaveTimer);
    leaveTimer = setTimeout(() => { heldAt = 0; if (!isDragging()) render(true); }, HOLD_LEAVE_MS);
  });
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

// initSidebarLayout({ render, hold, read }): render(force) redraws the lists; hold(on) keeps background redraws away while a drag lasts;
// read() shows that a card the user reads is seen now (its fuse)
export function initSidebarLayout(opts = {}) {
  if (typeof opts.render === 'function') render = opts.render;
  if (typeof opts.hold === 'function') hold = opts.hold;
  if (typeof opts.read === 'function') onRead = opts.read;
  const list = dom.sidebarAgentsEl;
  if (!list || list.dataset.layoutBound) return;
  list.dataset.layoutBound = '1';
  list.addEventListener('pointerdown', onPointerDown);
  bindTideHold(list);
  bindReading(list);
  // the click that ends a drag opens nothing
  list.addEventListener('click', (e) => { if (swallowClick) { e.stopPropagation(); e.preventDefault(); swallowClick = false; } }, true);
}
