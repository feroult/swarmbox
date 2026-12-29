// A bot as bots-v1 tells it (contracts/bots-v1), in the shape the panel of the pages and of the cockpit draw. No state, no disk: `panelOf` of the same
// view gives the same panel, but for a turn that ended a moment ago, which is shown as ended for ENDED_SHOWN_MS.
import { createHash } from 'node:crypto';

const ENDED_SHOWN_MS = 10000;
const OVER = new Set(['done', 'stopped', 'failed']);
const DOWN = { crashed: 'crashloop', restarting: 'restarting' };
const EVENTS = 40;

const ms = (iso) => (iso ? Date.parse(iso) : 0);
const pathOf = (place, home) => (place ? `${place.root === 'home' ? home : ''}${place.path ? `/${place.path}` : ''}` || '/' : '');
const compact = (row) => Object.fromEntries(Object.entries(row).filter(([, v]) => !(v === '' || v === false || v === null || v === undefined || (typeof v === 'object' && !Object.keys(v).length))));
const actOf = (action) => (action ? { fn: action.name, args: action.args } : null);

// What it did and what it is doing, in English: for the cockpit. A page words the name and the arguments in its own language (sysop.act_*).
export function didWords({ name, args: a }) {
  const tab = a.tab || '';
  switch (name) {
    case 'box_state': return a.section === 'system' ? 'checked system state' : 'checked workspace state';
    case 'read_tab': return tab ? `read tab ${tab}` : 'read active tab';
    case 'read_agent_activity': return tab ? `read the activity of ${tab}` : 'read the active agent\'s activity';
    case 'read_file': return a.path ? `read ${a.path}` : 'read a file';
    case 'box_info': return 'checked box health';
    case 'tab':
      switch (a.action) {
        case 'open': return `opened tab ${a.name || a.agent || 'shell'}${a.worktree ? ' (worktree)' : ''}`;
        case 'focus': return `switched to ${tab || 'a tab'}`;
        case 'rename': return `renamed ${tab || 'tab'} → ${a.title || ''}`;
        case 'close': return `closed tab ${tab}`.trim();
        case 'wake': return `woke ${a.session || 'session'}`;
        default: return `tab ${a.action || ''}`.trim();
      }
    case 'worktree': return `worktree ${a.action || 'status'}${a.target || tab ? ` on ${a.target || tab}` : ''}`;
    case 'run': return `run: ${a.command || ''}`;
    case 'input': return `keys: ${a.text || ''}`;
    case 'wait': return `waited ${a.until ? `for "${a.until}"${tab ? ` in ${tab}` : ''}` : tab ? `on ${tab}` : 'for output'}`;
    case 'schedule': case 'trigger': case 'note': return [name, a.action, a.name || a.id].filter(Boolean).join(' ');
    case 'notify': return a.text ? `notified you: ${a.text}` : 'notified you';
    case 'ask': return a.text ? `asked you: ${a.text}` : 'asked you';
    case 'answer': return 'answered your message';
    default: return name;
  }
}
export function doingWords(action) {
  if (!action) return 'Thinking…';
  const { name, args: a } = action;
  const what = { box_state: 'Inspecting the box', box_info: 'Inspecting the box', read_tab: 'Reading', read_agent_activity: 'Reading', read_file: 'Reading', notify: 'Notifying you', ask: 'Asking you', wait: 'Waiting', input: 'Sending keys', run: 'Running' }[name];
  const at = a.tab || a.target || a.path || a.name || a.title || '';
  return `${what || [name, a.action].filter(Boolean).join(' ')}${at ? ` → ${at.slice(0, 48)}` : '…'}`;
}

const stepOf = (s) => ({
  ts: ms(s.at), ok: s.outcome !== 'failed', outcome: s.outcome, summary: s.summary, ...(s.refusal ? { code: s.refusal.code, fields: s.refusal.fields } : {}),
  fn: s.action.name, tab: s.tab || '', act: actOf(s.action),
});

/** The code of a failure as the panel words it; '' for one it only knows as a sentence. */
const causeOf = (p) => (!p || p.code === 'failed' ? {} : { error_code: p.code, ...(p.until ? { error_until: ms(p.until) } : {}), ...(p.fields.status === undefined ? {} : { error_status: p.fields.status }) });

function turnOf(t, thread) {
  const running = !OVER.has(t.state) && t.state !== 'queued' && thread.turn_id === t.id && thread.state !== 'off';
  const quiet = t.quiet && t.state === 'done';
  const r = t.run;
  const failed = t.problem && (!t.reply || t.problem.code === 'incomplete') ? t.problem : null;
  return {
    id: t.id, client_id: t.request_id || '', source: t.source, ui_label: t.command || '', prompt: t.text, state: t.state === 'waiting' ? 'waiting_approval' : t.state,
    started: ms(t.started_at || t.created_at), ended: ms(t.ended_at), running, quiet: t.quiet, same_as_prev: t.repeated, ...(t.changed ? { changed: true } : {}), ...(t.folded ? { folded: t.folded } : {}),
    automation: r ? r.routine_id : '', automation_name: r ? r.name : '', automation_kind: r ? r.kind : '', run: r ? r.number : 0,
    ...(r ? {
      run_of: r.of || 0, every: r.every || 0, cron: r.cron || '', at: ms(r.at), until: ms(r.until), reason: r.reason, follow: r.follow, late: r.late,
      about: r.about, about_lang: r.about_language, asked: r.asked, t: ms(t.ended_at || t.started_at || t.created_at),
    } : {}),
    actions: t.steps.map(stepOf), approvals: t.decisions.map((d) => ({ approval_id: d.ask_id, outcome: d.outcome, decided_by: d.by })),
    live_act: running ? actOf(t.doing) : null, live_action: running ? doingWords(t.doing) : '', live_target: running && t.doing ? t.doing.args.tab || t.doing.args.name || '' : '',
    notes: t.notes, asides: quiet ? [] : t.asides.map((a) => ({ ts: ms(a.at), kind: a.kind === 'said' ? 'say' : 'text', text: a.text })),
    reply: t.reply || (t.problem ? t.problem.message : ''), error_code: '', ...causeOf(failed), ...(failed && !t.reply ? { error_raw: failed.message } : {}), stopped_by: t.stopped_by || '',
  };
}

const pendingOf = (a) => (a ? { id: a.id, mode: a.mode === 'countdown' ? 'veto' : 'approve', kind: a.action || '', risk: a.risk || '', tab: a.tab || '', text: a.text, deadline: a.deadline ? ms(a.deadline) / 1000 : null, reasons: a.reasons } : null);
const questionOf = (a) => (a ? { id: a.id, goal: a.turn_id, question: a.text, options: a.options.slice(0, 4), deadline: ms(a.deadline) / 1000 } : null);

/** The words of what a thread is doing: { state, sentence, error_code }. */
function doing(thread, turn, pending, now) {
  if (thread.state === 'off') return ['off', ''];
  if (pending) return [pending.mode === 'veto' ? 'sending' : 'allow?', pending.text];
  if (turn && OVER.has(turn.state) && now - ms(turn.ended_at) <= ENDED_SHOWN_MS && !thread.queue.length) {
    const p = turn.reply ? null : turn.problem;
    return [turn.state, turn.reply || (p && p.message) || turn.state, causeOf(p).error_code];
  }
  switch (thread.state) {
    case 'working': return ['working', doingWords(turn && turn.doing)];
    case 'waiting': return thread.asks.length ? ['working', doingWords(turn && turn.doing)] : ['allow?', turn ? turn.text : ''];
    case 'queued': return ['queued', `${thread.queue.length} queued`];
    default: return [thread.state, ''];
  }
}

function sessionOf(thread, turnsById, now) {
  const turns = thread.turns.map((id) => turnsById.get(id)).filter(Boolean);
  const turn = turnsById.get(thread.turn_id);
  const pending = pendingOf(thread.asks.find((a) => a.kind === 'approval'));
  const [state, sentence, code = ''] = doing(thread, turn, pending, now);
  return {
    id: thread.id, name: thread.name, scope: thread.scope || 'all', autonomy: thread.autonomy, archived: thread.archived, created: ms(thread.created_at), state, sleeping: thread.state === 'sleeping',
    sentence: sentence.slice(0, 160), error_code: code, goal_id: thread.turn_id || '', pending, question: questionOf(thread.asks.find((a) => a.kind === 'question')),
    queue: thread.queue.map((q) => ({ id: q.turn_id, source: q.source, text: q.text, queued: ms(q.queued_at), automation_name: q.run ? q.run.name : '', run: q.run ? q.run.number : 0 })),
    queue_len: thread.queue.length, preview: thread.preview, turns: turns.map((t) => turnOf(t, thread)),
  };
}

function routineOf(r) {
  return {
    id: r.id, kind: r.kind, state: r.state, desc: r.how, prompt: r.prompt, about: r.about, about_lang: r.about_language, asked: r.asked, name: r.name, every: r.every || 0, cron: r.cron || '', at: ms(r.at),
    when: r.when || '', tab: r.tab || '', label: r.tab_name, text: r.match, runs: r.runs.all, ok_runs: r.runs.ok, failed_runs: r.runs.failed, counted: r.runs.counted, max_runs: r.runs.most || 0,
    next: ms(r.next_at), last: ms(r.last_at), expires: ms(r.expires_at), ended: ms(r.ended_at), why: r.why, paused_by: r.paused_by || '', paused_until: ms(r.paused_until), brain_back: ms(r.resumed_at),
    history: r.history.map((h) => compact({ run: h.number, t: ms(h.at), state: h.state, quiet: h.quiet, summary: h.summary, news: h.said, same_as_prev: h.repeated, ...causeOf(h.problem) })),
  };
}

const TIMES = ['until', 'at', 'base_at'];
const PATHS = ['top', 'cwd', 'dir', 'file', 'kept'];
/** An entry of the history as a line of the Events tab. */
export function eventOf({ id, kind, at, data }, home) {
  const row = { ...data, id, kind, ts: ms(at) };
  for (const k of TIMES) if (row[k]) row[k] = ms(row[k]);
  for (const k of PATHS) if (row[k] && row[k].root) row[k] = pathOf(row[k], home);
  if (kind === 'automation' && row.text) row.text = row.text.slice(0, 60); // worded from its fields; the text is for the bot
  if (data.run && typeof data.run === 'object') Object.assign(row, { run: data.run.number, run_name: data.run.name, run_t: ms(data.run.ended_at) });
  return compact(row);
}

/** What the box knows of its repositories (`live`: the addresses of the open tabs). */
function contextOf(r, live, home) {
  if (!r) return null;
  return {
    on: r.on,
    repos: r.items.map((x) => ({
      key: x.id, repo: x.name, top: pathOf(x.folder, home), base: x.commit.slice(0, 12), at: ms(x.written_at), state: x.state,
      call: x.last_call && { phase: x.last_call.phase, ts: ms(x.last_call.at), reason: x.last_call.reason, error: x.last_call.error, retry_min: x.last_call.retry_minutes, tab: x.last_call.tab || '', commit: x.last_call.commit },
    })),
    sessions: Object.fromEntries(r.sessions.filter((s) => live.has(s.tab)).map((s) => [s.tab, {
      tab: s.tab, agent: s.agent, cwd: pathOf(s.folder, home), repo: s.repository, key: s.repository_id || '', commit: s.commit, context: s.given, base: s.written_commit, base_at: ms(s.written_at),
      changes: s.changed_files, ...Object.fromEntries(['skipped', 'off', 'failed', 'waiting'].map((k) => [k, s.outcome === k])), reason: s.reason, at: ms(s.at),
    }])),
  };
}

function loginOf(l) {
  if (!l) return null;
  const a = l.attempt;
  return {
    via: l.via === 'host' ? 'env' : l.via, connect: l.can_connect, ...(l.account === null ? {} : { oauth: l.account }), ...(l.saved_at ? { saved: ms(l.saved_at) } : {}),
    ...(a ? { session: { id: a.id, state: a.state, ...(a.url ? { url: a.url } : {}), ...(a.problem ? { error: a.problem } : {}), updated: ms(a.changed_at) } } : {}),
  };
}

/** The steps of the last turn, one line each: the cockpit's panel. */
function stepsOf(turn, t) {
  if (!turn) return [];
  const over = turn.ended || turn.started;
  return [
    { ts: turn.started, kind: 'goal', text: turn.ui_label || turn.prompt }, ...t.steps.map((s) => ({ ts: ms(s.at), kind: s.outcome === 'failed' ? 'err' : 'info', text: didWords(s.action) })),
    ...turn.notes.map((text) => ({ ts: turn.started, kind: 'ok', text })), { ts: over, kind: { done: 'ok', stopped: 'warn' }[turn.state] || 'err', text: turn.reply },
  ].filter((s) => s.text).slice(-40);
}

/** The agents that wait for an answer in their own terminal, which are not the bot's. */
const blockedOf = (terminals) => terminals.filter((t) => t.status && t.status.state === 'blocked' && !(t.labels && t.labels['swarmbox.role']))
  .map((t) => ({ terminal: t.address, name: t.name || t.address, msg: t.status.msg || 'Program is waiting for input', kind: t.status.kind || 'permission' }));

const NOBODY = { id: '', name: '', about: '', blocks: [], installed: false, state: 'off', problem: { code: 'stopped' }, log: null };

/** `view`: what the service says of the bot; null while it does not answer, or when there is no bot. */
export function panelOf(view, { terminals = [], home = '', now = Date.now() } = {}) {
  const { bot, threads, turns, blocks } = view || { bot: NOBODY, threads: [], turns: [], blocks: {} };
  const byId = new Map(turns.map((t) => [t.id, t]));
  const sessions = threads.map((t) => sessionOf(t, byId, now));
  const first = sessions[0] || { state: 'off', sentence: '', error_code: '', goal_id: '', pending: null, question: null, queue: [], queue_len: 0, turns: [] };
  const up = bot.state !== 'off';
  const events = (blocks.history || []).map((e) => eventOf(e, home));
  const began = threads.length ? ms(threads[0].began_at) : 0;
  return {
    bot: { id: bot.id, name: bot.name, about: bot.about, blocks: bot.blocks, installed: bot.installed },
    up, down: up ? '' : DOWN[bot.problem && bot.problem.code] || 'stopped', log: up ? '' : pathOf(bot.log, home), state: first.state === 'sleeping' ? 'idle' : first.state,
    ...Object.fromEntries(['sentence', 'error_code', 'goal_id', 'pending', 'question', 'queue', 'queue_len', 'turns'].map((k) => [k, first[k]])),
    // a turn is sent once: the first thread's are `turns` above, and an archived one, which nobody draws, only says when they change
    sessions: sessions.map(({ turns: mine, ...s }, i) => ({ ...s, ...(!i ? {} : s.archived ? { turns_hash: createHash('sha1').update(s.preview).digest('hex').slice(0, 12) } : { turns: mine }) })),
    automations: (blocks.routines || []).map(routineOf), notes: (blocks.memory || []).map((n) => ({ name: n.name, preview: n.preview, at: ms(n.changed_at) })),
    events: events.slice(-EVENTS), system_events: events.filter((e) => e.kind === 'interrupted' && e.ts >= began),   // the stops the chat draws in their place
    context: contextOf(blocks.repositories, new Set(terminals.map((t) => t.address)), home), login: loginOf(blocks.login), steps: stepsOf(first.turns.find((t) => t.id === first.goal_id), byId.get(first.goal_id)),
    blocked: blockedOf(terminals), settings: Object.fromEntries(((blocks.settings && blocks.settings.items) || []).map((i) => [i.id, i.value])),
  };
}

/** What it says of each tab in one line, by its address. */
export const summariesOf = (view) => Object.fromEntries(Object.entries((view && view.blocks.summaries) || {}).map(([tab, s]) => [tab, { ...s, at: ms(s.at) }]));

/** The pieces of a turn being written, as sysoplive.js folds them. */
export const piecesOf = (events) => events.map(({ n: seq, at, type, data: { action, refusal, problem, ...data } }) => ({
  ...data, seq, t: ms(at) / 1000, type, ...(action ? { fn: action.name, args: action.args, act: actOf(action) } : {}), ...(refusal || {}), ...causeOf(problem), ...(type === 'done' ? { summary: data.text } : {}),
}));
