// The last job of a repository (contracts/box-v1: `repositories`, `job`) as the pages draw it: a push (pushing, pushed, push_failed) or a check
// (running, passed, pushed, failed), with what it printed. Pure: tests/fast/test_studio_worktrees.mjs runs it under Node.

const PUSH = { running: 'pushing', done: 'pushed', failed: 'push_failed', stopped: 'push_failed' };

/** jobOf(rs) -> the job of a repository's status for a page, or null. */
export function jobOf(rs) {
  const j = rs && rs.job;
  if (!j) return null;
  const d = j.detail || {};
  const base = { id: j.id, elapsed_ms: j.ran_ms, output: d.output || '', error: j.problem ? j.problem.message : '' };
  if (j.kind === 'repositories.push') {
    return { ...base, kind: 'push', state: PUSH[j.state], phase: d.phase || 'send', hook: d.hook || '', hook_ms: d.hook_ms == null ? null : d.hook_ms,
      branch: d.branch || '', upstream: d.upstream || '', head_start: d.head || '', verified: Boolean(d.checked), ...(j.result || {}) };
  }
  if (j.kind !== 'repositories.verify') return null;
  // the checks passed and the push after them did not
  const kept = j.state === 'failed' && j.problem && j.problem.code === 'push_failed';
  const state = j.state === 'running' ? 'running' : kept ? 'passed' : j.state !== 'done' ? 'failed' : j.result && j.result.pushed ? 'pushed' : 'passed';
  return { ...base, kind: 'check', state, cmd: d.cmd || '', exit_code: d.exit_code == null ? null : d.exit_code, head: d.head || '' };
}

// the names git gives a commit, long or short
const same = (a, b) => !a || !b || a.startsWith(b) || b.startsWith(a);

/** The push worth showing: one that runs; a refused one while HEAD is still what was refused and its upstream does not have it (a push from a terminal
 *  that landed ends it); a done one while the branch is still level with what was pushed. */
export function shownPushJob(rs) {
  const j = jobOf(rs);
  if (!j || j.kind !== 'push') return null;
  if (j.state === 'pushing') return j;
  if (j.state === 'push_failed') return !(rs.upstream && rs.ahead_origin === 0) && same(j.head_start, rs.head) ? j : null;
  return !(rs.ahead_origin > 0) && same(j.head, rs.head) ? j : null;
}

/** The check worth showing: one that runs, or how the last one ended while the branch is still at what was checked. */
export function shownCheckJob(rs) {
  const j = jobOf(rs);
  if (!j || j.kind !== 'check') return null;
  return j.state === 'running' || same(j.head, rs.head) ? j : null;
}
