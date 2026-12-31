// The standalone viewer's boot (/view, view.html), a file so the page's CSP needs no inline script.
import './viewer.js'; // SwarmBoxViewer
import { emptyNote } from './viewer/renderers.js';
import { t } from './app/i18n.js';
import { initPageBox } from './app/page-box.js';

initPageBox();   // before the viewer asks for its file
(function () {
  'use strict';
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
    rootEl.querySelector('[data-role="body"]').innerHTML = emptyNote(t('viewer.no_path_title'), t('viewer.no_path'));
  }
})();
