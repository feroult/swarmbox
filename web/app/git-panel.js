// The git of every project in one place: a button in the foot of the list, beside the Inbox, with how many projects wait for the user, and its panel,
// a line for each with what waits there. A press opens the window of the project (worktrees.js), the one place where git is acted on. tabs.js gives the
// projects as it drew them and what their git says.
import { t as tr } from './i18n.js';
import { gitSummary, openRepoWorktreesPopover } from './worktrees.js';

export const GIT_SVG = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="6.500" cy="5" r="2.500"/><circle cx="6.500" cy="19" r="2.500"/><circle cx="17.500" cy="8" r="2.500"/><path d="M6.500 7.500v9M17.500 10.500c0 4-11 2.500-11 6"/></svg>';
const GO_SVG = '<svg viewBox="0 0 16 16" width="14" height="14" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 4l4 4-4 4"/></svg>';
const SIGN = { push: '↑', merge: '↑', dirty: '●', failed: '⚠', conflict: '⚠', running: '' };

// placesOf(groups, { news, work, busy }) -> the projects with a git: [{ grp, places }], a place being { wt, kind, n, words, says, waits }: the main folder, then
// each worktree. kind: push | merge | dirty | failed | conflict | running, '' for one with nothing to say. `waits`: it waits for the user, so it is counted;
// what an agent changes as it works is not. news(grp): what the git of the main folder says, the most pressing first; work(t): the work of the worktree
// of tab t, { key, n, title, waits }; busy(grp): an agent works in the main folder
export function placesOf(groups, { news, work, busy }) {
  const out = [];
  for (const grp of groups) {
    if (!grp.isGit) continue;
    const places = [];
    const seen = new Set(); // the folders of the worktrees
    if (grp.root) {
      const all = news(grp);
      const main = { wt: false, kind: '', n: 0, words: '', waits: false, push: 0, dirty: 0 };
      const [first] = all;
      if (first) {
        const files = busy(grp) ? null : all.find((x) => x.tone === 'dirty');
        main.kind = { running: 'running', failed: 'failed', ahead: 'push', dirty: 'dirty' }[first.tone];
        main.n = first.n || 0;
        main.words = all.map((x) => x.title || x.words).join('\n');
        main.says = first.words;
        main.push = first.tone === 'ahead' ? first.n : 0;
        main.dirty = files ? files.n || 1 : 0;
        main.waits = main.kind === 'failed' || main.kind === 'push' || Boolean(main.dirty);
      }
      places.push(main);
    }
    for (const t of grp.activeWorktrees) {
      const path = t.labels['swarmbox.worktree'];
      if (seen.has(path)) continue; // two agents in one worktree
      seen.add(path);
      const w = work(t);
      const kind = (w && { conflict: 'conflict', unmerged: 'merge', dirty: 'dirty' }[w.key]) || '';
      places.push({ wt: true, kind, n: kind ? w.n || 0 : 0, words: w ? w.title || '' : '', waits: Boolean(kind && w.waits) });
    }
    for (const w of grp.pendingWorktrees) {
      if (seen.has(w.path)) continue;
      seen.add(w.path);
      places.push({ wt: true, kind: w.dirty ? 'dirty' : w.can_merge ? 'merge' : 'conflict', n: (w.dirty ? w.uncommitted_count : w.ahead) || 0, words: tr('tabs.git_no_agent'), waits: true });
    }
    if (places.length) out.push({ grp, places });
  }
  return out;
}

let list = [];              // what is drawn: placesOf()
let host = null;            // the foot its panel is open in: the sidebar's or the drawer's
let tileOf = null;
let phase = (el) => el;
let onOpen = () => {};

// initGitPanel({ tile, phase, opening }): tile(grp) -> the tile of a project; phase(el, ms) -> el, its loop where the clock is, so a redraw goes on; opening(): the panel is about to open
export function initGitPanel({ tile, phase: clock, opening }) { tileOf = tile; phase = clock; onOpen = opening; }
export const gitPanelOpen = () => Boolean(host);

const button = (cls, text, onClick) => {
  const b = document.createElement('button');
  b.type = 'button';
  b.className = cls;
  if (text) b.textContent = text;
  b.addEventListener('click', onClick);
  return b;
};
const span = (cls, text = '') => {
  const el = document.createElement('span');
  el.className = cls;
  if (text) el.textContent = text;
  return el;
};

// The sign of a push or a check that runs: the drawing of git, which grows and shrinks
export const PULSE_MS = 1400; // --dur-pulse
function runsEl() {
  const el = span('git-runs');
  el.setAttribute('aria-hidden', 'true');
  el.innerHTML = GIT_SVG;
  phase(el, PULSE_MS);
  return el;
}

const waitsIn = ({ places }) => places.some((p) => p.waits);
const isBad = (p) => p.kind === 'failed' || p.kind === 'conflict';

// saysOf(places) -> what a project says in its line: { text, runs, bad }, text '' with nothing to say
export function saysOf(places) {
  const main = places.find((p) => !p.wt) || {};
  const ends = places.filter((p) => p.wt && p.waits).length;
  const runs = main.kind === 'running';
  const own = runs || main.kind === 'failed' ? main.says.replace(/…$/, '') : ''; // the drawing says that it goes on
  return { text: [own, gitSummary({ push: main.push, dirty: main.dirty, finish: ends })].filter(Boolean).join(' · '), runs, bad: places.some((p) => p.waits && isBad(p)) };
}

// stateWords(projects) -> what the whole says: how many wait, else what runs, else that all is up to date
function stateWords(projects) {
  const n = projects.filter(waitsIn).length;
  const runs = projects.flatMap((x) => x.places).find((p) => p.kind === 'running');
  return n ? tr('tabs.git_wait', { n }) : runs ? runs.says : tr('tabs.git_calm');
}

// What a place says in few signs: ↑3, ●4, ⚠
const shortOf = (p) => (p.kind === 'running' || p.kind === 'failed' ? p.says || p.words : [SIGN[p.kind], p.n || ''].join(''));

// headGitOf(places, collapsed) -> what the line of a project says of its git: { kind, n, words } of its main folder when it waits or a push runs; of
// a worktree only while the project is collapsed, as the line of its agent says it otherwise, what failed first; null with nothing to say
export function headGitOf(places, collapsed) {
  const say = places.filter((x) => (x.waits || x.kind === 'running') && (!x.wt || collapsed));
  const p = say.find(isBad) || say[0];
  return p ? { kind: p.kind, n: p.kind === 'running' ? '' : p.kind === 'failed' ? '!' : String(p.n || 1), words: p.words || shortOf(p) } : null;
}

function projectRow({ grp, places }, prefix) {
  const says = saysOf(places);
  const row = button(`git-repo${says.text ? '' : ' is-calm'}${says.bad ? ' is-bad' : ''}`, '', () => { setGitPanel(false); openRepoWorktreesPopover(grp); });
  row.dataset.gitFor = grp.key;
  row.dataset.place = `${prefix}git`;
  row.setAttribute('aria-haspopup', 'dialog');
  const words = span('git-words');
  words.appendChild(span('git-name', grp.name));
  const line = span('git-says');
  if (says.runs) line.appendChild(runsEl());
  line.append(says.text || tr('tabs.git_calm'));
  words.appendChild(line);
  const go = span('git-go');
  go.innerHTML = GO_SVG;
  row.append(tileOf(grp), words, go);
  row.title = places.map((p) => p.words).filter(Boolean).join('\n');
  row.setAttribute('aria-label', `${grp.name}: ${says.text || tr('tabs.git_calm')}`);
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
  const title = span('', 'Git');
  title.id = `${prefix}git-title`;
  head.appendChild(title);
  const body = document.createElement('div');
  body.className = 'git-list';
  body.append(...list.map((x) => projectRow(x, prefix)));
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
  const waits = places.filter(waitsIn);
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
  toggle.title = ['Git', stateWords(places)].join(': ');
  toggle.setAttribute('aria-label', toggle.title);
  if (all.some((p) => p.kind === 'running')) { toggle.dataset.running = '1'; phase(toggle.firstElementChild, PULSE_MS); }
  if (waits.length) {
    const n = document.createElement('span');
    n.className = 'dock-badge git-badge';
    n.dataset.kind = all.some((p) => p.waits && isBad(p)) ? 'failed' : 'ready';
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
    const rows = [...wrap.querySelectorAll('.git-repo')];
    const i = rows.indexOf(e.target);
    const to = rows[Math.max(0, Math.min(rows.length - 1, i + (e.key === 'ArrowDown' ? 1 : -1)))];
    if (to) { e.preventDefault(); e.stopPropagation(); to.focus(); }
  });
  return wrap;
}
