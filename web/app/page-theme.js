// The Studio's theme on a page of its own (/usage, /previews, /browser, /view and the small ones): the tokens of app/themes.js on the root, as the
// Studio sets them. First the theme this browser's Studio used last (no flash of another one), then the box's; a change in the Studio follows at once.

import { THEMES, DEFAULT_THEME } from './themes.js';
import { readSetting } from './box-api.js';

const KEY = 'swarmbox-herdr-theme';   // where the Studio keeps its theme in this browser (themes.js)

/** The tokens of a theme (an unknown name: the default), and its key. */
export function themeOf(name) {
  const key = Object.hasOwn(THEMES, name) ? name : DEFAULT_THEME;
  return { key, css: THEMES[key].css };
}

export function applyPageTheme(name, doc = document) {
  const { key, css } = themeOf(name);
  const root = doc.documentElement;
  for (const [k, v] of Object.entries(css)) root.style.setProperty(k, v);
  root.dataset.theme = key;
  root.dataset.colorScheme = css['color-scheme'] || 'dark';
  doc.querySelector('meta[name="theme-color"]')?.setAttribute('content', css['--bg']);
}

/** The box's theme; without an answer the page keeps the one it has. */
export async function syncPageTheme(doc = document, read = () => readSetting('theme')) {
  try {
    const name = await read();
    if (!name) return;
    applyPageTheme(name, doc);
    localStorage.setItem(KEY, themeOf(name).key);
  } catch (_) { /* no answer, or a browser that keeps nothing */ }
}

export function followTheme() {
  let last = '';
  try { last = localStorage.getItem(KEY) || ''; } catch (_) {}
  applyPageTheme(last);
  window.addEventListener('storage', (e) => { if (e.key === KEY && e.newValue) applyPageTheme(e.newValue); });
  return syncPageTheme();
}
