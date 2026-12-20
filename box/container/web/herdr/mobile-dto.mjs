// The Studio's snapshot (session-hub buildSnapshot) as the /m/v1 contract's Snapshot (contracts/m-v1/schemas/snapshot):
// the façade's DTOs in one file (mobile/docs/architecture/10-box-changes.md, B2), so the Studio keeps its own JSON free to
// change. Every field the contract names, no other; the box's tests check the output against the schemas.

import { detectAgent, resolveAgent } from './agents.mjs';
import { briefingHeadline } from './attention-engine.mjs';
import { THEME_ORDER } from './themes.mjs';

const STATE = new Set(['idle', 'working', 'blocked', 'stalled', 'done', 'error']);
const DIALOG_KINDS = new Set(['permission', 'question', 'auth', 'other']);
const DIALOG_RISKS = new Set(['low', 'medium', 'high']);
const DIALOG_OPTION_STYLES = new Set(['primary', 'secondary', 'danger']);
const NOTIFY_LEVELS = new Set(['ok', 'warn', 'urgent']);
const SEQ_RE = /^[a-z0-9]{1,16}:\d+$/;
const AGENT_ID_RE = /^t[0-9a-z]+$/;
const CONTRACT_ID = /^[A-Za-z0-9._:-]{1,80}$/;
export const MOBILE_META = Symbol.for('swarmbox.mobile.meta');
const CLIENT_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
export const isClientId = (v) => typeof v === 'string' && CLIENT_ID.test(v);
/** The box's theme family as the contract names it (m-v1 1.12 `meta.theme`, `box.theme`), or null for one it does not. */
export const mobileTheme = (v) => (THEME_ORDER.includes(v) ? v : null);
const clientId = (v) => (isClientId(v) ? v : null);

const str = (v) => (typeof v === 'string' ? v : null);
const nonEmpty = (v) => (typeof v === 'string' && v.trim() ? v : null);
const int = (v) => (typeof v === 'number' && Number.isFinite(v) ? Math.round(v) : null);
const obj = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : null);
const arr = (v) => (Array.isArray(v) ? v : []);

/** RFC 3339 in UTC with a Z, without milliseconds when they are zero (as the contract's examples). */
export function isoTime(ms) {
  const s = new Date(ms).toISOString();
  return s.endsWith('.000Z') ? `${s.slice(0, -5)}Z` : s;
}
const fromMs = (v) => (typeof v === 'number' && v > 0 ? isoTime(v) : null);
const fromSeconds = (v) => (typeof v === 'number' && v > 0 ? isoTime(Math.round(v * 1000)) : null);

// The contract's closed set of agent kinds (contracts/m-v1/schemas/agent.schema.json): an agent of the registry outside it
// is `other`, a terminal that runs none is a `shell`.
const CONTRACT_KINDS = new Set(['claude', 'codex', 'opencode', 'agy']);
const kindOfId = (id) => (!id ? 'shell' : CONTRACT_KINDS.has(id) ? id : 'other');

/** The agent a terminal runs, as the Studio detects it (agents.mjs detectAgent: status, then foreground, then label). */
const agentKind = (t, env) => kindOfId(detectAgent(t, {}, env));

/** A stable folder id for a path: two 32-bit hashes (the same as the app's reading of the Studio, for one id per path). */
export function folderId(key) {
  let a = 5381;
  let b = 52711;
  for (let i = 0; i < key.length; i += 1) {
    const c = key.charCodeAt(i);
    a = (a * 33 + c) % 0x100000000;
    b = (b * 31 + c) % 0x100000000;
  }
  return `f_${a.toString(16).padStart(8, '0')}${b.toString(16).padStart(8, '0')}`;
}

function homeRelative(p, home) {
  if (home) {
    if (p === home) return '~';
    if (p.startsWith(`${home}/`)) return `~${p.slice(home.length)}`;
  }
  return p.startsWith('/') ? p : `/${p}`;
}

const basename = (p) => p.split('/').filter(Boolean).pop() || '/';
const pinId = (v) => (typeof v === 'string' && /^p_[0-9a-f]{6}$/.test(v) ? v : null);
const fn = (v) => {
  const clean = String(v || 'step').toLowerCase().replace(/[^a-z0-9_]/g, '_');
  return /^[a-z]/.test(clean) ? clean : 'step';
};

/**
 * The contract's Snapshot of `s` (buildSnapshot()). `seq` is the journal's head; `now` the box's time (ms); `home` the box
 * user's home, shown as ~.
 */
export function mobileSnapshot(s, { seq, now, home = s.home, env = process.env, readState = null }) {
  const sysop = obj(s.sysop);
  const context = obj(sysop?.context);
  const sessions = obj(context?.sessions) || {};
  const contextRepos = arr(context?.repos).map(obj).filter(Boolean);
  const repoStatuses = obj(s.repo_statuses) || {};
  const active = str(s.active);
  const summaries = obj(s.summaries) || {};
  const sentinel = obj(s.sentinel) || {};
  const sentinelDialogs = obj(sentinel.dialogs) || {};
  const sentinelStalled = obj(sentinel.stalled) || {};
  const stalledInfo = {};
  const folders = new Map();

  function folderFor({ repoRoot, repoName, branch, cwd }) {
    const id = folderId(repoRoot ? `repo:${repoRoot}` : `dir:${cwd}`);
    if (!folders.has(id)) {
      const status = repoRoot ? obj(repoStatuses[repoRoot]) : null;
      const ctx = repoName ? contextRepos.find((r) => r.repo === repoName) : null;
      folders.set(id, {
        folder_id: id,
        name: repoName || basename(cwd),
        path: homeRelative(repoRoot || cwd, home),
        git: Boolean(repoRoot),
        branch: str(status?.branch) || branch || null,
        uncommitted: int(status?.uncommitted_count),
        ahead: int(status?.ahead_origin),
        behind: int(status?.behind_origin),
        upstream: nonEmpty(status?.upstream),
        context: ctx
          ? {
              state: ['ready', 'writing', 'stuck', 'failed'].includes(ctx.state) ? ctx.state : 'failed',
              written_at: ctx.state === 'ready' ? fromMs(ctx.at) : null,
            }
          : null,
      });
    }
    return id;
  }

  const agents = [];
  for (const t of arr(s.terminals).map(obj).filter(Boolean)) {
    const address = str(t.address);
    if (!address || !/^t[0-9a-z]+$/.test(address)) continue;
    const labels = obj(t.labels) || {};
    const status = obj(t.status);
    const fg = obj(t.foreground);
    const repo = obj(t.repo);
    const cwd = str(fg?.cwd) || str(t.cwd) || home || '/';
    const rawState = STATE.has(status?.state) ? status.state : 'idle';
    const dialog = mobileDialog(sentinelDialogs[address]);
    const stallRaw = obj(sentinelStalled[address]);
    const isStalled = Boolean(stallRaw) && rawState !== 'blocked' && rawState !== 'done' && rawState !== 'error';
    const state = isStalled ? 'stalled' : (dialog && rawState !== 'done' && rawState !== 'error' ? 'blocked' : rawState);
    if (isStalled) {
      const silentFor = int(stallRaw.silent_for_s);
      stalledInfo[address] = {
        silent_for_s: silentFor !== null && silentFor >= 1 ? silentFor : 600,
        last_activity: nonEmpty(stallRaw.last_activity),
      };
    }
    const session = obj(sessions[address]);
    const wtBranch = str(labels['swarmbox.branch']);
    agents.push({
      agent_id: address,
      index: agents.length + 1,
      title: nonEmpty(labels['swarmbox.title']) || nonEmpty(t.title) || str(t.name) || address,
      kind: agentKind(t, env),
      state,
      progress: int(status?.progress) === null ? null : Math.min(100, Math.max(0, int(status.progress))),
      message: nonEmpty(status?.msg),
      blocked_kind: state === 'blocked' ? (nonEmpty(status?.kind) || (dialog ? dialog.kind : null)) : null,
      // while idle, how many things the turn left running (agents.mjs effectiveStatus: Claude Code's "1 shell still running")
      background: state === 'idle' && Number.isInteger(status?.background) && status.background > 0 ? status.background : null,
      program: nonEmpty(fg?.name),
      cwd: homeRelative(cwd, home),
      folder_id: folderFor({ repoRoot: str(repo?.root), repoName: str(repo?.name), branch: nonEmpty(repo?.branch), cwd }),
      branch: nonEmpty(repo?.branch),
      worktree: labels['swarmbox.worktree'] && wtBranch ? { branch: wtBranch, base: str(labels['swarmbox.base']) || 'main' } : null,
      context: !session
        ? null
        : session.off === true
          ? 'off'
          : session.waiting === true
            ? 'preparing'
            : session.context
              ? 'ready'
              : 'none',
      is_active: address === active,
      state_since: fromMs(t.status_ms),
      pin_id: pinId(labels['swarmbox.pin_id']),
      summary: mobileSummary(summaries[address]), // the sysop's summary of the tab (box/docs/sysop-design.md, "Tab summaries")
      dialog,
    });
  }

  const worktrees = arr(s.worktrees)
    .map(obj)
    .filter((w) => w && str(w.id) && str(w.branch))
    .map((w) => ({
      worktree_id: w.id,
      folder_id: folderFor({ repoRoot: str(w.repo_root), repoName: str(w.repo_name), cwd: str(w.repo_root) || '/' }),
      branch: w.branch,
      base: str(w.base) || 'main',
      ahead: int(w.ahead) ?? 0,
      uncommitted: int(w.uncommitted_count) ?? 0,
      can_merge: w.can_merge === true,
      conflicts: arr(w.conflict_files).length,
      created_at: fromSeconds(w.created_at) || isoTime(now),
    }));

  const parked = arr(s.pins)
    .map(obj)
    .filter((p) => p && p.parked === true && pinId(p.id))
    .map((p) => {
      const cwd = homeRelative(str(p.cwd) || home || '/', home);
      const wt = obj(p.worktree);
      return {
        pin_id: p.id,
        title: nonEmpty(p.title) || str(p.agent) || 'session',
        kind: kindOfId(resolveAgent(str(p.agent), env)),
        cwd,
        folder_id: [...folders.values()].find((f) => f.path === cwd)?.folder_id || null,
        resume: p.resume === 'fresh' ? 'fresh' : 'continue',
        missing_cwd: p.missing_cwd === true,
        worktree: wt && str(wt.branch) ? { branch: wt.branch, base: str(wt.base) || 'main' } : null,
      };
    });

  const ids = new Set(agents.map((a) => a.agent_id));
  const tab = (v) => (typeof v === 'string' && ids.has(v) ? v : null);

  const goalNotes = {};
  const approvalResolutions = {};
  for (const t of arr(sysop?.turns).map(obj).filter((x) => x && str(x.id))) {
    const notes = arr(t.notes).map(nonEmpty).filter(Boolean);
    if (notes.length) goalNotes[t.id] = notes;
    for (const a of arr(t.approvals).map(obj).filter(Boolean)) {
      if (str(a.approval_id)) {
        approvalResolutions[a.approval_id] = {
          outcome: nonEmpty(a.outcome),
          decided_by: nonEmpty(a.decided_by),
        };
      }
    }
  }

  const notifies = [];
  const seenNotifyIds = new Set();
  const rawSysEvents = arr(sysop?.events).length ? arr(sysop.events) : arr(sysop?.system_events);
  for (const ev of rawSysEvents.map(obj).filter(Boolean)) {
    if (ev.kind !== 'notify') continue;
    const text = nonEmpty(ev.text);
    if (!text) continue;
    const id = nonEmpty(ev.id) || `notify-${ev.ts || 0}-${text.slice(0, 24)}`;
    if (seenNotifyIds.has(id)) continue;
    seenNotifyIds.add(id);
    const level = NOTIFY_LEVELS.has(ev.level) ? ev.level : 'ok';
    const severity = level === 'urgent' ? 'p0' : level === 'warn' ? 'p1' : 'p2';
    notifies.push({ id, text, level, severity, agent_id: tab(ev.tab) });
  }

  const out = {
    server_time: isoTime(now),
    seq,
    epoch: seq.split(':')[0],
    head_seq: seq,
    active_agent_id: tab(active),
    agents,
    folders: [...folders.values()],
    worktrees,
    parked,
    sysop: sysop ? mobileSysop(sysop, tab) : null,
    pending: mobilePending(sysop, tab),
  };
  if (out.sysop && out.sysop.up && !out.sysop.sentence) {
    out.sysop.sentence = briefingHeadline(out);
  }
  if (readState && typeof readState === 'object') {
    if (typeof readState.seen_seq === 'string' && SEQ_RE.test(readState.seen_seq)) {
      out.seen_seq = readState.seen_seq;
    }
    if (readState.seen_agents && typeof readState.seen_agents === 'object' && !Array.isArray(readState.seen_agents)) {
      const clean = {};
      for (const [k, v] of Object.entries(readState.seen_agents)) {
        if (AGENT_ID_RE.test(k) && typeof v === 'string' && RFC3339_Z.test(v)) {
          clean[k] = v;
        }
      }
      if (Object.keys(clean).length > 0) out.seen_agents = clean;
    }
  }
  Object.defineProperty(out, MOBILE_META, {
    value: { goalNotes, approvalResolutions, stalledInfo, notifies, theme: mobileTheme(s.theme) },
    enumerable: false,
  });
  return out;
}

/** A sentinel dialog entry as the contract's DialogDescriptor (dialog.schema.json), or null when invalid. */
export function mobileDialog(v) {
  const x = obj(v);
  if (!x) return null;
  const dialog_id = nonEmpty(x.dialog_id);
  const title = nonEmpty(x.title);
  if (!dialog_id || dialog_id.length > 128 || !title) return null;
  const kind = DIALOG_KINDS.has(x.kind) ? x.kind : 'other';
  const detail = typeof x.detail === 'string' ? x.detail : null;
  const risk = DIALOG_RISKS.has(x.risk) ? x.risk : 'medium';
  const options = [];
  for (const raw of arr(x.options)) {
    const o = obj(raw);
    if (!o) continue;
    const id = nonEmpty(o.id) || nonEmpty(o.option_id);
    const label = nonEmpty(o.label);
    if (!id || id.length > 128 || !label) continue;
    options.push({
      id,
      label,
      style: DIALOG_OPTION_STYLES.has(o.style) ? o.style : 'secondary',
    });
  }
  const fallback = x.fallback === 'raw_lens' ? 'raw_lens' : null;
  return { dialog_id, kind, title, detail, risk, options, fallback };
}

const ATTENTION = new Set(['none', 'waiting', 'failed', 'review']);
const TRIGGERS = new Set(['turn', 'done', 'blocked', 'cwd', 'asked', 'catchup']);
const RFC3339_Z = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/;

/** An entry of summaries.json as the contract's Summary (summary.schema.json), or null when any field is not the contract's. */
export function mobileSummary(v) {
  const x = obj(v);
  if (!x) return null;
  const at =
    typeof x.at === 'number' && Number.isFinite(x.at) && x.at > 0
      ? isoTime(Math.round(x.at * 1000))
      : typeof x.at === 'string' && RFC3339_Z.test(x.at) && Number.isFinite(Date.parse(x.at))
        ? x.at
        : null;
  const length = typeof x.text === 'string' ? [...x.text].length : 0;
  if (length < 1 || length > 300 || !ATTENTION.has(x.attention) || !at || !TRIGGERS.has(x.trigger) || !STATE.has(x.state) ||
    !Number.isInteger(x.prompt) || x.prompt < 1) {
    return null;
  }
  return { text: x.text, attention: x.attention, at, trigger: x.trigger, state: x.state, prompt: x.prompt };
}

const SYSOP_STATE = { 'allow?': 'approval', sending: 'countdown' };
const SOURCES = new Set(['app', 'app.voice', 'app.explain', 'web', 'ui', 'panel', 'cockpit', 'voice', 'cli', 'agent', 'schedule', 'trigger']);
const GOAL_STATE = { queued: 'queued', running: 'running', waiting_approval: 'waiting', done: 'done', stopped: 'stopped', failed: 'failed' };
// why a failed goal failed (1.16), from the sysop's stable codes (service.ERROR_CODES): the brain breaker's goal (brain_paused_*)
// says the brain's login or quota
const ERROR_CODES = {
  lost: 'lost',
  queue_full: 'queue_full',
  service_stopped: 'service_stopped',
  disk_full: 'disk_full',
  internal: 'internal',
  brain_paused_login: 'brain_login',
  brain_paused_quota: 'brain_quota',
  // the brain's own failure before the breaker trips (brain.error_fields), and a turn that did not finish (1.17)
  brain_login: 'brain_login',
  brain_quota: 'brain_quota',
  brain_overloaded: 'brain_overloaded',
  brain_timeout: 'brain_timeout',
  brain_exit: 'brain_exit',
  brain_error: 'brain_error',
  incomplete: 'incomplete',
};

// The Studio's window (sysop-store.mjs chatWindow) in the 15 goals the contract allows: the oldest quiet or repeated runs go first, so a
// long loop never pushes the user's own turns, or a run with news, out of the phone's conversation (G35)
const PHONE_GOALS = 15;
export function phoneWindow(turns) {
  let extra = turns.length - PHONE_GOALS;
  if (extra <= 0) return turns;
  const filler = (t) => Boolean(nonEmpty(t.automation) && t.running !== true && t.state === 'done' && (t.quiet === true || t.same_as_prev === true));
  const out = turns.filter((t) => !(extra > 0 && filler(t) && extra-- > 0));
  return out.slice(-PHONE_GOALS);
}

function mobileSysop(s, tab) {
  const autonomy = obj(s.settings)?.autonomy;
  const state = SYSOP_STATE[s.state] || s.state;
  const goals = phoneWindow(arr(s.turns).map(obj).filter((t) => t && str(t.id)))
    .map((t) => mobileGoal(t, tab));
  return {
    up: s.up === true,
    bus: ['connected', 'down', 'stopped'].includes(s.bus) ? s.bus : 'down',
    state: ['off', 'idle', 'queued', 'working', 'approval', 'countdown', 'done', 'stopped', 'failed'].includes(state) ? state : 'idle',
    sentence: String(s.sentence || '').slice(0, 160),
    autonomy: ['confirm-all', 'confirm-risky', 'auto', 'full-auto'].includes(autonomy) ? autonomy : 'full-auto',
    queue_len: int(s.queue_len) ?? 0,
    goals,
  };
}

function mobileGoal(t, tab) {
  const actions = arr(t.actions).map(obj).filter(Boolean);
  const running = t.running === true;
  const automation = nonEmpty(t.automation);
  // a timer run (1.15): its automation's name, its run number and whether it ended with nothing new, only on a goal of an
  // automation (never null: a goal written before them simply has none of what it lacks)
  const name = automation && nonEmpty(t.automation_name);
  const run = automation && int(t.run);
  const timer = automation
    ? {
        ...(name ? { automation_name: name.slice(0, 80) } : {}),
        ...(run >= 1 ? { automation_run: run } : {}),
        quiet: t.quiet === true,
        // 1.16: a run that ran late, after the sysop was down past its time
        ...(t.late === true ? { late: true } : {}),
      }
    : {};
  const state = GOAL_STATE[t.state] || (running ? 'running' : 'done');
  // 1.16: a failed goal's code, which the app words in its own language (reply keeps the box's English sentence)
  const code = state === 'failed' && Object.hasOwn(ERROR_CODES, t.error_code) ? ERROR_CODES[t.error_code] : '';
  // 1.17: when the brain's quota comes back (the store's error_until, ms), beside brain_quota only
  const until = code === 'brain_quota' && Number(t.error_until) > 0 ? fromMs(Number(t.error_until)) : null;
  const errorCode = code ? { error_code: code, ...(until ? { error_until: until } : {}) } : {};
  return {
    goal_id: t.id,
    client_id: clientId(t.client_id),
    text: nonEmpty(t.prompt) || nonEmpty(t.ui_label) || '…',
    source: SOURCES.has(t.source) ? t.source : 'other',
    target_agent_id: tab(t.live_target),
    automation_id: automation,
    ...timer,
    state,
    created_at: fromMs(t.started) || isoTime(0),
    ended_at: fromMs(t.ended),
    reply: nonEmpty(t.reply),
    ...errorCode,
    steps: actions.map((a, i) => ({
      step_id: `${t.id}.${i + 1}`,
      goal_id: t.id,
      fn: fn(a.fn),
      label: nonEmpty(a.label) || str(a.fn) || 'step',
      agent_id: tab(a.tab),
      state: a.ok === true ? 'ok' : a.ok === false ? 'failed' : running && i === actions.length - 1 ? 'running' : 'ok',
      at: fromMs(a.ts) || isoTime(0),
    })),
  };
}

function mobilePending(s, tab) {
  if (!s) return { approvals: [], questions: [] };
  const p = obj(s.pending);
  const q = obj(s.question);
  const goalId = str(s.goal_id);
  const options = arr(q?.options).map(nonEmpty).filter(Boolean);
  return {
    approvals:
      p && str(p.id) && goalId
        ? [
            {
              approval_id: p.id,
              goal_id: goalId,
              agent_id: tab(p.tab),
              mode: p.mode === 'veto' ? 'countdown' : 'approval',
              risk: ['low', 'medium', 'high'].includes(p.risk) ? p.risk : 'high',
              reasons: arr(p.reasons).map(nonEmpty).filter(Boolean).slice(0, 8),
              action: fn(p.kind || 'run'),
              text: nonEmpty(p.text) || '…',
              deadline: fromSeconds(p.deadline),
              state: 'pending',
            },
          ]
        : [],
    questions:
      q && str(q.id)
        ? [
            {
              question_id: q.id,
              goal_id: str(q.goal) || goalId || 'goal',
              text: nonEmpty(q.question) || '…',
              options: options.length === 1 || options.length > 4 ? [] : options,
              deadline: fromSeconds(q.deadline),
              state: 'pending',
              answer: null,
            },
          ]
        : [],
  };
}
