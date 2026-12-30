// What a tap on the terminal does on a phone (box/docs/web-terminal.md, "A tap on the terminal"): on a link it opens it, on the agent's
// input box it brings the keyboard, on the rest of an agent's screen it does nothing.
//
// xterm.js focuses its text field on every mousedown, so the browser's mouse events of a tap brought the keyboard wherever it fell, on a
// link too. And it opens a link only when it is known by the time those events come, all at once as the finger lifts: a path the box is
// asked about answers later over a tunnel, and the tap was lost. So the focus of a tap is held back here (guardTapFocus) unless the tap
// is for typing, and a link that becomes known a moment after the tap is opened then.

import { state, dom } from './state.js';

const TAP_EVENTS_MS = 1000;     // the browser's mouse events of a tap come within this of its end
const LATE_LINK_MS = 3000;      // a link known later than this no longer answers the tap
const LATE_LINK_STEP_MS = 40;
const INPUT_BOX_ROWS = 12;      // how far above the cursor the top of the input box is looked for
const FOOT_ROWS = 4;
// the top of an input box: a rule across the screen (Claude Code), or a box's or a block's upper edge
const BOX_TOP_RE = /^\s*[╭┌╔┏▄▁─━═]{4,}/;

let tap = null;         // { sess, at } the last tap, until another touch
let holdFocus = false;
let holdTimer = 0;

// inputTopRow({ rows, cursorRow, textAt }) -> the first row of the screen where a tap is for typing: from the top of the box the cursor
// is in to the screen's foot, and the last rows always (an agent's input is there, wherever it left the cursor). `cursorRow` is a row of
// the screen as scrolled: past its foot when the user reads further up, where no row is for typing (Infinity).
export function inputTopRow({ rows, cursorRow, textAt }) {
  if (cursorRow >= rows) return Infinity;
  let top = Math.max(0, cursorRow - 1);
  for (let y = cursorRow - 1; y >= Math.max(0, cursorRow - INPUT_BOX_ROWS); y--) {
    if (BOX_TOP_RE.test(textAt(y))) { top = y; break; }
  }
  return Math.min(top, rows - FOOT_ROWS);
}

function isAgentTab(address) {
  const tab = state.terminals.find((x) => x.address === address);
  return Boolean(tab && ((tab.labels && tab.labels['swarmbox.agent']) || tab.agent));
}

const linkUnder = (sess) => sess.term._core?.linkifier?.currentLink || null;

function isForTyping(sess, clientY) {
  if (linkUnder(sess)) return false;
  if (!isAgentTab(sess.address)) return true;      // a shell is typed in anywhere
  const screen = sess.paneEl.querySelector('.xterm-screen');
  const r = screen && screen.getBoundingClientRect();
  const { term } = sess;
  if (!r || !r.height || !term.rows) return true;
  const buf = term.buffer.active;
  const row = Math.floor((clientY - r.top) / (r.height / term.rows));
  return row >= inputTopRow({
    rows: term.rows,
    cursorRow: buf.baseY + buf.cursorY - buf.viewportY,
    textAt: (y) => buf.getLine(buf.viewportY + y)?.translateToString(true) || '',
  });
}

/** Lets xterm's own focus (its mousedown) be held back during a tap that is not for typing. */
export function guardTapFocus(term) {
  const core = term._core;
  if (!core || typeof core.focus !== 'function') return;
  const focus = core.focus;
  core.focus = function guardedFocus(...args) {
    if (!holdFocus) focus.apply(this, args);
  };
}

function releaseFocus() {
  clearTimeout(holdTimer);
  holdTimer = 0;
  holdFocus = false;
}

export function noteTap(sess) {
  tap = sess ? { sess, at: Date.now() } : null;
}

export function cancelTap() {
  tap = null;
  releaseFocus();
}

function openLateLink(mine, event) {
  const { term } = mine.sess;
  const top = term.buffer.active.viewportY;
  const look = () => {
    if (tap !== mine || state.activeId !== mine.sess.address || term.buffer.active.viewportY !== top) return;
    const known = linkUnder(mine.sess);     // xterm keeps the link of the cell the tap was on
    if (known) {
      tap = null;
      known.link.activate(event, known.link.text);
    } else if (Date.now() - mine.at < LATE_LINK_MS) setTimeout(look, LATE_LINK_STEP_MS);
  };
  setTimeout(look, 0);
}

export function attachTerminalTap() {
  const wrap = dom.termWrapEl;
  if (!wrap || wrap.dataset.tap === '1') return;
  wrap.dataset.tap = '1';
  let known = null;
  wrap.addEventListener('mousedown', (e) => {
    if (!tap || Date.now() - tap.at > TAP_EVENTS_MS || !e.target.closest('.term-pane')) return;
    known = linkUnder(tap.sess);
    holdFocus = !isForTyping(tap.sess, e.clientY);
    clearTimeout(holdTimer);
    holdTimer = setTimeout(releaseFocus, TAP_EVENTS_MS);
  }, { capture: true });
  // seen on its way down, acted on after the handlers of xterm and of the page (they focus the terminal too, on a wide screen)
  wrap.addEventListener('mouseup', (e) => {
    if (!holdTimer) return;
    setTimeout(releaseFocus, 0);
    if (tap && !known) openLateLink(tap, e);
  }, { capture: true });
}
