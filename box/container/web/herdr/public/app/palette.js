// The command palette (Ctrl+K / Cmd+K, Alt+K): one search box over everything the keyboard can reach. Its rows: the open tabs
// (jump to one), the parked sessions (wake one), the actions on the active tab (new worktree, merge, park, rename) and of the
// Studio (new agent, new shell, sysop, sidebar, theme, settings, the previews, the usage, the tour),
// and the repositories of the box (an agent in one, a worktree of
// one). The search is fuzzy (palette-match.js); arrows or Ctrl+N/P move, Enter runs, Esc closes. It opens in the Studio popover,
// so the global key handling of app.js (Esc, the popover's own keys) applies to it as to every other popover. For a screen reader
// it is a labelled dialog with a combobox over a listbox (aria-activedescendant follows the selection), the count is said once the
// typing pauses, and the focus goes back where it was on close. The search words of each command are in the catalogs (kw_*):
// those of the interface language and the English ones both match.

import { boxFetch } from './box-call.js';
import { state, actions, agentLabel } from './state.js';
import { t, errorText } from './i18n.js';
import WORDS from './i18n/palette.js';
import { tabDisplayName, tabAgentKind, pixelIconHtml, shortDisplayPath, ICO_BRANCH_SVG, ICO_FOLDER_SVG } from './icons.js';
import { openPopover, closePopover, showTermToast, scrollWithin } from './ui-chrome.js';
import { openNewAgentPopover } from './new-agent.js';
import { openWorktreePopover, wakePin, terminalRepoGroupInfo } from './worktrees.js';
import { rankItems } from './palette-match.js';
import { formatChord, formatShortcut } from './shortcuts.js';
import { startTour } from './tour.js';

const MAX_ROWS = 60;
// The result count is announced once the typing pauses, not on every key.
const ANNOUNCE_MS = 400;

// A command's search words (palette.kw_*): the interface language's and the English ones, so muscle memory in either finds it.
export function keywords(key) {
  const en = WORDS['en-US'][key] || '';
  // i18n-keys: kw_active kw_merge kw_new_agent kw_new_shell kw_park kw_parked kw_previews kw_rename kw_repo kw_repo_wt kw_settings kw_sidebar kw_sysop kw_sysop_focus kw_sysop_now kw_sysop_reset_width kw_theme kw_tour kw_usage kw_worktree_here kw_browser
  const here = t(`palette.${key}`);
  return here && here !== en ? `${en} ${here}` : en;
}

// The shortcut runner of app.js (runAltShortcut): the palette's Studio actions are the Alt shortcuts, run the same way.
let runShortcut = () => {};

export function initCommandPalette({ runAltShortcut } = {}) {
  if (typeof runAltShortcut === 'function') runShortcut = runAltShortcut;
}

// Ctrl+K and Cmd+K open (or close) the palette from anywhere, but Ctrl+K typed in a terminal stays the shell's kill-line: there
// Cmd+K or Alt+K opens it. Alt+K is matched by app.js with the other Alt shortcuts.
export function isPaletteKey(e) {
  if (!e || e.altKey || e.shiftKey || !(e.ctrlKey || e.metaKey)) return false;
  if (e.code !== 'KeyK' && String(e.key || '').toLowerCase() !== 'k') return false;
  if (e.ctrlKey && !e.metaKey) {
    const target = e.target;
    if (target && target.classList && target.classList.contains('xterm-helper-textarea')) return false;
  }
  return true;
}

// Close a tab and keep its session parked (DELETE ?park=1 turns an auto pin into a parked one); a tab without a pin is pinned
// first. A tab whose pin is already manual parks on any close.
export async function parkTab(address) {
  const term = state.terminals.find((x) => x.address === address);
  if (!term) return false;
  const pinId = term.labels && term.labels['swarmbox.pin_id'];
  if (!pinId) {
    const r = await boxFetch('/api/pins', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ terminal: address }),
    }).catch(() => null);
    if (!r || !r.ok) {
      const d = r ? await r.json().catch(() => ({})) : {};
      showTermToast(errorText(d, t('palette.park_failed')), 'error');
      return false;
    }
  }
  const r = await boxFetch(`/api/tabs/${encodeURIComponent(address)}?park=1`, { method: 'DELETE' }).catch(() => null);
  if (!r || !r.ok) {
    showTermToast(t('palette.park_failed'), 'error');
    return false;
  }
  showTermToast(t('palette.parked', { title: tabDisplayName(term) }));
  return true;
}

// The Studio's own pages open in a browser tab when their panel is not there.
function openPage(url) {
  if (typeof window !== 'undefined' && typeof window.open === 'function') window.open(url, '_blank', 'noopener');
}

// /usage and /previews open in the Studio's side panel (page-panel.js), else in a browser tab.
function openStudioPage(name) {
  if (typeof actions.openPanel !== 'function' || !actions.openPanel(name)) openPage(`/${name}`);
}

function spawn(preset, opts) {
  if (typeof actions.spawnTab === 'function') actions.spawnTab(preset, opts);
}

function tabRepo(term) {
  const g = term ? terminalRepoGroupInfo(term) : null;
  return g && g.isGit && g.root ? g : null;
}

// Every command, in the order an empty search shows them. A command: { id, kind, title, sub, keywords, hint, icon, run }.
// projects: GET /api/projects' `projects` ([{ path, name }]), or [] before it answered.
export function buildCommands(projects = []) {
  const out = [];
  const active = state.terminals.find((x) => x.address === state.activeId) || null;

  state.terminals.forEach((term, i) => {
    const kind = tabAgentKind(term) || 'shell';
    const branch = term.labels && term.labels['swarmbox.worktree'] ? term.labels['swarmbox.branch'] || '' : '';
    const cwd = shortDisplayPath((term.foreground && term.foreground.cwd) || term.cwd || '');
    out.push({
      id: `tab:${term.address}`,
      kind: 'tab',
      title: tabDisplayName(term),
      sub: [agentLabel(kind), branch, cwd].filter(Boolean).join(' · '),
      keywords: term.address === state.activeId ? keywords('kw_active') : '',
      hint: i < 9 ? formatChord(['Alt', String(i + 1)]) : '',
      icon: pixelIconHtml(kind),
      current: term.address === state.activeId,
      run: () => {
        if (typeof actions.exitSysopFocus === 'function') actions.exitSysopFocus();
        if (term.address === state.activeId) { if (typeof actions.focusTerminalIfDesktop === 'function') actions.focusTerminalIfDesktop(); }
        else if (typeof actions.connectPty === 'function') actions.connectPty(term.address);
      },
    });
  });

  for (const pin of Array.isArray(state.pins) ? state.pins : []) {
    if (!pin || !pin.parked || pin.missing_cwd) continue;
    out.push({
      id: `pin:${pin.id}`,
      kind: 'parked',
      title: t('palette.wake', { title: pin.title || shortDisplayPath(pin.cwd) }),
      sub: [agentLabel(pin.agent || 'shell'), pin.worktree && pin.worktree.branch, shortDisplayPath(pin.cwd)].filter(Boolean).join(' · '),
      keywords: keywords('kw_parked'),
      icon: pixelIconHtml(pin.agent || 'shell'),
      run: () => wakePin(pin.id),
    });
  }

  const action = (id, title, extra) => out.push({ id: `act:${id}`, kind: 'action', title, sub: '', keywords: '', ...extra });
  const activeRepo = tabRepo(active);
  if (activeRepo) {
    action('worktree-here', t('palette.new_worktree_in', { repo: activeRepo.name }), {
      sub: t('palette.new_worktree_sub'),
      keywords: keywords('kw_worktree_here'),
      icon: ICO_BRANCH_SVG,
      run: () => spawn('agent', { cwd: activeRepo.root, worktree_choice: 'new' }),
    });
  }
  if (active && active.labels && active.labels['swarmbox.worktree']) {
    action('merge', t('palette.merge', { branch: active.labels['swarmbox.branch'] || 'worktree' }), {
      sub: t('palette.merge_sub', { base: active.labels['swarmbox.base'] || 'main' }),
      keywords: keywords('kw_merge'),
      icon: ICO_BRANCH_SVG,
      run: () => openWorktreePopover(active.address),
    });
  }
  if (active && active.kind !== 'chat') {
    action('park', t('palette.park', { title: tabDisplayName(active) }), {
      sub: t('palette.park_sub'),
      keywords: keywords('kw_park'),
      run: () => parkTab(active.address),
    });
  }
  if (active) {
    action('rename', t('palette.rename'), { hint: formatShortcut('rename'), keywords: keywords('kw_rename'), run: () => runShortcut({ action: 'rename' }) });
  }
  action('new-agent', t('palette.new_agent'), { hint: formatShortcut('new_agent'), keywords: keywords('kw_new_agent'), run: () => runShortcut({ action: 'new-agent' }) });
  action('new-shell', t('palette.new_shell'), { hint: formatShortcut('new_shell'), keywords: keywords('kw_new_shell'), run: () => runShortcut({ action: 'new-shell' }) });
  action('sysop', t('palette.toggle_sysop'), { hint: formatShortcut('sysop'), keywords: keywords('kw_sysop'), run: () => runShortcut({ action: 'sysop' }) });
  action('sysop-focus', t('palette.focus_sysop'), { hint: formatShortcut('sysop_focus'), keywords: keywords('kw_sysop_focus'), run: () => runShortcut({ action: 'sysop-focus' }) });
  action('sysop-now', t('palette.sysop_now'), { hint: formatShortcut('sysop_now'), keywords: keywords('kw_sysop_now'), run: () => runShortcut({ action: 'sysop-now' }) });
  action('sysop-reset-width', t('palette.reset_sysop_width'), { keywords: keywords('kw_sysop_reset_width'), run: () => runShortcut({ action: 'sysop-reset-width' }) });
  action('sidebar', t('palette.toggle_sidebar'), { hint: formatShortcut('sidebar'), keywords: keywords('kw_sidebar'), run: () => runShortcut({ action: 'sidebar' }) });
  action('theme', t('palette.next_theme'), { hint: formatShortcut('theme'), keywords: keywords('kw_theme'), run: () => runShortcut({ action: 'theme' }) });
  action('settings', t('palette.settings'), { hint: formatShortcut('settings'), keywords: keywords('kw_settings'), run: () => runShortcut({ action: 'settings' }) });
  action('previews', t('palette.previews'), { sub: t('palette.previews_sub'), hint: formatShortcut('previews'), keywords: keywords('kw_previews'), run: () => openStudioPage('previews') });
  action('usage', t('palette.usage'), {
    sub: t('palette.usage_sub'),
    hint: formatShortcut('usage'),
    keywords: keywords('kw_usage'),
    run: () => openStudioPage('usage'),
  });
  action('browser', t('palette.browser'), { sub: t('palette.browser_sub'), keywords: keywords('kw_browser'), run: () => openStudioPage('browser') });
  action('tour', t('palette.tour'), { keywords: keywords('kw_tour'), run: () => startTour() });

  // The repositories: those of the open tabs, then the rest the box found, each once.
  const seen = new Set();
  const repos = [];
  for (const term of state.terminals) {
    const g = tabRepo(term);
    if (g && !seen.has(g.root)) { seen.add(g.root); repos.push({ path: g.root, name: g.name }); }
  }
  for (const p of Array.isArray(projects) ? projects : []) {
    if (p && p.path && !seen.has(p.path)) { seen.add(p.path); repos.push({ path: p.path, name: p.name || p.path.split('/').pop() }); }
  }
  for (const repo of repos) {
    out.push({
      id: `repo:${repo.path}`,
      kind: 'repo',
      title: t('palette.agent_in', { repo: repo.name }),
      sub: shortDisplayPath(repo.path),
      keywords: keywords('kw_repo'),
      icon: ICO_FOLDER_SVG,
      run: () => openNewAgentPopover(false, repo.path),
    });
    if (!activeRepo || activeRepo.root !== repo.path) {
      out.push({
        id: `repo-wt:${repo.path}`,
        kind: 'repo',
        title: t('palette.new_worktree_in', { repo: repo.name }),
        sub: shortDisplayPath(repo.path),
        keywords: keywords('kw_repo_wt'),
        icon: ICO_BRANCH_SVG,
        run: () => spawn('agent', { cwd: repo.path, worktree_choice: 'new' }),
      });
    }
  }
  return out;
}

// ---- the box ------------------------------------------------------------------------------------------------------------

let projectsCache = [];
let openToken = 0;

function highlight(text, indices) {
  const frag = document.createDocumentFragment();
  const marks = new Set(indices);
  let run = '';
  let inMark = false;
  const flush = () => {
    if (!run) return;
    if (inMark) { const m = document.createElement('mark'); m.textContent = run; frag.appendChild(m); }
    else frag.appendChild(document.createTextNode(run));
    run = '';
  };
  [...text].forEach((ch, i) => {
    const m = marks.has(i);
    if (m !== inMark) { flush(); inMark = m; }
    run += ch;
  });
  flush();
  return frag;
}

export function isCommandPaletteOpen() {
  return Boolean(state.popoverOpen && document.querySelector('#studio-popover .cmdk'));
}

export function toggleCommandPalette() {
  if (isCommandPaletteOpen()) { closePopover(); return; }
  openCommandPalette();
}

export function openCommandPalette() {
  if (typeof document === 'undefined') return;
  if (state.settingsOpen || state.fileDrawerOpen || state.pagePanel) return;
  const token = ++openToken;
  let commands = buildCommands(projectsCache);
  let shown = [];
  let sel = 0;
  // Where the focus was: it goes back there when the palette closes (Esc, a click outside, Ctrl+K, or before a command runs).
  const back = document.activeElement && document.activeElement !== document.body ? document.activeElement : null;
  // Each command keeps one option id while the palette is open, whatever its row (aria-activedescendant names it).
  const optionIds = new Map();
  const optionId = (item) => {
    if (!optionIds.has(item.id)) optionIds.set(item.id, `cmdk-opt-${optionIds.size}`);
    return optionIds.get(item.id);
  };

  const root = document.createElement('div');
  root.className = 'cmdk';
  const head = document.createElement('div');
  head.className = 'spop-head cmdk-head';
  const input = document.createElement('input');
  input.type = 'text';
  input.className = 'cmdk-input';
  input.placeholder = t('palette.placeholder');
  input.setAttribute('aria-label', t('palette.title'));
  input.setAttribute('role', 'combobox');
  input.setAttribute('aria-controls', 'cmdk-list');
  input.setAttribute('aria-expanded', 'true');
  input.setAttribute('aria-autocomplete', 'list');
  input.autocomplete = 'off';
  input.spellcheck = false;
  head.appendChild(input);
  root.appendChild(head);
  const list = document.createElement('div');
  list.className = 'cmdk-list';
  list.id = 'cmdk-list';
  list.setAttribute('role', 'listbox');
  list.setAttribute('aria-label', t('palette.title'));
  root.appendChild(list);
  const empty = document.createElement('div');
  empty.className = 'cmdk-empty';
  empty.textContent = t('palette.no_match');
  empty.hidden = true;
  root.appendChild(empty);
  // The count (or "Nothing matches."), said once per search: polite, after the typing pauses.
  const status = document.createElement('div');
  status.className = 'cmdk-status';
  status.setAttribute('role', 'status');
  status.setAttribute('aria-live', 'polite');
  root.appendChild(status);
  let announceTimer = null;
  const announce = () => {
    clearTimeout(announceTimer);
    announceTimer = setTimeout(() => {
      status.textContent = shown.length ? t('palette.results', { n: shown.length }) : t('palette.no_match');
    }, ANNOUNCE_MS);
  };
  const foot = document.createElement('div');
  foot.className = 'cmdk-foot';
  foot.textContent = t('palette.footer');
  root.appendChild(foot);

  const kindLabel = { tab: t('palette.kind_tab'), parked: t('palette.kind_parked'), action: t('palette.kind_action'), repo: t('palette.kind_repo') };

  function restoreFocus() {
    clearTimeout(announceTimer);
    if (back && back.isConnected !== false && typeof back.focus === 'function') {
      try { back.focus({ preventScroll: true }); } catch (_) {}
    }
  }

  function run(cmd) {
    if (!cmd) return;
    closePopover();
    try { Promise.resolve(cmd.run()).catch(() => {}); } catch (_) {}
  }

  function select(i) {
    if (!shown.length) { input.removeAttribute('aria-activedescendant'); return; }
    sel = (i + shown.length) % shown.length;
    list.querySelectorAll('.cmdk-row').forEach((row, n) => {
      row.classList.toggle('is-sel', n === sel);
      row.setAttribute('aria-selected', n === sel ? 'true' : 'false');
      if (n === sel) {
        input.setAttribute('aria-activedescendant', row.id);
        scrollWithin(list, row);
      }
    });
  }

  function render() {
    shown = rankItems(commands, input.value).slice(0, MAX_ROWS);
    list.innerHTML = '';
    empty.hidden = shown.length > 0;
    list.hidden = !shown.length;
    input.setAttribute('aria-expanded', shown.length ? 'true' : 'false');
    if (!shown.length) { select(0); return; }
    shown.forEach(({ item, indices }, n) => {
      const row = document.createElement('div');
      row.className = `cmdk-row is-${item.kind}${item.current ? ' is-current' : ''}`;
      row.id = optionId(item);
      row.setAttribute('role', 'option');
      const ico = document.createElement('span');
      ico.className = 'cmdk-ico';
      ico.innerHTML = item.icon || '›';
      const text = document.createElement('span');
      text.className = 'cmdk-text';
      const title = document.createElement('span');
      title.className = 'cmdk-title';
      title.appendChild(highlight(item.title, indices));
      text.appendChild(title);
      if (item.sub) {
        const sub = document.createElement('span');
        sub.className = 'cmdk-sub';
        sub.textContent = item.sub;
        text.appendChild(sub);
      }
      const side = document.createElement('span');
      side.className = 'cmdk-side';
      if (item.hint) { const k = document.createElement('kbd'); k.textContent = item.hint; side.appendChild(k); }
      const kind = document.createElement('span');
      kind.className = 'cmdk-kind';
      kind.textContent = kindLabel[item.kind] || '';
      side.appendChild(kind);
      row.append(ico, text, side);
      row.addEventListener('mousemove', () => { if (sel !== n) select(n); });
      row.addEventListener('click', () => run(item));
      list.appendChild(row);
    });
    select(0);
  }

  input.addEventListener('input', () => { render(); announce(); });
  input.addEventListener('keydown', (e) => {
    const ctrl = e.ctrlKey && !e.metaKey && !e.altKey;
    if (e.key === 'ArrowDown' || (ctrl && e.key.toLowerCase() === 'n')) { e.preventDefault(); select(sel + 1); }
    else if (e.key === 'ArrowUp' || (ctrl && e.key.toLowerCase() === 'p')) { e.preventDefault(); select(sel - 1); }
    else if (e.key === 'PageDown') { e.preventDefault(); select(Math.min(sel + 8, shown.length - 1)); }
    else if (e.key === 'PageUp') { e.preventDefault(); select(Math.max(sel - 8, 0)); }
    else if (e.key === 'Enter') { e.preventDefault(); run(shown[sel] && shown[sel].item); }
  });

  // Ctrl/Cmd+K (and Alt+K) again closes it; app.js calls this for every key while the popover is open.
  openPopover(root, (e) => {
    if (isPaletteKey(e) || (e.altKey && !e.ctrlKey && !e.metaKey && (e.code === 'KeyK' || String(e.key).toLowerCase() === 'k'))) {
      e.preventDefault();
      e.stopPropagation();
      closePopover();
      return true;
    }
    return false;
  }, { label: t('palette.title'), onClose: restoreFocus });
  render();
  requestAnimationFrame(() => input.focus());

  // The repositories come from the box; the rows grow when they arrive, keeping what was typed and selected.
  boxFetch('/api/projects', { cache: 'no-store' })
    .then((r) => (r.ok ? r.json() : null))
    .then((d) => {
      if (!d || !Array.isArray(d.projects)) return;
      projectsCache = d.projects;
      if (token !== openToken || !isCommandPaletteOpen()) return;
      const keep = shown[sel] && shown[sel].item.id;
      commands = buildCommands(projectsCache);
      render();
      const at = shown.findIndex((s) => s.item.id === keep);
      if (at > 0) select(at);
    })
    .catch(() => {});
}
