/* Shared Viewer Controller (drawer in index.html & standalone /view?path=... page). */

import { escHtml, fmtBytes } from './utils.js';
import { t, errorText, locale } from '../app/i18n.js';
import { hostFetch } from '../app/box-host.js';
import { followThemeChanges } from './mermaid.js';
import {
  buildShellHtml,
  categoryLabel,
  renderBinaryCard,
  renderCodeBlock,
  renderCrumbs,
  renderDirView,
  renderHtmlView,
  renderImageView,
  renderInlineView,
  renderMarkdownView,
  renderMediaView,
  setButtonLabel,
  setSubbar,
} from './renderers.js';

// parentFolder(target): the folder to offer when `target` is not found: its parent as asked ('~/a/b.md:12' -> '~/a'),
// '.' for a bare name (the folder it was looked up in), '' when there is none above it.
export function parentFolder(target) {
  const p = String(target || '').trim().replace(/(:\d+){1,2}$/, '').replace(/\/+$/, '');
  if (!p || p === '~' || /^file:\/*$/.test(p)) return '';
  const cut = p.lastIndexOf('/');
  if (cut < 0) return '.';
  const parent = p.slice(0, cut);
  if (!parent) return '/';
  return /^file:\/*$/.test(parent) ? '/' : parent;
}

// describeOpenError(data, target, unreachable): what the viewer says when a path does not open, and the next steps it offers
// (`actions`: 'retry', 'copy' the path, 'folder' to open `folder`). `data` is the server's answer ({ error, message }); with
// `unreachable` the server could not be reached at all.
export function describeOpenError(data, target, unreachable = false) {
  if (unreachable) {
    return { title: t('viewer.server_unreachable'), hint: t('viewer.hint_unreachable'), actions: ['retry'], folder: '' };
  }
  const code = data && typeof data.error === 'string' ? data.error : '';
  const title = errorText(data, t('viewer.open_failed'));
  if (code === 'not_found') {
    const folder = parentFolder(target);
    return { title, hint: t('viewer.hint_not_found'), actions: folder ? ['copy', 'folder'] : ['copy'], folder };
  }
  if (code === 'permission_denied') {
    const folder = parentFolder(target);
    return {
      title: t('viewer.permission_denied'), hint: t('viewer.hint_permission_denied'),
      actions: folder ? ['copy', 'folder'] : ['copy'], folder,
    };
  }
  if (code === 'outside_root') return { title, hint: t('viewer.hint_outside_root'), actions: ['copy'], folder: '' };
  if (code === 'restricted_path') return { title, hint: t('viewer.hint_restricted'), actions: ['copy'], folder: '' };
  return { title, hint: t('viewer.hint_other'), actions: ['retry'], folder: '' };
}

// The standalone /view takes the Studio's theme as previews and usage do: the one this browser's Studio last used (no flash of
// another), then the box's (/api/theme); a switch in the Studio (the `storage` event) follows at once. In the drawer the Studio
// itself sets the theme, so themes.js (whose state.js reads the Studio's page) is loaded only here.
const THEME_KEY = 'swarmbox-herdr-theme';
async function followStudioTheme() {
  const { THEMES, DEFAULT_THEME } = await import('../app/themes.js');
  const apply = (name) => {
    const key = THEMES[name] ? name : DEFAULT_THEME;
    const root = document.documentElement;
    for (const [k, v] of Object.entries(THEMES[key].css)) root.style.setProperty(k, v);
    root.dataset.theme = key;
    root.dataset.colorScheme = THEMES[key].css['color-scheme'] || 'dark';
    document.querySelector('meta[name="theme-color"]')?.setAttribute('content', THEMES[key].css['--bg']);
  };
  try { apply(localStorage.getItem(THEME_KEY) || DEFAULT_THEME); } catch (_) { apply(DEFAULT_THEME); }
  fetch('/api/theme', { cache: 'no-store' }).then((r) => (r.ok ? r.json() : null))
    .then((d) => { if (d && d.theme) apply(d.theme); }).catch(() => {});
  window.addEventListener('storage', (e) => { if (e.key === THEME_KEY && e.newValue) apply(e.newValue); });
}

if (typeof document !== 'undefined' && document.querySelector?.('.sbv-standalone-root')) followStudioTheme();

// An answer of the file API that says no ({ ok: false, error }); a fetch that fails or a body that is not JSON (a proxy's page
// when the tunnel is down) is the server out of reach instead.
class ApiError extends Error {
  constructor(data) {
    super('api');
    this.data = data;
  }
}

async function getJson(url) {
  const res = await hostFetch(url);
  const data = await res.json();
  if (!res.ok || !data || data.ok === false) throw new ApiError(data || {});
  return data;
}

function isTypingTarget(el) {
  if (!el || !el.tagName) return false;
  return el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || el.tagName === 'SELECT' || Boolean(el.isContentEditable);
}

export function createViewer(opts) {
  const container = opts.container;
  const mode = opts.mode || 'drawer'; // 'drawer' | 'standalone'
  const onClose = opts.onClose || null;
  const onToast = opts.onToast || (() => {});

  const state = {
    path: '',
    displayPath: '',
    info: null,
    inline: null, // { title, subtitle, content, kind }
    siblingImages: [],
    siblingIdx: -1,
    zoom: 'fit', // 'fit' | number
    mdRaw: false,
    htmlSource: false,
    bust: 0, // the cache-buster of an explicit reload (Refresh); 0 otherwise
    codeJob: null, // the code table still being built in chunks (renderers.js)
    jsonPretty: true,
    codeWrap: false,
    expanded: false,
    focus: false, // full screen: the content alone, no header or subbar (F; Esc or the floating button leaves)
    lastOpen: null, // { target, opts }: what Refresh and Retry open again
  };
  let openSeq = 0; // a newer open() makes an older one stop drawing
  let historyStarted = false; // the standalone page's first file replaces its history entry; the next ones push one each
  let leftScroll = 0; // the scroll position of what the last open() replaced, saved in its history entry when a new one is pushed

  container.innerHTML = buildShellHtml(mode);
  followThemeChanges(); // drawn diagrams are drawn again in a new theme

  const badgeEl = container.querySelector('[data-role="badge"]');
  const crumbsEl = container.querySelector('[data-role="crumbs"]');
  const metaEl = container.querySelector('[data-role="meta"]');
  const subbarEl = container.querySelector('[data-role="subbar"]');
  const bodyEl = container.querySelector('[data-role="body"]');
  const refreshBtn = container.querySelector('[data-act="refresh"]');
  const dlLink = container.querySelector('[data-act="download"]');
  const newTabLink = container.querySelector('[data-act="new-tab"]');
  const copyPathBtn = container.querySelector('[data-act="copy-path"]');
  const expandBtn = container.querySelector('[data-act="expand"]');
  const moreBtn = container.querySelector('[data-act="more"]');
  const menuEl = container.querySelector('[data-role="menu"]');
  const actionsEl = container.querySelector('.sbv-head-actions');
  const shellEl = container.querySelector('.sbv-shell');
  const focusBtn = container.querySelector('[data-act="focus"]');

  const dom = { badgeEl, crumbsEl, metaEl, subbarEl, bodyEl, refreshBtn, dlLink, newTabLink };

  function viewUrlFor(p, line) {
    const qs = new URLSearchParams();
    qs.set('path', p);
    if (line) qs.set('line', String(line));
    return '/view?' + qs.toString();
  }

  async function loadSiblingImages(info) {
    state.siblingImages = [];
    state.siblingIdx = -1;
    try {
      const res = await hostFetch('/api/files/list?path=' + encodeURIComponent(info.dir));
      if (!res.ok) return;
      const data = await res.json();
      const imgs = (data.items || []).filter((it) => it.category === 'image');
      state.siblingImages = imgs;
      state.siblingIdx = imgs.findIndex((it) => it.path === info.path);
    } catch (_) {}
  }

  // setInlineBusy(on): the refresh button of an inline view spins (and does not take a second click) while its work runs
  function setInlineBusy(on) {
    if (!refreshBtn) return;
    refreshBtn.classList.toggle('is-spinning', Boolean(on));
    refreshBtn.disabled = Boolean(on);
  }

  // failSource(data, unreachable): HTML › Source did not load; the open-error flow, whose Retry opens Source again
  function failSource(data, unreachable) {
    const last = state.lastOpen;
    if (last) last.opts = { ...last.opts, htmlSource: true };
    showOpenError(state.displayPath || state.path, data, unreachable);
  }

  const ctx = { state, dom, open, onToast, seq: () => openSeq, failSource };

  // The phone's "More actions" menu (on a wide screen the group is inline and the button hidden)
  function menuOpen() {
    return Boolean(menuEl && menuEl.classList.contains('open'));
  }
  function setMenu(on, focusFirst = false) {
    if (!menuEl || !moreBtn) return;
    menuEl.classList.toggle('open', on);
    moreBtn.setAttribute('aria-expanded', String(on));
    if (on && focusFirst) {
      const first = [...menuEl.querySelectorAll('[data-act]')].find((el) => !el.classList.contains('hidden') && el.offsetParent !== null);
      if (first) first.focus();
    }
  }
  moreBtn?.addEventListener('click', () => setMenu(!menuOpen(), true));
  menuEl?.addEventListener('click', (ev) => {
    if (ev.target.closest('[data-act]')) setMenu(false);
  });
  actionsEl?.addEventListener('keydown', (ev) => {
    if (ev.key === 'Escape' && menuOpen()) {
      ev.preventDefault();
      ev.stopPropagation();
      setMenu(false);
      moreBtn.focus();
    }
  });
  document.addEventListener('pointerdown', (ev) => {
    if (menuOpen() && actionsEl && !actionsEl.contains(ev.target)) setMenu(false);
  });

  // In the Studio the drawer takes the focus when it opens, so Tab, R and the arrows act on it (closing gives it back)
  function takeFocus() {
    if (mode !== 'drawer' || !shellEl) return;
    if (typeof document !== 'undefined' && !container.contains(document.activeElement)) shellEl.focus({ preventScroll: true });
  }

  function showOpenError(target, data, unreachable) {
    const info = describeOpenError(data, target, unreachable);
    state.path = '';
    state.displayPath = target;
    state.info = null;
    state.siblingImages = [];
    state.siblingIdx = -1;
    badgeEl.textContent = t('viewer.badge_error');
    crumbsEl.textContent = target;
    metaEl.textContent = '';
    dlLink.classList.add('hidden');
    setSubbar(subbarEl, []);
    bodyEl.innerHTML = '';
    const box = document.createElement('div');
    box.className = 'sbv-error';
    box.setAttribute('role', 'alert');
    const title = document.createElement('div');
    title.className = 'sbv-error-title';
    title.textContent = info.title;
    const hint = document.createElement('div');
    hint.className = 'sbv-error-hint';
    hint.textContent = info.hint;
    box.append(title, hint);
    if (target) {
      const code = document.createElement('code');
      code.className = 'sbv-error-path';
      code.textContent = target;
      box.appendChild(code);
    }
    const acts = document.createElement('div');
    acts.className = 'sbv-error-acts';
    const last = state.lastOpen;
    const add = (label, onClick) => {
      const b = document.createElement('button');
      b.type = 'button';
      b.className = 'sbv-pill-btn';
      b.textContent = label;
      b.addEventListener('click', onClick);
      acts.appendChild(b);
    };
    for (const act of info.actions) {
      if (act === 'retry' && last) add(t('viewer.retry'), () => open(last.target, last.opts));
      if (act === 'copy') {
        add(t('viewer.copy_path'), () => {
          navigator.clipboard?.writeText(target).then(() => onToast(t('viewer.path_copied'))).catch(() => {});
        });
      }
      if (act === 'folder' && info.folder) {
        const opts = last ? { cwd: last.opts.cwd, fallbackDir: last.opts.fallbackDir } : {};
        add(t('viewer.open_folder'), () => open(info.folder, opts));
      }
    }
    if (acts.childElementCount) box.appendChild(acts);
    bodyEl.appendChild(box);
  }

  function openInline(inlineOpts = {}) {
    openSeq++; // a file still loading does not draw over this document
    const title = String(inlineOpts.title || '');
    const subtitle = String(inlineOpts.subtitle || '');
    const content = String(inlineOpts.content == null ? '' : inlineOpts.content);
    const kind = inlineOpts.kind === 'diff' ? 'diff' : inlineOpts.kind === 'md' ? 'md' : 'log';

    state.path = '';
    state.displayPath = title;
    state.info = null;
    state.mdRaw = false;
    state.inline = {
      title, subtitle, content, kind,
      actions: Array.isArray(inlineOpts.actions) ? inlineOpts.actions : [],
      note: String(inlineOpts.note || ''),
      noteTone: String(inlineOpts.noteTone || ''),
      tag: String(inlineOpts.tag || ''),
      refresh: inlineOpts.refresh && typeof inlineOpts.refresh.onClick === 'function' ? inlineOpts.refresh : null,
    };

    badgeEl.textContent = inlineOpts.badge ? String(inlineOpts.badge) : t(kind === 'diff' ? 'viewer.badge_diff' : kind === 'md' ? 'viewer.badge_md' : 'viewer.badge_log');
    crumbsEl.innerHTML = '';
    const sp = document.createElement('span');
    sp.className = 'sbv-crumb-cur';
    sp.textContent = title || (kind === 'diff' ? t('viewer.diff') : t('viewer.output'));
    if (subtitle) sp.title = subtitle;
    crumbsEl.appendChild(sp);
    metaEl.textContent = subtitle;

    dlLink.classList.add('hidden');
    if (newTabLink) newTabLink.classList.add('hidden');
    if (refreshBtn) {
      // An inline view with `refresh` ({ title, onClick, busy }) shows the header's refresh button for it (spinning while busy)
      const r = state.inline.refresh;
      refreshBtn.classList.toggle('hidden', !r);
      const words = r ? String(r.title || t('viewer.refresh')) : t('viewer.refresh');
      setButtonLabel(refreshBtn, words, r ? words : t('viewer.refresh_key'));
      setInlineBusy(Boolean(r && r.busy));
    }

    setButtonLabel(copyPathBtn, t('viewer.copy'));
    renderInlineView(ctx);
    takeFocus();
    return true;
  }

  async function open(targetPath, openOpts = {}) {
    const seq = ++openSeq;
    const stale = () => seq !== openSeq;
    const qs = new URLSearchParams();
    qs.set('path', targetPath);
    if (openOpts.cwd) qs.set('cwd', openOpts.cwd);
    if (openOpts.fallbackDir) qs.set('fallbackDir', openOpts.fallbackDir);

    state.inline = null;
    state.lastOpen = { target: targetPath, opts: { ...openOpts } };
    if (newTabLink) newTabLink.classList.remove('hidden');
    if (refreshBtn) {
      refreshBtn.classList.remove('hidden');
      setButtonLabel(refreshBtn, t('viewer.refresh'), t('viewer.refresh_key'));
      setInlineBusy(false);
    }
    setButtonLabel(copyPathBtn, t('viewer.copy_path'));
    state.zoom = 'fit';
    state.mdRaw = false;
    state.htmlSource = Boolean(openOpts.htmlSource);
    state.bust = openOpts.reload ? Date.now() : 0;
    state.codeJob = null;
    leftScroll = bodyEl.scrollTop;
    bodyEl.innerHTML = '<div class="sbv-loading" role="status">' + escHtml(t('viewer.loading')) + '</div>';
    setSubbar(subbarEl, []);
    takeFocus();

    try {
      const stat = await getJson('/api/files/stat?' + qs.toString());
      if (stale()) return false;
      const drawn = await render(stat, openOpts, stale);
      if (drawn && openOpts.scroll && !stale()) bodyEl.scrollTop = openOpts.scroll;
      return drawn;
    } catch (err) {
      if (stale()) return false;
      if (err instanceof ApiError) showOpenError(targetPath, err.data, false);
      else showOpenError(targetPath, null, true);
      return false;
    }
  }

  // syncHistory(url, openOpts): the standalone page keeps one history entry per file or folder opened, so the browser's Back and
  // Forward walk them. The first one, a Refresh, a different line of the same file and an entry the browser went back or forward to
  // replace the current entry; anything else pushes one, after the scroll position of the one it leaves is saved in it.
  function syncHistory(url, openOpts) {
    const here = window.location.pathname + window.location.search;
    const samePath = (u) => new URLSearchParams(u.split('?')[1] || '').get('path') === new URLSearchParams(here.split('?')[1] || '').get('path');
    if (openOpts.fromHistory || openOpts.reload || !historyStarted || samePath(url)) {
      if (here !== url) window.history.replaceState(window.history.state, '', url);
    } else {
      window.history.replaceState({ ...(window.history.state || {}), scroll: leftScroll }, '', here);
      window.history.pushState(null, '', url);
    }
    historyStarted = true;
  }

  async function render(stat, openOpts, stale) {
    if (openOpts.line && !stat.line) stat.line = Number(openOpts.line) || null;
    state.path = stat.path;
    state.displayPath = stat.displayPath;
    state.info = stat;

    badgeEl.textContent = categoryLabel(stat.category).toLocaleUpperCase(locale());
    renderCrumbs(crumbsEl, stat.path, stat.displayPath, open);
    metaEl.textContent = stat.kind === 'dir' ? t('viewer.directory') : fmtBytes(stat.size);

    if (stat.kind === 'file' && stat.rawUrl) {
      dlLink.href = stat.rawUrl + '?download=1';
      dlLink.setAttribute('download', stat.name);
      dlLink.classList.remove('hidden');
    } else {
      dlLink.classList.add('hidden');
    }
    if (newTabLink) {
      newTabLink.href = viewUrlFor(stat.path, stat.line);
    }
    if (mode === 'standalone') {
      document.title = t('viewer.doc_title', { name: stat.name });
      syncHistory(viewUrlFor(stat.path, stat.line), openOpts);
    }

    if (stat.kind === 'dir') {
      const data = await getJson('/api/files/list?path=' + encodeURIComponent(stat.path));
      if (stale()) return false;
      renderDirView(ctx, data);
      return true;
    }

    if (stat.category === 'image') {
      await loadSiblingImages(stat);
      if (stale()) return false;
      renderImageView(ctx, stat);
      return true;
    }

    if (stat.category === 'html') {
      await renderHtmlView(ctx, stat);
      return true;
    }

    if (stat.category === 'pdf' || stat.category === 'video' || stat.category === 'audio') {
      renderMediaView(ctx, stat);
      return true;
    }

    if (stat.category === 'markdown' || stat.category === 'json' || stat.category === 'code') {
      const data = await getJson('/api/files/read?path=' + encodeURIComponent(stat.path));
      if (stale()) return false;
      // the server read NUL bytes: a binary file, whatever its name says
      if (data.binary) {
        badgeEl.textContent = categoryLabel('binary').toLocaleUpperCase(locale());
        renderBinaryCard(bodyEl, stat);
        return true;
      }
      data.line = stat.line;
      data.endLine = stat.endLine;
      data.rawUrl = stat.rawUrl;
      if (stat.category === 'markdown') {
        renderMarkdownView(ctx, data);
        return true;
      }
      const isJson = stat.category === 'json';
      // Wrap is a class on the drawn table; Formatted/Raw draw it again, at the same scroll position
      const textBar = () => {
        const btns = [];
        if (isJson) {
          btns.push({ label: t('viewer.formatted'), active: state.jsonPretty, onClick: () => setPretty(true) });
          btns.push({ label: t('viewer.raw'), active: !state.jsonPretty, onClick: () => setPretty(false) });
        }
        btns.push({ label: t('viewer.wrap'), active: state.codeWrap, onClick: toggleWrap });
        btns.push({ spacer: true });
        btns.push({
          label: t('viewer.copy'),
          onClick: () => {
            navigator.clipboard?.writeText(data.content || '').then(() => onToast(t('viewer.copied_clipboard'))).catch(() => {});
          },
        });
        setSubbar(subbarEl, btns);
      };
      const setPretty = (on) => {
        if (state.jsonPretty === on) return;
        state.jsonPretty = on;
        textBar();
        renderCodeBlock(ctx, data.content || '', data, isJson, undefined, true);
      };
      const toggleWrap = () => {
        state.codeWrap = !state.codeWrap;
        textBar();
        bodyEl.querySelector('.sbv-code-view')?.classList.toggle('wrap', state.codeWrap);
      };
      textBar();
      renderCodeBlock(ctx, data.content || '', data, isJson);
      return true;
    }

    // Binary fallback
    renderBinaryCard(bodyEl, stat);
    return true;
  }

  // Header actions
  container.querySelector('[data-act="refresh"]')?.addEventListener('click', () => {
    if (state.inline) {
      if (state.inline.refresh) state.inline.refresh.onClick();
      return;
    }
    if (state.path) open(state.path, { line: state.info?.line, reload: true });
    else if (state.lastOpen) open(state.lastOpen.target, { ...state.lastOpen.opts, reload: true });
  });
  container.querySelector('[data-act="copy-path"]')?.addEventListener('click', () => {
    if (state.inline) {
      navigator.clipboard?.writeText(state.inline.content || '').then(() => onToast(t('viewer.copied_clipboard'))).catch(() => {});
      return;
    }
    if (!state.displayPath) return;
    navigator.clipboard?.writeText(state.displayPath).then(() => onToast(t('viewer.path_copied'))).catch(() => {});
  });
  container.querySelector('[data-act="expand"]')?.addEventListener('click', () => {
    state.expanded = !state.expanded;
    container.classList.toggle('expanded', state.expanded);
    expandBtn?.setAttribute('aria-pressed', String(state.expanded));
  });
  // Full screen: the shell takes the browser's full screen where it can (the Fullscreen API; not on an iPhone) and, in any case,
  // hides the header and the subbar. Leaving the browser's full screen (its own Esc) leaves it too.
  function setFocus(on) {
    on = Boolean(on);
    if (state.focus === on) return;
    state.focus = on;
    shellEl.classList.toggle('is-focus', on);
    focusBtn?.setAttribute('aria-pressed', String(on));
    if (typeof document === 'undefined') return;
    if (on) {
      if (shellEl.requestFullscreen && !document.fullscreenElement) shellEl.requestFullscreen().catch(() => {});
      shellEl.focus({ preventScroll: true });
    } else if (document.fullscreenElement === shellEl) {
      document.exitFullscreen().catch(() => {});
    }
  }
  if (typeof document !== 'undefined') {
    document.addEventListener('fullscreenchange', () => {
      if (state.focus && document.fullscreenElement !== shellEl) setFocus(false);
    });
  }
  focusBtn?.addEventListener('click', () => setFocus(!state.focus));
  container.querySelector('[data-act="focus-exit"]')?.addEventListener('click', () => setFocus(false));

  // The standalone page's Back and Forward open the file or folder of the entry, at the scroll position it was left at
  if (mode === 'standalone' && typeof window !== 'undefined') {
    window.addEventListener('popstate', (ev) => {
      const qs = new URLSearchParams(window.location.search);
      const target = qs.get('path');
      if (!target) return;
      const line = Number(qs.get('line')) || null;
      open(target, { line, fromHistory: true, scroll: (ev.state && ev.state.scroll) || 0 });
    });
  }

  container.querySelector('[data-act="close"]')?.addEventListener('click', () => {
    if (onClose) onClose();
  });

  // Keyboard navigation when viewer is active
  function handleKey(ev) {
    if (ev.defaultPrevented || ev.altKey || ev.ctrlKey || ev.metaKey || isTypingTarget(ev.target)) return;
    if (ev.key === 'Escape' && menuOpen()) {
      ev.preventDefault();
      setMenu(false);
    } else if (ev.key === 'Escape' && state.focus) {
      ev.preventDefault();
      setFocus(false);
    } else if ((ev.key === 'f' || ev.key === 'F') && !ev.repeat) {
      ev.preventDefault();
      setFocus(!state.focus);
    } else if ((ev.key === 'r' || ev.key === 'R') && !ev.repeat) {
      if (!refreshBtn || refreshBtn.disabled || refreshBtn.classList.contains('hidden')) return;
      ev.preventDefault();
      refreshBtn.click();
    } else if (ev.key === 'ArrowLeft' && state.info?.category === 'image' && state.siblingIdx > 0) {
      ev.preventDefault();
      open(state.siblingImages[state.siblingIdx - 1].path);
    } else if (ev.key === 'ArrowRight' && state.info?.category === 'image' && state.siblingIdx >= 0 && state.siblingIdx < state.siblingImages.length - 1) {
      ev.preventDefault();
      open(state.siblingImages[state.siblingIdx + 1].path);
    }
  }

  return {
    open,
    openInline,
    setInlineBusy,
    getInlineTag: () => (state.inline ? state.inline.tag : ''),
    handleKey,
    isFocused: () => state.focus,
    setFocus,
    getPath: () => state.path,
    viewUrlFor,
  };
}
