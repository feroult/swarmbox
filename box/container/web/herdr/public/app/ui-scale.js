// The size of the interface: the text, the controls and the sidebar of the Studio (--ui in app.css). 'auto' follows the window (the media
// queries there); another choice is a percentage, kept in this browser. The terminal's text has its own setting (themes.js).
export const UI_SIZES = ['auto', '100', '115', '125', '140'];
const KEY = 'swarmbox-herdr-ui-size';

export function uiSize() {
  try { const v = localStorage.getItem(KEY); return UI_SIZES.includes(v) ? v : 'auto'; } catch (_) { return 'auto'; }
}
function apply(v) {
  const root = typeof document === 'undefined' ? null : document.documentElement; // the modules are read without a page too
  if (!root || !root.dataset) return;
  if (v === 'auto') delete root.dataset.ui;
  else root.dataset.ui = v;
}
export function setUiSize(v) {
  try { if (v === 'auto') localStorage.removeItem(KEY); else localStorage.setItem(KEY, v); } catch (_) {}
  apply(v);
  window.dispatchEvent(new Event('resize')); // the panels and the terminals take their sizes again
}
// what the page is drawn at now
export const uiScale = () => Number(getComputedStyle(document.documentElement).getPropertyValue('--ui')) || 1;

apply(uiSize());
