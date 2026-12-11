// Resident worktree state, repository status polling, collision detection, and hybrid verify/push hub.

import { execFile } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import {
  detectTerminalAgent,
  isHiddenTerminal,
  normalizeAgentName,
  readPins,
  readWorktreePrefs,
  terminalCwd,
  writePins,
} from './hc-client.mjs';
import { buildCommitPrompt, buildFixPushPrompt, buildResolveConflictPrompt, buildVerifyHandoffPrompt } from './agent-language.mjs';
import { enrichTerminalsWithRepo, normRealPath, resolveGitRepoInfo, stackParts } from './repo-discovery.mjs';

const IN_PROGRESS_OPS = [
  ['rebase-merge', 'rebase'],
  ['rebase-apply', 'rebase'],
  ['MERGE_HEAD', 'merge'],
  ['CHERRY_PICK_HEAD', 'cherry-pick'],
  ['REVERT_HEAD', 'revert'],
  ['BISECT_LOG', 'bisect'],
];

/** The git operation stopped half-way in `cwd` ('rebase', 'merge', 'cherry-pick', 'revert', 'bisect'), or ''. */
export function gitOperationInProgress(cwd) {
  if (!cwd) return Promise.resolve('');
  const args = ['-C', cwd, 'rev-parse'];
  for (const [name] of IN_PROGRESS_OPS) args.push('--git-path', name);
  return new Promise((resolve) => {
    execFile('git', args, { timeout: 5000 }, (err, out) => {
      if (err) return resolve('');
      const lines = String(out || '').split(/\r?\n/);
      for (let i = 0; i < IN_PROGRESS_OPS.length && i < lines.length; i += 1) {
        const p = lines[i].trim();
        if (!p) continue;
        const abs = path.isAbsolute(p) ? p : path.join(cwd, p);
        if (fs.existsSync(abs)) return resolve(IN_PROGRESS_OPS[i][1]);
      }
      return resolve('');
    });
  });
}

// A Commit & merge whose agent never ends a clean turn is forgotten after this long.
const QUEUED_MERGE_TTL_MS = 60 * 60 * 1000;

// The hook may run a whole test suite: swarmbox-worktree gives `push --stream` 900s; wait a little past that.
const PUSH_TIMEOUT_MS = 910000;
const PUSH_LOG_MAX = 64 * 1024;
// git's own lines once the hook has passed and the transfer starts (hook output comes before any of them)
const GIT_SEND_LINE = /^(Enumerating objects|Counting objects|Delta compression|Compressing objects|Writing objects|Total \d|To \S|Everything up-to-date|remote: | ! \[)/m;
const HOOK_LINE = /^swarmbox: running the pre-push hook (.+)$/;

export function createWorktreeHub({ hc, runWt, eventClients, broadcast, buildSnapshot, typePrompt }) {
  let cachedWorktrees = [];
  let wtRefreshing = false;
  let repoStatusRefreshing = false;
  const repoStatuses = new Map();
  const verifyJobs = new Map();

  // Worktrees whose tab is being closed. Between the kill and the auto-clean decision the hc events broadcast
  // snapshots in which the worktree has no live terminal; without this hold it shows as pending for a moment and
  // the sidebar flickers (the pending pill appears and goes). Keys are real paths taken while the folder exists.
  const closingWorktrees = new Set();

  // Drop a worktree that was just removed from the cached list, so no snapshot sent before the next `list` refresh
  // reports it as pending. Pass the real path too when it was taken before the folder went away.
  function forgetCachedWorktree(...paths) {
    const gone = new Set();
    for (const p of paths) {
      const raw = String(p || '').replace(/\/+$/, '');
      if (raw) { gone.add(raw); gone.add(normRealPath(raw)); }
    }
    if (gone.size === 0) return;
    cachedWorktrees = cachedWorktrees.filter((w) => {
      const wp = String((w && w.path) || '').replace(/\/+$/, '');
      return !gone.has(wp) && !gone.has(normRealPath(wp));
    });
  }

  function formatMainAgent(term) {
    if (!term) return null;
    return {
      address: term.address,
      title: (term.labels && term.labels['swarmbox.title']) || term.name || 'main',
    };
  }

  function findMainAgentTerminal(repoRoot, rawTerminals) {
    const targetReal = normRealPath(repoRoot);
    if (!targetReal) return null;
    for (const t of rawTerminals || []) {
      if (!t || isHiddenTerminal(t)) continue;
      if (t.state && t.state !== 'live') continue;
      const lbls = t.labels || {};
      if (lbls['swarmbox.worktree']) continue;
      const lblAgent = String(lbls['swarmbox.agent'] || '').toLowerCase().trim();
      const detected = detectTerminalAgent(t);
      const hasAgent = Boolean(detected) || Boolean(normalizeAgentName(lblAgent));
      if (!hasAgent) continue;

      const cwd = terminalCwd(t);
      if (cwd) {
        const info = resolveGitRepoInfo(cwd);
        if (info) {
          if (info.is_worktree) continue;
          if (normRealPath(info.root) === targetReal) return t;
          continue;
        }
      }
      const lblRepo = lbls['swarmbox.repo'] ? normRealPath(String(lbls['swarmbox.repo'])) : '';
      if (lblRepo && lblRepo === targetReal) return t;
      const cwdReal = normRealPath(cwd);
      if (cwdReal && (cwdReal === targetReal || cwdReal.startsWith(targetReal + path.sep))) {
        return t;
      }
    }
    return null;
  }

  function findWorktreeTerminals(wtPath, rawTerminals) {
    const wtReal = normRealPath(wtPath);
    if (!wtReal) return [];
    const out = [];
    for (const t of rawTerminals || []) {
      if (!t || isHiddenTerminal(t)) continue;
      if (t.state && t.state !== 'live') continue;
      const lbls = t.labels || {};
      const p = lbls['swarmbox.worktree'] || terminalCwd(t);
      if (!p) continue;
      const rp = normRealPath(p);
      if (rp === wtReal || rp.startsWith(wtReal + path.sep)) out.push(t);
    }
    return out;
  }

  function findWorktreeAgentTerminal(wtPath, rawTerminals) {
    for (const t of findWorktreeTerminals(wtPath, rawTerminals)) {
      const lbls = t.labels || {};
      const lblAgent = String(lbls['swarmbox.agent'] || '').toLowerCase().trim();
      const detected = detectTerminalAgent(t);
      if (Boolean(detected) || Boolean(normalizeAgentName(lblAgent))) return t;
    }
    return null;
  }

  function buildRepoStatusesSnapshot(rawTerminals) {
    const repo_statuses = {};
    for (const [k, st] of repoStatuses.entries()) {
      const mainTerm = findMainAgentTerminal(k, rawTerminals);
      repo_statuses[k] = {
        ...st,
        verify_job: verifyJobs.get(k) || null,
        main_agent: formatMainAgent(mainTerm),
      };
    }
    return repo_statuses;
  }

  async function refreshRepoStatus(repoRoot, opts = {}) {
    if (!repoRoot) return null;
    const rawKey = String(repoRoot).replace(/\/+$/, '') || String(repoRoot);
    try {
      const st = await runWt(['repo-status', rawKey]);
      if (!st || typeof st !== 'object') return null;
      const key = (st.repo_root && String(st.repo_root).replace(/\/+$/, '')) || rawKey;
      const prev = repoStatuses.get(key);
      const mainTerm = findMainAgentTerminal(key, hc.listSnapshot());
      const merged = {
        ...st,
        verify_job: verifyJobs.get(key) || verifyJobs.get(rawKey) || null,
        main_agent: formatMainAgent(mainTerm),
      };
      repoStatuses.set(key, merged);
      if (eventClients.size > 0 && JSON.stringify(prev || null) !== JSON.stringify(merged)) {
        broadcast(buildSnapshot({ type: 'snapshot' }));
      }
      return merged;
    } catch (err) {
      if (opts.throwOnError) throw err;
      return null;
    }
  }

  // A fetch of a repository's remote while someone looks at it (the git popovers read repo-status every 4 seconds): in the
  // background and at most one a minute, so that "behind origin" and "already in origin" are true without a fetch on every read.
  // A fetch that brought something refreshes the status (and the open popover with it).
  const FETCH_EVERY_MS = 60000;
  const lastFetch = new Map();
  function fetchSoon(repoRoot) {
    const key = String(repoRoot || '').replace(/\/+$/, '');
    if (!key) return null;
    const last = lastFetch.get(key);
    if (last && Date.now() - last < FETCH_EVERY_MS) return null;
    lastFetch.set(key, Date.now());
    return runWt(['fetch', key], 45000)
      .then((r) => (r && r.changed ? refreshRepoStatus(key) : null))
      .catch(() => null);
  }

  // Main brought up to its upstream (fetch, then fast-forward only): what lands a branch already merged there by a pull request
  async function pullMain(repoRoot) {
    const key = String(repoRoot || '').replace(/\/+$/, '') || String(repoRoot || '');
    const r = await runWt(['pull', key], 60000);
    lastFetch.set(key, Date.now());
    await refreshRepoStatus(key).catch(() => {});
    refreshPendingWorktrees();
    broadcast(buildSnapshot({ type: 'snapshot' }));
    return r || {};
  }

  // A repository no tab, pin or worktree names any more leaves both maps (a long session opens and closes many), unless a check
  // or a push still runs for it: that job ends in place and goes at the first refresh after it. True when something went.
  function dropUnseenRepos(seen) {
    const running = (k) => {
      const j = verifyJobs.get(k);
      return Boolean(j && (j.state === 'running' || j.state === 'pushing'));
    };
    let dropped = false;
    for (const k of [...repoStatuses.keys()]) {
      if (!seen.has(k) && !running(k)) { repoStatuses.delete(k); dropped = true; }
    }
    for (const k of [...lastFetch.keys()]) {
      if (!seen.has(k)) lastFetch.delete(k);
    }
    for (const k of [...verifyJobs.keys()]) {
      if (!seen.has(k) && !running(k)) verifyJobs.delete(k);
    }
    return dropped;
  }

  function refreshAllRepoStatuses(rawTerminals, pins) {
    if (repoStatusRefreshing) return;
    const roots = new Set();
    const enriched = enrichTerminalsWithRepo(rawTerminals || []);
    for (const t of enriched) {
      const r = (t.repo && t.repo.root) || (t.labels && t.labels['swarmbox.repo']) || '';
      if (r) roots.add(String(r).replace(/\/+$/, '') || String(r));
    }
    for (const pin of pins || []) {
      const r = (pin && pin.worktree && pin.worktree.repo) || '';
      if (r) {
        roots.add(String(r).replace(/\/+$/, '') || String(r));
      } else if (pin && pin.cwd) {
        const info = resolveGitRepoInfo(pin.cwd);
        if (info && info.root) roots.add(String(info.root).replace(/\/+$/, '') || String(info.root));
      }
    }
    for (const w of cachedWorktrees || []) {
      if (w && w.repo_root) roots.add(String(w.repo_root).replace(/\/+$/, '') || String(w.repo_root));
    }
    if (roots.size === 0) {
      if (dropUnseenRepos(roots) && eventClients.size > 0) broadcast(buildSnapshot({ type: 'snapshot' }));
      return;
    }

    repoStatusRefreshing = true;
    Promise.allSettled(
      Array.from(roots).map(async (root) => {
        const st = await runWt(['repo-status', root]);
        if (!st || typeof st !== 'object') return null;
        const key = (st.repo_root && String(st.repo_root).replace(/\/+$/, '')) || root;
        const prev = repoStatuses.get(key);
        const mainTerm = findMainAgentTerminal(key, hc.listSnapshot());
        const merged = {
          ...st,
          verify_job: verifyJobs.get(key) || verifyJobs.get(root) || null,
          main_agent: formatMainAgent(mainTerm),
        };
        repoStatuses.set(key, merged);
        return { key, changed: JSON.stringify(prev || null) !== JSON.stringify(merged) };
      })
    )
      .then((results) => {
        const seen = new Set(roots);
        let changed = false;
        for (const r of results) {
          if (r.status !== 'fulfilled' || !r.value) continue;
          seen.add(r.value.key);
          if (r.value.changed) changed = true;
        }
        if (dropUnseenRepos(seen)) changed = true;
        if (changed && eventClients.size > 0) {
          broadcast(buildSnapshot({ type: 'snapshot' }));
        }
      })
      .finally(() => {
        repoStatusRefreshing = false;
      });
  }

  async function runHybridVerifyAndPush(repoRoot, context = {}) {
    const shouldPush = context.push !== undefined ? Boolean(context.push) : true;
    const rawKey = String(repoRoot || '').replace(/\/+$/, '') || String(repoRoot || '');
    const rawTerminals = hc.listSnapshot();
    const mainTerm = findMainAgentTerminal(rawKey, rawTerminals);
    let repoSt = repoStatuses.get(rawKey) || null;
    if (!repoSt && !context.verifyCmd && rawKey) {
      repoSt = await refreshRepoStatus(rawKey).catch(() => null);
    }
    const key = (repoSt && repoSt.repo_root && String(repoSt.repo_root).replace(/\/+$/, '')) || rawKey;
    const verifyCmd = String(context.verifyCmd || (repoSt && repoSt.verify_cmd) || '').trim();
    const base = String(context.base || (repoSt && repoSt.branch) || 'main').trim() || 'main';

    if (mainTerm) {
      const prompt = buildVerifyHandoffPrompt({ ...context, base, push: shouldPush }, verifyCmd);
      await typePrompt(mainTerm.address, prompt);
      return {
        mode: 'agent',
        push: shouldPush,
        terminal: mainTerm.address,
        title: (mainTerm.labels && mainTerm.labels['swarmbox.title']) || mainTerm.name || 'main',
      };
    }

    if (verifyCmd) {
      const job = {
        state: 'running',
        cmd: verifyCmd,
        push: shouldPush,
        started_at: Date.now(),
        finished_at: null,
        exit_code: null,
        output: '',
        error: null,
        merged_branches: Array.isArray(context.mergedBranches) ? [...context.mergedBranches] : [],
      };
      verifyJobs.set(key, job);
      if (repoSt) {
        repoStatuses.set(key, { ...repoSt, verify_job: job });
      }
      broadcast(buildSnapshot({ type: 'snapshot' }));

      Promise.resolve()
        .then(async () => {
          let verifyRes = null;
          try {
            verifyRes = await runWt(['verify', key], 190000);
          } catch (err) {
            const d = (err && err.data) || {};
            verifyJobs.set(key, {
              ...job,
              state: 'failed',
              finished_at: Date.now(),
              exit_code: d.exit_code != null ? d.exit_code : 1,
              output: d.output || err.message || '',
              error: err.message || 'verification failed',
            });
            return;
          }

          if (verifyRes && verifyRes.ok === true) {
            if (!shouldPush) {
              verifyJobs.set(key, {
                ...job,
                state: 'passed',
                finished_at: Date.now(),
                exit_code: verifyRes.exit_code != null ? verifyRes.exit_code : 0,
                output: verifyRes.output || '',
                error: null,
              });
              return;
            }
            try {
              await runWt(['push', key, '--stream'], PUSH_TIMEOUT_MS);
              verifyJobs.set(key, {
                ...job,
                state: 'pushed',
                finished_at: Date.now(),
                exit_code: verifyRes.exit_code != null ? verifyRes.exit_code : 0,
                output: verifyRes.output || '',
                error: null,
              });
            } catch (pushErr) {
              verifyJobs.set(key, {
                ...job,
                state: 'passed',
                finished_at: Date.now(),
                exit_code: verifyRes.exit_code != null ? verifyRes.exit_code : 0,
                output: verifyRes.output || '',
                error: pushErr.message || 'push failed',
              });
            }
          } else {
            verifyJobs.set(key, {
              ...job,
              state: 'failed',
              finished_at: Date.now(),
              exit_code: (verifyRes && verifyRes.exit_code != null) ? verifyRes.exit_code : 1,
              output: (verifyRes && verifyRes.output) || '',
              error: (verifyRes && (verifyRes.msg || verifyRes.error)) || 'verification failed',
            });
          }
        })
        .finally(async () => {
          await refreshRepoStatus(key).catch(() => {});
          broadcast(buildSnapshot({ type: 'snapshot' }));
        });

      return { mode: 'backend_verify', push: shouldPush, cmd: verifyCmd, state: 'running' };
    }

    return {
      mode: 'manual_push',
      push: shouldPush,
      // the Studio words it (worktrees.handoff_manual_push / _verify): a code and its parameters, never a sentence
      code: 'no_verifier',
    };
  }

  function refreshPendingWorktrees() {
    if (wtRefreshing) return;
    wtRefreshing = true;
    runWt(['list'])
      .then((list) => {
        if (Array.isArray(list)) {
          const prev = JSON.stringify(cachedWorktrees);
          cachedWorktrees = list;
          if (JSON.stringify(cachedWorktrees) !== prev && eventClients.size > 0) {
            broadcast(buildSnapshot({ type: 'worktrees' }));
          }
        }
      })
      .catch(() => {})
      .finally(() => {
        wtRefreshing = false;
      });
  }

  function purgePinsForWorktree(wtPath, pinId = '') {
    let wtReal = wtPath || '';
    if (wtReal) {
      try { wtReal = fs.realpathSync(wtReal); } catch (_) {}
    }
    const curPins = readPins();
    const kept = curPins.filter((p) => {
      if (!p) return false;
      if (pinId && p.id === pinId) return false;
      if (wtReal) {
        const pPaths = [p.cwd, p.worktree && p.worktree.path].filter(Boolean);
        for (const pp of pPaths) {
          let rp = pp;
          try { rp = fs.realpathSync(pp); } catch (_) {}
          if (rp === wtReal || pp === wtPath) return false;
        }
      }
      return true;
    });
    if (kept.length !== curPins.length) writePins(kept);
  }

  // Commit & merge: a worktree tab asked to commit, merged into its base by the box once that agent ends a turn with
  // the worktree clean. A conflict asks the agent once to merge the base and resolve it, and the merge waits again.
  const queuedMerges = new Map(); // terminal -> { path, run, armedAt, resolveAsked, busy }

  function notify(kind, message) {
    broadcast({ type: 'toast', kind, message });
  }

  function queueMergeAfterCommit(tid, wtPath, run) {
    if (!tid || !wtPath || typeof run !== 'function') return;
    queuedMerges.set(tid, { path: wtPath, run, armedAt: Date.now(), resolveAsked: false, busy: false });
  }

  function cancelQueuedMerge(tid) {
    return queuedMerges.delete(tid);
  }

  function cancelQueuedMergeForWorktree(wtPath, rawTerminals) {
    const wtReal = normRealPath(wtPath);
    let cancelled = false;
    for (const t of findWorktreeTerminals(wtPath, rawTerminals)) {
      if (queuedMerges.delete(t.address)) cancelled = true;
    }
    if (wtReal) {
      for (const [tid, q] of [...queuedMerges.entries()]) {
        if (q && q.path && (q.path === wtPath || normRealPath(q.path) === wtReal)) {
          queuedMerges.delete(tid);
          cancelled = true;
        }
      }
    }
    return cancelled;
  }

  function isMergeQueued(tid) {
    const q = queuedMerges.get(tid);
    if (!q) return false;
    if (Date.now() - q.armedAt > QUEUED_MERGE_TTL_MS) { queuedMerges.delete(tid); return false; }
    return true;
  }

  function isWorktreeMergeQueued(wtPath, rawTerminals) {
    for (const t of findWorktreeTerminals(wtPath, rawTerminals)) {
      if (isMergeQueued(t.address)) return true;
    }
    const wtReal = normRealPath(wtPath);
    if (wtReal) {
      for (const [tid, q] of [...queuedMerges.entries()]) {
        if (q && q.path && (q.path === wtPath || normRealPath(q.path) === wtReal) && isMergeQueued(tid)) return true;
      }
    }
    return false;
  }

  async function askWorktreeCommit(tid, { wtPath = '', thenMerge = false, runMerge = null } = {}) {
    let queued = false;
    if (thenMerge && wtPath && typeof runMerge === 'function') {
      queueMergeAfterCommit(tid, wtPath, runMerge);
      queued = true;
    }
    const result = await typePrompt(tid, buildCommitPrompt('worktree'));
    return { result, queued: queued || isMergeQueued(tid) };
  }

  async function askWorktreeResolve(tid, base = 'main') {
    const result = await typePrompt(tid, buildResolveConflictPrompt(base));
    return { result, queued: isMergeQueued(tid) };
  }

  async function askMainCommit(repoRoot) {
    const key = String(repoRoot || '').replace(/\/+$/, '') || String(repoRoot || '');
    const mainTerm = findMainAgentTerminal(key, hc.listSnapshot());
    if (!mainTerm) {
      throw Object.assign(new Error('no active agent terminal on main for this repository'), { code: 'no_main_agent' });
    }
    const result = await typePrompt(mainTerm.address, buildCommitPrompt('main'));
    return { terminal: mainTerm.address, result };
  }

  async function askMainFixPush(repoRoot) {
    const key = String(repoRoot || '').replace(/\/+$/, '') || String(repoRoot || '');
    const job = verifyJobs.get(key);
    const mainTerm = findMainAgentTerminal(key, hc.listSnapshot());
    if (!job || job.kind !== 'push' || job.state !== 'push_failed') {
      throw Object.assign(new Error('no refused push to fix for this repository'), { code: 'no_failed_push' });
    }
    if (!mainTerm) {
      throw Object.assign(new Error('no active agent terminal on main for this repository'), { code: 'no_main_agent' });
    }
    const prompt = buildFixPushPrompt({ branch: job.branch, reason: job.error, hook: job.phase === 'hook' ? job.hook : '' });
    const result = await typePrompt(mainTerm.address, prompt);
    return { terminal: mainTerm.address, result };
  }

  async function undoMainMerge(repoRoot) {
    const key = String(repoRoot || '').replace(/\/+$/, '') || String(repoRoot || '');
    const r = await runWt(['undo-merge', key]);
    const curJob = verifyJobs.get(key);
    if (curJob && curJob.state === 'failed') verifyJobs.delete(key);
    const rKey = (r && r.repo_root && String(r.repo_root).replace(/\/+$/, '')) || '';
    if (rKey && verifyJobs.get(rKey) && verifyJobs.get(rKey).state === 'failed') {
      verifyJobs.delete(rKey);
    }
    await refreshRepoStatus(key).catch(() => {});
    broadcast(buildSnapshot({ type: 'snapshot' }));
    return r || {};
  }

  async function mergeAllWorktrees(repoRoot, { squash = false, clean = false, verify = false, push = false } = {}) {
    const repoReal = normRealPath(repoRoot);
    const rawList = await runWt(['list', repoRoot]);
    const list = Array.isArray(rawList) ? rawList : [];

    const liveTerms = hc.listSnapshot();
    const termByWtPath = new Map();
    for (const t of liveTerms) {
      const p = (t.labels && t.labels['swarmbox.worktree']) || terminalCwd(t);
      if (p) {
        const rp = normRealPath(p);
        if (!termByWtPath.has(rp)) termByWtPath.set(rp, []);
        termByWtPath.get(rp).push(t);
      }
    }

    const candidates = [];
    const queued = [];
    const refused = [];
    for (const w of list) {
      if (!w || !w.path) continue;
      if (w.repo_root && normRealPath(w.repo_root) !== repoReal) continue;
      const wtId = String(w.id || '');
      const branch = String(w.branch || '') || 'HEAD';
      if (isWorktreeMergeQueued(w.path, liveTerms)) {
        queued.push({ worktree_id: wtId, branch, reason: 'waits_for_commit', message: null });
        continue;
      }
      if (w.dirty || (Number.isInteger(w.uncommitted_count) && w.uncommitted_count > 0)) {
        const n = Number.isInteger(w.uncommitted_count) ? w.uncommitted_count : 0;
        refused.push({
          worktree_id: wtId,
          branch,
          reason: 'uncommitted',
          message: n > 0 ? `${n} uncommitted ${n === 1 ? 'file' : 'files'}` : null,
        });
        continue;
      }
      if (!(Number(w.ahead) > 0)) {
        refused.push({ worktree_id: wtId, branch, reason: 'nothing_to_merge', message: null });
        continue;
      }
      if (w.landed_upstream) {
        // merged upstream (a pull request): merging it here would fork main from its upstream; pulling main lands it
        refused.push({ worktree_id: wtId, branch, reason: 'blocked', message: `already in ${w.base_upstream || 'origin'}: pull ${w.base || 'main'}` });
        continue;
      }
      if (!w.can_merge) {
        const conflicts = Array.isArray(w.conflict_files) ? w.conflict_files.map(String).filter(Boolean) : [];
        const msg = (w.merge_block && typeof w.merge_block.msg === 'string' && w.merge_block.msg.trim())
          || (conflicts.length > 0 ? `CONFLICT in ${conflicts.join(', ')}` : null);
        refused.push({ worktree_id: wtId, branch, reason: 'blocked', message: msg });
        continue;
      }
      candidates.push(w);
    }

    const merged = [];
    const failed = [];
    const mergedBranches = [];
    const commitsSummary = [];
    const filesSet = new Set();
    let stopped = false;

    for (const w of candidates) {
      const wtId = String(w.id || '');
      const branch = String(w.branch || '') || 'HEAD';
      if (stopped) {
        refused.push({ worktree_id: wtId, branch, reason: 'not_tried', message: null });
        continue;
      }
      const args = ['merge', w.path];
      if (squash) args.push('--squash');
      if (clean) args.push('--clean');
      try {
        const resMerge = await runWt(args);
        const mergedBranch = (resMerge && resMerge.branch) || branch;
        merged.push({ worktree_id: wtId, path: w.path, branch: mergedBranch, raw: resMerge });
        if (mergedBranch) mergedBranches.push(mergedBranch);
        if (resMerge && Array.isArray(resMerge.commits_list)) commitsSummary.push(...resMerge.commits_list);
        if (resMerge && Array.isArray(resMerge.files)) {
          for (const f of resMerge.files) filesSet.add(f);
        }
        if (clean && (!resMerge || resMerge.cleaned !== false)) {
          forgetCachedWorktree(w.path);
          const matchingTerms = termByWtPath.get(normRealPath(w.path)) || [];
          if (matchingTerms.length > 0) {
            for (const mt of matchingTerms) {
              const pinId = (mt.labels && mt.labels['swarmbox.pin_id']) || '';
              purgePinsForWorktree(w.path, pinId);
              await closeTerminalCleanly(mt.address);
            }
          } else {
            purgePinsForWorktree(w.path, '');
          }
        }
      } catch (err) {
        stopped = true;
        failed.push({ path: w.path, branch: w.branch, err });
        const conflicts = Array.isArray(err && err.data && err.data.conflict_files)
          ? err.data.conflict_files.map(String).filter(Boolean)
          : [];
        const msg = (conflicts.length > 0 ? `CONFLICT in ${conflicts.join(', ')}` : '')
          || (err && typeof err.message === 'string' && err.message.trim())
          || 'merge failed';
        refused.push({
          worktree_id: wtId,
          branch,
          reason: err && err.code === 'merge_conflict' ? 'conflict' : 'blocked',
          message: msg,
        });
      }
    }

    await refreshRepoStatus(repoRoot).catch(() => {});
    let handoff = null;
    if (merged.length > 0 && verify) {
      handoff = await runHybridVerifyAndPush(repoRoot, {
        mergedBranches,
        commitsSummary,
        files: Array.from(filesSet),
        push: Boolean(push),
      });
    }
    try {
      const fresh = await runWt(['list']);
      if (Array.isArray(fresh)) cachedWorktrees = fresh;
    } catch (_) {
      refreshPendingWorktrees();
    }
    broadcast(buildSnapshot({ type: 'snapshot' }));
    return { merged, failed, queued, refused, handoff };
  }

  async function onAgentTurnEnded(tid) {
    if (!isMergeQueued(tid)) return null;
    const q = queuedMerges.get(tid);
    if (q.busy) return null;
    q.busy = true;
    try {
      const st = await runWt(['status', q.path]).catch(() => null);
      if (!st) {
        queuedMerges.delete(tid);
        notify('error', 'Commit & merge stopped: the worktree status is unavailable');
        return 'failed';
      }
      const base = st.base || 'main';
      // Not committed yet (a question, a failing test): the merge waits for a later turn.
      if (st.dirty) return 'waiting';
      if (!(st.ahead > 0)) {
        queuedMerges.delete(tid);
        notify('error', `Commit & merge stopped: ${st.branch || 'the worktree'} has no commits ahead of ${base}`);
        return 'nothing';
      }
      if (!st.can_merge) {
        if (!q.resolveAsked) {
          q.resolveAsked = true;
          await typePrompt(tid, buildResolveConflictPrompt(base));
          notify('ok', `Conflict with ${base}: asked the agent to resolve it, then the merge runs`);
          return 'resolving';
        }
        queuedMerges.delete(tid);
        notify('error', `Commit & merge stopped: ${st.branch} still conflicts with ${base}`);
        return 'conflict';
      }
      if (st.landed_upstream) {
        queuedMerges.delete(tid);
        notify('error', `Commit & merge stopped: ${st.branch} is already in ${st.base_upstream}; pull ${base} instead`);
        return 'landed_upstream';
      }
      if (st.main_dirty) {
        queuedMerges.delete(tid);
        notify('error', `Commit & merge stopped: ${base} has uncommitted changes`);
        return 'main_dirty';
      }
      queuedMerges.delete(tid);
      try {
        await q.run();
      } catch (err) {
        notify('error', `Merge failed: ${(err && err.message) || 'unknown error'}`);
        return 'failed';
      }
      notify('ok', `Committed and merged ${st.branch} into ${base}`);
      return 'merged';
    } finally {
      q.busy = false;
    }
  }

  async function closeTerminalCleanly(tid) {
    if (!tid) return;
    queuedMerges.delete(tid);
    await hc.call('terminal.keep', { terminal: tid, keep: false }).catch(() => {});
    await hc.call('terminal.kill', { terminal: tid }).catch(() => {});
    hc.call('terminal.rm', { terminal: tid }).catch(() => {});
    hc.terminals.delete(tid);
  }

  function pendingWorktreesFor(terminals, pins) {
    const livePaths = new Set();
    for (const t of terminals || []) {
      const p = (t.labels && t.labels['swarmbox.worktree']) || terminalCwd(t);
      if (p) {
        try { livePaths.add(fs.realpathSync(p)); } catch (_) { livePaths.add(p); }
      }
    }
    const pinnedPaths = new Set();
    for (const pin of pins || []) {
      const p = (pin.worktree && pin.worktree.path) || pin.cwd;
      if (p) {
        try { pinnedPaths.add(fs.realpathSync(p)); } catch (_) { pinnedPaths.add(p); }
      }
    }
    return cachedWorktrees.filter((w) => {
      let rp = w.path;
      try { rp = fs.realpathSync(w.path); } catch (_) {}
      return !livePaths.has(rp) && !pinnedPaths.has(rp) && !closingWorktrees.has(rp) && !closingWorktrees.has(w.path);
    });
  }

  async function inspectWorkingTreeForCwd(targetCwd, terminals, excludeAddr = null) {
    const prefs = readWorktreePrefs();
    const empty = {
      cwd: targetCwd || '',
      is_git: false,
      repo_root: null,
      repo_name: null,
      branch: null,
      worktree_path: null,
      dirty: false,
      collision: null,
      repo_agents: [],
      prefs,
    };
    if (!targetCwd || !fs.existsSync(targetCwd)) return empty;
    let targetInfo;
    try {
      targetInfo = await runWt(['inspect', targetCwd]);
    } catch (_) {
      return empty;
    }
    if (!targetInfo || !targetInfo.is_git) return empty;
    const targetWt = targetInfo.worktree_path;
    const branch = targetInfo.branch || targetInfo.base || 'HEAD';
    // from the main checkout, agents in the repository's worktrees: the work there runs in parallel, so a new agent starts in a
    // worktree of its own by default (a worktree chosen as the place is where the person means to work)
    const repoReal = targetInfo.is_worktree ? '' : normRealPath(targetInfo.repo_root);
    const colliding = [];
    const elsewhere = [];
    for (const t of terminals || []) {
      if (excludeAddr && t.address === excludeAddr) continue;
      const agentKind = detectTerminalAgent(t);
      if (!agentKind) continue;
      const tCwd = terminalCwd(t);
      if (!tCwd) continue;
      let tReal = tCwd;
      try { tReal = fs.realpathSync(tCwd); } catch (_) {}
      const tab = {
        address: t.address,
        name: (t.labels && t.labels['swarmbox.title']) || t.name || t.address,
        agent: agentKind,
      };
      if (tReal === targetWt || tReal.startsWith(targetWt + path.sep)) {
        colliding.push(tab);
        continue;
      }
      if (!repoReal) continue;
      const lblRepo = t.labels && t.labels['swarmbox.repo'];
      const tRoot = lblRepo ? String(lblRepo) : ((resolveGitRepoInfo(tReal) || {}).root || '');
      if (tRoot && normRealPath(tRoot) === repoReal) elsewhere.push(tab);
    }
    const collision = colliding.length > 0 ? {
      repo_root: targetInfo.repo_root,
      repo_name: targetInfo.repo_name,
      branch,
      worktree_path: targetWt,
      dirty: Boolean(targetInfo.dirty),
      active_tabs: colliding,
    } : null;
    return {
      cwd: targetCwd,
      is_git: true,
      repo_root: targetInfo.repo_root,
      repo_name: targetInfo.repo_name,
      branch,
      worktree_path: targetWt,
      dirty: Boolean(targetInfo.dirty),
      collision,
      repo_agents: elsewhere,
      prefs,
      // the parts of this checkout with their own stack (mobile/): the New agent box of a repository group offers them
      parts: stackParts(targetWt),
    };
  }

  // ---- Push now: a job with phases (the pre-push hook, then the transfer) and the live output, kept in verifyJobs ----------------

  // A carriage return rewrites the line it ends (git's progress counters): keep only the last state of each line.
  function appendPushLog(log, chunk) {
    let out = log;
    for (const part of String(chunk).split(/(\r\n|\r|\n)/)) {
      if (part === '\n' || part === '\r\n') out += '\n';
      else if (part === '\r') out = out.slice(0, out.lastIndexOf('\n') + 1);
      else out += part;
    }
    return out.length > PUSH_LOG_MAX ? out.slice(out.length - PUSH_LOG_MAX) : out;
  }

  function isPushing(repoKey) {
    const j = verifyJobs.get(repoKey);
    return Boolean(j && j.kind === 'push' && j.state === 'pushing');
  }

  // Starts the push and returns its job at once; the job changes in place as the push runs and ends as pushed or push_failed.
  function startPush(repoKey) {
    const key = String(repoKey || '').replace(/\/+$/, '') || String(repoKey || '');
    const prev = verifyJobs.get(key);
    const st = repoStatuses.get(key) || null;
    const job = {
      kind: 'push',
      state: 'pushing',
      phase: 'send',
      hook: '',
      branch: (st && st.branch) || '',
      upstream: (st && st.upstream) || '',
      head_start: (st && st.head) || '',
      // a backend check that just passed: the result says checked and pushed
      verified: Boolean(prev && prev.state === 'passed'),
      started_at: Date.now(),
      hook_ms: null,
      finished_at: null,
      output: '',
      error: null,
      commits: null,
      // pushed, nothing sent: the upstream already had the branch (pushed from elsewhere while the local view of it was behind)
      up_to_date: false,
      from: '',
      head: '',
    };
    verifyJobs.set(key, job);
    if (st) repoStatuses.set(key, { ...st, verify_job: job });
    broadcast(buildSnapshot({ type: 'snapshot' }));

    const onStderr = (chunk) => {
      job.output = appendPushLog(job.output, chunk);
      if (!job.hook && job.output.length < 4096) {
        // swarmbox-worktree names the hook on the first line, before git runs it
        const m = HOOK_LINE.exec(job.output.split('\n', 1)[0]);
        if (m) {
          job.hook = m[1].trim();
          job.phase = 'hook';
          broadcast(buildSnapshot({ type: 'snapshot' }));
        }
      }
      if (job.phase === 'hook' && GIT_SEND_LINE.test(job.output.slice(job.output.indexOf('\n') + 1))) {
        job.phase = 'send';
        job.hook_ms = Date.now() - job.started_at;
        broadcast(buildSnapshot({ type: 'snapshot' }));
      }
    };

    job.done = Promise.resolve()
      .then(() => runWt(['push', key, '--stream'], PUSH_TIMEOUT_MS, { onStderr }))
      .then((r) => {
        Object.assign(job, {
          state: 'pushed',
          branch: (r && r.branch) || job.branch,
          upstream: (r && r.upstream) || job.upstream,
          hook: (r && r.hook) || job.hook,
          commits: r && r.commits != null ? r.commits : null,
          up_to_date: Boolean(r && r.up_to_date),
          from: (r && r.from) || '',
          head: (r && r.head) || '',
        });
        if (job.hook && job.hook_ms == null) job.hook_ms = Date.now() - job.started_at;
      })
      .catch((err) => {
        const d = (err && err.data) || {};
        Object.assign(job, {
          state: 'push_failed',
          error: err.message || 'push failed',
          code: err.code || 'push_failed',
          hook: d.hook || job.hook,
        });
        if (d.output && d.output.length > job.output.length) job.output = appendPushLog('', d.output);
      })
      .finally(async () => {
        job.finished_at = Date.now();
        await refreshRepoStatus(key).catch(() => {});
        broadcast(buildSnapshot({ type: 'snapshot' }));
      });
    Object.defineProperty(job, 'done', { enumerable: false });
    return job;
  }

  async function detectWorkingTreeCollision(targetCwd, terminals, excludeAddr = null) {
    const info = await inspectWorkingTreeForCwd(targetCwd, terminals, excludeAddr);
    return info.collision;
  }

  return {
    closingWorktrees,
    verifyJobs,
    startPush,
    isPushing,
    appendPushLog,
    setCachedWorktrees(list) {
      cachedWorktrees = Array.isArray(list) ? list : [];
      return cachedWorktrees;
    },
    getCachedWorktrees() {
      return cachedWorktrees;
    },
    forgetCachedWorktree,
    formatMainAgent,
    findMainAgentTerminal,
    findWorktreeTerminals,
    findWorktreeAgentTerminal,
    buildRepoStatusesSnapshot,
    refreshRepoStatus,
    refreshAllRepoStatuses,
    buildVerifyHandoffPrompt,
    buildCommitPrompt,
    buildResolveConflictPrompt,
    runHybridVerifyAndPush,
    refreshPendingWorktrees,
    purgePinsForWorktree,
    closeTerminalCleanly,
    queueMergeAfterCommit,
    cancelQueuedMerge,
    cancelQueuedMergeForWorktree,
    isMergeQueued,
    isWorktreeMergeQueued,
    askWorktreeCommit,
    askWorktreeResolve,
    askMainCommit,
    askMainFixPush,
    undoMainMerge,
    fetchSoon,
    pullMain,
    mergeAllWorktrees,
    onAgentTurnEnded,
    pendingWorktreesFor,
    inspectWorkingTreeForCwd,
    detectWorkingTreeCollision,
  };
}
