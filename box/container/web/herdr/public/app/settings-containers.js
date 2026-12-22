// Settings > Containers (docs/nested-podman.md, "Freeing space"): what the nested Podman of the box holds (`swarmbox-podman status
// --json`): the space of its images, containers and volumes, and freeing it: a prune of one kind (a second click), or removing one
// image, container or volume. Each runs as THE job of the containers (jobs.mjs key `containers`). Nothing that runs or is in use is
// offered, and the box refuses it too: swarmbox-podman prunes only what Podman calls unused and never forces a removal.

import { boxFetch } from './box-call.js';
import { state } from './state.js';
import { t, errorText, locale, relativeTime } from './i18n.js';
import { followJob, startJob } from './jobs.js';
import {
  el, flashSettingsFeedback, makeBusyBtn, makeGroup, makeSkeleton, renderSettingsBody, segRadios,
} from './settings.js';

export const CONTAINERS_JOB = 'containers';
const PRUNES = ['stopped', 'dangling', 'unused', 'volumes'];
const LIST_TABS = ['containers', 'images', 'volumes'];
const LIST_SHOWN = 12;   // rows of a list before "Show all"
const armed = new Map();   // `prune:<what>` or `<kind>:<name>` -> timer: every removal asks for a second click
let activeListTab = 'containers';
const shown = () => state.settingsOpen && state.settingsSection === 'containers';
const rerender = () => { if (shown()) renderSettingsBody(); };
const jobLine = (job) => ((job && job.progress) || '').replace(/^swarmbox-podman: /, '');

// 6.6 GB, 780 kB: decimal units, as Podman prints them
export function fmtBytes(b) {
  let n = Number(b) || 0;
  const units = ['B', 'kB', 'MB', 'GB', 'TB'];
  let i = 0;
  while (n >= 1000 && i < units.length - 1) { n /= 1000; i += 1; }
  const digits = i === 0 ? 0 : 1;
  return `${n.toLocaleString(locale(), { minimumFractionDigits: digits, maximumFractionDigits: digits })} ${units[i]}`;
}

export async function loadContainers() {
  try {
    const r = await boxFetch('/api/containers', { cache: 'no-store' });
    const data = await r.json();
    if (!r.ok) throw new Error(errorText(data, t('errors.containers_status_failed')));
    state.containers = data;
    state.containersError = '';
  } catch (err) {
    state.containersError = err.message || String(err);
  }
  rerender();
}

// followContainersJob(job): the page follows a job of the containers, started here or found running when Settings opened
export async function followContainersJob(job) {
  if (state.containersBusy) return;
  state.containersBusy = { action: job.action, target: job.target || '' };
  state.containersProgress = jobLine(job);
  rerender();
  const end = await followJob(job, (j) => { state.containersProgress = jobLine(j); rerender(); });
  const ok = end.state === 'ok';
  const msgText = ok
    ? (end.message || '').split('\n').filter(Boolean).pop() || t('settings.containers_done')
    : errorText(end, t('settings.containers_failed'));
  state.containersMessage = { tone: ok ? 'ok' : 'warn', text: msgText };
  flashSettingsFeedback(msgText, ok ? 'ok' : 'warn');
  state.containersBusy = null;
  state.containersProgress = '';
  await loadContainers();
}

async function run(url, body, target) {
  if (state.containersBusy) return;
  state.containersBusy = { action: url.endsWith('/prune') ? 'prune' : 'remove', target };
  state.containersMessage = null;
  rerender();
  let job = null;
  let errText = '';
  try {
    const s = await startJob(url, body);
    if (s.job) job = s.job;
    else errText = errorText(s.error, t('settings.containers_failed'));
  } catch (err) {
    errText = err.message || t('settings.network_error');
  }
  if (errText) {
    state.containersMessage = { tone: 'warn', text: errText };
    flashSettingsFeedback(errText, 'warn');
  }
  state.containersBusy = null;
  if (job) await followContainersJob(job);
  else rerender();
}

const prune = (what) => run('/api/containers/prune', { what }, what);
const remove = (kind, name) => run('/api/containers/remove', { kind, names: [name] }, `${kind}:${name}`);

// armedButton(key, label, onConfirm, opts): the first click arms it (Confirm, red), the second runs onConfirm; it disarms after 4 s
function armedButton(key, label, onConfirm, { title = null, quiet = false, primary = false, disabled = false, id = null } = {}) {
  const isArmed = armed.has(key);
  const baseClass = primary ? 'sbtn-primary' : (quiet ? 'sbtn-ghost s-quiet' : 'sbtn-ghost');
  return el('button', {
    type: 'button',
    id,
    class: isArmed ? `${primary ? 'sbtn-primary' : 'sbtn-ghost'} sbtn-danger` : baseClass,
    text: isArmed ? t('settings.confirm') : label,
    title,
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

// docker.io/traefik/whoami@sha256:80f8bb74…: a digest cut to its first 12 characters
const shortRef = (ref) => String(ref || '').replace(/@sha256:([0-9a-f]{12})[0-9a-f]+/, '@sha256:$1…');
const busyOn = (target) => Boolean(state.containersBusy && state.containersBusy.target === target);

function renderSpace(data) {
  const sp = data.space || {};
  const grid = el('div', { class: 's-stat-grid' }, ['images', 'containers', 'volumes'].map((key) => {
    const s = sp[key] || { total: 0, active: 0, size: 0, reclaimable: 0 };
    return el('div', { class: 's-stat' }, [
      el('span', { class: 's-stat-k', text: t(`settings.containers_list_${key}`) }),
      el('span', { class: 's-stat-v', text: t(`settings.containers_space_${key}`, { n: s.total }) }),
      el('span', { class: 's-row-desc', text: t('settings.containers_space_desc', { size: fmtBytes(s.size), active: s.active }) }),
      s.reclaimable
        ? el('span', { class: 's-badge warn', style: { alignSelf: 'flex-start', marginTop: '2px' }, text: t('settings.containers_reclaimable', { size: fmtBytes(s.reclaimable) }) })
        : null,
    ]);
  }));
  return makeGroup(t('settings.containers_space'), null, grid);
}

function renderPrune(data) {
  const counts = data.prune || {};
  const blocked = Boolean(state.containersBusy);
  const card = el('div', { class: 's-card' });
  for (const what of PRUNES) {
    const n = Number(counts[what]) || 0;
    const running = busyOn(what) || (what !== 'volumes' && busyOn('all') && ['stopped', 'unused'].includes(what));
    card.appendChild(el('div', { class: `s-row${running ? ' is-working' : ''}` }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', { text: t(`settings.containers_prune_${what}_title`) }),
          el('span', { class: `s-badge ${n ? (what === 'volumes' ? 'warn' : 'muted') : 'ok'}`, text: `${n}` }),
        ]),
        el('div', {
          class: running && state.containersProgress ? 's-row-desc job-progress' : 's-row-desc',
          text: running && state.containersProgress ? state.containersProgress : t(`settings.containers_prune_${what}_desc`),
        }),
      ]),
      running
        ? makeBusyBtn(t('settings.containers_freeing'))
        : armedButton(`prune:${what}`, t('settings.containers_remove'), () => prune(what),
          { disabled: blocked || !n, id: `containers-prune-${what}` }),
    ]));
  }
  const allBusy = busyOn('all');
  const msg = state.containersMessage;
  const anyAll = (Number(counts.stopped) || 0) + (Number(counts.unused) || 0) > 0;
  card.appendChild(el('div', { class: `s-row${allBusy ? ' is-working' : ''}` }, [
    el('div', {
      class: allBusy && state.containersProgress ? 's-row-desc job-progress' : 's-row-desc',
      role: state.containersBusy ? null : 'status', 'aria-live': state.containersBusy ? null : 'polite',
      'data-tone': !state.containersBusy && msg ? msg.tone : null,
      text: allBusy && state.containersProgress ? state.containersProgress : msg ? msg.text : t('settings.containers_prune_all_desc'),
    }),
    el('div', { class: 'addon-actions' }, [
      allBusy
        ? makeBusyBtn(t('settings.containers_freeing'), 'sbtn-primary')
        : armedButton('prune:all', t('settings.containers_free_all'), () => prune('all'),
          { primary: true, disabled: blocked || !anyAll, id: 'containers-prune-all' }),
    ]),
  ]));
  return makeGroup(t('settings.containers_free_space'), null, card);
}

// The API service (`swarmbox-podman api`): on demand (the default) or always on; the box applies a change at once
async function setApiMode(mode) {
  if (state.containersApiSaving) return;
  state.containersApiSaving = true;
  state.containersApiMessage = null;
  rerender();
  try {
    const r = await boxFetch('/api/containers/api', {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ mode }),
    });
    const data = await r.json();
    if (!r.ok) throw new Error(errorText(data, t('errors.containers_api_failed', { detail: '' })));
    if (state.containers) state.containers.api = data.api;
    if (data.api && !data.api.supervised) state.containersApiMessage = { tone: 'ok', text: t('settings.containers_api_saved') };
    flashSettingsFeedback(t('settings.saved'));
  } catch (err) {
    const msg = err.message || t('settings.network_error');
    state.containersApiMessage = { tone: 'warn', text: msg };
    flashSettingsFeedback(msg, 'warn');
  }
  state.containersApiSaving = false;
  rerender();
}

function renderApi(data) {
  const api = data.api;
  if (!api) return null;
  const titleId = 's-seg-containers-api';
  const card = el('div', { class: 's-card' }, [
    el('div', { class: 's-row s-row-col' }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title', id: titleId }, [
          el('span', { text: t('settings.containers_api_title') }),
          el('span', { class: `s-badge ${api.running ? 'ok' : 'muted'}`, text: api.running ? t('settings.containers_api_running') : t('settings.containers_api_idle') }),
        ]),
        el('div', { class: 's-row-desc', text: t('settings.containers_api_desc') }),
      ]),
      state.containersApiSaving
        ? makeBusyBtn(t('settings.containers_api_saving'))
        : segRadios(titleId, [
          { id: 'on-demand', label: t('settings.containers_api_on_demand') },
          { id: 'always', label: t('settings.containers_api_always') },
        ], api.mode, (mode) => { if (mode !== api.mode) setApiMode(mode); }),
    ]),
  ]);
  const msg = state.containersApiMessage;
  if (msg) card.appendChild(el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', role: 'status', 'data-tone': msg.tone, text: msg.text })]));
  return makeGroup(t('settings.containers_api_group'), null, card);
}

// a list card: its rows, the first LIST_SHOWN unless Show all was pressed (with Show less once expanded)
function renderListCard(kind, items, row) {
  const card = el('div', { class: 's-card', role: 'tabpanel', 'aria-labelledby': `containers-tab-${kind}` });
  if (!items.length) {
    card.appendChild(el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', text: t(`settings.containers_none_${kind}`) })]));
  }
  const all = state.containersShowAll.has(kind);
  for (const it of all ? items : items.slice(0, LIST_SHOWN)) card.appendChild(row(it));
  if (items.length > LIST_SHOWN) {
    card.appendChild(el('div', { class: 's-row' }, [
      el('button', {
        type: 'button',
        class: 'sbtn-ghost',
        text: all ? t('settings.containers_show_less') : t('settings.containers_show_all', { n: items.length }),
        onClick: () => {
          if (all) state.containersShowAll.delete(kind);
          else state.containersShowAll.add(kind);
          rerender();
        },
      }),
    ]));
  }
  return card;
}

// a row of a list: Remove only for what can go (never a running container, an image or a volume a container uses)
function itemRow(kind, name, titleText, desc, badge, canRemove) {
  const target = `${kind}:${name}`;
  const running = busyOn(target);
  return el('div', { class: `s-row${running ? ' is-working' : ''}` }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title' }, [el('span', { class: 'addon-name', text: titleText }), badge]),
      el('div', { class: running && state.containersProgress ? 's-row-desc job-progress' : 's-row-desc',
        text: running && state.containersProgress ? state.containersProgress : desc }),
    ]),
    running
      ? makeBusyBtn(t('settings.containers_removing'))
      : canRemove
        ? armedButton(target, t('settings.containers_remove'), () => remove(kind, name), { quiet: true, disabled: Boolean(state.containersBusy) })
        : null,
  ]);
}

function renderLists(data) {
  const lists = {
    containers: {
      // a pod's infra container goes with its pod (Stopped containers): it is not listed on its own
      items: (Array.isArray(data.containers) ? data.containers : []).filter((c) => !c.infra),
      row: (c) => itemRow('container', c.name, c.name,
        [shortRef(c.image), c.pod ? t('settings.containers_in_pod', { pod: c.pod }) : '', c.status].filter(Boolean).join(' · '),
        el('span', { class: `s-badge ${c.running ? 'ok' : 'muted'}`, text: c.running ? t('settings.containers_running') : t('settings.containers_stopped') }),
        !c.running),
    },
    images: {
      items: Array.isArray(data.images) ? data.images : [],
      row: (im) => itemRow('image', im.id,
        im.names.length ? im.names[0] : t('settings.containers_no_name', { id: im.id }),
        [fmtBytes(im.size), im.created ? relativeTime(im.created) : '',
          im.containers ? t('settings.containers_used_by', { n: im.containers }) : t('settings.containers_unused')].filter(Boolean).join(' · '),
        null,
        !im.containers),
    },
    volumes: {
      items: Array.isArray(data.volumes) ? data.volumes : [],
      row: (v) => itemRow('volume', v.name, v.name,
        v.created ? String(v.created).slice(0, 10) : '',
        el('span', { class: `s-badge ${v.in_use ? 'ok' : 'muted'}`, text: v.in_use ? t('settings.containers_in_use') : t('settings.containers_unused') }),
        !v.in_use),
    },
  };
  if (!lists[activeListTab]) activeListTab = 'containers';
  const tabs = LIST_TABS.map((kind) => {
    const active = activeListTab === kind;
    return el('button', {
      type: 'button',
      id: `containers-tab-${kind}`,
      role: 'tab',
      class: active ? 's-subtab active' : 's-subtab',
      'aria-selected': active ? 'true' : 'false',
      tabindex: active ? '0' : '-1',
      text: `${t(`settings.containers_list_${kind}`)} (${lists[kind].items.length})`,
      onClick: () => { if (activeListTab !== kind) { activeListTab = kind; rerender(); } },
    });
  });
  const tablist = el('div', {
    class: 's-subtabs',
    role: 'tablist',
    'aria-label': t('settings.section_containers_title'),
    onKeydown: (e) => {
      if (e.key === 'Home' || e.key === 'End') {
        e.preventDefault();
        const target = e.key === 'Home' ? tabs[0] : tabs[tabs.length - 1];
        target.focus();
        target.click();
        return;
      }
      const step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key];
      if (!step || e.altKey || e.ctrlKey || e.metaKey) return;
      e.preventDefault();
      const at = tabs.indexOf(document.activeElement);
      const next = tabs[((at < 0 ? 0 : at) + step + tabs.length) % tabs.length];
      next.focus();
      next.click();
    },
  }, tabs);
  const cur = lists[activeListTab];
  return el('section', { class: 's-group' }, [tablist, renderListCard(activeListTab, cur.items, cur.row)]);
}

export function renderContainersSection() {
  const data = state.containers;
  if (!data) {
    if (state.containersError) {
      return el('div', { class: 's-note', 'data-tone': 'error' }, [
        el('span', { class: 'status-dot', 'data-state': 'error' }),
        el('span', { text: t('settings.containers_error', { error: state.containersError }) }),
        el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.retry'), onClick: () => loadContainers() }),
      ]);
    }
    return makeSkeleton(t('settings.containers_loading'), [3, 4]);
  }
  if (data.available === false) return el('div', { class: 's-note', text: t('settings.containers_unavailable') });
  const frag = document.createDocumentFragment();
  frag.appendChild(renderSpace(data));
  frag.appendChild(renderPrune(data));
  const apiGroup = renderApi(data);
  if (apiGroup) frag.appendChild(apiGroup);
  frag.appendChild(renderLists(data));
  frag.appendChild(el('div', { class: 's-note', text: t('settings.containers_note') }));
  return frag;
}
