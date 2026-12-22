// The standalone viewer's boot (/view, view.html), a file so the CSP of http-utils.mjs needs no inline script.
import { initPageBox } from './app/page-box.js';

initPageBox();   // before the viewer asks for its file
(async function () {
  'use strict';
  // Sync accent palette with active SwarmBox theme if available
  try {
    const res = await fetch('/api/theme');
    if (res.ok) {
      const data = await res.json();
      if (data && data.theme) document.documentElement.dataset.theme = data.theme;
    }
  } catch (_) {}

  const rootEl = document.getElementById('standalone-viewer');
  const viewer = window.SwarmBoxViewer.createViewer({
    container: rootEl,
    mode: 'standalone',
  });
  window.addEventListener('keydown', (ev) => viewer.handleKey(ev));

  const qs = new URLSearchParams(window.location.search);
  const target = qs.get('path') || '';
  const line = qs.get('line') || '';
  if (target) {
    viewer.open(target, { line: line ? Number(line) : null });
  } else {
    // the words of the page's language (app/i18n.js, in the viewer bundle, sets SwarmBoxI18n); English without it
    const i18n = window.SwarmBoxI18n;
    const empty = document.createElement('div');
    empty.className = 'sbv-empty';
    empty.textContent = i18n ? i18n.t('viewer.no_path')
      : 'No file path specified. Click any file path in SwarmBox to preview it here.';
    const body = rootEl.querySelector('[data-role="body"]');
    body.innerHTML = '';
    body.appendChild(empty);
  }
})();
