// Focus of the Studio's modal dialogs (Settings, the studio popover, the page panel, the sessions sheet, the file drawer).
//
// openDialog(el, { initial, returnTo, hideAfter }) remembers what had the focus (the opener), makes `el` live again (not inert, not
// hidden) and moves the focus into it: `initial` (an element, a selector or a function returning one), else its first control,
// else the dialog itself (tabindex=-1). While dialogs are open, Tab and Shift+Tab cycle inside the topmost one, and a focus that
// lands outside it (a background refresh focusing the terminal, Tab out of an embedded frame) is taken back.
//
// closeDialog(el) gives the focus back to the opener (or, when the opener is gone, to the dialog below or to the terminal), then
// makes `el` inert, and `visibility: hidden` once its closing transition (`hideAfter` ms) is over, so none of its controls stay in
// the Tab order or the accessibility tree. A dialog opened with a pointer gives the focus to the terminal instead of to a toolbar
// button (typing goes back where it was); one opened from the keyboard returns to its opener.
//
// Opening a dialog from another one stacks it: closing the top one returns into the one below. A dialog that closes the other
// before opening (the palette running "Settings", the file drawer's "Sysop settings") gets that dialog's opener, as the focus is
// back there by then.

import { actions } from './state.js';

const FOCUSABLE = 'a[href], button, input, select, textarea, iframe, summary, [tabindex], [contenteditable=""], [contenteditable="true"]';
const stack = []; // { el, returnTo, pointer, last }
const hideTimers = new Map();
let modality = 'keyboard';
let bound = false;

const doc = () => (typeof document !== 'undefined' ? document : null);

// Tab at the last control goes to the first, Shift+Tab at the first to the last, and from outside the list to its first (or
// last) one; anything else is the browser's own move inside the dialog (null).
export function trapTarget(items, active, back) {
  if (!items.length) return null;
  const i = items.indexOf(active);
  if (i < 0) return back ? items[items.length - 1] : items[0];
  if (!back && i === items.length - 1) return items[0];
  if (back && i === 0) return items[items.length - 1];
  return null;
}

// Where the focus goes back on close: nowhere of its own (the fallback) when the opener is gone, or when a pointer opened the
// dialog from a button (a text field keeps it: the user was typing there).
export function returnTarget(rec) {
  const el = rec && rec.returnTo;
  if (!el || el.isConnected === false || typeof el.focus !== 'function') return null;
  if (rec.pointer && !isTextField(el)) return null;
  return el;
}

export function isTextField(el) {
  if (!el || !el.tagName) return false;
  if (el.isContentEditable) return true;
  if (el.tagName === 'TEXTAREA') return true;
  if (el.tagName !== 'INPUT') return false;
  return !/^(button|submit|reset|checkbox|radio|range|color|file|image)$/i.test(el.type || 'text');
}

function visible(n) {
  if (n.disabled || (n.tagName === 'INPUT' && n.type === 'hidden')) return false;
  if (n.tabIndex < 0 || (n.closest && n.closest('[inert]'))) return false;
  if (typeof n.getClientRects === 'function' && !n.getClientRects().length) return false;
  if (typeof getComputedStyle === 'function' && getComputedStyle(n).visibility === 'hidden') return false;
  return true;
}

export function focusableIn(root) {
  return root && root.querySelectorAll ? Array.from(root.querySelectorAll(FOCUSABLE)).filter(visible) : [];
}

function focusEl(el) {
  if (!el || typeof el.focus !== 'function') return false;
  try { el.focus({ preventScroll: true }); } catch (_) { return false; }
  return doc()?.activeElement === el;
}

// The dialog itself takes the focus when it has no control (its role=dialog element, or the container).
function focusDialogItself(el) {
  const box = (el.matches && el.matches('[role="dialog"]')) ? el : (el.querySelector && el.querySelector('[role="dialog"]')) || el;
  if (box.hasAttribute && !box.hasAttribute('tabindex')) box.setAttribute('tabindex', '-1');
  return focusEl(box);
}

function focusInto(rec, initial) {
  let target = typeof initial === 'function' ? initial() : initial;
  if (typeof target === 'string') target = rec.el.querySelector?.(target);
  // a heading named as the start takes the focus without joining the Tab order
  if (target && target.matches && target.hasAttribute && !target.matches(FOCUSABLE) && !target.hasAttribute('tabindex')) target.setAttribute('tabindex', '-1');
  if (target && rec.el.contains?.(target) && focusEl(target)) return;
  if (rec.last && rec.el.contains?.(rec.last) && visible(rec.last) && focusEl(rec.last)) return;
  const first = focusableIn(rec.el)[0];
  if (first && focusEl(first)) return;
  focusDialogItself(rec.el);
}

// The focus into the top dialog, where it last was: false when none is open
export function focusTopDialog() {
  const top = stack[stack.length - 1];
  if (top) focusInto(top, null);
  return Boolean(top);
}

// Whether a dialog is open
export const anyDialog = () => stack.length > 0;

// Whether the last thing the person did was a press (a mouse, a finger), not a key
export const byPointer = () => modality === 'pointer';

export function isDialogOpen(el) {
  return stack.some((r) => r.el === el);
}

export function openDialog(el, { initial = null, returnTo = null } = {}) {
  if (!el) return;
  bind();
  clearTimeout(hideTimers.get(el));
  hideTimers.delete(el);
  el.inert = false;
  el.removeAttribute?.('inert');
  el.removeAttribute?.('aria-hidden');
  if (el.style) el.style.visibility = '';
  let rec = stack.find((r) => r.el === el);
  if (rec) {
    // opened again while open (new content): it keeps its opener, moves to the top, and the focus follows `initial` if given
    stack.splice(stack.indexOf(rec), 1);
    stack.push(rec);
    if (initial) focusInto(rec, initial);
    return;
  }
  const active = doc()?.activeElement;
  const opener = returnTo || (active && active !== doc().body && !el.contains?.(active) ? active : null);
  rec = { el, returnTo: opener, pointer: modality === 'pointer', last: null };
  stack.push(rec);
  focusInto(rec, initial);
}

export function closeDialog(el, { hideAfter = 0 } = {}) {
  if (!el) return;
  bind();
  const i = stack.findIndex((r) => r.el === el);
  const rec = i >= 0 ? stack.splice(i, 1)[0] : null;
  // a dialog opened from this one (which closes under it, as the sessions sheet does for Settings) returns where this one would
  if (rec) for (const r of stack) if (r.returnTo && el.contains?.(r.returnTo)) Object.assign(r, { returnTo: rec.returnTo, pointer: rec.pointer });
  const active = doc()?.activeElement;
  const hadFocus = !active || active === doc()?.body || Boolean(el.contains?.(active));
  if (rec && hadFocus) {
    const below = stack[stack.length - 1];
    if (!focusEl(returnTarget(rec))) {
      if (below) focusInto(below, null);
      else if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop();
    }
    // nothing took it (a phone, no terminal): the focus leaves the closing dialog rather than stay on a control about to go inert
    const now = doc()?.activeElement;
    if (now && el.contains?.(now) && typeof now.blur === 'function') now.blur();
  }
  el.inert = true;
  el.setAttribute?.('inert', '');
  clearTimeout(hideTimers.get(el));
  if (hideAfter > 0) hideTimers.set(el, setTimeout(() => { hideTimers.delete(el); if (!isDialogOpen(el) && el.style) el.style.visibility = 'hidden'; }, hideAfter));
  else if (el.style) el.style.visibility = 'hidden';
}

// A dialog closed from the start (the page's markup) is inert and hidden like one closed later.
export function initClosedDialog(el) {
  if (el && !isDialogOpen(el)) closeDialog(el);
}

// A surface that keeps its own focus (the tour's card, a tab's context menu) may take it from under a dialog; so may the connection
// card, which is over every dialog: its buttons come after the dialog's last control in the Tab cycle.
const OWN_FOCUS = '[role="dialog"], [role="menu"], .conn-card';

const ownFocus = (a) => Boolean(a.closest && a.closest(OWN_FOCUS)) && !stack.some((r) => r.el.contains(a));

// withCard(items, card, active, back): the next control in the cycle dialog -> card -> dialog when the move enters, leaves or walks the
// card, or null: inside the dialog, trapTarget and the browser move
export function withCard(items, card, active, back) {
  if (!card.length || !items.length) return null;
  const ring = [...items, ...card];
  const i = ring.indexOf(active);
  if (i < 0) return null;
  const next = ring[(i + (back ? -1 : 1) + ring.length) % ring.length];
  return card.includes(active) || card.includes(next) ? next : null;
}

function onKeyDown(e) {
  modality = 'keyboard';
  const top = stack[stack.length - 1];
  if (e.key !== 'Tab' || !top || e.ctrlKey || e.metaKey || e.altKey) return;
  const items = focusableIn(top.el);
  const viaCard = withCard(items, focusableIn(doc().getElementById?.('conn-card')), doc().activeElement, e.shiftKey);
  if (viaCard) {
    e.preventDefault();
    focusEl(viaCard);
    return;
  }
  if (ownFocus(doc().activeElement || {})) return;
  if (!items.length) {
    e.preventDefault();
    focusDialogItself(top.el);
    return;
  }
  const target = trapTarget(items, doc().activeElement, e.shiftKey);
  if (target) {
    e.preventDefault();
    focusEl(target);
  }
}

// The focus outside the top dialog is taken back on the next turn, if it is still out by then: a hidden copy field that takes it
// for an instant (and is removed) keeps its select-and-copy, and leaves the focus where it was rather than on the page's body.
function onFocusIn(e) {
  const top = stack[stack.length - 1];
  if (!top || !e.target || e.target === doc().body) return;
  if (top.el.contains(e.target)) {
    top.last = e.target;
    return;
  }
  setTimeout(() => {
    if (stack[stack.length - 1] !== top) return;
    const a = doc().activeElement;
    if (a && a !== doc().body && (top.el.contains(a) || ownFocus(a))) return;
    focusInto(top, null);
  }, 0);
}

export function bind() {
  const d = doc();
  if (bound || !d || typeof d.addEventListener !== 'function') return;
  bound = true;
  d.addEventListener('keydown', onKeyDown, true);
  d.addEventListener('pointerdown', () => { modality = 'pointer'; }, true);
  d.addEventListener('focusin', onFocusIn, true);
}
