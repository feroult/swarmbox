// The mobile side's journal (mobile/docs/architecture/04-contracts.md §4.3; contracts/m-v1/schemas/event.schema.json): every
// change of the contract's Snapshot as an event with a dense seq, so an app that was away resumes from the last one it saw.
// The events come from comparing each new Snapshot with the last (diffSnapshots): the box's own state stays the truth, and
// the journal is what the app needs to follow it. In memory, one epoch per gateway process: a restart is a new epoch, which
// tells an app to load /snapshot again (reset new_epoch). Bounded: the last JOURNAL_KEEP events; an older seq gets
// reset too_old.

import { MOBILE_META } from './mobile-dto.mjs';

export const JOURNAL_KEEP = 2000;

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const byId = (list, key) => new Map((list || []).map((x) => [x[key], x]));
const STATUS = ['state', 'progress', 'message', 'blocked_kind', 'background', 'state_since'];
const ENDED = new Set(['done', 'failed', 'stopped']);
const BOX = { source: 'box', device_id: null, client_id: null };
const SYSOP = { source: 'sysop', device_id: null, client_id: null };

/** An agent's change: only its status (agent.status), or more (agent.updated, the whole agent). */
function agentChange(prev, next) {
  const rest = (a) => Object.fromEntries(Object.entries(a).filter(([k]) => !STATUS.includes(k)));
  if (!same(rest(prev), rest(next))) return { type: 'agent.updated', data: next };
  return {
    type: 'agent.status',
    data: {
      agent_id: next.agent_id,
      state: next.state,
      progress: next.progress,
      message: next.message,
      blocked_kind: next.blocked_kind,
      background: next.background,
      since: next.state_since,
    },
  };
}

/** The events of a list of DTOs keyed by `key`: updated (new or changed, the whole DTO), then removed. */
function listChanges(prev, next, key, type, subjectOf = () => ({})) {
  const out = [];
  const before = byId(prev, key);
  const after = byId(next, key);
  for (const [id, item] of after) {
    if (!same(before.get(id), item)) out.push({ type: `${type}.updated`, subject: subjectOf(item), data: item, origin: BOX });
  }
  for (const id of before.keys()) {
    if (!after.has(id)) out.push({ type: `${type}.removed`, subject: {}, data: { [key]: id }, origin: BOX });
  }
  return out;
}

const goalSubject = (g) => (g.target_agent_id ? { goal_id: g.goal_id, agent_id: g.target_agent_id } : { goal_id: g.goal_id });
const goalOrigin = (g, created = false) => {
  const cid = g.client_id || null;
  if (!cid) return SYSOP;
  const fromApp = created && typeof g.source === 'string' && (g.source === 'app' || g.source.startsWith('app.'));
  return { source: fromApp ? 'app' : 'sysop', device_id: null, client_id: cid };
};

function goalChanges(prev, next, prevNotesMap = {}, nextNotesMap = {}) {
  const out = [];
  const before = byId(prev, 'goal_id');
  for (const g of next || []) {
    const p = before.get(g.goal_id);
    const subject = goalSubject(g);
    const prevNotes = Array.isArray(prevNotesMap[g.goal_id]) ? prevNotesMap[g.goal_id] : [];
    const nextNotes = Array.isArray(nextNotesMap[g.goal_id]) ? nextNotesMap[g.goal_id] : [];
    const origin = goalOrigin(g, false);
    if (!p) {
      out.push({ type: 'goal.created', subject, data: g, origin: goalOrigin(g, true) });
      if (!ENDED.has(g.state)) {
        for (const text of nextNotes) {
          if (typeof text === 'string' && text) {
            out.push({ type: 'goal.say', subject, data: { goal_id: g.goal_id, text }, origin });
          }
        }
      }
      continue;
    }
    if (same(p, g) && same(prevNotes, nextNotes)) continue;
    if (g.state === 'running' && p.state !== 'running') {
      out.push({ type: 'goal.started', subject, data: { goal_id: g.goal_id }, origin });
    }
    const steps = byId(p.steps, 'step_id');
    for (const s of g.steps || []) {
      if (!same(steps.get(s.step_id), s)) {
        out.push({
          type: 'goal.step',
          subject: s.agent_id ? { goal_id: g.goal_id, agent_id: s.agent_id } : { goal_id: g.goal_id },
          data: s,
          origin,
        });
      }
    }
    const ended = ENDED.has(g.state) && !ENDED.has(p.state);
    if (nextNotes.length > prevNotes.length) {
      for (const text of nextNotes.slice(prevNotes.length)) {
        if (typeof text === 'string' && text) {
          out.push({ type: 'goal.say', subject, data: { goal_id: g.goal_id, text }, origin });
        }
      }
    } else if (nextNotes.length === 0 && g.reply !== p.reply && g.reply && !ended) {
      out.push({ type: 'goal.say', subject, data: { goal_id: g.goal_id, text: g.reply }, origin });
    }
    if (ended) {
      // quiet (1.15): only on a timer run's end, as on its goal; error_code (1.16): only on a failure with a code;
      // error_until (1.17) beside brain_quota
      const data = {
        goal_id: g.goal_id,
        state: g.state,
        reply: g.reply,
        ...(typeof g.quiet === 'boolean' ? { quiet: g.quiet } : {}),
        ...(g.error_code ? { error_code: g.error_code } : {}),
        ...(g.error_until ? { error_until: g.error_until } : {}),
      };
      out.push({ type: 'goal.ended', subject, data, origin });
    }
  }
  return out;
}

/**
 * How a held action or a question that left the pending list ended. The snapshots alone do not say who decided (decided_by
 * comes with the approve routes of wave 4, B8): past its deadline it expired; otherwise an action the goal went on from was
 * allowed, one of a goal that stopped or failed was cancelled, and a question was answered.
 */
function approvalOutcome(a, goals, now) {
  if (a.deadline && Date.parse(a.deadline) <= now) return 'expired';
  const goal = (goals || []).find((g) => g.goal_id === a.goal_id);
  return goal && (goal.state === 'stopped' || goal.state === 'failed') ? 'cancelled' : 'allowed';
}

const OUTCOMES = new Set(['allowed', 'cancelled', 'expired']);

function pendingChanges(prev, next, goals, now, approvalResolutions = {}) {
  const out = [];
  const subjectOf = (x) => (x.agent_id ? { goal_id: x.goal_id, agent_id: x.agent_id } : { goal_id: x.goal_id });
  const approvals = byId(prev.approvals, 'approval_id');
  const nextApprovals = byId(next.approvals, 'approval_id');
  for (const [id, a] of nextApprovals) {
    if (!same(approvals.get(id), a)) out.push({ type: 'approval.pending', subject: subjectOf(a), data: a, origin: SYSOP });
  }
  for (const [id, a] of approvals) {
    if (nextApprovals.has(id)) continue;
    const res = approvalResolutions && typeof approvalResolutions[id] === 'object' ? approvalResolutions[id] : null;
    const state = res && OUTCOMES.has(res.outcome) ? res.outcome : approvalOutcome(a, goals, now);
    const decidedBy = res && typeof res.decided_by === 'string' && res.decided_by.trim() ? res.decided_by.trim() : null;
    const origin = decidedBy && decidedBy.startsWith('d_')
      ? { source: 'app', device_id: decidedBy, client_id: null }
      : SYSOP;
    out.push({
      type: 'approval.resolved',
      subject: subjectOf(a),
      data: { approval_id: id, state, decided_by: decidedBy },
      origin,
    });
  }
  const questions = byId(prev.questions, 'question_id');
  const nextQuestions = byId(next.questions, 'question_id');
  for (const [id, q] of nextQuestions) {
    if (!same(questions.get(id), q)) out.push({ type: 'question.pending', subject: { goal_id: q.goal_id }, data: q, origin: SYSOP });
  }
  for (const [id, q] of questions) {
    if (nextQuestions.has(id)) continue;
    const expired = q.deadline && Date.parse(q.deadline) <= now;
    out.push({
      type: 'question.resolved',
      subject: { goal_id: q.goal_id },
      data: { question_id: id, state: expired ? 'expired' : 'answered', answer: null },
      origin: SYSOP,
    });
  }
  return out;
}

const SYSOP_STATE = ['up', 'bus', 'state', 'sentence', 'autonomy', 'queue_len'];

/**
 * The events that take `prev` to `next` (two contract Snapshots), in an order the app's reducer (snapshot.apply) can take
 * one by one: folders before the agents in them, an agent that stops being the active one before the one that becomes it,
 * goals before their approvals and questions, removals last.
 */
export function diffSnapshots(prev, next, { now = Date.now(), prevMeta = prev?.[MOBILE_META], nextMeta = next?.[MOBILE_META] } = {}) {
  const out = [];
  const folders = listChanges(prev.folders, next.folders, 'folder_id', 'folder');
  out.push(...folders.filter((e) => e.type.endsWith('.updated')));

  const before = byId(prev.agents, 'agent_id');
  const after = byId(next.agents, 'agent_id');
  const changed = [];
  const sentinelEvents = [];
  for (const [id, a] of after) {
    const p = before.get(id);
    if (!p) {
      changed.push({ type: 'agent.added', data: a, active: a.is_active });
    } else if (!same(p, a)) {
      changed.push({ ...agentChange(p, a), active: a.is_active });
      const prevDlg = p.dialog || null;
      const nextDlg = a.dialog || null;
      if (prevDlg && (!nextDlg || nextDlg.dialog_id !== prevDlg.dialog_id)) {
        sentinelEvents.push({
          type: 'agent.dialog.resolved',
          subject: { agent_id: id },
          data: { agent_id: id, dialog_id: prevDlg.dialog_id, option_id: null, by: null },
          origin: BOX,
        });
      }
      if (nextDlg && (!prevDlg || prevDlg.dialog_id !== nextDlg.dialog_id)) {
        sentinelEvents.push({
          type: 'agent.dialog.opened',
          subject: { agent_id: id },
          data: { agent_id: id, dialog: nextDlg },
          origin: BOX,
        });
      }
      if (a.state === 'stalled' && p.state !== 'stalled') {
        const info = nextMeta?.stalledInfo?.[id];
        const silentFor = info && Number.isInteger(info.silent_for_s) && info.silent_for_s >= 1 ? info.silent_for_s : 600;
        const lastAct = info && typeof info.last_activity === 'string' && info.last_activity.trim()
          ? info.last_activity.trim()
          : (typeof a.message === 'string' && a.message.trim() ? a.message.trim() : null);
        sentinelEvents.push({
          type: 'agent.stalled',
          subject: { agent_id: id },
          data: { agent_id: id, silent_for_s: silentFor, last_activity: lastAct },
          origin: BOX,
        });
      }
    }
  }
  changed.sort((x, y) => Number(x.active) - Number(y.active));
  for (const c of changed) out.push({ type: c.type, subject: { agent_id: c.data.agent_id }, data: c.data, origin: BOX });
  out.push(...sentinelEvents);

  out.push(...listChanges(prev.worktrees, next.worktrees, 'worktree_id', 'worktree').filter((e) => e.type.endsWith('.updated')));
  out.push(...listChanges(prev.parked, next.parked, 'pin_id', 'parked').filter((e) => e.type.endsWith('.updated')));

  if (next.sysop) {
    const pick = (s) => (s ? Object.fromEntries(SYSOP_STATE.map((k) => [k, s[k]])) : null);
    if (!same(pick(prev.sysop), pick(next.sysop))) {
      out.push({ type: 'sysop.state', subject: {}, data: pick(next.sysop), origin: SYSOP });
    }
    out.push(...goalChanges(prev.sysop?.goals, next.sysop.goals, prevMeta?.goalNotes, nextMeta?.goalNotes));
  }
  const prevNotifies = new Set((prevMeta?.notifies || []).map((n) => n.id));
  for (const n of nextMeta?.notifies || []) {
    if (!n || !n.id || prevNotifies.has(n.id)) continue;
    out.push({
      type: 'sysop.notify',
      subject: n.agent_id ? { agent_id: n.agent_id } : {},
      data: { text: n.text, level: n.level, severity: n.severity },
      origin: SYSOP,
    });
  }
  out.push(...pendingChanges(prev.pending, next.pending, next.sysop?.goals, now, nextMeta?.approvalResolutions));
  // The Studio's or the cockpit's theme family changed (1.12): one box.theme, never for the first look at it.
  if (prevMeta?.theme && nextMeta?.theme && prevMeta.theme !== nextMeta.theme) {
    out.push({ type: 'box.theme', subject: {}, data: { theme: nextMeta.theme }, origin: BOX });
  }

  for (const id of before.keys()) {
    if (!after.has(id)) out.push({ type: 'agent.removed', subject: { agent_id: id }, data: { agent_id: id }, origin: BOX });
  }
  out.push(...listChanges(prev.worktrees, next.worktrees, 'worktree_id', 'worktree').filter((e) => e.type.endsWith('.removed')));
  out.push(...listChanges(prev.parked, next.parked, 'pin_id', 'parked').filter((e) => e.type.endsWith('.removed')));
  out.push(...folders.filter((e) => e.type.endsWith('.removed')));
  return out;
}

/**
 * The journal of one gateway process. `read()` gives the contract's Snapshot now (its seq fields are the journal's);
 * `update()` compares it with the last, journals the difference and tells the listeners. Never throws: a failure to read
 * the box is logged and the journal waits for the next update, so it cannot break the Studio.
 */
export function createJournal({ epoch, read, now = () => Date.now(), keep = JOURNAL_KEEP, log = () => {} }) {
  let n = 0;
  let last = null;
  const events = [];
  const listeners = new Set();
  const seq = (k) => `${epoch}:${k}`;
  const iso = (ms) => {
    const s = new Date(ms).toISOString();
    return s.endsWith('.000Z') ? `${s.slice(0, -5)}Z` : s;
  };
  const stamp = (snapshot) => ({ ...snapshot, seq: seq(n), epoch, head_seq: seq(n) });

  function update() {
    let next;
    try {
      next = read(seq(n));
    } catch (err) {
      log(`mobile: the journal could not read the box: ${err && err.message ? err.message : err}`);
      return [];
    }
    if (!last) {
      last = next;
      return [];
    }
    const t = now();
    const added = diffSnapshots(last, next, { now: t }).map((e) => {
      n += 1;
      return { v: 1, seq: seq(n), ts: iso(t), type: e.type, subject: e.subject, data: e.data, origin: e.origin };
    });
    last = next;
    if (added.length === 0) return added;
    events.push(...added);
    if (events.length > keep) events.splice(0, events.length - keep);
    for (const listener of listeners) {
      try {
        listener(added);
      } catch (err) {
        log(`mobile: a journal listener failed: ${err && err.message ? err.message : err}`);
      }
    }
    return added;
  }

  return {
    epoch,
    head: () => seq(n),
    update,

    /** The Snapshot at the head, fresh: what GET /snapshot answers, so its head_seq and the journal agree. */
    snapshot() {
      update();
      return stamp(last || read(seq(n)));
    },

    /** The events after `since` (`<epoch>:<n>`), or the reason to load /snapshot instead (reset). */
    since(since) {
      const m = /^([a-z0-9]{1,16}):(\d+)$/.exec(since || '');
      if (!m || m[1] !== epoch) return { reset: 'new_epoch' };
      const from = Number(m[2]);
      if (from > n) return { reset: 'new_epoch' }; // a seq this journal never gave
      if (from === n) return { events: [] };
      const first = events.length ? Number(events[0].seq.split(':')[1]) : n + 1;
      if (from + 1 < first) return { reset: 'too_old' };
      return { events: events.filter((e) => Number(e.seq.split(':')[1]) > from) };
    },

    /** Calls `fn(events)` for each batch journalled from now; answers the way to stop. */
    listen(fn) {
      listeners.add(fn);
      return () => listeners.delete(fn);
    },
  };
}
