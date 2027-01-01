// What the groups of the worktrees, the repositories and the folders share: swarmbox-worktree, which alone changes git, and the agents at work in a folder.
import path from 'node:path';
import { jsonOf, lastLines } from '../../api/run.mjs';
import { Refusal } from '../../api/refusal.mjs';
import { projectsOf, real, repoOf } from '../repos.mjs';
import { line, refuse } from './programs.mjs';

export const PATHS = 4096;
const inside = (p, dir) => p === dir || p.startsWith(`${dir}${path.sep}`);

/** What swarmbox-worktree cannot see by itself: the repositories there are, and the folders of the sessions. A settled one comes back to a worktree
 * that is made again, so it holds only what is not merged; any other holds its own. */
export function seen(box) {
  const people = box.people.list();
  const settled = (p) => p.state === 'parked' && p.parked_for === 'settled';
  const lines = (l) => l.map((p) => p.path).join('\n');
  return {
    ...box.env, SWARMBOX_WORKTREES_REPOS: lines(projectsOf({ home: box.home, folders: box.liveFolders() })),
    SWARMBOX_WORKTREES_HELD: lines(people.filter((p) => !settled(p))), SWARMBOX_WORKTREES_SETTLED: lines(people.filter(settled)),
  };
}

export function gitOf(box) {
  /** One command: what it printed, or its refusal, with what it says besides (the files in conflict, the branch). */
  async function git(args, { ms = 60000, ...options } = {}) {
    const r = await box.run('swarmbox-worktree', args, { ms, keep: 8 << 20, ...options });
    const o = jsonOf(r);
    if (r.ok && o && o.ok !== false && !o.err) return o;
    if (r.code === 127) refuse(503, 'worktree_failed', 'the box has no swarmbox-worktree');
    const { err, msg, ok: _, ...more } = o || {};
    const fields = Object.fromEntries(Object.entries(more).filter(([, v]) => v === null || typeof v !== 'object' || (Array.isArray(v) && v.every((x) => typeof x === 'string'))));
    throw new Refusal(/^[a-z][a-z0-9_]{1,63}$/.test(err || '') ? err : 'worktree_failed', msg || lastLines(r) || `${args[0]} failed`, 409, false, fields);
  }
  /** The place a request is about: an absolute path. */
  const place = (v) => { const p = line(v, PATHS); return path.isAbsolute(p) ? path.resolve(p) : refuse(400, 'bad_path', 'give an absolute path'); };

  const shown = ({ session, tab, title, agent, state }) => ({ session, tab, title, agent, state });
  const everyone = () => box.people.list().map((p) => ({ ...p, path: real(p.path) }));
  const agents = () => everyone().filter((p) => p.state !== 'parked');
  const at = (all, dir) => { const root = real(dir); return all.filter((p) => inside(p.path, root)); };
  /** Those at work in a folder; in a main checkout, not those of its worktrees elsewhere. */
  const within = (dir) => at(agents(), dir);
  /** And those parked there. */
  const around = (dir) => at(everyone(), dir);
  const onMain = (root) => { const at = real(root); return agents().filter((p) => { const r = repoOf(p.path); return r && !r.worktree && real(r.root) === at; }); };
  /** The one that is asked: `args.session` when it is one of them, else one that is free, the last to have changed first. */
  function chosen(list, want) {
    if (want) return list.find((p) => p.session === want || p.tab === want) || null;
    const free = (p) => (p.state === 'idle' ? 0 : p.state === 'working' ? 1 : 2);
    return [...list].sort((a, b) => free(a) - free(b) || (a.changed_at < b.changed_at ? 1 : -1))[0] || null;
  }
  return { git, place, shown, agents, within, around, onMain, chosen };
}
