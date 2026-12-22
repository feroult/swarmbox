// Unified agent login sheet ("Connect your agents") and per-agent connect dialog.
// One login per agent serves both interactive agent tabs and Sysop (when the agent is brain-capable).

import { boxFetch } from './box-call.js';
import { state, actions } from './state.js';
import { t, errorText } from './i18n.js';
import { openDialog, closeDialog, isDialogOpen } from './dialog-focus.js';
import { pixelIconHtml } from './icons.js';
import { backgroundFetch } from './background.js';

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
let modalIco = null;
let modalTitle = null;
let modalBody = null;

let activeAgentId = '';
let activeMethod = 'account'; // 'account' | 'key'
let activeKeyEnv = '';
let activeSession = null;
let activeBusy = false;
let activeLocalError = '';
let activeCodeValue = '';
let pollTimer = null;

function h(tag, attrs = {}, kids = []) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v == null || v === false) continue;
    if (k === 'text') e.textContent = v;
    else if (k === 'class') e.className = v;
    else if (k === 'html') e.innerHTML = v;
    else if (k.startsWith('on')) e.addEventListener(k.slice(2).toLowerCase(), v);
    else e.setAttribute(k, v === true ? '' : String(v));
  }
  for (const c of [].concat(kids)) if (c) e.appendChild(typeof c === 'string' ? document.createTextNode(c) : c);
  return e;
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
    const opts = { cache: 'no-store' };
    const r = await (background ? backgroundFetch('/api/agents/auth', opts) : boxFetch('/api/agents/auth', opts));
    if (!r.ok) return state.agentAuth || null;
    const data = await r.json();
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

async function postAuth(body) {
  const r = await boxFetch('/api/agents/auth', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  let j = null;
  try { j = await r.json(); } catch (_) { j = null; }
  if (j && Array.isArray(j.agents)) {
    state.agentAuth = { agents: j.agents, any_connected: Boolean(j.any_connected) };
    updateAuthPill();
  }
  return { ok: r.ok, status: r.status, body: j || {} };
}

export async function disconnectAgentAuth(agentId) {
  const r = await postAuth({ agent: agentId, action: 'disconnect' });
  if (sheetRoot && isDialogOpen(sheetRoot)) renderSheet();
  if (typeof actions.loginChanged === 'function') actions.loginChanged();
  return r.ok;
}

// ── Connect Agents Sheet ────────────────────────────────────────────

function makeEscClose(onClick) {
  return h('button', { type: 'button', class: 'esc-close', 'aria-label': t('auth.close'), title: `${t('auth.close')} (Esc)`, onClick }, [
    h('span', { class: 'esc-close-key', text: 'Esc' }),
    h('span', { class: 'esc-close-x', 'aria-hidden': 'true', text: '×' }),
  ]);
}

function buildSheet() {
  const title = h('h2', { class: 'aauth-title', id: 'aauth-sheet-title', text: t('auth.sheet_title') });
  const close = makeEscClose(() => closeAgentAuthSheet({ dismiss: true }));
  const head = h('div', { class: 'aauth-head' }, [title, close]);

  sheetGrid = h('div', { class: 'aauth-grid' });
  const body = h('div', { class: 'aauth-scroll' }, [sheetGrid]);

  sheetFootHint = h('span', { class: 'aauth-foot-hint' });
  sheetSkipBtn = h('button', { type: 'button', class: 'sbtn-ghost', text: t('auth.btn_not_now'), onClick: () => closeAgentAuthSheet({ dismiss: true }) });
  sheetDoneBtn = h('button', { type: 'button', class: 'sbtn-primary', text: t('auth.btn_continue'), onClick: () => closeAgentAuthSheet({ dismiss: true }) });
  const foot = h('div', { class: 'aauth-foot' }, [sheetFootHint, h('div', { class: 'aauth-foot-actions' }, [sheetSkipBtn, sheetDoneBtn])]);

  const card = h('div', { class: 'aauth-sheet' }, [head, body, foot]);
  sheetRoot = h('div', { class: 'aauth-backdrop', id: 'agent-auth-sheet', role: 'dialog', 'aria-modal': 'true', 'aria-labelledby': 'aauth-sheet-title' }, [card]);
  sheetRoot.addEventListener('mousedown', (e) => { if (e.target === sheetRoot) closeAgentAuthSheet({ dismiss: true }); });
  sheetRoot.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); closeAgentAuthSheet({ dismiss: true }); }
  });
  document.body.appendChild(sheetRoot);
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
    sheetGrid.replaceChildren(h('p', { class: 'aauth-empty', text: t('auth.empty') }));
    return;
  }

  const cards = installed.map((a) => {
    const ico = h('div', { class: 'aauth-ico', html: pixelIconHtml(a.id) });
    const top = h('div', { class: 'aauth-card-top' }, [
      ico,
      h('div', { class: 'aauth-card-id' }, [h('div', { class: 'aauth-card-name', text: a.label })]),
    ]);
    const st = h('span', { class: 'aauth-status' }, [
      h('span', { class: 'aauth-dot', 'aria-hidden': 'true' }),
      h('span', { text: statusLabelOf(a) }),
    ]);
    const act = !a.installed
      ? null
      : a.connected && a.via !== 'env'
      ? h('button', { type: 'button', class: 'sbtn-ghost aauth-btn-sm', text: t('auth.btn_disconnect'), onClick: () => disconnectAgentAuth(a.id) })
      : a.connected
        ? h('span', { class: 'aauth-ok-tag', text: t('auth.connected') })
        : h('button', { type: 'button', class: 'sbtn-primary aauth-btn-sm', text: t('auth.btn_connect'), onClick: () => openAgentConnect(a.id) });
    const foot = h('div', { class: 'aauth-card-foot' }, [st, act]);
    const cls = a.connected ? ' is-connected' : !a.installed ? ` is-${a.install === 'failed' ? 'failed' : 'pending'}` : '';
    return h('div', { class: `aauth-card${cls}`, 'data-agent': a.id }, [top, foot]);
  });
  sheetGrid.replaceChildren(...cards);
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
    openDialog(sheetRoot, { initial: () => sheetRoot.querySelector('.aauth-title') });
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
  modalIco = h('div', { class: 'aauth-ico aauth-ico-sm' });
  modalTitle = h('h2', { class: 'sconn-title', id: 'aauth-modal-title' });
  const close = makeEscClose(() => closeAgentConnect());
  const head = h('div', { class: 'sconn-head' }, [h('div', { class: 'aauth-modal-title-wrap' }, [modalIco, modalTitle]), close]);
  modalBody = h('div', { class: 'sconn-main' });
  const card = h('div', { class: 'sconn-card aauth-modal-card' }, [head, modalBody]);
  modalRoot = h('div', { class: 'sconn-backdrop aauth-modal-backdrop', id: 'agent-auth-modal', role: 'dialog', 'aria-modal': 'true', 'aria-labelledby': 'aauth-modal-title' }, [card]);
  modalRoot.addEventListener('mousedown', (e) => { if (e.target === modalRoot) closeAgentConnect(); });
  modalRoot.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); closeAgentConnect(); }
  });
  document.body.appendChild(modalRoot);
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
  const r = await postAuth({ agent: activeAgentId, action: 'start' });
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
  const r = await postAuth({ agent: activeAgentId, action: 'code', code: clean });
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
  const r = await postAuth({ agent: activeAgentId, action: 'apikey', key: clean, env: envVar || (ag && ag.api_env) || '' });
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
  const r = await postAuth({ agent: activeAgentId, action: 'custom_endpoint', url: cleanUrl, model: cleanModel, key: cleanKey });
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
  return h('div', { class: 'aauth-method-switch' }, [
    h('button', {
      type: 'button',
      class: `aauth-method-btn${activeMethod === 'account' ? ' is-on' : ''}`,
      text: t('auth.method_account'),
      onClick: () => {
        if (activeMethod === 'account') return;
        activeMethod = 'account';
        activeLocalError = '';
        startBrowserSession();
      },
    }),
    h('button', {
      type: 'button',
      class: `aauth-method-btn${activeMethod === 'key' ? ' is-on' : ''}`,
      text: t('auth.method_key'),
      onClick: () => {
        if (activeMethod === 'key') return;
        if (activeSession && ACTIVE_STATES.has(activeSession.state)) {
          stopPoll();
          postAuth({ agent: activeAgentId, action: 'cancel' }).catch(() => {});
        }
        activeMethod = 'key';
        activeSession = null;
        activeLocalError = '';
        renderModal();
      },
    }),
  ]);
}

function renderModal() {
  if (!modalRoot) return;
  const ag = agentAuthStatus(activeAgentId);
  if (!ag) return;
  modalIco.innerHTML = pixelIconHtml(ag.id);
  modalTitle.textContent = t('auth.connect_title', { agent: ag.label });

  const s = activeSession;
  if (s && s.state === 'done') {
    const end = h('div', { class: 'sconn-end', 'data-kind': 'done' }, [
      h('div', { class: 'sconn-end-mark', 'aria-hidden': 'true' }),
      h('div', { class: 'sconn-end-title', text: t('auth.done_title', { agent: ag.label }) }),
      h('p', { class: 'sconn-end-body', text: ag.shares_brain ? t('auth.done_body_sysop') : t('auth.done_body') }),
      h('div', { class: 'sconn-end-actions' }, [
        h('button', { type: 'button', class: 'sconn-primary', text: t('auth.btn_continue'), onClick: () => closeAgentConnect() }),
      ]),
    ]);
    modalBody.replaceChildren(end);
    return;
  }

  if (activeMethod === 'account' && s && s.state === 'failed') {
    const fixable = s.error !== 'no_program' && s.error !== 'not_supported';
    const end = h('div', { class: 'sconn-end', 'data-kind': 'failed' }, [
      h('div', { class: 'sconn-end-mark', 'aria-hidden': 'true' }),
      h('div', { class: 'sconn-end-title', text: t('auth.failed_title') }),
      h('p', { class: 'sconn-end-body', text: errWords(s.error) }),
      h('div', { class: 'sconn-end-actions' }, [
        fixable ? h('button', { type: 'button', class: 'sconn-primary', text: t('auth.try_again'), onClick: () => startBrowserSession() }) : null,
        h('button', { type: 'button', class: 'sconn-secondary', text: t('auth.close'), onClick: () => closeAgentConnect() }),
      ]),
    ]);
    modalBody.replaceChildren(renderMethodSwitch(ag), end);
    return;
  }

  const kids = [];
  const sw = renderMethodSwitch(ag);
  if (sw) kids.push(sw);

  if (activeMethod === 'key' || !hasBrowserFlow(ag)) {
    const envs = Array.isArray(ag.api_envs) && ag.api_envs.length ? ag.api_envs : (ag.api_env ? [ag.api_env] : []);
    const hasCustom = Boolean(ag.flows && ag.flows.custom_endpoint);
    const options = hasCustom ? [...envs, '__custom__'] : envs;
    if (!activeKeyEnv || !options.includes(activeKeyEnv)) {
      activeKeyEnv = ag.saved_via === 'custom' && hasCustom ? '__custom__'
        : (ag.saved_env && envs.includes(ag.saved_env)) ? ag.saved_env : (options[0] || '');
    }
    if (options.length > 1) {
      const pills = h('div', { class: 'aauth-provider-row', role: 'radiogroup', 'aria-label': t('auth.provider_label') }, options.map((ev) => h('button', {
        type: 'button',
        class: `aauth-provider-pill${activeKeyEnv === ev ? ' is-on' : ''}`,
        text: ev === '__custom__' ? t('auth.provider_custom') : (PROVIDER_LABELS[ev] || ev),
        onClick: () => { if (activeKeyEnv !== ev) { activeKeyEnv = ev; activeLocalError = ''; renderModal(); } },
      })));
      kids.push(pills);
    }
    if (activeKeyEnv === '__custom__') {
      const urlInp = h('input', {
        class: 'sconn-code', type: 'url', autocomplete: 'off', spellcheck: 'false',
        placeholder: t('auth.custom_url_placeholder'),
      });
      const modelInp = h('input', {
        class: 'sconn-code', type: 'text', autocomplete: 'off', spellcheck: 'false',
        placeholder: t('auth.custom_model_placeholder'),
      });
      const keyInp = h('input', {
        class: 'sconn-code', type: 'password', autocomplete: 'off', spellcheck: 'false',
        placeholder: t('auth.custom_key_placeholder'),
      });
      const submit = h('button', { type: 'submit', class: 'sconn-submit', text: activeBusy ? t('auth.checking') : t('auth.btn_save'), disabled: true });
      const syncBtn = () => { submit.disabled = activeBusy || !urlInp.value.trim() || !modelInp.value.trim(); };
      urlInp.addEventListener('input', syncBtn);
      modelInp.addEventListener('input', syncBtn);
      const form = h('form', {
        class: 'aauth-custom-form',
        onSubmit: (e) => { e.preventDefault(); saveCustomEndpoint(urlInp.value, modelInp.value, keyInp.value); },
      }, [urlInp, modelInp, h('div', { class: 'sconn-form' }, [keyInp, submit])]);
      kids.push(h('p', { class: 'sconn-lead', text: t('auth.custom_lead') }), form);
      if (activeLocalError) kids.push(h('p', { class: 'sconn-status', 'data-error': '1', text: activeLocalError }));
      modalBody.replaceChildren(...kids);
      setTimeout(() => urlInp.focus({ preventScroll: true }), 0);
      return;
    }
    const inp = h('input', {
      class: 'sconn-code', type: 'password', autocomplete: 'off', spellcheck: 'false',
      placeholder: t('auth.key_placeholder'),
    });
    const submit = h('button', { type: 'submit', class: 'sconn-submit', text: activeBusy ? t('auth.checking') : t('auth.btn_save'), disabled: true });
    inp.addEventListener('input', () => { submit.disabled = activeBusy || !inp.value.trim(); });
    const form = h('form', { class: 'sconn-form', onSubmit: (e) => { e.preventDefault(); saveApiKey(inp.value, activeKeyEnv); } }, [inp, submit]);
    kids.push(h('p', { class: 'sconn-lead', text: t('auth.key_lead', { env: activeKeyEnv || 'API' }) }), form);
    if (activeLocalError) kids.push(h('p', { class: 'sconn-status', 'data-error': '1', text: activeLocalError }));
    modalBody.replaceChildren(...kids);
    setTimeout(() => inp.focus({ preventScroll: true }), 0);
    return;
  }

  // Device code flow (e.g. Codex)
  if (ag.flows && ag.flows.device_code && (!ag.flows.oauth_code)) {
    const url = s && s.url ? s.url : '';
    const ucode = s && s.user_code ? s.user_code : '';
    const copyBtn = h('a', {
      class: 'sconn-open',
      target: '_blank',
      rel: 'noopener noreferrer',
      href: url || null,
      'aria-disabled': url ? null : 'true',
      text: url ? `${t('auth.copy_and_open', { site: siteOf(url) })} ↗` : t('auth.preparing'),
      onClick: (e) => {
        if (!url) { e.preventDefault(); return; }
        if (ucode && navigator.clipboard) navigator.clipboard.writeText(ucode).catch(() => {});
        copyBtn.textContent = `${t('auth.copied')} · ${siteOf(url)} ↗`;
      },
    });
    const codeBox = ucode ? h('div', { class: 'aauth-device-box' }, [
      h('span', { class: 'aauth-device-code', text: ucode }),
      copyBtn,
    ]) : copyBtn;
    kids.push(
      h('p', { class: 'sconn-lead', text: t('auth.device_lead', { site: url ? siteOf(url) : ag.label }) }),
      h('ol', { class: 'sconn-steps' }, [
        h('li', { class: 'sconn-step', 'data-done': url ? '1' : '0' }, [
          h('span', { class: 'sconn-num', 'aria-hidden': 'true', text: '1' }),
          h('div', { class: 'sconn-step-body' }, [h('div', { class: 'sconn-step-title', text: t('auth.device_code_label') }), codeBox]),
        ]),
        h('li', { class: 'sconn-step' }, [
          h('span', { class: 'sconn-num', 'aria-hidden': 'true', text: '2' }),
          h('div', { class: 'sconn-step-body' }, [
            h('div', { class: 'sconn-step-title', text: t('auth.step_confirm') }),
            h('span', { class: 'aauth-waiting', text: t('auth.device_waiting') }),
          ]),
        ]),
      ]),
    );
    if (activeLocalError) kids.push(h('p', { class: 'sconn-status', 'data-error': '1', text: activeLocalError }));
    modalBody.replaceChildren(...kids);
    return;
  }

  // OAuth link + paste code flow (e.g. Claude Code)
  const url = s && s.url ? s.url : '';
  const checking = (s && s.state === 'checking') || (activeBusy && Boolean(url));
  const codeInp = h('input', {
    class: 'sconn-code', type: 'text', autocomplete: 'off', autocapitalize: 'off', autocorrect: 'off', spellcheck: 'false',
    placeholder: t('auth.code_placeholder'),
    value: activeCodeValue || '',
    disabled: !url && !checking,
    readOnly: checking,
  });
  const submit = h('button', {
    type: 'submit', class: 'sconn-submit', 'data-busy': checking ? '1' : '0',
    text: checking ? t('auth.checking') : t('auth.btn_connect'),
    disabled: checking || !url || !activeCodeValue.trim(),
  });
  codeInp.addEventListener('input', () => {
    activeCodeValue = codeInp.value;
    submit.disabled = checking || !url || !codeInp.value.trim();
  });
  codeInp.addEventListener('paste', (e) => {
    const text = (e.clipboardData && e.clipboardData.getData('text')) || '';
    const clean = text.replace(/\s+/g, '');
    if (!clean) return;
    e.preventDefault();
    codeInp.value = clean;
    activeCodeValue = clean;
    submit.disabled = checking || !url || !clean;
  });
  const openBtn = h('a', {
    class: 'sconn-open', target: '_blank', rel: 'noopener noreferrer',
    href: url || null, 'aria-disabled': url ? null : 'true',
    text: url ? `${t('auth.open_site', { site: siteOf(url) })} ↗` : t('auth.preparing'),
    onClick: (e) => {
      if (!url) { e.preventDefault(); return; }
      setTimeout(() => { if (!codeInp.disabled) codeInp.focus({ preventScroll: true }); }, 0);
    },
  });
  const form = h('form', { class: 'sconn-form', onSubmit: (e) => { e.preventDefault(); sendOAuthCode(codeInp.value); } }, [codeInp, submit]);
  kids.push(
    h('p', { class: 'sconn-lead', text: t('auth.oauth_lead') }),
    h('ol', { class: 'sconn-steps' }, [
      h('li', { class: 'sconn-step', 'data-done': url ? '1' : '0' }, [
        h('span', { class: 'sconn-num', 'aria-hidden': 'true', text: '1' }),
        h('div', { class: 'sconn-step-body' }, [h('div', { class: 'sconn-step-title', text: t('auth.step_open') }), openBtn]),
      ]),
      h('li', { class: 'sconn-step' }, [
        h('span', { class: 'sconn-num', 'aria-hidden': 'true', text: '2' }),
        h('div', { class: 'sconn-step-body' }, [h('div', { class: 'sconn-step-title', text: t('auth.step_code') }), form]),
      ]),
    ]),
  );
  if (activeLocalError) kids.push(h('p', { class: 'sconn-status', 'data-error': '1', text: activeLocalError }));
  modalBody.replaceChildren(...kids);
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
  openDialog(modalRoot, { initial: () => modalRoot.querySelector('.sconn-title') });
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
  if (running && aid) postAuth({ agent: aid, action: 'cancel' }).catch(() => {});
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
