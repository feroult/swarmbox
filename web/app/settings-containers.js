// Settings > Containers (box/docs/nested-podman.md, "Freeing space"): what the nested Podman of the box holds (`swarmbox container
// --json`): the space of its images, containers and volumes, and freeing it: a prune of one kind (a second click), or removing one
// image, container or volume. Each runs as THE job of the core's group `containers`. Nothing that runs or is in use is
// offered, and the box refuses it too: swarmbox-podman prunes only what Podman calls unused and never forces a removal.

import { actGroup, readGroup } from './box-api.js';
import { state } from './state.js';
import { t, errorText, locale, relativeTime } from './i18n.js';
import { followJob, kindOf, lineOf, problemOf, startJob } from './jobs.js';
import {
  el, flashSettingsFeedback, makeBusyBtn, makeGroup, makeSettingRow, makeSkeleton, renderSettingsBody, makeChoice,
} from './settings.js';
import { makeArming, makeEmpty, makeEmptyCard, makeOutcome, makeRowWords, makeUnread } from './settings-parts.js';

const PRUNES = ['stopped', 'dangling', 'unused', 'volumes'];
const LIST_TABS = ['containers', 'images', 'volumes'];
const LIST_SHOWN = 12;   // rows of a list before "Show all"
let activeListTab = 'containers';
const shown = () => state.settingsOpen && state.settingsSection === 'containers';
const rerender = () => { if (shown()) renderSettingsBody(); };
const armedButton = makeArming(rerender);   // `prune:<what>` or `<kind>:<name>`: every removal asks for a second click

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
    state.containers = await readGroup('containers', { fallback: t('errors.containers_status_failed') });
    state.containersError = '';
  } catch (err) {
    state.containersError = err.message || String(err);
  }
  rerender();
}

// followContainersJob(job): the page follows a job of the containers, started here or found running when Settings opened
export async function followContainersJob(job) {
  if (state.containersBusy) return;
  state.containersBusy = { action: kindOf(job)[1], target: job.target };
  state.containersProgress = lineOf(job);
  rerender();
  const end = await followJob(job, (j) => { state.containersProgress = lineOf(j); rerender(); });
  const ok = end.state === 'done';
  const msgText = ok
    ? (end.message || '').split('\n').filter(Boolean).pop() || t('settings.containers_done')
    : errorText(problemOf(end), t('settings.containers_failed'));
  state.containersMessage = { tone: ok ? 'ok' : 'warn', text: msgText };
  flashSettingsFeedback(msgText, ok ? 'ok' : 'warn');
  state.containersBusy = null;
  state.containersProgress = '';
  await loadContainers();
}

async function run(action, target, args) {
  if (state.containersBusy) return;
  state.containersBusy = { action, target: args ? `${target}:${args.names}` : target };
  state.containersMessage = null;
  rerender();
  let job = null;
  let errText = '';
  try {
    const s = await startJob('containers', action, target, args);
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

const prune = (what) => run('prune', what);
const remove = (kind, name) => run('remove', kind, { names: [name] });

// docker.io/traefik/whoami@sha256:80f8bb74…: a digest cut to its first 12 characters
const shortRef = (ref) => String(ref || '').replace(/@sha256:([0-9a-f]{12})[0-9a-f]+/, '@sha256:$1…');
const busyOn = (target) => Boolean(state.containersBusy && state.containersBusy.target === target);

// What it takes, by kind, and the one press that frees what nothing uses
function renderSpace(data) {
  const sp = data.space || {};
  const kinds = ['images', 'containers', 'volumes'].map((key) => ({ key, ...(sp[key] || {}) }));
  const counts = data.prune || {};
  const busy = busyOn('all');
  const any = (Number(counts.stopped) || 0) + (Number(counts.unused) || 0) > 0;
  const card = el('div', { class: 's-card' }, [
    el('div', { class: 's-block' }, [
      el('div', { class: 's-big' }, [fmtBytes(kinds.reduce((n, k) => n + (Number(k.size) || 0), 0)), el('small', { text: t('settings.containers_space_total') })]),
    ]),
    el('div', { class: 's-facts' }, kinds.map((k) => el('div', null, [
      el('span', { text: t(`settings.containers_space_${k.key}`, { n: Number(k.total) || 0 }).replace(/^\d+/, (n) => Number(n).toLocaleString(locale())) }),
      el('b', { text: fmtBytes(k.size) }),
      el('small', { text: [t('settings.containers_space_used', { n: Number(k.active) || 0 }),
        k.reclaimable ? t('settings.containers_reclaimable', { size: fmtBytes(k.reclaimable) }) : ''].filter(Boolean).join(' \u00b7 ') }),
    ]))),
    el('div', { class: `s-row${busy ? ' is-working' : ''}` }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title', text: t('settings.containers_prune_all_title') }),
        makeRowWords(t('settings.containers_prune_all_desc'), busy && state.containersProgress),
      ]),
      busy
        ? makeBusyBtn(t('settings.containers_freeing'), 'sbtn-primary')
        : armedButton('prune:all', t('settings.containers_free_all'), () => prune('all'),
          { cls: 'sbtn-primary', disabled: Boolean(state.containersBusy) || !any, id: 'containers-prune-all' }),
    ]),
    state.containersBusy ? null : makeOutcome(state.containersMessage),
  ]);
  return makeGroup(t('settings.containers_space'), null, card, { desc: t('settings.containers_space_group_desc') });
}

function renderPrune(data) {
  const counts = data.prune || {};
  const card = el('div', { class: 's-card' }, PRUNES.map((what) => {
    const n = Number(counts[what]) || 0;
    const running = busyOn(what) || (busyOn('all') && ['stopped', 'unused'].includes(what));
    return el('div', { class: `s-row${running ? ' is-working' : ''}${n || running ? '' : ' is-off'}` }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', null, [t(`settings.containers_prune_${what}_title`), n ? el('span', { class: 's-count', text: n.toLocaleString(locale()) }) : null]),
        ]),
        makeRowWords(t(`settings.containers_prune_${what}_desc`), busyOn(what) && state.containersProgress),
      ]),
      running ? makeBusyBtn(t('settings.containers_freeing'))
        : n ? armedButton(`prune:${what}`, t('settings.containers_remove'), () => prune(what), { disabled: Boolean(state.containersBusy), id: `containers-prune-${what}` })
        : el('span', { class: 's-row-none', text: t('settings.containers_prune_none') }),
    ]);
  }));
  return makeGroup(t('settings.containers_free_space'), null, card, { desc: t('settings.containers_free_desc') });
}

// The API service (`swarmbox container service`): on demand (the default) or always on; the box applies a change at once
async function setApiMode(mode) {
  if (state.containersApiSaving) return;
  state.containersApiSaving = true;
  state.containersApiMessage = null;
  rerender();
  try {
    const { result: data } = await actGroup('containers', 'service', mode, {}, { fallback: t('errors.containers_api_failed', { detail: '' }) });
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
    makeSettingRow({
      title: t('settings.containers_api_title'),
      titleId,
      badge: { tone: api.running ? 'ok' : 'muted', text: t(api.running ? 'settings.containers_api_running' : 'settings.containers_api_idle') },
      desc: t('settings.containers_api_desc'),
      control: state.containersApiSaving
        ? makeBusyBtn(t('settings.containers_api_saving'))
        : makeChoice(titleId, [
          { id: 'on-demand', label: t('settings.containers_api_on_demand') },
          { id: 'always', label: t('settings.containers_api_always') },
        ], api.mode, (mode) => { if (mode !== api.mode) setApiMode(mode); }),
    }),
    makeOutcome(state.containersApiMessage),
  ]);
  return makeGroup(t('settings.containers_api_group'), null, card, { desc: t('settings.containers_api_group_desc') });
}

// a list card: its rows, the first LIST_SHOWN unless Show all was pressed (with Show less once expanded)
function renderListCard(kind, items, row) {
  const card = el('div', { class: 's-card', role: 'tabpanel', 'aria-labelledby': `containers-tab-${kind}` });
  if (!items.length) card.appendChild(makeEmpty({ title: t(`settings.containers_none_${kind}`), desc: t(`settings.containers_none_${kind}_desc`) }));
  const all = state.containersShowAll.has(kind);
  for (const it of all ? items : items.slice(0, LIST_SHOWN)) card.appendChild(row(it));
  if (items.length > LIST_SHOWN) {
    card.appendChild(el('div', { class: 's-row s-more' }, [
      el('button', {
        type: 'button',
        class: 'sbtn-ghost s-quiet',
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
      makeRowWords(desc, running && state.containersProgress),
    ]),
    running
      ? makeBusyBtn(t('settings.containers_removing'))
      : canRemove
        ? armedButton(target, t('settings.containers_remove'), () => remove(kind, name), { cls: 'sbtn-ghost s-quiet', disabled: Boolean(state.containersBusy) })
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
      text: `${t(`settings.containers_list_${kind}`)} (${lists[kind].items.length.toLocaleString(locale())})`,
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
  return makeGroup(t('settings.containers_inside'), null, [tablist, renderListCard(activeListTab, cur.items, cur.row)], { desc: t('settings.containers_inside_desc') });
}

export function renderContainersSection() {
  const data = state.containers;
  if (!data) {
    if (state.containersError) return makeUnread(t('settings.containers_error'), state.containersError, () => loadContainers());
    return makeSkeleton(t('settings.containers_loading'), [3, 4]);
  }
  if (data.available === false) return makeEmptyCard({ title: t('settings.box_too_old'), desc: t('settings.containers_unavailable') });
  const frag = document.createDocumentFragment();
  frag.appendChild(renderSpace(data));
  frag.appendChild(renderPrune(data));
  frag.appendChild(renderLists(data));
  const apiGroup = renderApi(data);
  if (apiGroup) frag.appendChild(apiGroup);
  return frag;
}
