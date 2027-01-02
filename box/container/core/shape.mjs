// From the words of the Chat engine and of swarmbox-tabs to those of box-v1. No state, no clock, no disk.
import { idOf, messageOf } from '../api/ids.mjs';
import { placeOf, start, text, time } from '../api/words.mjs';

const MAX_TEXT = 60000;
const KINDS = new Set(['read', 'edit', 'execute', 'search', 'fetch', 'agent', 'mcp', 'question', 'plan']);
const STATUS = new Set(['writing', 'pending', 'running', 'done', 'failed', 'denied', 'stopped']);
const ROLES = { allow: 'allow', always: 'always', edits: 'always', folder: 'always', deny: 'deny', plan_edits: 'approve', plan_ask: 'approve', plan_keep: 'keep_planning' };
const STEPS = { completed: 'done', done: 'done', in_progress: 'running', running: 'running' };
const WORD = /^[a-z][a-z0-9_]*$/;
const DELIVERY = new Set(['sent', 'later', 'lost']);
const MODES = new Set(['ask', 'edits', 'plan', 'auto', 'bypass']);

const words = (v) => (v === undefined || v === null || v === '' ? null : text(v));

// ---- a session

/** `key`: labels by their short name. */
function worktreeOf({ worktree, branch, base }) {
  return worktree && branch && base ? { id: idOf('wt', worktree), branch, base } : null;
}

const TAB_STATES = { working: 'working', blocked: 'waiting', error: 'failed' };
// an agent says its state as soon as it can be spoken to: one that said nothing yet is starting, or stands at a screen of its first run
// (a shell says none, also one an agent left: it is at work while a command runs in it)
const stateOfTab = (row) => TAB_STATES[(row.status || {}).state] || (row.agent ? ((row.status || {}).state ? 'idle' : 'starting') : row.runs ? 'working' : 'idle');
const line = (v) => start(text(v).replace(/\s+/g, ' ').trim(), 200) || null;

const PARKS = new Set(['idle', 'failed', 'login_needed']); // a chat that works or waits is at work, whatever its label says

/** What a session shows, but for its name, its revision and who opened it. `was`: what it showed before; `row`: its terminal, when it is in one. */
export function chatView(chat, was, { home, row, stuck }) {
  const labels = chat.labels || {};
  const inTerminal = chat.place === 'terminal';
  let state;
  if (inTerminal) state = row ? stateOfTab(row) : was && was.view === 'terminal' ? was.state : 'starting';
  else state = { needs: 'waiting', working: 'working', login: 'login_needed', error: 'failed' }[chat.status] || (!chat.proc && !chat.run && !chat.native_id && !chat.fact ? 'starting' : 'idle');
  if (labels['swarmbox.parked'] && !inTerminal && PARKS.has(state)) state = 'parked';
  const busy = inTerminal || state === 'working' || state === 'waiting';
  return {
    agent: chat.agent, view: inTerminal ? 'terminal' : 'chat', state, parked_for: state === 'parked' ? 'settled' : null,
    problem: state === 'failed' ? { code: 'agent_error', message: text(inTerminal ? (row && row.status.msg) : chat.error) || 'the agent stopped with an error' } : null,
    stuck_since: stuck ? time(stuck.since_ms) : null, waits_for: state !== 'waiting' ? null : line(inTerminal ? row && (row.asks || (row.status || {}).msg) : ((chat.asks || [])[0] || {}).title),
    title: text(chat.title), folder: placeOf(chat.cwd, { home }),
    worktree: worktreeOf({ worktree: labels['swarmbox.worktree'], branch: labels['swarmbox.branch'], base: labels['swarmbox.base'] }),
    asks: inTerminal ? (state === 'waiting' ? 1 : 0) : (chat.asks || []).length,
    kept: true, last_reply: busy ? (was ? was.last_reply : null) : start(text(chat.last), 280) || null, // it still grows: the list gets it when the turn ends
  };
}

export function tabView(row, { home }) {
  const state = stateOfTab(row);
  return {
    agent: row.agent || null, view: 'terminal', state, parked_for: null,
    problem: state === 'failed' ? { code: 'agent_error', message: text(row.status.msg) || 'the agent stopped with an error' } : null,
    stuck_since: row.stuck ? time(row.stuck.since_ms) : null, waits_for: state === 'waiting' ? line(row.asks || (row.status || {}).msg) : null,
    title: text(row.title || row.name), folder: placeOf(row.dir, { home }), worktree: worktreeOf(row.worktree ? { ...row.worktree, worktree: row.worktree.path } : {}),
    asks: state === 'waiting' ? 1 : 0, last_reply: null, kept: row.keep !== false,
  };
}

/** A terminal whose program ended while its session stays. A chat that is parked has a label that says it (chatView).
 * `now`: what for, `settled` or `interrupted`; left out, as it was. */
export const parkedView = ({ agent, view, title, folder, worktree, last_reply, kept, parked_for: why }, now = why || 'settled') => ({ agent, view, state: 'parked', parked_for: now, problem: null, stuck_since: null, waits_for: null, title, folder, worktree, asks: 0, last_reply, kept });

// ---- an agent

export function agentOf(a, chat) {
  const can = (chat && chat.can) || {};
  return {
    id: a.id, name: text(a.label) || a.id, installed: Boolean(a.installed), views: chat ? ['chat', 'terminal'] : ['terminal'],
    modes: ((chat && chat.modes) || []).map((m) => ({ id: m.id, name: text(m.name) || m.id, role: MODES.has(m.role) ? m.role : m.id === chat.bypass ? 'bypass' : 'ask', about: words(m.about) })),
    can: Object.keys(can).filter((k) => can[k] === true && /^[a-z_]+$/.test(k)),
  };
}

// ---- a conversation. `ctx`: { home, folder, sent(message): { by, request } or null }

const diffsOf = (list, ctx) => (Array.isArray(list) ? list : []).map((d) => ({
  file: placeOf(d.path, ctx),
  hunks: (d.hunks || []).map((h) => ({
    old_start: Math.max(0, h.oldStart ?? 0), new_start: Math.max(0, h.newStart ?? 0), lines: (h.lines || []).filter((l) => /^[ +-]/.test(l)),
  })),
}));
const imagesOf = (list) => (list || []).map(({ id, mime }) => ({ id, mime }));

function inputOf(input, whole = false) {
  if (input === undefined || input === null || input === '') return null;
  const s = typeof input === 'string' ? input : !whole && typeof input.command === 'string' ? input.command : JSON.stringify(input, null, 2);
  return s === '{}' ? null : start(s, MAX_TEXT) || null;
}

/** The plan an agent asks to begin is in the input of its tool, whatever its adapter calls it. */
const planOf = (it) => (it.kind === 'plan' && it.plan ? { ...(it.input && typeof it.input === 'object' ? it.input : {}), plan: text(it.plan) } : it.input);

function outputOf(it) {
  if (it.output) return text(it.output);
  if (it.answers) return Object.entries(it.answers).map(([q, a]) => `${q}: ${[].concat(a ?? []).join(', ')}`).join('\n') || null;
  return it.output === undefined || it.output === null ? null : '';
}

function answersOf(it) {
  const given = it.answers ? Object.entries(it.answers) : (it.kind === 'question' ? it.questions || [] : []).map((q) => [q.text, null]);
  return given.filter(([q]) => q).map(([q, a]) => ({ question: text(q), answer: a === null || a === undefined ? null : text([].concat(a).join(', ')) }));
}

const sentBy = (message, ctx) => { const o = (message && ctx.sent(message)) || {}; return { by: o.by || null, request_id: o.request || null }; };

/** An item as every client draws it, or null when it is not shown. */
export function itemOf(it, ctx) {
  if (it.hidden) return null;
  const base = { id: it.id, at: time(it.at), parent: it.parent || null, type: it.type };
  switch (it.type) {
    case 'user': {
      const message = messageOf(it.id);
      return { ...base, text: text(it.text), images: imagesOf(it.images), ...sentBy(message, ctx), message_id: message, delivery: DELIVERY.has(it.delivery) ? it.delivery : 'read', steered: Boolean(it.steered) };
    }
    case 'text': return { ...base, text: text(it.text), images: imagesOf(it.images), live: Boolean(it.live || it.looking), looking: Boolean(it.looking) };
    case 'thought': return { ...base, text: text(it.text), live: Boolean(it.live) };
    case 'tool': {
      const output = outputOf(it);
      return {
        ...base, name: text(it.name) || text(it.kind) || 'other', kind: KINDS.has(it.kind) ? it.kind : 'other', title: text(it.title),
        status: STATUS.has(it.status) ? it.status : 'running', input: it.status === 'writing' ? start(it.typing || '', MAX_TEXT) || null : inputOf(planOf(it), it.kind === 'mcp'), output, output_cut: Boolean(output && output.length >= MAX_TEXT),
        exit_code: Number.isInteger(it.exit) ? it.exit : null, diffs: diffsOf(it.diffs, ctx), images: imagesOf(it.images), background: Boolean(it.back),
        about: words(it.about), seconds: Number.isFinite(it.seconds) && it.seconds >= 0 ? Math.round(it.seconds) : null, created: Boolean(it.created),
        links: (it.links || []).filter((l) => /^https?:\/\//.test(l.url || '')).map((l) => ({ title: text(l.title) || l.url, url: l.url })), answers: answersOf(it),
      };
    }
    case 'plan': {
      const steps = (it.steps || []).filter((s) => s.text).map((s) => ({ text: text(s.text), status: STEPS[s.status] || 'pending' }));
      return steps.length ? { ...base, steps } : null;
    }
    case 'notice': return {
      ...base, level: ['info', 'warning', 'error'].includes(it.level) ? it.level : 'info', code: /^[a-z][a-z0-9_]*$/.test(it.code || '') ? it.code : 'said',
      text: text(it.text) || text(it.code) || 'notice', args: Object.fromEntries(Object.entries(it.args || {}).filter(([, v]) => ['string', 'number', 'boolean'].includes(typeof v))),
    };
    default: return null;
  }
}

/** The engine counts the asks of a process from zero again when it starts again: the time makes the name one. */
export const askId = (a) => `${a.id}.${a.at}`;

export function askOf(a, ctx) {
  const question = a.kind === 'question';
  return {
    id: askId(a), at: time(a.at), kind: ['question', 'plan'].includes(a.kind) ? a.kind : 'permission', title: text(a.title), item_id: a.tool || null,
    name: words(a.name), command: words(a.command), input: a.command || (a.diffs || []).length || !a.input ? null : inputOf(a.input), diffs: diffsOf(a.diffs, ctx), text: words(a.text ?? a.about ?? a.why),
    options: question ? [] : (a.options || []).map((o) => ({ id: text(o.id), label: text(o.label) || text(o.id), role: ROLES[o.role] || 'choice', code: WORD.test(o.role || '') ? o.role : null, what: words(o.what) })),
    questions: question ? (a.questions || []).map((q) => ({
      id: text(q.id), text: text(q.text) || text(q.id), many: Boolean(q.multi), free: Boolean(q.free),
      options: (q.options || []).map((o) => ({ label: text(o.label) || text(o.id), about: words(o.about), preview: words(o.preview) })),
    })) : [],
  };
}

export const queuedOf = (w, ctx) => ({ message_id: messageOf(w.id), text: text(w.text), images: imagesOf(w.images), ...sentBy(messageOf(w.id), ctx), at: time(w.at) });

export function liveOf(i) {
  const c = i.context;
  return {
    turn: Boolean(i.turn), since: i.since ? time(i.since) : null, activity: start(text(i.activity), 200) || null, mode: words(i.mode), model: words(i.model), effort: words(i.effort),
    models: (i.models || []).map((m) => ({ id: text(m.id), name: text(m.name) || text(m.id), about: words(m.about), efforts: m.efforts || (m.id === i.model ? i.efforts : null) || [] })),
    efforts: (i.efforts || []).map(text),
    commands: (i.commands || []).map((x) => ({ name: text(x.name), about: words(x.about) ?? words(x.hint) })).filter((x) => x.name),
    context: c && c.size > 0 ? { used: Math.max(0, Math.round(c.used || 0)), size: Math.round(c.size), parts: (c.parts || []).filter((p) => p.name && p.tokens >= 1).map((p) => ({ name: text(p.name), tokens: Math.round(p.tokens) })) } : null,
    cost_usd: typeof i.cost === 'number' && i.cost >= 0 ? i.cost : null,
    tasks: (i.tasks || []).map((t) => ({ id: text(t.id), name: text(t.name) })),
  };
}
