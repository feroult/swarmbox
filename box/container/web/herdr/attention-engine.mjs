// Wave 4 Attention Engine, Push Dispatcher, Read-Sync & N4 Briefing (box/docs/sysop-framework-and-event-design.md §6, §9 Onda 4).
//
// Responsibilities:
//   - Tracks live presence from Mobile (/m/v1/events/ws) and Web Studio (/ws/events), including focused `agent_id`.
//   - Tracks cross-device read state (`seen_seq`, `seen_agents`) and broadcasts `read.synced` ControlFrames to all
//     connected mobile sockets immediately when a tab is read on Web Studio or acked on Mobile.
//   - Routes journal events through the P0-P3 Attention Engine:
//       * P0 (high-risk approval.pending, sysop.notify urgent): immediate push (bypasses DND) with a short-lived
//         single-use `cancel`-only token bound to `approval_id` (NEVER permits `allow`).
//       * P1 (agent.dialog.opened, agent.stalled, question.pending, error turn, warn notify): configurable grace
//         window (default 20s); suppressed if resolved within grace OR if any foreground client is viewing that agent.
//       * P2 (long task >= 2m completion, sysop.notify ok): configurable coalescing window (default 15s) merging
//         multiple completions into a single consolidated push.
//       * P3 (short tasks, ambient updates, pulses): never dispatches push.
//   - Auto-revocation: resolving an approval, dialog, or question dispatches a silent `notification.revoked` push.
//   - Pluggable E2E push relay dispatcher (SWARMBOX_PUSH_RELAY_URL HTTP POST + testable hook + ring buffer).
//   - N4 Micro-Briefing builder (`buildBriefing`, `briefingHeadline` <= 160 chars).

import { randomBytes } from 'node:crypto';
import http from 'node:http';
import https from 'node:https';

const AGENT_ID_RE = /^t[0-9a-z]+$/;
const SEQ_RE = /^([a-z0-9]{1,16}):(\d+)$/;

function isoTime(ms) {
  const s = new Date(ms).toISOString();
  return s.endsWith('.000Z') ? `${s.slice(0, -5)}Z` : s;
}

export const DEFAULT_P1_GRACE_MS = 20_000;
export const DEFAULT_P2_COALESCE_MS = 15_000;
export const DEFAULT_LONG_TASK_MS = 120_000;
const CANCEL_TOKEN_TTL_MS = 15 * 60 * 1000;
const DISPATCH_RING_MAX = 100;

function parseDurationMs(raw, fallback) {
  if (raw === undefined || raw === null || raw === '') return fallback;
  const n = Number(raw);
  return Number.isFinite(n) && n >= 0 ? n : fallback;
}

function parseSeq(seq) {
  const m = SEQ_RE.exec(String(seq || ''));
  return m ? { epoch: m[1], n: Number(m[2]) } : null;
}

function isNewerSeq(current, candidate) {
  const c = parseSeq(candidate);
  if (!c) return false;
  if (!current) return true;
  const cur = parseSeq(current);
  if (!cur) return true;
  if (cur.epoch !== c.epoch) return true;
  return c.n > cur.n;
}

function truncate(s, max) {
  const str = String(s || '').trim();
  if ([...str].length <= max) return str;
  return `${[...str].slice(0, Math.max(0, max - 1)).join('').trimEnd()}…`;
}

/** Post a JSON payload to the configured push relay URL (non-blocking, best-effort). */
function postToRelay(relayUrl, payload, log) {
  let parsed;
  try {
    parsed = new URL(relayUrl);
  } catch (err) {
    log(`attention: invalid SWARMBOX_PUSH_RELAY_URL: ${err && err.message ? err.message : err}`);
    return;
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    log(`attention: unsupported relay protocol ${parsed.protocol}`);
    return;
  }
  const body = Buffer.from(JSON.stringify(payload), 'utf8');
  const mod = parsed.protocol === 'https:' ? https : http;
  const req = mod.request(
    {
      protocol: parsed.protocol,
      hostname: parsed.hostname,
      port: parsed.port || (parsed.protocol === 'https:' ? 443 : 80),
      path: `${parsed.pathname}${parsed.search}`,
      method: 'POST',
      headers: {
        'Content-Type': 'application/json; charset=utf-8',
        'Content-Length': String(body.length),
        Connection: 'close',
      },
      timeout: 5000,
    },
    (res) => {
      res.resume();
    },
  );
  req.on('timeout', () => req.destroy());
  req.on('error', (err) => {
    log(`attention: push relay error: ${err && err.message ? err.message : err}`);
  });
  req.end(body);
}

/**
 * Synthesizes a <= 160-char N4 headline prioritizing:
 * blocked/approvals/stalled -> completed -> working -> worktrees ready -> quiet.
 */
export function briefingHeadline(snapshot) {
  const approvals = snapshot?.pending?.approvals || [];
  const questions = snapshot?.pending?.questions || [];
  const agents = snapshot?.agents || [];
  const worktrees = snapshot?.worktrees || [];

  const blocked = agents.filter((a) => a.state === 'blocked');
  const stalled = agents.filter((a) => a.state === 'stalled');
  const errored = agents.filter((a) => a.state === 'error');
  const completed = agents.filter((a) => a.state === 'done' || a.summary?.attention === 'review');
  const working = agents.filter((a) => a.state === 'working');
  const readyWt = worktrees.filter((w) => w.can_merge === true && (w.conflicts || 0) === 0);

  const parts = [];
  const needCount = approvals.length + questions.length + blocked.length + stalled.length + errored.length;
  if (approvals.length > 0) {
    parts.push(approvals.length === 1 ? '1 approval waiting' : `${approvals.length} approvals waiting`);
  }
  if (questions.length > 0) {
    parts.push(questions.length === 1 ? '1 question waiting' : `${questions.length} questions waiting`);
  }
  if (blocked.length > 0) {
    parts.push(blocked.length === 1 ? `${blocked[0].title} needs input` : `${blocked.length} agents need input`);
  }
  if (stalled.length > 0) {
    parts.push(stalled.length === 1 ? `${stalled[0].title} stalled` : `${stalled.length} agents stalled`);
  }
  if (errored.length > 0) {
    parts.push(errored.length === 1 ? `${errored[0].title} hit an error` : `${errored.length} agents errored`);
  }
  if (completed.length > 0) {
    parts.push(completed.length === 1 ? `${completed[0].title} finished` : `${completed.length} finished`);
  }
  if (working.length > 0) {
    parts.push(working.length === 1 ? `${working[0].title} working` : `${working.length} working`);
  }
  if (readyWt.length > 0) {
    parts.push(readyWt.length === 1 ? '1 worktree ready to merge' : `${readyWt.length} worktrees ready to merge`);
  }
  if (parts.length === 0) {
    if (needCount === 0 && agents.length === 0) return 'All quiet.';
    return agents.length === 1 ? `${agents[0].title} is idle.` : `${agents.length} agents idle.`;
  }
  return truncate(`${parts.join(' · ')}.`, 160);
}

/**
 * Builds the structured N4 briefing payload for GET /m/v1/briefing (?since=<seq>),
 * conforming strictly to contracts/m-v1/schemas/briefing.schema.json.
 */
export function buildBriefing(snapshot, { sinceSeq = null, now = Date.now(), seq = null } = {}) {
  const approvals = snapshot?.pending?.approvals || [];
  const questions = snapshot?.pending?.questions || [];
  const agents = snapshot?.agents || [];
  const worktrees = snapshot?.worktrees || [];

  const needsYou = [];
  for (const a of approvals) {
    needsYou.push({
      kind: 'approval',
      id: a.approval_id,
      title: truncate(a.text || 'Approval needed', 120) || 'Approval needed',
      detail: a.risk === 'high' ? 'High-risk action awaiting approval' : 'Action awaiting approval',
      agent_id: a.agent_id || null,
      at: a.deadline || null,
    });
  }
  for (const q of questions) {
    needsYou.push({
      kind: 'question',
      id: q.question_id,
      title: truncate(q.text || 'Question from Sysop', 120) || 'Question from Sysop',
      detail: 'Sysop is waiting for your answer',
      agent_id: null,
      at: q.deadline || null,
    });
  }
  for (const ag of agents) {
    if (ag.state === 'blocked') {
      needsYou.push({
        kind: ag.dialog ? 'dialog' : 'blocked',
        id: ag.dialog?.dialog_id || ag.agent_id,
        title: truncate(ag.dialog?.title || ag.title || ag.agent_id, 120) || ag.agent_id,
        detail: truncate(ag.dialog?.detail || ag.message || 'Waiting for input', 160) || null,
        agent_id: ag.agent_id,
        at: ag.state_since || null,
      });
    } else if (ag.state === 'stalled') {
      needsYou.push({
        kind: 'stalled',
        id: ag.agent_id,
        title: truncate(ag.title || ag.agent_id, 120) || ag.agent_id,
        detail: truncate(ag.message || 'Agent appears stalled', 160) || null,
        agent_id: ag.agent_id,
        at: ag.state_since || null,
      });
    } else if (ag.state === 'error') {
      needsYou.push({
        kind: 'error',
        id: ag.agent_id,
        title: truncate(ag.title || ag.agent_id, 120) || ag.agent_id,
        detail: truncate(ag.summary?.text || ag.message || 'Ended with an error', 160) || null,
        agent_id: ag.agent_id,
        at: ag.summary?.at || ag.state_since || null,
      });
    }
  }

  const completed = agents
    .filter((a) => a.state === 'done' || a.summary?.attention === 'review')
    .map((a) => ({
      kind: 'done',
      id: a.agent_id,
      title: truncate(a.title || a.agent_id, 120) || a.agent_id,
      detail: truncate(a.summary?.text || a.message || 'Completed', 200) || null,
      agent_id: a.agent_id,
      at: a.summary?.at || a.state_since || null,
    }));

  const working = agents
    .filter((a) => a.state === 'working')
    .map((a) => ({
      kind: 'working',
      id: a.agent_id,
      title: truncate(a.title || a.agent_id, 120) || a.agent_id,
      detail: truncate(a.message || 'Working', 160) || null,
      agent_id: a.agent_id,
      at: a.state_since || null,
    }));

  const worktreesReady = worktrees
    .filter((w) => w.can_merge === true && (w.conflicts || 0) === 0)
    .map((w) => ({
      worktree_id: w.worktree_id,
      folder_id: w.folder_id,
      branch: w.branch,
      base: w.base,
      ahead: Math.max(0, w.ahead ?? 0),
      can_merge: w.can_merge === true,
      conflicts: Math.max(0, w.conflicts ?? 0),
    }));

  const headline = briefingHeadline(snapshot);
  const headSeq = seq || snapshot?.head_seq || snapshot?.seq || 'g0:0';

  return {
    server_time: isoTime(now),
    seq: headSeq,
    since_seq: sinceSeq || null,
    headline,
    needs_you: needsYou,
    completed,
    working,
    worktrees_ready: worktreesReady,
  };
}

/**
 * Creates the Wave 4 Attention Engine, Push Dispatcher, and Presence/Read-Sync coordinator.
 */
export function createAttentionEngine({
  env = process.env,
  now = () => Date.now(),
  log = () => {},
  p1GraceMs = parseDurationMs(env.SWARMBOX_P1_GRACE_MS, DEFAULT_P1_GRACE_MS),
  p2CoalesceMs = parseDurationMs(env.SWARMBOX_P2_COALESCE_MS, DEFAULT_P2_COALESCE_MS),
  longTaskMs = parseDurationMs(env.SWARMBOX_LONG_TASK_MS, DEFAULT_LONG_TASK_MS),
  relayUrl = env.SWARMBOX_PUSH_RELAY_URL || '',
  onPush = null,
  getBoxId = () => 'b_0000000000000000',
  getMobileSockets = () => new Set(),
  getHeadSeq = () => null,
} = {}) {
  // Presence maps: ws -> { state: 'foreground'|'background', agentId: string|null, deviceId?: string, updatedAt: number }
  const mobilePresence = new Map();
  const studioPresence = new Map();

  // Cross-device read state
  let seenSeq = null;
  const seenAgents = new Map(); // agent_id -> RFC 3339 timestamp (dropped when the tab closes: agent.removed)

  // Attention Engine state
  const workingSince = new Map(); // agent_id -> ms timestamp when agent entered 'working'
  const p1Timers = new Map(); // key -> { timer, agentId, kind, targetId }
  const activeNotifications = new Map(); // `${kind}:${id}` -> { kind, id, agentId, dispatchedAt } (an agent's own dropped with its tab)
  const agentTitles = new Map(); // agent_id -> its tab title, from agent.added / agent.updated (dropped with the tab)
  const revokedRecently = new Set(); // deduplicate immediate + journal revocations
  let p2Queue = [];
  let p2Timer = null;

  // Cancel-only tokens for P0 Lock Screen veto: token -> { approvalId, expiresAt, used }
  const cancelTokens = new Map();

  // Registered push targets: deviceId -> { device_id, token, platform, endpoint, dnd, updated_at }
  const pushTargets = new Map();

  // Ring buffer of dispatched push payloads (for tests and diagnostics)
  const dispatches = [];

  function recordAndDispatch(payload) {
    const envelope = {
      ...payload,
      box_id: getBoxId(),
      ts: isoTime(now()),
    };
    dispatches.push(envelope);
    if (dispatches.length > DISPATCH_RING_MAX) {
      dispatches.splice(0, dispatches.length - DISPATCH_RING_MAX);
    }
    if (typeof onPush === 'function') {
      try {
        onPush(envelope);
      } catch (err) {
        log(`attention: onPush hook failed: ${err && err.message ? err.message : err}`);
      }
    }
    if (relayUrl) {
      postToRelay(relayUrl, {
        ...envelope,
        targets: [...pushTargets.values()],
      }, log);
    }
    return envelope;
  }

  function isAgentViewedInForeground(agentId) {
    if (!agentId) return false;
    for (const p of mobilePresence.values()) {
      if (p.state === 'foreground' && p.agentId === agentId) return true;
    }
    for (const p of studioPresence.values()) {
      if (p.state === 'foreground' && p.agentId === agentId) return true;
    }
    return false;
  }

  function getReadState() {
    return {
      seen_seq: seenSeq,
      seen_agents: Object.fromEntries(seenAgents.entries()),
    };
  }

  function broadcastReadSynced() {
    const sockets = getMobileSockets();
    if (!sockets || sockets.size === 0) return;
    const frame = {
      type: 'read.synced',
      seen_seq: seenSeq,
      seen_agents: Object.fromEntries(seenAgents.entries()),
    };
    const wire = JSON.stringify(frame);
    for (const ws of sockets) {
      if (ws.readyState === 1) {
        try {
          ws.send(wire);
        } catch (_) {}
      }
    }
  }

  function markRead({ seq = null, agentId = null } = {}) {
    let changed = false;
    if (seq && isNewerSeq(seenSeq, seq)) {
      seenSeq = seq;
      changed = true;
    }
    if (typeof agentId === 'string' && AGENT_ID_RE.test(agentId)) {
      seenAgents.set(agentId, isoTime(now()));
      changed = true;
    }
    if (changed) {
      broadcastReadSynced();
    }
    return changed;
  }

  function setMobilePresence(ws, { deviceId = null, state, agentId = null } = {}) {
    const st = state === 'foreground' ? 'foreground' : 'background';
    const ag = typeof agentId === 'string' && AGENT_ID_RE.test(agentId) ? agentId : null;
    mobilePresence.set(ws, { deviceId, state: st, agentId: ag, updatedAt: now() });
    if (st === 'foreground' && ag) {
      markRead({ agentId: ag, seq: getHeadSeq() });
    }
  }

  function removeMobileSocket(ws) {
    mobilePresence.delete(ws);
  }

  function handleMobileAck(ws, { deviceId = null, seq } = {}) {
    if (typeof seq !== 'string' || !SEQ_RE.test(seq)) return false;
    return markRead({ seq });
  }

  function setStudioPresence(ws, { state = 'foreground', agentId = null } = {}) {
    const st = state === 'foreground' ? 'foreground' : 'background';
    const ag = typeof agentId === 'string' && AGENT_ID_RE.test(agentId) ? agentId : null;
    studioPresence.set(ws, { state: st, agentId: ag, updatedAt: now() });
    if (st === 'foreground' && ag) {
      markRead({ agentId: ag, seq: getHeadSeq() });
    }
  }

  function removeStudioSocket(ws) {
    studioPresence.delete(ws);
  }

  function issueCancelToken(approvalId, deadlineIso = null) {
    const token = `cncl_${randomBytes(24).toString('base64url')}`;
    const deadlineMs = deadlineIso ? Date.parse(deadlineIso) : NaN;
    const expiresAt = Number.isFinite(deadlineMs)
      ? Math.max(now() + 60_000, deadlineMs + 60_000)
      : now() + CANCEL_TOKEN_TTL_MS;
    cancelTokens.set(token, { approvalId, expiresAt, used: false, scope: 'cancel' });
    // Prune expired tokens
    const t = now();
    for (const [k, v] of cancelTokens.entries()) {
      if (v.used || v.expiresAt <= t) cancelTokens.delete(k);
    }
    return token;
  }

  function revokeCancelTokensForApproval(approvalId) {
    for (const [k, v] of cancelTokens.entries()) {
      if (v.approvalId === approvalId) cancelTokens.delete(k);
    }
  }

  function consumeCancelToken(token, approvalId, decision = 'cancel') {
    if (decision !== 'cancel') {
      return { ok: false, status: 403, code: 'scope_denied', message: 'cancel-only token cannot allow' };
    }
    if (typeof token !== 'string' || !token.startsWith('cncl_')) {
      return { ok: false, status: 401, code: 'bad_token', message: 'invalid cancel token' };
    }
    const entry = cancelTokens.get(token);
    if (!entry || entry.used || entry.expiresAt <= now()) {
      cancelTokens.delete(token);
      return { ok: false, status: 401, code: 'bad_token', message: 'cancel token expired or already used' };
    }
    if (entry.approvalId !== approvalId) {
      return { ok: false, status: 403, code: 'scope_denied', message: 'cancel token is bound to a different approval' };
    }
    entry.used = true;
    cancelTokens.delete(token);
    return { ok: true };
  }

  function scheduleP1(key, { kind, targetId, agentId = null, title, body, data = {} }) {
    cancelP1(key);
    const timer = setTimeout(() => {
      p1Timers.delete(key);
      if (agentId && isAgentViewedInForeground(agentId)) return;
      activeNotifications.set(`${kind}:${targetId}`, { kind, id: targetId, agentId, dispatchedAt: now() });
      recordAndDispatch({
        type: 'push',
        severity: 'p1',
        kind,
        bypass_dnd: false,
        target_id: targetId,
        agent_id: agentId,
        title,
        body,
        data,
      });
    }, p1GraceMs);
    if (timer.unref) timer.unref();
    p1Timers.set(key, { timer, agentId, kind, targetId });
  }

  function cancelP1(key) {
    const entry = p1Timers.get(key);
    if (!entry) return false;
    clearTimeout(entry.timer);
    p1Timers.delete(key);
    return true;
  }

  function revokeNotification(kind, targetId, extra = {}) {
    const activeKey = `${kind}:${targetId}`;
    cancelP1(activeKey);
    if (kind === 'approval') revokeCancelTokensForApproval(targetId);
    if (!activeNotifications.has(activeKey)) return false;
    activeNotifications.delete(activeKey);
    if (revokedRecently.has(activeKey)) return false;
    revokedRecently.add(activeKey);
    if (revokedRecently.size > 200) {
      const first = revokedRecently.values().next().value;
      revokedRecently.delete(first);
    }
    recordAndDispatch({
      type: 'notification.revoked',
      silent: true,
      target_kind: kind,
      target_id: targetId,
      ...extra,
    });
    return true;
  }

  function enqueueP2(item) {
    p2Queue.push(item);
    if (p2Timer) return;
    p2Timer = setTimeout(() => {
      p2Timer = null;
      const items = p2Queue;
      p2Queue = [];
      if (items.length === 0) return;
      if (items.length === 1) {
        const one = items[0];
        recordAndDispatch({
          type: 'push',
          severity: 'p2',
          kind: one.kind,
          bypass_dnd: false,
          count: 1,
          agent_id: one.agentId || null,
          title: one.title,
          body: one.body,
          items,
        });
      } else {
        const titles = items.map((x) => x.title).filter(Boolean);
        recordAndDispatch({
          type: 'push',
          severity: 'p2',
          kind: 'coalesced',
          bypass_dnd: false,
          count: items.length,
          agent_id: null,
          title: `${items.length} updates ready`,
          body: truncate(titles.join(', '), 160),
          items,
        });
      }
    }, p2CoalesceMs);
    if (p2Timer.unref) p2Timer.unref();
  }

  function handleAgentState(agentId, state, data) {
    const t = now();
    if (state === 'working') {
      if (!workingSince.has(agentId)) workingSince.set(agentId, t);
      // Leaving stalled/error clears pending P1 timers
      cancelP1(`stalled:${agentId}`);
      cancelP1(`error:${agentId}`);
      return;
    }
    if (state === 'error') {
      workingSince.delete(agentId);
      scheduleP1(`error:${agentId}`, {
        kind: 'error',
        targetId: agentId,
        agentId,
        title: `Agent ${data.title || agentId} errored`,
        body: truncate(data.message || 'Ended with an error', 160),
      });
      return;
    }
    if (state === 'done' || state === 'idle') {
      cancelP1(`stalled:${agentId}`);
      cancelP1(`error:${agentId}`);
      const started = workingSince.get(agentId);
      workingSince.delete(agentId);
      if (started !== undefined) {
        const duration = t - started;
        if (duration >= longTaskMs) {
          enqueueP2({
            kind: 'turn.ended',
            agentId,
            title: `${data.title || agentId} finished`,
            body: truncate(data.summary?.text || data.message || `Finished after ${Math.round(duration / 1000)}s`, 160),
            duration_ms: duration,
          });
        }
        // Tasks < longTaskMs are P3: never dispatch push.
      }
    }
  }

  /**
   * Process a batch of journal events from `mobile-journal.mjs`.
   */
  function onJournalEvents(events) {
    for (const ev of events || []) {
      if (!ev || typeof ev !== 'object') continue;
      const { type, data = {} } = ev;

      if (type === 'approval.pending') {
        const id = data.approval_id;
        if (!id) continue;
        revokedRecently.delete(`approval:${id}`);
        if (data.risk === 'high') {
          const cancelToken = issueCancelToken(id, data.deadline);
          activeNotifications.set(`approval:${id}`, { kind: 'approval', id, agentId: data.agent_id || null, dispatchedAt: now() });
          recordAndDispatch({
            type: 'push',
            severity: 'p0',
            kind: 'approval.pending',
            bypass_dnd: true,
            approval_id: id,
            agent_id: data.agent_id || null,
            title: 'High-risk approval needed',
            body: truncate(data.text || 'Action awaiting approval', 160),
            actions: [{ id: 'cancel', label: 'Cancel', cancel_token: cancelToken }],
          });
        } else {
          scheduleP1(`approval:${id}`, {
            kind: 'approval',
            targetId: id,
            agentId: data.agent_id || null,
            title: 'Approval needed',
            body: truncate(data.text || 'Action awaiting approval', 160),
          });
        }
        continue;
      }

      if (type === 'approval.resolved') {
        const id = data.approval_id;
        if (id) {
          revokeNotification('approval', id, {
            state: data.state || 'cancelled',
            decided_by: data.decided_by || null,
          });
        }
        continue;
      }

      if (type === 'agent.dialog.opened') {
        const agentId = data.agent_id;
        const dlg = data.dialog;
        if (!agentId || !dlg || !dlg.dialog_id) continue;
        revokedRecently.delete(`dialog:${dlg.dialog_id}`);
        scheduleP1(`dialog:${dlg.dialog_id}`, {
          kind: 'dialog',
          targetId: dlg.dialog_id,
          agentId,
          title: truncate(dlg.title || 'Agent needs input', 120),
          body: truncate(dlg.detail || 'Open Lens to respond', 160),
          data: { dialog_id: dlg.dialog_id, risk: dlg.risk },
        });
        continue;
      }

      if (type === 'agent.dialog.resolved') {
        const dialogId = data.dialog_id;
        if (dialogId) {
          revokeNotification('dialog', dialogId, { agent_id: data.agent_id || null });
        }
        continue;
      }

      if (type === 'agent.stalled') {
        const agentId = data.agent_id;
        if (!agentId) continue;
        scheduleP1(`stalled:${agentId}`, {
          kind: 'stalled',
          targetId: agentId,
          agentId,
          title: `Agent ${data.title || agentTitles.get(agentId) || agentId} stalled`,
          body: truncate(data.last_activity || `Silent for ${data.silent_for_s || 600}s`, 160),
        });
        continue;
      }

      if (type === 'question.pending') {
        const id = data.question_id;
        if (!id) continue;
        revokedRecently.delete(`question:${id}`);
        scheduleP1(`question:${id}`, {
          kind: 'question',
          targetId: id,
          agentId: null,
          title: 'Question from Sysop',
          body: truncate(data.text || 'Waiting for your answer', 160),
        });
        continue;
      }

      if (type === 'question.resolved') {
        const id = data.question_id;
        if (id) revokeNotification('question', id, { state: data.state || 'answered' });
        continue;
      }

      if (type === 'sysop.notify') {
        const level = data.level || 'ok';
        const severity = data.severity || (level === 'urgent' ? 'p0' : level === 'warn' ? 'p1' : 'p2');
        if (severity === 'p0' || level === 'urgent') {
          recordAndDispatch({
            type: 'push',
            severity: 'p0',
            kind: 'sysop.notify',
            bypass_dnd: true,
            title: 'Urgent from Sysop',
            body: truncate(data.text || '', 160),
            level,
          });
        } else if (severity === 'p1' || level === 'warn') {
          const key = `notify:${ev.seq || now()}`;
          scheduleP1(key, {
            kind: 'sysop.notify',
            targetId: ev.seq || String(now()),
            title: 'Sysop attention',
            body: truncate(data.text || '', 160),
            data: { level },
          });
        } else {
          enqueueP2({
            kind: 'sysop.notify',
            agentId: null,
            title: 'Sysop update',
            body: truncate(data.text || '', 160),
            level,
          });
        }
        continue;
      }

      if (type === 'agent.status' || type === 'agent.updated') {
        if (type === 'agent.updated' && data.agent_id && data.title) agentTitles.set(data.agent_id, data.title);
        if (data.agent_id && data.state) {
          handleAgentState(data.agent_id, data.state, data);
        }
        continue;
      }

      if (type === 'agent.added') {
        if (data.agent_id && data.state === 'working') {
          workingSince.set(data.agent_id, now());
        }
        if (data.agent_id && data.title) agentTitles.set(data.agent_id, data.title);
        continue;
      }

      if (type === 'agent.removed') {
        if (data.agent_id) {
          workingSince.delete(data.agent_id);
          cancelP1(`stalled:${data.agent_id}`);
          cancelP1(`error:${data.agent_id}`);
          // The tab is gone: what the engine kept about it goes too. An approval or a question is the sysop's, not the tab's: it
          // stays until it is resolved.
          seenAgents.delete(data.agent_id);
          agentTitles.delete(data.agent_id);
          for (const [key, n] of activeNotifications) {
            if (n.agentId === data.agent_id && n.kind !== 'approval' && n.kind !== 'question') activeNotifications.delete(key);
          }
        }
      }
    }
  }

  function registerPushTarget({ deviceId, token, platform = 'other', endpoint = null, dnd = false }) {
    const rec = {
      device_id: deviceId,
      token,
      platform,
      endpoint: endpoint || null,
      dnd: Boolean(dnd),
      updated_at: isoTime(now()),
    };
    pushTargets.set(deviceId, rec);
    return rec;
  }

  function stop() {
    for (const entry of p1Timers.values()) clearTimeout(entry.timer);
    p1Timers.clear();
    if (p2Timer) {
      clearTimeout(p2Timer);
      p2Timer = null;
    }
    p2Queue = [];
  }

  return {
    setMobilePresence,
    removeMobileSocket,
    handleMobileAck,
    setStudioPresence,
    removeStudioSocket,
    isAgentViewedInForeground,
    markRead,
    getReadState,
    broadcastReadSynced,
    onJournalEvents,
    revokeNotification,
    issueCancelToken,
    consumeCancelToken,
    registerPushTarget,
    getPushTargets: () => [...pushTargets.values()],
    getDispatches: () => [...dispatches],
    clearDispatches: () => { dispatches.length = 0; },
    stop,
  };
}
