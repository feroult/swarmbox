// The worktrees and the repositories of the box as the Studio shows them beside its tabs: a copy of what the core says (its groups `worktrees` and
// `repositories`), read again when something happened and, while a page is open, every few seconds, for what is done in a terminal tells nobody.
import { terminalCwd } from './hc-client.mjs';
import { enrichTerminalsWithRepo, normRealPath, resolveGitRepoInfo } from './repo-discovery.mjs';

/** Without what moves with the clock, or is only drawn when a person opens it: a page is told when something changed. */
function shown(st) {
  if (!st.job) return [st.repo_root, st];
  const { ran_ms, progress, ...job } = st.job;
  return [st.repo_root, { ...st, job: job.detail ? { ...job, detail: { ...job.detail, output: '' } } : job }];
}
const plain = (p) => String(p || '').replace(/\/+$/, '');

/** `core`: { group(name, view), act(group, action, target, args) } (blocks.mjs). */
export function createWorktreesView({ core, parked = () => [], eventClients, broadcast, buildSnapshot }) {
  let worktrees = [];
  let reading = null;
  let looking = null;
  const repositories = new Map();
  // Being closed: between the end of its tab and the decision to remove it, it would show as pending for a moment
  const closing = new Set();
  const show = () => { if (eventClients.size) broadcast(buildSnapshot({ type: 'worktrees' })); };

  const view = {
    closing,

    /** The worktrees again; true when they are others. */
    refresh() {
      reading ||= core.group('worktrees').then((o) => {
        const was = JSON.stringify(worktrees);
        worktrees = o.worktrees;
        if (JSON.stringify(worktrees) !== was) show();
      }, () => {}).finally(() => { reading = null; });
      return reading;
    },

    /** The state of each repository a tab, a parked session or a worktree is of. */
    refreshRepositories(terminals) {
      if (looking) return looking;
      const roots = new Set();
      for (const t of enrichTerminalsWithRepo(terminals)) if (t.repo) roots.add(plain(t.repo.root));
      for (const p of parked()) { const r = (resolveGitRepoInfo(p.cwd) || {}).root; if (r) roots.add(plain(r)); }
      for (const w of worktrees) if (w.repo_root) roots.add(plain(w.repo_root));
      looking = Promise.all([...roots].map(async (root) => {
        try { return shown(await core.group('repositories', `status?path=${encodeURIComponent(root)}`)); } catch (_) { return repositories.has(root) ? [root, repositories.get(root)] : null; }
      })).then((all) => {
        const was = JSON.stringify([...repositories]);
        repositories.clear();
        for (const x of all) if (x) repositories.set(...x);
        if (JSON.stringify([...repositories]) !== was) show();
      }).finally(() => { looking = null; });
      return looking;
    },

    repositories: () => Object.fromEntries(repositories),

    /** Those with no tab and no parked session: closed, and kept for what they hold. */
    pending(terminals) {
      const held = new Set(closing);
      const kept = new Set(parked().map((p) => p.worktree && p.worktree.id));
      for (const t of terminals || []) held.add(normRealPath((t.labels && t.labels['swarmbox.worktree']) || terminalCwd(t)));
      for (const p of parked()) held.add(normRealPath(p.cwd));
      return worktrees.filter((w) => !kept.has(w.worktree) && !held.has(normRealPath(w.path)));
    },

    /** Who else is where an agent would start (the core's `repositories/check`). */
    check: (dir) => core.group('repositories', `check?path=${encodeURIComponent(dir)}`),

    /** An empty worktree whose tab closed goes; true when it went. */
    async tidy(dir) {
      const { removed } = (await core.act('worktrees', 'tidy', dir)).result;
      if (removed) worktrees = worktrees.filter((w) => normRealPath(w.path) !== normRealPath(dir));
      return removed;
    },

    used(dir) { core.act('folders', 'used', dir).catch(() => {}); },

    /** An event of the core. A merge that waited for its agent is told to whoever looks: nobody asked for it just now. */
    told(e, terminals) {
      if (e.type.startsWith('worktree.') && e.session_id) broadcast({ type: 'merge', event: { type: e.type, data: e.data } });
      if (!eventClients.size) return;
      if (e.type.startsWith('worktree.') || (e.type === 'group.changed' && e.data.group === 'worktrees')) view.refresh();
      if (/^job\.|^worktree\.|^group\./.test(e.type)) view.refreshRepositories(terminals);
    },
  };
  return view;
}
