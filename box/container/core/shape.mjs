// From the words of the Chat engine and of swarmbox-tabs to those of box-v1. No state, no clock, no disk.
import path from 'node:path';
import { idOf, messageOf } from '../api/ids.mjs';

const MAX_TEXT = 60000;
const KINDS = new Set(['read', 'edit', 'execute', 'search', 'fetch', 'agent', 'mcp', 'question', 'plan']);
const STATUS = new Set(['writing', 'pending', 'running', 'done', 'failed', 'denied', 'stopped']);
const ROLES = { allow: 'allow', always: 'always', edits: 'always', folder: 'always', deny: 'deny', plan_edits: 'approve', plan_ask: 'approve', plan_keep: 'keep_planning' };
const STEPS = { completed: 'done', done: 'done', in_progress: 'running', running: 'running' };
const MODES = new Set(['ask', 'edits', 'plan', 'auto', 'bypass']);

export const time = (ms) => new Date(Number(ms) || 0).toISOString();
export const text = (v) => (typeof v === 'string' ? v : v === undefined || v === null ? '' : String(v));
const words = (v) => (v === undefined || v === null || v === '' ? null : text(v));
/** The first characters, never half of one. */
export const start = (s, n) => (s.length <= n ? s : s.slice(0, n).replace(/[\uD800-\uDBFF]$/, ''));
const below = (dir, file) => (file === dir ? '' : file.startsWith(dir === '/' ? '/' : `${dir}/`) ? file.slice(dir === '/' ? 1 : dir.length + 1) : null);

/** A path as a place: never absolute. `folder`: the session's. */
export function placeOf(file, { home, folder }) {
  const full = path.resolve(folder || home, text(file).replace(/^~(?=\/|$)/, home));
  for (const [root, dir] of [['session', folder], ['home', home], ['box', '/']]) {
    const rest = dir ? below(dir, full) : null;
    if (rest !== null) return { root, path: rest };
  }
  return { root: 'box', path: '' };
}
export const pathOf = (place, { home }) => path.join(place.root === 'home' ? home : '/', place.path);

// ---- a session

/** `key`: labels by their short name. */
function worktreeOf({ worktree, branch, base }) {
  return worktree && branch && base ? { id: idOf('wt', worktree), branch, base } : null;
}

const TAB_STATES = { working: 'working', blocked: 'waiting', error: 'failed' };
// an agent says its state as soon as it can be spoken to: one that said nothing yet is starting, or stands at a screen of its first run
const stateOfTab = (row) => TAB_STATES[(row.status || {}).state] || (row.agent && !(row.status || {}).state ? 'starting' : 'idle');

/** What a session shows, but for its name, its revision and who opened it. `was`: what it showed before; `row`: its terminal, when it is in one. */
export function chatView(chat, was, { home, row, stuck }) {
  const labels = chat.labels || {};
  const inTerminal = chat.place === 'terminal';
  let state;
  if (inTerminal) state = row ? stateOfTab(row) : was && was.view === 'terminal' ? was.state : 'starting';
  else state = { needs: 'waiting', working: 'working', login: 'login_needed', error: 'failed' }[chat.status] || (!chat.proc && !chat.native_id && !chat.fact ? 'starting' : 'idle');
  const busy = inTerminal || state === 'working' || state === 'waiting';
  return {
    agent: chat.agent, view: inTerminal ? 'terminal' : 'chat', state,
    problem: state === 'failed' ? { code: 'agent_error', message: text(inTerminal ? (row && row.status.msg) : chat.error) || 'the agent stopped with an error' } : null,
    stuck_since: stuck ? time(stuck.since_ms) : null,
    title: text(chat.title), folder: placeOf(chat.cwd, { home }),
    worktree: worktreeOf({ worktree: labels['swarmbox.worktree'], branch: labels['swarmbox.branch'], base: labels['swarmbox.base'] }),
    asks: inTerminal ? (state === 'waiting' ? 1 : 0) : (chat.asks || []).length,
    last_reply: busy ? (was ? was.last_reply : null) : start(text(chat.last), 280) || null, // it still grows: the list gets it when the turn ends
  };
}

export function tabView(row, { home }) {
  const state = stateOfTab(row);
  return {
    agent: row.agent || null, view: 'terminal', state,
    problem: state === 'failed' ? { code: 'agent_error', message: text(row.status.msg) || 'the agent stopped with an error' } : null,
    stuck_since: row.stuck ? time(row.stuck.since_ms) : null,
    title: text(row.title || row.name), folder: placeOf(row.dir, { home }), worktree: worktreeOf(row.worktree ? { ...row.worktree, worktree: row.worktree.path } : {}),
    asks: state === 'waiting' ? 1 : 0, last_reply: null,
  };
}

// ---- an agent

export function agentOf(a, chat) {
  const can = (chat && chat.can) || {};
  return {
    id: a.id, name: text(a.label) || a.id, installed: Boolean(a.installed), views: chat ? ['chat', 'terminal'] : ['terminal'],
    modes: ((chat && chat.modes) || []).map((m) => ({ id: m.id, name: text(m.name) || m.id, role: MODES.has(m.role) ? m.role : m.id === chat.bypass ? 'bypass' : 'ask' })),
    can: Object.keys(can).filter((k) => can[k] === true && /^[a-z_]+$/.test(k)),
  };
}

// ---- a conversation. `ctx`: { home, folder, author(message) }

const diffsOf = (list, ctx) => (Array.isArray(list) ? list : []).map((d) => ({
  file: placeOf(d.path, ctx),
  hunks: (d.hunks || []).map((h) => ({
    old_start: Math.max(0, h.oldStart ?? 0), new_start: Math.max(0, h.newStart ?? 0), lines: (h.lines || []).filter((l) => /^[ +-]/.test(l)),
  })),
}));
const imagesOf = (list) => (list || []).map(({ id, mime }) => ({ id, mime }));

function inputOf(input) {
  if (input === undefined || input === null || input === '') return null;
  const s = typeof input === 'string' ? input : typeof input.command === 'string' ? input.command : JSON.stringify(input, null, 2);
  return s === '{}' ? null : start(s, MAX_TEXT) || null;
}

function outputOf(it) {
  if (it.output) return text(it.output);
  if (it.answers) return Object.entries(it.answers).map(([q, a]) => `${q}: ${[].concat(a ?? []).join(', ')}`).join('\n') || null;
  return it.output === undefined || it.output === null ? null : '';
}

/** An item as every client draws it, or null when it is not shown. */
export function itemOf(it, ctx) {
  if (it.hidden) return null;
  const base = { id: it.id, at: time(it.at), parent: it.parent || null, type: it.type };
  switch (it.type) {
    case 'user': {
      const message = messageOf(it.id);
      return { ...base, text: text(it.text), images: imagesOf(it.images), by: message ? ctx.author(message) : null, message_id: message };
    }
    case 'text': return { ...base, text: text(it.text), live: Boolean(it.live || it.looking) };
    case 'thought': return { ...base, text: text(it.text), live: Boolean(it.live) };
    case 'tool': {
      const output = outputOf(it);
      return {
        ...base, name: text(it.name) || text(it.kind) || 'other', kind: KINDS.has(it.kind) ? it.kind : 'other', title: text(it.title),
        status: STATUS.has(it.status) ? it.status : 'running', input: inputOf(it.input), output, output_cut: Boolean(output && output.length >= MAX_TEXT),
        exit_code: Number.isInteger(it.exit) ? it.exit : null, diffs: diffsOf(it.diffs, ctx), images: imagesOf(it.images), background: Boolean(it.back),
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
    command: words(a.command) ?? (a.input ? inputOf(a.input) : null), diffs: diffsOf(a.diffs, ctx), text: words(a.text ?? a.why ?? a.about),
    options: question ? [] : (a.options || []).map((o) => ({ id: text(o.id), label: text(o.label) || text(o.id), role: ROLES[o.role] || 'choice' })),
    questions: question ? (a.questions || []).map((q) => ({
      id: text(q.id), text: text(q.text) || text(q.id), many: Boolean(q.multi), free: Boolean(q.free),
      options: (q.options || []).map((o) => ({ label: text(o.label) || text(o.id), about: words(o.about) })),
    })) : [],
  };
}

export const queuedOf = (w, ctx) => ({ message_id: messageOf(w.id), text: text(w.text), by: ctx.author(messageOf(w.id)), at: time(w.at) });

export function liveOf(i) {
  const c = i.context;
  return {
    turn: Boolean(i.turn), activity: start(text(i.activity), 200) || null, mode: words(i.mode), model: words(i.model), effort: words(i.effort),
    models: (i.models || []).map((m) => ({ id: text(m.id), name: text(m.name) || text(m.id), efforts: m.efforts || (m.id === i.model ? i.efforts : null) || [] })),
    commands: (i.commands || []).map((x) => ({ name: text(x.name), about: words(x.about) })).filter((x) => x.name),
    context: c && c.size > 0 ? { used: Math.max(0, Math.round(c.used || 0)), size: Math.round(c.size) } : null,
    cost_usd: typeof i.cost === 'number' && i.cost >= 0 ? i.cost : null,
    tasks: (i.tasks || []).map((t) => ({ id: text(t.id), name: text(t.name) })),
  };
}
