// Quiet low-disk indicator: polls GET /api/storage lazily (60 s after load and hourly while the tab is visible) as a background
// request (X-SwarmBox-Background: 1, background.js), so a host's front door never wakes a sleeping VM for it and a 503 or error is
// ignored quietly. When disk.level is 'warn' or 'critical', shows a subtle pill in the sidebar foot and a dot on Settings and
// Settings › Storage; clicking opens Settings › Storage.

import { state } from './state.js';
import { t } from './i18n.js';
import { el } from './dom.js';
import { backgroundFetch } from './background.js';
import { openSettings } from './settings.js';
import { fmtBytes } from './settings-containers.js';

const FIRST_MS = 60000;
const EVERY_MS = 3600000;

/** 'warn' | 'critical' when the box reports low disk space, else ''. */
export function storageNoticeLevel(data) {
  const level = data && data.available !== false && data.disk ? data.disk.level : '';
  return level === 'warn' || level === 'critical' ? level : '';
}

/** Updates the low-disk indicator everywhere from a GET /api/storage answer. */
export function applyStorageNotice(data) {
  if (data && typeof data === 'object') state.storage = data;
  paint();
}

function dotIn(node, level) {
  let dot = [...node.children].find((c) => c.classList && c.classList.contains('storage-dot'));
  if (level) {
    if (!dot) {
      dot = el('span', { class: 'storage-dot', 'aria-hidden': 'true' });
      node.appendChild(dot);
    }
    dot.dataset.level = level;
  } else if (dot) {
    dot.remove();
  }
}

function paint() {
  if (typeof document === 'undefined' || typeof document.querySelectorAll !== 'function') return;
  const data = state.storage;
  const level = storageNoticeLevel(data);
  const disk = data && data.disk ? data.disk : null;
  for (const b of document.querySelectorAll('[data-open-settings]')) {
    dotIn(b, level);
  }
  const nav = document.querySelector('.snav-item[data-section="storage"]');
  if (nav) dotIn(nav, level);
  paintPill(level, disk);
}

// The pill at the foot of the sidebar, matching the update pill style: made once, shown only on warn or critical
function paintPill(level, disk) {
  const foot = document.querySelector('.sidebar-foot');
  if (!foot) return;
  let pill = document.getElementById('sidebar-storage');
  if (!pill) {
    pill = el('button', { type: 'button', id: 'sidebar-storage', class: 'storage-pill hidden', onClick: () => openSettings('storage') }, [
      el('span', { class: 'storage-pill-dot', 'aria-hidden': 'true' }),
      el('span', { class: 'storage-pill-text' }, [el('b'), el('span')]),
    ]);
    foot.prepend(pill);
  }
  pill.classList.toggle('hidden', !level);
  if (!level) return;
  pill.dataset.level = level;
  pill.querySelector('.storage-pill-text b').textContent = t(level === 'critical' ? 'chrome.disk_critical' : 'chrome.disk_low');
  pill.querySelector('.storage-pill-text span').textContent = t('chrome.disk_free_left', { free: fmtBytes(disk ? disk.free : 0) });
  pill.title = t('chrome.disk_pill_title');
}

let lastReadAt = 0;
const hidden = () => typeof document !== 'undefined' && document.visibilityState === 'hidden';

/** Background read of /api/storage: skipped while hidden; errors and 503s (sleeping VM) are ignored quietly. */
export async function pollStorage() {
  if (hidden()) return;
  lastReadAt = Date.now();
  try {
    const r = await backgroundFetch('/api/storage', { cache: 'no-store' });
    if (!r.ok) return;
    applyStorageNotice(await r.json());
  } catch (_) {}
}

export function initStorageNotice() {
  setTimeout(() => pollStorage(), FIRST_MS);
  setInterval(() => pollStorage(), EVERY_MS);
  if (typeof document !== 'undefined' && typeof document.addEventListener === 'function') {
    document.addEventListener('visibilitychange', () => {
      if (!hidden() && lastReadAt && Date.now() - lastReadAt >= EVERY_MS) pollStorage();
    });
  }
}
