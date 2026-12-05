/* Draws the ```mermaid blocks of a rendered Markdown view as diagrams.
 * Mermaid (~5 MB) is served by the box at /vendor/mermaid.js and loaded only the first time a document has a diagram.
 * It runs with securityLevel 'strict' (labels are sanitized, no click handlers or HTML labels). A block it cannot draw
 * keeps its source as code, with the parse error under it. */

import { t } from '../app/i18n.js';

const SCRIPT_URL = '/vendor/mermaid.js';

let loading = null;
let seq = 0;
let drawnWith = ''; // the theme colors the diagrams on the page were drawn with
let observer = null;

function loadMermaid() {
  if (globalThis.mermaid) return Promise.resolve(globalThis.mermaid);
  if (!loading) {
    loading = new Promise((resolve, reject) => {
      const s = document.createElement('script');
      s.src = SCRIPT_URL;
      s.async = true;
      s.onload = () => (globalThis.mermaid ? resolve(globalThis.mermaid) : reject(new Error(t('viewer.mermaid_not_loaded'))));
      s.onerror = () => reject(new Error(t('viewer.mermaid_load_failed')));
      document.head.appendChild(s);
    }).catch((err) => {
      loading = null; // a later document may try again
      throw err;
    });
  }
  return loading;
}

function cssVar(style, name, fallback) {
  const v = style.getPropertyValue(name).trim();
  return v || fallback;
}

function isDark(color) {
  const m = String(color).match(/^#([0-9a-f]{6})$/i);
  if (!m) return true;
  const n = parseInt(m[1], 16);
  const lum = 0.2126 * ((n >> 16) & 255) + 0.7152 * ((n >> 8) & 255) + 0.0722 * (n & 255);
  return lum < 128;
}

// The diagram follows the active SwarmBox theme (the CSS variables of the page).
function mermaidConfig() {
  const style = getComputedStyle(document.documentElement);
  const bg = cssVar(style, '--bg', '#11111b');
  const surface = cssVar(style, '--surface-2', '#1e1e2e');
  const text = cssVar(style, '--text', '#cdd6f4');
  const muted = cssVar(style, '--text-muted', '#a6adc8');
  const accent = cssVar(style, '--accent', '#cba6f7');
  return {
    startOnLoad: false,
    securityLevel: 'strict',
    suppressErrorRendering: true,
    theme: 'base',
    fontFamily: cssVar(style, '--sans', 'sans-serif'),
    themeVariables: {
      darkMode: isDark(bg),
      background: bg,
      primaryColor: surface,
      primaryTextColor: text,
      primaryBorderColor: accent,
      secondaryColor: surface,
      tertiaryColor: bg,
      lineColor: muted,
      textColor: text,
      mainBkg: surface,
      nodeBorder: accent,
      clusterBkg: bg,
      clusterBorder: muted,
      titleColor: text,
      edgeLabelBackground: bg,
      noteBkgColor: surface,
      noteTextColor: text,
      noteBorderColor: muted,
      actorBkg: surface,
      actorBorder: accent,
      actorTextColor: text,
      signalColor: muted,
      signalTextColor: text,
    },
  };
}

function showError(block, message) {
  block.dataset.mermaidState = 'error';
  let note = block.querySelector('.sbv-md-mermaid-error');
  if (!note) {
    note = document.createElement('div');
    note.className = 'sbv-md-mermaid-error';
    block.appendChild(note);
  }
  note.textContent = message;
}

// The colors of the config, as a key: a theme switch changes it, a font size change does not
function themeKey(config) {
  const v = config.themeVariables;
  return [v.background, v.primaryColor, v.primaryTextColor, v.primaryBorderColor, v.lineColor].join('|');
}

// Diagrams already drawn (or refused) are drawn again with the page's new theme colors: their source goes back to pending.
export function redrawMermaid(root = document) {
  const blocks = Array.from(root.querySelectorAll('.sbv-md-mermaid[data-mermaid-state="done"], .sbv-md-mermaid[data-mermaid-state="error"]'));
  if (!blocks.length) return Promise.resolve();
  for (const block of blocks) {
    block.querySelectorAll('.sbv-md-mermaid-svg, .sbv-md-mermaid-error').forEach((n) => n.remove());
    const src = block.querySelector('.sbv-md-mermaid-src');
    if (src) src.hidden = false;
    block.dataset.mermaidState = 'pending';
  }
  return renderMermaidBlocks(root);
}

// One watcher of the page's theme (the CSS variables and data-theme on <html>, which the Studio and /view set): when its colors
// change, the diagrams on the page follow.
export function followThemeChanges() {
  if (observer || typeof MutationObserver === 'undefined' || typeof document === 'undefined') return;
  let timer = 0;
  observer = new MutationObserver(() => {
    clearTimeout(timer);
    timer = setTimeout(() => {
      if (drawnWith && themeKey(mermaidConfig()) !== drawnWith) redrawMermaid(document);
    }, 60);
  });
  observer.observe(document.documentElement, { attributes: true, attributeFilter: ['style', 'data-theme'] });
}

export async function renderMermaidBlocks(root) {
  const blocks = Array.from(root.querySelectorAll('.sbv-md-mermaid[data-mermaid-state="pending"]'));
  if (!blocks.length) return;
  blocks.forEach((b) => { b.dataset.mermaidState = 'loading'; });

  let mermaid;
  try {
    mermaid = await loadMermaid();
  } catch (err) {
    blocks.forEach((b) => showError(b, t('viewer.diagram_failed', { error: err && err.message ? err.message : String(err) })));
    return;
  }
  const config = mermaidConfig();
  mermaid.initialize(config);
  drawnWith = themeKey(config);

  for (const block of blocks) {
    if (!block.isConnected) continue; // the view changed while Mermaid was loading
    const src = block.querySelector('.sbv-md-mermaid-src');
    const id = 'sbv-mermaid-' + (++seq);
    try {
      const { svg } = await mermaid.render(id, src ? src.textContent || '' : '');
      const holder = document.createElement('div');
      holder.className = 'sbv-md-mermaid-svg';
      holder.innerHTML = svg;
      block.appendChild(holder);
      if (src) src.hidden = true; // kept for the Copy button
      block.dataset.mermaidState = 'done';
    } catch (err) {
      document.getElementById('d' + id)?.remove(); // the scratch node Mermaid leaves behind on a parse error
      showError(block, t('viewer.diagram_failed', { error: String(err && err.message ? err.message : err).split('\n')[0] }));
    }
  }
}
