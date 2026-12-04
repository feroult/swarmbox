// The Studio's toolbar (index.html .studio-dock): Usage, Previews and Settings at the bottom left. It is in the sidebar's
// foot on a desk, in the status bar while the sidebar is hidden, and in the foot of the sessions sheet on a phone. The panels'
// buttons are wired by page-panel.js ([data-panel]); this wires Settings ([data-open-settings]), closes the sessions sheet when
// one of its buttons is used, and keeps the Previews button's badge: how many shared previews answer, from GET /api/previews,
// polled while the page is visible.

import { openSettings } from './settings.js';
import { t } from './i18n.js';

const POLL_MS = 30000;
let bound = false;

export function previewsUp(data) {
  const list = data && Array.isArray(data.previews) ? data.previews : [];
  return list.filter((p) => p && p.shared && p.status === 'up').length;
}

export function paintPreviewsBadge(n, root = document) {
  const count = n > 0 ? n : 0;
  for (const b of root.querySelectorAll('[data-previews-up]')) {
    b.setAttribute?.('aria-hidden', 'true');
    b.textContent = count > 9 ? '9+' : String(count);
    b.classList.toggle('hidden', count === 0);
    const btn = b.closest?.('[data-panel="previews"]') || b.parentElement;
    if (btn) {
      if (count > 0) btn.setAttribute?.('aria-label', t('page.previews_dock_up', { n: count }));
      else btn.removeAttribute?.('aria-label');
    }
  }
}

async function pollPreviews() {
  if (typeof document === 'undefined' || document.hidden) return;
  try {
    const r = await fetch('/api/previews', { cache: 'no-store' });
    if (r.ok) paintPreviewsBadge(previewsUp(await r.json()));
  } catch (_) { /* keep the last count */ }
}

export function initStudioDock({ closeSheet } = {}) {
  if (bound || typeof document === 'undefined') return;
  bound = true;
  for (const b of document.querySelectorAll('[data-open-settings]')) b.addEventListener('click', () => openSettings());
  if (typeof closeSheet === 'function') {
    for (const b of document.querySelectorAll('.studio-dock-sheet .dock-btn')) b.addEventListener('click', () => closeSheet());
  }
  for (const b of document.querySelectorAll('[data-previews-up]')) b.setAttribute?.('aria-hidden', 'true');
  pollPreviews();
  setInterval(pollPreviews, POLL_MS);
  document.addEventListener('visibilitychange', pollPreviews);
}
