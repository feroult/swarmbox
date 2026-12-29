// The Sysop chat's own text size on a touch screen: a two-finger pinch over the conversation makes its words bigger or
// smaller (they reflow: no optical zoom, no sideways pan), a two-finger double tap puts them back to 100%. The size is
// kept on this device. It scales the --fs-* type steps inside the feed only (the head and the composer stay as they
// are), and the words under the fingers stay where they are while the text reflows.

const KEY = 'swarmbox.sysop.textScale.v1';
const MIN = 0.85;
const MAX = 2;
const STEP = 0.05;

const clamp = (s) => Math.min(MAX, Math.max(MIN, Math.round(s / STEP) * STEP));
const dist = (a, b) => Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY);

function readKept() {
  try {
    const v = parseFloat(localStorage.getItem(KEY) || '');
    return Number.isFinite(v) ? clamp(v) : 1;
  } catch (_) {
    return 1;
  }
}

export function initSysopZoom(feed) {
  if (!feed || feed.dataset.zoomReady) return;
  feed.dataset.zoomReady = '1';
  let scale = readKept();
  const apply = (s) => {
    scale = s;
    if (s === 1) feed.style.removeProperty('--sysop-text');
    else feed.style.setProperty('--sysop-text', s.toFixed(2));
  };
  apply(scale);

  let badge = null;
  let badgeTimer = null;
  const flash = (text) => {
    if (!badge) {
      badge = document.createElement('div');
      badge.className = 'sysop-zoom-badge';
      badge.setAttribute('aria-live', 'polite');
      (feed.parentElement || document.body).appendChild(badge);
    }
    badge.textContent = text;
    badge.classList.add('is-on');
    clearTimeout(badgeTimer);
    badgeTimer = setTimeout(() => badge.classList.remove('is-on'), 1100);
  };

  // the feed's row under a screen y, and where in it (0..1) that y falls
  const anchorAt = (y) => {
    for (const el of feed.children) {
      const r = el.getBoundingClientRect();
      if (r.height > 0 && y >= r.top && y <= r.bottom) return { el, at: (y - r.top) / r.height };
    }
    return null;
  };
  const setScale = (next, y) => {
    if (next === scale) return false;
    const a = anchorAt(y);
    apply(next);
    if (a) {
      const r = a.el.getBoundingClientRect();
      feed.scrollTop += r.top + a.at * r.height - y;
    }
    return true;
  };
  const save = () => {
    try {
      if (scale === 1) localStorage.removeItem(KEY);
      else localStorage.setItem(KEY, String(scale));
    } catch (_) {}
  };

  let start = null; // { d, scale, at } while two fingers are down
  let pinched = false;
  let lastTwoTap = 0;

  feed.addEventListener('touchstart', (e) => {
    if (e.touches.length === 2) {
      start = { d: dist(e.touches[0], e.touches[1]), scale, at: Date.now() };
      pinched = false;
    } else if (e.touches.length > 2) {
      start = null;
    }
  }, { passive: true });

  feed.addEventListener('touchmove', (e) => {
    if (!start || e.touches.length !== 2) return;
    e.preventDefault(); // no page zoom, no scroll while pinching
    const [p, q] = e.touches;
    if (start.d < 20) return;
    const next = clamp(start.scale * (dist(p, q) / start.d));
    if (setScale(next, (p.clientY + q.clientY) / 2)) {
      pinched = true;
      flash(`${Math.round(next * 100)}%`);
    }
  }, { passive: false });

  const end = (e) => {
    if (!start || e.touches.length) return;
    const quick = Date.now() - start.at < 300;
    if (pinched) save();
    else if (quick) {
      const now = Date.now();
      if (now - lastTwoTap < 420) {
        lastTwoTap = 0;
        const y = feed.getBoundingClientRect().top + feed.clientHeight / 2;
        setScale(1, y);
        save();
        flash('100%');
      } else {
        lastTwoTap = now;
      }
    }
    start = null;
  };
  feed.addEventListener('touchend', end, { passive: true });
  feed.addEventListener('touchcancel', end, { passive: true });

  // iOS Safari zooms the page on its own gesture events, whatever touch-action says
  for (const type of ['gesturestart', 'gesturechange']) feed.addEventListener(type, (e) => e.preventDefault(), { passive: false });
}
