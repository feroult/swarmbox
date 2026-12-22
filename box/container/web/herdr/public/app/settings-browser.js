// Settings > Browser (docs/browser.md): the browser the agents' chrome-devtools MCP server drives.
// - Mode: isolated (each agent session starts its own invisible Chromium) or shared (one Chromium for the whole box, which the Browser
//   page shows); a change runs `swarmbox-mcp sync`, which takes a while, so the control waits with a spinner.
// - The shared browser: its state with Open (the Browser page in the side panel), Start and Stop; how long it waits with nobody
//   connected before it stops; whether it keeps cookies and logins between starts (a kept profile, from the next start: the page says
//   so while the running one has the other).
// - The remote browser of the host (BROWSER_URL): a creation setting of the box, staged in the host bar like the others.
// State and changes: GET /api/browser, POST /api/browser/{mode,start,stop,settings} (routes-browser.mjs). While the section is on
// screen the state is read again every few seconds: the browser starts and stops on its own (an agent's first call, the idle stop).

import { boxFetch } from './box-call.js';
import { state, actions } from './state.js';
import { t, errorText } from './i18n.js';
import {
  el, closeSettings, currentHostField, effectiveHostValue, flashSettingsFeedback, makeBusyBtn, makeGroup, makeHostInputRow,
  makeSettingRow, makeSkeleton, makeSwitch, renderSettingsBody, segRadios,
} from './settings.js';
import { backgroundFetch } from './background.js';

const S = { data: null, error: '', loading: false, busy: '', timer: null };   // busy: mode, start, stop, idle or profile
const IDLE_CHOICES = [5, 10, 30, 60, 0];
const POLL_MS = 5000;
const shown = () => state.settingsOpen && state.settingsSection === 'browser';
const rerender = () => { if (shown()) renderSettingsBody(); };

export const browserBusy = () => Boolean(S.busy);

async function call(url, body, { background = false } = {}) {
  const init = body === undefined ? { cache: 'no-store' }
    : { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) };
  const r = await (background ? backgroundFetch(url, init) : boxFetch(url, init));
  const data = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(errorText(data, t('settings.browser_failed')));
  return data;
}

const SCOPE_META = {
  live: { cls: 's-badge s-scope s-scope-live', key: 'settings.scope_live' },
  host: { cls: 's-badge s-scope s-scope-host', key: 'settings.scope_host' },
};
const scopeBadge = (kind) => el('span', { class: SCOPE_META[kind].cls, text: t(SCOPE_META[kind].key) });

// { background: true }: the poll's read (a timer's, background.js), whose failure keeps what shows, without an error
export async function loadBrowser({ background = false } = {}) {
  clearTimeout(S.timer);
  S.timer = null;
  if (S.loading) return;
  S.loading = true;
  let changed = !background;
  try {
    const prev = S.data ? JSON.stringify(S.data) : null;
    const nextData = await call('/api/browser', undefined, { background });
    if (background && prev === JSON.stringify(nextData) && !S.error) changed = false;
    else changed = true;
    S.data = nextData;
    S.error = '';
  } catch (err) {
    if (!background || !S.data) {
      const nextErr = err.message || String(err);
      if (nextErr !== S.error) changed = true;
      S.error = nextErr;
    }
  }
  S.loading = false;
  if (changed) rerender();
  if (shown()) S.timer = setTimeout(() => { S.timer = null; if (shown() && !S.busy) loadBrowser({ background: true }); }, POLL_MS);
}

async function act(what, url, body, okText) {
  if (S.busy) return;
  S.busy = what;
  rerender();
  try {
    const d = await call(url, body);
    if (S.data && d && typeof d === 'object' && 'running' in d) S.data = { ...S.data, ...d };
    if (okText) flashSettingsFeedback(okText);
  } catch (err) {
    flashSettingsFeedback(err.message || t('settings.browser_failed'), 'warn');
  }
  S.busy = '';
  await loadBrowser();
}

const setMode = (mode) => act('mode', '/api/browser/mode', { mode }, t('settings.browser_mode_saved'));
const setIdle = (n) => act('idle', '/api/browser/settings', { idleMinutes: n }, t('settings.saved'));
const setProfile = (p) => act('profile', '/api/browser/settings', { profile: p }, t('settings.saved'));

function openPage() {
  closeSettings();
  if (typeof actions.openPanel !== 'function' || !actions.openPanel('browser')) window.open('/browser', '_blank', 'noopener');
}

function idleLabel(n) {
  return n ? t('settings.browser_idle_minutes', { n }) : t('settings.browser_idle_never');
}

function renderMode(d) {
  const control = S.busy === 'mode'
    ? makeBusyBtn(t('settings.browser_mode_saving'))
    : segRadios('s-seg-browser-mode', [
      { id: 'isolated', label: t('settings.browser_mode_isolated') },
      { id: 'shared', label: t('settings.browser_mode_shared') },
    ], d.mode, setMode);
  const card = el('div', { class: 's-card' }, [
    el('div', { class: 's-row' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title', id: 's-seg-browser-mode', text: t('settings.browser_mode_title') }),
        el('div', { class: 's-row-desc', text: t(d.mode === 'shared' ? 'settings.browser_mode_shared_desc' : 'settings.browser_mode_isolated_desc') }),
      ]),
      control,
    ]),
  ]);
  if (d.remote) card.appendChild(el('div', { class: 's-note', 'data-tone': 'warn', role: 'note', text: t('settings.browser_remote_wins', { url: d.remote }) }));
  return makeGroup(t('settings.browser_group_mode'), scopeBadge('live'), card);
}

function renderShared(d) {
  const busy = Boolean(S.busy);
  const parts = [];
  if (d.running) {
    parts.push(t('settings.browser_mem', { n: Math.round((Number(d.rssKB) || 0) / 1024) }));
    parts.push(t('settings.browser_tabs', { n: Array.isArray(d.tabs) ? d.tabs.length : 0 }));
    parts.push(t('settings.browser_connections', { n: Number(d.connections) || 0 }));
  }
  const toggle = S.busy === 'start' || S.busy === 'stop'
    ? makeBusyBtn(t(S.busy === 'start' ? 'settings.browser_starting' : 'settings.browser_stopping'))
    : el('button', {
      type: 'button', id: 'browser-toggle', class: 'sbtn-ghost', disabled: busy ? 'disabled' : null,
      text: t(d.running ? 'settings.browser_stop' : 'settings.browser_start'),
      onClick: () => (d.running ? act('stop', '/api/browser/stop', {}) : act('start', '/api/browser/start', {})),
    });
  const stateRow = el('div', { class: 's-row' }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title' }, [
        el('span', { text: t('settings.browser_state_title') }),
        el('span', { class: `s-badge ${d.running ? 'ok' : 'muted'}`, text: t(d.running ? 'settings.browser_running' : 'settings.browser_stopped') }),
      ]),
      el('div', { class: 's-row-desc', id: 'browser-state', text: d.running ? parts.join(' · ') : t('settings.browser_stopped_desc') }),
    ]),
    el('div', { class: 's-row-actions' }, [
      el('button', { type: 'button', id: 'browser-open', class: 'sbtn-primary', text: t('settings.browser_open'), onClick: openPage }),
      toggle,
    ]),
  ]);

  const idleNow = Number(d.idleMinutes) || 0;
  const choices = IDLE_CHOICES.includes(idleNow) ? IDLE_CHOICES : [...IDLE_CHOICES, idleNow].sort((a, b) => (a || 1e9) - (b || 1e9));
  const idleSel = el('select', {
    id: 'browser-idle', class: 's-select', 'aria-label': t('settings.browser_idle_title'), disabled: busy ? 'disabled' : null,
    onChange: (e) => setIdle(Number(e.target.value)),
  }, choices.map((n) => {
    const opt = el('option', { value: String(n), text: idleLabel(n) });
    if (n === idleNow) opt.selected = true;
    return opt;
  }));

  const kept = d.profile === 'kept';
  const keepSw = S.busy === 'profile' ? makeBusyBtn(t('settings.browser_saving'))
    : makeSwitch(kept, t('settings.browser_keep_title'), (next) => setProfile(next ? 'kept' : 'fresh'));
  keepSw.id = 'browser-keep';
  if (busy && S.busy !== 'profile') keepSw.disabled = true;

  const card = el('div', { class: 's-card' }, [
    stateRow,
    makeSettingRow({ title: t('settings.browser_idle_title'), desc: t('settings.browser_idle_desc'), control: idleSel }),
    makeSettingRow({ title: t('settings.browser_keep_title'), desc: t('settings.browser_keep_desc'), control: keepSw }),
  ]);
  if (d.running && d.runningProfile && d.runningProfile !== d.profile) {
    card.appendChild(el('div', { class: 's-note', role: 'note', id: 'browser-restart-note',
      text: t(kept ? 'settings.browser_keep_next_start' : 'settings.browser_fresh_next_start') }));
  }
  return makeGroup(t('settings.browser_group_shared'), scopeBadge('live'), card);
}

function renderRemote() {
  const staged = Boolean(state.pendingBoxSettings && state.pendingBoxSettings.has('BROWSER_URL'));
  const cur = effectiveHostValue('box', 'BROWSER_URL');
  const field = currentHostField('box', 'BROWSER_URL');
  const open = Boolean(staged || cur || field.custom || (S.data && S.data.remote));
  const card = el('div', { class: 's-card' }, [
    makeHostInputRow('box', 'BROWSER_URL', {
      title: t('settings.field_box_browser_url_title'),
      desc: t('settings.field_box_browser_url_desc'),
      placeholder: 'http://host.containers.internal:9222',
      wide: true,
    }),
  ]);
  return el('details', { class: 's-adv', open: open ? '' : null }, [
    el('summary', { class: 's-adv-summary' }, [
      el('span', { text: t('settings.advanced_title') }),
      scopeBadge('live'),
    ]),
    el('div', { class: 's-adv-body' }, [card]),
  ]);
}

export function renderBrowserSection() {
  const frag = document.createDocumentFragment();
  if (!S.data) {
    if (S.error) {
      frag.appendChild(el('div', { class: 's-note', 'data-tone': 'warn', role: 'alert' }, [
        el('span', { text: S.error }),
        el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.browser_retry'), onClick: () => loadBrowser() }),
      ]));
    } else {
      frag.appendChild(makeSkeleton(t('settings.browser_loading'), [1, 3]));
      if (!S.loading) loadBrowser();
    }
    if (state.boxConfig) frag.appendChild(renderRemote());
    return frag;
  }
  frag.appendChild(renderMode(S.data));
  if (S.data.mode === 'shared') frag.appendChild(renderShared(S.data));
  if (state.boxConfig) frag.appendChild(renderRemote());
  return frag;
}
