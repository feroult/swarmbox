// Settings > MCP (docs/mcp.md): the box's MCP servers, which every agent of the box gets in its own format. Two groups, the way Packages
// is: "Find a server" searches the MCP Registry as the person types (GET /api/mcp/registry, through the Studio's server) and adds what it
// finds, or a custom server (on the internet, on this computer, or a command in the box); "Your servers" lists the box's servers, one
// compact row each, the ones that need something first, its details (address, tools, test, actions) opened in place.
// The list, its state and last test come from GET /api/mcp (`swarmbox-mcp list --json`); every change is a POST that runs swarmbox-mcp,
// which gives the new list to the agents. A secret is typed here, sent once to the box and never shown again (the list says only whether
// it is set). Connect runs OAuth in a new window: the authorization server sends the browser back to /api/mcp/oauth/callback, whose page
// tells this one on the `swarmbox-mcp` BroadcastChannel; meanwhile this page polls the list, for a browser without the channel.

import { state, dom, agentLabel } from './state.js';
import { scrollWithin } from './ui-chrome.js';
import { t, errorText, relativeTime } from './i18n.js';
import { glyph } from './disclosure.js';
import { el, copyTextWithFeedback, flashSettingsFeedback, makeBusyBtn, makeGroup, makeSkeleton, makeSwitch, renderSettingsBody } from './settings.js';
import { backgroundFetch } from './background.js';

const S = {
  data: null,        // {servers, hostAccess}
  error: '',
  loading: false,
  busy: new Map(),   // server name -> action
  draft: null,       // the custom server form (mode add) or the edit form of a server (mode edit)
  open: new Set(),   // the servers whose details are open
  toolsOpen: new Set(), // servers whose full tool list (>10) is expanded
  filter: 'all',     // Your servers: all, attention or off
  secretValues: {},  // `${name}:${key}` -> what the person typed, until it is saved
  messages: new Map(),
  logins: new Map(), // server name -> the time its pending login stops being waited for
  pollTimer: null,
  blocked: new Map(), // server name -> the authorization URL a blocked popup could not open
  pick: null,        // the registry server being added: {item, name, source, probe, values, agentsAll, agents, error, saving}
};
// Find a server: the search as typed, its answer and its filters
const F = { q: '', results: null, searching: false, error: '', seq: 0, timer: null, verifiedOnly: true, local: false, showAll: false };
const armed = new Map();
const NAME_RE = /^[a-z0-9][a-z0-9_-]{0,47}$/;
const SECRET_RE = /\$\{secret:([A-Za-z_][A-Za-z0-9_]{0,63})\}/;
const HOST = 'host.containers.internal';   // the computer that runs the box, as the box names it (docs/mcp.md)
const HOST_CMD = 'swarmbox config set HOST_ACCESS 1 && swarmbox reset';
const SEARCH_DELAY_MS = 350;
const RESULTS_SHOWN = 6;
const TOOLS_SHOWN = 10;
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

// { background: true }: the poll's read while a login is pending (a timer's, background.js), whose failure keeps what shows
export async function loadMcp({ background = false } = {}) {
  listen();
  if (S.loading) return;
  S.loading = true;
  try {
    const r = await (background ? backgroundFetch('/api/mcp', { cache: 'no-store' }) : fetch('/api/mcp', { cache: 'no-store' }));
    const data = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(errorText(data, t('settings.mcp_load_failed')));
    S.data = { servers: Array.isArray(data.servers) ? data.servers : [], hostAccess: data.hostAccess !== false };
    S.error = '';
    for (const s of S.data.servers) {
      if (S.logins.has(s.name) && s.oauth && s.oauth.state === 'connected') {
        S.logins.delete(s.name);
        S.blocked.delete(s.name);
        S.messages.set(s.name, { tone: 'ok', text: t('settings.mcp_connected_msg') });
      }
    }
  } catch (err) {
    if (!background || !S.data) S.error = err.message || String(err);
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
  S.pollTimer = setTimeout(() => { S.pollTimer = null; if (S.logins.size) loadMcp({ background: true }); }, 2000);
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
  if (S.messages.has(name)) S.open.add(name);
  await loadMcp();
  return res;
}

// connect(name, win): OAuth in a window opened by the click itself (no popup blocker stops it); its address comes when the box has it
async function connect(name, win = null) {
  if (!win) { try { win = window.open('', '_blank'); } catch (_) { win = null; } }
  const res = await act(name, 'login', { origin: window.location.origin });
  if (!res || !res.ok || !res.data.url) {
    if (win) win.close();
    return;
  }
  S.logins.set(name, Date.now() + 10 * 60 * 1000);
  if (win) {
    try { win.opener = null; } catch (_) {}
    win.location.href = res.data.url;
    S.messages.set(name, { tone: '', text: t('settings.mcp_login_waiting') });
  } else {
    S.blocked.set(name, res.data.url);
  }
  S.open.add(name);
  schedulePoll();
  rerender();
}

async function runTest(name) {
  const res = await act(name, 'test');
  if (res && res.ok) {
    S.open.add(name);
    if (res.data.ok) S.messages.set(name, { tone: 'ok', text: t('settings.mcp_test_ok', { n: (res.data.tools || []).length }) });
    else S.messages.delete(name);   // the row and its details say why, from the test kept in the list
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
    onClick: (e) => {
      e.stopPropagation();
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

function focusSoon(id) {
  setTimeout(() => { const n = document.getElementById(id); if (n) n.focus(); }, 0);
}

function secretKeyFor(name) {
  return String(name).toUpperCase().replace(/[^A-Z0-9_]/g, '_').replace(/^([0-9])/, '_$1').slice(0, 64) || 'SECRET';
}

// hostParts(url): {port, path} of an address on the computer that runs the box, or null
export function hostParts(url) {
  let u;
  try { u = new URL(String(url || '')); } catch (_) { return null; }
  if (u.hostname !== HOST) return null;
  return { port: u.port || (u.protocol === 'https:' ? '443' : '80'), path: `${u.pathname}${u.search}` || '/' };
}

const isHost = (s) => Boolean(s.url && hostParts(s.url));

// hostAccessNote(): the box has no name for this computer yet: what to run on it, and what that costs
function hostAccessNote() {
  const copy = el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.box_copy'),
    onClick: (e) => { e.stopPropagation(); copyTextWithFeedback(HOST_CMD, e.currentTarget, t('settings.box_copy')); } });
  return el('div', { class: 's-note mcp-host-note', 'data-tone': 'warn', role: 'note' }, [
    el('span', { text: t('settings.mcp_host_off') }),
    el('div', { class: 'mcp-cmd' }, [el('pre', { class: 'code-box', text: HOST_CMD }), copy]),
  ]);
}

// ---- Find a server: the registry search ------------------------------------------------------------------------------------------
function onSearchInput(value) {
  F.q = value;
  clearTimeout(F.timer);
  const q = value.trim();
  if (!q) { clearSearch(); return; }
  if (q.length < 2) return;
  F.timer = setTimeout(() => search(q), SEARCH_DELAY_MS);
}

function clearSearch() {
  clearTimeout(F.timer);
  F.seq += 1;   // an answer still on its way is no longer wanted
  Object.assign(F, { q: '', results: null, searching: false, error: '', showAll: false });
  S.pick = null;
  rerender();
}

async function search(q) {
  clearTimeout(F.timer);
  if (q.length < 2) return;
  const seq = ++F.seq;
  F.searching = true;
  rerender();
  try {
    const r = await fetch(`/api/mcp/registry?q=${encodeURIComponent(q)}`, { cache: 'no-store' });
    const data = await r.json().catch(() => ({}));
    if (seq !== F.seq) return;
    if (!r.ok) throw new Error(errorText(data, t('settings.mcp_find_failed')));
    // the earlier answer stays until this one comes, so that the list does not blink at every letter
    F.results = { q, items: Array.isArray(data.items) ? data.items : [], more: Boolean(data.more) };
    F.error = '';
    F.showAll = false;
    if (S.pick && !F.results.items.some((i) => i.name === S.pick.item.name)) S.pick = null;
  } catch (err) {
    if (seq !== F.seq) return;
    F.error = err.message || t('settings.network_error');
  } finally {
    if (seq === F.seq) { F.searching = false; rerender(); }
  }
}

// sourceOf(item): how the box runs a registry server: a remote (Streamable HTTP first), or a package it can start; null when neither
export function sourceOf(item) {
  const remotes = item.remotes || [];
  const remote = remotes.find((r) => r.type === 'http') || remotes.find((r) => r.type === 'sse');
  if (remote) return { kind: 'remote', remote };
  for (const p of item.packages || []) {
    if (p.transport && p.transport !== 'stdio') continue;
    if (p.type === 'npm' || p.runtime === 'npx') return { kind: 'package', pkg: p, command: 'npx', args: ['-y', p.version ? `${p.id}@${p.version}` : p.id] };
    if (p.type === 'pypi' || p.runtime === 'uvx') return { kind: 'package', pkg: p, command: 'uvx', args: [p.version ? `${p.id}==${p.version}` : p.id] };
  }
  return null;
}

// inputsOf(source): what the person types before adding: the remote's headers that want a value (a secret, or one with no default),
// the package's environment variables the same way; each one a secret of the box when the registry says so
export function inputsOf(source) {
  const out = [];
  if (source.kind === 'remote') {
    for (const h of source.remote.headers || []) {
      const tmpl = /^(.*?)\{([A-Za-z0-9_]+)\}(.*)$/.exec(h.value || '');
      const fixed = h.value && !tmpl ? h.value : '';
      if (fixed && !h.isSecret) continue;
      if (!h.isSecret && !h.isRequired && !tmpl) continue;
      const prefix = tmpl ? tmpl[1] : (/^authorization$/i.test(h.name) ? 'Bearer ' : '');
      out.push({ id: `h:${h.name}`, where: 'header', name: h.name, key: secretKeyFor(tmpl ? tmpl[2] : h.name), prefix, suffix: tmpl ? tmpl[3] : '',
        secret: h.isSecret || /authorization|key|token|secret/i.test(h.name), required: h.isRequired !== false, hint: h.description || '' });
    }
  } else {
    for (const v of source.pkg.env || []) {
      if (!v.isSecret && (!v.isRequired || v.default)) continue;
      out.push({ id: `e:${v.name}`, where: 'env', name: v.name, key: secretKeyFor(v.name), prefix: '', suffix: '', secret: v.isSecret,
        required: v.isRequired, hint: v.description || '' });
    }
  }
  return out;
}

function uniqueName(base) {
  const taken = new Set((S.data?.servers || []).map((s) => s.name));
  let n = String(base || 'server').toLowerCase().replace(/[^a-z0-9_-]+/g, '-').replace(/^[-_]+|-+$/g, '').slice(0, 44) || 'server';
  if (!/^[a-z0-9]/.test(n)) n = `mcp-${n}`.slice(0, 44);
  let name = n;
  for (let i = 2; taken.has(name); i += 1) name = `${n}-${i}`;
  return name;
}

function isAdded(item) {
  const urls = new Set((item.remotes || []).map((r) => r.url));
  return (S.data?.servers || []).some((s) => (s.config && s.config.catalog === item.name) || (s.url && urls.has(s.url)));
}

function pick(item) {
  const source = sourceOf(item);
  if (!source) return;
  S.draft = null;
  const last = item.name.split('/').pop();
  S.pick = {
    item, source, name: uniqueName(last === 'mcp' || last === 'server' ? item.publisher.label : last), values: {},
    inputs: inputsOf(source), probe: null, agentsAll: true, agents: [], error: '', saving: false,
  };
  const p = S.pick;
  // a remote that asks for nothing in its headers: the box asks it how it signs in (an OAuth login, a key, or nothing)
  if (source.kind === 'remote' && !p.inputs.length) {
    p.probe = { state: 'checking' };
    post('/api/mcp/probe', { url: source.remote.url }).then((res) => {
      if (S.pick !== p) return;
      p.probe = res.ok ? { state: 'done', auth: res.data.auth, reach: res.data.reach } : { state: 'done', auth: 'unknown', reach: '' };
      if (p.probe.auth === 'token') {
        p.inputs = [{ id: 'h:Authorization', where: 'header', name: 'Authorization', key: secretKeyFor(`${p.name}_token`), prefix: 'Bearer ', suffix: '',
          secret: true, required: true, hint: '' }];
      }
      rerender();
    }).catch(() => { if (S.pick === p) { p.probe = { state: 'done', auth: 'unknown', reach: '' }; rerender(); } });
  }
  rerender();
  focusSoon(p.inputs.length ? `mcp-pick-${p.inputs[0].id}` : 'mcp-pick-name');
}

// specOfPick(pick): {config, secrets} of a registry server as the person filled it in; throws a message for the person
export function specOfPick(p) {
  const { item, source } = p;
  const config = { catalog: item.name };
  if (item.title) config.title = item.title;
  if (item.description) config.description = item.description;
  if (item.website) config.docs = item.website;
  const secrets = {};
  const rows = {};
  for (const i of p.inputs) {
    const v = String(p.values[i.id] || '').trim();
    if (!v) {
      if (i.required) throw new Error(t('settings.mcp_err_secret_value', { key: i.name }));
      continue;
    }
    if (i.secret) {
      secrets[i.key] = v;
      rows[i.name] = `${i.prefix}\${secret:${i.key}}${i.suffix}`;
    } else {
      rows[i.name] = `${i.prefix}${v}${i.suffix}`;
    }
  }
  if (source.kind === 'remote') {
    config.url = source.remote.url;
    if (source.remote.type === 'sse') config.transport = 'sse';
    for (const h of source.remote.headers || []) {
      if (h.value && !/\{[A-Za-z0-9_]+\}/.test(h.value) && !h.isSecret && !(h.name in rows)) rows[h.name] = h.value;
    }
    if (Object.keys(rows).length) config.headers = rows;
    if (p.probe && p.probe.auth === 'oauth') config.auth = { type: 'oauth' };
  } else {
    config.command = source.command;
    config.args = source.args;
    for (const v of source.pkg.env || []) if (v.default && !(v.name in rows) && !v.isSecret) rows[v.name] = v.default;
    if (Object.keys(rows).length) config.env = rows;
  }
  if (!p.agentsAll) config.agents = [...p.agents];
  return { config, secrets };
}

async function addPicked() {
  const p = S.pick;
  if (!p || p.saving) return;
  p.error = '';
  let spec;
  try {
    if (!NAME_RE.test(p.name)) throw new Error(t('settings.mcp_err_name'));
    if ((S.data?.servers || []).some((s) => s.name === p.name)) throw new Error(t('settings.mcp_err_name_taken', { name: p.name }));
    spec = specOfPick(p);
  } catch (err) {
    p.error = err.message;
    rerender();
    return;
  }
  const oauth = Boolean(spec.config.auth);
  let win = null;
  if (oauth) { try { win = window.open('', '_blank'); } catch (_) { win = null; } }
  p.saving = true;
  rerender();
  let res;
  try {
    res = await post('/api/mcp/servers', { name: p.name, config: spec.config, secrets: spec.secrets });
  } catch (err) {
    res = { ok: false, data: { message: err.message || t('settings.network_error') } };
  }
  p.saving = false;
  if (!res.ok) {
    if (win) win.close();
    p.error = errorText(res.data, t('settings.mcp_action_failed'));
    rerender();
    return;
  }
  S.pick = null;
  S.open.add(p.name);
  flashSettingsFeedback(t('settings.saved'));
  await loadMcp();
  revealServer(p.name);
  if (oauth) connect(p.name, win);
  else runTest(p.name);
}

function revealServer(name) {
  const node = document.querySelector(`[data-mcp="${CSS.escape(name)}"]`);
  if (node && dom.settingsBodyEl) scrollWithin(dom.settingsBodyEl, node);
}

function kindBadges(item, source) {
  const out = [];
  if (!source) out.push(el('span', { class: 's-badge muted', text: t('settings.mcp_res_cannot_run') }));
  else if (source.kind === 'remote') out.push(el('span', { class: 's-badge muted', text: t('settings.mcp_res_remote') }));
  else out.push(el('span', { class: 's-badge muted', text: t('settings.mcp_res_package', { type: source.pkg.type || source.command }) }));
  return out;
}

function verifiedBadge(item) {
  if (!item.verified) return null;
  const pub = item.publisher || {};
  return el('span', {
    class: 's-badge mcp-verified',
    title: pub.kind === 'github' ? t('settings.mcp_verified_title_github', { who: pub.who }) : t('settings.mcp_verified_title_domain', { who: pub.who }),
    text: `✓ ${pub.who}`,   // i18n-ok: a check mark and a domain or account name
  });
}

// titleOf(item): what to call a registry server: its title, else the last part of its name, else (a bare `mcp`) its publisher's
function titleOf(item) {
  if (item.title) return item.title;
  const last = item.name.split('/').pop();
  const label = (item.publisher && item.publisher.label) || last;
  return /^(mcp|server|mcp-server)$/i.test(last) ? label.charAt(0).toUpperCase() + label.slice(1) : last;
}

function renderResult(item) {
  const source = sourceOf(item);
  const picked = S.pick && S.pick.item.name === item.name;
  const added = isAdded(item);
  let right = null;
  if (added) right = el('span', { class: 's-badge ok', text: t('settings.mcp_added') });
  else if (!picked && source) {
    right = el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.mcp_add'),
      'aria-label': t('settings.mcp_add_named', { name: titleOf(item) }), onClick: () => pick(item) });
  }
  const row = el('div', { class: `s-row mcp-res${picked ? ' is-picked' : ''}` }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title' }, [
        el('span', { class: 'addon-name', text: titleOf(item) }),
        verifiedBadge(item),
        ...kindBadges(item, source),
      ]),
      el('div', { class: 's-row-key mcp-res-name', text: item.name }),
      item.description ? el('div', { class: 's-row-desc', text: item.description }) : null,
    ]),
    right,
  ]);
  return picked ? [row, renderPick()] : [row];
}

function renderPick() {
  const p = S.pick;
  const { item, source } = p;
  const parts = [];
  if (!item.verified) parts.push(el('div', { class: 's-note', 'data-tone': 'warn', text: t('settings.mcp_pick_unverified') }));
  parts.push(el('div', { class: 'mcp-field' }, [
    el('span', { class: 'mcp-label', text: source.kind === 'remote' ? t('settings.mcp_pick_connects') : t('settings.mcp_pick_runs') }),
    el('pre', { class: 'code-box mcp-where-box', text: source.kind === 'remote' ? source.remote.url : [source.command, ...source.args].join(' ') }),
  ]));
  if (p.probe && p.probe.state === 'checking') {
    parts.push(el('div', { class: 's-row-desc job-progress', role: 'status', text: t('settings.mcp_pick_checking') }));
  } else if (p.probe) {
    if (p.probe.auth === 'oauth') parts.push(el('div', { class: 's-row-desc', text: t('settings.mcp_pick_oauth', { name: titleOf(item) }) }));
    else if (p.probe.auth === 'none') parts.push(el('div', { class: 's-row-desc', text: t('settings.mcp_pick_none') }));
    else if (p.probe.reach && p.probe.reach !== 'open') {
      // i18n-keys: unresolved refused timeout unreachable
      parts.push(el('div', { class: 's-note', 'data-tone': 'warn', text: t('settings.mcp_pick_unreachable', { why: t(`settings.mcp_why_${p.probe.reach}`) }) }));
    }
  }
  for (const i of p.inputs) {
    const id = `mcp-pick-${i.id}`;
    parts.push(field(id, i.required ? i.name : t('settings.mcp_optional', { name: i.name }), el('input', {
      id, class: 's-input wide', type: i.secret ? 'password' : 'text', autocomplete: 'off', spellcheck: 'false', value: p.values[i.id] || '',
      onInput: (e) => { p.values[i.id] = e.target.value; },
      onKeydown: (e) => { if (e.key === 'Enter') { e.preventDefault(); addPicked(); } },
    }), i.hint || (i.secret ? t('settings.mcp_token_hint_short') : '')));
  }
  parts.push(field('mcp-pick-name', t('settings.mcp_name'), el('input', {
    id: 'mcp-pick-name', class: 's-input wide', type: 'text', autocomplete: 'off', spellcheck: 'false', maxlength: '48', value: p.name,
    onInput: (e) => { p.name = e.target.value.trim(); },
  }), t('settings.mcp_name_hint')));
  parts.push(renderAgentsPick(p));
  if (p.error) parts.push(el('div', { class: 's-note', 'data-tone': 'warn', role: 'alert', text: p.error }));
  const oauth = p.probe && p.probe.auth === 'oauth';
  parts.push(el('div', { class: 'addon-actions mcp-form-actions' }, [
    el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.cancel'), onClick: () => { S.pick = null; rerender(); } }),
    p.saving
      ? makeBusyBtn(t('settings.mcp_saving'), 'sbtn-primary')
      : el('button', { type: 'button', class: 'sbtn-primary', id: 'mcp-pick-add', disabled: p.probe && p.probe.state === 'checking' ? 'disabled' : null,
        text: oauth ? t('settings.mcp_pick_add_signin') : t('settings.mcp_add'), onClick: () => addPicked() }),
  ]));
  return el('div', { class: 's-row s-row-col mcp-pick' }, parts);
}

function chip(on, label, onClick, attrs = {}) {
  return el('button', { type: 'button', class: 'chip-btn chip-toggle', 'data-on': on ? '1' : '0', 'aria-pressed': String(Boolean(on)), onClick, ...attrs }, [
    el('span', { class: 'toggle-dot', 'aria-hidden': 'true' }),
    el('span', { text: label }),
  ]);
}

function renderFind() {
  const card = el('div', { class: 's-card mcp-find' });
  const hasQ = Boolean(F.q);
  const clearBtn = el('button', {
    id: 'mcp-search-clear',
    type: 'button',
    class: hasQ ? 'sbtn-ghost' : 'sbtn-ghost hidden',
    hidden: hasQ ? null : '',
    text: t('settings.mcp_clear_search'),
    onClick: () => {
      clearSearch();
      focusSoon('mcp-search');
    },
  });
  const input = el('input', {
    id: 'mcp-search', class: 's-input wide', type: 'search', value: F.q, autocomplete: 'off', spellcheck: 'false',
    placeholder: t('settings.mcp_search_placeholder'), 'aria-label': t('settings.mcp_search_aria'),
    onInput: (e) => {
      const show = Boolean(e.target.value);
      clearBtn.classList.toggle('hidden', !show);
      if (show) clearBtn.removeAttribute('hidden');
      else clearBtn.setAttribute('hidden', '');
      onSearchInput(e.target.value);
    },
    onKeydown: (e) => {
      if (e.key === 'Enter') { e.preventDefault(); search(F.q.trim()); }
      else if (e.key === 'Escape' && (F.q || F.results)) { e.preventDefault(); e.stopPropagation(); clearSearch(); focusSoon('mcp-search'); }
    },
  });
  card.appendChild(el('div', { class: 's-row mcp-search-row' }, [
    el('div', { class: 's-search-bar' }, [
      el('div', { style: { position: 'relative', flex: '1 1 180px', minWidth: '0', display: 'flex' } }, [
        input,
        F.searching ? el('span', { class: 's-spin mcp-spin', role: 'status', 'aria-label': t('settings.mcp_searching') }) : null,
      ]),
      clearBtn,
    ]),
  ]));
  if (F.error) card.appendChild(el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', 'data-tone': 'warn', role: 'alert', text: F.error })]));
  const res = F.results;
  if (res) {
    const usable = res.items.filter((i) => F.local || (i.remotes || []).length);
    const listed = F.verifiedOnly ? usable.filter((i) => i.verified) : usable;
    const hidden = usable.length - listed.length;
    const cap = F.showAll ? listed : listed.slice(0, RESULTS_SHOWN);
    card.appendChild(el('div', { class: 'mcp-filters' }, [
      el('span', { class: 's-row-desc', role: 'status', text: t('settings.mcp_find_count', { n: listed.length }) }),
      el('span', { class: 'mcp-chips' }, [
        chip(F.verifiedOnly, t('settings.mcp_filter_verified'), () => { F.verifiedOnly = !F.verifiedOnly; rerender(); }, { id: 'mcp-f-verified' }),
        chip(F.local, t('settings.mcp_filter_local'), () => { F.local = !F.local; rerender(); }, { id: 'mcp-f-local' }),
      ]),
    ]));
    for (const item of cap) card.append(...renderResult(item));
    if (!listed.length) {
      card.appendChild(el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', text: F.verifiedOnly
        ? t('settings.mcp_find_none_verified', { q: res.q }) : t('settings.mcp_find_none', { q: res.q }) })]));
    }
    if (listed.length > cap.length) {
      card.appendChild(el('button', { type: 'button', class: 'mcp-more', id: 'mcp-more', text: t('settings.mcp_find_more', { n: listed.length - cap.length }),
        onClick: () => { F.showAll = true; rerender(); } }));
    }
    if (hidden && F.verifiedOnly) {
      card.appendChild(el('button', { type: 'button', class: 'mcp-more', id: 'mcp-unverified', text: t('settings.mcp_find_unverified', { n: hidden }),
        onClick: () => { F.verifiedOnly = false; rerender(); } }));
    }
    if (res.more) card.appendChild(el('div', { class: 'mcp-find-foot' }, [el('span', { class: 's-row-desc', text: t('settings.mcp_find_registry_more') })]));
  }
  if (S.draft && S.draft.mode === 'add') {
    card.appendChild(el('div', { class: 's-row s-row-col mcp-custom' }, [renderForm()]));
  } else {
    card.appendChild(el('div', { class: 'mcp-find-foot' }, [
      el('span', { class: 's-row-desc', text: res ? t('settings.mcp_find_verified_note') : t('settings.mcp_find_custom_hint') }),
      el('button', { type: 'button', class: 'sbtn-ghost', id: 'mcp-custom', text: t('settings.mcp_custom_add'), onClick: openCustom }),
    ]));
  }
  return makeGroup(t('settings.mcp_find'), null, card);
}

// ---- Your servers -----------------------------------------------------------------------------------------------------------------
const DOT = { ready: 'done', needs_secret: 'stopped', needs_login: 'stopped', disabled: 'idle', invalid: 'error' };

function testFailed(s) {
  return Boolean(s.enabled && s.state === 'ready' && s.test && s.test.ok === false);
}

function hostOff(s) {
  return Boolean(s.enabled && isHost(s) && S.data && S.data.hostAccess === false);
}

function attention(s) {
  return s.enabled && (s.state === 'needs_secret' || s.state === 'needs_login' || s.state === 'invalid' || testFailed(s) || hostOff(s));
}

// lineOf(s): the row's one line: its state, or why its last test failed
function lineOf(s) {
  if (hostOff(s)) return { text: t('settings.mcp_line_host_off'), tone: 'warn' };
  if (testFailed(s)) {
    const when = s.test.at ? relativeTime(s.test.at) : '';
    const reach = s.test.reach;
    // i18n-keys: refused timeout unresolved unreachable
    if (reach && reach !== 'open') return { text: t(`settings.mcp_line_${reach}`, { when }), tone: 'warn' };
    return { text: t('settings.mcp_test_summary_failed', { error: s.test.error || '?', when }), tone: 'warn' };
  }
  if (s.state === 'invalid') return { text: t('settings.mcp_state_invalid', { problem: s.problem || '?' }), tone: 'error' };
  if (s.state === 'needs_login' && s.oauth && s.oauth.state === 'expired') return { text: t('settings.mcp_state_expired'), tone: 'warn' };
  // i18n-keys: ready needs_secret needs_login disabled
  const text = t(`settings.mcp_state_${s.state}`);
  return { text, tone: s.state === 'ready' ? 'ok' : s.state === 'disabled' ? '' : 'warn' };
}

function kindLabel(s) {
  if (isHost(s)) return t('settings.mcp_kind_host_badge');
  // i18n-keys: stdio http sse
  return t(`settings.mcp_kind_${s.kind}`);
}

function agentsText(s) {
  if (!Array.isArray(s.agents)) return t('settings.mcp_all_agents');
  if (s.agents.length === 0) return t('settings.mcp_no_agents');
  return s.agents.map((a) => agentLabel(a)).join(', ');
}

function testSummary(s) {
  const tr = s.test;
  if (!tr) return t('settings.mcp_never_tested');
  const when = tr.at ? relativeTime(tr.at) : '';
  if (!tr.ok) return t('settings.mcp_test_summary_failed', { error: tr.error || '?', when });
  return t('settings.mcp_test_summary', { n: (tr.tools || []).length, ms: tr.ms ?? '?', when });
}

function toggleOpen(name) {
  if (S.open.has(name)) S.open.delete(name); else S.open.add(name);
  rerender();
}

// reachNote(s): why the box could not reach a server at its last test, and what to do about it
function reachNote(s) {
  if (hostOff(s)) return hostAccessNote();
  if (!testFailed(s) || !s.test.reach || s.test.reach === 'open') return null;
  const where = s.url.replace(/^https?:\/\//, '');
  const host = isHost(s) ? '_host' : '';
  if (host && s.test.reach === 'unresolved') return hostAccessNote();
  // i18n-keys: refused timeout unresolved unreachable refused_host timeout_host unreachable_host
  return el('div', { class: 's-note', 'data-tone': 'warn', role: 'note', text: t(`settings.mcp_reach_${s.test.reach}${host}`, { where }) });
}

function quickAction(s) {
  if (S.busy.get(s.name)) return null;
  if (s.enabled && s.state === 'needs_login' && s.auth === 'oauth') {
    return el('button', { type: 'button', class: 'sbtn-primary', text: t('settings.mcp_connect'),
      onClick: (e) => { e.stopPropagation(); connect(s.name); } });
  }
  if (s.enabled && s.state === 'needs_secret') {
    const first = (s.secrets || []).find((x) => !x.set);
    return el('button', { type: 'button', class: 'sbtn-ghost mcp-attn-btn', text: t('settings.mcp_set_secret'),
      onClick: (e) => { e.stopPropagation(); S.open.add(s.name); rerender(); if (first) focusSoon(`mcp-secret-${s.name}-${first.key}`); } });
  }
  if (testFailed(s) || hostOff(s)) {
    return el('button', { type: 'button', class: 'sbtn-ghost mcp-attn-btn', text: t('settings.mcp_test_again'),
      onClick: (e) => { e.stopPropagation(); runTest(s.name); } });
  }
  return null;
}

function renderServer(s) {
  const busy = S.busy.get(s.name);
  const open = S.open.has(s.name) || Boolean(S.draft && S.draft.mode === 'edit' && S.draft.name === s.name);
  const line = lineOf(s);
  const bodyId = `mcp-body-${s.name}`;
  const sw = makeSwitch(s.enabled, t('settings.mcp_enable_aria', { name: s.name }), (next) => {
    if (!S.busy.has(s.name)) act(s.name, next ? 'enable' : 'disable');
  });
  sw.addEventListener('click', (e) => e.stopPropagation());
  if (busy) sw.setAttribute('disabled', 'disabled');
  const chev = el('button', {
    type: 'button', class: 'sbtn-ghost s-quiet mcp-chev', 'aria-expanded': String(open), 'aria-controls': bodyId,
    'aria-label': t('settings.mcp_details_aria', { name: s.title || s.name }),
    onClick: (e) => { e.stopPropagation(); toggleOpen(s.name); },
  }, [glyph(open)]);
  const dotState = attention(s) && s.state !== 'invalid' ? 'stopped' : (DOT[s.state] || 'idle');
  const quick = quickAction(s);
  const head = el('div', { class: 'mcp-srv-head', onClick: () => toggleOpen(s.name) }, [
    el('span', { class: 'status-dot', 'data-state': dotState, 'aria-hidden': 'true' }),
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title' }, [
        el('span', { class: 'addon-name', text: s.title || s.name }),
        s.title && s.title !== s.name ? el('span', { class: 's-row-key', text: s.name }) : null,
        el('span', { class: 's-badge muted', text: kindLabel(s) }),
        s.source !== 'user' ? el('span', { class: 's-badge muted', text: t('settings.mcp_builtin') }) : null,
      ]),
      el('div', { class: 's-row-desc mcp-line' }, [
        el('span', { class: 'mcp-line-state', 'data-tone': busy ? null : line.tone || null, text: busy ? t(`settings.mcp_busy_${busy}`) : line.text }),
        el('span', { class: 'mcp-line-meta', text: ` · ${agentsText(s)}` }),   // i18n-ok: a separator
      ]),
    ]),
    quick ? el('div', { class: 'mcp-srv-quick', onClick: (e) => e.stopPropagation() }, [quick]) : null,
    sw,
    chev,
  ]);
  const row = el('div', { class: `mcp-srv${open ? ' is-open' : ''}${busy ? ' is-working' : ''}`, 'data-mcp': s.name }, [head]);
  if (open) row.appendChild(renderServerBody(s, bodyId));
  return row;
}

function renderServerBody(s, bodyId) {
  if (S.draft && S.draft.mode === 'edit' && S.draft.name === s.name) {
    return el('div', { class: 'mcp-srv-body', id: bodyId }, [renderForm()]);
  }
  const busy = S.busy.get(s.name);
  const msg = S.messages.get(s.name);
  const where = s.kind === 'stdio' ? [s.command, ...(s.args || [])].join(' ') : s.url || '';
  const tools = s.test && s.test.ok ? s.test.tools || [] : [];
  const toolsExpanded = S.toolsOpen.has(s.name);
  const visibleTools = toolsExpanded || tools.length <= TOOLS_SHOWN ? tools : tools.slice(0, TOOLS_SHOWN);
  const dl = el('dl', { class: 'mcp-dl' }, [
    el('dt', { text: s.kind === 'stdio' ? t('settings.mcp_command') : t('settings.mcp_url') }),
    el('dd', { class: 'mcp-where', title: where, text: where }),
    s.description ? el('dt', { text: t('settings.mcp_d_about') }) : null,
    s.description ? el('dd', { text: s.description }) : null,
    el('dt', { text: t('settings.mcp_agents_label') }),
    el('dd', { text: agentsText(s) }),
    el('dt', { text: t('settings.mcp_d_last_test') }),
    el('dd', { text: testSummary(s) }),
    tools.length ? el('dt', { text: t('settings.mcp_tools', { n: tools.length }) }) : null,
    tools.length ? el('dd', {}, [
      el('ul', { class: 'mcp-tools' }, visibleTools.map((tool) => el('li', { title: tool.description || '' }, [el('code', { text: tool.name })]))),
      tools.length > TOOLS_SHOWN ? el('button', {
        type: 'button',
        class: 'sbtn-ghost s-quiet',
        style: { marginTop: '6px' },
        'aria-expanded': String(toolsExpanded),
        text: toolsExpanded ? t('settings.mcp_show_less') : t('settings.mcp_show_all', { n: tools.length }),
        onClick: () => {
          if (toolsExpanded) S.toolsOpen.delete(s.name);
          else S.toolsOpen.add(s.name);
          rerender();
        },
      }) : null,
    ]) : null,
  ]);
  const body = el('div', { class: 'mcp-srv-body', id: bodyId }, [dl]);

  // a missing secret: one field per key, typed here and sent once
  const missing = (s.secrets || []).filter((x) => !x.set);
  if (missing.length && s.enabled) {
    body.appendChild(el('div', { class: 'mcp-secrets' }, missing.map((x) => {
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
  const note = reachNote(s);
  if (note) body.appendChild(note);
  if (S.blocked.has(s.name)) {
    body.appendChild(el('div', { class: 's-note', 'data-tone': 'warn', role: 'status' }, [
      el('span', { text: t('settings.mcp_popup_blocked') }),
      el('a', { href: S.blocked.get(s.name), target: '_blank', rel: 'noopener', class: 'sbtn-ghost', text: t('settings.mcp_open_authorization') }),
    ]));
  }
  if (msg) body.appendChild(el('div', { class: 's-note', 'data-tone': msg.tone || null, role: 'status', text: msg.text }));
  if (s.warnings && s.warnings.length) body.appendChild(el('div', { class: 's-note', 'data-tone': 'warn', text: s.warnings.join(' · ') }));

  const left = [];
  const right = [];
  if (busy) {
    right.push(makeBusyBtn(t(`settings.mcp_busy_${busy}`)));
  } else {
    if (s.removable) left.push(armedButton(`remove:${s.name}`, t('settings.mcp_remove'), () => { S.open.delete(s.name); S.toolsOpen.delete(s.name); act(s.name, 'remove'); }));
    if (s.auth === 'oauth' && s.enabled && s.state !== 'invalid' && s.state !== 'needs_secret') {
      const connected = s.oauth && s.oauth.state === 'connected';
      if (connected) {
        right.push(armedButton(`logout:${s.name}`, t('settings.mcp_disconnect'), () => act(s.name, 'logout', {}, { done: t('settings.mcp_disconnected_msg') })));
        right.push(el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.mcp_reconnect'), onClick: () => connect(s.name) }));
      }
    }
    if (s.enabled && s.state !== 'invalid') right.push(el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.mcp_test'), onClick: () => runTest(s.name) }));
    right.push(el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.mcp_edit'), onClick: () => openEditor(s) }));
  }
  body.appendChild(el('div', { class: 'mcp-srv-actions' }, [
    el('div', { class: 'addon-actions mcp-actions-left' }, left),
    el('div', { class: 'addon-actions' }, right),
  ]));
  return body;
}

function renderServers() {
  const servers = S.data.servers;
  const ready = servers.filter((s) => s.enabled && s.state === 'ready' && !testFailed(s) && !hostOff(s)).length;
  const attn = servers.filter(attention);
  const off = servers.filter((s) => !s.enabled);
  if (S.filter === 'attention' && !attn.length) S.filter = 'all';
  if (S.filter === 'off' && !off.length) S.filter = 'all';
  const filters = attn.length || off.length ? el('div', { class: 'mcp-group-filters mcp-chips' }, [
    chip(S.filter === 'all', t('settings.mcp_filter_all', { n: servers.length }), () => { S.filter = 'all'; rerender(); }),
    attn.length ? chip(S.filter === 'attention', t('settings.mcp_filter_attention', { n: attn.length }), () => { S.filter = 'attention'; rerender(); }) : null,
    off.length ? chip(S.filter === 'off', t('settings.mcp_filter_off', { n: off.length }), () => { S.filter = 'off'; rerender(); }) : null,
  ]) : null;
  const head = el('div', { class: 's-group-head mcp-group-head' }, [
    el('div', { class: 'mcp-group-top' }, [
      el('span', { class: 's-group-label', text: t('settings.mcp_your_servers') }),
      el('span', { class: `s-badge ${ready ? 'ok' : 'muted'}`, text: t('settings.mcp_ready_count', { n: ready, total: servers.length }) }),
    ]),
    filters,
  ]);
  // the ones that need something first, then the others in the box's order
  let list = [...attn, ...servers.filter((s) => !attention(s))];
  if (S.filter === 'attention') list = attn;
  else if (S.filter === 'off') list = off;
  const card = servers.length
    ? el('div', { class: 's-card mcp-list' }, list.map(renderServer))
    : el('div', { class: 's-card' }, [el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', text: t('settings.mcp_empty') })])]);
  return el('section', { class: 's-group' }, [head, card]);
}

// ---- the custom server and edit form -----------------------------------------------------------------------------------------------
function blankDraft() {
  return {
    mode: 'add', name: '', catalog: '', title: '', docs: '', description: '', kind: 'remote', url: '', hostPort: '', hostPath: '/mcp',
    transport: 'http', command: '', args: '', lazy: false, auth: 'none', tokenHeader: 'Authorization', tokenPrefix: 'Bearer ',
    tokenKey: 'TOKEN', tokenValue: '', tokenOptional: false, tokenSet: false, tokenHint: '', scopes: '', clientId: '',
    rows: [], agentsAll: true, agents: [], builtin: false, error: '', saving: false,
  };
}

function openCustom() {
  S.pick = null;
  S.draft = blankDraft();
  rerender();
  focusSoon('mcp-f-kind-remote');
}

function openEditor(s) {
  S.pick = null;
  const d = blankDraft();
  const c = s.config || {};
  const host = hostParts(c.url);
  Object.assign(d, {
    mode: 'edit', name: s.name, title: c.title || '', docs: c.docs || '', catalog: c.catalog || '',
    description: c.description || '', kind: s.kind === 'stdio' ? 'local' : host ? 'host' : 'remote', url: c.url || '',
    hostPort: host ? host.port : '', hostPath: host ? host.path : '/mcp', transport: c.transport || 'http',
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
  S.open.add(s.name);
  rerender();
  focusSoon(d.builtin ? 'mcp-f-agents-all' : d.kind === 'host' ? 'mcp-f-port' : d.kind === 'local' ? 'mcp-f-command' : 'mcp-f-url');
}

// hostUrl(draft): the address the agents reach a server on this computer at
export function hostUrl(d) {
  const path = String(d.hostPath || '').trim() || '/';
  return `http://${HOST}:${String(d.hostPort || '').trim()}${path.startsWith('/') ? path : `/${path}`}`;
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
  if (d.kind === 'remote' || d.kind === 'host') {
    let url;
    if (d.kind === 'host') {
      const port = Number(String(d.hostPort || '').trim());
      if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error(t('settings.mcp_err_port'));
      url = hostUrl(d);
    } else {
      url = String(d.url || '').trim();
      if (!/^https?:\/\/[^\s/]+/.test(url)) throw new Error(t('settings.mcp_err_url'));
    }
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
    if (d.auth === 'oauth' && d.kind === 'remote') {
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
  S.open.add(d.name);
  S.messages.set(d.name, {
    tone: 'ok',
    text: server.state === 'needs_login' ? t('settings.mcp_saved_connect') : t('settings.mcp_saved'),
  });
  flashSettingsFeedback(t('settings.saved'));
  await loadMcp();
  revealServer(d.name);
  // a server just added on this computer or on the internet: a first test says at once whether the box reaches it
  if (d.mode === 'add' && d.kind !== 'local' && server.state !== 'needs_login') runTest(d.name);
}

function field(id, label, control, hint = '') {
  return el('div', { class: 'mcp-field' }, [
    el('label', { for: id, class: 'mcp-label', text: label }),
    control,
    hint ? el('div', { class: 's-row-desc', text: hint }) : null,
  ]);
}

function input(id, key, attrs = {}, after = null) {
  const d = S.draft;
  return el('input', {
    id, class: 's-input wide', type: 'text', value: d[key] ?? '', autocomplete: 'off', spellcheck: 'false', ...attrs,
    onInput: (e) => { d[key] = e.target.value; if (after) after(e); },
  });
}

function seg(labelId, options, current, choose) {
  return el('div', { class: 's-seg', role: 'radiogroup', 'aria-labelledby': labelId }, options.map((o) => el('button', {
    type: 'button', role: 'radio', class: `s-seg-btn${current === o.id ? ' active' : ''}`, 'aria-checked': String(current === o.id),
    id: `${labelId}-${o.id}`, text: o.label,
    onClick: () => { choose(o.id); rerender(); focusSoon(`${labelId}-${o.id}`); },
  })));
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
      type: 'button', class: 'sbtn-ghost mcp-row-add', text: local ? t('settings.mcp_env_add') : t('settings.mcp_header_add'),
      onClick: () => { d.rows.push({ k: '', v: '', secret: false }); rerender(); focusSoon(`mcp-row-k-${d.rows.length - 1}`); },
    }),
  ]);
}

function renderHostFields(d, parts) {
  const urlBox = el('pre', { class: 'code-box mcp-where-box', id: 'mcp-f-host-url', text: hostUrl(d) });
  const sync = () => { urlBox.textContent = hostUrl(d); };
  parts.push(el('div', { class: 'mcp-kv mcp-host-fields' }, [
    field('mcp-f-port', t('settings.mcp_host_port'), input('mcp-f-port', 'hostPort', { inputmode: 'numeric', placeholder: '3845', maxlength: '5' }, sync)),
    field('mcp-f-path', t('settings.mcp_host_path'), input('mcp-f-path', 'hostPath', { placeholder: '/mcp' }, sync)),
  ]));
  parts.push(el('div', { class: 'mcp-field' }, [
    el('span', { class: 'mcp-label', text: t('settings.mcp_host_reach_at') }),
    urlBox,
    el('div', { class: 's-row-desc', text: t('settings.mcp_host_hint') }),
  ]));
  parts.push(S.data && S.data.hostAccess === false ? hostAccessNote()
    : el('div', { class: 's-row-desc', 'data-tone': 'ok', text: t('settings.mcp_host_on') }));
}

function renderForm() {
  const d = S.draft;
  const parts = [];
  const heading = d.mode === 'add' ? t('settings.mcp_add_custom') : t('settings.mcp_edit_named', { name: d.name });
  parts.push(el('div', { class: 's-row-title', text: heading }));
  if (d.docs) parts.push(el('a', { class: 's-row-desc', href: d.docs, target: '_blank', rel: 'noopener', text: t('settings.mcp_docs') }));
  if (d.builtin) {
    parts.push(el('div', { class: 's-row-desc', text: t('settings.mcp_builtin_edit') }));
    parts.push(renderAgentsPick(d));
  } else {
    if (!d.catalog) {
      parts.push(el('div', { class: 'mcp-field' }, [
        el('span', { class: 'mcp-label', id: 'mcp-f-kind', text: t('settings.mcp_kind') }),
        seg('mcp-f-kind', [
          { id: 'remote', label: t('settings.mcp_kind_remote') },
          { id: 'host', label: t('settings.mcp_kind_host') },
          { id: 'local', label: t('settings.mcp_kind_local') },
        ], d.kind, (v) => {
          d.kind = v;
          if (v === 'local' && d.auth !== 'none') d.auth = 'none';
          if (v === 'host' && d.auth === 'oauth') d.auth = 'none';
        }),
      ]));
    }
    if (d.mode === 'add') {
      parts.push(field('mcp-f-name', t('settings.mcp_name'), input('mcp-f-name', 'name', { placeholder: d.kind === 'host' ? 'figma-desktop' : 'my-server', maxlength: '48' }),
        t('settings.mcp_name_hint')));
    }
    if (d.kind === 'remote' || d.kind === 'host') {
      if (d.kind === 'host') renderHostFields(d, parts);
      else parts.push(field('mcp-f-url', t('settings.mcp_url'), input('mcp-f-url', 'url', { type: 'url', placeholder: 'https://example.com/mcp' })));
      if (!d.catalog) {
        parts.push(el('div', { class: 'mcp-field' }, [
          el('span', { class: 'mcp-label', id: 'mcp-f-transport', text: t('settings.mcp_transport') }),
          seg('mcp-f-transport', [{ id: 'http', label: t('settings.mcp_transport_http') }, { id: 'sse', label: t('settings.mcp_transport_sse') }], d.transport, (v) => { d.transport = v; }),
        ]));
      }
      const auths = [{ id: 'none', label: t('settings.mcp_auth_none') }, { id: 'token', label: t('settings.mcp_auth_token') }];
      if (d.kind === 'remote') auths.push({ id: 'oauth', label: 'OAuth' });   // i18n-ok: a protocol's name
      parts.push(el('div', { class: 'mcp-field' }, [
        el('span', { class: 'mcp-label', id: 'mcp-f-auth', text: t('settings.mcp_auth') }),
        seg('mcp-f-auth', auths, d.auth, (v) => { d.auth = v; }),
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
      parts.push(field('mcp-f-command', t('settings.mcp_command'), input('mcp-f-command', 'command', { placeholder: 'npx -y @scope/some-mcp' }), t('settings.mcp_command_hint')));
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
  parts.push(el('div', { class: 'addon-actions mcp-form-actions' }, [
    el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.cancel'), onClick: () => { S.draft = null; rerender(); } }),
    d.saving ? makeBusyBtn(t('settings.mcp_saving'), 'sbtn-primary') : el('button', { type: 'submit', class: 'sbtn-primary', text: d.mode === 'add' ? t('settings.mcp_add') : t('settings.mcp_save') }),
  ]));
  return el('form', {
    class: 'mcp-editor',
    onSubmit: (e) => { e.preventDefault(); saveDraft(); },
  }, parts);
}

// ---- the section -----------------------------------------------------------------------------------------------------------------
export function renderMcpSection() {
  const frag = document.createDocumentFragment();
  if (!S.data) {
    if (S.error) {
      frag.appendChild(el('div', { class: 's-note', 'data-tone': 'warn', role: 'alert' }, [
        el('span', { text: S.error }),
        el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.mcp_retry'), onClick: () => loadMcp() }),
      ]));
    } else {
      frag.appendChild(makeSkeleton(t('settings.mcp_loading'), [1, 3]));
      if (!S.loading) loadMcp();
    }
    return frag;
  }
  if (S.error) frag.appendChild(el('div', { class: 's-note', 'data-tone': 'warn', role: 'status', text: S.error }));
  frag.appendChild(renderFind());
  frag.appendChild(renderServers());
  frag.appendChild(el('div', { class: 's-note mcp-foot', role: 'note' }, [
    el('span', { text: t('settings.mcp_foot') }),
  ]));
  return frag;
}
