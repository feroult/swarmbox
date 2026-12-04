// swarm-overview.mjs: the at-a-glance view of every agent in the box (GET /api/swarm, the /swarm page).
//
// One pure function over the snapshot the session hub already builds (session-hub.mjs buildSnapshot): the live tabs with
// their status and repository, and the sentinel's dialogs, stalls and pulses (sysop sentinel.json). It reads no file and
// runs no command, so the page can poll it every few seconds.
//
// Each agent: its state (the status the tab reports, raised to `blocked` while the sentinel sees a dialog and to `stalled`
// while it sees no progress, as mobile-dto.mjs does), repository, branch, last activity and time in that state. A working
// agent the stuck detector flags (session-hub.mjs stuckTerminals, docs/stuck-detector.md) is `stalled` too, with `stuck`:
// one word for "no progress" whether the sysop runs or not. The attention queue lists the agents that wait on a person:
// blocked first, then stalled, then error, the longest waiting first.

const STATES = new Set(['idle', 'working', 'blocked', 'stalled', 'done', 'error']);
const ATTENTION_RANK = { blocked: 0, stalled: 1, error: 2 };

const obj = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : null);
const str = (v) => (typeof v === 'string' ? v.trim() : '');
const ms = (v) => (typeof v === 'number' && Number.isFinite(v) && v > 0 ? v : null);
// the sentinel writes epoch seconds (Python time.time())
const secMs = (v) => (typeof v === 'number' && Number.isFinite(v) && v > 0 ? Math.round(v * 1000) : null);

function defaultAgentOf(t) {
  const lbls = obj(t.labels) || {};
  return str(lbls['swarmbox.agent']) || str(obj(t.foreground)?.name) || 'shell';
}

// buildSwarmOverview(snapshot, { now, agentOf }) -> { generated_at, counts, agents, attention }
//   snapshot: { terminals (enriched with repo), sentinel: { dialogs, stalled, pulses }, stuck: { address: { since_ms } }, summaries, active }
//   agentOf(terminal) -> the agent id of a tab (an id of the agent registry, or 'shell')
export function buildSwarmOverview(snapshot, { now = Date.now(), agentOf = defaultAgentOf } = {}) {
  const s = obj(snapshot) || {};
  const sentinel = obj(s.sentinel) || {};
  const dialogs = obj(sentinel.dialogs) || {};
  const stalled = obj(sentinel.stalled) || {};
  const pulses = obj(sentinel.pulses) || {};
  const summaries = obj(s.summaries) || {};
  const stuckMap = obj(s.stuck) || {};
  const counts = { working: 0, blocked: 0, stalled: 0, idle: 0, done: 0, error: 0 };
  const agents = [];

  for (const t of Array.isArray(s.terminals) ? s.terminals : []) {
    if (!obj(t) || !str(t.address)) continue;
    const address = t.address;
    const lbls = obj(t.labels) || {};
    const status = obj(t.status);
    const repo = obj(t.repo);
    const raw = STATES.has(status?.state) ? status.state : 'idle';
    const dialog = obj(dialogs[address]);
    const stall = obj(stalled[address]);
    const pulse = obj(pulses[address]);
    const final = raw === 'done' || raw === 'error';
    let state = raw;
    // the detector only ever flags a working agent; the sentinel's own stall wins (it knows the last activity)
    const stuck = !dialog && !stall && raw === 'working' ? obj(stuckMap[address]) : null;
    if (dialog && !final) state = 'blocked';
    else if ((stall || stuck) && !final && raw !== 'blocked') state = 'stalled';

    const statusMs = ms(t.status_ms);
    const stallMs = secMs(stall?.since) || ms(stuck?.since_ms);
    const sinceMs = state === 'stalled' && stallMs ? stallMs : statusMs;
    const lastMs = Math.max(statusMs || 0, secMs(pulse?.at) || 0, ms(t.created_ms) || 0) || null;
    const summary = obj(summaries[address]);
    let agent = 'shell';
    try { agent = agentOf(t) || 'shell'; } catch (_) {}

    counts[state] += 1;
    agents.push({
      id: address,
      title: str(lbls['swarmbox.title']) || str(t.title) || str(t.name) || address,
      agent,
      state,
      stuck: Boolean(stuck),
      message: str(status?.msg) || null,
      repo: str(repo?.name) || null,
      branch: str(repo?.branch) || str(lbls['swarmbox.branch']) || null,
      worktree: Boolean(lbls['swarmbox.worktree'] || repo?.is_worktree),
      cwd: str(obj(t.foreground)?.cwd) || str(t.cwd) || null,
      last_activity: str(pulse?.label) || str(stall?.last_activity) || str(summary?.text) || null,
      last_activity_ms: lastMs,
      state_since_ms: sinceMs,
      time_in_state_s: sinceMs ? Math.max(0, Math.round((now - sinceMs) / 1000)) : null,
      question: dialog ? str(dialog.title) || null : null,
      is_active: address === s.active,
    });
  }

  const attention = agents
    .filter((a) => a.state in ATTENTION_RANK)
    .sort((a, b) => ATTENTION_RANK[a.state] - ATTENTION_RANK[b.state]
      || (b.time_in_state_s ?? -1) - (a.time_in_state_s ?? -1)
      || a.id.localeCompare(b.id))
    .map((a) => ({ id: a.id, title: a.title, state: a.state, stuck: a.stuck, reason: a.question || a.message || a.last_activity || null,
      time_in_state_s: a.time_in_state_s }));

  return { generated_at: now, total: agents.length, counts, agents, attention };
}
