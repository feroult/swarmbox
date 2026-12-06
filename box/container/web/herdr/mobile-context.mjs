// The mobile API's repository context (contracts/m-v1 1.14, capability repos.context; 04-contracts.md §4.11): the sysop's
// orientation digest of a repository (sysop.autocontext), read and written again. They read and run what the Studio's
// /api/sysop/context and /api/sysop/context/rewrite read and run (sysop-store.mjs), in the contract's shapes:
//   GET  /repos/{repo}/context           repo-context  scope read
//   POST /repos/{repo}/context/rewrite   ack (202)     scope goal, signed, audited; the sysop writes it in the background
// {repo} is the repository's folder_id (snapshot.folders). The digest is keyed as the sysop keys it: the first 16 hex of the
// SHA-1 of the repository's Git common folder (digest.py repo_of), so a repository and its worktrees share one.
// Only mobile-commands.mjs calls this, after its own gates.
import { createHash } from 'node:crypto';
import { execFile } from 'node:child_process';
import fs from 'node:fs';

import { SYSOP_BIN, readContextRepos, readContextText, runCommandEnv } from './hc-client.mjs';
import { AuthError } from './mobile-auth.mjs';
import { isoTime } from './mobile-dto.mjs';
import { resolveRepoRoot } from './mobile-repos.mjs';

const ROUTE = /^\/repos\/([^/]+)\/context(\/rewrite)?$/;
export const CONTEXT_MAX_CHARS = 256 * 1024;
const ERROR_MAX = 500;
const REWRITE_TIMEOUT_MS = 180_000;
const GIT_TIMEOUT_MS = 5000;

/** The sysop's digest key of the Git repository at `root` (digest.py repo_of), or null when it is none. */
export function contextKeyOf(root) {
  return new Promise((resolve) => {
    execFile(
      'git',
      ['-C', root, 'rev-parse', '--path-format=absolute', '--git-common-dir'],
      { timeout: GIT_TIMEOUT_MS, env: { ...process.env, GIT_OPTIONAL_LOCKS: '0', GIT_TERMINAL_PROMPT: '0' } },
      (err, stdout) => {
        const common = err ? '' : String(stdout || '').trim();
        if (!common) return resolve(null);
        let real = common;
        try {
          real = fs.realpathSync(common);
        } catch (_) {}
        resolve(createHash('sha1').update(real, 'utf8').digest('hex').slice(0, 16));
      },
    );
  });
}

/** The repository `repoId` names: its root and its digest key, or the contract's refusal. */
async function repositoryOf(rawId, ctx) {
  let repoId;
  try {
    repoId = decodeURIComponent(rawId);
  } catch (_) {
    throw new AuthError(404, 'no_such_repo', 'no such repository');
  }
  const root = await resolveRepoRoot(repoId, ctx);
  if (!root) throw new AuthError(404, 'no_such_repo', `no repository ${repoId}`);
  const key = await contextKeyOf(root);
  if (!key) throw new AuthError(404, 'no_context', 'that folder is not a Git repository with a commit');
  return { repoId, root, key };
}

/** The contract's repo-context of the digest `key` (readContextRepos, readContextText), or null when the sysop has none. */
export function repoContextOf({ repoId, root, key }, { now = Date.now() } = {}) {
  const entry = readContextRepos().find((r) => r.key === key);
  if (!entry) return null;
  const got = readContextText({ key });
  const raw = got && typeof got.text === 'string' ? got.text : null;
  const text = raw === null ? null : raw.slice(0, CONTEXT_MAX_CHARS);
  const at = entry.at > 0 ? entry.at : 0;
  const failed = entry.state === 'failed' && entry.call;
  const base = typeof entry.base === 'string' && /^[0-9a-f]{4,40}$/.test(entry.base) ? entry.base : null;
  return {
    repo: repoId,
    name: entry.repo || root.split('/').filter(Boolean).pop() || 'repo',
    state: entry.state,
    text,
    truncated: raw !== null && raw.length > text.length,
    written_at: at ? isoTime(at) : null,
    age_sec: at ? Math.max(0, Math.floor((now - at) / 1000)) : null,
    base_commit: at ? base : null,
    error: failed ? (entry.call.error || 'the sysop could not write it').slice(0, ERROR_MAX) : null,
  };
}

/**
 * GET /repos/{repo}/context and POST /repos/{repo}/context/rewrite; false for any other route.
 * `helpers` are mobile-commands.mjs's: signed, auditOrFail, ack, jsonObject, only.
 */
export async function handleMobileContext(req, method, pathname, { m, ctx, send, envelope, helpers }) {
  const match = ROUTE.exec(pathname);
  if (!match) return false;
  const rewrite = Boolean(match[2]);
  if (method !== (rewrite ? 'POST' : 'GET')) return false;

  if (!rewrite) {
    m.auth.authenticate(req, 'read');
    const repo = await repositoryOf(match[1], ctx);
    const out = repoContextOf(repo, { now: m.now() });
    if (!out) throw new AuthError(404, 'no_context', 'the sysop has written no context for this repository yet');
    return send(200, { ...envelope(), ...out });
  }

  const { signed, auditOrFail, ack, jsonObject, only } = helpers;
  const { who, raw } = await signed('goal');
  const body = jsonObject(raw);
  if (!only(body, [])) throw new AuthError(400, 'bad_body', 'rewrite takes an empty object');
  const repo = await repositoryOf(match[1], ctx);
  auditOrFail('mobile.repo.context_rewrite', { device_id: who.deviceId, folder_id: repo.repoId, repo: repo.root });
  // The sysop's context --force, as the Studio's Rewrite runs it, in the background: the folder's context turns to
  // writing on the event stream as the sysop starts, and to ready (or failed) when it ends.
  const env = { ...process.env, SWARMBOX_SYSOP_CONTEXT_TAB: '' };
  runCommandEnv(SYSOP_BIN, ['context', '--force', repo.root], env, REWRITE_TIMEOUT_MS).then(() => {
    try {
      ctx.hub.broadcast(ctx.hub.buildSnapshot({ type: 'sysop' }));
    } catch (_) {}
  });
  return ack(null, 202);
}
