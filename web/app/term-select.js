// Text selection on a touch screen (box/docs/web-terminal.md, "Selecting text on a phone").
//
// xterm.js draws on a canvas and selects with a mouse: a finger gets no handles, no magnifier, no Copy. A long press on the terminal
// lays its text over it, row for row in its font and size, scrolled where the terminal is: plain text the phone selects natively.
// The view fills the terminal's room (#term-wrap), not the terminal: that one slides up under the keyboard or the row of keys
// (kb-overlay.js), and would take the view's bar with it, under the page's header.
// What is copied, from the system's menu or the Copy button, is the same rows selected in the terminal and copied with its smart copy
// (soft wraps and the agents' boxes undone, getSmartSelection). The view is a still: it closes with a plain tap on its text (back to
// the terminal, keyboard up), Cancel, Esc, a copy from its button, or a tab switch.

import { state, dom, activeSession } from './state.js';
import { t } from './i18n.js';
import { ICO_COPY_SVG, ICO_TEXT_SELECT_SVG } from './icons.js';
import { sessionRowHeight } from './touch-scroll.js';
import { getSmartSelection, copyTextSilently } from './terminal.js';
import { showTermToast } from './ui-chrome.js';

export const LONG_PRESS_MS = 480;
export const LONG_PRESS_SLOP = 10;

let view = null;

// The columns of a buffer row's characters: translateToString walks the cells the same way (a wide character's second cell gives
// nothing), so colOf[i] is the column of the string's i-th UTF-16 unit.
export function rowColumns(line, cols) {
  const colOf = [];
  if (!line) return colOf;
  for (let x = 0; x < cols; x++) {
    const cell = line.getCell(x);
    if (!cell) break;
    const w = cell.getWidth();
    if (w === 0) continue;
    const ch = cell.getChars() || ' ';
    for (let i = 0; i < ch.length; i++) colOf.push(x);
  }
  return colOf;
}

// A point of the page's selection as a buffer row and a column (the column the character at that offset starts on; past the
// text, the row's end).
export function bufferPoint(buf, cols, y, offset) {
  const colOf = rowColumns(buf.getLine(y), cols);
  return { y, x: offset < colOf.length ? colOf[offset] : cols };
}

// The selected text, through the terminal's smart copy: the same cells selected in xterm, read, and the selection dropped.
export function smartTextOf(term, a, b) {
  let s = a;
  let e = b;
  if (e.y < s.y || (e.y === s.y && e.x < s.x)) { s = b; e = a; }
  const cols = term.cols;
  const length = (e.y * cols + e.x) - (s.y * cols + s.x);
  if (length <= 0) return '';
  term.select(s.x, s.y, length);
  try {
    return getSmartSelection(term);
  } finally {
    term.clearSelection();
  }
}

function pointIn(rowsEl, node, offset) {
  if (!node) return null;
  if (node === rowsEl) {
    const kids = rowsEl.children;
    if (!kids.length) return null;
    const k = Math.min(offset, kids.length - 1);
    return { y: Number(kids[k].dataset.y), offset: offset >= kids.length ? Infinity : 0 };
  }
  const el = node.nodeType === 3 ? node.parentElement : node;
  const row = el && el.closest ? el.closest('.ts-row') : null;
  if (!row || !rowsEl.contains(row)) return null;
  const off = node.nodeType === 3 ? offset : (offset > 0 ? Infinity : 0);
  return { y: Number(row.dataset.y), offset: off };
}

function selectionText() {
  if (!view) return '';
  const sel = window.getSelection ? window.getSelection() : null;
  if (!sel || sel.isCollapsed || !sel.rangeCount) return '';
  const raw = sel.toString();
  const a = pointIn(view.rowsEl, sel.anchorNode, sel.anchorOffset);
  const b = pointIn(view.rowsEl, sel.focusNode, sel.focusOffset);
  if (!a || !b) return raw;
  try {
    const buf = view.sess.term.buffer.active;
    const cols = view.sess.term.cols;
    return smartTextOf(view.sess.term, bufferPoint(buf, cols, a.y, a.offset), bufferPoint(buf, cols, b.y, b.offset)) || raw;
  } catch (_) {
    return raw;
  }
}

function syncCopyButton() {
  if (!view) return;
  const sel = window.getSelection ? window.getSelection() : null;
  const has = Boolean(sel && !sel.isCollapsed && sel.rangeCount && view.rowsEl.contains(sel.anchorNode));
  view.copyBtn.disabled = !has;
  view.bar.dataset.has = has ? '1' : '0';
  let title = t('terminal.select_title');
  if (has) {
    const a = pointIn(view.rowsEl, sel.anchorNode, sel.anchorOffset);
    const b = pointIn(view.rowsEl, sel.focusNode, sel.focusOffset);
    title = t('terminal.select_lines', { n: a && b ? Math.abs(a.y - b.y) + 1 : 1 });
  }
  // written only when it changes: it is a live region, and a drag of the handles fires this many times a second
  if (view.titleEl.textContent !== title) view.titleEl.textContent = title;
  const hint = t(has ? 'terminal.select_adjust' : 'terminal.select_hint');
  if (view.hintEl.textContent !== hint) view.hintEl.textContent = hint;
}

export function isTermSelectOpen() {
  return Boolean(view);
}

export function closeTermSelect() {
  if (!view) return;
  const v = view;
  view = null;
  document.removeEventListener('selectionchange', v.onSel);
  document.removeEventListener('keydown', v.onKey, true);
  try { const sel = window.getSelection(); if (sel && v.rowsEl.contains(sel.anchorNode)) sel.removeAllRanges(); } catch (_) {}
  v.el.remove();
  if (dom.appEl) dom.appEl.dataset.termSelect = '0';
}

export function openTermSelect() {
  const sess = activeSession();
  const host = dom.terminalHostEl;
  const wrap = dom.termWrapEl;
  if (!sess || !sess.term || !host || !wrap) return false;
  closeTermSelect();
  // the keyboard goes down: the view is for reading and selecting
  const ae = document.activeElement;
  if (ae && typeof ae.blur === 'function' && ae !== document.body) ae.blur();

  const term = sess.term;
  const buf = term.buffer.active;
  const rowH = sessionRowHeight(sess);
  const theme = term.options.theme || {};

  const el = document.createElement('div');
  el.className = 'term-select';
  el.setAttribute('role', 'dialog');
  el.setAttribute('aria-label', t('terminal.select_title'));
  if (theme.background) el.style.background = theme.background;

  const rowsEl = document.createElement('div');
  rowsEl.className = 'term-select-rows';
  rowsEl.style.fontFamily = term.options.fontFamily;
  rowsEl.style.fontSize = `${term.options.fontSize}px`;
  rowsEl.style.setProperty('--ts-row-h', `${rowH}px`);
  if (theme.foreground) rowsEl.style.color = theme.foreground;
  const frag = document.createDocumentFragment();
  for (let y = 0; y < buf.length; y++) {
    const line = buf.getLine(y);
    const row = document.createElement('div');
    row.className = 'ts-row';
    row.dataset.y = String(y);
    const text = line ? line.translateToString(true) : '';
    if (text) row.textContent = text;
    frag.appendChild(row);
  }
  rowsEl.appendChild(frag);

  const bar = document.createElement('div');
  bar.className = 'term-select-bar';
  const icoEl = document.createElement('span');
  icoEl.className = 'term-select-ico';
  icoEl.innerHTML = ICO_TEXT_SELECT_SVG;
  const wordsEl = document.createElement('div');
  wordsEl.className = 'term-select-words';
  const titleEl = document.createElement('span');
  titleEl.className = 'term-select-title';
  titleEl.setAttribute('role', 'status');
  const hintEl = document.createElement('span');
  hintEl.className = 'term-select-hint';
  wordsEl.append(titleEl, hintEl);
  const copyBtn = document.createElement('button');
  copyBtn.type = 'button';
  copyBtn.className = 'term-select-copy';
  copyBtn.innerHTML = ICO_COPY_SVG;
  copyBtn.append(t('terminal.select_copy'));
  copyBtn.disabled = true;
  const closeBtn = document.createElement('button');
  closeBtn.type = 'button';
  closeBtn.className = 'term-select-close';
  closeBtn.textContent = t('terminal.select_cancel');
  bar.append(icoEl, wordsEl, closeBtn, copyBtn);
  el.append(rowsEl, bar);

  // keep the selection: a press on the bar must not clear it before its click
  bar.addEventListener('pointerdown', (e) => { if (e.target.closest('button')) e.preventDefault(); });
  bar.addEventListener('mousedown', (e) => { if (e.target.closest('button')) e.preventDefault(); });
  copyBtn.addEventListener('click', () => {
    const text = selectionText();
    if (!text) return;
    copyTextSilently(text);
    showTermToast(`✓ ${t('terminal.copied')}`, 'ok', 1600);
    closeTermSelect();
  });
  closeBtn.addEventListener('click', () => closeTermSelect());
  // the system's own Copy (the menu over a selection, Cmd+C on a tablet's keyboard) gets the smart text too
  rowsEl.addEventListener('copy', (ev) => {
    const text = selectionText();
    if (!text || !ev.clipboardData) return;
    ev.preventDefault();
    ev.clipboardData.setData('text/plain', text);
  });

  // a plain tap on the text goes back to the terminal, its keyboard up: the focus is given in the touch's end itself, which iOS
  // takes as the user's gesture (it may give no click over selectable text); a mouse's click does the same. A tap while something
  // is selected only drops the selection, as everywhere on a phone.
  const selected = () => { const s = window.getSelection ? window.getSelection() : null; return Boolean(s && !s.isCollapsed); };
  const back = () => { closeTermSelect(); try { sess.term.focus(); } catch (_) {} };
  let tap = null;
  rowsEl.addEventListener('touchstart', (e) => {
    const p = e.touches.length === 1 ? e.touches[0] : null;
    tap = p ? { x: p.clientX, y: p.clientY, at: Date.now(), had: selected() } : null;
  }, { passive: true });
  rowsEl.addEventListener('touchmove', (e) => {
    const p = e.touches[0];
    if (tap && (!p || e.touches.length > 1 || Math.hypot(p.clientX - tap.x, p.clientY - tap.y) > LONG_PRESS_SLOP)) tap = null;
  }, { passive: true });
  rowsEl.addEventListener('touchend', (e) => {
    const t0 = tap;
    tap = null;
    if (!t0 || t0.had || selected() || Date.now() - t0.at > 350) return;
    if (e.cancelable) e.preventDefault();
    back();
  }, { passive: false });
  let hadSelection = false;
  rowsEl.addEventListener('mousedown', () => { hadSelection = selected(); });
  rowsEl.addEventListener('click', () => {
    if (!view || hadSelection || selected()) return;
    back();
  });
  const onSel = () => syncCopyButton();
  const onKey = (e) => {
    if (e.key === 'Escape') {
      e.preventDefault();
      e.stopPropagation();
      closeTermSelect();
    }
  };
  view = { el, rowsEl, bar, copyBtn, titleEl, hintEl, sess, onSel, onKey };
  document.addEventListener('selectionchange', onSel);
  document.addEventListener('keydown', onKey, true);
  wrap.appendChild(el);
  if (dom.appEl) dom.appEl.dataset.termSelect = '1';
  syncCopyButton();
  // the same rows where the terminal shows them (slid: how far its top is above the view's), with room above the first one, so it
  // can be scrolled out from under the bar, and below the last one what the terminal has there (less than a row)
  const room = bar.offsetTop + bar.offsetHeight + 8;
  rowsEl.style.paddingTop = `${room}px`;
  rowsEl.style.paddingBottom = `${Math.max(0, host.offsetHeight - term.rows * rowH)}px`;
  const slid = rowsEl.getBoundingClientRect().top - host.getBoundingClientRect().top;
  rowsEl.scrollTop = Math.round(buf.viewportY * rowH + slid) + room;
  return true;
}

// A long press on the terminal opens the view. The touch that opened it does nothing else: its end gives no click (no keyboard).
export function attachLongPress() {
  const wrap = dom.termWrapEl;
  if (!wrap || wrap.dataset.longPress === '1') return;
  wrap.dataset.longPress = '1';
  let timer = 0;
  let x0 = 0;
  let y0 = 0;
  let fired = false;
  const cancel = () => { if (timer) { clearTimeout(timer); timer = 0; } };
  const outside = (e) => e.target && e.target.closest && e.target.closest('button, a, input, textarea, .term-select');
  wrap.addEventListener('touchstart', (e) => {
    cancel();
    fired = false;
    if (outside(e) || e.touches.length !== 1 || !activeSession()) return;
    x0 = e.touches[0].clientX;
    y0 = e.touches[0].clientY;
    timer = setTimeout(() => {
      timer = 0;
      if (window.visualViewport && window.visualViewport.scale > 1.02) return;
      fired = openTermSelect();
      if (fired && navigator.vibrate) { try { navigator.vibrate(8); } catch (_) {} }
    }, LONG_PRESS_MS);
  }, { capture: true, passive: true });
  wrap.addEventListener('touchmove', (e) => {
    if (!timer) return;
    const tt = e.touches[0];
    if (e.touches.length !== 1 || !tt || Math.hypot(tt.clientX - x0, tt.clientY - y0) > LONG_PRESS_SLOP) cancel();
  }, { capture: true, passive: true });
  wrap.addEventListener('touchcancel', () => { cancel(); fired = false; }, { capture: true, passive: true });
  wrap.addEventListener('touchend', (e) => {
    cancel();
    if (!fired) return;
    fired = false;
    if (e.cancelable) e.preventDefault();
    e.stopPropagation();
  }, { capture: true, passive: false });
}

export function onTabSwitched() {
  if (view && view.sess.address !== state.activeId) closeTermSelect();
}
