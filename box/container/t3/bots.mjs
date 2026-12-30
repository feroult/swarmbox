// The threads of the bots of the box (bots-v1) as conversations for T3 Code. It asks what a bot has, never which bot it is.
import { EventEmitter } from 'node:events';
import { Client } from '../api/client.mjs';
import { newId } from '../api/ids.mjs';
import { message, step, thought } from './shape.mjs';

const OVER = new Set(['done', 'failed', 'stopped']);
const LOST_MS = 5000; // a turn the view never showed
const MINE = 200;

/** What is written so far of a turn, from the pieces of the channel `live`: [{ key, update }], in the order they began. */
export class Writing {
  constructor() { Object.assign(this, { parts: new Map(), saying: null, replying: null }); }

  put(key, kind, text, whole) {
    const p = this.parts.get(key);
    if (p) p.text = whole ? text : p.text + text; else this.parts.set(key, { kind, text });
  }

  take(e) {
    const d = e.data;
    const block = `b${d.block ?? e.n}`;
    switch (e.type) {
      case 'text.delta': case 'text': this.put(block, 'thought', d.text, e.type === 'text'); break;
      case 'say.delta': this.saying = `say-${block}`; this.put(this.saying, 'text', d.text); break;
      case 'say': this.put(this.saying || `say-${e.n}`, 'text', d.text, true); this.saying = null; break;
      case 'reply.delta': this.replying ||= `reply-${block}`; this.put(this.replying, 'text', d.text); break;
      case 'done': this.put(this.replying || 'reply', 'text', d.text, true); this.replied = true; break;
      case 'call': this.parts.set(`call-${d.id}`, { kind: 'step', step: { action: d.action } }); break;
      case 'call.end': this.parts.set(`call-${d.id}`, { kind: 'step', step: { ...(this.parts.get(`call-${d.id}`) || {}).step, action: ((this.parts.get(`call-${d.id}`) || {}).step || d).action, outcome: d.outcome, summary: d.summary } }); break;
      default:
    }
  }

  updates(id) {
    return [...this.parts].map(([key, p]) => (p.kind === 'step' ? step(`${id}-${key}`, p.step) : p.text.trim() ? (p.kind === 'text' ? message : thought)(`${id}-${key}`, p.text) : null)).filter(Boolean);
  }
}

const QUIET = new Set(['say', 'done', 'answer', 'ask', 'notify']); // words or a form, not something it did

export class Thread {
  constructor(side, bot, row) { Object.assign(this, { side, bot, row, key: `bot:${bot}:${row.id}`, written: new Map(), asked: new Map() }); }

  get view() { return this.side.bots.get(this.bot).view; }
  get name() { return this.view.bot.name; }
  get title() { return this.first ? this.name : `${this.name}: ${this.row.name}`; }
  get folder() { return this.row.scope && this.row.scope.startsWith('/') ? this.row.scope : null; } // null: the bot's own project
  get model() { return this.side.modelOf(this.bot); }
  get gone() { return this.row.archived; }
  get away() { return false; }
  get turns() { const ids = new Set(this.row.turns); return this.view.turns.filter((t) => ids.has(t.id)); }

  exchanges() {
    return this.turns.map((t) => ({
      id: t.id, at: Date.parse(t.created_at), words: wordsOf(t), person: !t.run, mine: Boolean(t.request_id && this.side.mine.includes(t.request_id)),
      ready: !t.run || t.state === 'waiting' || (OVER.has(t.state) && !t.quiet && !t.repeated), over: OVER.has(t.state), stop: t.state === 'stopped' ? 'cancelled' : 'end_turn',
      updates: () => this.updates(t),
    }));
  }

  named(name) {
    const x = this.exchanges().find((e) => e.id === name);
    return x || (Date.now() - (this.asked.get(name) || 0) < LOST_MS ? null : undefined);
  }

  updates(t) {
    const w = this.written.get(t.id);
    const over = OVER.has(t.state);
    const out = w ? w.updates(t.id).filter((u) => !QUIET.has(u.update.name)) : [
      ...t.steps.filter((s) => !QUIET.has(s.action.name)).map((s, i) => step(`${t.id}-step-${i}`, s)),
      ...t.asides.map((a, i) => (a.kind === 'said' ? message : thought)(`${t.id}-aside-${i}`, a.text)),
    ];
    if (over && t.reply && !(w && w.replied)) out.push(message(`${t.id}-${(w && w.replying) || 'reply'}`, t.reply));
    if (t.state === 'failed' && t.problem) out.push(message(`${t.id}-problem`, `**It failed.** ${t.problem.message}`));
    return out;
  }

  asks() {
    return this.row.asks.map((a) => (a.kind === 'question' ? { ...a, title: a.text, text: null } : {
      ...a, title: `${this.name} wants to ${a.action ? a.action.replace(/_/g, ' ') : 'act'}${a.tab ? ` in ${a.tab}` : ''}`, command: a.text, text: null,
      more: [a.risk ? `Risk: ${a.risk}${a.reasons.length ? ` (${a.reasons.join(', ')})` : ''}.` : '', a.deadline ? `${a.mode === 'countdown' ? 'It goes on by itself' : 'It is refused'} at ${a.deadline.slice(11, 19)} UTC.` : ''].filter(Boolean).join(' '),
      options: [{ id: 'allow', label: a.mode === 'countdown' ? 'Do it now' : 'Allow' }, { id: 'deny', label: 'Refuse' }],
    }));
  }

  watch(by) { this.side.watch(this.bot, by); }
  at(where) { return `/v1/bots/${this.bot}${where}`; }

  async say(text, images) {
    const id = newId('req');
    this.side.owns(id);
    const { turn_id: turn } = await this.side.api.ask(this.at(`/threads/${this.row.id}/messages`), { text, spoken: false, command: null }, { id });
    this.sent(turn);
    if (images.length) this.note = 'It takes words only: the pictures were not sent.';
    return turn;
  }

  sent(turn) { this.asked.set(turn, Date.now()); setTimeout(() => this.side.emit('change', this), LOST_MS + 10).unref(); }

  async stop(x) { await this.side.api.ask(this.at(`/threads/${this.row.id}/actions`), { action: 'stop', turn_id: x ? x.id : null }); }
  async clear() { await this.side.api.ask(this.at(`/threads/${this.row.id}/actions`), { action: 'clear' }); }

  async answer(ask, given) {
    const choice = given && String(given.choice || '');
    if (ask.kind === 'question') {
      if (choice) await this.side.api.ask(this.at('/answers'), { ask_id: ask.id, text: choice }); else await this.stop({ id: ask.turn_id });
    } else await this.side.api.ask(this.at('/answers'), { ask_id: ask.id, decision: choice === 'allow' ? 'allow' : 'deny' });
  }
}

function wordsOf(t) {
  if (t.run) return `${t.run.kind === 'trigger' ? 'Trigger' : 'Schedule'}: ${t.run.name || t.run.about || t.run.routine_id}`;
  return t.text || t.command || 'Go on';
}

/** Emits change(talk) and models(), as the box's side does. */
export class BotsSide extends EventEmitter {
  constructor({ socketPath, name, log = () => {}, retryMs, mine = [] }) {
    super();
    Object.assign(this, { name, log, bots: new Map(), talks: new Map(), mine, shown: new Map() });
    this.api = new Client({ socketPath, name, retryMs });
  }

  start() {
    return this.api.listen({
      up: () => { this.load().catch((err) => { this.log(`bots: ${err.message}`); if (this.api.ws) this.api.ws.socket.destroy(); }); },
      told: (m) => this.told(m),
    });
  }

  stop() { this.api.close(); }

  modelOf(bot) { return `bot-${bot}`; }
  models() { return [...this.bots].filter(([, b]) => b.view && b.view.bot.installed).map(([id, b]) => ({ id: this.modelOf(id), name: b.view.bot.name })); }
  owns(id) { this.mine.push(id); if (this.mine.length > MINE) this.mine.shift(); this.emit('owns'); }

  async load() {
    const hello = await this.api.get('/v1');
    this.api.say({ op: 'listen', id: 'events', channel: 'events', after: hello.journal.head, types: ['bot.changed'] });
    for (const b of hello.bots.filter((x) => x.blocks.includes('conversation'))) {
      const had = this.bots.get(b.id);
      if (!had) this.bots.set(b.id, { view: null });
      this.api.say({ op: 'listen', id: `view-${b.id}`, channel: 'bot', bot_id: b.id, after: had && had.view ? had.view.cursor : null });
      if (this.shown.get(b.id)) this.api.say({ op: 'listen', id: `live-${b.id}`, channel: 'live', bot_id: b.id });
    }
  }

  told(m) {
    if (m.id === 'events') { if (m.op === 'reset') this.load().catch((err) => this.log(`bots: ${err.message}`)); return; }
    const [, kind, id] = m.id.match(/^(view|live)-(.*)$/) || [];
    const b = this.bots.get(id);
    if (!b) return;
    if (kind === 'live') {
      const t = this.talks.get(`bot:${id}:${m.thread_id}`);
      if (m.op !== 'live' || !t) return;
      if (m.whole || !t.written.has(m.turn_id)) t.written.set(m.turn_id, new Writing());
      for (const e of m.events) t.written.get(m.turn_id).take(e);
      this.emit('change', t);
      return;
    }
    if (m.op === 'view') b.view = m.view;
    else if (m.op === 'changes') for (const c of m.changes) change(b.view, c);
    else return;
    if (m.op === 'view' || m.changes.some((c) => c.part === 'bot')) this.emit('models');
    this.look(id, b.view);
  }

  look(id, view) {
    for (const [i, row] of view.threads.entries()) {
      const key = `bot:${id}:${row.id}`;
      let t = this.talks.get(key);
      if (!t) { if (row.archived) continue; t = new Thread(this, id, row); this.talks.set(key, t); }
      t.row = row;
      t.first = i === 0;
      for (const turn of t.written.keys()) if (!row.turns.includes(turn)) t.written.delete(turn);
      if (t.gone) this.talks.delete(key);
      this.emit('change', t);
    }
    for (const [key, t] of this.talks) if (t.bot === id && !view.threads.includes(t.row)) { this.talks.delete(key); t.row = { ...t.row, archived: true }; this.emit('change', t); }
  }

  /** Somebody looks at a turn being written, or not any more: only then is it taken word by word, and is the bot told that somebody watches. */
  watch(bot, by) {
    const n = (this.shown.get(bot) || 0) + by;
    const was = this.shown.get(bot) || 0;
    this.shown.set(bot, n);
    if (!was && n) this.api.say({ op: 'listen', id: `live-${bot}`, channel: 'live', bot_id: bot });
    if (was && !n) this.api.say({ op: 'unlisten', id: `live-${bot}` });
  }

  /** The first thread begun in T3 is the bot's own first one; another is a new one, about the folder it was begun in. */
  async open({ model, folder, text, images, free }) {
    const id = [...this.bots.keys()].find((b) => this.modelOf(b) === model);
    const { threads } = this.bots.get(id).view;
    let key = folder ? null : threads.map((t) => `bot:${id}:${t.id}`).slice(0, 1).find(free);
    if (!key) {
      const { thread_id: made } = await this.api.ask(`/v1/bots/${id}/threads`, { name: text.replace(/\s+/g, ' ').trim().slice(0, 40) || 'T3 Code', scope: folder, autonomy: null });
      key = `bot:${id}:${made}`;
      for (const end = Date.now() + LOST_MS; !this.talks.has(key);) {
        if (Date.now() > end) throw new Error('the bot opened a conversation and does not show it');
        await new Promise((r) => { setTimeout(r, 20); });
      }
    }
    const talk = this.talks.get(key);
    return { talk, name: await talk.say(text, images) };
  }
}

function change(v, { cursor, part, id, value }) {
  v.cursor = cursor;
  if (part === 'bot') { v.bot = value; return; }
  if (id === 'all') { v.blocks = { ...v.blocks, [part]: value }; return; }
  const list = v[`${part}s`];
  const at = list.findIndex((x) => x.id === id);
  if (value === null) { if (at >= 0) list.splice(at, 1); } else if (at < 0) list.push(value); else list[at] = value;
}
