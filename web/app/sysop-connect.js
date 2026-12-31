// Sysop › Connect: the sysop's brain gets a login of its own (connect.py), in two steps the user takes in one dialog: open the
// provider's link and authorize, then paste the code it shows. The box runs the agent's connect command (its BRAIN_CONNECT: Claude
// Code's setup-token) and keeps the token; the page never sees it.
//
// The dialog follows the session the snapshot carries (sysop.login.session, bot-view.js): starting (the link is on
// its way), waiting (the link is there: open it, paste the code), checking (the code went), done, failed (why, and a new link). It
// opens on the session it started; one already running (another page started it) is taken over. Closing it while a session runs
// cancels that session: nothing is left waiting in the box.
//
// openSysopConnect({ retry }) opens it; `retry` is a failed goal to offer once it is connected ("Try … again").
// syncSysopConnect(login) is called with each snapshot (sysop-chat.js renderSysop).

import { botLogin, panelNow } from './bot-ask.js';
import { state, actions } from './state.js';
import { t, errorText } from './i18n.js';
import { openDialog, closeDialog, isDialogOpen } from './dialog-focus.js';
import { el } from './dom.js';
import { makeEscClose } from './ui-chrome.js';
import { makeWindow, setWindow, winButton, winLead, winStep, winVeil } from './window.js';

const ACTIVE = new Set(['starting', 'waiting', 'checking']);
// a code of the provider's form (letters, digits, - and _, then # and its state): pasted whole, it is sent at once
const WHOLE_CODE = /^[A-Za-z0-9_-]{16,}#[A-Za-z0-9_-]{8,}$/;

let root = null;      // the backdrop, made on first open
let ui = null;        // its parts
let sid = '';         // the session this dialog follows
let view = '';        // what it shows now: steps | done | failed
let retry = null;     // { prompt, session } of a failed goal to offer again
let busy = false;     // a request is out
let localError = '';  // an error of the request itself (the Studio did not answer), not of the session
let lastSession = null;

async function post(body) {
  try { return { ok: true, status: 200, body: { login: await botLogin(body.action, body.code) } }; } catch (err) {
    return { ok: false, status: err.status || 0, body: { ...(err.data || {}), login: panelNow().login } };
  }
}

function build() {
  const close = makeEscClose(() => closeSysopConnect());
  close.dataset.act = 'close';

  // step 1: the link
  const open = el('a', { class: 'sbtn-primary win-link', target: '_blank', rel: 'noopener noreferrer', 'data-act': 'open' });
  open.addEventListener('click', (e) => {
    if (open.getAttribute('aria-disabled') === 'true') { e.preventDefault(); return; }
    // the user comes back to paste: the code field is where they land
    setTimeout(() => { if (!ui.code.disabled) ui.code.focus({ preventScroll: true }); }, 0);
  });

  // step 2: the code
  const code = el('input', {
    class: 's-input wide win-code', id: 'sconn-code', type: 'text', autocomplete: 'off', autocapitalize: 'off', autocorrect: 'off',
    spellcheck: 'false', inputmode: 'text', enterkeyhint: 'go', placeholder: t('sysop.connect_code_placeholder'),
    'aria-describedby': 'sconn-status',
  });
  const submit = winButton('', { type: 'submit', form: 'sconn-form', 'data-act': 'submit' });
  const form = el('form', { id: 'sconn-form', novalidate: '' }, [code]);
  form.addEventListener('submit', (e) => { e.preventDefault(); sendCode(); });
  code.addEventListener('input', () => { localError = ''; paint(); });
  code.addEventListener('paste', (e) => {
    const text = (e.clipboardData && e.clipboardData.getData('text')) || '';
    const clean = text.replace(/\s+/g, '');
    if (!clean) return;
    e.preventDefault();
    code.value = clean;
    paint();
    if (WHOLE_CODE.test(clean)) sendCode();
  });
  const steps = el('ol', { class: 'win-card' }, [
    winStep('1', t('sysop.connect_step_open'), { control: open }),
    winStep('2', el('label', { for: 'sconn-code', text: t('sysop.connect_step_code') }), { field: form }),
  ]);
  const status = el('p', { class: 'win-error', id: 'sconn-status', role: 'status', 'aria-live': 'polite' });
  const note = el('p', { class: 'win-note', text: t('sysop.connect_note') });

  // the end: connected, or why not and the way on
  const primary = winButton('', { kind: 'primary', 'data-act': 'primary' });
  const secondary = winButton('', { kind: 'quiet', 'data-act': 'secondary' });
  const win = makeWindow({ icon: 'key', title: t('sysop.connect_title'), sub: t('sysop.connect_lead'), aside: close, body: [steps, status, note], actions: [secondary, primary, submit] });
  root = winVeil(win, 'sysop-connect', () => closeSysopConnect());
  ui = { win, open, code, submit, status, main: win.querySelector('.win-body'), words: win.querySelector('.win-words'), primary, secondary };
  closeDialog(root);
}

// the site a link opens (its host, without www.), for the button's words
function siteOf(url) {
  try { return new URL(url).hostname.replace(/^www\./, ''); } catch (_) { return url; }
}

function sessionOf(login) {
  const s = login && login.session;
  return s && typeof s === 'object' ? s : null;
}

const ERR = { code_rejected: 1, expired: 1, no_program: 1, not_supported: 1, failed: 1, cancelled: 1 };
function errWords(code) {
  return t(`sysop.connect_err_${ERR[code] ? code : 'failed'}`);
}

function paint() {
  if (!ui) return;
  const s = lastSession;
  const st = s ? s.state : (busy ? 'starting' : '');
  if (st === 'done') view = 'done';
  else if (st === 'failed' || (!s && localError)) view = 'failed';
  else view = 'steps';
  root.dataset.view = view;
  root.dataset.state = st || '';
  ui.main.hidden = view !== 'steps';
  ui.submit.hidden = view !== 'steps';
  // an end is told at once
  if (view === 'steps') ui.words.removeAttribute('role');
  else ui.words.setAttribute('role', 'alert');

  if (view === 'steps') {
    setWindow(ui.win, { icon: 'key', tone: '', title: t('sysop.connect_title'), sub: t('sysop.connect_lead') });
    ui.primary.hidden = true;
    ui.secondary.hidden = true;
    const url = s && s.url ? s.url : '';
    if (url) {
      ui.open.href = url;
      ui.open.removeAttribute('aria-disabled');
      ui.open.textContent = `${t('sysop.connect_open', { site: siteOf(url) })} ↗`;
    } else {
      ui.open.removeAttribute('href');
      ui.open.setAttribute('aria-disabled', 'true');
      ui.open.textContent = t('sysop.connect_preparing');
    }
    const checking = st === 'checking';
    ui.code.disabled = !url && !checking;
    ui.code.readOnly = checking;
    ui.submit.disabled = checking || busy || !url || !ui.code.value.trim();
    // the link leads until there is a code to send
    if (ui.code.value.trim()) winLead(ui.submit, ui.open); else winLead(ui.open, ui.submit);
    ui.submit.dataset.busy = checking || (busy && url) ? '1' : '0';
    ui.submit.textContent = checking || (busy && url) ? t('sysop.connect_checking') : t('sysop.connect_submit');
    // read aloud as it changes; on screen only an error (the buttons already say the rest)
    ui.status.textContent = localError ? localError : checking ? t('sysop.connect_checking') : !url ? t('sysop.connect_preparing') : '';
    ui.status.classList.toggle('sr-only', !localError);
    return;
  }
  if (view === 'done') {
    setWindow(ui.win, { icon: 'check', tone: 'ok', title: t('sysop.connect_done_title'), sub: t('sysop.connect_done_body') });
    ui.primary.hidden = false;
    if (retry && retry.prompt) {
      const short = retry.prompt.length > 28 ? `${retry.prompt.slice(0, 27).trimEnd()}…` : retry.prompt;
      ui.primary.textContent = t('sysop.connect_retry_last', { text: short });
      ui.secondary.textContent = t('sysop.connect_done');
      ui.secondary.hidden = false;
    } else {
      ui.primary.textContent = t('sysop.connect_done');
      ui.secondary.hidden = true;
    }
    return;
  }
  const code = s ? s.error : '';
  setWindow(ui.win, { icon: 'alert', tone: 'warn', title: t('sysop.connect_failed_title'), sub: s ? errWords(code) : (localError || t('sysop.connect_err_network')) });
  const fixable = code !== 'no_program' && code !== 'not_supported';
  ui.primary.textContent = t('sysop.connect_again');
  ui.primary.hidden = !fixable;
  ui.secondary.textContent = t('sysop.connect_close');
  ui.secondary.hidden = false;
}

function focusForView() {
  if (!ui) return;
  if (view === 'steps') {
    const target = lastSession && lastSession.url ? ui.open : ui.code;
    (target.getAttribute('aria-disabled') === 'true' || target.disabled ? ui.win.querySelector('[data-act="close"]') : target).focus({ preventScroll: true });
  } else {
    (ui.primary.hidden ? ui.secondary : ui.primary).focus({ preventScroll: true });
  }
}

async function start() {
  busy = true;
  localError = '';
  lastSession = null;
  sid = '';
  if (ui) ui.code.value = '';
  paint();
  let r;
  try { r = await post({ action: 'start' }); } catch (_) { r = null; }
  busy = false;
  if (!r || (!r.ok && !(r.body && r.body.login))) {
    localError = r ? errorText(r.body, t('sysop.connect_err_network')) : t('sysop.connect_err_network');
    paint();
    focusForView();
    return;
  }
  const s = sessionOf(r.body.login);
  if (s) { sid = s.id; lastSession = s; }
  else if (!r.ok) localError = errorText(r.body, t('sysop.connect_err_network'));
  paint();
  focusForView();
}

async function sendCode() {
  if (!ui || busy) return;
  const code = ui.code.value.replace(/\s+/g, '');
  if (!code || !lastSession || lastSession.state !== 'waiting') return;
  busy = true;
  localError = '';
  paint();
  let r;
  try { r = await post({ action: 'code', code }); } catch (_) { r = null; }
  busy = false;
  if (!r) localError = t('sysop.connect_err_network');
  else if (!r.ok) localError = errorText(r.body, t('sysop.connect_err_network'));
  const s = r && sessionOf(r.body.login);
  if (s && s.id === sid) lastSession = s;
  paint();
}

// a snapshot: the session this dialog follows (or the one running, taken over), and an end that moves the focus to its buttons
export function syncSysopConnect(login) {
  if (!root || !isDialogOpen(root)) return;
  const s = sessionOf(login);
  if (!s) return;
  if (!sid && ACTIVE.has(s.state)) sid = s.id;
  if (s.id !== sid) return;
  const was = view;
  const hadUrl = Boolean(lastSession && lastSession.url);
  lastSession = s;
  localError = '';
  paint();
  // a new end moves the focus to its buttons; the link, once it is there, takes the focus from the close button it waited on
  const a = document.activeElement;
  const idle = !a || a === document.body || a === root || (a.dataset && a.dataset.act === 'close');
  if (was !== view || (!hadUrl && s.url && idle)) focusForView();
}

export function openSysopConnect(opts = {}) {
  if (!root) {
    build();
    ui.primary.addEventListener('click', onPrimary);
    ui.secondary.addEventListener('click', () => closeSysopConnect());
  }
  retry = opts.retry && opts.retry.prompt ? { prompt: String(opts.retry.prompt), session: opts.retry.session || '' } : null;
  if (isDialogOpen(root)) { focusForView(); return; }
  root.classList.add('open');
  openDialog(root, { initial: () => root.querySelector('[data-act="close"]') });
  // a session already running (started from another page) is taken over; else a new one
  const cur = sessionOf(state.lastRawSysop && state.lastRawSysop.login);
  if (cur && ACTIVE.has(cur.state)) {
    sid = cur.id;
    lastSession = cur;
    localError = '';
    paint();
    focusForView();
  } else {
    start();
  }
}

async function onPrimary() {
  if (view === 'done') {
    const again = retry;
    closeSysopConnect();
    if (again && typeof actions.sendGoal === 'function') actions.sendGoal(again.prompt, { session: again.session });
    return;
  }
  start();
}

export function closeSysopConnect() {
  if (!root || !isDialogOpen(root)) return;
  const running = lastSession && ACTIVE.has(lastSession.state);
  root.classList.remove('open');
  closeDialog(root, { hideAfter: 200 });
  if (running) post({ action: 'cancel' }).catch(() => {});
  sid = '';
  lastSession = null;
  localError = '';
  busy = false;
  if (ui) ui.code.value = '';
  // Settings › Sysop says the new login at once
  if (typeof actions.loginChanged === 'function') actions.loginChanged();
}

export function isSysopConnectOpen() {
  return Boolean(root && isDialogOpen(root));
}
