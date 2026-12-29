// The repository a terminal is in, for the Studio's groups: read from git's files, never by running git (cached 2 s for each folder).

import fs from 'node:fs';
import path from 'node:path';
import { terminalCwd } from './hc-client.mjs';

export function normRealPath(p) {
  if (!p || typeof p !== 'string') return '';
  try { return fs.realpathSync(p); } catch (_) { return p.replace(/\/+$/, '') || '/'; }
}

// Fast, zero-subprocess Git repository resolver (cached 2s per cwd) so Web UI can group
// main-checkout and worktree agent tabs under their parent repository cleanly.
const repoInfoCache = new Map();
const REPO_CACHE_TTL_MS = 2000;

export function resolveGitRepoInfo(cwd) {
  if (!cwd || typeof cwd !== 'string' || !cwd.startsWith('/')) return null;
  const now = Date.now();
  const cached = repoInfoCache.get(cwd);
  if (cached && (now - cached.ts) < REPO_CACHE_TTL_MS) return cached.val;

  let result = null;
  try {
    let dir = cwd.replace(/\/+$/, '') || '/';
    for (let depth = 0; depth < 24; depth++) {
      const gitPath = path.join(dir, '.git');
      let st = null;
      try { st = fs.statSync(gitPath); } catch (_) {}
      if (st) {
        if (st.isDirectory()) {
          let branch = '';
          try {
            const head = fs.readFileSync(path.join(gitPath, 'HEAD'), 'utf8').trim();
            if (head.startsWith('ref: refs/heads/')) branch = head.slice('ref: refs/heads/'.length);
          } catch (_) {}
          result = { root: dir, name: path.basename(dir) || dir, branch, is_worktree: false };
        } else if (st.isFile()) {
          const raw = fs.readFileSync(gitPath, 'utf8').trim();
          const m = raw.match(/^gitdir:\s*(.+)$/i);
          if (m) {
            const gitDir = path.resolve(dir, m[1].trim());
            let branch = '';
            try {
              const head = fs.readFileSync(path.join(gitDir, 'HEAD'), 'utf8').trim();
              if (head.startsWith('ref: refs/heads/')) branch = head.slice('ref: refs/heads/'.length);
            } catch (_) {}
            let root = dir;
            try {
              const commonRaw = fs.readFileSync(path.join(gitDir, 'commondir'), 'utf8').trim();
              if (commonRaw) {
                const commonDir = path.resolve(gitDir, commonRaw);
                root = path.basename(commonDir) === '.git' ? path.dirname(commonDir) : commonDir;
              }
            } catch (_) {
              const idx = gitDir.indexOf(`${path.sep}.git${path.sep}worktrees${path.sep}`);
              if (idx > 0) root = gitDir.slice(0, idx);
            }
            result = { root, name: path.basename(root) || root, branch, is_worktree: true };
          }
        }
        break;
      }
      const parent = path.dirname(dir);
      if (parent === dir) break;
      dir = parent;
    }
  } catch (_) {}

  if (repoInfoCache.size > 128) repoInfoCache.clear();
  repoInfoCache.set(cwd, { ts: now, val: result });
  return result;
}

export function enrichTerminalsWithRepo(terminals) {
  return (terminals || []).map((t) => {
    const lbls = (t && t.labels) || {};
    if (lbls['swarmbox.repo']) {
      const root = String(lbls['swarmbox.repo']);
      return {
        ...t,
        repo: {
          root,
          name: path.basename(root) || root,
          branch: String(lbls['swarmbox.branch'] || ''),
          is_worktree: Boolean(lbls['swarmbox.worktree']),
        },
      };
    }
    const repo = resolveGitRepoInfo(terminalCwd(t));
    return repo ? { ...t, repo } : t;
  });
}
