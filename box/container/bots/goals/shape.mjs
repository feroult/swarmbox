// From the words of the engine of goals (addons/sysop: goals, automations, notes, system events) to those of bots-v1. No state, no clock, no disk.
import { placeOf, start, text, time } from '../../api/words.mjs';
import { ended } from './runs.mjs';

const ONE_LINE = /[\u0000-\u001f\u007f-\u009f\s]+/g;
export const line = (v, n) => start(text(v).replace(ONE_LINE, ' ').trim(), n);
export const word = (v, other = 'other') => (/^[a-z][a-z0-9_.-]{0,63}$/.test(text(v)) ? text(v) : other);
const some = (v) => (text(v) ? text(v) : null);
const count = (v) => { const n = Math.floor(Number(v)); return n > 0 ? n : 0; };
/** Seconds of the engine as a time; null for none. */
export const when = (s) => (Number(s) > 0 ? time(Math.round(Number(s) * 1000)) : null);
const list = (v) => (Array.isArray(v) ? v : []);
const REQUEST = /^req_[0-9A-HJKMNP-TV-Z]{10,26}$/;

export function fieldsOf(o, most = 12) {
  const out = {};
  for (const [k, v] of Object.entries(o && typeof o === 'object' ? o : {})) {
    if (Object.keys(out).length >= most) break;
    if (/^[a-z_]{1,20}$/.test(k) && (typeof v === 'boolean' || (typeof v === 'number' && Number.isFinite(v)) || typeof v === 'string')) out[k] = typeof v === 'string' ? start(v, 80) : v;
  }
  return out;
}

// what of an argument a client may show, and how much
const ARGS = {
  action: 16, tab: 24, section: 16, name: 24, agent: 24, repo: 24, title: 48, session: 24, target: 24, command: 180, text: 120, until: 40, path: 120, when: 16, id: 24, level: 12, seconds: 8,
};
export const NOTICE = 500;

export function actionOf(name, args) {
  const a = args && typeof args === 'object' ? args : {};
  const out = {};
  for (const [k, n] of Object.entries(ARGS)) {
    const v = typeof a[k] === 'string' || typeof a[k] === 'number' ? line(a[k], n) : '';
    if (v) out[k] = v;
  }
  if (name === 'ask' && a.question) out.text = line(a.question, ARGS.text);
  if (name === 'notify' && a.text) out.text = line(a.text, NOTICE);
  if (name === 'note' || name === 'answer') delete out.text; // a note's text is not told here, and an answer is the reply of its own turn
  if (a.worktree === true) out.worktree = true;
  return { name: word(name), args: out };
}

/** Why a goal failed: { code, message, until, fields }; null when it did not. */
export function problemOf(g) {
  if (g.state !== 'failed') return null;
  return {
    code: word(g.error_code, 'failed'), message: start(text(g.error), 2000) || 'it failed', until: when(g.error_until),
    fields: Number.isInteger(g.error_status) ? { status: g.error_status } : {},
  };
}
/** It failed for a reason of the box or of its model, not of what it did. */
export const hostError = (g) => Boolean(text(g.error_code));

// A note the reply already says: inside it, or most of its words in it.
const wordsOf = (s) => s.toLowerCase().replace(/[`*_#>[\]()]/g, ' ').split(/[^\p{L}\p{N}]+/u).filter((w) => w.length > 2);
const flat = (s) => text(s).replace(/\s+/g, ' ').trim().toLowerCase();
export function repeats(reply, note) {
  const [r, n] = [flat(reply), flat(note)];
  if (!r || !n) return false;
  if (r.includes(n)) return true;
  const has = new Set(wordsOf(r));
  const said = wordsOf(n);
  return said.length >= 4 && said.filter((w) => has.has(w)).length / said.length >= 0.7;
}

function stepOf(c) {
  const ok = c.ok !== false && c.is_error !== true;
  return {
    at: when(c.t), action: actionOf(c.tool, c.args), tab: some(start(text((c.args || {}).tab), 40)),
    outcome: ['ok', 'failed', 'timeout'].includes(c.outcome) ? c.outcome : ok ? 'ok' : 'failed', summary: start(text(c.summary), 200),
    refusal: /^[a-z_]{1,40}$/.test(text(c.code)) ? { code: c.code, fields: fieldsOf(c.fields) } : null,
  };
}

// The first line the engine wrote before the prompt: of a run ("[automation a3 (every 10 min...)]") or of a button ("[ui-action lang=pt-BR: Explain]").
function wordsOfGoal(g) {
  const all = text(g.text).trim();
  const end = all.indexOf('\n');
  const [first, rest] = end > 0 ? [all.slice(0, end).trim(), all.slice(end + 1).trim()] : [all, ''];
  if (g.automation && first.startsWith('[automation ')) return { text: rest, command: null };
  const button = g.source === 'ui' && /^\[ui-action(?:\s+lang=[A-Za-z0-9-]+)?:\s*(.*?)\]$/.exec(first);
  return button ? { text: rest, command: start(button[1].trim(), 300) || null } : { text: all, command: null };
}

function runOf(g, routine) {
  if (!g.automation) return null;
  const r = routine || {};
  return {
    routine_id: text(g.automation), kind: g.automation_kind === 'trigger' || g.source === 'trigger' ? 'trigger' : 'schedule', name: start(text(g.automation_name), 80),
    about: start(text(r.about), 160), about_language: start(text(r.about_lang), 16), asked: start(text(r.asked), 300), number: count(g.run), of: count(g.run_of) || null,
    every: Number(g.every) > 0 ? Number(g.every) : null, cron: some(start(text(g.cron), 80)), at: when(g.at), until: when(g.until), reason: start(text(g.reason), 300),
    follow: g.follow === true, late: g.late === true || /^late\b/.test(text(g.reason)),
  };
}

const CALLS_APART = new Set(['done', 'say']);

/**
 * `goal`: its state.json. `now`: it is the one that runs. `calls`, `said`, `decisions`: its files, while it is not over. `repeated`, `changed`,
 * `folded`: how it stands among the others.
 */
export function turnOf(g, { thread, now, calls, said, decisions, waits, routine, repeated, changed, folded }) {
  const over = ended(g);
  const did = calls.filter((c) => c && c.tool && !CALLS_APART.has(c.tool));
  const steps = did.map(stepOf);
  if (g.state === 'failed' && g.error_code === 'incomplete') {
    // what its agent refused before the box saw it did nothing, but it says why the turn did not end well
    const refused = list((g.brain || {}).refused_tools).slice(0, 10);
    steps.unshift(...refused.map((name) => ({ at: when(g.started), action: actionOf(line(name, 30)), tab: null, outcome: 'failed', summary: 'refused: unknown name', refusal: { code: 'unknown_name', fields: { name: line(name, 30) } } })));
  }
  const says = said.map((s) => text(s && s.text).trim()).filter((s, i, all) => s && s !== all[i - 1]);
  const last = says.at(-1) || '';
  const reply = !over ? '' : text(g.summary).trim() || (g.state === 'failed' && g.error ? '' : last);
  const asides = [];
  if (over && !(g.quiet === true && g.state === 'done')) {
    const all = [...said.map((s) => ({ ...s, kind: 'said' })), ...list(g.texts).map((s) => ({ ...s, kind: 'thought' }))]
      .filter((s) => text(s.text).trim()).sort((a, b) => (a.t || 0) - (b.t || 0));
    for (const s of all) if (!repeats(reply, s.text) && flat((asides.at(-1) || {}).text) !== flat(s.text)) asides.push({ at: when(s.t), kind: s.kind, text: start(text(s.text).trim(), 1200) });
  }
  const words = wordsOfGoal(g);
  return {
    id: g.id, thread_id: thread, request_id: REQUEST.test(text(g.client_id)) ? g.client_id : null, source: word(g.source, 'web'), run: runOf(g, routine), ...words,
    state: over ? g.state : waits ? 'waiting' : g.state === 'queued' ? 'queued' : 'running',
    created_at: when(g.created) || when(g.started) || time(0), started_at: when(g.started), ended_at: when(g.ended),
    quiet: g.quiet === true && Boolean(g.automation), changed, repeated, folded, steps,
    decisions: decisions.filter((d) => d && d.approval_id).map((d) => ({ ask_id: text(d.approval_id), outcome: word(d.outcome, 'closed'), by: some(start(line(d.decided_by, 64), 64)) })),
    doing: now && did.length ? actionOf(did.at(-1).tool, did.at(-1).args) : null,
    notes: says.filter((s) => !reply || !repeats(reply, s)), asides, reply, problem: problemOf(g),
    stopped_by: g.state === 'stopped' ? (g.error_code === 'service_stopped' ? 'service' : 'user') : null,
  };
}

/** One line of what a turn is about, for a list of threads. */
export const previewOf = (turn) => (turn ? line((turn.reply || turn.text || '')
  .replace(/```[\s\S]*?```/g, ' ').replace(/!?\[([^\]]*)\]\([^)]*\)/g, '$1').replace(/[`*_~#>]/g, ''), 72) : '');

export function approvalOf(p, thread, turn) {
  return {
    id: text(p.id), kind: 'approval', thread_id: thread, turn_id: turn, mode: p.mode === 'veto' ? 'countdown' : 'allow', action: word(p.kind, 'act'),
    risk: p.risk ? word(p.risk) : null, tab: some(start(text(p.tab), 64)), text: start(text(p.text), 20000), reasons: list(p.reasons).map((r) => start(text(r), 300)), options: [], deadline: when(p.deadline),
  };
}
export function questionOf(q, thread, turn) {
  return {
    id: text(q.id), kind: 'question', thread_id: thread, turn_id: turn, mode: null, action: null, risk: null, tab: null, text: start(text(q.question), 20000),
    reasons: [], options: list(q.options).slice(0, 8).map((o) => start(text(o), 300)), deadline: when(q.deadline),
  };
}

const runState = (s) => (ended({ state: s }) ? s : 'done');

/** `said`: what each goal told the user, by its id. `keyOf`: runs.mjs sayKey. */
export function routineOf(x, said, keyOf) {
  const history = list(x.history).slice(-31).map((h) => ({
    number: count(h.run), at: when(h.t) || time(0), state: runState(h.state), quiet: h.quiet === true, repeated: false, summary: start(text(h.summary), 200),
    said: said.get(text(h.goal)) || '', problem: problemOf({ state: h.state, error: h.summary, error_code: h.error_code, error_until: h.error_until }),
  }));
  for (let i = 1; i < history.length; i++) {
    const [a, b] = [history[i - 1], history[i]];
    b.repeated = a.state === 'done' && b.state === 'done' && !a.quiet && !b.quiet && Boolean(keyOf(b.summary)) && keyOf(a.summary) === keyOf(b.summary);
  }
  const paused = x.state === 'paused';
  return {
    id: text(x.id), kind: x.kind === 'trigger' ? 'trigger' : 'schedule', state: ['active', 'paused', 'ended'].includes(x.state) ? x.state : 'ended', name: start(text(x.name), 80),
    about: start(text(x.about), 160), about_language: start(text(x.about_lang), 16), asked: start(text(x.asked), 300), how: text(x.desc), prompt: start(text(x.prompt), 600),
    every: Number(x.every) > 0 ? Number(x.every) : null, cron: some(start(text(x.cron), 80)), at: when(x.at), when: x.when ? word(x.when) : null, tab: some(start(text(x.tab), 64)),
    tab_name: start(text(x.label || x.tab), 80), match: start(text(x.text), 80),
    runs: { all: count(x.runs), ok: count(x.ok_runs ?? x.runs), failed: count(x.failed_runs), counted: count(x.counted ?? x.runs), most: count(x.max_runs) || null },
    next_at: when(x.next), last_at: when(x.last), expires_at: when(x.expires), ended_at: when(x.ended), why: start(text(x.why), 300),
    paused_by: paused && x.paused_by ? word(x.paused_by) : null, paused_until: paused ? when(x.paused_until) : null, resumed_at: when(x.brain_back), history: history.slice(-30),
  };
}

export const noteOf = (name, body, at) => ({ name, preview: start(body.split('\n').map((l) => l.trim().replace(/^[-*]\s*/, '')).filter(Boolean).join(' / '), 240), changed_at: time(at) });

// What the engine wrote of itself (system_events.jsonl). Times are told as times and paths as places; the rest of the facts go as they are.
const TIMES = new Set(['base_at', 'until', 'at']);
const PATHS = new Set(['top', 'cwd', 'dir', 'file', 'kept']);
const TEXT = { text: 2000, error: 2000 };
export function factsOf(ev, home) {
  const data = {};
  for (const [k, v] of Object.entries(ev)) {
    if (['id', 'ts', 't', 'kind', 'time'].includes(k) || v === '' || v === false || v === null || v === undefined) continue;
    if (TIMES.has(k)) { if (when(v)) data[k] = when(v); } else if (PATHS.has(k) && /^[/~]/.test(text(v))) data[k] = placeOf(v, { home });
    else if (k === 'fields') data.fields = fieldsOf(v);
    else if (k === 'agents') data.agents = list(v).filter((a) => a && typeof a === 'object').slice(0, 40).map((a) => ({ tab: text(a.tab), name: text(a.name || a.tab), agent: text(a.agent), gone: Boolean(a.gone) }));
    else if (typeof v === 'string') data[k] = start(v, TEXT[k] || 300);
    else if (typeof v === 'number' || typeof v === 'boolean') data[k] = v;
  }
  return data;
}
export function entryOf(ev, goals, home) {
  const data = factsOf(ev, home);
  if (ev.kind === 'notify') {
    if (!ev.code) data.text = line(ev.text, NOTICE);
    const g = goals.get(text(ev.goal));
    if (g && g.automation) data.run = { name: start(text(g.automation_name), 80), number: count(g.run), ended_at: when(g.ended) };
  }
  return { id: start(text(ev.id), 80) || `ev-${Math.round(Number(ev.ts || 0) * 1000)}`, kind: word(ev.kind), at: when(ev.ts) || time(0), data };
}

// ---- the turn being written (events.py): the same facts, with actions instead of names and arguments

const LIVE = {
  thinking: ['block', 'state'], 'text.delta': ['block', 'text'], text: ['block', 'text'], 'say.delta': ['block', 'text'], 'reply.delta': ['block', 'text'],
  typing: ['id', 'tab'], approval: ['id', 'state'], question: ['id', 'state'], say: ['text'], steer: ['text'], notify: ['text', 'level'], usage: ['turns', 'cost'],
};
export function liveOf(ev) {
  const { seq: n, t, type } = ev;
  let data;
  if (type === 'done') data = { text: text(ev.summary) };
  else if (type === 'state') data = { state: text(ev.state), problem: problemOf({ ...ev, state: ev.state }) };
  else if (type === 'action.start' || type === 'action.args') data = { block: ev.block, action: actionOf(ev.fn, ev.args) };
  else if (type === 'denied') data = { action: actionOf(ev.fn) };
  else if (type === 'call') data = { id: ev.id, action: actionOf(ev.fn, ev.args) };
  else if (type === 'call.end') data = { id: ev.id, action: actionOf(ev.fn), outcome: ['ok', 'failed', 'timeout'].includes(ev.outcome) ? ev.outcome : ev.ok === false ? 'failed' : 'ok', summary: start(text(ev.summary), 2000), refusal: ev.code ? { code: word(ev.code), fields: fieldsOf(ev.fields) } : null };
  else if (LIVE[type]) data = Object.fromEntries(LIVE[type].filter((k) => ev[k] !== undefined).map((k) => [k, ev[k]]));
  else return null;
  return { n, at: when(t) || time(0), type, data: JSON.parse(JSON.stringify(data)) };
}
