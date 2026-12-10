// Settings > MCP (docs/mcp.md): the box's MCP servers, which every agent of the box gets in its own format. The list, its state and
// last test come from GET /api/mcp (`swarmbox-mcp list --json`); every change is a POST that runs swarmbox-mcp, which gives the new
// list to the agents. A secret is typed here, sent once to the box and never shown again (the list says only whether it is set).
// Connect runs OAuth in a new window: the authorization server sends the browser back to /api/mcp/oauth/callback, whose page tells
// this one on the `swarmbox-mcp` BroadcastChannel; meanwhile this page polls the list, for a browser without the channel.

import { state, dom, agentLabel } from './state.js';
import { scrollWithin } from './ui-chrome.js';
import { t, errorText, relativeTime } from './i18n.js';
import { glyph, setExpanded } from './disclosure.js';
import { el, flashSettingsFeedback, makeBusyBtn, makeGroup, makeSkeleton, makeSwitch, renderSettingsBody } from './settings.js';

const S = {
  data: null,        // {servers, catalog}
  error: '',
  loading: false,
  busy: new Map(),   // server name (or '+add') -> action
  draft: null,       // the add/edit form
  testsOpen: new Set(),
  secretValues: {},  // `${name}:${key}` -> what the person typed, until it is saved
  messages: new Map(),
  logins: new Map(), // server name -> the time its pending login stops being waited for
  pollTimer: null,
  blocked: new Map(), // server name -> the authorization URL a blocked popup could not open
};
const armed = new Map();
const NAME_RE = /^[a-z0-9][a-z0-9_-]{0,47}$/;
const SECRET_RE = /\$\{secret:([A-Za-z_][A-Za-z0-9_]{0,63})\}/;
const shown = () => state.settingsOpen && state.settingsSection === 'mcp';
const rerender = () => { if (shown()) renderSettingsBody(); };

export function mcpBusy() {
  return S.busy.size > 0;
}

let channel = null;
function listen() {
  if (channel || typeof BroadcastChannel !== 'function') return;
  try {
    channel = new BroadcastChannel('swarmbox-mcp');
    channel.onmessage = (e) => {
      const m = e && e.data;
      if (!m || m.type !== 'mcp-login') return;
      if (m.ok && m.name) {
        S.logins.delete(m.name);
        S.blocked.delete(m.name);
        S.messages.set(m.name, { tone: 'ok', text: t('settings.mcp_connected_msg') });
        flashSettingsFeedback(t('settings.mcp_connected_flash', { name: m.name }));
      }
      loadMcp();
    };
  } catch (_) { channel = null; }
}

export async function loadMcp() {
  listen();
  if (S.loading) return;
  S.loading = true;
  try {
    const r = await fetch('/api/mcp', { cache: 'no-store' });
    const data = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(errorText(data, t('settings.mcp_load_failed')));
    S.data = { servers: Array.isArray(data.servers) ? data.servers : [], catalog: Array.isArray(data.catalog) ? data.catalog : [] };
    S.error = '';
    for (const s of S.data.servers) {
      if (S.logins.has(s.name) && s.oauth && s.oauth.state === 'connected') {
        S.logins.delete(s.name);
        S.blocked.delete(s.name);
        S.messages.set(s.name, { tone: 'ok', text: t('settings.mcp_connected_msg') });
      }
    }
  } catch (err) {
    S.error = err.message || String(err);
  } finally {
    S.loading = false;
  }
  schedulePoll();
  rerender();
}

// while a login is pending: the list again every 2 s, for at most 10 minutes
function schedulePoll() {
  const now = Date.now();
  for (const [n, until] of S.logins) if (until < now) S.logins.delete(n);
  if (S.pollTimer || S.logins.size === 0) return;
  S.pollTimer = setTimeout(() => { S.pollTimer = null; if (S.logins.size) loadMcp(); }, 2000);
}

async function post(path, body = {}) {
  const r = await fetch(path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const data = await r.json().catch(() => ({}));
  return { ok: r.ok, status: r.status, data };
}

async function act(name, action, body = {}, { done = null, keepMessage = false } = {}) {
  if (S.busy.has(name)) return null;
  S.busy.set(name, action);
  if (!keepMessage) S.messages.delete(name);
  rerender();
  let res = null;
  try {
    res = await post(`/api/mcp/servers/${encodeURIComponent(name)}/${action}`, body);
    if (!res.ok) S.messages.set(name, { tone: 'warn', text: errorText(res.data, t('settings.mcp_action_failed')) });
    else if (done) S.messages.set(name, { tone: 'ok', text: done });
  } catch (err) {
    S.messages.set(name, { tone: 'warn', text: err.message || t('settings.network_error') });
  }
  S.busy.delete(name);
  await loadMcp();
  return res;
}

async function connect(server) {
  // the window opens now, in the click, so that no popup blocker stops it; its address comes when the box has it
  let win = null;
  try { win = window.open('', '_blank'); } catch (_) { win = null; }
  const res = await act(server.name, 'login', { origin: window.location.origin });
  if (!res || !res.ok || !res.data.url) {
    if (win) win.close();
    return;
  }
  S.logins.set(server.name, Date.now() + 10 * 60 * 1000);
  if (win) {
    try { win.opener = null; } catch (_) {}
    win.location.href = res.data.url;
    S.messages.set(server.name, { tone: '', text: t('settings.mcp_login_waiting') });
  } else {
    S.blocked.set(server.name, res.data.url);
  }
  schedulePoll();
  rerender();
}

async function runTest(server) {
  const res = await act(server.name, 'test');
  if (res && res.ok) {
    if (res.data.ok) {
      S.testsOpen.add(server.name);
      S.messages.set(server.name, { tone: 'ok', text: t('settings.mcp_test_ok', { n: (res.data.tools || []).length }) });
    } else {
      S.messages.set(server.name, { tone: 'warn', text: t('settings.mcp_test_failed', { error: res.data.error || '?' }) });
    }
    rerender();
  }
}

async function saveSecret(server, key) {
  const id = `${server.name}:${key}`;
  const value = String(S.secretValues[id] || '').trim();
  if (!value) return;
  const res = await act(server.name, 'secret', { key, value }, { done: t('settings.mcp_secret_saved', { key }) });
  if (res && res.ok) delete S.secretValues[id];
  rerender();
}

// armedButton(key, label, onConfirm): the first click arms it (Confirm, red), the second runs onConfirm; it disarms after 4 s
function armedButton(key, label, onConfirm, { disabled = false } = {}) {
  const isArmed = armed.has(key);
  return el('button', {
    type: 'button',
    class: isArmed ? 'sbtn-ghost sbtn-danger' : 'sbtn-ghost',
    text: isArmed ? t('settings.confirm') : label,
    disabled: disabled ? 'disabled' : null,
    onClick: () => {
      if (armed.has(key)) {
        clearTimeout(armed.get(key));
        armed.delete(key);
        onConfirm();
        return;
      }
      armed.set(key, setTimeout(() => { armed.delete(key); rerender(); }, 4000));
      rerender();
    },
  });
}

// ---- the list --------------------------------------------------------------------------------------------------------------------
const DOT = { ready: 'done', needs_secret: 'stopped', needs_login: 'stopped', disabled: 'idle', invalid: 'error' };

function stateText(s) {
  if (s.state === 'invalid') return t('settings.mcp_state_invalid', { problem: s.problem || '?' });
  if (s.state === 'needs_login' && s.oauth && s.oauth.state === 'expired') return t('settings.mcp_state_expired');
  // i18n-keys: ready needs_secret needs_login disabled
  return t(`settings.mcp_state_${s.state}`);
}

function kindLabel(kind) {
  // i18n-keys: stdio http sse
  return t(`settings.mcp_kind_${kind}`);
}

function agentsScope(s) {
  if (!Array.isArray(s.agents)) return el('span', { class: 's-badge muted', text: t('settings.mcp_all_agents') });
  if (s.agents.length === 0) return el('span', { class: 's-badge warn', text: t('settings.mcp_no_agents') });
  return el('span', { class: 'mcp-chips' }, s.agents.map((a) => el('span', { class: 's-badge muted', text: agentLabel(a) })));
}

function testSummary(s) {
  const tr = s.test;
  if (!tr) return t('settings.mcp_never_tested');
  const when = tr.at ? relativeTime(tr.at) : '';
  if (!tr.ok) return t('settings.mcp_test_summary_failed', { error: tr.error || '?', when });
  return t('settings.mcp_test_summary', { n: (tr.tools || []).length, ms: tr.ms ?? '?', when });
}

function renderServer(s) {
  const busy = S.busy.get(s.name);
  const msg = S.messages.get(s.name);
  const where = s.kind === 'stdio' ? [s.command, ...(s.args || [])].join(' ') : s.url || '';
  const title = el('div', { class: 's-row-title' }, [
    el('span', { class: 'status-dot', 'data-state': DOT[s.state] || 'idle', 'aria-hidden': 'true' }),
    el('span', { class: 'addon-name', text: s.title || s.name }),
    s.title && s.title !== s.name ? el('span', { class: 's-row-key', text: s.name }) : null,
    el('span', { class: 's-badge muted', text: kindLabel(s.kind) }),
    s.source !== 'user' ? el('span', { class: 's-badge muted', text: t('settings.mcp_builtin') }) : null,
    s.auth === 'oauth' ? el('span', { class: 's-badge muted', text: 'OAuth' }) : null,
  ]);
  const info = el('div', { class: 's-row-info' }, [
    title,
    el('div', { class: `s-row-desc mcp-state is-${s.state}`, text: stateText(s) }),
    s.description ? el('div', { class: 's-row-desc', text: s.description }) : null,
    el('div', { class: 's-row-desc mcp-where', title: where, text: where }),
    el('div', { class: 's-row-desc mcp-meta' }, [agentsScope(s), el('span', { text: testSummary(s) })]),
  ]);

  const actions = [];
  if (busy) {
    // i18n-keys: login logout test enable disable remove secret
    actions.push(makeBusyBtn(t(`settings.mcp_busy_${busy}`)));
  } else {
    if (s.auth === 'oauth' && s.enabled && s.state !== 'invalid' && s.state !== 'needs_secret') {
      const connected = s.oauth && s.oauth.state === 'connected';
      if (connected) actions.push(armedButton(`logout:${s.name}`, t('settings.mcp_disconnect'), () => act(s.name, 'logout', {}, { done: t('settings.mcp_disconnected_msg') })));
      actions.push(el('button', {
        type: 'button', class: connected ? 'sbtn-ghost' : 'sbtn-primary',
        text: connected ? t('settings.mcp_reconnect') : t('settings.mcp_connect'),
        onClick: () => connect(s),
      }));
    }
    if (s.enabled && s.state !== 'invalid') {
      actions.push(el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.mcp_test'), onClick: () => runTest(s) }));
    }
    actions.push(el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.mcp_edit'), onClick: () => openEditor(s) }));
    if (s.removable) actions.push(armedButton(`remove:${s.name}`, t('settings.mcp_remove'), () => act(s.name, 'remove', {}, { keepMessage: false })));
  }
  const sw = makeSwitch(s.enabled, t('settings.mcp_enable_aria', { name: s.name }), (next) => {
    if (!S.busy.has(s.name)) act(s.name, next ? 'enable' : 'disable');
  });
  if (busy) sw.setAttribute('disabled', 'disabled');

  const card = el('div', { class: `s-card mcp-server${busy ? ' is-working' : ''}`, 'data-mcp': s.name }, [
    el('div', { class: 's-row' }, [info, sw]),
  ]);

  // a missing secret: one field per key, typed here and sent once
  const missing = (s.secrets || []).filter((x) => !x.set);
  if (missing.length && s.enabled) {
    card.appendChild(el('div', { class: 's-row s-row-col mcp-secrets' }, missing.map((x) => {
      const id = `mcp-secret-${s.name}-${x.key}`;
      const input = el('input', {
        id, class: 's-input', type: 'password', autocomplete: 'off', spellcheck: 'false',
        placeholder: t('settings.mcp_secret_placeholder'), 'aria-label': t('settings.mcp_secret_label', { key: x.key }),
        value: S.secretValues[`${s.name}:${x.key}`] || '',
        onInput: (e) => { S.secretValues[`${s.name}:${x.key}`] = e.target.value; },
        onKeydown: (e) => { if (e.key === 'Enter') { e.preventDefault(); saveSecret(s, x.key); } },
      });
      return el('div', { class: 'mcp-secret-row' }, [
        el('label', { for: id, class: 'mcp-secret-key', text: x.key }),
        input,
        el('button', { type: 'button', class: 'sbtn-primary', text: t('settings.mcp_secret_save'), disabled: busy ? 'disabled' : null, onClick: () => saveSecret(s, x.key) }),
      ]);
    })));
  }

  if (S.blocked.has(s.name)) {
    card.appendChild(el('div', { class: 's-note', 'data-tone': 'warn', role: 'status' }, [
      el('span', { text: t('settings.mcp_popup_blocked') }),
      el('a', { href: S.blocked.get(s.name), target: '_blank', rel: 'noopener', class: 'sbtn-ghost', text: t('settings.mcp_open_authorization') }),
    ]));
  }
  if (msg) card.appendChild(el('div', { class: 's-note', 'data-tone': msg.tone || null, role: 'status', text: msg.text }));
  if (s.warnings && s.warnings.length) card.appendChild(el('div', { class: 's-note', 'data-tone': 'warn', text: s.warnings.join(' · ') }));

  // the tools of the last test that passed
  const tools = s.test && s.test.ok ? s.test.tools || [] : [];
  if (tools.length) {
    const open = S.testsOpen.has(s.name);
    const listId = `mcp-tools-${s.name}`;
    const btn = el('button', {
      type: 'button', class: 'sbtn-ghost s-quiet mcp-tools-btn', 'aria-controls': listId,
      onClick: () => {
        if (S.testsOpen.has(s.name)) S.testsOpen.delete(s.name); else S.testsOpen.add(s.name);
        const now = S.testsOpen.has(s.name);
        setExpanded(btn, now);
        const listEl = document.getElementById(listId);
        if (listEl) listEl.hidden = !now;
      },
    }, [glyph(open), el('span', { text: t('settings.mcp_tools', { n: tools.length }) })]);
    btn.setAttribute('aria-expanded', String(open));
    const list = el('ul', { id: listId, class: 'mcp-tools' }, tools.map((tool) => el('li', {}, [
      el('code', { text: tool.name }),
      tool.description ? el('span', { class: 's-row-desc', text: ` ${tool.description}` }) : null,
    ])));
    list.hidden = !open;
    card.append(el('div', { class: 's-row s-row-col' }, [btn, list]));
  }
  card.appendChild(el('div', { class: 'addon-actions mcp-actions' }, actions));
  return card;
}

// ---- the add / edit form -----------------------------------------------------------------------------------------------------------
function blankDraft() {
  return {
    mode: 'add', step: 'catalog', name: '', catalog: '', title: '', docs: '', description: '', kind: 'remote', url: '',
    transport: 'http', command: '', args: '', lazy: false, auth: 'none', tokenHeader: 'Authorization', tokenPrefix: 'Bearer ',
    tokenKey: 'TOKEN', tokenValue: '', tokenOptional: false, tokenSet: false, tokenHint: '', scopes: '', clientId: '',
    rows: [], agentsAll: true, agents: [], builtin: false, error: '', saving: false,
  };
}

function openAdd() {
  S.draft = blankDraft();
  rerender();
  focusSoon('mcp-catalog-custom');
}

function pickCatalog(entry) {
  const d = blankDraft();
  d.step = 'form';
  if (entry) {
    Object.assign(d, {
      catalog: entry.id, name: entry.id, title: entry.title || '', docs: entry.docs || '', description: entry.description || '',
      kind: entry.command ? 'local' : 'remote', url: entry.url || '', auth: entry.auth || 'none',
      tokenOptional: Boolean(entry.optional), tokenHint: entry.tokenHint || '',
    });
    if (entry.auth === 'token') {
      d.tokenHeader = entry.header || 'Authorization';
      d.tokenPrefix = entry.prefix ?? 'Bearer ';
      d.tokenKey = entry.secret || 'TOKEN';
    }
  }
  S.draft = d;
  rerender();
  focusSoon(entry ? (entry.auth === 'token' ? 'mcp-f-token' : 'mcp-f-name') : 'mcp-f-name');
}

function openEditor(s) {
  const d = blankDraft();
  const c = s.config || {};
  Object.assign(d, {
    mode: 'edit', step: 'form', name: s.name, title: c.title || '', docs: c.docs || '', catalog: c.catalog || '',
    description: c.description || '', kind: s.kind === 'stdio' ? 'local' : 'remote', url: c.url || '', transport: c.transport || 'http',
    command: c.command || '', args: (c.args || []).join('\n'), lazy: c.lazy === true, builtin: s.source !== 'user',
    agentsAll: !Array.isArray(c.agents), agents: Array.isArray(c.agents) ? [...c.agents] : [],
  });
  const headers = { ...(c.headers || {}) };
  for (const [k, v] of Object.entries(headers)) {
    const m = /^(.*)\$\{secret:([A-Za-z_][A-Za-z0-9_]{0,63})\}$/.exec(String(v));
    if (m && d.auth === 'none' && (k.toLowerCase() === 'authorization' || /key|token/i.test(k))) {
      Object.assign(d, { auth: 'token', tokenHeader: k, tokenPrefix: m[1], tokenKey: m[2], tokenSet: true });
      delete headers[k];
    }
  }
  if (c.auth && c.auth.type === 'oauth') {
    d.auth = 'oauth';
    d.scopes = (c.auth.scopes || []).join(' ');
    d.clientId = c.auth.clientId || '';
  }
  const rowsFrom = d.kind === 'local' ? (c.env || {}) : headers;
  d.rows = Object.entries(rowsFrom).map(([k, v]) => {
    const m = SECRET_RE.exec(String(v));
    return m ? { k, v: '', secret: true, key: m[1], set: true } : { k, v: String(v), secret: false };
  });
  S.draft = d;
  rerender();
  focusSoon(d.builtin ? 'mcp-f-agents-all' : 'mcp-f-url');
}

function focusSoon(id) {
  setTimeout(() => { const n = document.getElementById(id); if (n) n.focus(); }, 0);
}

function secretKeyFor(name) {
  return String(name).toUpperCase().replace(/[^A-Z0-9_]/g, '_').replace(/^([0-9])/, '_$1').slice(0, 64) || 'SECRET';
}

// buildSpec(draft): {config, secrets} for the box, or throws a message for the person
export function buildSpec(d) {
  const secrets = {};
  const config = {};
  if (d.title) config.title = d.title;
  if (d.description) config.description = d.description;
  if (d.docs) config.docs = d.docs;
  if (d.catalog) config.catalog = d.catalog;
  const rows = {};
  for (const r of d.rows) {
    const k = String(r.k || '').trim();
    if (!k) continue;
    if (r.secret) {
      const key = r.key || secretKeyFor(k);
      rows[k] = `\${secret:${key}}`;
      if (r.v) secrets[key] = r.v;
      else if (!r.set) throw new Error(t('settings.mcp_err_secret_value', { key: k }));
    } else {
      rows[k] = String(r.v ?? '');
    }
  }
  if (d.kind === 'remote') {
    const url = String(d.url || '').trim();
    if (!/^https?:\/\/[^\s/]+/.test(url)) throw new Error(t('settings.mcp_err_url'));
    config.url = url;
    if (d.transport === 'sse') config.transport = 'sse';
    const headers = { ...rows };
    if (d.auth === 'token') {
      const header = String(d.tokenHeader || '').trim() || 'Authorization';
      if (d.tokenValue) {
        secrets[d.tokenKey] = d.tokenValue.trim();
        headers[header] = `${d.tokenPrefix || ''}\${secret:${d.tokenKey}}`;
      } else if (d.tokenSet) {
        headers[header] = `${d.tokenPrefix || ''}\${secret:${d.tokenKey}}`;
      } else if (!d.tokenOptional) {
        throw new Error(t('settings.mcp_err_token'));
      }
    }
    if (Object.keys(headers).length) config.headers = headers;
    if (d.auth === 'oauth') {
      const auth = { type: 'oauth' };
      const scopes = String(d.scopes || '').split(/[\s,]+/).filter(Boolean);
      if (scopes.length) auth.scopes = scopes;
      if (String(d.clientId || '').trim()) auth.clientId = d.clientId.trim();
      config.auth = auth;
    }
  } else {
    const command = String(d.command || '').trim();
    if (!command) throw new Error(t('settings.mcp_err_command'));
    config.command = command;
    const args = String(d.args || '').split('\n').map((a) => a.trim()).filter(Boolean);
    if (args.length) config.args = args;
    if (Object.keys(rows).length) config.env = rows;
    if (d.lazy) config.lazy = true;
  }
  if (!d.agentsAll) config.agents = [...d.agents];
  return { config, secrets };
}

const EDITABLE = ['title', 'description', 'docs', 'catalog', 'url', 'transport', 'headers', 'auth', 'command', 'args', 'env', 'lazy', 'agents'];

async function saveDraft() {
  const d = S.draft;
  if (!d || d.saving) return;
  d.error = '';
  let spec;
  try {
    if (d.mode === 'add' && !NAME_RE.test(d.name)) throw new Error(t('settings.mcp_err_name'));
    if (d.mode === 'add' && (S.data?.servers || []).some((s) => s.name === d.name)) throw new Error(t('settings.mcp_err_name_taken', { name: d.name }));
    if (d.builtin) {
      spec = { config: { agents: d.agentsAll ? null : [...d.agents] }, secrets: {} };
    } else {
      spec = buildSpec(d);
      if (d.mode === 'edit') {
        const patch = {};
        for (const k of EDITABLE) patch[k] = k in spec.config ? spec.config[k] : null;
        spec.config = patch;
      }
    }
  } catch (err) {
    d.error = err.message;
    rerender();
    return;
  }
  d.saving = true;
  rerender();
  let res;
  try {
    res = d.mode === 'add'
      ? await post('/api/mcp/servers', { name: d.name, config: spec.config, secrets: spec.secrets })
      : await post(`/api/mcp/servers/${encodeURIComponent(d.name)}/edit`, { config: spec.config, secrets: spec.secrets });
  } catch (err) {
    res = { ok: false, data: { message: err.message || t('settings.network_error') } };
  }
  d.saving = false;
  if (!res.ok) {
    d.error = errorText(res.data, t('settings.mcp_action_failed'));
    rerender();
    return;
  }
  const server = res.data.server || {};
  S.draft = null;
  S.messages.set(d.name, {
    tone: 'ok',
    text: server.state === 'needs_login' ? t('settings.mcp_saved_connect') : t('settings.mcp_saved'),
  });
  flashSettingsFeedback(t('settings.saved'));
  await loadMcp();
  const fresh = (S.data?.servers || []).find((s) => s.name === d.name);
  if (fresh) {
    const node = document.querySelector(`[data-mcp="${d.name}"]`);
    if (node) scrollWithin(dom.settingsBodyEl, node);
  }
}

function field(id, label, control, hint = '') {
  return el('div', { class: 'mcp-field' }, [
    el('label', { for: id, class: 'mcp-label', text: label }),
    control,
    hint ? el('div', { class: 's-row-desc', text: hint }) : null,
  ]);
}

function input(id, key, attrs = {}) {
  const d = S.draft;
  return el('input', {
    id, class: 's-input wide', type: 'text', value: d[key] ?? '', autocomplete: 'off', spellcheck: 'false', ...attrs,
    onInput: (e) => { d[key] = e.target.value; },
  });
}

function seg(labelId, options, current, choose) {
  return el('div', { class: 's-seg', role: 'radiogroup', 'aria-labelledby': labelId }, options.map((o) => el('button', {
    type: 'button', role: 'radio', class: `s-seg-btn${current === o.id ? ' active' : ''}`, 'aria-checked': String(current === o.id),
    id: `${labelId}-${o.id}`, text: o.label,
    onClick: () => { choose(o.id); rerender(); focusSoon(`${labelId}-${o.id}`); },
  })));
}

function renderCatalog() {
  const cat = S.data?.catalog || [];
  const have = new Set((S.data?.servers || []).map((s) => s.catalog || s.name));
  const grid = el('div', { class: 'mcp-catalog', role: 'list' }, [
    el('button', { type: 'button', id: 'mcp-catalog-custom', class: 'mcp-cat-item is-custom', role: 'listitem', onClick: () => pickCatalog(null) }, [
      el('span', { class: 'mcp-cat-title', text: t('settings.mcp_custom') }),
      el('span', { class: 's-row-desc', text: t('settings.mcp_custom_desc') }),
    ]),
    ...cat.map((c) => el('button', {
      type: 'button', class: 'mcp-cat-item', role: 'listitem', disabled: have.has(c.id) ? 'disabled' : null,
      title: have.has(c.id) ? t('settings.mcp_catalog_added') : c.url || '', onClick: () => pickCatalog(c),
    }, [
      el('span', { class: 'mcp-cat-title' }, [
        el('span', { text: c.title }),
        // i18n-keys: oauth token none
        el('span', { class: 's-badge muted', text: have.has(c.id) ? t('settings.mcp_catalog_added') : t(`settings.mcp_auth_${c.auth}`) }),
      ]),
      el('span', { class: 's-row-desc', text: c.description || '' }),
    ])),
  ]);
  return el('div', { class: 's-card mcp-editor' }, [
    el('div', { class: 's-row s-row-col' }, [
      el('div', { class: 's-row-title', text: t('settings.mcp_add_title') }),
      el('div', { class: 's-row-desc', text: t('settings.mcp_add_desc') }),
      grid,
    ]),
    el('div', { class: 'addon-actions' }, [
      el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.cancel'), onClick: () => { S.draft = null; rerender(); } }),
    ]),
  ]);
}

function renderAgentsPick(d) {
  const installed = Array.isArray(state.installedAgents) ? state.installedAgents : [];
  const ids = [...new Set([...installed.map((a) => a.id), ...d.agents])];
  return el('div', { class: 'mcp-field' }, [
    el('span', { class: 'mcp-label', id: 'mcp-f-agents', text: t('settings.mcp_agents_label') }),
    el('label', { class: 'mcp-check' }, [
      el('input', {
        type: 'checkbox', id: 'mcp-f-agents-all', checked: d.agentsAll ? 'checked' : null,
        onChange: (e) => { d.agentsAll = e.target.checked; if (!d.agentsAll && !d.agents.length) d.agents = ids.slice(0, 1); rerender(); },
      }),
      el('span', { text: t('settings.mcp_all_agents_desc') }),
    ]),
    d.agentsAll ? null : el('div', { class: 'mcp-chips', role: 'group', 'aria-labelledby': 'mcp-f-agents' }, ids.map((id) => el('label', { class: 'mcp-check' }, [
      el('input', {
        type: 'checkbox', checked: d.agents.includes(id) ? 'checked' : null,
        onChange: (e) => { d.agents = e.target.checked ? [...new Set([...d.agents, id])] : d.agents.filter((x) => x !== id); },
      }),
      el('span', { text: agentLabel(id) }),
    ]))),
  ]);
}

function renderRows(d) {
  const local = d.kind === 'local';
  const list = el('div', { class: 'mcp-rows' }, d.rows.map((r, i) => el('div', { class: 'mcp-kv' }, [
    el('input', {
      class: 's-input', type: 'text', value: r.k, placeholder: local ? 'NAME' : t('settings.mcp_header_placeholder'), spellcheck: 'false',
      'aria-label': local ? t('settings.mcp_env_name') : t('settings.mcp_header_name'), id: `mcp-row-k-${i}`,
      onInput: (e) => { r.k = e.target.value; },
    }),
    el('input', {
      class: 's-input', type: r.secret ? 'password' : 'text', value: r.v, spellcheck: 'false', autocomplete: 'off', id: `mcp-row-v-${i}`,
      placeholder: r.secret && r.set ? t('settings.mcp_secret_keep') : t('settings.mcp_value'), 'aria-label': t('settings.mcp_value'),
      onInput: (e) => { r.v = e.target.value; },
    }),
    el('label', { class: 'mcp-check' }, [
      el('input', { type: 'checkbox', checked: r.secret ? 'checked' : null, onChange: (e) => { r.secret = e.target.checked; r.set = false; r.key = ''; rerender(); } }),
      el('span', { text: t('settings.mcp_secret') }),
    ]),
    el('button', { type: 'button', class: 'sbtn-ghost s-quiet', text: '×', 'aria-label': t('settings.mcp_row_remove'), onClick: () => { d.rows.splice(i, 1); rerender(); } }),
  ])));
  return el('div', { class: 'mcp-field' }, [
    el('span', { class: 'mcp-label', text: local ? t('settings.mcp_env') : t('settings.mcp_headers') }),
    list,
    el('button', {
      type: 'button', class: 'sbtn-ghost', text: local ? t('settings.mcp_env_add') : t('settings.mcp_header_add'),
      onClick: () => { d.rows.push({ k: '', v: '', secret: false }); rerender(); focusSoon(`mcp-row-k-${d.rows.length - 1}`); },
    }),
  ]);
}

function renderForm() {
  const d = S.draft;
  const parts = [];
  const heading = d.mode === 'add'
    ? (d.title ? t('settings.mcp_add_named', { name: d.title }) : t('settings.mcp_add_custom'))
    : t('settings.mcp_edit_named', { name: d.name });
  parts.push(el('div', { class: 's-row-title', text: heading }));
  if (d.docs) parts.push(el('a', { class: 's-row-desc', href: d.docs, target: '_blank', rel: 'noopener', text: t('settings.mcp_docs') }));
  if (d.builtin) {
    parts.push(el('div', { class: 's-row-desc', text: t('settings.mcp_builtin_edit') }));
    parts.push(renderAgentsPick(d));
  } else {
    if (d.mode === 'add') parts.push(field('mcp-f-name', t('settings.mcp_name'), input('mcp-f-name', 'name', { placeholder: 'my-server', maxlength: '48' }), t('settings.mcp_name_hint')));
    if (!d.catalog) {
      parts.push(el('div', { class: 'mcp-field' }, [
        el('span', { class: 'mcp-label', id: 'mcp-f-kind', text: t('settings.mcp_kind') }),
        seg('mcp-f-kind', [{ id: 'remote', label: t('settings.mcp_kind_remote') }, { id: 'local', label: t('settings.mcp_kind_local') }], d.kind, (v) => {
          d.kind = v;
          if (v === 'local' && d.auth !== 'none') d.auth = 'none';
        }),
      ]));
    }
    if (d.kind === 'remote') {
      parts.push(field('mcp-f-url', t('settings.mcp_url'), input('mcp-f-url', 'url', { type: 'url', placeholder: 'https://example.com/mcp' })));
      if (!d.catalog) {
        parts.push(el('div', { class: 'mcp-field' }, [
          el('span', { class: 'mcp-label', id: 'mcp-f-transport', text: t('settings.mcp_transport') }),
          seg('mcp-f-transport', [{ id: 'http', label: t('settings.mcp_transport_http') }, { id: 'sse', label: t('settings.mcp_transport_sse') }], d.transport, (v) => { d.transport = v; }),
        ]));
      }
      parts.push(el('div', { class: 'mcp-field' }, [
        el('span', { class: 'mcp-label', id: 'mcp-f-auth', text: t('settings.mcp_auth') }),
        seg('mcp-f-auth', [
          { id: 'none', label: t('settings.mcp_auth_none') },
          { id: 'token', label: t('settings.mcp_auth_token') },
          { id: 'oauth', label: 'OAuth' },
        ], d.auth, (v) => { d.auth = v; }),
      ]));
      if (d.auth === 'token') {
        parts.push(field('mcp-f-token', d.tokenOptional ? t('settings.mcp_token_optional') : t('settings.mcp_token'), el('input', {
          id: 'mcp-f-token', class: 's-input wide', type: 'password', autocomplete: 'off', spellcheck: 'false', value: d.tokenValue,
          placeholder: d.tokenSet ? t('settings.mcp_secret_keep') : '', onInput: (e) => { d.tokenValue = e.target.value; },
        }), d.tokenHint || t('settings.mcp_token_hint')));
        if (!d.catalog) {
          parts.push(el('div', { class: 'mcp-kv' }, [
            field('mcp-f-theader', t('settings.mcp_token_header'), input('mcp-f-theader', 'tokenHeader')),
            field('mcp-f-tprefix', t('settings.mcp_token_prefix'), input('mcp-f-tprefix', 'tokenPrefix')),
          ]));
        }
      }
      if (d.auth === 'oauth') {
        parts.push(el('div', { class: 's-row-desc', text: t('settings.mcp_oauth_desc') }));
        if (!d.catalog) {
          parts.push(field('mcp-f-scopes', t('settings.mcp_scopes'), input('mcp-f-scopes', 'scopes', { placeholder: t('settings.mcp_scopes_placeholder') })));
          parts.push(field('mcp-f-client', t('settings.mcp_client_id'), input('mcp-f-client', 'clientId', { placeholder: t('settings.mcp_client_placeholder') })));
        }
      }
    } else {
      parts.push(field('mcp-f-command', t('settings.mcp_command'), input('mcp-f-command', 'command', { placeholder: 'my-mcp-server' }), t('settings.mcp_command_hint')));
      parts.push(field('mcp-f-args', t('settings.mcp_args'), el('textarea', {
        id: 'mcp-f-args', class: 's-input wide mcp-args', rows: '3', spellcheck: 'false', onInput: (e) => { d.args = e.target.value; },
      }, d.args)));
      parts.push(el('label', { class: 'mcp-check' }, [
        el('input', { type: 'checkbox', id: 'mcp-f-lazy', checked: d.lazy ? 'checked' : null, onChange: (e) => { d.lazy = e.target.checked; } }),
        el('span', { text: t('settings.mcp_lazy') }),
      ]));
    }
    if (!d.catalog || d.rows.length) parts.push(renderRows(d));
    parts.push(renderAgentsPick(d));
  }
  if (d.error) parts.push(el('div', { class: 's-note', 'data-tone': 'warn', role: 'alert', text: d.error }));
  return el('form', {
    class: 's-card mcp-editor',
    onSubmit: (e) => { e.preventDefault(); saveDraft(); },
  }, [
    el('div', { class: 's-row s-row-col' }, parts),
    el('div', { class: 'addon-actions' }, [
      el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.cancel'), onClick: () => { S.draft = null; rerender(); } }),
      d.saving ? makeBusyBtn(t('settings.mcp_saving'), 'sbtn-primary') : el('button', { type: 'submit', class: 'sbtn-primary', text: d.mode === 'add' ? t('settings.mcp_add') : t('settings.mcp_save') }),
    ]),
  ]);
}

// ---- the section -----------------------------------------------------------------------------------------------------------------
export function renderMcpSection() {
  const frag = document.createDocumentFragment();
  if (!S.data) {
    if (S.error) {
      frag.appendChild(el('div', { class: 's-note', 'data-tone': 'warn', role: 'alert', text: S.error }));
      frag.appendChild(el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.mcp_retry'), onClick: () => loadMcp() }));
    } else {
      frag.appendChild(makeSkeleton(t('settings.mcp_loading'), [3]));
      if (!S.loading) loadMcp();
    }
    return frag;
  }
  if (S.error) frag.appendChild(el('div', { class: 's-note', 'data-tone': 'warn', role: 'status', text: S.error }));
  if (S.draft) frag.appendChild(makeGroup(t('settings.mcp_servers'), null, S.draft.step === 'catalog' ? renderCatalog() : renderForm()));
  const servers = S.data.servers;
  const ready = servers.filter((s) => s.state === 'ready').length;
  const addBtn = S.draft ? null : el('button', { type: 'button', class: 'sbtn-primary', id: 'mcp-add', text: t('settings.mcp_add_server'), onClick: openAdd });
  const head = el('span', { class: 'mcp-head-right' }, [
    el('span', { class: `s-badge ${ready ? 'ok' : 'muted'}`, text: t('settings.mcp_ready_count', { n: ready, total: servers.length }) }),
    addBtn,
  ]);
  const list = servers.length
    ? el('div', { class: 'mcp-list' }, servers.map(renderServer))
    : el('div', { class: 's-card' }, [el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', text: t('settings.mcp_empty') })])]);
  frag.appendChild(makeGroup(S.draft ? t('settings.mcp_configured') : t('settings.mcp_servers'), head, list));
  frag.appendChild(el('div', { class: 's-note mcp-foot', role: 'note' }, [
    el('span', { text: t('settings.mcp_foot') }),
  ]));
  return frag;
}
