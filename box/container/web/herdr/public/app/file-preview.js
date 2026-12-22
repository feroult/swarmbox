// Local file preview drawer (SwarmBoxViewer integration) and terminal path/URL link providers.

import { state, dom } from './state.js';
import { showTermToast } from './ui-chrome.js';
import { openLink } from './link-router.js';
import { t, errorText } from './i18n.js';
import { boxFetch, boxNow } from './box-call.js';
import { openDialog, closeDialog, isDialogOpen } from './dialog-focus.js';
import { findWrappedUrlLinks, buildWrappedPathRun } from './terminal-links.js';

const fileStatCache = new Map(); // key -> { ts, stat }
const FILE_STAT_TTL_MS = 10000;

let fileViewer = null;
let filePreviewBound = false;

export function getFileViewer() {
  if (!fileViewer && typeof window !== 'undefined' && window.SwarmBoxViewer && dom.fileDrawerEl) {
    fileViewer = window.SwarmBoxViewer.createViewer({
      container: dom.fileDrawerEl,
      mode: 'drawer',
      onClose: closeFileDrawer,
      onToast: (msg) => showTermToast(msg),
    });
  }
  return fileViewer;
}

export function closeFileDrawer() {
  if (!state.fileDrawerOpen) return;
  state.fileDrawerOpen = false;
  if (fileViewer) fileViewer.setFocus(false);
  closeDialog(dom.fileDrawerBackdropEl);
  dom.fileDrawerBackdropEl?.classList.add('hidden');
}

// The drawer's focus starts on its close button (its content is still loading); new content in an open drawer leaves it alone.
function openDrawer() {
  if (isDialogOpen(dom.fileDrawerBackdropEl)) return;
  openDialog(dom.fileDrawerBackdropEl, { initial: () => dom.fileDrawerEl?.querySelector('[data-act="close"]') });
}

export function initFilePreview() {
  getFileViewer();
  if (filePreviewBound || !dom.fileDrawerBackdropEl) return;
  filePreviewBound = true;
  dom.fileDrawerBackdropEl.addEventListener('click', (ev) => {
    if (ev.target === dom.fileDrawerBackdropEl) closeFileDrawer();
  });
}

export function terminalCwdFor(address) {
  const t = state.terminals.find((x) => x.address === address);
  return (t && t.cwd) ? t.cwd : '';
}

export async function statBoxPathCached(rawPath, cwd, fallbackDir) {
  const key = `${rawPath}\0${cwd || ''}\0${fallbackDir || ''}`;
  const cached = fileStatCache.get(key);
  const now = Date.now();
  if (cached && (now - cached.ts) < FILE_STAT_TTL_MS) return cached.stat;
  try {
    const qs = new URLSearchParams();
    qs.set('path', rawPath);
    if (cwd) qs.set('cwd', cwd);
    if (fallbackDir) qs.set('fallbackDir', fallbackDir);
    const res = await boxNow('/api/files/stat?' + qs.toString());
    if (res.status === 499) return null;   // no answer now: asked again at the next look
    const data = await res.json();
    const stat = (res.ok && data && data.ok) ? data : null;
    fileStatCache.set(key, { ts: now, stat });
    if (fileStatCache.size > 400) {
      const firstKey = fileStatCache.keys().next().value;
      if (firstKey) fileStatCache.delete(firstKey);
    }
    return stat;
  } catch (_) {
    return null;
  }
}

export async function openFilePreview(targetPath, opts = {}) {
  if (!targetPath) return;
  const viewer = getFileViewer();
  if (opts.newTab) {
    const stat = await statBoxPathCached(targetPath, opts.cwd || '', opts.fallbackDir || '');
    const resolved = stat ? stat.path : targetPath;
    const line = stat && stat.line ? stat.line : opts.line;
    const url = viewer ? viewer.viewUrlFor(resolved, line) : ('/view?path=' + encodeURIComponent(resolved));
    window.open(url, '_blank', 'noopener,noreferrer');
    return;
  }
  if (!viewer || !dom.fileDrawerBackdropEl) return;
  state.fileDrawerOpen = true;
  dom.fileDrawerBackdropEl.classList.remove('hidden');
  openDrawer();
  viewer.open(targetPath, opts);
}

export function openFileDrawerInline(opts) {
  const viewer = getFileViewer();
  if (!viewer || !dom.fileDrawerBackdropEl || typeof viewer.openInline !== 'function') return;
  state.fileDrawerOpen = true;
  dom.fileDrawerBackdropEl.classList.remove('hidden');
  viewer.openInline(opts);
  openDrawer();
}

export function openLogInDrawer(title, subtitle, text) {
  openFileDrawerInline({
    title: title || t('preview.check_output'),
    subtitle: subtitle || '',
    content: text || '',
    kind: 'log',
  });
}

export async function openDiffInDrawer(wtPath, title, file) {
  if (!wtPath) return;
  const baseTitle = title || file || t('preview.diff_title');
  openFileDrawerInline({
    title: baseTitle,
    subtitle: t('preview.loading'),
    content: t('preview.loading_diff'),
    kind: 'log',
  });
  try {
    const qs = new URLSearchParams();
    qs.set('path', wtPath);
    if (file) qs.set('file', file);
    const r = await boxFetch(`/api/worktrees/diff?${qs.toString()}`, { cache: 'no-store' });
    const d = (await r.json().catch(() => null)) || {};
    if (!r.ok || !d.ok) {
      openFileDrawerInline({
        title: baseTitle,
        subtitle: t('preview.error'),
        content: errorText(d, t('preview.diff_failed')),
        kind: 'log',
      });
      return;
    }
    const subParts = [];
    if (d.branch && d.base) subParts.push(t('preview.branch_vs_base', { branch: d.branch, base: d.base }));
    if (d.file) subParts.push(d.file);
    if (d.truncated) subParts.push(t('preview.truncated'));
    openFileDrawerInline({
      title: title || d.file || d.branch || t('preview.diff_title'),
      subtitle: subParts.join(' · '),
      content: d.diff || '',
      kind: 'diff',
    });
  } catch (_) {
    openFileDrawerInline({
      title: baseTitle,
      subtitle: t('preview.error'),
      content: t('preview.fetch_failed'),
      kind: 'log',
    });
  }
}

export function createTerminalPathLinkProvider(term, address) {
  return {
    provideLinks(bufferLineNumber, callback) {
      if (!window.PathLinks) return callback(undefined);
      const buf = term.buffer && term.buffer.active;
      if (!buf) return callback(undefined);

      // 0-based index of the hovered row in xterm's buffer
      const row0 = bufferLineNumber - 1;
      const cols = term.cols || 80;
      const run = buildWrappedPathRun(buf, row0, cols);
      if (!run) return callback(undefined);

      const matches = window.PathLinks.extractPathMatches(run.logical);
      if (!matches.length) return callback(undefined);

      // Ignore path-like fragments (e.g. `index.html` on line 2) that belong to a wrapped http(s):// URL.
      const wrappedUrls = findWrappedUrlLinks(term, bufferLineNumber);
      const overlapsWrappedUrl = (startPos, endPos) => {
        const s = startPos.y * cols + startPos.x;
        const e = endPos.y * cols + endPos.x;
        return wrappedUrls.some((u) => {
          const us = u.range.start.y * cols + u.range.start.x;
          const ue = u.range.end.y * cols + u.range.end.x;
          return s <= ue && us <= e;
        });
      };

      const candidates = [];
      for (const m of matches) {
        const startPos = run.posForOffset(m.start, false);
        const endPos = run.posForOffset(m.end, true);
        if (bufferLineNumber < startPos.y || bufferLineNumber > endPos.y) continue;
        if (overlapsWrappedUrl(startPos, endPos)) continue;
        candidates.push({ m, startPos, endPos });
      }
      if (!candidates.length) return callback(undefined);

      // Look back up to 25 lines for the most recent absolute path dir (resolves e.g. `shots/`)
      let fallbackDir = '';
      const lookbackStart = Math.max(0, run.startRow - 25);
      for (let r = run.startRow; r >= lookbackStart && !fallbackDir; r--) {
        const prevRun = r === run.startRow ? run : buildWrappedPathRun(buf, r, cols);
        if (!prevRun) continue;
        const prevMatches = window.PathLinks.extractPathMatches(prevRun.logical);
        for (let mi = prevMatches.length - 1; mi >= 0; mi--) {
          const d = window.PathLinks.dirnameOfAbsolute(prevMatches[mi].text);
          if (d) { fallbackDir = d; break; }
        }
        r = prevRun.startRow;
      }

      const cwd = terminalCwdFor(address);
      Promise.all(candidates.map(async ({ m, startPos, endPos }) => {
        const stat = await statBoxPathCached(m.text, cwd, fallbackDir);
        if (!stat) return null;
        return {
          text: m.text,
          range: { start: startPos, end: endPos },
          decorations: { pointerCursor: true, underline: true },
          activate(event) {
            if (term.hasSelection && term.hasSelection()) return;
            if (event) event.preventDefault();
            const newTab = Boolean(event && (event.button === 1 || event.ctrlKey || event.metaKey));
            openFilePreview(stat.path, { line: stat.line, cwd, fallbackDir, newTab });
          },
        };
      })).then((resolved) => {
        const links = resolved.filter(Boolean);
        callback(links.length ? links : undefined);
      }).catch(() => callback(undefined));
    },
  };
}

// WebLinksAddon only joins xterm soft-wrapped rows, so URLs split by coding-agent
// TUIs (explicit newlines, margins, indentation, boxes) or attach hydration get cut
// in half. Reassemble multi-row http(s):// URLs here; WebLinksAddon handles single-row URLs.
export function createWrappedUrlLinkProvider(term) {
  return {
    provideLinks(bufferLineNumber, callback) {
      const found = findWrappedUrlLinks(term, bufferLineNumber);
      if (!found.length) return callback(undefined);
      const links = found.map(({ text, range }) => ({
        text,
        range,
        decorations: { pointerCursor: true, underline: true },
        activate(event) {
          if (term.hasSelection && term.hasSelection()) return;
          if (event) event.preventDefault();
          openLink(text, event);
        },
      }));
      callback(links);
    },
  };
}
