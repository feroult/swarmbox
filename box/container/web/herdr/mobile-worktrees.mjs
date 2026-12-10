// The mobile API's worktree screen (contracts/m-v1 1.9, capabilities worktrees.detail and worktrees.push): the detail and the
// unified diff of a worktree, and the push of its repository's main checkout, sync with the base and remove. They run what the
// Studio's /api/worktrees/* routes run (routes-worktrees.mjs: swarmbox-worktree status|diff|sync|remove, the push job of
// worktree-ops.mjs), in the contract's shapes; the hub's snapshot, which the journal follows, carries what changed. Only
// mobile-commands.mjs calls this, after its own gates; commands come signed, audited, as merge does.
import { execFile } from 'node:child_process';

import { AuthError } from './mobile-auth.mjs';
import { folderId, isoTime } from './mobile-dto.mjs';
import { normRealPath } from './repo-discovery.mjs';
import { mergeWorktreeByPath } from './routes-worktrees.mjs';
import { gitOperationInProgress } from './worktree-ops.mjs';

export const DETAIL_COMMITS = 50;
export const DETAIL_FILES = 100;
const CONFLICT_FILES = 100;
const PUSH_OUTPUT = 4096;
const SHA = /^[0-9a-f]{7,40}$/;
const FILE_STATUS = { A: 'added', M: 'modified', D: 'deleted', R: 'renamed', C: 'copied', T: 'type_changed' };
const MERGE_BLOCKS = new Set(['base_missing', 'detached_head', 'base_checked_out_elsewhere']);
const ROUTE = /^\/worktrees\/([^/]+)(?:\/(diff|push|sync|remove|commit|resolve|queued-merge))?$/;

const str = (v) => (typeof v === 'string' ? v : '');
const count = (v) => (Number.isInteger(v) && v >= 0 ? v : 0);
const orNull = (v) => (typeof v === 'string' && v ? v : null);
const keyOf = (p) => String(p || '').replace(/\/+$/, '') || String(p || '');

function homeRelative(p, home = process.env.HOME || '') {
  if (home && p === home) return '~';
  if (home && p.startsWith(`${home}/`)) return `~${p.slice(home.length)}`;
  return p;
}

/** An error answer with the contract's details (AuthError carries none): what the app words a refusal with. */
export class Refusal extends AuthError {
  constructor(status, code, message, details) {
    super(status, code, message);
    this.details = details;
  }
}

/** A failed swarmbox-worktree call as a refusal: its own code when the contract names it, else `fallback`. */
function refusal(err, codes, fallback, status = 409) {
  const code = err && typeof err.code === 'string' && codes.includes(err.code) ? err.code : fallback;
  const message = (err && err.data && typeof err.data.msg === 'string' && err.data.msg) || (err && err.message) || fallback.replace(/_/g, ' ');
  const d = (err && err.data) || {};
  let details;
  if (code === 'dirty_worktree' && Number.isInteger(d.uncommitted_count)) details = { uncommitted_count: d.uncommitted_count };
  if (code === 'operation_in_progress' && typeof d.operation === 'string') details = { operation: d.operation };
  return new Refusal(status, code, message, details);
}

/** The push job of a repository status the way the Studio shows it (public/app/worktrees.js shownPushJob), in the contract's shape. */
export function pushJobView(job, rs, { repoName = '', now = Date.now() } = {}) {
  if (!job || job.kind !== 'push') return null;
  const head = str(rs && rs.head);
  if (job.state === 'push_failed' && ((job.head_start && head && head !== job.head_start) || (rs && rs.upstream && rs.ahead_origin === 0))) return null;
  if (job.state === 'pushed' && ((rs && rs.ahead_origin > 0) || (job.head && head && head !== job.head))) return null;
  if (!['pushing', 'pushed', 'push_failed'].includes(job.state)) return null;
  const startedS = Math.floor(Number(job.started_at || now) / 1000);
  const slug = String(repoName || 'repo').replace(/[^A-Za-z0-9._-]+/g, '-').slice(0, 80) || 'repo';
  const output = str(job.output);
  return {
    job_id: `push_${slug}_${startedS}`,
    state: job.state,
    phase: job.phase === 'hook' ? 'hook' : 'send',
    hook: orNull(job.hook),
    branch: str(job.branch) || str(rs && rs.branch) || 'HEAD',
    upstream: orNull(job.upstream),
    started_at: isoTime(Number(job.started_at || now)),
    finished_at: job.finished_at ? isoTime(Number(job.finished_at)) : null,
    elapsed_ms: Math.max(0, Number(job.finished_at || now) - Number(job.started_at || now)),
    output: output.length > PUSH_OUTPUT ? output.slice(output.length - PUSH_OUTPUT) : output,
    error: job.state === 'push_failed' ? str(job.error) || 'push failed' : null,
    commits: job.state === 'pushed' && Number.isInteger(job.commits) && job.commits >= 0 ? job.commits : null,
  };
}

/** swarmbox-worktree status (with the longer lists) and the repository status as the contract's worktree-detail. */
export function worktreeDetail(id, st, rs, job, { now = Date.now(), home } = {}) {
  const block = st.merge_block && MERGE_BLOCKS.has(st.merge_block.code) ? st.merge_block.code : null;
  const nowIso = isoTime(now);
  const main = rs || {};
  return {
    worktree_id: id,
    folder_id: folderId(`repo:${st.repo_root}`),
    path: homeRelative(str(st.path), home),
    branch: orNull(st.branch),
    base: str(st.base) || 'main',
    head: SHA.test(str(st.head)) ? st.head : '0000000',
    ahead: count(st.ahead),
    behind: count(st.behind),
    uncommitted: count(st.uncommitted_count),
    can_merge: st.can_merge === true,
    merge_block: block,
    landed: st.landed === true,
    conflict_files: (Array.isArray(st.conflict_files) ? st.conflict_files : []).map(String).filter(Boolean).slice(0, CONFLICT_FILES),
    commits: (Array.isArray(st.commits) ? st.commits : [])
      .filter((c) => c && SHA.test(str(c.sha)))
      .slice(0, DETAIL_COMMITS)
      .map((c) => ({
        sha: c.sha,
        subject: str(c.subject),
        author: str(c.author),
        time: Number.isInteger(c.time) ? isoTime(c.time * 1000) : nowIso,
      })),
    diffstat: {
      files: count(st.diff_stat && st.diff_stat.files),
      insertions: count(st.diff_stat && st.diff_stat.insertions),
      deletions: count(st.diff_stat && st.diff_stat.deletions),
    },
    files: (Array.isArray(st.files) ? st.files : [])
      .filter((f) => f && str(f.path))
      .slice(0, DETAIL_FILES)
      .map((f) => ({ path: f.path, status: FILE_STATUS[str(f.status)[0]] || 'modified', added: count(f.added), deleted: count(f.deleted) })),
    main: {
      branch: orNull(rs ? main.branch : st.main_branch),
      uncommitted: count(rs ? main.uncommitted_count : st.main_uncommitted_count),
      upstream: orNull(rs ? main.upstream : st.main_upstream),
      ahead: count(rs ? main.ahead_origin : st.main_ahead_origin),
      behind: count(rs ? main.behind_origin : st.main_behind_origin),
      push: pushJobView(job, rs || { head: '', upstream: st.main_upstream, ahead_origin: count(st.main_ahead_origin) }, { repoName: st.repo_name, now }),
    },
  };
}

function hasOrigin(repoRoot) {
  return new Promise((resolve) => {
    execFile('git', ['-C', repoRoot, 'remote', 'get-url', 'origin'], { timeout: 5000 }, (err, out) => resolve(!err && Boolean(String(out).trim())));
  });
}

/** Shared push preconditions and start for POST /worktrees/{id}/push and POST /repos/{repo}/main (action: push). */
export async function startRepoPush(key, { hub, repoName = '', now = Date.now() }) {
  let rs = null;
  if (!hub.isPushing(key)) rs = await hub.refreshRepoStatus(key).catch(() => null);
  if (hub.isPushing(key)) throw new AuthError(409, 'push_running', 'a push of this repository is already running');
  if (rs && count(rs.uncommitted_count) > 0) {
    throw new AuthError(409, 'dirty_base', `the main checkout has ${rs.uncommitted_count} uncommitted change(s); commit or stash first`);
  }
  if (rs && !rs.branch) throw new AuthError(409, 'detached_head', 'the main checkout is on a detached HEAD');
  if (rs && !rs.upstream && !(await hasOrigin(key))) {
    throw new AuthError(409, 'no_remote', 'no upstream branch or origin remote configured');
  }
  const job = hub.startPush(key);
  return pushJobView(job, rs, { repoName: repoName || (rs && rs.repo_name) || '', now });
}

/**
 * GET /worktrees/{id}, GET /worktrees/{id}/diff, POST /worktrees/{id}/push|sync|remove|commit|resolve,
 * DELETE /worktrees/{id}/queued-merge; false for any other route.
 * `helpers` are mobile-commands.mjs's: signed, auditOrFail, ack, jsonObject, only.
 */
export async function handleMobileWorktree(req, url, method, pathname, { m, ctx, send, envelope, helpers }) {
  const match = ROUTE.exec(pathname);
  if (!match) return false;
  const action = match[2] || 'detail';
  const reads = action === 'detail' || action === 'diff';
  const expectedMethod = reads ? 'GET' : action === 'queued-merge' ? 'DELETE' : 'POST';
  if (method !== expectedMethod) return false;
  const { signed, auditOrFail, ack, jsonObject, only } = helpers;
  try {
    let who = null;
    let body = {};
    if (reads) m.auth.authenticate(req, 'read');
    else {
      const s = await signed('agents.manage');
      who = s.who;
      body = jsonObject(s.raw);
    }
    let id;
    try {
      id = decodeURIComponent(match[1]);
    } catch (_) {
      throw new AuthError(404, 'no_such_worktree', 'no such worktree');
    }
    const runWt = ctx.runWt;
    const hub = ctx.worktreeHub;
    if (typeof runWt !== 'function' || !hub) throw new AuthError(503, 'unavailable', 'this box has no worktrees', { retryable: true });

    // The worktree: one the snapshot holds (no tab uses it), else any the box made (a live tab or a parked session uses it).
    const raw = ctx.hub.buildSnapshot();
    let wt = (Array.isArray(raw.worktrees) ? raw.worktrees : []).find((w) => w && w.id === id);
    if (!wt) {
      try {
        const list = await runWt(['list']);
        if (Array.isArray(list)) wt = list.find((w) => w && w.id === id);
      } catch (_) {}
    }
    if (!wt || !wt.path) throw new AuthError(404, 'no_such_worktree', `no worktree ${id}`);
    const wtPath = wt.path;
    // after a change: the repository's status and the worktree list afresh, then one snapshot, which the journal reads
    const settle = async (repoRoot) => {
      if (repoRoot) await hub.refreshRepoStatus(repoRoot).catch(() => {});
      try {
        const list = await runWt(['list']);
        if (Array.isArray(list)) hub.setCachedWorktrees(list);
      } catch (_) {}
      ctx.hub.broadcast(ctx.hub.buildSnapshot({ type: 'snapshot' }));
    };

    if (action === 'detail') {
      let st;
      try {
        st = await runWt(['status', wtPath, '--commits', String(DETAIL_COMMITS), '--files', String(DETAIL_FILES)]);
      } catch (err) {
        throw new AuthError(404, 'no_such_worktree', `no worktree ${id}`);
      }
      const key = keyOf(st.repo_root || wt.repo_root);
      const rs = await hub.refreshRepoStatus(key).catch(() => null);
      const job = hub.verifyJobs.get(key) || null;
      return send(200, { ...envelope(), ...worktreeDetail(id, st, rs, job, { now: m.now() }) });
    }

    if (action === 'diff') {
      const file = url.searchParams.get('file');
      if (file !== null && (!file || file.length > 4096 || file.startsWith('/') || file.split('/').includes('..') || file.includes('\0'))) {
        throw new AuthError(400, 'bad_request', 'file is a path inside the worktree');
      }
      let d;
      try {
        d = await runWt(['diff', wtPath, ...(file ? ['--file', file] : [])]);
      } catch (err) {
        if (err && err.code === 'base_missing') throw refusal(err, ['base_missing'], 'base_missing');
        throw new AuthError(404, 'no_such_worktree', `no worktree ${id}`);
      }
      return send(200, {
        ...envelope(),
        worktree_id: id,
        base: str(d.base) || str(wt.base) || 'main',
        branch: orNull(d.branch),
        file: file || null,
        text: str(d.diff),
        truncated: d.truncated === true,
      });
    }

    if (action === 'push') {
      if (!only(body, [])) throw new AuthError(400, 'bad_body', 'push takes no body');
      const key = keyOf(wt.repo_root);
      if (!key) throw new AuthError(404, 'no_such_worktree', `no repository for worktree ${id}`);
      auditOrFail('mobile.worktree.push', { device_id: who.deviceId, worktree_id: id, repo: key });
      const job = await startRepoPush(key, { hub, repoName: wt.repo_name, now: m.now() });
      return send(200, { ...envelope(), ok: true, job });
    }

    if (action === 'commit') {
      if (!only(body, ['then_merge'])) throw new AuthError(400, 'bad_body', 'commit takes {} or {then_merge: {squash?, clean?}}');
      let thenMerge = null;
      if (body.then_merge !== undefined) {
        if (!body.then_merge || typeof body.then_merge !== 'object' || Array.isArray(body.then_merge)
          || !only(body.then_merge, ['squash', 'clean'])
          || (body.then_merge.squash !== undefined && typeof body.then_merge.squash !== 'boolean')
          || (body.then_merge.clean !== undefined && typeof body.then_merge.clean !== 'boolean')) {
          throw new AuthError(400, 'bad_body', 'then_merge takes {squash?: boolean, clean?: boolean}');
        }
        thenMerge = body.then_merge;
      }
      const term = hub.findWorktreeAgentTerminal(wtPath, ctx.hc.listSnapshot());
      if (!term) throw new AuthError(409, 'no_worktree_agent', 'no live agent tab in this worktree; open one first');
      const op = await gitOperationInProgress(wtPath);
      if (op) throw new Refusal(409, 'operation_in_progress', `a ${op} is in progress in the worktree; finish or abort it first`, { operation: op });
      let st;
      try {
        st = await runWt(['status', wtPath]);
      } catch (_) {
        throw new AuthError(404, 'no_such_worktree', `no worktree ${id}`);
      }
      if (!st.dirty && count(st.uncommitted_count) === 0) {
        throw new AuthError(409, 'nothing_to_commit', 'no uncommitted changes to commit in this worktree');
      }
      auditOrFail('mobile.worktree.commit', {
        device_id: who.deviceId,
        worktree_id: id,
        agent_id: term.address,
        path: wtPath,
        then_merge: Boolean(thenMerge),
        squash: Boolean(thenMerge && thenMerge.squash),
        clean: Boolean(thenMerge && thenMerge.clean),
      });
      const runMerge = thenMerge
        ? () => mergeWorktreeByPath(
            wtPath,
            { squash: Boolean(thenMerge.squash), clean: Boolean(thenMerge.clean), tid: term.address, terminal: term },
            ctx,
          )
        : null;
      const { queued } = await hub.askWorktreeCommit(term.address, { wtPath, thenMerge: Boolean(thenMerge), runMerge });
      return send(200, { ...envelope(), ok: true, agent_id: term.address, queued, goal_id: null });
    }

    if (action === 'resolve') {
      if (!only(body, [])) throw new AuthError(400, 'bad_body', 'resolve takes {}');
      const term = hub.findWorktreeAgentTerminal(wtPath, ctx.hc.listSnapshot());
      if (!term) throw new AuthError(409, 'no_worktree_agent', 'no live agent tab in this worktree; open one first');
      const op = await gitOperationInProgress(wtPath);
      if (op) throw new Refusal(409, 'operation_in_progress', `a ${op} is in progress in the worktree; finish or abort it first`, { operation: op });
      let st;
      try {
        st = await runWt(['status', wtPath]);
      } catch (_) {
        throw new AuthError(404, 'no_such_worktree', `no worktree ${id}`);
      }
      if (st.dirty || count(st.uncommitted_count) > 0) {
        throw new Refusal(409, 'dirty_worktree', 'worktree has uncommitted changes; commit or stash them first', {
          uncommitted_count: count(st.uncommitted_count),
        });
      }
      const conflicts = Array.isArray(st.conflict_files) ? st.conflict_files.filter(Boolean) : [];
      if (st.can_merge !== false || conflicts.length === 0) {
        throw new AuthError(409, 'nothing_to_resolve', 'this worktree has no conflict with its base');
      }
      const base = str(st.base) || str(wt.base) || 'main';
      auditOrFail('mobile.worktree.resolve', {
        device_id: who.deviceId,
        worktree_id: id,
        agent_id: term.address,
        path: wtPath,
        base,
      });
      const { queued } = await hub.askWorktreeResolve(term.address, base);
      return send(200, { ...envelope(), ok: true, agent_id: term.address, queued, goal_id: null });
    }

    if (action === 'queued-merge') {
      if (!only(body, [])) throw new AuthError(400, 'bad_body', 'queued-merge takes no body');
      auditOrFail('mobile.worktree.cancel_queued_merge', { device_id: who.deviceId, worktree_id: id, path: wtPath });
      hub.cancelQueuedMergeForWorktree(wtPath, ctx.hc.listSnapshot());
      return send(200, { ...envelope(), ok: true, agent_id: null, queued: false, goal_id: null });
    }

    if (action === 'sync') {
      if (!only(body, ['rebase']) || (body.rebase !== undefined && typeof body.rebase !== 'boolean')) {
        throw new AuthError(400, 'bad_body', 'sync takes {} or {rebase: boolean}');
      }
      const mode = body.rebase ? 'rebase' : 'merge';
      auditOrFail('mobile.worktree.sync', { device_id: who.deviceId, worktree_id: id, path: wtPath, mode });
      try {
        const r = await runWt(['sync', wtPath, ...(body.rebase ? ['--rebase'] : [])]);
        await settle(wt.repo_root);
        return send(200, {
          ...envelope(), ok: true, synced: true, conflict: false, mode, files: [], ahead: count(r && r.ahead), behind: count(r && r.behind), message: null,
        });
      } catch (err) {
        if (!err || err.code !== 'sync_conflict') throw refusal(err, ['dirty_worktree', 'operation_in_progress', 'base_missing'], 'sync_failed');
        // aborted: the worktree is as it was, so its counts are the ones before
        const st = await runWt(['status', wtPath]).catch(() => null);
        const files = Array.isArray(err.data && err.data.conflict_files) ? err.data.conflict_files.map(String).filter(Boolean) : [];
        return send(200, {
          ...envelope(),
          ok: false,
          synced: false,
          conflict: true,
          mode,
          files: files.slice(0, CONFLICT_FILES),
          ahead: count(st ? st.ahead : wt.ahead),
          behind: count(st && st.behind),
          message: str(err.data && err.data.msg) || str(err.message) || 'sync conflict',
        });
      }
    }

    // remove
    if (!only(body, ['confirm', 'force']) || body.confirm !== true || (body.force !== undefined && typeof body.force !== 'boolean')) {
      throw new AuthError(400, 'bad_body', 'remove takes {confirm: true, force?: boolean}');
    }
    auditOrFail('mobile.worktree.remove', { device_id: who.deviceId, worktree_id: id, path: wtPath, force: Boolean(body.force) });
    const wtReal = normRealPath(wtPath);
    let r;
    try {
      r = await runWt(['remove', wtPath, ...(body.force ? ['--force'] : [])]);
    } catch (err) {
      throw refusal(err, ['dirty_worktree', 'unmerged_commits', 'base_missing'], 'remove_failed');
    }
    // its tabs close and their session records go, as the Studio's remove does for the tab it was asked from
    const tabs = (ctx.hc.listSnapshot() || []).filter((t) => {
      const p = t && t.labels && t.labels['swarmbox.worktree'];
      return p && (p === wtPath || normRealPath(p) === wtReal);
    });
    hub.purgePinsForWorktree(wtPath, '');
    for (const t of tabs) {
      hub.purgePinsForWorktree(wtPath, (t.labels && t.labels['swarmbox.pin_id']) || '');
      await hub.closeTerminalCleanly(t.address);
    }
    hub.forgetCachedWorktree(wtPath, wtReal);
    await settle((r && r.repo_root) || wt.repo_root);
    return ack();
  } catch (err) {
    if (err instanceof Refusal && err.details) {
      return send(err.status, { error: { code: err.code, message: err.message, retryable: false, details: err.details }, ...envelope() });
    }
    throw err;
  }
}
