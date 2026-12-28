// The last-prompt bar (docs/last-prompt.md): the second row of an agent's header, with the last prompt the user sent it, when, and its
// buttons: show it in the terminal (only where the terminal keeps a history), copy it, and the earlier ones (Alt+H). A button that
// cannot work is not shown.
//
// Prompts come from the server (prompt-store.mjs): the newest of each tab in every snapshot (state.prompts), the list from
// GET /api/tabs/<t>/prompts. This page records what is typed in its own terminals (capturePromptInput, prompt-capture.js) and keeps,
// for each, a marker on the line of the cursor at Enter: the way back. A prompt sent elsewhere (another page, the phone, a button)
// has no marker: its words are looked for in the history. An agent in the alternate screen keeps no history in the terminal, so its
// bar has no way back (the button says why). A chat has its messages and the way to each itself (chat-link.mjs, tab-views.js reveal).
//
// The bar's row is always there, so every tab's terminal has one size and a tab switch resizes nothing: an agent tab fills it, with or
// without a prompt; a shell (or no tab) leaves it blank (data-blank, nothing in it to see, read or reach).

import { state, actions, activeSession } from './state.js';
import { tabAgentKind } from './icons.js';
import { showTermToast, scrollWithin } from './ui-chrome.js';
import { t as tr, locale } from './i18n.js';
import { viewUp } from './tab-views.js';
import { boxFetch } from './box-call.js';
import { focusTerminalIfDesktop, sendPromptRecord } from './terminal.js';
import {
  createCapture, feedInput, findPromptLine, isPrompt, promptRows, promptText, RESERVED,
} from './prompt-capture.js';

const MAX_MARKS = 20;
const FLASH_MS = 1600;
let els = null;
let shownFor = null;     // the agent address the bar shows, or null (blank)
let popMode = '';        // '', 'full' or 'history'
let history = [];        // the history popover's prompts, newest first
let kbIdx = -1;
let tick = null;

function $(id) { return document.getElementById(id); }

function getEls() {
  if (els) return els;
  const bar = $('ask-bar');
  if (!bar) return null;
  els = {
    bar, when: $('ask-when'), text: $('ask-text'), pop: $('ask-pop'),
    jump: $('ask-jump'), copy: $('ask-copy'), hist: $('ask-history'), histN: $('ask-hist-n'),
  };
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

export function agoText(at, now = Date.now()) {
  const s = Math.max(0, Math.round((now - at) / 1000));
  if (s < 45) return tr('terminal.prompt_now');
  const m = Math.round(s / 60);
  if (m < 60) return tr('terminal.prompt_min', { n: m });
  const h = Math.round(m / 60);
  if (h < 24) return tr('terminal.prompt_hour', { n: h });
  return tr('terminal.prompt_day', { n: Math.round(h / 24) });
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

// ---- the bar ------------------------------------------------------------------------------------------------------------------

function closePop() {
  const e = getEls();
  popMode = '';
  kbIdx = -1;
  if (!e) return;
  e.pop.hidden = true;
  e.pop.replaceChildren();
  e.bar.dataset.pop = '';
  e.hist.setAttribute('aria-expanded', 'false');
  e.text.setAttribute('aria-expanded', 'false');
}

function current() {
  return shownFor ? state.prompts[shownFor] || null : null;
}

// blank: the row keeps its height (never display:none, which would resize the terminal) with nothing in it to see, read or focus
function setBlank(e, blank) {
  const v = blank ? '1' : '0';
  if (e.bar.dataset.blank === v) return;
  e.bar.dataset.blank = v;
  e.bar.inert = blank;
  if (blank) e.bar.setAttribute('aria-hidden', 'true');
  else e.bar.removeAttribute('aria-hidden');
}

export function renderAskBar() {
  const e = getEls();
  if (!e) return;
  const addr = state.activeId;
  const kind = addr ? agentOf(addr) : '';
  const show = Boolean(kind);
  const wasShown = Boolean(shownFor);
  if (!show) {
    if (wasShown) { shownFor = null; closePop(); }
    setBlank(e, true);
    return;
  }
  if (shownFor !== addr) closePop();
  shownFor = addr;
  setBlank(e, false);
  const a = state.agentReg.byId.get(kind);
  e.bar.style.setProperty('--ask-ac', (a && a.color) || '');
  const p = current();
  e.bar.dataset.empty = p ? '0' : '1';
  e.text.replaceChildren();
  if (p) {
    p.text.split(/\s*\n\s*/).forEach((part, i) => {
      if (i) { const nl = document.createElement('span'); nl.className = 'ask-nl'; nl.textContent = '⏎'; e.text.append(nl); }
      e.text.append(part);
    });
  } else {
    e.text.textContent = tr('terminal.prompt_empty');
  }
  e.text.title = p ? tr('terminal.prompt_expand') : '';
  e.when.textContent = p ? `${clockText(p.at)} · ${agoText(p.at)}` : '';
  e.when.title = p && p.src && p.src !== 'terminal' ? tr(`terminal.prompt_src_${p.src}`) : '';
  const sess = activeSession();
  const tui = Boolean(sess && sess.address === addr && fullScreen(sess));
  // no way back on a full screen: no button for it (the history's foot says why)
  e.jump.hidden = !p || tui;
  e.histN.textContent = p && p.n > 1 ? String(p.n) : '';
  if (popMode === 'full' && p) fillFull();
}

function fillFull() {
  const e = getEls();
  const p = current();
  if (!p) { closePop(); return; }
  const pre = document.createElement('div');
  pre.className = 'ask-full';
  pre.textContent = p.text;
  e.pop.replaceChildren(pre);
}

function toggleFull() {
  const e = getEls();
  if (!e || !current()) return;
  if (popMode === 'full') { closePop(); return; }
  closePop();
  popMode = 'full';
  e.bar.dataset.pop = 'full';
  e.text.setAttribute('aria-expanded', 'true');
  fillFull();
  e.pop.hidden = false;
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
    tm.title = agoText(p.at);
    const tx = document.createElement('span');
    tx.className = 'ask-hist-text';
    tx.textContent = p.text;
    row.append(tm, tx);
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
  if (popMode === 'history') { closePop(); focusTerminalIfDesktop(); return; }
  closePop();
  const addr = shownFor;
  popMode = 'history';
  e.bar.dataset.pop = 'history';
  e.hist.setAttribute('aria-expanded', 'true');
  const last = current();
  history = last ? [last] : [];
  kbIdx = 0;
  drawHistory();
  e.pop.hidden = false;
  try {
    const r = await boxFetch(`/api/tabs/${encodeURIComponent(addr)}/prompts`);
    const body = r.ok ? await r.json() : null;
    if (popMode !== 'history' || shownFor !== addr) return;
    if (body && Array.isArray(body.prompts) && body.prompts.length) {
      history = body.prompts.slice().reverse();
      kbIdx = Math.min(Math.max(kbIdx, 0), history.length - 1);
      drawHistory();
    }
  } catch (_) {}
}

function onKey(ev) {
  if (!popMode) return;
  if (ev.key === 'Escape') { ev.preventDefault(); ev.stopPropagation(); closePop(); focusTerminalIfDesktop(); return; }
  if (popMode !== 'history') return;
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

async function copyPrompt() {
  const p = current();
  if (p) await copyText(p.text);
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
  e.text.addEventListener('click', toggleFull);
  e.jump.addEventListener('click', async () => { const p = current(); if (p && await jumpToPrompt(p)) focusTerminalIfDesktop(); });
  e.copy.addEventListener('click', copyPrompt);
  e.hist.addEventListener('click', toggleHistory);
  document.addEventListener('keydown', onKey, true);
  document.addEventListener('mousedown', (ev) => {
    if (popMode && !e.bar.contains(ev.target)) closePop();
  }, true);
  if (!tick) tick = setInterval(() => { if (shownFor) renderAskBar(); }, 30000);
  renderAskBar();
}
