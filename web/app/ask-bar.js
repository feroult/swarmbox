// The earlier prompts (box/docs/last-prompt.md): what the user sent to the active agent, the newest first, under the clock of the top bar
// (Alt+H), over a terminal and over a chat. One leads back to its place in the conversation, or is copied.
//
// Prompts come from the core (view `asked` of the group `screens`): the newest of each tab in every picture (state.prompts), the list
// when it is opened. This page records what is typed in its own terminals (capturePromptInput, prompt-capture.js) and keeps,
// for each, a marker on the line of the cursor at Enter: the way back. A prompt sent elsewhere (another page, the phone, a button)
// has no marker: its words are looked for in the history. An agent in the alternate screen keeps no history in the terminal, so its
// prompts have no way back (the list says why). A chat has its messages and the way to each itself (tab-views.js reveal).
//
// The clock is there for an agent's tab only. The list opens over the stage and takes no height, so a tab switch resizes no terminal.

import { agoText } from './ago.js';
import { state, actions, activeSession } from './state.js';
import { tabAgentKind } from './icons.js';
import { showTermToast, scrollWithin } from './ui-chrome.js';
import { t as tr, locale } from './i18n.js';
import { viewUp } from './tab-views.js';
import { askedAt } from './box-tabs.js';
import { focusTerminalIfDesktop, sendPromptRecord } from './terminal.js';
import {
  createCapture, feedInput, findPromptLine, isPrompt, promptRows, promptText, RESERVED,
} from './prompt-capture.js';

const MAX_MARKS = 20;
const FLASH_MS = 1600;
const COPY_SVG = '<svg viewBox="0 0 24 24" width="14" height="14" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h8"/></svg>';
let els = null;
let shownFor = null;     // the agent the clock is of, or null (a shell, no tab)
let popOpen = false;
let history = [];        // the prompts of the open list, newest first
let kbIdx = -1;

function $(id) { return document.getElementById(id); }

function getEls() {
  if (els) return els;
  const bar = $('ask-bar');
  if (!bar) return null;
  els = { bar, pop: $('ask-pop'), clock: $('btn-asked') };
  return els;
}

function tabOf(addr) {
  return (state.terminals || []).find((t) => t.address === addr) || null;
}

function agentOf(addr) {
  const t = tabOf(addr);
  return t ? tabAgentKind(t) : '';
}

function reservedOf(kind) {
  const a = kind && state.agentReg.byId.get(kind);
  return a && Array.isArray(a.reserved_prefixes) ? a.reserved_prefixes : RESERVED;
}

function clockText(at) {
  try { return new Date(at).toLocaleTimeString(locale(), { hour: '2-digit', minute: '2-digit' }); } catch (_) { return ''; }
}

// An agent on the alternate screen keeps its history inside the program: the terminal has none to go back to. (Mouse reporting does
// not matter here: Claude Code turns it on and still writes its conversation into the terminal's history.)
function fullScreen(sess) {
  try { return sess.term.buffer.active.type === 'alternate'; } catch (_) { return false; }
}

// ---- capture (called by terminal.js for every input it sends) ------------------------------------------------------------------

export function capturePromptInput(sess, data) {
  if (!sess || typeof data !== 'string') return;
  const kind = agentOf(sess.address);
  if (!kind) { sess.promptCap = null; return; }
  if (!sess.promptCap) sess.promptCap = createCapture();
  const sends = feedInput(sess.promptCap, data);
  for (const send of sends) {
    const text = promptText(send, sess.term).trim();
    if (!isPrompt(text, reservedOf(kind))) continue;
    keepMark(sess, text);
    try { sendPromptRecord(sess, text); } catch (_) {}
    // shown at once; the server's broadcast follows with the same prompt
    const prev = state.prompts[sess.address];
    state.prompts = { ...state.prompts, [sess.address]: { text, at: Date.now(), src: 'terminal', n: ((prev && prev.n) || 0) + 1 } };
    if (sess.address === state.activeId) renderAskBar();
  }
}

function keepMark(sess, text) {
  if (!sess.promptMarks) sess.promptMarks = [];
  let marker = null;
  try {
    const buf = sess.term.buffer.active;
    if (buf.type === 'normal') marker = sess.term.registerMarker(0);
  } catch (_) {}
  sess.promptMarks.push({ text, marker });
  while (sess.promptMarks.length > MAX_MARKS) {
    const old = sess.promptMarks.shift();
    try { if (old.marker) old.marker.dispose(); } catch (_) {}
  }
}

// ---- the way back ---------------------------------------------------------------------------------------------------------------

// The line of `text` in the session's history: next to its marker when this page saw it typed, else the newest one with its words.
export function locatePrompt(sess, text) {
  if (!sess || !sess.term) return -1;
  const marks = sess.promptMarks || [];
  for (let i = marks.length - 1; i >= 0; i--) {
    const m = marks[i];
    if (m.text !== text || !m.marker || m.marker.isDisposed || m.marker.line < 0) continue;
    const y = findPromptLine(sess.term, text, m.marker.line);
    if (y >= 0) return y;
  }
  return findPromptLine(sess.term, text);
}

// The colour of a highlight: the agent's colour over the terminal's background, so the text on it stays readable.
function mixHex(fg, bg, a) {
  const rgb = (h) => (/^#[0-9a-f]{6}$/i.test(h || '') ? [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16)) : null);
  const f = rgb(fg) || [124, 58, 237];
  const b = rgb(bg) || [17, 17, 27];
  return '#' + f.map((c, i) => Math.round(c * a + b[i] * (1 - a)).toString(16).padStart(2, '0')).join('');
}

// Light up every row of the prompt at line `y` (a long one wraps, a multi-line one goes on below) for a moment. One decoration a row:
// xterm.js paints a decoration's background on its marker's row only, whatever its height.
function flashLine(sess, y, text) {
  const term = sess.term;
  const lit = [];
  try {
    const buf = term.buffer.active;
    const a = state.agentReg.byId.get(agentOf(sess.address));
    const bg = (term.options.theme && term.options.theme.background) || '';
    const backgroundColor = mixHex(a && a.color, bg, 0.3);
    const rows = promptRows(term, text, y);
    for (let k = 0; k < rows; k++) {
      const marker = term.registerMarker(y + k - (buf.baseY + buf.cursorY));
      if (!marker) continue;
      lit.push(marker, term.registerDecoration({ marker, width: term.cols, backgroundColor, layer: 'bottom' }));
    }
  } catch (_) {}
  if (!lit.length) return;
  const el = sess.paneEl;
  if (el) el.dataset.promptFlash = '1';
  setTimeout(() => {
    for (const d of lit) { try { if (d) d.dispose(); } catch (_) {} }
    if (el) delete el.dataset.promptFlash;
  }, FLASH_MS);
}

// Lead to a prompt, in the terminal or in what stands in its place (tab-views.js); false, and a word on it, when there is no way back.
export async function jumpToPrompt(prompt) {
  const view = viewUp();
  if (view) return view.reveal(prompt);
  const { text } = prompt;
  const sess = activeSession();
  if (!sess || !text) return false;
  if (fullScreen(sess)) { showTermToast(tr('terminal.prompt_jump_tui')); return false; }
  const y = locatePrompt(sess, text);
  if (y < 0) { showTermToast(tr('terminal.prompt_jump_gone')); return false; }
  try { sess.term.scrollToLine(Math.max(0, y - 1)); } catch (_) {}
  flashLine(sess, y, text);
  return true;
}

// ---- the clock and its list ---------------------------------------------------------------------------------------------------

function closePop() {
  const e = getEls();
  popOpen = false;
  kbIdx = -1;
  if (!e) return;
  e.pop.hidden = true;
  e.pop.replaceChildren();
  e.clock.setAttribute('aria-expanded', 'false');
}

export function renderAskBar() {
  const e = getEls();
  if (!e) return;
  const addr = state.activeId;
  const kind = addr ? agentOf(addr) : '';
  const now = kind ? addr : null;
  if (shownFor !== now) closePop();
  shownFor = now;
  e.clock.hidden = !kind;
  const a = state.agentReg.byId.get(kind);
  e.bar.style.setProperty('--ask-ac', (a && a.color) || '');
}

function drawHistory() {
  const e = getEls();
  const list = document.createElement('div');
  list.className = 'ask-hist';
  list.setAttribute('role', 'listbox');
  list.setAttribute('aria-label', tr('terminal.prompt_history_title'));
  const head = document.createElement('div');
  head.className = 'ask-hist-head';
  const title = document.createElement('span');
  title.textContent = tr('terminal.prompt_history_title');
  const count = document.createElement('span');
  count.textContent = history.length ? String(history.length) : '';
  head.append(title, count);
  e.pop.replaceChildren(head, list, historyFoot());
  if (!history.length) {
    const none = document.createElement('div');
    none.className = 'ask-hist-none';
    none.textContent = tr('terminal.prompt_empty');
    list.append(none);
    return;
  }
  history.forEach((p, i) => {
    const row = document.createElement('div');
    row.className = 'ask-hist-row';
    row.setAttribute('role', 'option');
    row.setAttribute('aria-selected', i === kbIdx ? 'true' : 'false');
    if (i === kbIdx) row.classList.add('kb');
    const tm = document.createElement('span');
    tm.className = 'ask-hist-time';
    tm.textContent = clockText(p.at);
    tm.title = [agoText(p.at), p.src && p.src !== 'terminal' ? tr(`terminal.prompt_src_${p.src}`) : ''].filter(Boolean).join(' · ');
    const tx = document.createElement('span');
    tx.className = 'ask-hist-text';
    tx.textContent = p.text;
    const copy = document.createElement('button');
    copy.type = 'button';
    copy.className = 'ask-btn';
    copy.tabIndex = -1;
    copy.innerHTML = COPY_SVG;
    copy.title = tr('terminal.prompt_copy');
    copy.setAttribute('aria-label', copy.title);
    copy.addEventListener('click', (ev) => { ev.stopPropagation(); copyText(p.text); });
    row.append(tm, tx, copy);
    row.addEventListener('mousedown', (ev) => ev.preventDefault());
    row.addEventListener('click', () => pickHistory(i));
    list.append(row);
  });
  const kb = list.querySelector('.kb');
  if (kb) scrollWithin(e.pop, kb);
}

function activeTui() {
  const sess = activeSession();
  return Boolean(sess && sess.address === shownFor && fullScreen(sess));
}

// The keys of the list; on a full screen Enter copies (there is no way back), and the foot says why.
function historyFoot() {
  const tui = activeTui();
  const foot = document.createElement('div');
  foot.className = 'ask-hist-foot';
  const keys = [['↑↓', 'terminal.prompt_keys_move'], ['↵', tui ? 'terminal.prompt_keys_copy' : 'terminal.prompt_keys_show'],
    ['Esc', 'terminal.prompt_keys_close']];
  for (const [k, word] of keys) {
    const item = document.createElement('span');
    const kbd = document.createElement('kbd');
    kbd.textContent = k;
    item.append(kbd, tr(word));
    foot.append(item);
  }
  if (tui) {
    const why = document.createElement('span');
    why.className = 'ask-hist-why';
    why.textContent = tr('terminal.prompt_jump_tui');
    foot.append(why);
  }
  return foot;
}

function pickHistory(i) {
  const p = history[i];
  if (!p) return;
  const tui = activeTui();
  closePop();
  if (tui) copyText(p.text);
  else jumpToPrompt(p);
  focusTerminalIfDesktop();
}

export async function toggleHistory() {
  const e = getEls();
  if (!e || !shownFor) return;
  if (popOpen) { closePop(); focusTerminalIfDesktop(); return; }
  const addr = shownFor;
  popOpen = true;
  e.clock.setAttribute('aria-expanded', 'true');
  const last = state.prompts[addr];
  history = last ? [last] : [];
  kbIdx = 0;
  drawHistory();
  e.pop.hidden = false;
  try {
    const asked = await askedAt(addr);
    if (!popOpen || shownFor !== addr) return;
    if (asked.length) {
      history = asked.reverse();
      kbIdx = Math.min(Math.max(kbIdx, 0), history.length - 1);
      drawHistory();
    }
  } catch (_) {}
}

function onKey(ev) {
  if (!popOpen) return;
  if (ev.key === 'Escape') { ev.preventDefault(); ev.stopPropagation(); closePop(); focusTerminalIfDesktop(); return; }
  if (ev.key === 'ArrowDown' || ev.key === 'ArrowUp') {
    ev.preventDefault();
    ev.stopPropagation();
    kbIdx = Math.max(0, Math.min(history.length - 1, kbIdx + (ev.key === 'ArrowDown' ? 1 : -1)));
    drawHistory();
  } else if (ev.key === 'Enter') {
    ev.preventDefault();
    ev.stopPropagation();
    pickHistory(kbIdx);
  }
}

async function copyText(text) {
  try {
    await navigator.clipboard.writeText(text);
    showTermToast(tr('terminal.prompt_copied'), 'ok');
  } catch (_) {
    showTermToast(tr('terminal.prompt_copy_failed'), 'error');
  }
}

export function initAskBar() {
  const e = getEls();
  if (!e) return;
  actions.capturePromptInput = capturePromptInput;
  actions.renderAskBar = renderAskBar;
  actions.togglePromptHistory = toggleHistory;
  e.clock.addEventListener('click', toggleHistory);
  document.addEventListener('keydown', onKey, true);
  document.addEventListener('mousedown', (ev) => {
    if (popOpen && !e.bar.contains(ev.target) && !e.clock.contains(ev.target)) closePop();
  }, true);
  renderAskBar();
}
