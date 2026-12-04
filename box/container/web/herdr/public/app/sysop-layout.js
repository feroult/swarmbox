// Desktop Sysop panel layout helpers: width clamping, persistence, and default sizing.
// Pure functions so Node unit tests can exercise them without a DOM.

export const SYSOP_DEFAULT_WIDTH = 316;
export const SYSOP_MIN_WIDTH = 280;
export const SYSOP_MIN_STAGE_WIDTH = 360;
export const SIDEBAR_WIDTH = 262;
export const SYSOP_WIDTH_KEY = 'swarmbox-herdr-sysop-width';

export function maxSysopWidth(viewportWidth, sidebarOpen) {
  const vw = Number(viewportWidth);
  if (!Number.isFinite(vw) || vw <= 0) return SYSOP_DEFAULT_WIDTH;
  const sb = sidebarOpen ? SIDEBAR_WIDTH : 0;
  return Math.max(SYSOP_MIN_WIDTH, Math.floor(vw - sb - SYSOP_MIN_STAGE_WIDTH));
}

export function clampSysopWidth(width, viewportWidth, sidebarOpen) {
  const w = Number(width);
  const raw = Number.isFinite(w) ? Math.round(w) : SYSOP_DEFAULT_WIDTH;
  const maxW = maxSysopWidth(viewportWidth, sidebarOpen);
  return Math.min(Math.max(raw, SYSOP_MIN_WIDTH), maxW);
}

export function readSavedSysopWidth(storage) {
  if (!storage || typeof storage.getItem !== 'function') return null;
  try {
    const raw = storage.getItem(SYSOP_WIDTH_KEY);
    if (raw == null || raw === '') return null;
    const n = Number(raw);
    if (!Number.isFinite(n) || n < SYSOP_MIN_WIDTH) return null;
    return Math.round(n);
  } catch (_) {
    return null;
  }
}

export function saveSysopWidth(storage, width) {
  if (!storage || typeof storage.setItem !== 'function') return;
  const n = Number(width);
  if (!Number.isFinite(n) || n < SYSOP_MIN_WIDTH) return;
  try {
    storage.setItem(SYSOP_WIDTH_KEY, String(Math.round(n)));
  } catch (_) {}
}
