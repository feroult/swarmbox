// The command palette (Ctrl+K / Cmd+K, Alt+K): one search box over everything the keyboard can reach. Its rows: the open tabs
// (jump to one), the parked sessions (wake one), the actions on the active tab (new worktree, merge, park, rename) and of the
// Studio (new agent, new shell, sysop, sidebar, theme, settings, the previews, the usage, the tour),
// and the repositories of the box (an agent in one, a worktree of
// one). The search is fuzzy (palette-match.js); arrows or Ctrl+N/P move, Enter runs, Esc closes. It opens in the Studio popover,
// so the global key handling of app.js (Esc, the popover's own keys) applies to it as to every other popover. For a screen reader
// it is a labelled dialog with a combobox over a listbox (aria-activedescendant follows the selection), the count is said once the
// typing pauses, and the focus goes back where it was on close. The search words of each command are in the catalogs (kw_*):
// those of the interface language and the English ones both match.

import { readGroup } from './box-api.js';
import { parkTab as park } from './box-tabs.js';
import { leaves } from './soon.js';
import { state, actions, agentLabel } from './state.js';
import { t } from './i18n.js';
import WORDS from './i18n/palette.js';
import { tabDisplayName, tabAgentKind, pixelIconHtml, shortDisplayPath, ICO_BRANCH_SVG, ICO_FOLDER_SVG, ICO_SEARCH_SVG } from './icons.js';
import { openPopover, closePopover, showTermToast, scrollWithin, tried } from './ui-chrome.js';
import { winKeys } from './window.js';
import { openNewAgentPopover } from './new-agent.js';
import { openWorktreePopover, resumeSession, terminalRepoGroupInfo } from './worktrees.js';
import { rankItems } from './palette-match.js';
import { formatChord, formatShortcut } from './shortcuts.js';
import { startTour } from './tour.js';
import { knownPages } from './link-router.js';
import { addressHere } from './previews-here.js';

// The signs of the actions (a repository's and a worktree's have their own)
const SIGNS = {
  park: '<path d="M3.2 8.6l3.1 3.1 6.5-7.2"/>',
  rename: '<path d="M2.8 13.2h2.4l7.6-7.6-2.4-2.4-7.6 7.6Z"/>',
  'new-agent': '<path d="M8 3.2v9.6M3.2 8h9.6"/>',
  'new-shell': '<path d="m3 4.4 3.4 3.4L3 11.2M8.4 11.8H13"/>',
  sysop: '<rect x="1.8" y="2.8" width="12.4" height="10.4" rx="2"/><path d="M10 2.8v10.4"/>',
  'sysop-focus': '<path d="M2.6 5.6v-3h3M10.4 2.6h3v3M13.4 10.4v3h-3M5.6 13.4h-3v-3"/>',
  'sysop-now': '<circle cx="8" cy="8" r="5.8"/><path d="M8 4.6V8l2.4 1.5"/>',
  'sysop-reset-width': '<path d="M2 8h12M4.6 5.4 2 8l2.6 2.6M11.4 5.4 14 8l-2.6 2.6"/>',
  sidebar: '<rect x="1.8" y="2.8" width="12.4" height="10.4" rx="2"/><path d="M6 2.8v10.4"/>',
  theme: '<circle cx="8" cy="8" r="5.8"/><path d="M8 2.2v11.6M8 5h4.9M8 8h5.8M8 11h4.9"/>',
  settings: '<path d="M2 4.8h6.4M12 4.8h2M2 11.2h2M7.6 11.2H14"/><circle cx="10.2" cy="4.8" r="1.8"/><circle cx="5.8" cy="11.2" r="1.8"/>',
  previews: '<rect x="1.8" y="2.8" width="12.4" height="10.4" rx="2"/><path d="M1.8 6h12.4"/>',
  t3: '<path d="M2.6 3.4h10.8v7.4H8l-3.2 2.6v-2.6H2.6Z"/>',
  usage: '<path d="M3 13V8.4M8 13V3M13 13V6"/>',
  browser: '<circle cx="8" cy="8" r="5.8"/><path d="M2.2 8h11.6M8 2.2c3.4 3.6 3.4 8 0 11.6-3.4-3.6-3.4-8 0-11.6Z"/>',
  tour: '<circle cx="8" cy="8" r="5.8"/><path d="m10.4 5.6-1.5 3.3-3.3 1.5 1.5-3.3Z"/>',
};
const sign = (id) => `<svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${SIGNS[id] || ''}</svg>`;

const MAX_ROWS = 60;
// The result count is announced once the typing pauses, not on every key.
const ANNOUNCE_MS = 400;

// A command's search words (palette.kw_*): the interface language's and the English ones, so muscle memory in either finds it.
export function keywords(key) {
  const en = WORDS['en-US'][key] || '';
  // i18n-keys: kw_active kw_merge kw_new_agent kw_new_shell kw_park kw_parked kw_previews kw_rename kw_repo kw_repo_wt kw_settings kw_sidebar kw_sysop kw_sysop_focus kw_sysop_now kw_sysop_reset_width kw_t3 kw_theme kw_tour kw_usage kw_worktree_here kw_browser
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

// Settled: the program of a tab ends, and its session waits under the tabs until it is resumed or dismissed
export async function parkTab(address) {
  const term = state.terminals.find((x) => x.address === address);
  if (!term) return false;
  if (!(await tried(() => leaves(address, () => park(address)), 'palette.park_failed'))) return false;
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
// projects: the box's `repositories` ([{ path, name }]), or [] before it answered.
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

  for (const s of state.parked) {
    if (s.missing_cwd) continue;
    out.push({
      id: `parked:${s.id}`,
      kind: s.interrupted ? 'interrupted' : 'settled',
      title: t('palette.wake', { title: s.title || shortDisplayPath(s.cwd) }),
      sub: [agentLabel(s.agent || 'shell'), s.worktree && s.worktree.branch, shortDisplayPath(s.cwd)].filter(Boolean).join(' · '),
      keywords: keywords('kw_parked'),
      icon: pixelIconHtml(s.agent || 'shell'),
      run: () => resumeSession(s.id),
    });
  }

  const action = (id, title, extra) => out.push({ id: `act:${id}`, kind: 'action', title, sub: '', keywords: '', icon: sign(id), ...extra });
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
  if (active) {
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
  const t3 = knownPages().find((p) => p.addon === 't3' && p.status === 'up');
  if (t3) action('t3', t('palette.t3'), { sub: t('palette.t3_sub'), keywords: keywords('kw_t3'), run: () => openPage(addressHere(t3)) });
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
  const find = document.createElement('label');
  find.className = 'cmdk-find';
  const glass = document.createElement('span');
  glass.setAttribute('aria-hidden', 'true');
  glass.innerHTML = ICO_SEARCH_SVG;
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
  find.append(glass, input);
  head.appendChild(find);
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
  foot.className = 'win-foot cmdk-foot';
  const keys = document.createElement('span');
  keys.className = 'win-hint';
  keys.append(...winKeys(['↑↓', t('palette.key_move')], ['↵', t('palette.key_run')]));
  foot.appendChild(keys);
  root.appendChild(foot);

  // with nothing typed the rows are under the name of their kind; a search ranks them all, and each row says its kind
  const groupLabel = { tab: t('palette.group_tab'), interrupted: t('palette.group_interrupted'), settled: t('palette.group_settled'), action: t('palette.group_action'), repo: t('palette.group_repo') };
  const kindLabel = { tab: t('palette.kind_tab'), interrupted: t('palette.kind_interrupted'), settled: t('palette.kind_settled'), action: t('palette.kind_action'), repo: t('palette.kind_repo') };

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
        if (n) scrollWithin(list, row); else list.scrollTop = 0;   // the first one with the name of its kind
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
    const grouped = !input.value.trim();
    let host = list;
    let hostKind = '';
    shown.forEach(({ item, indices }, n) => {
      if (grouped && item.kind !== hostKind) {
        hostKind = item.kind;
        host = document.createElement('div');
        host.className = 'cmdk-group';
        host.setAttribute('role', 'group');
        host.setAttribute('aria-label', groupLabel[hostKind] || '');
        const name = document.createElement('div');
        name.className = 'cmdk-group-title';
        name.setAttribute('aria-hidden', 'true');
        name.textContent = groupLabel[hostKind] || '';
        host.appendChild(name);
        list.appendChild(host);
      }
      const row = document.createElement('div');
      row.className = `cmdk-row is-${item.kind}${item.current ? ' is-current' : ''}`;
      row.id = optionId(item);
      row.setAttribute('role', 'option');
      const ico = document.createElement('span');
      ico.className = 'cmdk-ico';
      ico.innerHTML = item.icon || '';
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
      if (item.hint) { const k = document.createElement('kbd'); k.className = 'key'; k.textContent = item.hint; side.appendChild(k); }
      if (!grouped) {
        const kind = document.createElement('span');
        kind.className = 'cmdk-kind';
        kind.textContent = kindLabel[item.kind] || '';
        side.appendChild(kind);
      }
      row.append(ico, text, side);
      row.addEventListener('mousemove', () => { if (sel !== n) select(n); });
      row.addEventListener('click', () => run(item));
      host.appendChild(row);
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
  readGroup('repositories')
    .then((d) => {
      projectsCache = d.repositories;
      if (token !== openToken || !isCommandPaletteOpen()) return;
      const keep = shown[sel] && shown[sel].item.id;
      commands = buildCommands(projectsCache);
      render();
      const at = shown.findIndex((s) => s.item.id === keep);
      if (at > 0) select(at);
    })
    .catch(() => {});
}
