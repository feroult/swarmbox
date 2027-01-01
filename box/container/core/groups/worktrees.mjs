// The worktrees of the box (docs/worktrees-design.md): what each one holds, and committing, merging, syncing and removing it. An agent makes the commits
// and resolves the conflicts; the box does the rest itself.
//
// "Commit and merge" waits for its agent: once a turn ends with everything committed, the box merges. What waits is on disk
// (`merges.json`), so it is done after a restart too, once.
import fs from 'node:fs';
import path from 'node:path';
import { readJson, writeJson } from '../../api/files.mjs';
import { idOf } from '../../api/ids.mjs';
import { real } from '../repos.mjs';
import { gitOf, seen } from './git.mjs';
import { prompts } from '../prompts.mjs';
import { refuse } from './programs.mjs';

const WAITS_MS = 60 * 60000; // for an agent that never ends with everything committed
const ID = /^wt_/;
const OPTIONS = ['squash', 'clean', 'verify', 'push'];
export const nameOf = (dir) => idOf('wt', dir);

export default (box) => {
  const { git, place, shown, within, around, chosen } = gitOf(box);
  const file = path.join(box.stateDir, 'merges.json');
  const waiting = new Map(((readJson(file) || {}).waiting || []).map((w) => [w.path, w]));
  const looking = new Set();
  const again = new Set();
  const save = () => writeJson(file, { waiting: [...waiting.values()] });
  const words = () => prompts(box.settings);
  const flags = (given) => Object.fromEntries(OPTIONS.map((k) => [k, given[k] === true]));

  const list = async (root) => { const all = await git(['list', ...(root ? [root] : [])], { env: seen(box) }); return Array.isArray(all) ? all : []; };
  /** A worktree by its path, or by the name its sessions give it. */
  async function find(target) {
    if (!ID.test(target)) return place(target);
    return ((await list()).find((w) => nameOf(w.path) === target) || refuse(404, 'not_a_worktree', 'no such worktree')).path;
  }
  const waits = (dir) => { const w = waiting.get(real(dir)); return w ? { since: w.since, resolving: w.resolving, options: w.options } : null; };
  const view = (w) => ({ ...w, worktree: nameOf(w.path), agents: around(w.path).map(shown), waiting: waits(w.path) });
  const status = async (dir) => view(await git(['status', dir]));

  /** Whoever is in a worktree that went away has nowhere to be. */
  async function leave(people, request) {
    for (const p of people) await box.people.close(p.session, request).catch((err) => box.log(`${p.session} did not close: ${err.message}`));
  }

  async function merge(dir, options, { request, begin, again = false, session = null }) {
    const people = around(dir);
    const id = nameOf(real(dir));
    let r;
    try { r = await git(['merge', dir, ...(options.squash ? ['--squash'] : []), ...(options.clean ? ['--clean'] : [])], { ms: 180000 }); } catch (err) {
      if (again && ['nothing_to_merge', 'not_a_worktree'].includes(err.code)) refuse(409, 'outcome_unknown', 'the box fell while it merged: look at the branch before asking again');
      throw err;
    }
    box.told({ type: 'worktree.merged', session_id: session, request_id: request.id, data: { worktree: id, branch: r.branch, into: r.base, commit: r.post_sha } });
    if (options.clean && r.cleaned !== false) { waiting.delete(real(dir)); save(); await leave(people, request); }
    let after = null;
    if (options.verify) {
      const o = await begin('repositories', { action: 'verify', target: r.repo_root, args: { push: options.push, merged: { branches: [r.branch], commits: r.commits_list, files: r.files } } })
        .catch((err) => ({ result: { by: 'nobody', push: options.push, problem: { code: err.code, message: err.message } } }));
      after = o.job ? { by: 'box', push: options.push, job: o.job.id, cmd: o.job.detail.cmd } : o.result;
    }
    return { ...r, after };
  }

  function wait(dir, w) { waiting.set(real(dir), { path: real(dir), since: box.now(), resolving: false, merging: false, ...w }); save(); }

  /** The turn of an agent whose merge waits ended: merge, wait on, or say why not. */
  async function look(w) {
    if (looking.has(w.path)) { again.add(w.path); return; } // a turn ended while the one before was looked at: once more after it
    looking.add(w.path);
    const over = (reason, message, st = {}) => {
      if (waiting.get(w.path) !== w) return;
      box.told({ type: 'worktree.merge_failed', session_id: w.session, request_id: w.request.id, data: { worktree: nameOf(w.path), branch: st.branch || w.branch, into: st.base || w.base, reason, files: (st.conflict_files || []).map((f) => ({ root: 'session', path: f })), message } });
      waiting.delete(w.path);
      save();
    };
    try {
      if (box.now() - w.since > WAITS_MS) { over('expired', 'nothing was committed in time'); return; }
      const st = await git(['status', w.path]).catch(() => null);
      if (waiting.get(w.path) !== w) return; // somebody gave up meanwhile
      if (w.merging && (!st || !(st.ahead > 0))) { // it had merged before the core fell
        const last = (await git(['repo-status', w.repo]).catch(() => ({}))).last_merge;
        if (last && last.branch === w.branch) {
          box.told({ type: 'worktree.merged', session_id: w.session, request_id: w.request.id, data: { worktree: nameOf(w.path), branch: w.branch, into: w.base, commit: last.post_sha } });
          waiting.delete(w.path);
          save();
          return;
        }
      }
      if (!st) { over('error', 'the worktree cannot be read'); return; }
      if (st.dirty) return; // a question, a test that failed: a later turn
      if (!(st.ahead > 0)) { over('nothing', `${st.branch} has no commits ahead of ${st.base}`, st); return; }
      if (st.landed_upstream) { over('landed', `${st.branch} is in ${st.base_upstream} already: pull ${st.base}`, st); return; }
      if (st.main_dirty) { over('base_dirty', `${st.base} has uncommitted changes`, st); return; }
      if (!st.can_merge) {
        if (w.resolving || st.merge_block) { over(st.merge_block ? 'error' : 'conflict', st.merge_block ? `${st.branch} cannot be merged here` : `${st.branch} still conflicts with ${st.base}`, st); return; }
        w.resolving = true;
        save();
        await box.people.say(w.session, words().resolve(st.base), w.request, 'resolve');
        box.changed('worktrees');
        return;
      }
      w.merging = true;
      save();
      await merge(w.path, w.options, { request: w.request, begin: box.beginFor(w.request), session: w.session });
      box.crash('merged');
      waiting.delete(w.path);
      save();
    } catch (err) { over('error', err.message); } finally {
      looking.delete(w.path);
      box.changed('worktrees');
      if (again.delete(w.path) && waiting.get(w.path) === w) look(w);
    }
  }

  /** `then`: also merge what will be committed. */
  async function commit(target, { session, then = null }, { request }) {
    const dir = await find(target);
    const who = chosen(within(dir), session) || refuse(409, 'no_agent_here', 'no agent works in this worktree');
    const st = await git(['status', dir]);
    if (then) wait(dir, { session: who.session, request, options: flags(then), branch: st.branch, base: st.base, repo: st.repo_root });
    try { await box.people.say(who.session, words().commit(true), request, 'commit'); } catch (err) {
      if (then && err.code !== 'outcome_unknown') { waiting.delete(real(dir)); save(); }
      throw err;
    }
    return { agent: shown(who), waiting: waits(dir) };
  }

  const tidying = new Map();
  /** A worktree nobody is in, nobody comes back to and with nothing in it goes; any other stays. True when it is gone. */
  function tidy(dir) {
    if (tidying.has(dir)) return tidying.get(dir);
    const p = (async () => {
      if (around(dir).length) return false;
      if (!fs.existsSync(dir)) return true;
      const st = await git(['status', dir]).catch(() => null);
      if (!st || !st.managed || st.outside || !st.empty || st.base_missing || around(dir).length) return false;
      await git(['remove', dir]);
      return true;
    })().finally(() => tidying.delete(dir));
    tidying.set(dir, p);
    return p;
  }

  return {
    async read() { return { worktrees: (await list()).map(view) }; },
    views: {
      /** Where they are. */
      place: async () => ({ root: (await git(['scan'])).root }),
      status: async (q) => status(await find(q.get('worktree') || '')),
      /** Those that are merged or idle for that many days, with nothing in them that would be lost. */
      old: async (q) => { const days = q.get('days'); if (days && !/^\d{1,4}$/.test(days)) refuse(400, 'bad_request', 'days is a number'); return git(['cleanup', ...(days ? ['--days', days] : [])], { env: seen(box) }); },
      diff: async (q) => { const f = q.get('file'); return git(['diff', await find(q.get('worktree') || ''), ...(f ? ['--file', f] : [])]); },
    },
    actions: {
      async create(target, { base, branch }) { return view(await git(['create', place(target), ...(base ? ['--base', String(base)] : []), ...(branch ? ['--branch', String(branch)] : [])], { ms: 60000 })); },
      /** One that another program made: its base is written down, and in the folder of the worktrees (`place`) it is like one of the box. `onto`: nobody
       * worked in it yet, and it begins at this branch. */
      async adopt(target, { base, onto }) { const w = await git(['adopt', place(target), ...(base ? ['--base', String(base)] : []), ...(onto ? ['--onto', String(onto)] : [])], { ms: 60000 }); box.changed('worktrees'); return view(w); },
      commit,
      /** Asks the agent to bring the base in and resolve what does not fit. */
      async resolve(target, { session }, { request }) {
        const dir = await find(target);
        const who = chosen(within(dir), session) || refuse(409, 'no_agent_here', 'no agent works in this worktree');
        await box.people.say(who.session, words().resolve((await git(['status', dir])).base), request, 'resolve');
        return { agent: shown(who) };
      },
      async cancel_merge(target) { const had = waiting.delete(real(await find(target))); if (had) save(); return { cancelled: had }; },
      merge: async (target, args, more) => merge(await find(target), flags(args), more),
      sync: async (target, { rebase }) => git(['sync', await find(target), ...(rebase === true ? ['--rebase'] : [])], { ms: 180000 }),
      async remove(target, { force }, { request, again }) {
        const dir = await find(target);
        const people = around(dir);
        let r;
        if (await Promise.resolve(tidying.get(dir)).catch(() => false)) return { ok: true, path: dir }; // its last agent just left, and the box is removing it already
        try { r = await git(['remove', dir, ...(force === true ? ['--force'] : [])]); } catch (err) { if (!again || err.code !== 'not_a_worktree') throw err; r = { ok: true, path: dir }; }
        waiting.delete(real(dir));
        save();
        await leave(people, request);
        return r;
      },
      async tidy(target) { return { removed: await tidy(await find(target)) }; },
    },
    list,
    merge,
    waits,
    heard(e) {
      if (!e.session_id) return;
      for (const w of [...waiting.values()].filter((x) => x.session === e.session_id)) {
        if (e.type === 'session.closed') {
          waiting.delete(w.path);
          save();
          box.told({ type: 'worktree.merge_failed', session_id: w.session, request_id: w.request.id, data: { worktree: nameOf(w.path), branch: w.branch, into: w.base, reason: 'closed', files: [], message: 'its agent was closed' } });
        } else if (e.type === 'session.turn_ended') look(w);
      }
      if (e.type === 'session.closed' && e.data.session.worktree) find(e.data.session.worktree.id).then(tidy).catch(() => {});
      if (/^session\.(opened|closed|turn_ended)$/.test(e.type) && (e.data.session.worktree || waiting.size)) box.changed('worktrees');
    },
    /** What ended while the core was away. */
    async start() {
      await box.people.known();
      for (const w of [...waiting.values()]) {
        const who = box.people.list().find((p) => p.session === w.session);
        if (!who) this.heard({ type: 'session.closed', session_id: w.session, data: { session: {} } });
        else if (who.state === 'idle') look(w);
      }
    },
  };
};
