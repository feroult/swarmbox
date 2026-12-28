// The New agent box: one question at a time. A, "Where": a palette of recent folders and repositories (a repository's parts
// as tags, its › to go inside, any other folder by browsing or typing ~/path). B, "Launch": the place as a summary, the agents
// (the default one selected), the workspace and context options, and one button that says what happens.
// The + of a repository group opens B at once; the top button (and Alt+A) opens A.
// New folder: a row of A (its own name typed, or a typed path that is not there) opens a form under the list, a parent and a name; B
// then shows the folder as new, with git init or not, and the folder is made only when the agent starts (POST /api/dirs).

import { state, dom, actions, isAgentId, agentLabel } from './state.js';
import {
  ICO_BRANCH_SVG,
  ICO_FOLDER_SVG,
  ICO_FOLDER_PLUS_SVG,
  ICO_SEARCH_SVG,
  shortDisplayPath,
  pixelIconHtml,
} from './icons.js';
import { openPopover, closePopover, scrollWithin } from './ui-chrome.js';
import { t as tr, errorText, relativeTime } from './i18n.js';
import { boxFetch } from './box-call.js';
import { chatAgents, pastChats, preferredView, rememberView } from './chat-agents.js';

const MAX_TAGS = 3;
const MAX_RECENT = 5;

// { ok, status, data } of a GET: status 0 and data null when the network failed, so a failure is never taken for an empty answer
const fetchJson = (url) => boxFetch(url, { cache: 'no-store' })
  .then(async (r) => ({ ok: r.ok, status: r.status, data: await r.json().catch(() => null) }))
  .catch(() => ({ ok: false, status: 0, data: null }));
const getJson = (url) => fetchJson(url).then((a) => (a.ok ? a.data : null));
// the Git facts of a folder, or { failed: true } when they could not be read (the dialog says so, it does not guess)
const checkCwd = (cwd) => fetchJson(cwd ? `/api/worktrees/check?cwd=${encodeURIComponent(cwd)}` : '/api/worktrees/check')
  .then((a) => (a.ok && a.data ? a.data : { failed: true }));
const dirsUrl = (dir) => `/api/dirs?path=${encodeURIComponent(dir)}`;
const homeOf = (h) => (h ? String(h).replace(/\/+$/, '') || '/' : '');
const MODES = ['ask', 'auto', 'off'];
// agents live in the repository's other checkouts (its main folder or another worktree), as /api/worktrees/check says
const repoBusy = (info) => Boolean(info && info.is_git && Array.isArray(info.repo_agents) && info.repo_agents.length);
// the open that is current: a slow load of an older one does nothing
let openGen = 0;
const el = (tag, cls, text) => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text != null) e.textContent = text;
  return e;
};
const button = (cls, text) => {
  const b = el('button', cls, text);
  b.type = 'button';
  return b;
};
// The key hints under the list: [[keys, what], ...] as <span><kbd>keys</kbd>what</span>
const keyHints = (pairs) => pairs.map(([k, what]) => {
  const s = el('span');
  s.append(el('kbd', '', k), what);
  return s;
});
const baseName = (p) => String(p || '').replace(/\/+$/, '').split('/').pop() || '/';
const parentOf = (p) => {
  const s = String(p || '').replace(/\/+$/, '');
  const i = s.lastIndexOf('/');
  return i <= 0 ? '/' : s.slice(0, i);
};

export async function openNewAgentPopover(includeShell = false, targetCwd = '', opts = {}) {
  const startWhere = Boolean(opts && opts.showProjectPicker);
  const cur = state.terminals.find((t) => t.address === state.activeId);
  let selectedCwd = (typeof targetCwd === 'string' && targetCwd.startsWith('/'))
    ? targetCwd
    : ((cur && cur.foreground && cur.foreground.cwd) || (cur && cur.cwd) || '');

  // ---- the frame: the head (title, step) and a body each stage fills ----------------------------------------------
  const root = el('div', 'nag');
  const head = el('div', 'spop-head nag-head');
  const title = el('span', 'nag-title', tr('newagent.title'));
  const step = el('span', 'nag-step');
  const headRight = el('span', 'spop-head-right');
  head.append(title, step, headRight);
  const body = el('div', 'nag-body');
  root.append(head, body);
  // this dialog is still the one on screen: a result that comes back after it closed, or after another popover took its place, is
  // dropped
  const alive = () => Boolean(state.popoverOpen && dom.popoverEl && dom.popoverEl.contains(root));

  // It opens at once, busy, while it loads; the + of a group waits a moment first, as it often starts the agent with no dialog.
  const my = ++openGen;
  let opened = false;
  const openBusy = () => {
    busyTimer = null;
    if (my !== openGen) return;
    opened = true;
    root.dataset.stage = 'loading';
    root.setAttribute('aria-busy', 'true');
    body.innerHTML = '';
    body.appendChild(el('div', 'nag-empty', tr('newagent.loading')));
    openPopover(root, null);
  };
  let busyTimer = null;
  if (startWhere) openBusy(); else busyTimer = setTimeout(openBusy, 150);

  let agents = Array.isArray(state.installedAgents) ? state.installedAgents : [];
  const [cfgData, firstInfo, projData, chats] = await Promise.all([
    agents.length === 0 ? getJson('/api/config') : Promise.resolve(null),
    checkCwd(selectedCwd),
    startWhere ? getJson('/api/projects') : Promise.resolve(null),
    chatAgents(),
  ]);
  clearTimeout(busyTimer);
  // closed (Esc) while it loaded, or opened again since
  if (my !== openGen || (opened && !alive())) return;
  if (cfgData && Array.isArray(cfgData.installed_agents)) {
    state.installedAgents = cfgData.installed_agents;
    agents = state.installedAgents;
  }
  if (firstInfo && firstInfo.prefs) state.worktreePrefs = firstInfo.prefs;

  let wtInfo = firstInfo;
  const prefsOf = (info) => (info && info.prefs) || state.worktreePrefs || { mode: 'ask', copy_env: true };

  // The + of a repository group with one agent, nothing to choose and nothing to warn about starts it at once (a folder whose
  // check failed opens the dialog, which says so).
  if (!startWhere && !(wtInfo && wtInfo.failed)) {
    const hasParts = Boolean(wtInfo && Array.isArray(wtInfo.parts) && wtInfo.parts.length);
    const collision = Boolean(wtInfo && wtInfo.collision);
    const mode = prefsOf(wtInfo).mode;
    if (agents.length === 0 && !includeShell) {
      if (opened) closePopover();
      if (typeof actions.spawnTab === 'function') actions.spawnTab('agent', { cwd: selectedCwd || undefined });
      return;
    }
    // agents in the repository's other checkouts: in auto it starts in a worktree of its own, in ask the dialog offers one
    const parallel = !collision && repoBusy(wtInfo);
    // an agent with a Chat has something to choose: how to talk to it
    if (agents.length === 1 && !chats.length && !includeShell && !hasParts && !((collision || parallel) && mode === 'ask')) {
      if (opened) closePopover();
      if (typeof actions.spawnTab === 'function') {
        actions.spawnTab('agent', {
          agent: agents[0].id,
          cwd: selectedCwd || undefined,
          worktree_choice: parallel && mode === 'auto' ? 'new' : undefined,
        });
      }
      return;
    }
  }

  // how the agent opens, for the ones that have a Chat (chat.js), and the past conversation to go on with ('': a new one)
  let view = preferredView();
  let resume = '';

  // ---- shared state ----------------------------------------------------------------------------------------------
  let projects = (projData && Array.isArray(projData.projects)) ? projData.projects : [];
  let recent = (projData && Array.isArray(projData.recent)) ? projData.recent : [];
  // the box's home folder, as the server says it (the projects, a folder listing, the snapshot); '' until one has
  let homeDir = homeOf((projData && projData.home) || state.serverHomeDir);
  let projectsLoaded = Boolean(projData);
  let projectsFailed = startWhere && !projData;

  let agentIdx = Math.max(0, agents.findIndex((a) => a.default));
  // the agents' grid: at most 4 a row, the rows as even as they can be (6 is 3 + 3, 7 is 4 + 3), never a lone tile under a full row
  const gridCols = Math.ceil(agents.length / Math.max(1, Math.ceil(agents.length / 4)));
  let wtChoice = 'same';
  let ctxChoice = true;
  let stage = startWhere ? 'where' : 'launch';
  let checkGen = 0;

  const resetChoicesFor = (info) => {
    // an agent already in this folder, or in another checkout of its repository: the new one goes to a worktree, unless worktrees are off
    const parallel = Boolean(info && info.collision) || repoBusy(info);
    wtChoice = parallel && prefsOf(info).mode !== 'off' ? 'new' : 'same';
    ctxChoice = true;
  };
  resetChoicesFor(wtInfo);

  // Where state: the palette, or browsing a folder (browseDir), with the filter text and the selected row.
  let browseDir = '';
  let browseData = null;
  let browseGen = 0;
  let query = '';
  let selRow = 0;
  let rowsNow = [];
  let inputEl = null;
  let listEl = null;
  let crumbsEl = null;
  let noteEl = null;
  let whereNote = ''; // a typed path that is not there: said under the list, on step A
  // New folder: the form on A ({ parent, name }), what it says (a folder already there, which Open it opens), and on B the folder that
  // does not exist yet, with git init or not, and the failure of making it
  let creating = null;
  let createNote = '';
  let createExists = '';
  let createEl = null;
  let createInput = null;
  let updateCreate = () => {};
  let newDir = '';
  let gitInit = true;
  let launchError = '';
  // a typed path: true when it is not there (its row offers to create it), false when it is
  const typedMissing = new Map();
  let typedTimer = null;

  if (opts && typeof opts.browseFrom === 'string' && opts.browseFrom.startsWith('/')) browseDir = opts.browseFrom;

  const partPaths = () => {
    const s = new Set();
    for (const d of [...projects, ...recent]) for (const p of (d.parts || [])) s.add(p.path);
    if (wtInfo && Array.isArray(wtInfo.parts)) for (const p of wtInfo.parts) s.add(p.path);
    if (browseData && browseData.self && Array.isArray(browseData.self.parts)) for (const p of browseData.self.parts) s.add(p.path);
    return s;
  };

  async function ensureProjects() {
    if (projectsLoaded) return;
    const d = await getJson('/api/projects');
    projectsLoaded = true;
    projectsFailed = !d;
    if (!d) return;
    projects = Array.isArray(d.projects) ? d.projects : [];
    recent = Array.isArray(d.recent) ? d.recent : [];
    if (d.home) homeDir = homeOf(d.home);
  }

  function show() {
    root.dataset.stage = stage;
    root.removeAttribute('aria-busy');
    step.textContent = stage === 'where' ? tr('newagent.where_step') : '';
    body.innerHTML = '';
    if (stage === 'where') renderWhere(); else renderLaunch();
    if (alive()) state.popoverKeyHandler = onKey;
    else openPopover(root, onKey);
    requestAnimationFrame(() => {
      if (stage === 'where' && creating && createInput) focusCreate();
      else if (stage === 'where' && inputEl) inputEl.focus();
      else {
        const cta = root.querySelector('.nag-cta');
        if (cta) cta.focus();
      }
    });
  }

  // ---- A: Where ---------------------------------------------------------------------------------------------------
  function renderWhere() {
    const search = el('label', 'nag-search');
    const ico = el('span', 'nag-search-ico');
    ico.innerHTML = ICO_SEARCH_SVG;
    inputEl = document.createElement('input');
    inputEl.type = 'text';
    inputEl.className = 'nag-input';
    inputEl.value = query;
    inputEl.autocomplete = 'off';
    inputEl.spellcheck = false;
    inputEl.placeholder = browseDir ? tr('newagent.filter_dir', { path: shortDisplayPath(browseDir) || '/' }) : tr('newagent.search_placeholder');
    inputEl.setAttribute('aria-label', tr('newagent.search_aria'));
    // a combobox over the list below: ↑/↓ move the highlighted row (aria-activedescendant), the focus stays in the field
    inputEl.setAttribute('role', 'combobox');
    inputEl.setAttribute('aria-controls', 'nag-list');
    inputEl.setAttribute('aria-autocomplete', 'list');
    inputEl.addEventListener('input', () => {
      query = inputEl.value;
      selRow = 0;
      whereNote = '';
      if (creating) closeCreate();
      renderRows();
    });
    search.append(ico, inputEl);
    // the path bar of a folder being browsed: buttons, so outside the listbox, which holds only options
    crumbsEl = el('div');

    listEl = el('div', 'nag-list');
    listEl.id = 'nag-list';
    listEl.setAttribute('role', 'listbox');
    listEl.setAttribute('aria-label', tr('newagent.list_aria'));
    const foot = el('div', 'nag-keys desktop-only');
    foot.append(...keyHints(browseDir
      ? [['↑↓', tr('newagent.key_move')], ['↵', tr('newagent.key_start_here')], ['→', tr('newagent.key_go_inside')], ['←', tr('newagent.key_back')]]
      : [['↑↓', tr('newagent.key_move')], ['↵', tr('newagent.key_choose')], ['→', tr('newagent.key_its_folders')], ['Ctrl ↵', tr('newagent.key_start_now')]]));
    // what the list cannot show as options: loading, empty, a folder that cannot be read (with Retry), a path not found
    noteEl = el('div');
    noteEl.setAttribute('role', 'status');
    // the New folder form: under the list, not in it (the listbox holds only options)
    createEl = el('div');
    body.append(search, crumbsEl, listEl, createEl, noteEl, foot);
    renderRows();
    renderCreate();
    if (browseDir && (!browseData || browseData.path !== browseDir)) loadBrowse(browseDir);
  }

  const expandUserPath = (raw) => {
    const s = String(raw || '').trim();
    if (s === '~') return homeDir;
    if (s.startsWith('~/')) return homeDir && `${homeDir}/${s.slice(2)}`.replace(/\/+/g, '/').replace(/\/+$/, '');
    if (s.startsWith('/')) return s.replace(/\/+$/, '') || '/';
    return '';
  };

  // The highlighted row: its look, aria-selected, and the combobox's aria-activedescendant
  function markSel() {
    if (!listEl) return;
    let selId = '';
    Array.from(listEl.querySelectorAll('.nag-row')).forEach((c, i) => {
      c.classList.toggle('is-sel', i === selRow);
      c.setAttribute('aria-selected', i === selRow ? 'true' : 'false');
      if (i === selRow) selId = c.id;
    });
    if (!inputEl) return;
    inputEl.setAttribute('aria-expanded', rowsNow.length ? 'true' : 'false');
    if (selId) inputEl.setAttribute('aria-activedescendant', selId);
    else inputEl.removeAttribute('aria-activedescendant');
  }

  // One row of the list: { kind: repo|folder|here|path|other, name, nameDim, sub, stack, tags, path, choose(), enter() }. An option
  // of the listbox, not a button: the keys act through the search field, and a click acts on the row, by where it lands (a part's tag
  // starts in that part, › opens its folders, anywhere else chooses the row), so no control sits inside another.
  function rowEl(r, idx) {
    const row = el('div', `nag-row${idx === selRow ? ' is-sel' : ''}${r.kind === 'here' ? ' is-here' : ''}`);
    row.id = `nag-opt-${idx}`;
    row.setAttribute('role', 'option');
    row.setAttribute('aria-selected', idx === selRow ? 'true' : 'false');
    if (r.path) row.dataset.path = r.path;
    const isNew = r.kind === 'new' || r.kind === 'create';
    if (isNew) row.classList.add('is-new');
    const ico = el('span', `nag-row-ico${r.kind === 'repo' ? ' is-repo' : ''}${r.stack ? ' is-stack' : ''}${isNew ? ' is-new' : ''}`);
    ico.innerHTML = r.kind === 'repo' ? ICO_BRANCH_SVG : (isNew ? ICO_FOLDER_PLUS_SVG : ICO_FOLDER_SVG);
    const nm = el('span', 'nag-row-name');
    nm.textContent = r.name;
    if (r.nameDim) nm.appendChild(el('i', '', r.nameDim));
    if (r.nameStrong) nm.appendChild(el('b', '', r.nameStrong));
    row.append(ico, nm);
    if (r.sub) row.appendChild(el('span', 'nag-row-sub', r.sub));
    row.appendChild(el('span', 'nag-row-gap'));
    if (r.stack) row.appendChild(el('span', 'nag-tag is-stack', tr('newagent.stack_tag')));
    const tags = r.tags || [];
    for (const t of tags.slice(0, MAX_TAGS)) {
      const tag = el('span', 'nag-tag is-part', t.name);
      tag.dataset.path = t.path;
      tag.title = `${tr('newagent.start_in_named', { name: t.name })}${t.summary ? ` · ${t.summary}` : ''}`;
      // a shortcut for the pointer: from the keys each part is a row of its own (→ opens the folders, a search finds it)
      tag.setAttribute('aria-hidden', 'true');
      row.appendChild(tag);
    }
    if (tags.length > MAX_TAGS) {
      const more = el('span', 'nag-tag is-more', `+${tags.length - MAX_TAGS}`);
      more.setAttribute('aria-hidden', 'true');
      row.appendChild(more);
    }
    if (r.enter) {
      const go = el('span', 'nag-go', '›');
      go.title = tr('newagent.its_folders_title');
      go.setAttribute('aria-hidden', 'true');
      row.appendChild(go);
    }
    row.addEventListener('click', (e) => {
      const part = e.target.closest && e.target.closest('.nag-tag.is-part');
      if (part && part.dataset.path) { choose(part.dataset.path); return; }
      if (r.enter && e.target.closest && e.target.closest('.nag-go')) { r.enter(); return; }
      r.choose();
    });
    row.addEventListener('mousemove', () => {
      if (selRow === idx) return;
      selRow = idx;
      markSel();
    });
    return row;
  }

  const repoRow = (d, sub) => ({
    kind: d.is_git === false ? 'folder' : 'repo',
    name: d.name || baseName(d.path),
    sub,
    path: d.path,
    tags: (d.parts || []).map((p) => ({ name: p.name, path: p.path, summary: p.summary })),
    choose: () => choose(d.path),
    enter: () => enterDir(d.path),
  });

  // The parent New folder proposes from the palette: the folder that holds the most repositories (~/projects), else the home folder
  function newFolderParent() {
    const n = new Map();
    for (const p of projects) { const d = parentOf(p.path); n.set(d, (n.get(d) || 0) + 1); }
    let best = '';
    let max = 1;
    for (const [d, c] of n) if (c > max) { best = d; max = c; }
    return best || homeDir || '/';
  }
  // a name typed in the search that could be a new folder's: no path, not . or ..
  const plainName = (q) => (q && !q.includes('/') && !q.startsWith('~') && q !== '.' && q !== '..' ? q : '');
  const newRow = (parent, name = '') => ({
    kind: 'new',
    name: name ? `${tr('newagent.new_folder_named')} ` : tr('newagent.new_folder'),
    nameStrong: name,
    sub: tr('newagent.in_folder', { path: shortDisplayPath(parent) || parent }),
    choose: () => startCreate(parent, name),
  });
  const createRow = (target) => ({
    kind: 'create',
    name: `${tr('newagent.create')} `,
    nameStrong: shortDisplayPath(target) || target,
    choose: () => startCreate(parentOf(target), baseName(target)),
  });

  // Is the typed path there? Asked once the typing pauses; the answer turns its Open row into Create when it is not.
  function checkTyped(p) {
    if (typedMissing.has(p)) return;
    clearTimeout(typedTimer);
    typedTimer = setTimeout(async () => {
      const a = await fetchJson(dirsUrl(p));
      if (!alive()) return;
      if (a.status === 404) typedMissing.set(p, true);
      else if (a.ok) typedMissing.set(p, false);
      else return;
      if (stage === 'where' && !browseDir && expandUserPath(query) === p) renderRows();
    }, 200);
  }

  function paletteRows() {
    const groups = [];
    const q = query.trim();
    if (q) {
      const qLow = q.toLowerCase();
      const rows = [];
      const seen = new Set();
      const typed = expandUserPath(q);
      for (const d of [...recent, ...projects]) {
        if (seen.has(d.path)) continue;
        seen.add(d.path);
        const nm = d.name || baseName(d.path);
        const hit = nm.toLowerCase().includes(qLow) || shortDisplayPath(d.path).toLowerCase().includes(qLow);
        if (hit) rows.push(repoRow(d, shortDisplayPath(parentOf(d.path))));
        // a part is found by its own name too: "mobile" finds swarmbox › mobile
        for (const p of (d.parts || [])) {
          if (seen.has(p.path) || !(hit || p.name.toLowerCase().includes(qLow))) continue;
          seen.add(p.path);
          rows.push({ kind: 'folder', stack: true, name: nm, nameDim: ` › ${p.name}`, sub: p.summary, path: p.path, choose: () => choose(p.path), enter: () => enterDir(p.path) });
        }
      }
      if (typed && !seen.has(typed)) {
        if (typedMissing.get(typed) === true) rows.push(createRow(typed));
        else {
          rows.push({ kind: 'path', name: tr('newagent.open'), nameDim: ` ${shortDisplayPath(typed) || typed}`, path: typed, choose: () => choose(typed, false, true), enter: () => enterDir(typed) });
          checkTyped(typed);
        }
      } else if (!typed && plainName(q)) {
        rows.push(newRow(newFolderParent(), q));
      }
      groups.push({ rows });
      return groups;
    }
    const rec = recent.slice(0, MAX_RECENT);
    const recSet = new Set(rec.map((d) => d.path));
    if (rec.length) groups.push({ label: tr('newagent.recent'), rows: rec.map((d) => repoRow(d, shortDisplayPath(parentOf(d.path)))) });
    const repos = projects.filter((p) => !recSet.has(p.path));
    if (repos.length) groups.push({ label: tr('newagent.repositories', { n: projects.length }), rows: repos.map((d) => repoRow({ ...d, is_git: true }, shortDisplayPath(parentOf(d.path)))) });
    if (projectsFailed) groups.push({ empty: tr('newagent.projects_failed'), retry: retryProjects });
    const from = homeDir || '/';
    groups.push({
      rows: [
        { kind: 'other', name: tr('newagent.other_folder'), sub: tr('newagent.browse_from_home'), path: from, choose: () => enterDir(from), enter: () => enterDir(from) },
        newRow(newFolderParent()),
      ],
    });
    return groups;
  }

  function browseRows() {
    const data = browseData && browseData.path === browseDir ? browseData : null;
    const self = data && data.self;
    const stackSet = partPaths();
    // inside a repository a plain folder is a place to start (site/); elsewhere it is a folder to go into (~/clients)
    const inRepo = Boolean((self && self.is_git) || projects.some((p) => browseDir === p.path || browseDir.startsWith(`${p.path}/`)));
    const q = query.trim().toLowerCase();
    const rows = [{
      kind: 'here',
      name: baseName(browseDir),
      nameDim: ` · ${self && self.is_git ? tr('newagent.whole_checkout_dim') : tr('newagent.this_folder')}`,
      stack: stackSet.has(browseDir),
      path: browseDir,
      choose: () => choose(browseDir),
    }];
    for (const d of (data ? data.entries : [])) {
      if (q && !d.name.toLowerCase().includes(q)) continue;
      const stack = stackSet.has(d.path);
      if (d.is_git) {
        rows.push(repoRow(d, ''));
      } else {
        rows.push({
          kind: 'folder', name: d.name, stack, path: d.path,
          choose: () => (inRepo || stack ? choose(d.path) : enterDir(d.path)),
          enter: () => enterDir(d.path),
        });
      }
    }
    // a New folder here, last; a name typed in the filter that no subfolder has is its name
    if (data && !data.failed) {
      const typedName = plainName(query.trim());
      rows.push(newRow(browseDir, typedName && !data.entries.some((d) => d.name === typedName) ? typedName : ''));
    }
    const groups = [{ rows }];
    if (!data) groups.push({ empty: tr('newagent.loading') });
    else if (data.failed) groups.push({ empty: tr('newagent.cant_read'), retry: () => { browseData = null; renderRows(); loadBrowse(browseDir); } });
    else if (data.entries.length === 0) groups.push({ empty: tr('newagent.no_subfolders') });
    return groups;
  }

  function retryProjects() {
    projectsLoaded = false;
    projectsFailed = false;
    renderRows();
    ensureProjects().then(() => { if (alive() && stage === 'where' && !browseDir) renderRows(); });
  }

  function renderCrumbs() {
    const bar = el('div', 'nag-crumbs');
    bar.style.padding = '8px 12px 0';
    const back = button('nag-crumb is-back', '‹');
    back.title = tr('newagent.back_title');
    back.addEventListener('click', () => goUp());
    bar.appendChild(back);
    const segs = [];
    if (homeDir && (browseDir === homeDir || browseDir.startsWith(`${homeDir}/`))) {
      segs.push({ label: '~', path: homeDir });
      let acc = homeDir;
      for (const s of browseDir.slice(homeDir.length).split('/').filter(Boolean)) { acc = `${acc}/${s}`; segs.push({ label: s, path: acc }); }
    } else {
      segs.push({ label: '/', path: '/' });
      let acc = '';
      for (const s of browseDir.split('/').filter(Boolean)) { acc = `${acc}/${s}`; segs.push({ label: s, path: acc }); }
    }
    segs.forEach((s, i) => {
      if (i > 0) bar.appendChild(el('span', 'nag-crumb-sep', '/'));
      const b = button(`nag-crumb${i === segs.length - 1 ? ' is-cur' : ''}`, s.label);
      b.addEventListener('click', () => enterDir(s.path));
      bar.appendChild(b);
    });
    return bar;
  }

  function renderRows() {
    if (!listEl) return;
    const groups = browseDir ? browseRows() : paletteRows();
    if (creating) for (const g of groups) if (g.rows) g.rows = g.rows.filter((r) => r.kind !== 'new' && r.kind !== 'create');
    rowsNow = groups.flatMap((g) => g.rows || []);
    if (selRow >= rowsNow.length) selRow = Math.max(0, rowsNow.length - 1);
    listEl.innerHTML = '';
    if (crumbsEl) {
      crumbsEl.innerHTML = '';
      if (browseDir) crumbsEl.appendChild(renderCrumbs());
    }
    // the listbox holds options, and groups of options labelled by their heading
    const notes = [];
    let i = 0;
    groups.forEach((g, gi) => {
      let host = listEl;
      if (g.label) {
        host = el('div');
        host.setAttribute('role', 'group');
        host.style.display = 'flex';
        host.style.flexDirection = 'column';
        host.style.gap = '1px';
        const lbl = el('div', 'nag-group', g.label);
        lbl.id = `nag-grp-${gi}`;
        host.setAttribute('aria-labelledby', lbl.id);
        host.appendChild(lbl);
        listEl.appendChild(host);
      }
      for (const r of (g.rows || [])) { host.appendChild(rowEl(r, i)); i += 1; }
      if (g.empty) notes.push(g);
    });
    if (rowsNow.length === 0 && !creating) notes.push({ empty: tr('newagent.no_match') });
    if (whereNote) notes.push({ empty: whereNote });
    if (noteEl) {
      noteEl.innerHTML = '';
      for (const n of notes) {
        const line = el('div', 'nag-empty', n.empty);
        if (n.retry) {
          const again = button('nag-link', tr('newagent.retry'));
          again.addEventListener('click', () => n.retry());
          line.append(' ', again);
        }
        noteEl.appendChild(line);
      }
    }
    markSel();
    const sel = listEl.querySelectorAll('.nag-row')[selRow];
    if (sel) scrollWithin(listEl, sel);
  }

  async function loadBrowse(dir) {
    const gen = ++browseGen;
    const a = await fetchJson(dirsUrl(dir));
    if (gen !== browseGen || !alive() || stage !== 'where' || browseDir !== dir) return;
    const data = a.ok ? a.data : null;
    if (data && Array.isArray(data.entries)) {
      browseData = data;
      browseDir = data.path;
      if (data.home) homeDir = homeOf(data.home);
    } else {
      // not "No subfolders": the folder could not be read (gone, no permission, the server down), and Retry tries again
      browseData = { path: dir, entries: [], self: null, failed: true };
    }
    renderRows();
  }

  function rerenderWhere() {
    body.innerHTML = '';
    renderWhere();
    requestAnimationFrame(() => inputEl && inputEl.focus());
  }

  function enterDir(dir) {
    closeCreate();
    browseDir = dir;
    browseData = null;
    query = '';
    selRow = 0;
    rerenderWhere();
  }

  function goUp() {
    if (!browseDir) return;
    closeCreate();
    // up from the home folder (or from /) goes back to the palette
    if ((homeDir && browseDir === homeDir) || browseDir === '/') {
      browseDir = '';
      browseData = null;
      query = '';
      selRow = 0;
      ensureProjects().then(() => { if (alive() && stage === 'where') rerenderWhere(); });
      return;
    }
    enterDir(parentOf(browseDir));
  }

  // ---- A: the New folder form -------------------------------------------------------------------------------------
  const joinPath = (parent, name) => `${parent.replace(/\/+$/, '')}/${name}`.replace(/\/+/g, '/').replace(/\/+$/, '');

  // the name as typed: { ok, msg, bad } (an empty name is not ok and says nothing)
  function checkName(c) {
    const n = c.name.trim();
    if (!n) return { ok: false, msg: '' };
    if (n.startsWith('/') || n.startsWith('~')) return { ok: false, msg: tr('newagent.new_only_name'), bad: true };
    if (n.split('/').some((seg) => seg === '.' || seg === '..')) return { ok: false, msg: tr('newagent.new_invalid'), bad: true };
    return { ok: true, msg: tr('newagent.new_will_create', { path: shortDisplayPath(joinPath(c.parent, n)) }) };
  }

  function startCreate(parent, name = '') {
    creating = { parent, name };
    createNote = '';
    createExists = '';
    whereNote = '';
    renderRows();
    renderCreate();
    focusCreate();
  }

  function closeCreate() {
    creating = null;
    createNote = '';
    createExists = '';
    createInput = null;
    if (createEl) createEl.innerHTML = '';
  }

  function cancelCreate() {
    closeCreate();
    renderRows();
    requestAnimationFrame(() => inputEl && inputEl.focus());
  }

  function focusCreate() {
    requestAnimationFrame(() => {
      if (!createInput) return;
      createInput.focus();
      const end = createInput.value.length;
      if (typeof createInput.setSelectionRange === 'function') createInput.setSelectionRange(end, end);
    });
  }

  function renderCreate() {
    if (!createEl) return;
    createEl.innerHTML = '';
    createInput = null;
    if (!creating) return;
    const c = creating;
    const box = el('div', 'nag-new');
    const line = el('div', 'nag-new-line');
    const ico = el('span', 'nag-row-ico is-new');
    ico.innerHTML = ICO_FOLDER_PLUS_SVG;
    const field = el('div', 'nag-new-field');
    const shortParent = shortDisplayPath(c.parent) || c.parent;
    // the folder it goes in: a click browses there, with the name kept
    const parentBtn = button('nag-new-parent', shortParent === '/' ? '/' : `${shortParent}/`);
    parentBtn.title = tr('newagent.new_parent_title');
    parentBtn.addEventListener('click', () => {
      const keep = { ...c };
      enterDir(keep.parent);
      startCreate(keep.parent, keep.name);
    });
    createInput = document.createElement('input');
    createInput.type = 'text';
    createInput.className = 'nag-new-input';
    createInput.value = c.name;
    createInput.autocomplete = 'off';
    createInput.spellcheck = false;
    createInput.placeholder = tr('newagent.new_placeholder');
    createInput.setAttribute('aria-label', tr('newagent.new_name_aria', { path: shortParent }));
    field.append(parentBtn, createInput);
    const ok = button('nag-new-ok');
    ok.append(tr('newagent.create'), el('kbd', 'desktop-only', '↵'));
    const x = button('nag-new-x', '×');
    x.title = tr('newagent.new_cancel');
    x.setAttribute('aria-label', tr('newagent.new_cancel'));
    line.append(ico, field, ok, x);
    const sub = el('div', 'nag-new-sub');
    const msg = el('span');
    msg.setAttribute('role', 'status');
    const chk = el('label', 'nag-check');
    const box2 = document.createElement('input');
    box2.type = 'checkbox';
    box2.checked = gitInit;
    box2.addEventListener('change', () => { gitInit = Boolean(box2.checked); });
    chk.append(box2, ' git init');
    sub.append(msg, chk);
    box.append(line, sub);
    createEl.appendChild(box);

    updateCreate = () => {
      const v = checkName(c);
      ok.disabled = !v.ok;
      field.classList.toggle('is-bad', Boolean(v.bad));
      msg.innerHTML = '';
      msg.className = createNote ? 'is-warn' : (v.bad ? 'is-bad' : '');
      msg.textContent = createNote || v.msg || tr('newagent.new_hint');
      if (createExists) {
        const open = button('nag-link', tr('newagent.open_it'));
        const dir = createExists;
        open.addEventListener('click', () => { closeCreate(); choose(dir); });
        msg.append(' · ', open);
      }
    };
    createInput.addEventListener('input', () => {
      c.name = createInput.value;
      createNote = '';
      createExists = '';
      updateCreate();
    });
    // its own keys: Enter goes on, Esc closes the form and not the dialog
    createInput.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        e.stopPropagation();
        if (createExists) { const dir = createExists; closeCreate(); choose(dir); } else confirmCreate();
      } else if (e.key === 'Escape') {
        e.preventDefault();
        e.stopPropagation();
        cancelCreate();
      }
    });
    ok.addEventListener('click', () => confirmCreate());
    x.addEventListener('click', () => cancelCreate());
    updateCreate();
  }

  // The name is good: a folder already there says so (with Open it); else B, for a folder made only when the agent starts
  async function confirmCreate() {
    const c = creating;
    if (!c || !checkName(c).ok) return;
    const full = joinPath(c.parent, c.name.trim());
    const a = await fetchJson(dirsUrl(full));
    if (!alive() || creating !== c) return;
    if (a.ok) {
      createExists = full;
      createNote = tr('newagent.new_exists', { path: shortDisplayPath(full) || full });
      updateCreate();
      return;
    }
    closeCreate();
    newDir = full;
    selectedCwd = full;
    wtInfo = { is_git: false };
    launchError = '';
    resetChoicesFor(wtInfo);
    stage = 'launch';
    show();
  }

  // The row (or, on B, the button) shows it is checking until the answer: a later choice, or the dialog closed, drops it.
  function markChecking(dir) {
    root.setAttribute('aria-busy', 'true');
    if (stage === 'launch') {
      const cta = root.querySelector('.nag-cta');
      if (cta) {
        cta.disabled = true;
        if (cta.firstChild) cta.firstChild.textContent = tr('newagent.checking');
      }
      return;
    }
    const rowEls = listEl ? Array.from(listEl.querySelectorAll('.nag-row')) : [];
    const row = rowEls.find((n) => n.dataset.path === dir)
      || rowEls.find((n) => Array.from(n.querySelectorAll('.nag-tag')).some((tg) => tg.dataset.path === dir))
      || rowEls[selRow];
    if (!row) return;
    row.setAttribute('aria-busy', 'true');
    const sub = row.querySelector('.nag-row-sub');
    if (sub) sub.textContent = tr('newagent.checking');
    else row.appendChild(el('span', 'nag-row-sub', tr('newagent.checking')));
  }

  // typed: a path from the search field, which may not exist; it is looked up and, if it is not there, step A says so
  async function choose(dir, launchNow = false, typed = false) {
    const gen = ++checkGen;
    whereNote = '';
    markChecking(dir);
    const [info, found] = await Promise.all([checkCwd(dir), typed ? fetchJson(dirsUrl(dir)) : null]);
    if (gen !== checkGen || !alive()) return;
    if (found && found.status === 404) {
      root.removeAttribute('aria-busy');
      typedMissing.set(dir, true);
      whereNote = tr('newagent.not_found', { path: shortDisplayPath(dir) || dir });
      renderRows();
      return;
    }
    newDir = '';
    launchError = '';
    selectedCwd = dir;
    wtInfo = info;
    resetChoicesFor(info);
    if (launchNow && agents.length) { launch(); return; }
    stage = 'launch';
    show();
  }

  async function backToWhere(fromDir = '') {
    await ensureProjects();
    if (!alive()) return;
    stage = 'where';
    whereNote = '';
    query = '';
    selRow = 0;
    browseDir = fromDir;
    browseData = null;
    show();
  }

  // ---- B: Launch --------------------------------------------------------------------------------------------------
  let updateLaunch = () => {};
  let ctxUpdate = null;

  function placeLabel() {
    const info = wtInfo;
    if (info && info.is_git && info.worktree_path) {
      const repo = info.repo_name || baseName(info.worktree_path);
      const rel = selectedCwd.startsWith(`${info.worktree_path}/`) ? selectedCwd.slice(info.worktree_path.length + 1) : '';
      return { name: repo, part: rel };
    }
    return { name: shortDisplayPath(selectedCwd) || '~', part: '' };
  }

  function renderLaunch() {
    const info = wtInfo;
    const isGit = Boolean(info && info.is_git);
    const col = (info && info.collision) || null;
    const prefs = prefsOf(info);
    const branch = (info && info.branch) || (col && col.branch) || 'HEAD';
    const parts = (info && Array.isArray(info.parts)) ? info.parts : [];
    const top = (info && info.worktree_path) || selectedCwd;
    const isNew = Boolean(newDir) && newDir === selectedCwd;

    // where: the summary, with Change back to A (a new folder: its name, new, and Edit back to its form)
    const where = el('div', `nag-where${isNew ? ' is-new' : ''}`);
    const wIco = el('span', `nag-where-ico${isGit ? ' is-repo' : ''}${isNew ? ' is-new' : ''}`);
    wIco.innerHTML = isNew ? ICO_FOLDER_PLUS_SVG : (isGit ? ICO_BRANCH_SVG : ICO_FOLDER_SVG);
    const wText = el('div', 'nag-where-text');
    const { name, part } = isNew ? { name: baseName(newDir), part: '' } : placeLabel();
    const wName = el('span', 'nag-where-name', name);
    if (isNew) wName.appendChild(el('span', 'nag-badge', tr('newagent.new_badge')));
    if (part) {
      wName.appendChild(el('i', '', ' › '));
      wName.appendChild(document.createTextNode(part));
    }
    wName.title = shortDisplayPath(selectedCwd);
    const partInfo = parts.find((p) => p.path === selectedCwd);
    const wSub = el('span', 'nag-where-sub');
    wSub.textContent = isNew
      ? tr('newagent.created_on_start', { path: shortDisplayPath(parentOf(newDir)) || parentOf(newDir) })
      : (isGit ? [branch, partInfo && partInfo.summary].filter(Boolean).join(' · ') : (shortDisplayPath(selectedCwd) || '~'));
    wText.append(wName, wSub);
    const change = button('nag-change', tr(isNew ? 'newagent.edit' : 'newagent.change'));
    change.title = tr(isNew ? 'newagent.edit_title' : 'newagent.change_title');
    change.addEventListener('click', () => {
      if (!isNew) { backToWhere(); return; }
      const dir = newDir;
      backToWhere(parentOf(dir)).then(() => { if (alive() && stage === 'where') startCreate(parentOf(dir), baseName(dir)); });
    });
    where.append(wIco, wText, change);
    body.appendChild(where);

    // a checkout with parts: where in it to start (the root, a part with a stack, or any other folder)
    if (parts.length) {
      const bar = el('div', 'nag-startin');
      bar.appendChild(el('span', 'nag-startin-label', tr('newagent.start_in')));
      const options = [{ label: (info && info.repo_name) || baseName(top), path: top, title: tr('newagent.whole_checkout') }]
        .concat(parts.map((p) => ({ label: p.name, path: p.path, title: p.summary })));
      // a folder picked through Other… (site/, no stack of its own) shows as the chosen one too
      if (!options.some((o) => o.path === selectedCwd) && selectedCwd.startsWith(`${top}/`)) {
        options.push({ label: selectedCwd.slice(top.length + 1), path: selectedCwd });
      }
      for (const o of options) {
        const chip = button(`nag-chip${o.path === selectedCwd ? ' is-on' : ''}`, o.label);
        chip.title = o.title || shortDisplayPath(o.path);
        chip.addEventListener('click', () => { if (o.path !== selectedCwd) choose(o.path); });
        bar.appendChild(chip);
      }
      const other = button('nag-chip is-other', tr('newagent.other'));
      other.title = tr('newagent.other_title');
      other.addEventListener('click', () => backToWhere(top));
      bar.appendChild(other);
      body.appendChild(bar);
    }

    // the new folder could not be made: said here, and the dialog stays
    if (isNew && launchError) {
      const warn = el('div', 'nag-warn');
      warn.setAttribute('role', 'status');
      warn.appendChild(el('span', 'nag-warn-dot'));
      warn.appendChild(el('span', '', launchError));
      body.appendChild(warn);
    }

    // the Git check failed: no worktree option is offered, and the dialog says why instead of looking like a plain folder
    if (info && info.failed) {
      const warn = el('div', 'nag-warn');
      warn.setAttribute('role', 'status');
      warn.appendChild(el('span', 'nag-warn-dot'));
      const t = el('span', '', tr('newagent.check_failed'));
      const again = button('nag-link', tr('newagent.retry'));
      again.addEventListener('click', () => choose(selectedCwd));
      t.append(' ', again);
      warn.appendChild(t);
      body.appendChild(warn);
    }

    if (col) {
      const n = (col.active_tabs && col.active_tabs.length) || 0;
      const warn = el('div', 'nag-warn');
      warn.appendChild(el('span', 'nag-warn-dot'));
      const t = el('span');
      t.append(tr('newagent.collision_before', { n }));
      t.appendChild(el('b', '', branch));
      t.append(tr('newagent.collision_after'));
      warn.appendChild(t);
      body.appendChild(warn);
    }

    // agents: their pixel icons, the default one selected; a click selects, a double click (or Enter) starts it
    const tiles = [];
    if (agents.length) {
      const lbl = el('div', 'nag-label');
      lbl.appendChild(el('span', '', tr('newagent.agent')));
      if (agents.length > 1) lbl.appendChild(el('span', 'nag-label-keys desktop-only', `1–${Math.min(agents.length, 9)} · ←→${agents.length > gridCols ? '↑↓' : ''}`));
      body.appendChild(lbl);
      const grid = el('div', 'nag-agents');
      grid.setAttribute('role', 'radiogroup');
      grid.setAttribute('aria-label', tr('newagent.agent'));
      grid.style.setProperty('--cols', String(gridCols));
      agents.forEach((ag, i) => {
        const tile = button('nag-agent');
        tile.setAttribute('role', 'radio');
        tile.dataset.agent = ag.id;
        const ico = el('span', 'nag-agent-ico');
        ico.innerHTML = pixelIconHtml(isAgentId(ag.id) ? ag.id : 'agent');
        const nm = el('span', 'nag-agent-name', ag.name || agentLabel(ag.id));
        tile.append(ico, nm);
        if (i < 9 && agents.length > 1) tile.appendChild(el('span', 'nag-agent-num desktop-only', String(i + 1)));
        if (ag.install === 'queued' || ag.install === 'installing' || ag.install === 'failed') {
          // one of WITH that box start has not installed yet: it can still be started (it waits for its install, or tries it again)
          // i18n-keys: queued installing failed queued_title installing_title failed_title
          tile.classList.add(`is-${ag.install}`);
          tile.appendChild(el('span', 'nag-agent-inst', tr(`newagent.install_${ag.install}`)));
          tile.title = tr(`newagent.install_${ag.install}_title`, { name: ag.name || agentLabel(ag.id) });
        } else if (ag.default) {
          tile.appendChild(el('span', 'nag-agent-def', tr('newagent.default')));
          tile.title = tr('newagent.default_title', { name: ag.name || agentLabel(ag.id) });
        }
        tile.addEventListener('click', () => { agentIdx = i; updateLaunch(); });
        tile.addEventListener('dblclick', () => { agentIdx = i; launch(); });
        tiles.push(tile);
        grid.appendChild(tile);
      });
      body.appendChild(grid);
    } else {
      body.appendChild(el('div', 'nag-empty', tr('newagent.no_agents')));
    }

    // options: only for a Git folder
    let seg = null;
    let wtSub = null;
    ctxUpdate = null;
    if (isGit && agents.length) {
      const optsBox = el('div', 'nag-opts');
      const row = el('div', 'nag-opt');
      row.appendChild(el('span', 'nag-opt-name', tr('newagent.workspace')));
      seg = el('span', 'nag-seg');
      seg.setAttribute('role', 'radiogroup');
      seg.setAttribute('aria-label', tr('newagent.workspace'));
      for (const [val, label] of [['same', tr('newagent.same_folder')], ['new', tr('newagent.new_worktree')]]) {
        const b = button('nag-seg-btn', label);
        b.dataset.choice = val;
        b.setAttribute('role', 'radio');
        b.addEventListener('click', () => { wtChoice = val; updateLaunch(); });
        seg.appendChild(b);
      }
      const kbd = el('span', 'nag-kbd desktop-only', 'W');
      kbd.title = tr('newagent.w_title');
      row.append(el('span', 'nag-row-gap'), seg, kbd);
      wtSub = el('div', 'nag-opt-sub');
      optsBox.append(row, wtSub);
      const ctx = typeof actions.makeNewAgentCtxRow === 'function'
        ? actions.makeNewAgentCtxRow(selectedCwd, () => ctxChoice, (v) => { ctxChoice = v; })
        : null;
      if (ctx) {
        ctxUpdate = ctx.update;
        optsBox.appendChild(ctx.el);
      }
      body.appendChild(optsBox);
    }

    // a new folder: git init in it, or a plain folder
    let gitSeg = null;
    let gitSub = null;
    if (isNew && agents.length) {
      const optsBox = el('div', 'nag-opts');
      const row = el('div', 'nag-opt');
      row.appendChild(el('span', 'nag-opt-name', tr('newagent.repository')));
      gitSeg = el('span', 'nag-seg');
      gitSeg.setAttribute('role', 'radiogroup');
      gitSeg.setAttribute('aria-label', tr('newagent.repository'));
      for (const [val, label] of [['plain', tr('newagent.plain_folder')], ['git', 'git init']]) {
        const b = button('nag-seg-btn', label);
        b.dataset.choice = val;
        b.setAttribute('role', 'radio');
        b.addEventListener('click', () => { gitInit = val === 'git'; updateLaunch(); });
        gitSeg.appendChild(b);
      }
      const kbd = el('span', 'nag-kbd desktop-only', 'G');
      kbd.title = tr('newagent.g_title');
      row.append(el('span', 'nag-row-gap'), gitSeg, kbd);
      gitSub = el('div', 'nag-opt-sub');
      optsBox.append(row, gitSub);
      body.appendChild(optsBox);
    }

    // the agents with a Chat: talk to it there or in its terminal, and a conversation of this folder to go on with
    let viewRow = null;
    let viewSeg = null;
    let pastRow = null;
    let pastSel = null;
    if (chats.length && agents.length) {
      const optsBox = el('div', 'nag-opts');
      viewRow = optsBox;
      const name = el('div', 'nag-opt-name', tr('chat.view'));
      viewSeg = el('div', 'nag-views');
      viewSeg.setAttribute('role', 'radiogroup');
      viewSeg.setAttribute('aria-label', tr('chat.view'));
      for (const [val, label, about, d] of [['terminal', tr('chat.view_terminal'), tr('chat.view_terminal_sub'), '<rect x="1.8" y="2.8" width="12.4" height="10.4" rx="2"/><path d="M4.6 6.2L6.6 8l-2 1.8M8.4 10h3"/>'],
        ['chat', tr('chat.view_chat'), tr('chat.view_chat_sub'), '<path d="M13.8 7.6c0 2.7-2.6 4.8-5.8 4.8-.7 0-1.4-.1-2-.3L2.8 13.4l.8-2.6C2.7 10 2.2 8.9 2.2 7.6c0-2.7 2.6-4.8 5.8-4.8s5.8 2.1 5.8 4.8z"/>']]) {
        const b = button('nag-view-btn');
        b.dataset.choice = val;
        b.setAttribute('role', 'radio');
        const ico = el('span', 'nag-view-ico');
        ico.innerHTML = `<svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
        const words = el('span', 'nag-view-words');
        words.append(el('span', 'nag-view-name', label), el('span', 'nag-view-sub', about));
        b.append(ico, words);
        b.addEventListener('click', () => { view = val; rememberView(val); updateLaunch(); });
        viewSeg.appendChild(b);
      }
      pastRow = el('div', 'nag-opt');
      pastRow.appendChild(el('span', 'nag-opt-name', tr('chat.past')));
      pastSel = el('select', 'nag-past');
      pastSel.setAttribute('aria-label', tr('chat.past'));
      pastSel.addEventListener('change', () => { resume = pastSel.value; updateLaunch(); });
      pastRow.append(el('span', 'nag-row-gap'), pastSel);
      pastRow.hidden = true;
      optsBox.append(name, viewSeg, pastRow);
      body.appendChild(optsBox);
    }
    let pastOf = '';
    const loadPast = async (id) => {
      const key = `${id} ${selectedCwd}`;
      if (pastOf === key) return;
      pastOf = key;
      resume = '';
      pastRow.hidden = true;
      const list = isNew ? [] : await pastChats(id, selectedCwd);
      if (!alive() || pastOf !== key || !list.length) return;
      const opt = (value, text, off = false) => { const o = el('option', '', text); o.value = value; o.disabled = off; return o; };
      pastSel.replaceChildren(opt('', tr('chat.past_new')), ...list.slice(0, 40).map((p) => opt(p.id, `${(p.title || tr('chat.past_untitled')).slice(0, 80)} · ${p.open ? tr('chat.past_open') : relativeTime(p.at / 1000)}`, Boolean(p.open))));
      pastRow.hidden = view !== 'chat';
    };

    const cta = button('nag-cta');
    const ctaText = el('span');
    cta.append(ctaText, el('kbd', 'desktop-only', '↵'));
    cta.addEventListener('click', () => launch());
    body.appendChild(cta);

    const alt = el('div', 'nag-alt');
    const sh = button('nag-link', tr(isNew ? 'newagent.create_and_shell' : 'newagent.shell_instead'));
    sh.addEventListener('click', async () => {
      if (isNew && !(await makeNewDir())) return;
      closePopover();
      if (typeof actions.spawnTab === 'function') actions.spawnTab('shell', { cwd: selectedCwd || undefined });
    });
    const settings = button('nag-link', tr('newagent.settings'));
    settings.title = tr('newagent.settings_title', { mode: tr(`settings.worktree_mode_${MODES.includes(prefs.mode) ? prefs.mode : 'ask'}`) });
    settings.addEventListener('click', () => {
      closePopover();
      if (typeof actions.openSettings === 'function') actions.openSettings('box');
    });
    alt.append(sh, settings);
    body.appendChild(alt);

    updateLaunch = () => {
      tiles.forEach((t, i) => {
        t.classList.toggle('is-on', i === agentIdx);
        t.setAttribute('aria-checked', i === agentIdx ? 'true' : 'false');
      });
      if (seg) {
        for (const b of seg.children) {
          const on = b.dataset.choice === wtChoice;
          b.classList.toggle('is-on', on);
          b.setAttribute('aria-checked', on ? 'true' : 'false');
        }
      }
      if (wtSub) {
        const n = (col && col.active_tabs && col.active_tabs.length) || 0;
        wtSub.textContent = wtChoice === 'new'
          ? `${tr('newagent.own_branch', { branch })}${prefs.copy_env ? ` · ${tr('newagent.copies_env')}` : ''}`
          : (col ? tr('newagent.shares_files', { n }) : tr('newagent.opens_in', { path: shortDisplayPath(selectedCwd) || '~' }));
        wtSub.classList.toggle('is-warn', Boolean(col) && wtChoice === 'same');
      }
      if (gitSeg) {
        for (const b of gitSeg.children) {
          const on = (b.dataset.choice === 'git') === gitInit;
          b.classList.toggle('is-on', on);
          b.setAttribute('aria-checked', on ? 'true' : 'false');
        }
        gitSub.textContent = tr(gitInit ? 'newagent.git_init_sub' : 'newagent.plain_sub');
      }
      const ag = agents[agentIdx];
      if (viewRow) {
        const can = Boolean(ag) && chats.some((c) => c.id === ag.id);
        viewRow.hidden = !can;
        for (const b of viewSeg.children) {
          const on = b.dataset.choice === view;
          b.classList.toggle('is-on', on);
          b.setAttribute('aria-checked', on ? 'true' : 'false');
        }
        if (can && view === 'chat') { pastRow.hidden = pastSel.options.length < 2 || pastOf !== `${ag.id} ${selectedCwd}`; loadPast(ag.id); } else pastRow.hidden = true;
      }
      let ctaKey = 'newagent.start';
      if (isNew) ctaKey = 'newagent.create_and_start';
      else if (isGit && wtChoice === 'new') ctaKey = 'newagent.start_in_worktree';
      ctaText.textContent = ag ? tr(ctaKey, { name: ag.name || agentLabel(ag.id) }) : tr(isNew ? 'newagent.create_and_shell' : 'newagent.open_shell');
    };
    updateLaunch();
  }

  // B's new folder, made now (and git init in it): true when it is there; else B says why and stays
  let making = false;
  async function makeNewDir() {
    if (making) return false;
    making = true;
    const dir = newDir;
    const cta = root.querySelector('.nag-cta');
    if (cta) {
      cta.disabled = true;
      if (cta.firstChild) cta.firstChild.textContent = tr('newagent.creating');
    }
    root.setAttribute('aria-busy', 'true');
    let a;
    try {
      const r = await boxFetch('/api/dirs', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ path: dir, git_init: gitInit }),
      });
      a = { ok: r.ok, status: r.status, data: await r.json().catch(() => null) };
    } catch (_) {
      a = { ok: false, status: 0, data: null };
    }
    making = false;
    if (!alive() || newDir !== dir) return false;
    if (!a.ok) {
      // already there (made since it was checked), or the box's reason in the page's words (errors.js); nothing was left behind
      if (a.status === 409) launchError = tr('newagent.new_exists', { path: shortDisplayPath(dir) || dir });
      else if (a.status === 0) launchError = tr('newagent.create_failed', { message: tr('newagent.network_error') });
      else launchError = errorText(a.data, tr('newagent.create_failed', { message: (a.data && a.data.message) || '' }));
      show();
      return false;
    }
    newDir = '';
    return true;
  }

  async function launch() {
    const ag = agents[agentIdx];
    const isGit = Boolean(wtInfo && wtInfo.is_git);
    const noCtx = Boolean(ctxUpdate) && !ctxChoice;
    if (newDir && newDir === selectedCwd && !(await makeNewDir())) return;
    closePopover();
    if (typeof actions.spawnTab !== 'function') return;
    if (!ag) { actions.spawnTab('shell', { cwd: selectedCwd || undefined }); return; }
    const chat = view === 'chat' && chats.some((c) => c.id === ag.id);
    const past = chat ? resume : '';
    actions.spawnTab('agent', {
      agent: ag.id,
      cwd: selectedCwd || undefined,
      // a conversation goes on where it was: another folder would not have it
      worktree_choice: isGit ? (past ? 'same' : wtChoice) : undefined,
      view: chat ? 'chat' : undefined,
      resume_id: past || undefined,
      context: noCtx ? false : undefined,
    });
  }

  // ---- keys -------------------------------------------------------------------------------------------------------
  function onKey(e) {
    if (e.altKey) return false;
    const mod = e.ctrlKey || e.metaKey;
    if (stage === 'where') {
      // the New folder form keeps its own keys (its field, its checkbox, its buttons)
      if (createEl && document.activeElement && createEl.contains(document.activeElement)) return false;
      const inInput = document.activeElement === inputEl;
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
        if (!rowsNow.length) return false;
        e.preventDefault();
        selRow = (selRow + (e.key === 'ArrowDown' ? 1 : -1) + rowsNow.length) % rowsNow.length;
        renderRows();
        return true;
      }
      if (e.key === 'Enter') {
        const r = rowsNow[selRow];
        if (!r) return false;
        e.preventDefault();
        if (mod && r.path && r.kind !== 'other') choose(r.path, true, r.kind === 'path'); else r.choose();
        return true;
      }
      const caretAtEnd = !inInput || (inputEl.selectionStart === inputEl.value.length && inputEl.selectionEnd === inputEl.value.length);
      if (e.key === 'ArrowRight' && !mod && caretAtEnd) {
        const r = rowsNow[selRow];
        if (!r || !r.enter) return false;
        e.preventDefault();
        r.enter();
        return true;
      }
      if ((e.key === 'ArrowLeft' || e.key === 'Backspace') && !mod && browseDir && (!inInput || inputEl.value === '')) {
        e.preventDefault();
        goUp();
        return true;
      }
      return false;
    }
    // launch
    const a = document.activeElement;
    if (a && (a.tagName === 'INPUT' || a.tagName === 'TEXTAREA')) return false;
    if (e.key === 'Enter') {
      // Enter on another focused control (Change, a chip, a link) is that control's own click
      if (a && a !== document.body && root.contains(a) && !a.classList.contains('nag-cta') && !a.classList.contains('nag-agent')) return false;
      e.preventDefault();
      launch();
      return true;
    }
    if (mod) return false;
    if (/^[1-9]$/.test(e.key) && Number(e.key) <= agents.length) {
      e.preventDefault();
      agentIdx = Number(e.key) - 1;
      updateLaunch();
      return true;
    }
    if ((e.key === 'ArrowRight' || e.key === 'ArrowLeft') && agents.length > 1) {
      e.preventDefault();
      agentIdx = (agentIdx + (e.key === 'ArrowRight' ? 1 : -1) + agents.length) % agents.length;
      updateLaunch();
      return true;
    }
    if ((e.key === 'ArrowDown' || e.key === 'ArrowUp') && agents.length > gridCols) {
      // a row up or down in the grid; at the edge (or a shorter last row) it stays
      const next = agentIdx + (e.key === 'ArrowDown' ? gridCols : -gridCols);
      if (next < 0 || next >= agents.length) return false;
      e.preventDefault();
      agentIdx = next;
      updateLaunch();
      return true;
    }
    if ((e.key === 'w' || e.key === 'W') && wtInfo && wtInfo.is_git && agents.length) {
      e.preventDefault();
      wtChoice = wtChoice === 'new' ? 'same' : 'new';
      updateLaunch();
      return true;
    }
    if ((e.key === 'g' || e.key === 'G') && newDir && newDir === selectedCwd && agents.length) {
      e.preventDefault();
      gitInit = !gitInit;
      updateLaunch();
      return true;
    }
    if ((e.key === 'c' || e.key === 'C') && ctxUpdate) {
      e.preventDefault();
      ctxChoice = !ctxChoice;
      ctxUpdate();
      return true;
    }
    return false;
  }

  show();
}
