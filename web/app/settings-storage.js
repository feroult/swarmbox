// Settings > Storage: disk usage breakdown (`swarmbox storage --json`) and cleanup actions (`swarmbox storage clean TARGET`) as
// THE job of the core's group `storage`. Every cleanup button asks for a second click; Docker/Podman volumes are
// never deleted here (Settings > Containers handles individual volumes).

import { readGroup } from './box-api.js';
import { state } from './state.js';
import { t, errorText } from './i18n.js';
import { followJob, lineOf, problemOf, startJob } from './jobs.js';
import { fmtBytes } from './settings-containers.js';
import { applyStorageNotice } from './storage-notice.js';
import {
  el, flashSettingsFeedback, makeBusyBtn, makeGroup, makeSettingRow, makeSkeleton, openSettings, renderSettingsBody,
} from './settings.js';
import { makeArming, makeEmptyCard, makeOutcome, makeRowWords, makeUnread } from './settings-parts.js';

const BUCKETS = ['system', 'containers', 'nix', 'caches', 'addons', 'agents', 'worktrees'];
const ACTIONS = ['containers', 'caches', 'nix', 'worktrees', 'agents'];
const shown = () => state.settingsOpen && state.settingsSection === 'storage';
const rerender = () => { if (shown()) renderSettingsBody(); };
const armedButton = makeArming(rerender);
const busyOn = (target) => Boolean(state.storageBusy && state.storageBusy.target === target);

export async function loadStorage() {
  try {
    const data = await readGroup('storage', { fallback: t('errors.storage_status_failed') });
    state.storageError = '';
    applyStorageNotice(data);
  } catch (err) {
    state.storageError = err.message || String(err);
  }
  rerender();
}

// followStorageJob(job): the page follows a storage cleanup job, started here or found running when Settings opened
export async function followStorageJob(job) {
  if (state.storageBusy) return;
  state.storageBusy = { target: job.target || '' };
  state.storageProgress = lineOf(job);
  rerender();
  const end = await followJob(job, (j) => { state.storageProgress = lineOf(j); rerender(); });
  const ok = end.state === 'done';
  const msgText = ok
    ? (end.message || '').split('\n').filter(Boolean).pop() || t('settings.storage_done')
    : errorText(problemOf(end), t('settings.storage_failed'));
  state.storageMessage = { tone: ok ? 'ok' : 'warn', text: msgText };
  flashSettingsFeedback(msgText, ok ? 'ok' : 'warn');
  state.storageBusy = null;
  state.storageProgress = '';
  await loadStorage();
}

async function clean(target) {
  if (state.storageBusy) return;
  state.storageBusy = { target };
  state.storageMessage = null;
  rerender();
  let job = null;
  let errText = '';
  try {
    const s = await startJob('storage', 'clean', target);
    if (s.job) job = s.job;
    else errText = errorText(s.error, t('settings.storage_failed'));
  } catch (err) {
    errText = err.message || t('settings.network_error');
  }
  if (errText) {
    state.storageMessage = { tone: 'warn', text: errText };
    flashSettingsFeedback(errText, 'warn');
  }
  state.storageBusy = null;
  if (job) await followStorageJob(job);
  else rerender();
}

// What there is of a bucket beside its size, in the tooltip of its name
function bucketDetail(key, b) {
  if (key === 'system') return t('settings.storage_bucket_system_detail');
  if (typeof b.detail === 'string' && b.detail) return b.detail;
  if (key === 'agents' && Number(b.old_versions) > 0) return t('settings.storage_bucket_old_versions', { n: Number(b.old_versions) });
  if (key === 'worktrees' && Number(b.count) > 0) return t('settings.storage_bucket_worktrees_count', { n: Number(b.count) });
  return '';
}

function renderDiskSummary(data) {
  const disk = data.disk || {};
  const buckets = data.buckets || {};
  const total = Number(disk.total) || 0;
  const used = Number(disk.used) || 0;
  const free = Number(disk.free) || 0;
  const pct = Math.round(Number(disk.percent) || (total > 0 ? (used / total) * 100 : 0));
  const level = ['ok', 'warn', 'critical'].includes(disk.level) ? disk.level : 'ok';
  const badgeTone = level === 'critical' ? 'danger' : level;
  const parts = BUCKETS.map((key) => ({ key, b: buckets[key] || {}, size: Number((buckets[key] || {}).size) || 0 })).filter((p) => p.size > 0);

  const card = el('div', { class: 's-card' }, [
    el('div', { class: 's-block' }, [
      el('div', { class: 'storage-head' }, [
        el('div', { class: 's-big', title: disk.path || null }, [
          fmtBytes(used), el('small', { text: t('settings.storage_used_of', { total: fmtBytes(total), free: fmtBytes(free) }) }),
        ]),
        el('span', { class: `s-badge ${badgeTone}`, text: t(`settings.storage_level_${level}`) }),
      ]),
      el('div', { class: 'storage-bar', role: 'img', 'aria-label': t('settings.storage_bar_label', { pct, free: fmtBytes(free) }) },
        total > 0 ? parts.map(({ key, size }) => el('span', {
          class: 'storage-seg', 'data-bucket': key, style: { width: `${Math.min(100, (size / total) * 100).toFixed(2)}%` },
          title: `${t(`settings.storage_bucket_${key}`)}: ${fmtBytes(size)}`,
        })) : []),
      el('ul', { class: 'storage-buckets' }, parts.map(({ key, b, size }) => el('li', { title: bucketDetail(key, b) || null }, [
        el('span', { class: 'storage-swatch', 'data-bucket': key, 'aria-hidden': 'true' }),
        el('span', { text: t(`settings.storage_bucket_${key}`) }),
        el('b', { text: fmtBytes(size) }),
      ]))),
    ]),
  ]);

  const refreshBtn = el('button', {
    type: 'button',
    class: 'sbtn-ghost',
    text: t('settings.storage_refresh'),
    disabled: state.storageBusy ? 'disabled' : null,
    onClick: () => loadStorage(),
  });
  return makeGroup(t('settings.storage_disk'), refreshBtn, card, { desc: t('settings.storage_disk_desc') });
}

function renderActions(data) {
  const buckets = data.buckets || {};
  const byId = new Map((Array.isArray(data.actions) ? data.actions : []).map((a) => [a.id, a]));
  const blocked = Boolean(state.storageBusy);
  let safeReclaimable = 0;

  const rows = ACTIONS.map((id) => {
    const b = buckets[id] || {};
    const act = byId.get(id) || { reclaimable: b.reclaimable, available: b.available };
    const available = act.available !== false;
    const reclaimable = typeof act.reclaimable === 'number' ? act.reclaimable : null;   // null: nobody knows before it is done
    const running = busyOn(id) || (busyOn('safe') && id === 'agents');
    if ((id === 'agents' || id === 'containers') && available && reclaimable !== null && reclaimable > 0) safeReclaimable += reclaimable;
    const nothing = !available || reclaimable === 0;
    const count = Number({ agents: b.old_versions, worktrees: b.count }[id]) || 0;
    return el('div', { class: `s-row${running ? ' is-working' : ''}${nothing && !running ? ' is-off' : ''}` }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', null, [t(`settings.storage_action_${id}_title`), count && !nothing ? el('span', { class: 's-count', text: String(count) }) : null]),
        ]),
        makeRowWords(t(`settings.storage_action_${id}_desc`), busyOn(id) && state.storageProgress),
      ]),
      running ? makeBusyBtn(t('settings.storage_cleaning'))
        : nothing ? el('span', { class: 's-row-none', text: t(available ? 'settings.storage_clean_zero' : 'settings.storage_unavailable_target') })
        : armedButton(`clean:${id}`, reclaimable ? t('settings.storage_clean_size', { size: fmtBytes(reclaimable) }) : t('settings.storage_clean_btn'),
          () => clean(id), { disabled: blocked, id: `storage-clean-${id}` }),
    ]);
  });

  const safeBusy = busyOn('safe');
  const safe = el('div', { class: `s-row${safeBusy ? ' is-working' : ''}` }, [
    el('div', { class: 's-row-info' }, [
      el('div', { class: 's-row-title', text: t('settings.storage_clean_safe') }),
      makeRowWords(t('settings.storage_clean_safe_desc'), safeBusy && state.storageProgress),
    ]),
    safeBusy
      ? makeBusyBtn(t('settings.storage_cleaning'), 'sbtn-primary')
      : armedButton('clean:safe', t('settings.storage_clean_safe_btn'), () => clean('safe'),
        { cls: 'sbtn-primary', disabled: blocked || !(safeReclaimable > 0), id: 'storage-clean-safe' }),
  ]);
  const volumes = makeSettingRow({
    title: t('settings.storage_volumes_title'),
    desc: t('settings.storage_volumes_desc'),
    control: el('button', { type: 'button', class: 'sbtn-ghost s-quiet', text: t('settings.storage_open_containers'), onClick: () => openSettings('containers') }),
  });
  const card = el('div', { class: 's-card' }, [safe, ...rows, volumes, blocked ? null : makeOutcome(state.storageMessage)]);
  return makeGroup(t('settings.storage_clean'), null, card, { desc: t('settings.storage_clean_desc') });
}

export function renderStorageSection() {
  const data = state.storage;
  if (!data) {
    if (state.storageError) return makeUnread(t('settings.storage_error'), state.storageError, () => loadStorage());
    return makeSkeleton(t('settings.storage_loading'), [2, 5]);
  }
  if (data.available === false) return makeEmptyCard({ title: t('settings.box_too_old'), desc: t('settings.storage_unavailable') });
  const frag = document.createDocumentFragment();
  frag.appendChild(renderDiskSummary(data));
  frag.appendChild(renderActions(data));
  return frag;
}
