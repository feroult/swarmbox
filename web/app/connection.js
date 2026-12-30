// The page's connection to the box: the one place that knows whether the box answers, and the one card that says so (#conn-card,
// box/docs/web-terminal.md "When the box does not answer"). Every other surface only reacts to it (the terminal dims); none has words of
// its own for a lost connection.
//
// The page cannot know why the box does not answer (a network, a tunnel, a proxy, a machine that sleeps or starts), and it depends on
// none of them: it looks only at whether an answer came. Three signals feed it: the events socket (up or down), a probe of that
// socket while it is open but silent (conn-probe.js), and an action or a read that waits for an answer (box-call.js), which the card names. From the moment the box stopped answering, whichever saw it first:
//
//   CONN_GRACE_MS   nothing shows: a blip is not news. Back in view (a phone unlocked, the app opened again) it is RETURN_GRACE_MS, counted
//                   from the return: a phone cuts the sockets of a page it hides, and that is no outage
//   then 'waiting'  "No answer from the box. Waiting for the connection…"
//   CONN_RETRY_MS   'retry': the same words, with Retry now
//   CONN_LOST_MS    'lost': "No connection to the box", what to check, Retry now and Reload page (a reload also goes through whatever
//                   stands before the box, a sign-in that ran out for one, without this page knowing of it)
//   it answers      'back' for CONN_BACK_MS, when the card had shown
//
// The page goes on trying by itself all along; the buttons only try at once. 'restart' is a box that goes down because the person
// asked (settings-box.js): the same card, with its own words and no button.
//
// One terminal can be down while the box answers: that is not the box's connection, so the notice is that terminal's own, over it.

import { t } from './i18n.js';
import { focusTopDialog } from './dialog-focus.js';
import { actions, dom, state } from './state.js';

export const CONN_GRACE_MS = 3000;
export const RETURN_GRACE_MS = 6000;
export const CONN_RETRY_MS = 10000;
export const CONN_LOST_MS = 120000;
export const CONN_BACK_MS = 2000;
export const BOOT_GRACE_MS = 4000;

const num = (v) => typeof v === 'number';

// since when the box has not answered: the first of the three signals, or null while it answers
function silentSince(s) {
  const since = [s.eventsUp ? null : s.eventsDownAt, s.probeAt, s.callAt].filter(num);
  return since.length ? sinceShown(s, Math.min(...since)) : null;
}

// The time the page was hidden does not count: nobody waited, and the page itself may have been stopped
const sinceShown = (s, at) => (num(s.shownAt) ? Math.max(at, s.shownAt) : at);

// How long a silence that began at `at` stays unsaid
function graceFor(s, at) {
  if (!s.everUp) return BOOT_GRACE_MS;   // before the first connection the boot screen speaks, for a while
  return num(s.shownAt) && at - s.shownAt < RETURN_GRACE_MS ? RETURN_GRACE_MS : CONN_GRACE_MS;
}

// connView(s, now): what shows, a pure function of what is up and since when (tests/fast/test_conn_state.py):
//   card      'none' | 'waiting' | 'retry' | 'lost' | 'back' | 'restart'
//   terminal  'live' | 'offline' (its socket is down: dimmed, and typing waits) | 'alone' (the same, with the box up: it says so itself)
// s: { eventsUp, everUp, ptyUp, hasActive, restarting, hidden, shownAt, eventsDownAt, eventsUpAt, ptyDownAt, backAt, probeAt, callAt,
// retryAt } (times in ms, null when not set; shownAt: when the page last came back into view)
export function connView(s, now) {
  // nobody looks: nothing is said, and so nothing old is there at the return
  if (s.hidden) return { card: s.restarting ? 'restart' : 'none', terminal: 'live' };
  const at = silentSince(s);
  let card = 'none';
  if (s.restarting) card = 'restart';
  else if (at !== null && now - at >= graceFor(s, at)) {
    // Retry now starts the steps over, with the card still up
    const waited = now - (num(s.retryAt) ? Math.max(at, s.retryAt) : at);
    card = waited >= CONN_LOST_MS ? 'lost' : waited >= CONN_RETRY_MS ? 'retry' : 'waiting';
  } else if (at === null && num(s.backAt) && now - s.backAt < CONN_BACK_MS) card = 'back';

  let terminal = 'live';
  const down = s.hasActive && !s.ptyUp && num(s.ptyDownAt) ? sinceShown(s, s.ptyDownAt) : null;
  if (down !== null && now - down >= graceFor(s, down)) {
    // the terminals come back just after the events do: only one still down a while later is down alone
    const alone = at === null && !s.restarting && now - Math.max(down, num(s.eventsUpAt) ? s.eventsUpAt : 0) >= CONN_GRACE_MS;
    terminal = alone ? 'alone' : 'offline';
  }
  return { card, terminal };
}

// When connView's answer can next change on its own, in ms, or null when it is steady
export function connNextChangeIn(s, now) {
  if (s.hidden) return null;
  const at = silentSince(s);
  const steps = [];
  if (at !== null) {
    const from = num(s.retryAt) ? Math.max(at, s.retryAt) : at;
    steps.push(at + graceFor(s, at), from + CONN_RETRY_MS, from + CONN_LOST_MS);
  } else if (num(s.backAt)) steps.push(s.backAt + CONN_BACK_MS);
  if (s.hasActive && !s.ptyUp && num(s.ptyDownAt)) {
    const down = sinceShown(s, s.ptyDownAt);
    steps.push(down + graceFor(s, down));
    if (at === null && num(s.eventsUpAt)) steps.push(s.eventsUpAt + CONN_GRACE_MS);
  }
  const waits = steps.map((step) => step - now).filter((ms) => ms > 0);
  return waits.length ? Math.max(50, Math.min(...waits)) : null;
}

const conn = {
  everUp: false, restarting: false, eventsDownAt: Date.now(), eventsUpAt: null, ptyDownAt: null, backAt: null, probeAt: null, callAt: null,
  retryAt: null, hidden: false, shownAt: null,
};
const shown = { card: 'none', terminal: 'live' };
let typingHeld = false;   // a key was pressed on the dimmed terminal since it went down
let onHold = '';          // the action that waits for the box, in words
let timer = null;

const snapshot = () => ({ ...conn, eventsUp: state.eventsConnected, ptyUp: state.ptyConnected, hasActive: Boolean(state.activeId) });

// Reads the sockets' state again and shows what it means: called at each change of one, and by its own timer for the steps
export function syncConnection() {
  const now = Date.now();
  const hidden = typeof document !== 'undefined' && document.visibilityState === 'hidden';
  if (conn.hidden && !hidden) conn.shownAt = now;
  conn.hidden = hidden;
  if (state.eventsConnected) {
    if (conn.eventsDownAt !== null) conn.eventsUpAt = now;
    conn.eventsDownAt = null;
    conn.everUp = true;
  } else if (conn.eventsDownAt === null) {
    // a probe that already waited: the box is silent since then, not since its socket was let go
    conn.eventsDownAt = conn.probeAt === null ? now : conn.probeAt;
  }
  if (state.activeId && !state.ptyConnected) {
    if (conn.ptyDownAt === null) conn.ptyDownAt = now;
  } else conn.ptyDownAt = null;
  const answers = state.eventsConnected && conn.probeAt === null && conn.callAt === null;
  if (answers) {
    conn.retryAt = null;
    if (!conn.restarting && ['waiting', 'retry', 'lost'].includes(shown.card)) conn.backAt = now;
  } else conn.backAt = null;

  const view = connView(snapshot(), now);
  if (view.terminal !== shown.terminal) {
    shown.terminal = view.terminal;
    if (view.terminal === 'live') typingHeld = false;
    if (dom.termWrapEl) dom.termWrapEl.classList.toggle('term-offline', view.terminal !== 'live');
    if (typeof actions.syncStageLoader === 'function') actions.syncStageLoader();
  }
  renderCard(view.card);
  renderSysopDot(state.eventsConnected);
  if (timer) { clearTimeout(timer); timer = null; }
  const wait = connNextChangeIn(snapshot(), now);
  if (wait !== null) {
    timer = setTimeout(() => { timer = null; syncConnection(); }, wait);
    if (timer && typeof timer.unref === 'function') timer.unref();
  }
}

// The active terminal is down while the box answers: its own notice speaks (terminal.js syncStageLoader)
export const terminalDownAlone = () => shown.terminal === 'alone';

// The box is not known to answer now: a socket is down, a probe or a call waits
export const boxInDoubt = () => silentSince(snapshot()) !== null;

// A probe of the open events socket started (at: when, in ms) or ended (null)
export function setConnProbe(at) {
  conn.probeAt = num(at) ? at : null;
  syncConnection();
}

// box-call.js waits for an answer since `at` (null: nothing waits); `what` names the action on hold, '' when only a read waits
export function setCallsWaiting(at, what = '') {
  const news = what !== onHold;
  onHold = what;
  conn.callAt = num(at) ? at : null;
  syncConnection();
  if (news) renderCard(shown.card, true);
}

// Retry now: the steps start over (app.js retryConnection connects again)
export function restartConnClock() {
  conn.retryAt = Date.now();
  syncConnection();
}

// The box goes down because the person asked for it (true), or that is over (false)
export function setBoxRestarting(on) {
  conn.restarting = Boolean(on);
  syncConnection();
}

// A key was pressed on the dimmed terminal: the card says that typing waits, so that no key is dropped without a word
export function noteTypingHeld() {
  if (typingHeld) return;
  typingHeld = true;
  renderCard(shown.card, true);
}

const WORDS = {
  waiting: 'chrome.conn_waiting', retry: 'chrome.conn_waiting', lost: 'chrome.conn_lost', back: 'chrome.conn_back', restart: 'chrome.conn_restart',
};

// The card is one polite live region whose words change only with its state, so a screen reader hears each state once
function renderCard(card, again = false) {
  const changed = card !== shown.card;
  if (!changed && !again) return;
  shown.card = card;
  const el = dom.connCardEl;
  if (!el) return;
  const text = WORDS[card] ? t(WORDS[card]) : '';
  if (dom.connTextEl && dom.connTextEl.textContent !== text) dom.connTextEl.textContent = text;
  const away = ['waiting', 'retry', 'lost', 'restart'].includes(card);
  const hint = [
    card === 'lost' ? t('chrome.conn_lost_hint') : '',
    onHold && away ? t('chrome.call_on_hold', { what: onHold }) : '',
    typingHeld && away ? t('chrome.conn_typing_held') : '',
  ].filter(Boolean).join(' ');
  if (dom.connHintEl) {
    if (dom.connHintEl.textContent !== hint) dom.connHintEl.textContent = hint;
    dom.connHintEl.hidden = !hint;
  }
  const hadFocus = typeof document !== 'undefined' && Boolean(el.contains?.(document.activeElement));
  el.dataset.state = card;
  if (dom.connRetryEl) dom.connRetryEl.hidden = card !== 'retry' && card !== 'lost';
  if (dom.connReloadEl) dom.connReloadEl.hidden = card !== 'lost';
  if (dom.connCancelEl) dom.connCancelEl.hidden = !(onHold && away);
  if (hadFocus && (!document.activeElement || document.activeElement === document.body || document.activeElement.hidden)) giveFocusBack();
}

// The focus was on a button of the card that is now gone: it returns to where it came from, or (that was drawn again meanwhile) to the
// open dialog, or to the terminal
let focusCameFrom = null;
function giveFocusBack() {
  const active = document.activeElement;
  if (active && active !== document.body && !active.hidden) return;   // the button hidden, the browser may already say the body
  const to = focusCameFrom;
  focusCameFrom = null;
  if (to && to.isConnected && typeof to.focus === 'function') to.focus({ preventScroll: true });
  else if (!focusTopDialog() && typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop();
}

// The card's elements: one build for the Studio and for its pages open in a tab of their own (page-box.js)
function buildCard() {
  if (dom.connCardEl || typeof document === 'undefined' || !document.body) return;
  const make = (tag, id, cls, ...kids) => {
    const n = document.createElement(tag);
    if (id) n.id = id;
    if (cls) n.className = cls;
    n.append(...kids);
    return n;
  };
  const button = (id, key) => {
    const b = make('button', id, 'conn-retry');
    b.type = 'button';
    b.hidden = true;
    b.setAttribute('data-i18n', key);   // follows a change of language
    b.textContent = t(key);
    return b;
  };
  const dot = make('span', '', 'conn-dot');
  dot.setAttribute('aria-hidden', 'true');
  dom.connTextEl = make('span', 'conn-text', '');
  dom.connHintEl = make('span', 'conn-hint', 'conn-hint');
  dom.connHintEl.hidden = true;
  const words = make('span', '', 'conn-words', dom.connTextEl, ' ', dom.connHintEl);
  words.setAttribute('role', 'status');
  dom.connRetryEl = button('conn-retry', 'chrome.conn_retry');
  dom.connReloadEl = button('conn-reload', 'chrome.conn_reload');
  dom.connCancelEl = button('conn-cancel', 'chrome.call_cancel');
  dom.connCardEl = make('div', 'conn-card', 'conn-card', dot, words,
    make('span', '', 'conn-acts', dom.connRetryEl, dom.connReloadEl, dom.connCancelEl));
  dom.connCardEl.dataset.state = 'none';
  const veil = make('div', '', 'conn-veil');
  veil.setAttribute('aria-hidden', 'true');
  document.body.append(dom.connCardEl, veil);
}

export function initConnectionCard({ retry, cancel = () => {}, reload = () => window.location.reload() }) {
  buildCard();
  if (typeof document !== 'undefined' && document.addEventListener) document.addEventListener('visibilitychange', () => syncConnection());
  const el = dom.connCardEl;
  if (!el) return;
  el.addEventListener('focusin', (e) => { if (!el.contains(e.relatedTarget)) focusCameFrom = e.relatedTarget; });
  if (dom.connRetryEl) dom.connRetryEl.addEventListener('click', retry);
  if (dom.connCancelEl) dom.connCancelEl.addEventListener('click', () => cancel());
  if (dom.connReloadEl) dom.connReloadEl.addEventListener('click', () => reload());
}

// The Sysop's header dot while the events socket is down: --warn, titled Offline (no snapshot reaches the page, so the dot's last
// state would claim a ready Sysop); back up, the dot gets its own title again until the next snapshot redraws it
function renderSysopDot(up) {
  const el = dom.sysopDotEl;
  if (!el || !el.dataset) return;
  const down = !up;
  if (down === (el.dataset.conn === 'down')) return;
  if (down) {
    el.dataset.conn = 'down';
    el.dataset.titleUp = el.title || '';
    el.title = t('chrome.sysop_offline');
  } else {
    delete el.dataset.conn;
    // a snapshot that came first already said the Sysop's state: keep its words
    if (el.title === t('chrome.sysop_offline')) el.title = el.dataset.titleUp || '';
    delete el.dataset.titleUp;
  }
  el.setAttribute('aria-label', el.title);
}
