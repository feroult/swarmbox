// Settings > Packages (box/docs/stacks.md, "Programs for the whole box"): any nixpkgs package for every shell of the box, outside any
// project (`swarmbox package`). A search of the package index of nixpkgs-unstable (by the program a package runs, its name, its
// description), the packages installed with the version the index has now, and the jobs that change them: install, update (one or
// all), remove (a second click), and downloading a newer index (Check for updates). Those run as THE job of the stacks, since they share
// the Nix store with the projects' environments.

import { readGroup } from './box-api.js';
import { state } from './state.js';
import { t, errorText, relativeTime } from './i18n.js';
import { followJob, kindOf, lineOf, problemOf, startJob } from './jobs.js';
import { el, flashSettingsFeedback, makeBusyBtn, makeGroup, makeSkeleton, renderSettingsBody } from './settings.js';
import { makeArming, makeEmpty, makeEmptyCard, makeOutcome, makeUnread, withCode } from './settings-parts.js';

const shown = () => state.settingsOpen && state.settingsSection === 'packages';
const rerender = () => { if (shown()) renderSettingsBody(); };
const armedButton = makeArming(rerender);   // Remove asks for a second click
// the job's target names the packages
const namesOf = (job) => job.target.split(' ').filter(Boolean);
// a new progress line changes only the rows that show it (their text and bar): the search field and the buttons stay as they are.
// The first line of a job turns a row's description into its progress, so that one redraws.
function showProgress() {
  const nodes = shown() ? document.querySelectorAll('[data-packages-progress]') : [];
  if (nodes.length && state.packagesProgress) for (const n of nodes) n.textContent = state.packagesProgress;
  else rerender();
}

export async function loadPackages() {
  try {
    state.packages = await readGroup('packages', { fallback: t('errors.packages_list_failed') });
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
    state.packagesResults = await readGroup('packages', { view: 'search', query: { q }, fallback: t('errors.packages_search_failed') });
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
  const action = kindOf(job)[1];
  state.packagesBusy = { action, names: namesOf(job) };
  state.packagesProgress = lineOf(job);
  rerender();
  const end = await followJob(job, (j) => {
    const line = lineOf(j);
    const hadLine = Boolean(state.packagesProgress);
    state.packagesProgress = line;
    if (!hadLine || !line) rerender(); else showProgress();
  });
  const ok = end.state === 'done';
  const msgText = ok
    ? t(`settings.packages_done_${action}`)
    : errorText(problemOf(end), t('settings.packages_failed'));
  flashSettingsFeedback(msgText, ok ? 'ok' : 'warn');
  if (action === 'add') {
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
    const s = await startJob('packages', action, '', { packages: names });
    if (s.job && s.busy && kindOf(s.job)[0] !== 'packages') {
      errText = t('settings.packages_stack_busy');
    } else if (s.job) {
      job = s.job; // one that ran already is followed as it is: its action and names, not what was just pressed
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

const busyWith = (action, name) => {
  const b = state.packagesBusy;
  return Boolean(b && b.action === action && (!name || !b.names.length || b.names.includes(name)));
};

// The words under a package: what it is, or the last line of its job; showProgress() changes only that line
const rowWords = (desc, running) => {
  const progress = running && state.packagesProgress;
  return el('div', { class: progress ? 's-row-desc job-progress' : 's-row-desc', 'data-packages-progress': progress ? '' : null }, progress ? [progress] : withCode(desc));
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
  card.appendChild(el('div', { class: 's-block s-find-block' }, [
    el('div', { class: 's-search-bar' }, [
      input,
      el('div', { class: 's-search-bar-actions' }, [
        hasSearch && !state.packagesSearching
          ? el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.packages_clear'), onClick: () => clearSearch() })
          : null,
        searchBtn,
      ]),
    ]),
    state.packagesSearching ? el('div', { class: 's-row-desc', role: 'status', text: t('settings.packages_searching_desc') }) : null,
  ]));
  if (state.packagesSearchMsg && !state.packagesSearching) card.appendChild(makeOutcome({ tone: 'warn', text: state.packagesSearchMsg }));
  const res = state.packagesResults;
  if (res) {
    if (!res.results.length) card.appendChild(makeEmpty({ title: t('settings.packages_no_match'), desc: t('settings.packages_no_match_desc') }));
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
          rowWords(desc, installing),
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
      card.appendChild(el('div', { class: 's-row s-more' }, [
        el('div', { class: 's-row-desc', text: t('settings.packages_more', { shown: res.results.length, total: res.total }) }),
      ]));
    }
  }
  return makeGroup(t('settings.packages_find'), null, card, { desc: t('settings.packages_find_desc') });
}

function renderInstalled(data) {
  const blocked = Boolean(state.packagesBusy);
  const pkgs = Array.isArray(data.packages) ? data.packages : [];
  const outdated = pkgs.filter((p) => p.outdated);
  const card = el('div', { class: 's-card' });
  if (!pkgs.length) {
    card.appendChild(makeEmpty({ title: t('settings.packages_none'), desc: t(data.set_up ? 'settings.packages_none_desc' : 'settings.packages_none_not_set_up') }));
  }
  for (const p of pkgs) {
    const updating = busyWith('update', p.attr);
    const removing = busyWith('remove', p.attr);
    const running = updating || removing;
    const desc = [p.outdated ? '' : p.version, p.components && p.components.length ? t('settings.packages_with', { components: p.components.join(', ') }) : '', p.description]
      .filter(Boolean).join(' · ') || p.version || '';
    card.appendChild(el('div', { class: `s-row${running ? ' is-working' : ''}` }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', { class: 'addon-name', text: p.attr }),
          p.outdated ? el('span', { class: 's-badge warn', text: `${p.version || '?'} → ${p.available}` }) : null,
        ]),
        rowWords(desc, running),
      ]),
      el('div', { class: 'addon-actions' }, [
        p.outdated
          ? (updating
            ? makeBusyBtn(t('settings.packages_updating'))
            : el('button', {
              type: 'button', class: outdated.length > 1 ? 'sbtn-ghost' : 'sbtn-primary', text: t('settings.packages_update'),
              disabled: blocked ? 'disabled' : null, onClick: () => packagesAction('update', [p.attr]),
            }))
          : null,
        removing
          ? makeBusyBtn(t('settings.packages_removing'))
          : armedButton(p.attr, t('settings.packages_remove'), () => packagesAction('remove', [p.attr]),
            { cls: 'sbtn-ghost s-quiet', id: `packages-remove-${p.attr}`, disabled: blocked }),
      ]),
    ]));
  }
  // the index the versions come from, and the two actions on all: a newer index, and updating every package it has a newer version of
  const idx = data.index;
  const refreshing = busyWith('refresh');
  const updatingAll = busyWith('update') && !state.packagesBusy.names.length;
  const release = idx && typeof idx.release === 'string' ? idx.release.replace(/^nixpkgs-/, '') : '';
  const footerBusy = refreshing || updatingAll;
  card.appendChild(el('div', { class: `s-row${footerBusy ? ' is-working' : ''}` }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title', text: t('settings.packages_index_title') }),
      rowWords(idx && release ? t('settings.packages_index', { release, when: relativeTime(idx.fetched) }) : t('settings.packages_no_index'), footerBusy),
    ]),
    el('div', { class: 's-row-actions' }, [
      refreshing
        ? makeBusyBtn(t('settings.packages_checking'))
        : el('button', {
          type: 'button', class: 'sbtn-ghost', text: t('settings.packages_check'),
          title: t('settings.packages_check_title'), disabled: blocked ? 'disabled' : null, onClick: () => packagesAction('refresh'),
        }),
      outdated.length > 1
        ? (updatingAll
          ? makeBusyBtn(t('settings.packages_updating'), 'sbtn-primary')
          : el('button', {
            type: 'button', class: 'sbtn-primary', text: t('settings.packages_update_all', { count: outdated.length }),
            disabled: blocked ? 'disabled' : null, onClick: () => packagesAction('update'),
          }))
        : null,
    ]),
  ]));
  const outcome = blocked ? null : makeOutcome(state.packagesMessage);
  if (outcome) card.appendChild(outcome);
  return makeGroup(t('settings.packages_installed_title'), null, card, { desc: t('settings.packages_installed_desc') });
}

export function renderPackagesSection() {
  const data = state.packages;
  if (!data) {
    if (state.packagesError) return makeUnread(t('settings.packages_error'), state.packagesError, () => loadPackages());
    return makeSkeleton(t('settings.packages_loading'), [1, 3]);
  }
  if (data.available === false) return makeEmptyCard({ title: t('settings.box_too_old'), desc: t('settings.packages_unavailable') });
  const frag = document.createDocumentFragment();
  frag.appendChild(renderSearch());
  frag.appendChild(renderInstalled(data));
  return frag;
}
