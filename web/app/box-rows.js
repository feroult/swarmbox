// What the core of the box says (contracts/box-v1) as the Studio draws it: the screens as the rows of its lists, and beside them what each one asks,
// what is parked, and the worktrees and repositories. Pure: tests/fast/test_studio_feed.mjs runs it under Node.

export const absolute = (dir, home) => (dir === '~' ? home : dir.startsWith('~/') ? home + dir.slice(1) : dir);
/** A place of box-v1 ({ root: session | home | box, path }) as a path, and back. */
export const pathOf = ({ root, path }, home, cwd = '') => {
  const base = root === 'session' ? cwd : root === 'home' ? home : '';
  const clean = base === '/' ? '' : String(base || '').replace(/\/+$/, '');
  return `${clean}${path ? `/${path}` : ''}` || '/';
};
export const placeOf = (dir, home) => (dir === home || dir.startsWith(`${home}/`) ? { root: 'home', path: dir.slice(home.length + 1) } : { root: 'box', path: dir.replace(/^\/+/, '') });
const plain = (p) => String(p || '').replace(/\/+$/, '');
const ms = (at) => (at ? Date.parse(at) : 0);

/** A screen as a row: `address` is what a person calls it (t3, c1), `session` the name that stays with it. */
export function rowOf(s, home) {
  const cwd = absolute(s.dir, home);
  const w = s.worktree || {};
  const labels = {
    'swarmbox.agent': s.agent, 'swarmbox.title': s.title, 'swarmbox.title_source': s.title_source, 'swarmbox.past_titles': s.past_titles.length ? JSON.stringify(s.past_titles) : '',
    'swarmbox.worktree': w.path, 'swarmbox.branch': w.branch, 'swarmbox.base': w.base, 'swarmbox.repo': w.repo,
  };
  const { since, ...status } = s.status || {};
  return {
    address: s.tab, session: s.session, kind: s.kind, name: s.name, agent: s.agent || '', cwd, foreground: { name: s.cmd, cwd }, runs: s.runs,
    labels: Object.fromEntries(Object.entries(labels).filter(([, v]) => v)), status: s.status ? status : undefined, status_ms: ms(since), created_ms: ms(s.opened_at),
    ...(s.repository ? { repo: { root: s.repository.root, name: s.repository.name, branch: s.repository.branch, is_worktree: s.repository.worktree } } : {}),
    ...(s.size || {}),
  };
}

// the worktree of a parked session may have been cleaned: the box makes it again when it wakes
const parkedOf = (s, home, gone) => {
  const cwd = pathOf(s.folder, home);
  return { id: s.id, title: s.title, agent: s.agent || 'shell', cwd, worktree: s.worktree, interrupted: s.parked_for === 'interrupted', missing_cwd: gone.has(cwd) && !s.worktree };
};

/** Those with nobody in them: closed, and kept for what they hold. `closing`: paths whose tab is just being closed. */
function unattended(worktrees, sessions, rows, home, closing) {
  const named = new Set(sessions.map((s) => s.worktree && s.worktree.id));
  const at = [...closing, ...rows.flatMap((r) => [r.cwd, r.labels['swarmbox.worktree']]), ...sessions.map((s) => pathOf(s.folder, home))].filter(Boolean).map(plain);
  const waits = (w) => !(w.outside && w.empty); // one another program keeps is no news until something in it waits
  return worktrees.filter((w) => waits(w) && !named.has(w.worktree) && !at.some((dir) => dir === plain(w.path) || dir.startsWith(`${plain(w.path)}/`)));
}

/** A repository without what moves with the clock, or is only drawn when a person opens it. */
export function repositoryOf(st) {
  if (!st.job) return st;
  const { ran_ms, progress, ...job } = st.job;
  return { ...st, job: job.detail ? { ...job, detail: { ...job.detail, output: '' } } : job };
}

/** The repositories to look at: those of what is open, of what is parked and of the worktrees left. */
export const rootsOf = ({ screens, worktrees }) => [...new Set([...[...screens.values()].map((s) => s.repository && s.repository.root), ...worktrees.map((w) => w.repo_root)].filter(Boolean).map(plain))];

const settingsOf = (list) => Object.fromEntries(list.map((s) => [s.id, s.value]));

/** The agents as the page knows them: those it can begin a session with, and all there are. */
export function agentsOf({ default: first, shells, agents }) {
  return {
    installed: agents.filter((a) => a.offered).map((a) => ({ id: a.id, name: a.name, default: a.id === first, ...(a.coming ? { install: a.coming } : {}) })).sort((a, b) => Number(b.default) - Number(a.default)),
    registry: { default: first || '', shell_names: shells, agents: agents.map((a) => ({ ...a, label: a.name, term: a.terminal })) },
  };
}

/**
 * `facts`: { home, sessions: Map, screens: Map, front, worktrees: [], closing, repositories: Map, settings: [], agents, gone: Set }.
 * What it gives is what the page draws from; the bot and the order of the list are put beside it by who follows them (feed.js).
 */
export function pictureOf({ home, sessions, screens, front, worktrees, closing = [], repositories, settings, agents, gone = new Set() }) {
  const set = settingsOf(settings);
  const chat = Boolean(set['chat.enabled']);
  const shown = [...screens.values()].filter((s) => chat || s.kind !== 'chat').sort((a, b) => a.index - b.index);
  const terminals = shown.map((s) => rowOf(s, home));
  const all = [...sessions.values()].filter((s) => s.listed);
  const of = (what) => Object.fromEntries(shown.map((s) => [s.tab, what(s, sessions.get(s.session))]).filter(([, v]) => v));
  const { installed, registry } = agentsOf(agents);
  return {
    terminals, active: front.tab || '', active_by: front.by || '', home, chat, theme: set.theme || '',
    // those a restart interrupted come first: they wait to go on, and the settled ones for nothing
    parked: all.filter((s) => s.state === 'parked').map((s) => parkedOf(s, home, gone)).sort((a, b) => Number(b.interrupted) - Number(a.interrupted)),
    worktrees: unattended(worktrees, all, terminals, home, closing), repo_statuses: Object.fromEntries(repositories),
    worktree_prefs: { mode: set['worktrees.when'] || 'ask', copy_env: set['worktrees.copy_env'] !== false }, installed_agents: installed, registry,
    asks: of((s, session) => session && session.waits_for), stuck: of((s, session) => session && session.stuck_since && { since_ms: ms(session.stuck_since) }),
    stack_loading: of((s) => s.loading && { project: s.loading.project, at: ms(s.loading.since) }),
    prompts: of((s) => s.asked && { text: s.asked.text, at: ms(s.asked.at), n: s.asked.count, src: s.asked.by === 'program' ? 'sysop' : 'terminal', ...(s.asked.item_id ? { id: s.asked.item_id } : {}) }),
    replies: of((s) => s.replied && { text: s.replied.text, at: ms(s.replied.at) }),
  };
}
