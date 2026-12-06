// The mobile API's repository writes (contracts/m-v1 1.10, capability repos.main): actions on a repository's main
// checkout (commit, verify, verify_and_push, push, fix_push, undo_merge) and merge all worktrees. They run what the
// Studio's /api/worktrees/main/action and /api/worktrees/merge-all run (worktree-ops.mjs), in the contract's shapes.
// Only mobile-commands.mjs calls this, after its own gates; commands come signed (agents.manage) and audited.
import { AuthError } from './mobile-auth.mjs';
import { folderId } from './mobile-dto.mjs';
import { Refusal, startRepoPush } from './mobile-worktrees.mjs';
import { gitOperationInProgress } from './worktree-ops.mjs';

const ROUTE = /^\/repos\/([^/]+)\/(main|merge-all)$/;
const MAIN_ACTIONS = new Set(['commit', 'verify', 'verify_and_push', 'push', 'fix_push', 'undo_merge']);
const MAX_MERGE_ALL_ENTRIES = 100;

const keyOf = (p) => String(p || '').replace(/\/+$/, '') || String(p || '');
const count = (v) => (Number.isInteger(v) && v >= 0 ? v : 0);

/** Resolve a repository's `folder_id` (snapshot.folders / worktree.folder_id) to its repo root path, or null. */
export async function resolveRepoRoot(repoId, ctx) {
  const seen = new Set();
  const check = (p) => {
    if (typeof p !== 'string' || !p) return null;
    const k = keyOf(p);
    if (!k || seen.has(k)) return null;
    seen.add(k);
    if (folderId(`repo:${k}`) === repoId || folderId(`repo:${p}`) === repoId) return k;
    return null;
  };
  const raw = ctx.hub.buildSnapshot();
  for (const k of Object.keys((raw && raw.repo_statuses) || {})) {
    const found = check(k);
    if (found) return found;
  }
  for (const t of Array.isArray(raw && raw.terminals) ? raw.terminals : []) {
    if (!t) continue;
    const found = check(t.repo && t.repo.root) || check(t.labels && t.labels['swarmbox.repo']);
    if (found) return found;
  }
  for (const w of Array.isArray(raw && raw.worktrees) ? raw.worktrees : []) {
    const found = check(w && w.repo_root);
    if (found) return found;
  }
  if (typeof ctx.runWt === 'function') {
    try {
      const list = await ctx.runWt(['list']);
      for (const w of Array.isArray(list) ? list : []) {
        const found = check(w && w.repo_root);
        if (found) return found;
      }
    } catch (_) {}
  }
  return null;
}

/**
 * POST /repos/{repo}/main and POST /repos/{repo}/merge-all; false for any other route.
 * `helpers` are mobile-commands.mjs's: signed, auditOrFail, ack, jsonObject, only.
 */
export async function handleMobileRepo(req, url, method, pathname, { m, ctx, send, envelope, helpers }) {
  const match = ROUTE.exec(pathname);
  if (!match || method !== 'POST') return false;
  const action = match[2];
  const { signed, auditOrFail, ack, jsonObject, only } = helpers;
  try {
    const { who, raw } = await signed('agents.manage');
    const body = jsonObject(raw);
    let repoId;
    try {
      repoId = decodeURIComponent(match[1]);
    } catch (_) {
      throw new AuthError(404, 'no_such_repo', 'no such repository');
    }
    const hub = ctx.worktreeHub;
    if (typeof ctx.runWt !== 'function' || !hub) {
      throw new AuthError(503, 'unavailable', 'this box has no worktrees', { retryable: true });
    }

    if (action === 'main') {
      if (!only(body, ['action', 'confirm']) || typeof body.action !== 'string' || !MAIN_ACTIONS.has(body.action)) {
        throw new AuthError(400, 'bad_body', 'main takes {action: commit|verify|verify_and_push|push|fix_push|undo_merge, confirm?: true}');
      }
      if (body.action === 'undo_merge' && body.confirm !== true) {
        throw new AuthError(400, 'confirm_required', 'confirm: true is required to undo the last merge');
      }
      if (body.confirm !== undefined && body.confirm !== true) {
        throw new AuthError(400, 'bad_body', 'confirm must be true');
      }
      const key = await resolveRepoRoot(repoId, ctx);
      if (!key) throw new AuthError(404, 'no_such_repo', `no repository ${repoId}`);
      auditOrFail('mobile.repo.main', { device_id: who.deviceId, folder_id: repoId, repo: key, action: body.action });

      if (body.action === 'commit') {
        const op = await gitOperationInProgress(key);
        if (op) throw new Refusal(409, 'operation_in_progress', `a ${op} is in progress on main; finish or abort it first`, { operation: op });
        try {
          await hub.askMainCommit(key);
        } catch (err) {
          throw new AuthError(409, (err && err.code) || 'no_main_agent', (err && err.message) || 'no active agent terminal on main');
        }
        return ack();
      }

      if (body.action === 'verify' || body.action === 'verify_and_push') {
        await hub.refreshRepoStatus(key).catch(() => {});
        await hub.runHybridVerifyAndPush(key, { mergedBranches: [], push: body.action === 'verify_and_push' });
        return ack();
      }

      if (body.action === 'push') {
        const job = await startRepoPush(key, { hub, now: m.now() });
        return send(200, { ...envelope(), ok: true, job });
      }

      if (body.action === 'fix_push') {
        try {
          await hub.askMainFixPush(key);
        } catch (err) {
          throw new AuthError(409, (err && err.code) || 'fix_push_failed', (err && err.message) || 'cannot fix push');
        }
        return ack();
      }

      // undo_merge
      const op = await gitOperationInProgress(key);
      if (op) throw new Refusal(409, 'operation_in_progress', `a ${op} is in progress on main; finish or abort it first`, { operation: op });
      try {
        await hub.undoMainMerge(key);
      } catch (err) {
        const mapped = err && err.code === 'undo_unavailable'
          ? 'nothing_to_undo'
          : err && err.code === 'dirty_base'
            ? 'dirty_base'
            : 'undo_merge_failed';
        throw new AuthError(409, mapped, (err && err.message) || 'cannot undo merge');
      }
      return ack();
    }

    // merge-all
    if (!only(body, ['confirm', 'squash', 'clean'])
      || (body.squash !== undefined && typeof body.squash !== 'boolean')
      || (body.clean !== undefined && typeof body.clean !== 'boolean')) {
      throw new AuthError(400, 'bad_body', 'merge-all takes {confirm: true, squash?: boolean, clean?: boolean}');
    }
    if (body.confirm !== true) {
      throw new AuthError(400, 'confirm_required', 'confirm: true is required to merge all worktrees');
    }
    const key = await resolveRepoRoot(repoId, ctx);
    if (!key) throw new AuthError(404, 'no_such_repo', `no repository ${repoId}`);
    const op = await gitOperationInProgress(key);
    if (op) throw new Refusal(409, 'operation_in_progress', `a ${op} is in progress on main; finish or abort it first`, { operation: op });
    const rs = await hub.refreshRepoStatus(key).catch(() => null);
    if (rs && count(rs.uncommitted_count) > 0) {
      throw new AuthError(409, 'dirty_base', `the main checkout has ${rs.uncommitted_count} uncommitted change(s); commit or stash first`);
    }
    auditOrFail('mobile.repo.merge_all', {
      device_id: who.deviceId,
      folder_id: repoId,
      repo: key,
      squash: Boolean(body.squash),
      clean: Boolean(body.clean),
    });
    const out = await hub.mergeAllWorktrees(key, {
      squash: Boolean(body.squash),
      clean: Boolean(body.clean),
    });
    const merged = out.merged.slice(0, MAX_MERGE_ALL_ENTRIES).map((e) => ({
      worktree_id: e.worktree_id,
      branch: e.branch,
      reason: null,
      message: null,
    }));
    const queued = out.queued.slice(0, MAX_MERGE_ALL_ENTRIES);
    const refused = out.refused.slice(0, MAX_MERGE_ALL_ENTRIES);
    return send(200, { ...envelope(), ok: true, merged, queued, refused });
  } catch (err) {
    if (err instanceof Refusal && err.details) {
      return send(err.status, { error: { code: err.code, message: err.message, retryable: false, details: err.details }, ...envelope() });
    }
    throw err;
  }
}
