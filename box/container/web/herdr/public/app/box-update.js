// A newer SwarmBox is out: what the page says outside Settings (docs/warden-design.md, "Knowing there is a newer release"). Three
// levels, from the quietest: a dot on every Settings button and on Settings › System, a pill in the sidebar (both while the release
// is on offer), and a toast once per release (this browser remembers which it announced), never over an open dialog. Each one leads
// to Settings › System, where the Box card has the changelog and Update. The data is GET /api/box/update (the last check, never the
// network: the gateway checks by itself every 6 h), read a few seconds after the page loads and every hour while the page shows (a
// hidden tab skips the hour, and reads it when it shows again if the last read is an hour old); Settings refreshes it too (loadBox,
// Check now, Skip). The hourly read is a background request (background.js): a host's front door does not wake a sleeping VM for it.

import { state } from './state.js';
import { t } from './i18n.js';
import { el } from './dom.js';
import { showActionToast } from './ui-chrome.js';
import { openSettings } from './settings.js';
import { backgroundFetch } from './background.js';
import { boxNow } from './box-call.js';

const FIRST_MS = 4000;
const EVERY_MS = 3600000;
const ANNOUNCED_KEY = 'swarmbox.update.announced';

/** Whether a release is on offer: newer than the box, and not the one the user skipped. */
export function updateOffered(u) {
  return updateShown(u) && u.failed !== u.latest;
}

/** The newest release is shown in Settings (also one that just failed to come up here: as such, with Skip first) but news it is not
 *  then: the dot, the pill and the toast are for updateOffered only. */
export function updateShown(u) {
  return Boolean(u && u.newer && u.latest && !(u.prefs && u.prefs.skip === u.latest));
}

/** Takes an answer of /api/box/update (or the update part of /api/box) and shows what it says everywhere. */
export function applyBoxUpdate(u) {
  state.boxUpdate = u && typeof u === 'object' ? u : null;
  paint();
}

function dotIn(node, on) {
  let dot = [...node.children].find((c) => c.classList && c.classList.contains('update-dot'));
  if (on && !dot) {
    dot = el('span', { class: 'update-dot', 'aria-hidden': 'true' });
    node.appendChild(dot);
  }
  if (!on && dot) dot.remove();
}

function paint() {
  if (typeof document === 'undefined' || typeof document.querySelectorAll !== 'function') return;
  const u = state.boxUpdate;
  const on = updateOffered(u);
  const words = on ? t('chrome.update_available', { version: u.latest }) : '';
  for (const b of document.querySelectorAll('[data-open-settings]')) {
    dotIn(b, on);
    // the button's name says it too (a dot is not read out)
    if (on) b.setAttribute('aria-description', words);
    else b.removeAttribute('aria-description');
  }
  const nav = document.querySelector('.snav-item[data-section="system"]');
  if (nav) dotIn(nav, on);
  paintPill(on, u);
  if (on) announce(u);
}

// The pill at the foot of the sidebar, above the connection pill: made once, shown while a release is on offer
function paintPill(on, u) {
  const foot = document.querySelector('.sidebar-foot');
  if (!foot) return;
  let pill = document.getElementById('sidebar-update');
  if (!pill) {
    pill = el('button', { type: 'button', id: 'sidebar-update', class: 'update-pill hidden', onClick: () => openSettings('system') }, [
      el('span', { class: 'update-pill-dot', 'aria-hidden': 'true' }),
      el('span', { class: 'update-pill-text' }, [el('b'), el('span')]),
    ]);
    foot.prepend(pill);
  }
  pill.classList.toggle('hidden', !on);
  if (!on) return;
  pill.querySelector('.update-pill-text b').textContent = t('chrome.update_available', { version: u.latest });
  pill.querySelector('.update-pill-text span').textContent = t('chrome.update_see');
  pill.title = t('chrome.update_pill_title');
}

// once per release: this browser keeps which one it announced; never over a dialog or when the page is not looked at
function announce(u) {
  let last = '';
  try { last = localStorage.getItem(ANNOUNCED_KEY) || ''; } catch (_) {}
  if (last === u.latest) return;
  if (state.settingsOpen || state.popoverOpen || document.visibilityState === 'hidden') return;
  try { localStorage.setItem(ANNOUNCED_KEY, u.latest); } catch (_) {}
  showActionToast(t('chrome.update_toast', { version: u.latest }), [
    { label: t('chrome.update_toast_later') },
    { label: t('chrome.update_toast_see'), primary: true, onClick: () => openSettings('system') },
  ], 20000);
}

let lastReadAt = 0;

/** Reads /api/box/update and shows it; { background: true } when a timer asks (background.js). A failure, a 503 of a host that let
 *  a sleeping VM sleep included, keeps what the page shows. */
export async function loadBoxUpdate({ background = false } = {}) {
  lastReadAt = Date.now();
  try {
    const opts = { cache: 'no-store' };
    const r = await (background ? backgroundFetch('/api/box/update', opts) : boxNow('/api/box/update', opts));
    if (!r.ok) return;
    applyBoxUpdate(await r.json());
  } catch (_) {}
}

const hidden = () => typeof document !== 'undefined' && document.visibilityState === 'hidden';

// the timers' read: never while the tab is hidden
function timedRead() {
  if (hidden()) return;
  loadBoxUpdate({ background: true });
}

export function initBoxUpdate() {
  setTimeout(() => loadBoxUpdate(), FIRST_MS);   // the page's load: a person opened it
  setInterval(timedRead, EVERY_MS);
  if (typeof document !== 'undefined' && typeof document.addEventListener === 'function') {
    // the tab shows again after an hourly read was skipped: read now (a person looks at it)
    document.addEventListener('visibilitychange', () => {
      if (!hidden() && lastReadAt && Date.now() - lastReadAt >= EVERY_MS) loadBoxUpdate();
    });
  }
}
