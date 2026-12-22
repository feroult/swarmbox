// Settings > Storage: disk usage breakdown (`swarmbox-disk status --json`) and cleanup actions (`swarmbox-disk clean TARGET`) as
// THE job of storage (jobs.mjs key `storage`). Every cleanup button asks for a second click (armed 4 s); Docker/Podman volumes are
// never deleted here (Settings > Containers handles individual volumes).

import { boxFetch } from './box-call.js';
import { state } from './state.js';
import { t, errorText } from './i18n.js';
import { followJob, startJob } from './jobs.js';
import { fmtBytes } from './settings-containers.js';
import { applyStorageNotice } from './storage-notice.js';
import {
  el, flashSettingsFeedback, makeBusyBtn, makeGroup, makeSkeleton, openSettings, renderSettingsBody,
} from './settings.js';

export const STORAGE_JOB = 'storage';
const BUCKETS = ['containers', 'nix', 'worktrees', 'addons', 'agents', 'caches', 'system'];
const ACTIONS = ['containers', 'nix', 'worktrees', 'agents', 'caches'];
const armed = new Map();   // `clean:<target>` -> timer: every cleanup asks for a second click
const shown = () => state.settingsOpen && state.settingsSection === 'storage';
const rerender = () => { if (shown()) renderSettingsBody(); };
const jobLine = (job) => ((job && job.progress) || '').replace(/^swarmbox-disk: /, '');
const busyOn = (target) => Boolean(state.storageBusy && state.storageBusy.target === target);

export async function loadStorage() {
  try {
    const r = await boxFetch('/api/storage', { cache: 'no-store' });
    const data = await r.json();
    if (!r.ok) throw new Error(errorText(data, t('errors.storage_status_failed')));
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
  state.storageProgress = jobLine(job);
  rerender();
  const end = await followJob(job, (j) => { state.storageProgress = jobLine(j); rerender(); });
  const ok = end.state === 'ok';
  const msgText = ok
    ? (end.message || '').split('\n').filter(Boolean).pop() || t('settings.storage_done')
    : errorText(end, t('settings.storage_failed'));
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
    const s = await startJob('/api/storage/clean', { target });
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

// armedButton(key, label, onConfirm, opts): the first click arms it (Confirm, red), the second runs onConfirm; it disarms after 4 s
function armedButton(key, label, onConfirm, { title = null, primary = false, disabled = false, id = null } = {}) {
  const isArmed = armed.has(key);
  const baseClass = primary ? 'sbtn-primary' : 'sbtn-ghost';
  return el('button', {
    type: 'button',
    id,
    class: isArmed ? `${baseClass} sbtn-danger` : baseClass,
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

function bucketDetail(key, b) {
  if (!b) return '';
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
  const badgeTone = level === 'critical' ? 'danger' : level === 'warn' ? 'warn' : 'ok';

  const bar = el('div', {
    class: 'storage-bar',
    role: 'img',
    'aria-label': t('settings.storage_bar_label', { pct, free: fmtBytes(free) }),
  });
  for (const key of BUCKETS) {
    const size = Number(buckets[key] && buckets[key].size) || 0;
    if (size <= 0 || total <= 0) continue;
    const widthPct = Math.min(100, (size / total) * 100);
    bar.appendChild(el('span', {
      class: 'storage-seg',
      'data-bucket': key,
      style: { width: `${widthPct.toFixed(2)}%` },
      title: `${t(`settings.storage_bucket_${key}`)}: ${fmtBytes(size)}`,
    }));
  }

  const grid = el('div', { class: 'storage-buckets' }, BUCKETS.map((key) => {
    const b = buckets[key] || { size: 0 };
    const size = Number(b.size) || 0;
    const detail = bucketDetail(key, b);
    return el('div', { class: 'storage-bucket' }, [
      el('span', { class: 'storage-swatch', 'data-bucket': key, 'aria-hidden': 'true' }),
      el('div', { class: 'storage-bucket-info' }, [
        el('div', { class: 'storage-bucket-top' }, [
          el('span', { class: 'storage-bucket-name', text: t(`settings.storage_bucket_${key}`) }),
          el('span', { class: 'storage-bucket-size', text: fmtBytes(size) }),
        ]),
        detail ? el('div', { class: 'storage-bucket-detail', text: detail, title: detail }) : null,
      ]),
    ]);
  }));

  const card = el('div', { class: 's-card' }, [
    el('div', { class: 's-row s-row-col storage-summary' }, [
      el('div', { class: 'storage-head' }, [
        el('span', { class: 'storage-used', text: t('settings.storage_used_of', { used: fmtBytes(used), total: fmtBytes(total), pct }) }),
        el('span', { class: `s-badge ${badgeTone}`, text: t(`settings.storage_level_${level}`) }),
      ]),
      el('div', { class: 's-row-desc', text: t('settings.storage_free_space', { free: fmtBytes(free), path: disk.path || '/home/agent' }) }),
      bar,
      grid,
    ]),
  ]);

  const refreshBtn = el('button', {
    type: 'button',
    class: 'sbtn-ghost',
    text: t('settings.storage_refresh'),
    disabled: state.storageBusy ? 'disabled' : null,
    onClick: () => loadStorage(),
  });
  return makeGroup(t('settings.storage_disk'), refreshBtn, card);
}

function renderActions(data) {
  const buckets = data.buckets || {};
  const byId = new Map((Array.isArray(data.actions) ? data.actions : []).map((a) => [a.id, a]));
  const blocked = Boolean(state.storageBusy);
  const card = el('div', { class: 's-card' });

  let safeReclaimable = 0;

  for (const id of ACTIONS) {
    const b = buckets[id] || {};
    const act = byId.get(id) || {
      id,
      reclaimable: b.reclaimable === undefined ? null : b.reclaimable,
      available: b.available !== false,
      safe: id === 'agents' || id === 'caches',
    };
    const available = act.available !== false;
    const reclaimable = typeof act.reclaimable === 'number' ? act.reclaimable : null;
    const running = busyOn(id) || (busyOn('safe') && id === 'agents');
    if ((id === 'agents' || id === 'containers') && available && reclaimable !== null && reclaimable > 0) {
      safeReclaimable += reclaimable;
    }

    let badge = null;
    if (!available) {
      badge = el('span', { class: 's-badge muted', text: t('settings.storage_unavailable_target') });
    } else if (reclaimable !== null && reclaimable > 0) {
      badge = el('span', { class: 's-badge warn', text: t('settings.storage_reclaimable', { size: fmtBytes(reclaimable) }) });
    } else if (reclaimable === 0) {
      badge = el('span', { class: 's-badge ok', text: t('settings.storage_clean_zero') });
    } else if (Number(b.size) > 0) {
      badge = el('span', { class: 's-badge muted', text: fmtBytes(b.size) });
    }

    card.appendChild(el('div', { class: `s-row${running ? ' is-working' : ''}` }, [
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-title' }, [
          el('span', { text: t(`settings.storage_action_${id}_title`) }),
          badge,
        ]),
        el('div', {
          class: running && state.storageProgress ? 's-row-desc job-progress' : 's-row-desc',
          text: running && state.storageProgress ? state.storageProgress : t(`settings.storage_action_${id}_desc`),
        }),
      ]),
      running
        ? makeBusyBtn(t('settings.storage_cleaning'))
        : armedButton(`clean:${id}`, t('settings.storage_clean_btn'), () => clean(id),
          { disabled: blocked || !available || reclaimable === 0, id: `storage-clean-${id}` }),
    ]));
  }

  const safeBusy = busyOn('safe');
  const msg = state.storageMessage;
  const canSafe = safeReclaimable > 0;
  card.appendChild(el('div', { class: `s-row${safeBusy ? ' is-working' : ''}` }, [
    el('div', {
      class: safeBusy && state.storageProgress ? 's-row-desc job-progress' : 's-row-desc',
      role: state.storageBusy ? null : 'status',
      'aria-live': state.storageBusy ? null : 'polite',
      'data-tone': !state.storageBusy && msg ? msg.tone : null,
      text: safeBusy && state.storageProgress ? state.storageProgress : msg ? msg.text : t('settings.storage_clean_safe_desc'),
    }),
    el('div', { class: 'addon-actions' }, [
      safeBusy
        ? makeBusyBtn(t('settings.storage_cleaning'), 'sbtn-primary')
        : armedButton('clean:safe', t('settings.storage_clean_safe'), () => clean('safe'),
          { primary: true, disabled: blocked || !canSafe, id: 'storage-clean-safe' }),
    ]),
  ]));

  return makeGroup(t('settings.storage_clean'), null, card);
}

export function renderStorageSection() {
  const data = state.storage;
  if (!data) {
    if (state.storageError) {
      return el('div', { class: 's-note', 'data-tone': 'error' }, [
        el('span', { class: 'status-dot', 'data-state': 'error' }),
        el('span', { text: t('settings.storage_error', { error: state.storageError }) }),
        el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.retry'), onClick: () => loadStorage() }),
      ]);
    }
    return makeSkeleton(t('settings.storage_loading'), [1, 5]);
  }
  if (data.available === false) return el('div', { class: 's-note', text: t('settings.storage_unavailable') });
  const frag = document.createDocumentFragment();
  frag.appendChild(renderDiskSummary(data));
  frag.appendChild(renderActions(data));
  frag.appendChild(el('div', { class: 's-note' }, [
    el('span', { text: t('settings.storage_volumes_note') }),
    el('button', {
      type: 'button',
      class: 'box-link',
      text: t('settings.storage_open_containers'),
      onClick: () => openSettings('containers'),
    }),
    el('span', { text: t('settings.storage_cli_note') }),
  ]));
  return frag;
}
