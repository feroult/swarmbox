/* DOM view renderers for the SwarmBox File Viewer (shell, crumbs, subbar, code, image, dir, markdown, HTML, diff, log, inline, binary). */

import { escHtml, fmtBytes } from './utils.js';
import { highlightLines } from './highlight.js';
import { renderMarkdown } from './markdown.js';
import { renderMermaidBlocks } from './mermaid.js';
import { t, has, locale } from '../app/i18n.js';
import { readText } from '../app/box-files.js';
import { hostFetch } from '../app/box-host.js';

const ICONS = {
  refresh: '<path d="M21 12a9 9 0 1 1-2.64-6.36L21 8"/><path d="M21 3v5h-5"/>',
  copy: '<rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/>',
  download: '<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/>',
  wide: '<polyline points="15 3 21 3 21 9"/><polyline points="9 21 3 21 3 15"/><line x1="21" y1="3" x2="14" y2="10"/><line x1="3" y1="21" x2="10" y2="14"/>',
  newTab: '<path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/><polyline points="15 3 21 3 21 9"/><line x1="10" y1="14" x2="21" y2="3"/>',
  focus: '<path d="M8 3H5a2 2 0 0 0-2 2v3"/><path d="M21 8V5a2 2 0 0 0-2-2h-3"/><path d="M3 16v3a2 2 0 0 0 2 2h3"/><path d="M16 21h3a2 2 0 0 0 2-2v-3"/>',
  close: '<line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/>',
  folder: '<path d="M3 7a2 2 0 0 1 2-2h4l2 2.5h8a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z"/>',
  file: '<path d="M6 3h8l5 5v13H6Z"/><path d="M14 3v5h5"/>',
  text: '<path d="M6 3h8l5 5v13H6Z"/><path d="M14 3v5h5M9 13h6M9 17h4"/>',
  code: '<path d="m8 7-5 5 5 5M16 7l5 5-5 5"/>',
  globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18"/>',
  image: '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="8.5" cy="9.5" r="1.5"/><path d="m4 18 5.5-5 3.5 3 3-2.5 4.5 4"/>',
  alert: '<path d="M12 3 2.5 20h19Z"/><path d="M12 10v4M12 17h.01"/>',
  more: '<circle cx="5" cy="12" r="1.6"/><circle cx="12" cy="12" r="1.6"/><circle cx="19" cy="12" r="1.6"/>',
};
const svg = (name) =>
  '<svg viewBox="0 0 24 24" width="15" height="15" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + ICONS[name] + '</svg>';

let shellSeq = 0;

// The header: badge and breadcrumbs, then the actions. The secondary actions sit in one group: inline on a wide screen, behind
// the "More actions" button on a phone (viewer.css). Each control carries its words (aria-label and a .sbv-menu-label shown in the menu).
export function buildShellHtml(mode) {
  const a = (key) => escHtml(t(key));
  const menuId = 'sbv-menu-' + (++shellSeq);
  const label = (key) => '<span class="sbv-menu-label">' + a(key) + '</span>';
  return (
    '<div class="sbv-shell" tabindex="-1">' +
      '<header class="sbv-head">' +
        '<div class="sbv-head-left">' +
          '<span class="sbv-kind-badge" data-role="badge">FILE</span>' +
          '<nav class="sbv-crumbs" data-role="crumbs" aria-label="' + a('viewer.crumbs') + '"></nav>' +
        '</div>' +
        '<div class="sbv-head-actions">' +
          '<span class="sbv-meta" data-role="meta"></span>' +
          '<button type="button" class="sbv-icon-btn sbv-more-btn" data-act="more" aria-haspopup="true" aria-expanded="false" aria-controls="' + menuId + '" title="' + a('viewer.more') + '" aria-label="' + a('viewer.more') + '">' + svg('more') + '</button>' +
          '<div class="sbv-head-menu" id="' + menuId + '" data-role="menu">' +
            '<button type="button" class="sbv-icon-btn" data-act="refresh" title="' + a('viewer.refresh_key') + '" aria-label="' + a('viewer.refresh') + '">' + svg('refresh') + label('viewer.refresh') + '</button>' +
            '<button type="button" class="sbv-icon-btn" data-act="copy-path" title="' + a('viewer.copy_path') + '" aria-label="' + a('viewer.copy_path') + '">' + svg('copy') + label('viewer.copy_path') + '</button>' +
            '<a class="sbv-icon-btn hidden" data-act="download" title="' + a('viewer.download') + '" aria-label="' + a('viewer.download') + '">' + svg('download') + label('viewer.download') + '</a>' +
            '<button type="button" class="sbv-icon-btn" data-act="focus" aria-pressed="false" title="' + a('viewer.fullscreen_key') + '" aria-label="' + a('viewer.fullscreen') + '">' + svg('focus') + label('viewer.fullscreen') + '</button>' +
            (mode === 'drawer'
              ? '<button type="button" class="sbv-icon-btn desktop-only" data-act="expand" aria-pressed="false" title="' + a('viewer.wide') + '" aria-label="' + a('viewer.wide') + '">' + svg('wide') + label('viewer.wide') + '</button>' +
                '<a class="sbv-icon-btn" data-act="new-tab" target="_blank" rel="noopener noreferrer" title="' + a('viewer.new_tab_title') + '" aria-label="' + a('viewer.new_tab') + '">' + svg('newTab') + label('viewer.new_tab') + '</a>'
              : '') +
          '</div>' +
          (mode === 'drawer'
            ? '<button type="button" class="esc-close" data-act="close" title="' + a('viewer.close_key') + '" aria-label="' + a('viewer.close') + '"><span class="esc-close-key" aria-hidden="true">Esc</span><span class="esc-close-x" aria-hidden="true">×</span></button>'
            : '') +
        '</div>' +
      '</header>' +
      '<div class="sbv-subbar hidden" data-role="subbar" role="toolbar" aria-label="' + a('viewer.view_options') + '"></div>' +
      '<div class="sbv-body" data-role="body"></div>' +
      '<button type="button" class="sbv-focus-exit" data-act="focus-exit" title="' + a('viewer.fullscreen_exit_key') + '" aria-label="' + a('viewer.fullscreen_exit') + '">' + svg('close') + '</button>' +
    '</div>'
  );
}

// setButtonLabel(el, label, title): the words of a header control, for its tooltip, its accessible name and its menu row.
export function setButtonLabel(el, label, title = label) {
  if (!el) return;
  el.title = title;
  el.setAttribute('aria-label', label);
  const span = el.querySelector('.sbv-menu-label');
  if (span) span.textContent = label;
}

export function renderCrumbs(crumbsEl, absPath, displayPath, onOpen) {
  crumbsEl.innerHTML = '';
  const disp = displayPath || absPath;
  const isHome = disp.startsWith('~/') || disp === '~';
  const rawSegs = disp.split('/').filter(Boolean);
  const absSegs = absPath.split('/').filter(Boolean);
  const homeDepth = isHome ? (absSegs.length - (rawSegs.length - 1)) : 0;

  rawSegs.forEach((seg, idx) => {
    if (idx > 0) {
      const sep = document.createElement('span');
      sep.className = 'sbv-crumb-sep';
      sep.textContent = '/';
      crumbsEl.appendChild(sep);
    }
    const targetAbs = isHome
      ? (idx === 0 ? '/' + absSegs.slice(0, homeDepth).join('/') : '/' + absSegs.slice(0, homeDepth + idx).join('/'))
      : '/' + absSegs.slice(0, idx + 1).join('/');
    const isLast = idx === rawSegs.length - 1;
    if (isLast) {
      const sp = document.createElement('span');
      sp.className = 'sbv-crumb-cur';
      sp.textContent = seg;
      sp.title = displayPath;
      crumbsEl.appendChild(sp);
    } else {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'sbv-crumb-btn' + (idx > 0 ? ' sbv-crumb-mid' : '');
      btn.textContent = seg;
      btn.title = targetAbs;
      btn.addEventListener('click', () => onOpen(targetAbs));
      crumbsEl.appendChild(btn);
    }
  });
  requestAnimationFrame(() => { crumbsEl.scrollLeft = crumbsEl.scrollWidth; });
}

// The parts of what takes the place of a file (.page-note, app.css): its sign, and all of it when there is only a sentence to say
export const noteSign = (name) => '<span class="win-ico" aria-hidden="true">' + svg(name) + '</span>';
export const emptyNote = (words, more = '') =>
  '<div class="sbv-empty page-note">' + noteSign('file') + '<h2 class="page-note-title">' + escHtml(words) + '</h2>' +
  (more ? '<p class="page-note-text">' + escHtml(more) + '</p>' : '') + '</div>';

export function setSubbar(subbarEl, buttons) {
  if (!buttons || !buttons.length) {
    subbarEl.classList.add('hidden');
    subbarEl.innerHTML = '';
    return;
  }
  subbarEl.classList.remove('hidden');
  subbarEl.innerHTML = '';
  for (const b of buttons) {
    if (b.spacer) {
      const sp = document.createElement('span');
      sp.className = 'sbv-subbar-spacer';
      subbarEl.appendChild(sp);
      continue;
    }
    if (b.labelOnly) {
      const sp = document.createElement('span');
      sp.className = 'sbv-subbar-label';
      sp.textContent = b.label;
      if (b.title) sp.title = b.title;
      subbarEl.appendChild(sp);
      continue;
    }
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'sbv-pill-btn' + (b.active ? ' active' : '');
    btn.textContent = b.label;
    if (typeof b.active === 'boolean') btn.setAttribute('aria-pressed', String(b.active));
    if (b.title) btn.title = b.title;
    if (b.ariaLabel) btn.setAttribute('aria-label', b.ariaLabel);
    if (b.disabled) btn.disabled = true;
    btn.addEventListener('click', b.onClick);
    subbarEl.appendChild(btn);
  }
}

// A long file is drawn up to CODE_LINE_LIMIT lines (the notice says so and offers the raw file); its table is built in chunks, the
// first at once so the first screen paints, the rest a chunk per frame.
export const CODE_LINE_LIMIT = 20000;
const CODE_FIRST_CHUNK = 400;
const CODE_CHUNK = 5000;
// afterPaint(fn): fn runs once the next frame has painted (a frame callback runs before its paint; the task after it, after)
const afterPaint = (fn) => requestAnimationFrame(() => setTimeout(fn, 0));

// openRawLink(rawUrl): the existing raw file in a new tab (the next step a notice or a failed view offers)
export function openRawLink(rawUrl, cls = 'sbv-pill-btn') {
  const a = document.createElement('a');
  a.className = cls;
  a.href = rawUrl;
  a.target = '_blank';
  a.rel = 'noopener noreferrer';
  a.textContent = t('viewer.open_raw');
  return a;
}

// renderCodeBlock(ctx, content, info, isJson, langOverride, keepScroll): the numbered code table. With keepScroll (Formatted/Raw
// rebuilding the same file) the body keeps its scroll position instead of going to the target line.
export function renderCodeBlock(ctx, content, info, isJson, langOverride, keepScroll = false) {
  const { state, dom } = ctx;
  let text = content;
  if (isJson && state.jsonPretty) {
    try {
      text = JSON.stringify(JSON.parse(content), null, 2);
    } catch (_) {}
  }
  let capped = false;
  const all = String(text == null ? '' : text).split('\n');
  if (all.length > CODE_LINE_LIMIT) {
    capped = true;
    text = all.slice(0, CODE_LINE_LIMIT).join('\n');
  }
  const langHint = langOverride || (isJson ? 'json' : (info && (info.name || info.path)) || '');
  const highlightedLines = highlightLines(text, langHint);
  const targetStart = info.line ? Number(info.line) : null;
  const targetEnd = info.endLine ? Number(info.endLine) : targetStart;
  const saved = keepScroll ? { top: dom.bodyEl.scrollTop || 0, left: dom.bodyEl.scrollLeft || 0 } : null;

  const wrap = document.createElement('div');
  wrap.className = 'sbv-code-view' + (state.codeWrap ? ' wrap' : '');
  const table = document.createElement('table');
  table.className = 'sbv-code-table';
  const tbody = document.createElement('tbody');
  table.appendChild(tbody);
  wrap.appendChild(table);
  dom.bodyEl.innerHTML = '';
  if (capped || info.truncated) {
    const note = document.createElement('div');
    note.className = 'sbv-notice';
    const words = document.createElement('span');
    words.textContent = capped
      ? t('viewer.truncated_lines', { n: CODE_LINE_LIMIT.toLocaleString(locale()), size: fmtBytes(info.size) })
      : t('viewer.truncated', { size: fmtBytes(info.size) });
    note.appendChild(words);
    if (info.rawUrl) note.appendChild(openRawLink(info.rawUrl));
    dom.bodyEl.appendChild(note);
  }
  dom.bodyEl.appendChild(wrap);

  const job = {};
  state.codeJob = job;
  let next = 0;
  let targetRow = null;
  const addRows = (count) => {
    const frag = document.createDocumentFragment();
    const end = Math.min(highlightedLines.length, next + count);
    for (; next < end; next++) {
      const num = next + 1;
      const tr = document.createElement('tr');
      if (targetStart && num >= targetStart && num <= (targetEnd || targetStart)) {
        tr.className = 'sbv-line-hit';
        if (!targetRow) {
          targetRow = tr;
          if (!saved) requestAnimationFrame(() => targetRow.scrollIntoView({ block: 'center', behavior: 'instant' }));
        }
      }
      const tdNum = document.createElement('td');
      tdNum.className = 'sbv-ln';
      tdNum.textContent = String(num);
      const tdCode = document.createElement('td');
      tdCode.className = 'sbv-lc';
      tdCode.innerHTML = highlightedLines[next] || ' ';
      tr.appendChild(tdNum);
      tr.appendChild(tdCode);
      frag.appendChild(tr);
    }
    tbody.appendChild(frag);
    if (saved) {
      dom.bodyEl.scrollTop = saved.top;
      dom.bodyEl.scrollLeft = saved.left;
    }
  };
  const step = () => {
    // a newer table, or another view in the body, ends this one
    if (state.codeJob !== job || wrap.parentNode !== dom.bodyEl) return;
    addRows(CODE_CHUNK);
    if (next < highlightedLines.length) afterPaint(step);
    else state.codeJob = null;
  };
  addRows(CODE_FIRST_CHUNK);
  if (next < highlightedLines.length) afterPaint(step);
  else state.codeJob = null;
}

// The file's raw URL; an explicit reload (state.bust, set by Refresh) adds a cache-buster, nothing else does.
function rawSrc(state, info) {
  return info.rawUrl + (state.bust ? '?t=' + state.bust : '');
}

// renderMediaFailure(ctx, info, kind): an image, PDF, video or audio file the browser could not show: one sentence and the raw file.
export function renderMediaFailure(ctx, info, kind) {
  const { dom } = ctx;
  setSubbar(dom.subbarEl, []);
  dom.bodyEl.innerHTML = '';
  const box = document.createElement('div');
  box.className = 'sbv-error page-note is-bad';
  box.setAttribute('role', 'alert');
  box.innerHTML = noteSign('alert');
  const title = document.createElement('div');
  title.className = 'sbv-error-title page-note-title';
  title.textContent = t(kind === 'image' ? 'viewer.image_failed' : 'viewer.media_failed');
  const hint = document.createElement('div');
  hint.className = 'sbv-error-hint page-note-text';
  hint.textContent = t('viewer.hint_media');
  box.append(title, hint);
  if (info.rawUrl) {
    const acts = document.createElement('div');
    acts.className = 'page-note-acts';
    acts.appendChild(openRawLink(info.rawUrl, 'sbtn-primary'));
    box.appendChild(acts);
  }
  dom.bodyEl.appendChild(box);
}

// renderMediaView(ctx, info): a PDF in a frame, a video or an audio file in its player; a load error says so (renderMediaFailure).
export function renderMediaView(ctx, info) {
  const { state, dom } = ctx;
  dom.bodyEl.innerHTML = '';
  let el;
  if (info.category === 'pdf') {
    el = document.createElement('iframe');
    el.className = 'sbv-iframe';
  } else {
    el = document.createElement(info.category === 'video' ? 'video' : 'audio');
    el.controls = true;
  }
  el.addEventListener('error', () => {
    if (shown.parentNode === dom.bodyEl) renderMediaFailure(ctx, info, info.category);
  });
  el.src = rawSrc(state, info);
  let shown = el;
  if (info.category !== 'pdf') {
    shown = document.createElement('div');
    shown.className = 'sbv-media-stage';
    shown.appendChild(el);
  }
  dom.bodyEl.appendChild(shown);
}

// renderImageView(ctx, info): the image and its zoom bar. Zoom changes the stage's class and the image's transform, never its URL.
export function renderImageView(ctx, info) {
  const { state, dom, open } = ctx;
  const hasSibs = state.siblingImages.length > 1 && state.siblingIdx >= 0;
  const stage = document.createElement('div');
  const img = document.createElement('img');
  const zoomTo = (z) => {
    state.zoom = z;
    apply();
  };
  const step = (d) => zoomTo(Math.min(4, Math.max(0.25, (typeof state.zoom === 'number' ? state.zoom : 1) + d)));
  function apply() {
    const buttons = [
      { label: t('viewer.zoom_fit'), title: t('viewer.zoom_fit_title'), active: state.zoom === 'fit', onClick: () => zoomTo('fit') },
      { label: '100%', title: t('viewer.zoom_actual'), ariaLabel: t('viewer.zoom_actual'), active: state.zoom === 1, onClick: () => zoomTo(1) },
      { label: '−', title: t('viewer.zoom_out'), ariaLabel: t('viewer.zoom_out'), onClick: () => step(-0.25) },
      { label: '+', title: t('viewer.zoom_in'), ariaLabel: t('viewer.zoom_in'), onClick: () => step(0.25) },
    ];
    if (hasSibs) {
      buttons.push({ spacer: true });
      buttons.push({
        label: t('viewer.prev'),
        title: t('viewer.prev_key'),
        disabled: state.siblingIdx <= 0,
        onClick: () => open(state.siblingImages[state.siblingIdx - 1].path),
      });
      buttons.push({
        labelOnly: true,
        label: (state.siblingIdx + 1) + ' / ' + state.siblingImages.length,
        title: t('viewer.image_pos', { i: state.siblingIdx + 1, n: state.siblingImages.length }),
      });
      buttons.push({
        label: t('viewer.next'),
        title: t('viewer.next_key'),
        disabled: state.siblingIdx >= state.siblingImages.length - 1,
        onClick: () => open(state.siblingImages[state.siblingIdx + 1].path),
      });
    }
    setSubbar(dom.subbarEl, buttons);
    stage.className = 'sbv-img-stage' + (state.zoom === 'fit' ? ' fit' : ' zoomed');
    const zoomed = typeof state.zoom === 'number';
    img.style.transform = zoomed ? 'scale(' + state.zoom + ')' : '';
    img.style.transformOrigin = zoomed ? 'top left' : '';
  }

  dom.bodyEl.innerHTML = '';
  img.alt = info.name;
  img.addEventListener('load', () => {
    if (img.naturalWidth && img.naturalHeight) {
      dom.metaEl.textContent = img.naturalWidth + '×' + img.naturalHeight + ' · ' + fmtBytes(info.size);
    }
  });
  img.addEventListener('error', () => {
    if (stage.parentNode === dom.bodyEl) renderMediaFailure(ctx, info, 'image');
  });
  img.addEventListener('click', () => zoomTo(state.zoom === 'fit' ? 1 : 'fit'));
  img.src = rawSrc(state, info);
  apply();
  stage.appendChild(img);
  dom.bodyEl.appendChild(stage);
}

// categoryLabel(code): the words for a file's category ('dir', 'markdown', 'binary'...), never the raw code
export function categoryLabel(code) {
  const key = `viewer.cat_${String(code || 'binary')}`;
  return has(key) ? t(key) : t('viewer.cat_binary');
}

// What the subbar says of a folder: its count, and past the cut how many were left out
export function dirSummary(data) {
  const n = (data.items || []).length;
  const shown = t('viewer.dir_items', { n });
  if (!data.truncated) return shown;
  return shown + ' · ' + t('viewer.dir_cut_more');
}

// A thumbnail whose image does not load: a tile with the file's name instead of a broken image
function thumbFallback(holder, name) {
  holder.classList.add('sbv-thumb-broken');
  holder.closest('.sbv-thumb-card')?.setAttribute('title', t('viewer.image_thumb_failed', { name }));
  holder.innerHTML = '<span class="sbv-thumb-broken-ico" aria-hidden="true">' + svg('image') + '</span>' +
    '<span class="sbv-thumb-broken-name">' + escHtml(name) + '</span>';
}

// The folder's entries are one list with one Tab stop (roving tabindex): ←/↑ and →/↓ move (by a row of the image grid), Home and
// End go to the ends, Enter or Space opens.
function rovingKeys(wrap) {
  const items = () => [...wrap.querySelectorAll('.sbv-dir-item')];
  const columns = (btn) => {
    const grid = btn.closest('.sbv-img-grid');
    if (!grid) return 1;
    const cells = [...grid.querySelectorAll('.sbv-dir-item')];
    const top = cells[0].getBoundingClientRect().top;
    const n = cells.filter((c) => Math.abs(c.getBoundingClientRect().top - top) < 2).length;
    return Math.max(1, n);
  };
  const move = (to) => {
    const all = items();
    for (const b of all) b.tabIndex = b === to ? 0 : -1;
    to.focus();
    to.scrollIntoView?.({ block: 'nearest' });
  };
  wrap.addEventListener('keydown', (ev) => {
    if (ev.altKey || ev.ctrlKey || ev.metaKey) return;
    const cur = ev.target.closest?.('.sbv-dir-item');
    if (!cur) return;
    const all = items();
    const i = all.indexOf(cur);
    const step = ev.key === 'ArrowDown' || ev.key === 'ArrowUp' ? columns(cur) : 1;
    let j = -1;
    if (ev.key === 'ArrowRight' || ev.key === 'ArrowDown') j = Math.min(all.length - 1, i + step);
    else if (ev.key === 'ArrowLeft' || ev.key === 'ArrowUp') j = Math.max(0, i - step);
    else if (ev.key === 'Home') j = 0;
    else if (ev.key === 'End') j = all.length - 1;
    else return;
    ev.preventDefault();
    if (j !== i) move(all[j]);
  });
  // A click moves the Tab stop too, so Tab back into the list lands where the person was
  wrap.addEventListener('focusin', (ev) => {
    const cur = ev.target.closest?.('.sbv-dir-item');
    if (cur && cur.tabIndex !== 0) for (const b of items()) b.tabIndex = b === cur ? 0 : -1;
  });
}

function listItem(child) {
  const li = document.createElement('div');
  li.setAttribute('role', 'listitem');
  li.className = 'sbv-dir-li';
  li.appendChild(child);
  return li;
}

export function renderDirView(ctx, data) {
  const { dom, open } = ctx;
  setSubbar(dom.subbarEl, [{ labelOnly: true, label: dirSummary(data) }]);
  dom.bodyEl.innerHTML = '';
  const wrap = document.createElement('div');
  wrap.className = 'sbv-dir-view';

  const items = data.items || [];
  const images = items.filter((it) => it.category === 'image');
  const others = items.filter((it) => it.category !== 'image');

  if (!items.length) {
    wrap.innerHTML = emptyNote(t('viewer.dir_empty'));
    dom.bodyEl.appendChild(wrap);
    return;
  }

  if (images.length) {
    const h = document.createElement('div');
    h.className = 'sbv-sec-title';
    h.id = 'sbv-dir-images-' + (++shellSeq);
    h.textContent = t('viewer.dir_images', { n: images.length });
    wrap.appendChild(h);

    const grid = document.createElement('div');
    grid.className = 'sbv-img-grid';
    grid.setAttribute('role', 'list');
    grid.setAttribute('aria-labelledby', h.id);
    for (const it of images) {
      const card = document.createElement('button');
      card.type = 'button';
      card.className = 'sbv-thumb-card sbv-dir-item';
      card.tabIndex = -1;
      card.title = it.name;
      card.innerHTML =
        '<div class="sbv-thumb-img"><img src="' + escHtml(it.rawUrl) + '" alt="' + escHtml(it.name) + '" loading="lazy"></div>' +
        '<div class="sbv-thumb-meta">' +
          '<span class="sbv-thumb-name">' + escHtml(it.name) + '</span>' +
          '<span class="sbv-thumb-size">' + escHtml(fmtBytes(it.size)) + '</span>' +
        '</div>';
      const img = card.querySelector('img');
      img.addEventListener('error', () => thumbFallback(img.parentElement, it.name), { once: true });
      card.addEventListener('click', () => open(it.path));
      grid.appendChild(listItem(card));
    }
    wrap.appendChild(grid);
  }

  if (others.length) {
    const list = document.createElement('div');
    list.className = 'sbv-file-list';
    list.setAttribute('role', 'list');
    if (images.length) {
      const h = document.createElement('div');
      h.className = 'sbv-sec-title';
      h.id = 'sbv-dir-others-' + (++shellSeq);
      h.textContent = t('viewer.dir_others', { n: others.length });
      wrap.appendChild(h);
      list.setAttribute('aria-labelledby', h.id);
    } else {
      list.setAttribute('aria-label', t('viewer.dir_list'));
    }
    for (const it of others) {
      const row = document.createElement('button');
      row.type = 'button';
      row.className = 'sbv-file-row sbv-dir-item';
      row.tabIndex = -1;
      const shownName = it.name + (it.kind === 'dir' ? '/' : '');
      row.title = shownName;
      const icon = it.kind === 'dir' ? 'folder' : ({ markdown: 'text', html: 'globe', code: 'code', json: 'code' }[it.category] || 'file');
      row.innerHTML =
        '<span class="sbv-file-ico" aria-hidden="true" data-kind="' + (it.kind === 'dir' ? 'dir' : 'file') + '">' + svg(icon) + '</span>' +
        '<span class="sbv-file-name">' + escHtml(shownName) + '</span>' +
        '<span class="sbv-file-cat">' + escHtml(categoryLabel(it.kind === 'dir' ? 'dir' : it.category)) + '</span>' +
        '<span class="sbv-file-size">' + escHtml(it.kind === 'dir' ? '' : fmtBytes(it.size)) + '</span>';
      row.addEventListener('click', () => open(it.path));
      list.appendChild(listItem(row));
    }
    wrap.appendChild(list);
  }

  const first = wrap.querySelector('.sbv-dir-item');
  if (first) first.tabIndex = 0;
  rovingKeys(wrap);
  dom.bodyEl.appendChild(wrap);
}

export function renderMarkdownView(ctx, data) {
  const { state, dom, open, onToast } = ctx;
  setSubbar(dom.subbarEl, [
    { label: t('viewer.rendered'), active: !state.mdRaw, onClick: () => { state.mdRaw = false; renderMarkdownView(ctx, data); } },
    { label: t('viewer.raw'), active: state.mdRaw, onClick: () => { state.mdRaw = true; renderMarkdownView(ctx, data); } },
    { spacer: true },
    {
      label: t('viewer.copy_markdown'),
      onClick: () => {
        navigator.clipboard?.writeText(data.content || '').then(() => onToast(t('viewer.markdown_copied'))).catch(() => {});
      },
    },
  ]);

  if (state.mdRaw) {
    renderCodeBlock(ctx, data.content || '', data, false, 'md');
    return;
  }
  dom.bodyEl.innerHTML = '';
  const article = document.createElement('article');
  article.className = 'sbv-md';
  article.innerHTML = renderMarkdown(data.content || '', data.dir);

  article.querySelectorAll('.sbv-md-local-link').forEach((a) => {
    a.addEventListener('click', (ev) => {
      ev.preventDefault();
      const p = a.getAttribute('data-local-path');
      if (p) open(p);
    });
  });
  article.querySelectorAll('.sbv-md-img[data-preview-path]').forEach((img) => {
    img.addEventListener('click', () => {
      const p = img.getAttribute('data-preview-path');
      if (p) open(p);
    });
  });
  article.querySelectorAll('.sbv-copy-code').forEach((btn) => {
    btn.addEventListener('click', () => {
      const pre = btn.closest('.sbv-md-codeblock')?.querySelector('pre');
      if (!pre) return;
      navigator.clipboard?.writeText(pre.textContent || '').then(() => {
        btn.textContent = t('viewer.copied');
        setTimeout(() => { btn.textContent = t('viewer.copy'); }, 1200);
      }).catch(() => {});
    });
  });
  dom.bodyEl.appendChild(article);
  renderMermaidBlocks(article);
}

export async function renderHtmlView(ctx, info) {
  const { state, dom } = ctx;
  setSubbar(dom.subbarEl, [
    { label: t('viewer.html_preview'), active: !state.htmlSource, onClick: () => { state.htmlSource = false; renderHtmlView(ctx, info); } },
    { label: t('viewer.html_source'), active: state.htmlSource, onClick: () => { state.htmlSource = true; renderHtmlView(ctx, info); } },
    { spacer: true },
    { labelOnly: true, label: t('viewer.html_sandboxed') },
  ]);

  if (state.htmlSource) {
    // the answer is dropped when the viewer moved on (another open, or back to Preview); a failure takes the open-error flow
    const seq = ctx.seq ? ctx.seq() : 0;
    const stale = () => (ctx.seq && ctx.seq() !== seq) || !state.htmlSource || state.info !== info;
    let data = null;
    let failed = null;
    try { data = await readText(info.path, { by: hostFetch }); } catch (err) { failed = err; }
    if (stale()) return;
    if (failed) {
      const unreached = !(failed.data && failed.data.error);
      if (ctx.failSource) ctx.failSource(unreached ? null : failed.data, unreached);
      return;
    }
    if (data.binary) {
      setSubbar(dom.subbarEl, []);
      renderBinaryCard(dom.bodyEl, info);
      return;
    }
    renderCodeBlock(ctx, data.content || '', { ...data, rawUrl: info.rawUrl }, false, 'html');
    return;
  }
  dom.bodyEl.innerHTML = '';
  const frame = document.createElement('iframe');
  frame.className = 'sbv-iframe';
  frame.setAttribute('sandbox', 'allow-scripts');
  frame.src = rawSrc(state, info);
  dom.bodyEl.appendChild(frame);
}

export function renderDiffContent(ctx, text) {
  const { state, dom } = ctx;
  dom.bodyEl.innerHTML = '';
  if (!text || !text.trim()) {
    dom.bodyEl.innerHTML = emptyNote(t('viewer.diff_empty'));
    return;
  }
  const lines = String(text).replace(/\r\n/g, '\n').split('\n');
  const wrap = document.createElement('div');
  wrap.className = 'sbv-diff-view' + (state.codeWrap ? ' wrap' : '');
  const parts = [];
  for (const ln of lines) {
    let cls = 'sbv-diff-line';
    if (ln.startsWith('diff --git ')) {
      cls += ' sbv-diff-file';
    } else if (ln.startsWith('@@')) {
      cls += ' sbv-diff-hunk';
    } else if (
      ln.startsWith('+++ ') ||
      ln.startsWith('--- ') ||
      ln.startsWith('index ') ||
      ln.startsWith('new file mode') ||
      ln.startsWith('deleted file mode') ||
      ln.startsWith('rename ')
    ) {
      cls += ' sbv-diff-meta';
    } else if (ln.startsWith('+')) {
      cls += ' sbv-diff-add';
    } else if (ln.startsWith('-')) {
      cls += ' sbv-diff-del';
    }
    parts.push('<div class="' + cls + '">' + escHtml(ln || ' ') + '</div>');
  }
  wrap.innerHTML = parts.join('');
  dom.bodyEl.appendChild(wrap);
}

export function renderLogContent(ctx, text) {
  const { state, dom } = ctx;
  dom.bodyEl.innerHTML = '';
  if (!text) {
    dom.bodyEl.innerHTML = emptyNote(t('viewer.log_empty'));
    return;
  }
  const pre = document.createElement('pre');
  pre.className = 'sbv-log-view' + (state.codeWrap ? ' wrap' : '');
  pre.textContent = String(text);
  dom.bodyEl.appendChild(pre);
}

export function renderInlineView(ctx) {
  const { state, dom, onToast } = ctx;
  const inl = state.inline;
  if (!inl) return;
  if (inl.kind === 'md') {
    const acts = (inl.actions || []).map((a) => ({ label: a.label, onClick: a.onClick }));
    setSubbar(dom.subbarEl, [
      { label: t('viewer.rendered'), active: !state.mdRaw, onClick: () => { state.mdRaw = false; renderInlineView(ctx); } },
      { label: t('viewer.raw'), active: state.mdRaw, onClick: () => { state.mdRaw = true; renderInlineView(ctx); } },
      { spacer: true },
      ...acts,
      {
        label: t('viewer.copy'),
        onClick: () => {
          navigator.clipboard?.writeText(inl.content || '').then(() => onToast(t('viewer.copied_clipboard'))).catch(() => {});
        },
      },
    ]);
    dom.bodyEl.innerHTML = '';
    if (inl.note) {
      const note = document.createElement('div');
      note.className = 'sbv-inline-note';
      if (inl.noteTone) note.dataset.tone = inl.noteTone;
      note.textContent = inl.note;
      dom.bodyEl.appendChild(note);
    }
    if (state.mdRaw) {
      const pre = document.createElement('pre');
      pre.className = 'sbv-log-view wrap';
      pre.textContent = inl.content || '';
      dom.bodyEl.appendChild(pre);
      return;
    }
    const article = document.createElement('article');
    article.className = 'sbv-md';
    article.innerHTML = renderMarkdown(inl.content || '', '');
    dom.bodyEl.appendChild(article);
    renderMermaidBlocks(article);
    return;
  }
  const inlineBar = () => setSubbar(dom.subbarEl, [
    {
      label: t('viewer.wrap'),
      active: state.codeWrap,
      onClick: () => {
        // Wrap is a class on the drawn view: the text is not drawn again
        state.codeWrap = !state.codeWrap;
        const view = dom.bodyEl.querySelector('.sbv-diff-view, .sbv-log-view');
        if (!view) return renderInlineView(ctx);
        view.classList.toggle('wrap', state.codeWrap);
        inlineBar();
      },
    },
    { spacer: true },
    {
      label: t('viewer.copy'),
      onClick: () => {
        navigator.clipboard?.writeText(inl.content || '').then(() => onToast(t('viewer.copied_clipboard'))).catch(() => {});
      },
    },
  ]);
  inlineBar();
  if (inl.kind === 'diff') {
    renderDiffContent(ctx, inl.content);
  } else {
    renderLogContent(ctx, inl.content);
  }
}

// renderBinaryCard(bodyEl, stat): a file the viewer does not draw (binary, whatever its name says): its name, type and size, the
// download and the raw file.
export function renderBinaryCard(bodyEl, stat) {
  bodyEl.innerHTML =
    '<div class="sbv-binary-card page-note">' + noteSign('file') +
      '<div class="sbv-binary-name page-note-title">' + escHtml(stat.name) + '</div>' +
      '<div class="sbv-binary-meta page-note-text">' + escHtml(stat.mime) + ' · ' + escHtml(fmtBytes(stat.size)) + '</div>' +
      '<div class="page-note-acts">' +
        '<a class="sbtn-primary" href="' + escHtml(stat.rawUrl + '?download=1') + '" download="' + escHtml(stat.name) + '">' + escHtml(t('viewer.download_file')) + '</a>' +
        '<a class="sbtn-ghost" href="' + escHtml(stat.rawUrl) + '" target="_blank" rel="noopener noreferrer">' + escHtml(t('viewer.open_raw')) + '</a>' +
      '</div>' +
    '</div>';
}
