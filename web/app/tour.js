// The first-run tour: a short guided overlay (tabs, worktrees, Sysop, Studio toolbar) shown once to a new browser, dismissible at
// any step (Esc, Skip, a click outside the card), and replayed from Settings › Appearance or the command palette.
//
// A step points at the first of its targets that is on screen (the desktop and phone layouts show different controls) and lights
// it up; a step with none visible, or no targets, shows its card in the middle. The words are the `tour` namespace of the catalogs.
// "Seen" is kept in this browser's localStorage. A browser that already holds the Web Studio's layout or terminal choices is not
// new, and never gets the tour on its own.

import { t } from './i18n.js';

export const TOUR_SEEN_KEY = 'swarmbox-herdr-tour-seen';

// Keys only a person's own choice writes (a panel toggled, a terminal setting): their presence means the Studio was used before.
export const RETURNING_KEYS = [
  'swarmbox-herdr-sidebar-open',
  'swarmbox-herdr-sysop-open',
  'swarmbox-herdr-font-offset',
  'swarmbox-herdr-ui-size',
  'swarmbox-herdr-lh',
  'swarmbox-herdr-cursor-style',
  'swarmbox-herdr-cursor-blink',
  'swarmbox-herdr-scrollback',
];

export const TOUR_STEPS = [
  { id: 'welcome', title: 'tour.welcome_title', body: 'tour.welcome_body', phoneBody: 'tour.welcome_body_phone', targets: [] },
  { id: 'tabs', title: 'tour.tabs_title', body: 'tour.tabs_body', targets: ['#sidebar-agents-section', '#sidebar-shells-section', '#btn-mobile-switcher'] },
  { id: 'worktrees', title: 'tour.worktrees_title', body: 'tour.worktrees_body', targets: ['#btn-new-agent'] },
  { id: 'sysop', title: 'tour.sysop_title', body: 'tour.sysop_body', targets: ['#sysop-panel', '#btn-toggle-sysop', '#mobile-capsule'] },
  { id: 'toolbar', title: 'tour.toolbar_title', body: 'tour.toolbar_body', targets: ['.studio-dock-side', '.studio-dock-status', '#btn-mobile-switcher'] },
];

export function isPhoneLayout(win = typeof window !== 'undefined' ? window : null) {
  if (!win) return false;
  if (typeof win.innerWidth === 'number' && win.innerWidth <= 860) return true;
  if (typeof win.matchMedia === 'function') {
    try { if (win.matchMedia('(pointer: coarse)').matches) return true; } catch (_) {}
  }
  return false;
}

function defaultStorage() {
  try { return typeof localStorage !== 'undefined' ? localStorage : null; } catch (_) { return null; }
}

function read(storage, key) {
  try { return storage ? storage.getItem(key) : null; } catch (_) { return null; }
}

export function tourSeen(storage = defaultStorage()) {
  return read(storage, TOUR_SEEN_KEY) === '1';
}

export function markTourSeen(storage = defaultStorage()) {
  try { if (storage) storage.setItem(TOUR_SEEN_KEY, '1'); } catch (_) {}
}

// Whether the tour starts on its own: never seen, and nothing says this browser used the Studio before. A returning browser is
// marked seen at once, so the answer does not change once the person starts choosing things.
export function shouldAutoStart(storage = defaultStorage()) {
  if (!storage || tourSeen(storage)) return false;
  if (RETURNING_KEYS.some((k) => read(storage, k) !== null)) {
    markTourSeen(storage);
    return false;
  }
  return true;
}

// Where the card goes for a lit target `rect` ({ left, top, width, height }, or null) in a viewport of `vw` x `vh`: below the
// target when it fits, else above, else beside it; always inside the viewport by `margin`. Null rect: the middle of the screen.
export function placeCard(rect, card, vw, vh, margin = 12, gap = 12) {
  const clamp = (v, lo, hi) => Math.max(lo, Math.min(v, Math.max(lo, hi)));
  if (!rect) {
    return { left: Math.round(clamp((vw - card.width) / 2, margin, vw - card.width - margin)),
      top: Math.round(clamp((vh - card.height) / 2, margin, vh - card.height - margin)), side: 'center' };
  }
  let side;
  let top;
  let left = rect.left + rect.width / 2 - card.width / 2;
  if (rect.top + rect.height + gap + card.height + margin <= vh) {
    side = 'below'; top = rect.top + rect.height + gap;
  } else if (rect.top - gap - card.height >= margin) {
    side = 'above'; top = rect.top - gap - card.height;
  } else {
    top = rect.top + rect.height / 2 - card.height / 2;
    if (rect.left + rect.width + gap + card.width + margin <= vw) { side = 'right'; left = rect.left + rect.width + gap; }
    else { side = 'left'; left = rect.left - gap - card.width; }
  }
  return {
    left: Math.round(clamp(left, margin, vw - card.width - margin)),
    top: Math.round(clamp(top, margin, vh - card.height - margin)),
    side,
  };
}

// The first of a step's targets that is on screen, or null: a hidden control has an empty box, an empty list (no agents yet)
// one too thin to point at, and a control inside a collapsed overflow:hidden container (like a hidden sidebar) is clipped out.
const MIN_TARGET_PX = 16;
function clippedByAncestor(node, win) {
  if (!win || typeof win.getComputedStyle !== 'function') return false;
  for (let p = node.parentElement; p && p !== win.document?.body; p = p.parentElement) {
    const cs = win.getComputedStyle(p);
    if (cs && (cs.overflow === 'hidden' || cs.overflow === 'clip' || cs.overflowX === 'hidden' || cs.overflowX === 'clip')) {
      const pr = p.getBoundingClientRect();
      if (pr.width < MIN_TARGET_PX || pr.height < MIN_TARGET_PX) return true;
    }
  }
  return false;
}

export function findTarget(step, doc = document) {
  const win = doc.defaultView || (typeof window !== 'undefined' ? window : null);
  for (const sel of step.targets || []) {
    const node = doc.querySelector(sel);
    if (!node || typeof node.getBoundingClientRect !== 'function') continue;
    const r = node.getBoundingClientRect();
    if (r.width < MIN_TARGET_PX || r.height < MIN_TARGET_PX) continue;
    if (typeof r.right === 'number' && r.right <= 0) continue;
    if (typeof r.bottom === 'number' && r.bottom <= 0) continue;
    // A sheet slid off the screen (the phone's closed Sysop panel sits below the bottom edge) is not on screen either.
    if (win && typeof win.innerHeight === 'number' && r.top >= win.innerHeight) continue;
    if (win && typeof win.innerWidth === 'number' && r.left >= win.innerWidth) continue;
    if (clippedByAncestor(node, win)) continue;
    return node;
  }
  return null;
}

let active = null;

export function tourOpen() {
  return active !== null;
}

function h(doc, tag, cls, text) {
  const n = doc.createElement(tag);
  if (cls) n.className = cls;
  if (text !== undefined) n.textContent = text;
  return n;
}

// Opens the tour at its first step; ends any tour already open. `onClose` runs once, when it ends (finished or skipped).
export function startTour({ doc = document, storage = defaultStorage(), onClose = null } = {}) {
  if (active) active.close();
  const win = doc.defaultView || window;
  const layer = h(doc, 'div', 'tour-layer');
  const spot = h(doc, 'div', 'tour-spot');
  const card = h(doc, 'div', 'tour-card');
  card.setAttribute('role', 'dialog');
  card.setAttribute('aria-modal', 'true');
  card.setAttribute('aria-labelledby', 'tour-title');
  card.setAttribute('aria-describedby', 'tour-body');
  const progress = h(doc, 'div', 'tour-progress');
  const title = h(doc, 'h2', 'tour-title');
  title.id = 'tour-title';
  const body = h(doc, 'p', 'tour-body');
  body.id = 'tour-body';
  const dots = h(doc, 'div', 'tour-dots');
  dots.setAttribute('aria-hidden', 'true');
  const actionsRow = h(doc, 'div', 'tour-actions');
  const btnSkip = h(doc, 'button', 'sbtn-ghost s-quiet tour-skip', t('tour.skip'));
  const btnBack = h(doc, 'button', 'sbtn-ghost tour-back', t('tour.back'));
  const btnNext = h(doc, 'button', 'sbtn-primary tour-next');
  for (const b of [btnSkip, btnBack, btnNext]) b.type = 'button';
  actionsRow.append(btnSkip, btnBack, btnNext);
  const top = h(doc, 'div', 'tour-head');
  top.append(progress, dots);
  card.append(top, title, body, actionsRow);
  layer.append(spot, card);
  doc.body.appendChild(layer);

  let index = 0;
  const lastFocus = doc.activeElement;

  function position() {
    const step = TOUR_STEPS[index];
    const target = findTarget(step, doc);
    const lr = typeof layer.getBoundingClientRect === 'function' ? layer.getBoundingClientRect() : null;
    const vw = (lr && lr.width) || win.innerWidth;
    const vh = (lr && lr.height) || win.innerHeight;
    let rect = null;
    if (target) {
      const r = target.getBoundingClientRect();
      const pad = 6;
      // Kept inside the viewport, so a target at its edge (the Sysop panel, full height on the right) keeps its whole ring.
      const left = Math.max(2, r.left - pad);
      const top = Math.max(2, r.top - pad);
      const right = Math.min(vw - 2, r.left + r.width + pad);
      const bottom = Math.min(vh - 2, r.top + r.height + pad);
      rect = { left, top, width: right - left, height: bottom - top };
      Object.assign(spot.style, { left: `${rect.left}px`, top: `${rect.top}px`, width: `${rect.width}px`, height: `${rect.height}px` });
    }
    layer.dataset.lit = target ? '1' : '0';
    const box = card.getBoundingClientRect();
    const at = placeCard(rect, { width: box.width || 340, height: box.height || 200 }, vw, vh);
    card.style.left = `${at.left}px`;
    card.style.top = `${at.top}px`;
    card.dataset.side = at.side;
  }

  function render() {
    const step = TOUR_STEPS[index];
    const last = index === TOUR_STEPS.length - 1;
    progress.textContent = t('tour.progress', { n: index + 1, total: TOUR_STEPS.length });
    title.textContent = t(step.title);
    body.textContent = t(step.phoneBody && isPhoneLayout(win) ? step.phoneBody : step.body);
    dots.replaceChildren(...TOUR_STEPS.map((_, i) => h(doc, 'i', i === index ? 'on' : '')));
    btnBack.hidden = index === 0;
    btnNext.textContent = last ? t('tour.done') : t('tour.next');
    card.dataset.step = step.id;
    position();
    btnNext.focus();
  }

  const ro = typeof ResizeObserver === 'function' ? new ResizeObserver(() => position()) : null;
  if (ro) ro.observe(layer);

  function close(finished = false) {
    if (active !== ctl) return;
    active = null;
    markTourSeen(storage);
    if (ro) ro.disconnect();
    win.removeEventListener('resize', position);
    doc.removeEventListener('keydown', onKey, true);
    layer.remove();
    if (lastFocus && typeof lastFocus.focus === 'function') lastFocus.focus();
    if (typeof onClose === 'function') onClose({ finished: Boolean(finished) });
  }

  function go(delta) {
    const next = index + delta;
    if (next < 0) return;
    if (next >= TOUR_STEPS.length) { close(true); return; }
    index = next;
    render();
  }

  function onKey(e) {
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); close(false); return; }
    if (e.key === 'ArrowRight') { e.preventDefault(); e.stopPropagation(); go(1); return; }
    if (e.key === 'ArrowLeft') { e.preventDefault(); e.stopPropagation(); go(-1); return; }
    if (e.key === 'Tab') {
      // Keep the focus on the card's buttons while the tour is open.
      const btns = [btnSkip, btnBack, btnNext].filter((b) => !b.hidden);
      const at = btns.indexOf(doc.activeElement);
      e.preventDefault();
      btns[(at + (e.shiftKey ? btns.length - 1 : 1)) % btns.length].focus();
    }
  }

  btnSkip.addEventListener('click', () => close(false));
  btnBack.addEventListener('click', () => go(-1));
  btnNext.addEventListener('click', () => go(1));
  layer.addEventListener('click', (e) => { if (e.target === layer || e.target === spot) close(false); });
  win.addEventListener('resize', position);
  doc.addEventListener('keydown', onKey, true);

  const ctl = { close, next: () => go(1), back: () => go(-1), step: () => TOUR_STEPS[index].id };
  active = ctl;
  render();
  return ctl;
}

// At boot, once the page is ready: the tour for a new browser, after a short pause so the layout has settled.
export function maybeStartTour({ delayMs = 600, onClose = null } = {}) {
  if (!shouldAutoStart()) return false;
  setTimeout(() => { if (!active && !tourSeen()) startTour({ onClose }); }, delayMs);
  return true;
}
