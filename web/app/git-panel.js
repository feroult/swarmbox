// The git of every project in one place: a button in the foot of the list, beside the Inbox, with how many places wait for the user, and its panel,
// each repository with its main folder and its worktrees. tabs.js gives the projects as it drew them and what their git says.
import { t as tr } from './i18n.js';
import { ICO_BRANCH_SVG, ICO_FOLDER_SVG, pixelIconHtml } from './icons.js';
import { followPush, openPendingWorktreesPopover, openRepoWorktreesPopover, openWorktreePopover, runMainRepoAction } from './worktrees.js';

export const GIT_SVG = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="6.500" cy="5" r="2.500"/><circle cx="6.500" cy="19" r="2.500"/><circle cx="17.500" cy="8" r="2.500"/><path d="M6.500 7.500v9M17.500 10.500c0 4-11 2.500-11 6"/></svg>';
const SIGN = { push: '↑', merge: '↑', dirty: '●', failed: '⚠', conflict: '⚠', running: '' };

// placesOf(groups, { news, work, busy, who, sent }) -> the projects with a git: [{ grp, places }], a place being { key, wt, name, kind, n, words, waits, agents, tab, path }.
// who(t): the agent of tab t, { name, kind }; `agents`: the ones that work in the place.
// kind: push | merge | dirty | failed | conflict | running, '' for one with nothing to say. `waits`: it waits for the user, so it is counted; what an
// agent changes as it works is shown and not counted. news(grp): what the git of the main folder says, the most pressing first; work(t): the work of the
// worktree of tab t, { key, n, title, waits }; busy(grp): an agent works in the main folder; sent: the repositories whose push was just asked for
export function placesOf(groups, { news, work, busy, who, sent = new Map() }) {
  const out = [];
  for (const grp of groups) {
    if (!grp.isGit) continue;
    const places = [];
    const seen = new Map(); // the folder of a worktree -> its place
    if (grp.root) {
      const [first, ...rest] = news(grp);
      const main = { key: `main:${grp.root}`, wt: false, name: grp.branch || 'main', kind: '', n: 0, words: '', waits: false,
        agents: (grp.terms || []).filter((t) => !grp.activeWorktrees.includes(t)).map(who) };
      if (sent.has(grp.root) && (!first || first.tone !== 'running')) Object.assign(main, { kind: 'running', words: tr('tabs.head_pushing') });
      else if (first) {
        main.kind = { running: 'running', failed: 'failed', ahead: 'push', dirty: 'dirty' }[first.tone];
        main.n = first.n || 0;
        main.words = [first, ...rest].map((x) => x.title || x.words).join('\n');
        main.says = first.words;
        main.waits = main.kind === 'failed' || main.kind === 'push' || (main.kind === 'dirty' && !busy(grp));
        main.ready = main.kind === 'push' && !rest.some((x) => x.tone === 'dirty'); // what the box pushes at once: a main folder with nothing to commit
      }
      places.push(main);
    }
    for (const t of grp.activeWorktrees) {
      const path = t.labels['swarmbox.worktree'];
      if (seen.has(path)) { seen.get(path).agents.push(who(t)); continue; } // two agents in one worktree
      const w = work(t);
      const kind = (w && { conflict: 'conflict', unmerged: 'merge', dirty: 'dirty' }[w.key]) || '';
      const place = { key: `wt:${path}`, wt: true, agents: [who(t)], name: String(t.labels['swarmbox.branch'] || 'worktree').replace(/^sb\//, ''), kind, n: kind ? w.n || 0 : 0,
        words: w ? w.title || '' : '', waits: Boolean(kind && w.waits), tab: t.address };
      seen.set(path, place);
      places.push(place);
    }
    for (const w of grp.pendingWorktrees) {
      if (seen.has(w.path)) continue;
      seen.set(w.path, null);
      const kind = w.dirty ? 'dirty' : w.can_merge ? 'merge' : 'conflict';
      places.push({ key: `wt:${w.path}`, wt: true, agents: [], name: String(w.branch || 'worktree').replace(/^sb\//, ''), kind, n: (w.dirty ? w.uncommitted_count : w.ahead) || 0,
        words: tr('tabs.git_no_agent'), waits: true, path: w.path });
    }
    if (places.length) out.push({ grp, places });
  }
  return out;
}

let list = [];              // what is drawn: placesOf()
let host = null;            // the foot its panel is open in: the sidebar's or the drawer's
let tileOf = null;
let phase = (el) => el;
let redraw = () => {};
let onOpen = () => {};
const sent = new Map();     // repository -> the job of its push, until its status tells of it

// initGitPanel({ tile, phase, render, opening }): tile(grp) -> the tile of a project; phase(el, ms) -> el, its loop where the clock is, so a redraw goes on; render() draws the list again; opening(): the panel is about to open
export function initGitPanel({ tile, phase: clock, render, opening }) { tileOf = tile; phase = clock; redraw = render; onOpen = opening; }
export const gitPanelOpen = () => Boolean(host);

async function push(root) {
  if (sent.has(root)) return;
  sent.set(root, '');
  redraw();
  const d = await runMainRepoAction(root, 'push', null);
  if (d && d.job) { sent.set(root, d.job.id); followPush(root, d.job.id, { toast: true }); } else sent.delete(root);
  redraw();
}

// pushesSent(statuses) -> the pushes asked for here that the status of their repository does not tell of yet
export function pushesSent(statuses) {
  for (const [root, id] of sent) {
    const job = statuses[root] && statuses[root].job;
    if (id && job && job.id === id) sent.delete(root);
  }
  return sent;
}

function openPlace(grp, p) {
  setGitPanel(false);
  if (p && p.tab) openWorktreePopover(p.tab);
  else if (grp.root && !grp.parkedOnly) openRepoWorktreesPopover(grp);
  else openPendingWorktreesPopover();
}

const button = (cls, text, onClick) => {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = cls;
  if (text) b.textContent = text;
  b.addEventListener('click', onClick);
  return b;
};

// The sign of a push or a check that runs: the drawing of git, which grows and shrinks
export const PULSE_MS = 1400; // --dur-pulse
function runsEl() {
  const el = document.createElement('span');
  el.className = 'git-runs';
  el.setAttribute('aria-hidden', 'true');
  el.innerHTML = GIT_SVG;
  phase(el, PULSE_MS);
  return el;
}

// stateWords(places) -> what the whole says: how many wait, else what runs, else that all is up to date
function stateWords(places) {
  const n = places.filter((p) => p.waits).length;
  const runs = places.find((p) => p.kind === 'running');
  return n ? tr('tabs.git_wait', { n }) : runs ? runs.says || runs.words : tr('tabs.git_calm');
}

// What a place says in few signs: ↑3, ●4, ⚠
const shortOf = (p) => (p.kind === 'running' || p.kind === 'failed' ? p.says || p.words : p.kind ? [SIGN[p.kind], p.n || ''].join('') : tr('tabs.git_calm'));
// A worktree goes by the agent in it, whose name the list has; its branch is the small print. The main folder goes by its branch
const agentsOf = (p) => p.agents.map((a) => a.name).join(', ');
const nameOf = (p) => (p.wt && agentsOf(p)) || p.name;
const subOf = (p) => (p.wt ? (p.agents.length ? p.name : '') : agentsOf(p));
// What its button does: Push at once, the others in their window
const verbOf = (p) => ((p.kind === 'push' && !p.ready) || p.path ? 'open' : p.kind);
const runPlace = (grp, p) => (verbOf(p) === 'push' ? push(grp.root) : openPlace(grp, p));

// headGitOf(places, collapsed) -> what the line of a project says of its git: { kind, n, words } of its main folder when it waits or a push runs; of
// a worktree only while the project is collapsed, as the line of its agent says it otherwise, what failed first; null with nothing to say
export function headGitOf(places, collapsed) {
  const say = places.filter((x) => (x.waits || x.kind === 'running') && (!x.wt || collapsed));
  const p = say.find((x) => x.kind === 'failed' || x.kind === 'conflict') || say[0];
  return p ? { kind: p.kind, n: p.kind === 'running' ? '' : p.kind === 'failed' ? '!' : String(p.n || 1), words: p.words || shortOf(p) } : null;
}

// gitMenuItems(grp, places) -> the menu of that sign: what each place waits for, then the window of the repository
export function gitMenuItems(grp, places) {
  const waits = places.filter((p) => p.waits);
  return [
    ...waits.map((p) => ({
      label: nameOf(p), ico: p.wt ? ICO_BRANCH_SVG : ICO_FOLDER_SVG, kbd: p.kind === 'failed' ? tr('tabs.git_do_failed') : `${shortOf(p)} · ${tr(`tabs.git_do_${verbOf(p)}`)}`, title: [p.name, p.words].join('\n'), onClick: () => runPlace(grp, p),
    })),
    ...(waits.length ? [{ sep: true }] : []),
    { label: tr('tabs.group_menu_git'), onClick: () => openPlace(grp) },
  ];
}

function placeEl(grp, p, prefix) {
  const row = document.createElement('div');
  row.className = `git-place${p.kind ? '' : ' is-calm'}`;
  row.dataset.kind = p.kind;
  if (!p.wt) row.dataset.main = '1';
  const open = button('git-open', '', () => openPlace(grp, p));
  open.dataset.gitFor = p.key;
  open.dataset.place = `${prefix}git`;
  const ico = document.createElement('span');
  ico.className = 'git-ico';
  ico.innerHTML = p.wt && p.agents.length ? pixelIconHtml(p.agents[0].kind) : p.wt ? ICO_BRANCH_SVG : ICO_FOLDER_SVG;
  if (p.wt && p.agents.length) ico.classList.add('is-face');
  const name = document.createElement('span');
  name.className = 'git-name';
  name.textContent = nameOf(p);
  const sub = document.createElement('span');
  sub.className = 'git-sub';
  sub.textContent = subOf(p);
  const says = document.createElement('span');
  says.className = 'git-says';
  const short = shortOf(p);
  if (p.kind === 'running') says.append(runsEl(), short.replace(/…$/, '')); // the drawing says that it goes on
  else if (p.kind) says.textContent = short;
  const who = document.createElement('span');
  who.className = 'git-who';
  who.append(name, sub);
  open.append(ico, who, says);
  open.title = [[nameOf(p), subOf(p)].filter(Boolean).join(' · '), p.words].filter(Boolean).join('\n');
  open.setAttribute('aria-label', [grp.name, nameOf(p), subOf(p), p.words || short].filter(Boolean).join(', '));
  row.appendChild(open);
  if (p.waits) {
    const act = button('git-act', tr(`tabs.git_do_${verbOf(p)}`), () => runPlace(grp, p));
    act.dataset.gitAct = p.key;
    act.dataset.place = `${prefix}git`;
    act.setAttribute('aria-label', `${act.textContent}: ${grp.name}, ${nameOf(p)}`);
    row.appendChild(act);
  }
  return row;
}

function panelEl(prefix) {
  const pop = document.createElement('div');
  pop.className = 'git-pop';
  pop.id = `${prefix}git-pop`;
  pop.setAttribute('role', 'group');
  pop.setAttribute('aria-labelledby', `${prefix}git-title`);
  const head = document.createElement('div');
  head.className = 'attn-head git-head';
  const title = document.createElement('span');
  title.id = `${prefix}git-title`;
  title.textContent = ['Git', stateWords(list.flatMap((x) => x.places))].join(' · ');
  head.appendChild(title);
  const ready = list.filter(({ places }) => places.some((p) => p.ready && p.kind === 'push'));
  if (ready.length > 1) {
    const all = button('git-act', tr('tabs.git_push_all', { n: ready.length }), () => { for (const { grp } of ready) push(grp.root); });
    all.dataset.gitAct = 'all';
    all.dataset.place = `${prefix}git`;
    head.appendChild(all);
  }
  const body = document.createElement('div');
  body.className = 'git-list';
  for (const { grp, places } of list) {
    const repo = button('git-repo', '', () => openPlace(grp));
    repo.dataset.gitFor = grp.key;
    repo.dataset.place = `${prefix}git`;
    const name = document.createElement('span');
    name.className = 'git-name';
    name.textContent = grp.name;
    repo.append(tileOf(grp), name);
    repo.title = tr('tabs.group_menu_git');
    body.append(repo, ...places.map((p) => placeEl(grp, p, prefix)));
  }
  pop.append(head, body);
  return pop;
}

// setGitPanel(open, { focus, at }): the panel opens over the list in the foot `at`, or closes, in what is drawn now
export function setGitPanel(open, { focus = false, at = host } = {}) {
  if (host && host !== at) setGitPanel(false);
  if (open) onOpen();
  host = open && at ? at : null;
  const wrap = at && at.querySelector('.git-strip');
  if (!wrap) return;
  const had = wrap.querySelector('.git-pop');
  if (had && !host) had.remove();
  if (!had && host) { const pop = panelEl(wrap.dataset.idPrefix || ''); pop.classList.add('is-entering'); wrap.appendChild(pop); }
  wrap.classList.toggle('is-open', Boolean(host));
  const toggle = wrap.querySelector('[data-git-toggle]');
  toggle.setAttribute('aria-expanded', host ? 'true' : 'false');
  if (focus) toggle.focus({ preventScroll: true });
}

// gitFootEl(places, at, prefix) -> the button of a foot and its panel when it is open there; null with no git anywhere
export function gitFootEl(places, at, prefix = '') {
  list = places;
  const here = Boolean(host) && host === at;
  if (!places.length) { if (here) host = null; return null; }
  const all = places.flatMap((x) => x.places);
  const waits = all.filter((p) => p.waits);
  const wrap = document.createElement('div');
  wrap.className = `git-strip${here ? ' is-open' : ''}`;
  wrap.dataset.idPrefix = prefix;
  if (!waits.length) wrap.dataset.empty = '1';
  const toggle = button('dock-btn', '', () => setGitPanel(host !== at, { at }));
  toggle.innerHTML = GIT_SVG;
  toggle.dataset.gitToggle = '1';
  toggle.dataset.place = `${prefix}git`;
  toggle.setAttribute('aria-expanded', here ? 'true' : 'false');
  toggle.setAttribute('aria-controls', `${prefix}git-pop`);
  toggle.title = ['Git', stateWords(all)].join(': ');
  toggle.setAttribute('aria-label', toggle.title);
  if (all.some((p) => p.kind === 'running')) { toggle.dataset.running = '1'; phase(toggle.firstElementChild, PULSE_MS); }
  if (waits.length) {
    const n = document.createElement('span');
    n.className = 'dock-badge git-badge';
    n.dataset.kind = waits.some((p) => p.kind === 'failed' || p.kind === 'conflict') ? 'failed' : 'ready';
    n.setAttribute('aria-hidden', 'true');
    n.textContent = String(waits.length);
    toggle.appendChild(n);
  }
  wrap.appendChild(toggle);
  if (here) {
    const was = at.querySelector('.git-list');
    const top = was ? was.scrollTop : 0;
    const pop = panelEl(prefix);
    wrap.appendChild(pop);
    if (top) requestAnimationFrame(() => { pop.querySelector('.git-list').scrollTop = top; }); // a redraw keeps the place
  }
  wrap.addEventListener('keydown', (e) => {
    if (host !== at) return;
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); setGitPanel(false, { focus: true }); return; }
    if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
    const rows = [...wrap.querySelectorAll('.git-repo, .git-open')];
    const on = e.target.closest('.git-place');
    const i = rows.indexOf(on ? on.querySelector('.git-open') : e.target);
    const to = rows[Math.max(0, Math.min(rows.length - 1, i + (e.key === 'ArrowDown' ? 1 : -1)))];
    if (to) { e.preventDefault(); e.stopPropagation(); to.focus(); }
  });
  return wrap;
}
