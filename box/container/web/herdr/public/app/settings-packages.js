// Settings > Packages (docs/stacks.md, "Programs for the whole box"): any nixpkgs package for every shell of the box, outside any
// project (`swarmbox-stack global`). A search of the package index of nixpkgs-unstable (by the program a package runs, its name, its
// description), the packages installed with the version the index has now, and the jobs that change them: install, update (one or
// all), remove (a second click), and downloading a newer index (Check for updates). Those run as THE job of the stacks, since they share
// the Nix store with the projects' environments; the job's target is PACKAGES_TARGET.

import { boxFetch } from './box-call.js';
import { state } from './state.js';
import { t, errorText, relativeTime } from './i18n.js';
import { followJob, startJob } from './jobs.js';
import { el, flashSettingsFeedback, makeBusyBtn, makeGroup, makeSkeleton, renderSettingsBody } from './settings.js';

export const PACKAGES_TARGET = '@packages';
const armed = new Map();   // package -> timer: Remove asks for a second click
const shown = () => state.settingsOpen && state.settingsSection === 'packages';
const rerender = () => { if (shown()) renderSettingsBody(); };
const stackLine = (job) => ((job && job.progress) || '').replace(/^swarmbox-stack: /, '');
// a new progress line changes only the rows that show it (their text and bar): the search field and the buttons stay as they are.
// The first line of a job turns a row's description into its progress, so that one redraws.
function showProgress() {
  const nodes = shown() ? document.querySelectorAll('[data-packages-progress]') : [];
  if (nodes.length && state.packagesProgress) for (const n of nodes) n.textContent = state.packagesProgress;
  else rerender();
}

export async function loadPackages() {
  try {
    const r = await boxFetch('/api/packages', { cache: 'no-store' });
    const data = await r.json();
    if (!r.ok) throw new Error(errorText(data, t('errors.packages_list_failed')));
    state.packages = data;
    state.packagesError = '';
  } catch (err) {
    state.packagesError = err.message || String(err);
  }
  rerender();
}

async function search() {
  const q = state.packagesQuery.trim();
  if (!q || state.packagesSearching) return;
  state.packagesSearching = true;
  state.packagesResults = null;
  state.packagesSearchMsg = '';
  rerender();
  try {
    const r = await boxFetch(`/api/packages/search?q=${encodeURIComponent(q)}`, { cache: 'no-store' });
    const data = await r.json();
    if (!r.ok) throw new Error(errorText(data, t('errors.packages_search_failed')));
    state.packagesResults = data;
  } catch (err) {
    state.packagesSearchMsg = err.message || String(err);
  }
  state.packagesSearching = false;
  rerender();
  const box = document.getElementById('packages-search');
  if (box) box.focus();
  // the index of a first search is new: the installed list can say what is newer now
  if (!state.packages || !state.packages.index) loadPackages();
}

// clearSearch(): back to an empty box and no results (the Clear button, Escape, or emptying the box)
function clearSearch() {
  state.packagesQuery = '';
  state.packagesResults = null;
  state.packagesSearchMsg = '';
  rerender();
  const box = document.getElementById('packages-search');
  if (box) box.focus();
}

// followPackagesJob(job): the page follows a job of the packages, started here or found running when Settings opened
export async function followPackagesJob(job) {
  if (state.packagesBusy) return;
  state.packagesBusy = { action: job.action, names: job.names || [] };
  state.packagesProgress = stackLine(job);
  rerender();
  let phase = job.phase;
  const end = await followJob(job, (j) => {
    const line = stackLine(j);
    const hadLine = Boolean(state.packagesProgress);
    state.packagesProgress = line;
    if (j.phase !== phase || !hadLine || !line) { phase = j.phase; rerender(); } else showProgress();
  });
  const ok = end.state === 'ok';
  const msgText = ok
    ? t(`settings.packages_done_${job.action}`)
    : errorText(end, t('settings.packages_failed'));
  flashSettingsFeedback(msgText, ok ? 'ok' : 'warn');
  if (job.action === 'add') {
    state.packagesSearchMsg = ok ? '' : msgText;
  } else {
    state.packagesMessage = { tone: ok ? 'ok' : 'warn', text: msgText };
  }
  state.packagesBusy = null;
  state.packagesProgress = '';
  await loadPackages();
  if (state.packagesResults && state.packagesQuery.trim()) {
    const installed = new Set(((state.packages && state.packages.packages) || [])
      .flatMap((p) => [p.attr, ...(p.components || []).map((c) => `${p.attr}.components.${c}`)]));
    for (const r of state.packagesResults.results || []) r.installed = installed.has(r.attr);
    rerender();
  }
}

async function packagesAction(action, names = []) {
  if (state.packagesBusy) return;
  state.packagesBusy = { action, names };
  if (action === 'add') state.packagesSearchMsg = '';
  else state.packagesMessage = null;
  rerender();
  let job = null;
  let errText = '';
  try {
    const s = await startJob(`/api/packages/${action}`, { packages: names });
    if (s.job && s.busy && s.job.target !== PACKAGES_TARGET) {
      errText = t('settings.packages_stack_busy');
    } else if (s.job) {
      // one of the packages ran already: the page follows that one (its action and names), not what was just pressed
      job = s.busy ? { ...s.job, names: s.job.names || [] } : { ...s.job, names: s.job.names || names };
    } else {
      errText = errorText(s.error, t('settings.packages_failed'));
    }
  } catch (err) {
    errText = err.message || t('settings.network_error');
  }
  if (errText) {
    flashSettingsFeedback(errText, 'warn');
    if (action === 'add') state.packagesSearchMsg = errText;
    else state.packagesMessage = { tone: 'warn', text: errText };
  }
  state.packagesBusy = null;
  if (job) await followPackagesJob(job);
  else rerender();
}

function armRemove(name) {
  if (armed.has(name)) {
    clearTimeout(armed.get(name));
    armed.delete(name);
    packagesAction('remove', [name]);
    return;
  }
  armed.set(name, setTimeout(() => { armed.delete(name); rerender(); }, 4000));
  rerender();
}

const busyWith = (action, name) => {
  const b = state.packagesBusy;
  return Boolean(b && b.action === action && (!name || !b.names.length || b.names.includes(name)));
};

function renderSearch() {
  const blocked = Boolean(state.packagesBusy);
  const card = el('div', { class: 's-card' });
  const searchBtn = state.packagesSearching
    ? makeBusyBtn(t('settings.packages_searching'), 'sbtn-primary')
    : el('button', {
      type: 'button', class: 'sbtn-primary', text: t('settings.packages_search'),
      disabled: !state.packagesQuery.trim() ? 'disabled' : null, onClick: () => search(),
    });
  const input = el('input', {
    id: 'packages-search', class: 's-input wide', type: 'search', value: state.packagesQuery,
    placeholder: t('settings.packages_search_placeholder'), 'aria-label': t('settings.packages_search'),
    onInput: (e) => {
      state.packagesQuery = e.target.value;
      if (!state.packagesSearching) searchBtn.disabled = !e.target.value.trim();
      if (!e.target.value && (state.packagesResults || state.packagesSearchMsg)) clearSearch();
    },
    onKeydown: (e) => {
      if (e.key === 'Enter' && state.packagesQuery.trim()) search();
      else if (e.key === 'Escape' && (state.packagesQuery || state.packagesResults)) { e.preventDefault(); e.stopPropagation(); clearSearch(); }
    },
  });
  const hasSearch = Boolean(state.packagesResults || state.packagesSearchMsg);
  card.appendChild(el('div', { class: `s-row${state.packagesSearching ? ' is-working' : ''}` }, [
    el('div', { class: 's-search-bar' }, [
      input,
      el('div', { class: 's-search-bar-actions' }, [
        hasSearch && !state.packagesSearching
          ? el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.packages_clear'), onClick: () => clearSearch() })
          : null,
        searchBtn,
      ]),
    ]),
  ]));
  if (state.packagesSearching) {
    card.appendChild(el('div', { class: 's-row' }, [el('div', { class: 's-row-desc job-progress', text: t('settings.packages_searching_desc') })]));
  } else if (state.packagesSearchMsg) {
    card.appendChild(el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', 'data-tone': 'warn', text: state.packagesSearchMsg })]));
  }
  const res = state.packagesResults;
  if (res) {
    if (!res.results.length) {
      card.appendChild(el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', text: t('settings.packages_no_match') })]));
    }
    for (const r of res.results) {
      const installing = busyWith('add', r.attr);
      const desc = [r.version, r.program && r.program !== r.attr ? t('settings.packages_runs', { program: r.program }) : '', r.description]
        .filter(Boolean).join(' · ');
      card.appendChild(el('div', { class: `s-row${installing ? ' is-working' : ''}` }, [
        el('div', { class: 's-row-info' }, [
          el('div', { class: 's-row-title' }, [
            el('span', { class: 'addon-name', text: r.attr }),
            r.installed ? el('span', { class: 's-badge ok', text: t('settings.packages_installed') }) : null,
          ]),
          el('div', { class: installing && state.packagesProgress ? 's-row-desc job-progress' : 's-row-desc',
            'data-packages-progress': installing && state.packagesProgress ? '' : null,
            text: installing && state.packagesProgress ? state.packagesProgress : desc }),
        ]),
        !r.installed ? el('div', { class: 'addon-actions' }, [
          installing
            ? makeBusyBtn(t('settings.packages_installing'))
            : el('button', {
              type: 'button', class: 'sbtn-ghost',
              text: t('settings.packages_install'),
              disabled: blocked ? 'disabled' : null, onClick: () => packagesAction('add', [r.attr]),
            }),
        ]) : null,
      ]));
    }
    if (res.total > res.results.length) {
      card.appendChild(el('div', { class: 's-row' }, [
        el('div', { class: 's-row-desc', text: t('settings.packages_more', { shown: res.results.length, total: res.total }) }),
      ]));
    }
  }
  return makeGroup(t('settings.packages_find'), null, card);
}

function renderInstalled(data) {
  const blocked = Boolean(state.packagesBusy);
  const pkgs = Array.isArray(data.packages) ? data.packages : [];
  const outdated = pkgs.filter((p) => p.outdated);
  const card = el('div', { class: 's-card' });
  if (!pkgs.length) {
    card.appendChild(el('div', { class: 's-row' }, [
      el('div', { class: 's-row-desc', text: data.set_up ? t('settings.packages_none') : t('settings.packages_none_not_set_up') }),
    ]));
  }
  for (const p of pkgs) {
    const updating = busyWith('update', p.attr);
    const removing = busyWith('remove', p.attr);
    const running = updating || removing;
    const isArmed = armed.has(p.attr);
    const desc = running && state.packagesProgress ? state.packagesProgress
      : [p.outdated ? '' : p.version, p.components && p.components.length ? t('settings.packages_with', { components: p.components.join(', ') }) : '', p.description]
        .filter(Boolean).join(' · ') || p.version || '';
    card.appendChild(el('div', { class: `s-row${running ? ' is-working' : ''}` }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', { class: 'addon-name', text: p.attr }),
          p.outdated ? el('span', { class: 's-badge warn', text: `${p.version || '?'} → ${p.available}` }) : null,
        ]),
        el('div', {
          class: running && state.packagesProgress ? 's-row-desc job-progress' : 's-row-desc',
          'data-packages-progress': running && state.packagesProgress ? '' : null, text: desc,
        }),
      ]),
      el('div', { class: 'addon-actions' }, [
        p.outdated
          ? (updating
            ? makeBusyBtn(t('settings.packages_updating'), 'sbtn-primary')
            : el('button', {
              type: 'button', class: 'sbtn-primary', text: t('settings.packages_update'),
              disabled: blocked ? 'disabled' : null, onClick: () => packagesAction('update', [p.attr]),
            }))
          : null,
        removing
          ? makeBusyBtn(t('settings.packages_removing'))
          : el('button', {
            type: 'button', class: isArmed ? 'sbtn-ghost sbtn-danger' : 'sbtn-ghost s-quiet',
            text: isArmed ? t('settings.confirm') : t('settings.packages_remove'),
            id: `packages-remove-${p.attr}`, disabled: blocked ? 'disabled' : null, onClick: () => armRemove(p.attr),
          }),
      ]),
    ]));
  }
  // the index the versions come from, and the two actions on all: a newer index, and updating every package it has a newer version of
  const idx = data.index;
  const refreshing = busyWith('refresh');
  const updatingAll = busyWith('update') && !state.packagesBusy.names.length;
  const release = idx && typeof idx.release === 'string' ? idx.release.replace(/^nixpkgs-/, '') : '';
  const footerBusy = refreshing || updatingAll;
  const note = footerBusy && state.packagesProgress ? state.packagesProgress
    : state.packagesMessage ? state.packagesMessage.text
    : idx && release ? t('settings.packages_index', { release, when: relativeTime(idx.fetched) })
    : t('settings.packages_no_index');
  card.appendChild(el('div', { class: `s-row${footerBusy ? ' is-working' : ''}` }, [
    // the result of an action shows here: read out (polite) as it shows; the progress lines of a running job are not
    el('div', {
      class: footerBusy && state.packagesProgress ? 's-row-desc job-progress' : 's-row-desc',
      role: footerBusy ? null : 'status', 'aria-live': footerBusy ? null : 'polite',
      'data-packages-progress': footerBusy && state.packagesProgress ? '' : null,
      'data-tone': !footerBusy && state.packagesMessage ? state.packagesMessage.tone : null,
      text: note,
    }),
    el('div', { class: 's-row-actions' }, [
      refreshing
        ? makeBusyBtn(t('settings.packages_checking'))
        : el('button', {
          type: 'button', class: 'sbtn-ghost', text: t('settings.packages_check'),
          title: t('settings.packages_check_title'), disabled: blocked ? 'disabled' : null, onClick: () => packagesAction('refresh'),
        }),
      outdated.length
        ? (updatingAll
          ? makeBusyBtn(t('settings.packages_updating'), outdated.length > 1 ? 'sbtn-primary' : 'sbtn-ghost')
          : el('button', {
            type: 'button', class: outdated.length > 1 ? 'sbtn-primary' : 'sbtn-ghost', text: t('settings.packages_update_all', { count: outdated.length }),
            disabled: blocked ? 'disabled' : null, onClick: () => packagesAction('update'),
          }))
        : null,
    ]),
  ]));
  return makeGroup(t('settings.packages_installed_title'), el('span', { class: 's-badge muted', text: `${pkgs.length}` }), card);
}

export function renderPackagesSection() {
  const data = state.packages;
  if (!data) {
    if (state.packagesError) {
      return el('div', { class: 's-note', 'data-tone': 'error' }, [
        el('span', { class: 'status-dot', 'data-state': 'error' }),
        el('span', { text: t('settings.packages_error', { error: state.packagesError }) }),
        el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.retry'), onClick: () => loadPackages() }),
      ]);
    }
    return makeSkeleton(t('settings.packages_loading'), [1, 3]);
  }
  if (data.available === false) return el('div', { class: 's-note', text: t('settings.packages_unavailable') });
  const frag = document.createDocumentFragment();
  frag.appendChild(renderSearch());
  frag.appendChild(renderInstalled(data));
  frag.appendChild(el('div', { class: 's-note', text: t('settings.packages_note') }));
  return frag;
}
