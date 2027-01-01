// The repositories of the box: the main checkout of each one, against where it came from. Merging every worktree that is ready, checking, pushing and
// pulling. An agent at work in the main checkout is asked to check and push; without one the box does it, as a job.
import { Refusal } from '../../api/refusal.mjs';
import { partsOf, projectsOf, repoOf } from '../repos.mjs';
import { prompts } from '../prompts.mjs';
import { gitOf } from './git.mjs';
import { refuse } from './programs.mjs';

const FETCH_MS = 60000;
const CHECK_MS = 190000;   // swarmbox-worktree stops the checks before
const PUSH_MS = 910000;    // a pre-push hook may run every test
const OUTPUT = 16 << 10;   // characters of a push kept with its job
const HOOK = /^swarmbox: running the pre-push hook (.+)$/m;
// git's own lines once the hook let it through: whatever the hook says comes before any of them
const SENDS = /^(Enumerating objects|Counting objects|Delta compression|Compressing objects|Writing objects|Total \d|To \S|Everything up-to-date|remote: | ! \[)/m;

/** What a program printed, as a terminal shows it: a carriage return writes over its line. */
export function written(had, chunk) {
  let out = had;
  for (const part of chunk.split(/(\r\n|\r|\n)/)) {
    if (part === '\n' || part === '\r\n') out += '\n';
    else if (part === '\r') out = out.slice(0, out.lastIndexOf('\n') + 1);
    else out += part;
  }
  return out.slice(-OUTPUT);
}

export default (box) => {
  const { git, place, shown, agents, onMain, within, chosen } = gitOf(box);
  const lane = (root) => `repositories ${root}`;
  const fetched = new Map();
  const jobOf = (root) => box.jobs().find((j) => j.target === root && j.kind.startsWith('repositories.')) || null;
  const words = () => prompts(box.settings);

  /** At most one fetch a minute, behind the answer: who looks then sees what is new without asking for it. */
  function fetchSoon(root) {
    if (box.now() - (fetched.get(root) || 0) < FETCH_MS) return;
    fetched.set(root, box.now());
    git(['fetch', root], { ms: 45000 }).then((r) => { if (r.changed) box.changed('repositories'); }, () => {});
  }

  async function status(target) {
    const st = await git(['repo-status', place(target)]);
    const who = chosen(onMain(st.repo_root));
    return { ...st, agent: who && shown(who), job: jobOf(st.repo_root) };
  }

  const push = (st, { tell, ...job }) => {
    const about = { phase: 'send', hook: '', hook_ms: null, branch: st.branch, upstream: st.upstream || '', head: st.head, checked: st.job?.kind === 'repositories.verify' && st.job.state === 'done' && st.job.detail.head === st.head, output: '' };
    const from = box.now();
    const said = (chunk) => {
      about.output = written(about.output, chunk);
      if (!about.hook) { const m = HOOK.exec(about.output); if (m) Object.assign(about, { hook: m[1].trim(), phase: 'hook' }); }
      if (about.phase === 'hook' && SENDS.test(about.output.slice(about.output.indexOf('\n') + 1))) Object.assign(about, { phase: 'send', hook_ms: box.now() - from });
      tell({ ...about });
    };
    tell({ ...about });
    return git(['push', st.repo_root, '--stream'], { ...job, ms: PUSH_MS, said }).then((r) => {
      if (about.hook && about.hook_ms === null) about.hook_ms = box.now() - from;
      tell({ ...about });
      return { commits: r.commits ?? null, up_to_date: Boolean(r.up_to_date), from: r.from || '', head: r.head || '', branch: r.branch || st.branch, upstream: r.upstream || about.upstream };
    }, (err) => {
      if ((err.fields?.output || '').length > about.output.length) tell({ ...about, output: err.fields.output.slice(-OUTPUT) });
      throw err;
    });
  };

  const actions = {
    /** Checks what was merged, and with `push` sends it: by the agent of the main checkout, else by the command the project says, else by a person. */
    async verify(target, { push: sends = false, merged = {} }, { request }) {
      const st = await status(target);
      if (st.agent) {
        await box.people.say(st.agent.session, words().verify({ base: st.branch || 'main', push: sends, cmd: st.verify_cmd, merged }), request, 'verify');
        return { by: 'agent', push: sends, agent: st.agent };
      }
      if (!st.verify_cmd) return { by: 'nobody', push: sends, problem: null };
      const about = { cmd: st.verify_cmd, push: sends, head: st.head, exit_code: null, output: '' };
      return {
        lane: lane(st.repo_root), target: st.repo_root, detail: about,
        async work({ tell, ...job }) {
          const r = await git(['verify', st.repo_root], { ...job, said: null, ms: CHECK_MS }).catch((err) => { tell({ ...about, exit_code: err.fields?.exit_code ?? 1, output: (err.fields?.output || '').slice(-OUTPUT) }); throw new Refusal('checks_failed', err.message, 409); });
          tell({ ...about, exit_code: r.exit_code ?? 0, output: (r.output || '').slice(-OUTPUT) });
          if (!sends) return { result: { pushed: false } };
          await git(['push', st.repo_root, '--stream'], { ...job, ms: PUSH_MS }).catch((err) => { throw new Refusal('push_failed', err.message, 409); });
          return { result: { pushed: true } };
        },
      };
    },
    async push(target) {
      const st = await status(target);
      return { lane: lane(st.repo_root), target: st.repo_root, work: async (job) => ({ result: await push(st, job) }) };
    },
    /** A push that was refused: the agent of the main checkout finds out why, and pushes again. */
    async fix_push(target, _, { request }) {
      const st = await status(target);
      const j = st.job;
      if (!j || j.kind !== 'repositories.push' || j.state !== 'failed') refuse(409, 'no_failed_push', 'no push of this repository was refused');
      if (!st.agent) refuse(409, 'no_main_agent', 'no agent works in the main checkout');
      await box.people.say(st.agent.session, words().fixPush({ branch: j.detail.branch || 'main', reason: j.problem.message, hook: j.detail.phase === 'hook' ? j.detail.hook : '' }), request, 'fix_push');
      return { agent: st.agent };
    },
    async commit(target, _, { request }) {
      const st = await status(target);
      if (!st.agent) refuse(409, 'no_main_agent', 'no agent works in the main checkout');
      await box.people.say(st.agent.session, words().commit(false), request, 'commit');
      return { agent: st.agent };
    },
    /** By fast-forward only: nothing to resolve. */
    async pull(target) { const root = place(target); const r = await git(['pull', root]); fetched.set(root, box.now()); return r; },
    undo_merge: (target) => git(['undo-merge', place(target)]),
    /** Every worktree that is ready, one after the other; it stops at the first that does not merge. `left`: the others, and why. */
    async merge_all(target, { squash = false, clean = false, verify = false, push: sends = false }, more) {
      const root = (await git(['repo-status', place(target)])).repo_root;
      const merged = [];
      const left = [];
      for (const w of await box.worktrees.list(root)) {
        const leave = (reason, message = '') => left.push({ path: w.path, branch: w.branch, reason, message });
        if (left.some((x) => x.reason === 'failed')) leave('not_tried');
        else if (box.worktrees.waits(w.path)) leave('waits_for_commit');
        else if (w.outside) leave('outside'); // somebody's own: merged by itself
        else if (w.dirty) leave('uncommitted');
        else if (!(w.ahead > 0)) leave('nothing_to_merge');
        else if (w.landed_upstream) leave('landed', `already in ${w.base_upstream}`);
        else if (!w.can_merge) leave('blocked', (w.merge_block && w.merge_block.msg) || (w.conflict_files || []).join(', '));
        else {
          try { merged.push({ path: w.path, ...await box.worktrees.merge(w.path, { squash, clean, verify: false, push: false }, more) }); } catch (err) { left.push({ path: w.path, branch: w.branch, reason: 'failed', message: err.message, ...err.fields }); }
        }
      }
      let after = null;
      if (merged.length && verify) {
        const all = { branches: merged.map((m) => m.branch), commits: merged.flatMap((m) => m.commits_list || []), files: [...new Set(merged.flatMap((m) => m.files || []))] };
        const o = await more.begin('repositories', { action: 'verify', target: root, args: { push: sends, merged: all } });
        after = o.job ? { by: 'box', push: sends, job: o.job.id, cmd: o.job.detail.cmd } : o.result;
      }
      return { merged, left, after };
    },
  };

  /** Who else is where a new agent would start: in the same checkout, or, from the main one, in the others of its repository. */
  async function check(q) {
    const dir = place(q.get('path') || box.home);
    const when = box.settings.get('worktrees.when');
    const st = await git(['inspect', dir]).catch(() => null);
    if (!st || !st.is_git) return { path: dir, repository: null, branch: null, worktree: null, dirty: false, here: [], beside: [], parts: [], when };
    const here = within(st.worktree_path);
    const beside = st.is_worktree ? [] : agents().filter((p) => !here.some((h) => h.session === p.session) && repoOf(p.path)?.root === st.repo_root);
    return {
      path: dir, repository: { root: st.repo_root, name: st.repo_name }, branch: st.branch || st.base || 'HEAD', worktree: st.worktree_path, dirty: Boolean(st.dirty),
      here: here.map(shown), beside: beside.map(shown), parts: partsOf(st.worktree_path), when,
    };
  }

  return {
    read: () => ({ repositories: projectsOf({ home: box.home, folders: box.liveFolders() }) }),
    views: { status: async (q) => { const st = await status(q.get('path') || ''); fetchSoon(st.repo_root); return st; }, check },
    actions,
  };
};
