// The Studio's toolbar (index.html .studio-dock): Usage, Previews and Settings at the bottom left. It is in the sidebar's
// foot on a desk, in the status bar while the sidebar is hidden, and in the foot of the sessions sheet on a phone. The panels'
// buttons are wired by page-panel.js ([data-panel]); this wires Settings ([data-open-settings]), closes the sessions sheet when
// one of its buttons is used, and keeps the Previews button's badge: how many shared previews answer, from GET /api/previews.
//
// The badge is read when the page loads and when it shows again, then polled while the page is visible: every 30 s while the person
// used the page (a key, a pointer, a wheel) in the last 10 minutes, every 5 minutes after that, and at once on the first input after
// such a quiet spell. The polls are background requests (background.js): a host's front door does not wake a sleeping VM for them,
// and a 503 it answers with leaves the badge as it was.

import { openSettings } from './settings.js';
import { t } from './i18n.js';
import { backgroundFetch, idleFor, watchInput } from './background.js';
import { boxNow } from './box-call.js';
import { rememberPreviews } from './link-router.js';

export const POLL_MS = 30000;
export const SLOW_AFTER_MS = 600000;
export const SLOW_POLL_MS = 300000;
let bound = false;
let lastPollAt = 0;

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

// whether a timer's poll is due: every POLL_MS while the person used the page lately, every SLOW_POLL_MS after SLOW_AFTER_MS without
// input (the timer ticks every POLL_MS; a tick a bit early still counts)
export function pollDue(now, lastAt, idleMs) {
  const every = idleMs >= SLOW_AFTER_MS ? SLOW_POLL_MS : POLL_MS;
  return now - lastAt >= every - 1000;
}

async function pollPreviews({ background = false } = {}) {
  if (typeof document === 'undefined' || document.hidden) return;
  lastPollAt = Date.now();
  try {
    const opts = { cache: 'no-store' };
    const r = await (background ? backgroundFetch('/api/previews', opts) : boxNow('/api/previews', opts));
    if (r.ok) {
      const data = await r.json();
      rememberPreviews(data);   // what a link to a preview is, for the installed app's link sheet (link-router.js)
      paintPreviewsBadge(previewsUp(data));
    }
  } catch (_) { /* keep the last count */ }
}

function timedPoll() {
  if (pollDue(Date.now(), lastPollAt, idleFor())) pollPreviews({ background: true });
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
  setInterval(timedPoll, POLL_MS);
  document.addEventListener('visibilitychange', () => pollPreviews());
  // back from a quiet spell (the slow pace skipped a poll): the badge is read now, not at the next slow tick; the input is the person's
  watchInput(() => {
    if (Date.now() - lastPollAt >= 2 * POLL_MS) pollPreviews();
  });
}
