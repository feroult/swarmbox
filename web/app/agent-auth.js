// Unified agent login sheet ("Connect your agents") and per-agent connect dialog.
// One login per agent serves both interactive agent tabs and Sysop (when the agent is brain-capable).

import { actGroup, readGroup } from './box-api.js';
import { state, actions } from './state.js';
import { t, errorText } from './i18n.js';
import { openDialog, closeDialog, isDialogOpen } from './dialog-focus.js';
import { pixelIconHtml } from './icons.js';
import { el } from './dom.js';
import { makeEscClose } from './ui-chrome.js';
import { makeWindow, setWindow, winButton, winCard, winGroup, winLead, winRow, winStep, winVeil } from './window.js';

const DISMISSED_KEY = 'swarmbox-herdr-auth-dismissed';
const ACTIVE_STATES = new Set(['starting', 'waiting', 'checking']);
const ERR_KEYS = { code_rejected: 1, expired: 1, no_program: 1, not_supported: 1, failed: 1, cancelled: 1 };
const PROVIDER_LABELS = {
  ANTHROPIC_API_KEY: 'Anthropic',
  OPENAI_API_KEY: 'OpenAI',
  GEMINI_API_KEY: 'Google Gemini',
  GOOGLE_API_KEY: 'Google',
  OPENROUTER_API_KEY: 'OpenRouter',
  CODEX_API_KEY: 'OpenAI',
  XAI_API_KEY: 'xAI',
  GROK_CODE_XAI_API_KEY: 'xAI',
  COPILOT_GITHUB_TOKEN: 'GitHub',
  GH_TOKEN: 'GitHub',
  GITHUB_TOKEN: 'GitHub',
};

let sheetRoot = null;
let sheetGrid = null;
let sheetFootHint = null;
let sheetSkipBtn = null;
let sheetDoneBtn = null;

let modalRoot = null;
let modalWin = null;

let activeAgentId = '';
let activeMethod = 'account'; // 'account' | 'key'
let activeKeyEnv = '';
let activeSession = null;
let activeBusy = false;
let activeLocalError = '';
let activeCodeValue = '';
let pollTimer = null;

function face(agentId) {
  const node = el('span', { class: 'aauth-face' });
  node.innerHTML = pixelIconHtml(agentId);
  return node;
}

function siteOf(url) {
  try { return new URL(url).hostname.replace(/^www\./, ''); } catch (_) { return url; }
}

function errWords(code) {
  // i18n-keys: code_rejected expired no_program not_supported failed cancelled
  return t(`auth.err_${ERR_KEYS[code] ? code : 'failed'}`);
}

export function agentAuthStatus(agentId) {
  const list = (state.agentAuth && Array.isArray(state.agentAuth.agents)) ? state.agentAuth.agents : [];
  return list.find((a) => a.id === agentId) || null;
}

// An agent the sheet shows: installed, or one of WITH that box start is still installing (or could not install; addons-status.mjs).
const shown = (a) => a.installed || a.install === 'queued' || a.install === 'installing' || a.install === 'failed';
const onItsWay = (a) => !a.installed && (a.install === 'queued' || a.install === 'installing');

export function updateAuthPill() {
  const pill = document.getElementById('btn-connect-agents');
  if (!pill) return;
  const data = state.agentAuth;
  if (!data || !Array.isArray(data.agents)) {
    pill.classList.add('hidden');
    return;
  }
  const installed = data.agents.filter(shown);
  if (!installed.length || data.any_connected) {
    pill.classList.add('hidden');
    return;
  }
  pill.classList.remove('hidden');
}

// { background: true }: a timer's read (the polls of the open dialogs; background.js); any failure keeps what shows
export async function fetchAgentAuth({ background = false } = {}) {
  try {
    const data = await readGroup('logins', { background });
    if (data && Array.isArray(data.agents)) {
      state.agentAuth = data;
      updateAuthPill();
      if (sheetRoot && isDialogOpen(sheetRoot)) renderSheet();
      if (modalRoot && isDialogOpen(modalRoot) && activeAgentId) syncModalFromData(data);
    }
    return state.agentAuth;
  } catch (_) {
    return state.agentAuth || null;
  }
}

/** { ok, body }: an action on the login of one agent; `body` is a refusal as errorText takes it. */
async function login(agent, action, args = {}) {
  try {
    const { result } = await actGroup('logins', action, agent, args);
    state.agentAuth = { agents: result.agents, any_connected: Boolean(result.any_connected) };
    updateAuthPill();
    return { ok: true, body: {} };
  } catch (err) {
    await fetchAgentAuth(); // what it got to
    return { ok: false, body: err.data || {} };
  }
}

export async function disconnectAgentAuth(agentId) {
  const r = await login(agentId, 'disconnect');
  if (sheetRoot && isDialogOpen(sheetRoot)) renderSheet();
  if (typeof actions.loginChanged === 'function') actions.loginChanged();
  return r.ok;
}

// ── Connect Agents Sheet ────────────────────────────────────────────

function buildSheet() {
  const dismiss = () => closeAgentAuthSheet({ dismiss: true });
  sheetGrid = winCard();
  sheetFootHint = el('span', { class: 'aauth-hint' });
  sheetSkipBtn = winButton(t('auth.btn_not_now'), { kind: 'quiet', onClick: dismiss });
  sheetDoneBtn = winButton(t('auth.btn_continue'), { kind: 'primary', onClick: dismiss });
  const win = makeWindow({
    icon: 'key', title: t('auth.sheet_title'), sub: t('auth.sheet_sub'), aside: makeEscClose(dismiss), body: [sheetGrid], hint: sheetFootHint, actions: [sheetSkipBtn, sheetDoneBtn],
  });
  sheetRoot = winVeil(win, 'agent-auth-sheet', dismiss);
  closeDialog(sheetRoot);
}

function statusLabelOf(a) {
  // i18n-keys: queued installing failed
  if (!a.installed && a.install) return t(`auth.install_${a.install}`);
  if (!a.connected) return t('auth.not_connected');
  if (a.via === 'env') return t('auth.connected_env');
  if (a.via === 'file') return t('auth.connected_file');
  return t('auth.connected_saved');
}

function renderSheet() {
  if (!sheetRoot) return;
  const data = state.agentAuth || { agents: [], any_connected: false };
  const installed = data.agents.filter(shown);
  const connected = installed.filter((a) => a.connected);
  const brainReady = connected.find((a) => a.shares_brain);

  if (brainReady) {
    sheetFootHint.textContent = t('auth.foot_sysop_ready', { agent: brainReady.label });
    sheetFootHint.dataset.ready = '1';
  } else {
    sheetFootHint.textContent = t('auth.foot_hint');
    sheetFootHint.dataset.ready = '0';
  }
  sheetSkipBtn.hidden = connected.length > 0;
  sheetDoneBtn.hidden = connected.length === 0;

  if (!installed.length) {
    sheetGrid.replaceChildren(el('p', { class: 'win-empty', text: t('auth.empty') }));
    return;
  }

  const rows = installed.map((a) => {
    const act = !a.installed || (a.connected && a.via === 'env') ? null
      : a.connected ? winButton(t('auth.btn_disconnect'), { kind: 'quiet', onClick: () => disconnectAgentAuth(a.id) })
        : winButton(t('auth.btn_connect'), { onClick: () => openAgentConnect(a.id) });
    const cls = a.connected ? 'is-connected' : !a.installed ? `is-${a.install === 'failed' ? 'failed' : 'pending'}` : '';
    const row = winRow({
      lead: face(a.id), title: a.label, control: act, cls,
      desc: el('span', { class: 'aauth-status' }, [el('span', { class: 'aauth-dot', 'aria-hidden': 'true' }), statusLabelOf(a)]),
    });
    row.dataset.agent = a.id;
    return row;
  });
  sheetGrid.replaceChildren(...rows);
  // while an agent is still being installed, read the list again: its card gets its Connect button when the install ends
  clearTimeout(pendingTimer);
  if (installed.some(onItsWay)) {
    pendingTimer = setTimeout(() => { if (sheetRoot && isDialogOpen(sheetRoot)) fetchAgentAuth({ background: true }); }, 3000);
  }
}
let pendingTimer = null;

export async function openAgentAuthSheet() {
  if (!sheetRoot) buildSheet();
  await fetchAgentAuth();
  renderSheet();
  if (!isDialogOpen(sheetRoot)) {
    sheetRoot.classList.add('open');
    openDialog(sheetRoot, { initial: () => sheetRoot.querySelector('.win-title') });
  }
}

export function closeAgentAuthSheet({ dismiss = false } = {}) {
  if (!sheetRoot || !isDialogOpen(sheetRoot)) return;
  if (dismiss) {
    try { localStorage.setItem(DISMISSED_KEY, '1'); } catch (_) {}
  }
  sheetRoot.classList.remove('open');
  closeDialog(sheetRoot, { hideAfter: 200 });
}

export async function maybeOpenAgentAuth({ afterTour = false } = {}) {
  const data = await fetchAgentAuth();
  if (!data || data.any_connected) return;
  const installed = data.agents.filter(shown);
  if (!installed.length) return;
  if (!afterTour) {
    try { if (localStorage.getItem(DISMISSED_KEY) === '1') return; } catch (_) {}
  }
  openAgentAuthSheet();
}

// ── Individual Agent Connect Dialog ─────────────────────────────────

function stopPoll() {
  if (pollTimer) { clearInterval(pollTimer); pollTimer = null; }
}

function startPoll() {
  stopPoll();
  pollTimer = setInterval(() => {
    if (!modalRoot || !isDialogOpen(modalRoot) || !activeAgentId) { stopPoll(); return; }
    fetchAgentAuth({ background: true });
  }, 500);
}

function buildModal() {
  modalWin = makeWindow({ icon: 'key', title: ' ', sub: ' ', aside: makeEscClose(() => closeAgentConnect()), hint: ' ' });
  modalRoot = winVeil(modalWin, 'agent-auth-modal', () => closeAgentConnect());
  closeDialog(modalRoot);
}

function syncModalFromData(data) {
  const ag = data.agents.find((a) => a.id === activeAgentId);
  if (!ag) return;
  const s = ag.session || null;
  if (s && (!activeSession || s.id === activeSession.id)) {
    const prev = activeSession || {};
    const changed = prev.state !== s.state || prev.url !== s.url || prev.user_code !== s.user_code || prev.error !== s.error;
    activeSession = s;
    if (!ACTIVE_STATES.has(s.state)) {
      stopPoll();
      if (s.state === 'done' && typeof actions.loginChanged === 'function') actions.loginChanged();
    } else if ((s.flow === 'oauth_code' || s.flow === 'oauth_file') && s.state === 'waiting' && s.url) {
      stopPoll();
    }
    const inInput = modalRoot && document.activeElement && modalRoot.contains(document.activeElement) && document.activeElement.tagName === 'INPUT';
    if (changed && !(inInput && s.state === 'waiting' && prev.url === s.url)) renderModal();
  }
}

function hasBrowserFlow(ag) {
  return Boolean(ag && ag.flows && (ag.flows.oauth_code || ag.flows.device_code));
}

async function startBrowserSession() {
  activeBusy = true;
  activeLocalError = '';
  activeSession = { state: 'starting' };
  renderModal();
  const r = await login(activeAgentId, 'start');
  activeBusy = false;
  const ag = agentAuthStatus(activeAgentId);
  activeSession = (ag && ag.session) || null;
  if (!r.ok && !activeSession) {
    activeLocalError = errorText(r.body, t('auth.err_network'));
  } else if (activeSession && ACTIVE_STATES.has(activeSession.state)) {
    startPoll();
  }
  renderModal();
}

async function sendOAuthCode(codeVal) {
  const clean = (codeVal || '').replace(/\s+/g, '');
  if (!clean || activeBusy) return;
  activeCodeValue = clean;
  activeBusy = true;
  activeLocalError = '';
  renderModal();
  const r = await login(activeAgentId, 'code', { code: clean });
  activeBusy = false;
  if (!r.ok) activeLocalError = errorText(r.body, t('auth.err_network'));
  const ag = agentAuthStatus(activeAgentId);
  if (ag && ag.session) activeSession = ag.session;
  if (r.ok) {
    // Optimistically hold 'checking' until the detached runner transitions from 'waiting' -> 'checking' -> 'done' (prevents button flicker).
    if (!activeSession || activeSession.state === 'waiting') {
      activeSession = { ...(activeSession || {}), state: 'checking' };
    }
    if (ACTIVE_STATES.has(activeSession.state)) startPoll();
  }
  renderModal();
}

async function saveApiKey(keyVal, envVar) {
  const clean = (keyVal || '').trim();
  if (!clean || activeBusy) return;
  const ag = agentAuthStatus(activeAgentId);
  activeBusy = true;
  activeLocalError = '';
  renderModal();
  const r = await login(activeAgentId, 'api_key', { key: clean, variable: envVar || (ag && ag.api_env) || '' });
  activeBusy = false;
  if (!r.ok) {
    activeLocalError = errorText(r.body, t('auth.err_failed'));
    renderModal();
    return;
  }
  activeSession = { state: 'done' };
  if (typeof actions.loginChanged === 'function') actions.loginChanged();
  renderModal();
}

async function saveCustomEndpoint(urlVal, modelVal, keyVal) {
  const cleanUrl = (urlVal || '').trim();
  const cleanModel = (modelVal || '').trim();
  const cleanKey = (keyVal || '').trim();
  if (!cleanUrl || !cleanModel || activeBusy) return;
  activeBusy = true;
  activeLocalError = '';
  renderModal();
  const r = await login(activeAgentId, 'endpoint', { url: cleanUrl, model: cleanModel, key: cleanKey });
  activeBusy = false;
  if (!r.ok) {
    activeLocalError = errorText(r.body, t('auth.err_failed'));
    renderModal();
    return;
  }
  activeSession = { state: 'done' };
  if (typeof actions.loginChanged === 'function') actions.loginChanged();
  renderModal();
}

function renderMethodSwitch(ag) {
  if (!hasBrowserFlow(ag) || !(ag.flows && ag.flows.api_key)) return null;
  const choice = (method, label, choose) => el('button', {
    type: 'button', 'aria-pressed': String(activeMethod === method), text: label,
    onClick: () => {
      if (activeMethod === method) return;
      choose();
    },
  });
  return el('div', { class: 's-seg win-seg' }, [
    choice('account', t('auth.method_account'), () => {
      activeMethod = 'account';
      activeLocalError = '';
      startBrowserSession();
    }),
    choice('key', t('auth.method_key'), () => {
      if (activeSession && ACTIVE_STATES.has(activeSession.state)) {
        stopPoll();
        login(activeAgentId, 'cancel');
      }
      activeMethod = 'key';
      activeSession = null;
      activeLocalError = '';
      renderModal();
    }),
  ]);
}

const FORM = 'aauth-form';
const errorNote = () => (activeLocalError ? el('p', { class: 'win-error', role: 'alert', text: activeLocalError }) : null);
const fieldOf = (attrs) => el('input', { class: 's-input wide win-code', autocomplete: 'off', spellcheck: 'false', ...attrs });
// a name over its field: a row of a card
const fieldRow = (title, field) => el('label', { class: 'win-row win-field' }, [el('span', { class: 'win-row-title', text: title }), field]);
// the main button of the window sends the form its card is
const submitButton = (label, attrs = {}) => winButton(label, { kind: 'primary', type: 'submit', form: FORM, disabled: true, ...attrs });

function renderModal() {
  if (!modalRoot) return;
  const ag = agentAuthStatus(activeAgentId);
  if (!ag) return;
  const s = activeSession;
  if (s && s.state === 'done') {
    setWindow(modalWin, {
      icon: 'check', tone: 'ok', title: t('auth.done_title', { agent: ag.label }), sub: ag.shares_brain ? t('auth.done_body_sysop') : t('auth.done_body'), body: [],
      actions: winButton(t('auth.btn_continue'), { kind: 'primary', onClick: () => closeAgentConnect() }),
    });
    return;
  }

  if (activeMethod === 'account' && s && s.state === 'failed') {
    const fixable = s.error !== 'no_program' && s.error !== 'not_supported';
    setWindow(modalWin, {
      icon: 'alert', tone: 'warn', title: t('auth.failed_title'), sub: errWords(s.error), body: renderMethodSwitch(ag) || [],
      actions: [
        winButton(t('auth.close'), { kind: 'quiet', onClick: () => closeAgentConnect() }),
        fixable ? winButton(t('auth.try_again'), { kind: 'primary', onClick: () => startBrowserSession() }) : null,
      ],
    });
    return;
  }

  const show = (sub, body, actions = []) => setWindow(modalWin, {
    icon: face(ag.id), tone: '', title: t('auth.connect_title', { agent: ag.label }), sub, body: [renderMethodSwitch(ag), body, errorNote()], actions,
  });

  if (activeMethod === 'key' || !hasBrowserFlow(ag)) {
    const envs = Array.isArray(ag.api_envs) && ag.api_envs.length ? ag.api_envs : (ag.api_env ? [ag.api_env] : []);
    const hasCustom = Boolean(ag.flows && ag.flows.custom_endpoint);
    const options = hasCustom ? [...envs, '__custom__'] : envs;
    if (!activeKeyEnv || !options.includes(activeKeyEnv)) {
      activeKeyEnv = ag.saved_via === 'custom' && hasCustom ? '__custom__'
        : (ag.saved_env && envs.includes(ag.saved_env)) ? ag.saved_env : (options[0] || '');
    }
    const providers = options.length > 1 ? winGroup(t('auth.provider_label'), el('div', { class: 's-subtabs', role: 'group', 'aria-label': t('auth.provider_label') }, options.map((ev) => el('button', {
      type: 'button',
      class: activeKeyEnv === ev ? 'active' : null,
      'aria-pressed': String(activeKeyEnv === ev),
      text: ev === '__custom__' ? t('auth.provider_custom') : (PROVIDER_LABELS[ev] || ev),
      onClick: () => { if (activeKeyEnv !== ev) { activeKeyEnv = ev; activeLocalError = ''; renderModal(); } },
    })))) : null;
    const submit = submitButton(activeBusy ? t('auth.checking') : t('auth.btn_save'));
    if (activeKeyEnv === '__custom__') {
      const urlInp = fieldOf({ type: 'url', placeholder: t('auth.custom_url_placeholder') });
      const modelInp = fieldOf({ type: 'text', placeholder: t('auth.custom_model_placeholder') });
      const keyInp = fieldOf({ type: 'password', placeholder: t('auth.custom_key_placeholder') });
      const syncBtn = () => { submit.disabled = activeBusy || !urlInp.value.trim() || !modelInp.value.trim(); };
      urlInp.addEventListener('input', syncBtn);
      modelInp.addEventListener('input', syncBtn);
      const form = el('form', {
        id: FORM, class: 'win-card', onSubmit: (e) => { e.preventDefault(); saveCustomEndpoint(urlInp.value, modelInp.value, keyInp.value); },
      }, [fieldRow(t('auth.custom_url'), urlInp), fieldRow(t('auth.custom_model'), modelInp), fieldRow(t('auth.method_key'), keyInp)]);
      show(t('auth.custom_lead'), [providers, form], submit);
      setTimeout(() => urlInp.focus({ preventScroll: true }), 0);
      return;
    }
    const inp = fieldOf({ type: 'password', placeholder: t('auth.key_placeholder') });
    inp.addEventListener('input', () => { submit.disabled = activeBusy || !inp.value.trim(); });
    const form = el('form', { id: FORM, class: 'win-card', onSubmit: (e) => { e.preventDefault(); saveApiKey(inp.value, activeKeyEnv); } }, [
      fieldRow(t('auth.method_key'), inp),
    ]);
    show(t('auth.key_lead', { env: activeKeyEnv || 'API' }), [providers, form], submit);
    setTimeout(() => inp.focus({ preventScroll: true }), 0);
    return;
  }

  const url = s && s.url ? s.url : '';
  const linkTo = (label, onClick) => el('a', {
    class: 'sbtn-primary win-link', target: '_blank', rel: 'noopener noreferrer', href: url || null, 'aria-disabled': url ? null : 'true',
    text: url ? `${label} ↗` : t('auth.preparing'),
    onClick: (e) => {
      if (!url) { e.preventDefault(); return; }
      onClick();
    },
  });

  // Device code flow (e.g. Codex)
  if (ag.flows && ag.flows.device_code && (!ag.flows.oauth_code)) {
    const ucode = s && s.user_code ? s.user_code : '';
    const copyBtn = linkTo(t('auth.copy_and_open', { site: siteOf(url) }), () => {
      if (ucode && navigator.clipboard) navigator.clipboard.writeText(ucode).catch(() => {});
      copyBtn.textContent = `${t('auth.copied')} · ${siteOf(url)} ↗`;
    });
    show(t('auth.device_lead', { site: url ? siteOf(url) : ag.label }), el('ol', { class: 'win-card' }, [
      winStep('1', t('auth.device_code_label'), { field: ucode ? el('span', { class: 'aauth-device-code', text: ucode }) : null, control: copyBtn }),
      winStep('2', t('auth.step_confirm'), { desc: t('auth.device_waiting') }),
    ]));
    return;
  }

  // OAuth link + paste code flow (e.g. Claude Code)
  const checking = (s && s.state === 'checking') || (activeBusy && Boolean(url));
  const codeInp = fieldOf({
    type: 'text', autocapitalize: 'off', autocorrect: 'off', placeholder: t('auth.code_placeholder'), 'aria-label': t('auth.step_code'),
    value: activeCodeValue || '',
    disabled: !url && !checking,
    readOnly: checking,
  });
  const submit = submitButton(checking ? t('auth.checking') : t('auth.btn_connect'), { 'data-busy': checking ? '1' : '0' });
  const openBtn = linkTo(t('auth.open_site', { site: siteOf(url) }), () => {
    setTimeout(() => { if (!codeInp.disabled) codeInp.focus({ preventScroll: true }); }, 0);
  });
  // the link leads until there is a code to send
  const sync = () => {
    const code = codeInp.value.trim();
    submit.disabled = checking || !url || !code;
    if (code) winLead(submit, openBtn); else winLead(openBtn, submit);
  };
  sync();
  codeInp.addEventListener('input', () => {
    activeCodeValue = codeInp.value;
    sync();
  });
  codeInp.addEventListener('paste', (e) => {
    const text = (e.clipboardData && e.clipboardData.getData('text')) || '';
    const clean = text.replace(/\s+/g, '');
    if (!clean) return;
    e.preventDefault();
    codeInp.value = clean;
    activeCodeValue = clean;
    sync();
  });
  const form = el('form', { id: FORM, onSubmit: (e) => { e.preventDefault(); sendOAuthCode(codeInp.value); } }, [codeInp]);
  show(t('auth.oauth_lead'), el('ol', { class: 'win-card' }, [
    winStep('1', t('auth.step_open'), { control: openBtn }),
    winStep('2', t('auth.step_code'), { field: form }),
  ]), submit);
}

export async function openAgentConnect(agentId) {
  if (!modalRoot) buildModal();
  if (!state.agentAuth) await fetchAgentAuth();
  const ag = agentAuthStatus(agentId);
  if (!ag) return;
  activeAgentId = agentId;
  activeLocalError = '';
  activeCodeValue = '';
  activeKeyEnv = '';
  activeBusy = false;
  activeMethod = hasBrowserFlow(ag) ? 'account' : 'key';
  activeSession = ag.session && ACTIVE_STATES.has(ag.session.state) ? ag.session : null;

  modalRoot.classList.add('open');
  openDialog(modalRoot, { initial: () => modalRoot.querySelector('.win-title') });
  if (activeMethod === 'account') {
    if (activeSession) {
      if (!((activeSession.flow === 'oauth_code' || activeSession.flow === 'oauth_file') && activeSession.state === 'waiting' && activeSession.url)) startPoll();
      renderModal();
    } else {
      startBrowserSession();
    }
  } else {
    renderModal();
  }
}

export function closeAgentConnect() {
  if (!modalRoot || !isDialogOpen(modalRoot)) return;
  stopPoll();
  const running = activeSession && ACTIVE_STATES.has(activeSession.state);
  const aid = activeAgentId;
  modalRoot.classList.remove('open');
  closeDialog(modalRoot, { hideAfter: 200 });
  if (running && aid) login(aid, 'cancel');
  activeAgentId = '';
  activeSession = null;
  activeLocalError = '';
  activeCodeValue = '';
  activeBusy = false;
  fetchAgentAuth();
  if (typeof actions.loginChanged === 'function') actions.loginChanged();
}

export function isAgentAuthOpen() {
  return Boolean((sheetRoot && isDialogOpen(sheetRoot)) || (modalRoot && isDialogOpen(modalRoot)));
}
