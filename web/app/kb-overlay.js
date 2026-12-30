// The phone's keyboard goes over the terminal, never into it (box/docs/web-terminal.md, "The phone's keyboard").
//
// While the on-screen keyboard is up, the page is as tall as what it leaves (syncViewport), but the terminal keeps the size it had
// without it: no resize reaches the PTY, so the agent's screen is not redrawn and nothing reflows when the keyboard comes or goes.
// The terminal is slid up instead, so the rows by the cursor (the prompt, at the bottom of a coding agent's screen) stay in view
// above the keyboard; the rows it covers come back as they were when it goes down.

import { state, dom, activeSession } from './state.js';
import { sessionRowHeight } from './touch-scroll.js';

let restH = 0;
let restW = 0;
let shiftRaf = 0;

// How far up the terminal slides: by default its bottom meets the bottom of the room the keyboard leaves; when the cursor would be
// hidden above that (a shell's cursor on a fresh screen), only so far that the row over the cursor stays in view.
export function kbShift({ hostH, visibleH, rowH, cursorY, atBottom }) {
  const max = Math.max(0, Math.round(hostH - visibleH));
  if (!max) return 0;
  if (!atBottom || !(rowH > 0)) return max;
  const top = (cursorY - 1) * rowH;
  return top < max ? Math.max(0, Math.round(top)) : max;
}

// The row of terminal keys over the dock (its button pins it) takes room from the terminal like the keyboard does: the same freeze
// keeps the PTY's size while it shows, instead of a resize each time it is pinned or unpinned.
function keysRowShown() {
  return Boolean(dom.appEl) && dom.appEl.dataset.mobileKeys === '1';
}

export function isKbFrozen() {
  return Boolean(dom.appEl) && dom.appEl.dataset.kbFreeze === '1';
}

// The terminal's size with the keyboard down, taken after each fit made without it: the size kept while it is up.
export function noteRestSize() {
  const host = dom.terminalHostEl;
  if (!host || state.mobileKbOpen || keysRowShown() || isKbFrozen() || window.innerWidth > 860) return;
  restH = host.clientHeight;
  restW = window.innerWidth;
}

// Called whenever the keyboard's state may have changed (syncMobileKeys). A turned phone (another width) is not frozen: its
// columns change anyway, and its own fit gives the new size.
export function syncKbOverlay() {
  const host = dom.terminalHostEl;
  if (!host || !dom.appEl) return;
  const on = window.innerWidth <= 860 && (state.mobileKbOpen || keysRowShown()) && restH > 0 && restW === window.innerWidth;
  if (on) {
    if (!isKbFrozen()) {
      host.style.height = `${restH}px`;
      dom.appEl.dataset.kbFreeze = '1';
    }
    scheduleKbShift();
  } else if (isKbFrozen()) {
    dom.appEl.dataset.kbFreeze = '0';
    host.style.height = '';
    host.style.transform = '';
  }
}

// Once a frame at most: on each render of the active terminal (the cursor moves), a scroll, a tab switch.
export function scheduleKbShift() {
  if (shiftRaf || !isKbFrozen()) return;
  shiftRaf = requestAnimationFrame(() => {
    shiftRaf = 0;
    applyKbShift();
  });
}

function applyKbShift() {
  const host = dom.terminalHostEl;
  const wrap = dom.termWrapEl;
  if (!isKbFrozen() || !host || !wrap) return;
  const cs = getComputedStyle(wrap);
  const visibleH = wrap.clientHeight - (parseFloat(cs.paddingTop) || 0) - (parseFloat(cs.paddingBottom) || 0);
  const sess = activeSession();
  const buf = sess && sess.term && sess.term.buffer && sess.term.buffer.active;
  const shift = kbShift({
    hostH: host.offsetHeight,
    visibleH,
    rowH: sess ? sessionRowHeight(sess) : 0,
    cursorY: buf ? buf.cursorY : 0,
    atBottom: !buf || buf.viewportY >= buf.baseY,
  });
  host.style.transform = shift ? `translateY(${-shift}px)` : '';
}
