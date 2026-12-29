// The bot the panel shows, as its service tells it (bots-v1, docs/bots.md): the main one, or the first that talks when nobody was chosen. Nothing here
// asks which bot that is: a panel draws what it has.
import path from 'node:path';
import { Client } from '../api/client.mjs';
import { unavailable } from '../api/refusal.mjs';
import { runDir } from './box.mjs';

const ENDED_SHOWN_MS = 10000;
const SHOWN_MS = 5000;       // how long an answer waits for the view to show what it did
const STEPS = 40;
const OVER = new Set(['done', 'stopped', 'failed']);
const ms = (at) => (at ? Date.parse(at) : 0);

export class BotLink {
  constructor({ env = process.env, socketPath = path.join(runDir(env), 'bots', 'bots.sock'), ...times } = {}) {
    this.client = new Client({ socketPath, name: 'cockpit', patienceMs: 3000, ...times });
    Object.assign(this, { view: null, id: null, waiting: new Set() });
    this.changed = () => {};
  }

  start() {
    this.client.listen({
      up: () => { this.client.say({ op: 'listen', id: 'cards', channel: 'events', after: null, types: ['bot.changed'] }); this.choose(); },
      told: (m) => this.told(m),
      down: () => {
        this.id = null;
        // what it said stays to be read, and nothing of it runs
        if (this.view) this.view = { ...this.view, bot: { ...this.view.bot, state: 'off' }, threads: this.view.threads.map((t) => ({ ...t, state: 'off', asks: [] })) };
        this.show();
      },
    });
  }

  close() { this.client.close(); }

  async choose() {
    let hello;
    try { hello = await this.client.get('/v1'); } catch (_) { return; }
    const id = hello.main_bot || (hello.bots.find((b) => b.blocks.includes('conversation')) || {}).id || null;
    if (id === this.id) return;
    this.id = id;
    if (id) { this.client.say({ op: 'listen', id: 'bot', channel: 'bot', bot_id: id, after: null }); return; }
    this.client.say({ op: 'unlisten', id: 'bot' });
    this.view = null;
    this.show();
  }

  told(m) {
    if (m.id === 'cards') { if (m.op === 'events' || m.op === 'reset') this.choose(); return; }
    if (m.op === 'view') this.view = m.view;
    else if (m.op === 'changes' && this.view) for (const c of m.changes) this.change(c);
    else return;
    this.show();
  }

  change({ cursor, part, id, value }) {
    const v = this.view;
    v.cursor = cursor;
    if (part === 'bot') v.bot = value;
    else if (id === 'all') v.blocks = { ...v.blocks, [part]: value };
    else {
      const list = v[`${part}s`];
      const at = list.findIndex((x) => x.id === id);
      if (value === null) list.splice(at, at < 0 ? 0 : 1);
      else if (at < 0) list.push(value);
      else list[at] = value;
    }
  }

  show() { for (const f of [...this.waiting]) f(); this.changed(); }

  panel(terminals = []) { return panelOf(this.view, terminals); }

  /** Something asked of the bot; it is over when the panel shows what it did. */
  async ask(where, body) {
    if (!this.id) throw unavailable('the bots of the box do not answer');
    const { cursor } = await this.client.ask(`/v1/bots/${this.id}${where}`, body);
    const there = () => {
      const [a, n] = this.view.cursor.split(':');
      const [b, m] = cursor.split(':');
      return a !== b || Number(n) >= Number(m);
    };
    if (!cursor || !this.view || there()) return;
    await new Promise((ok) => {
      const over = () => { clearTimeout(timer); this.waiting.delete(look); ok(); };
      const look = () => { if (!this.view || there()) over(); };
      const timer = setTimeout(over, SHOWN_MS);
      this.waiting.add(look);
    });
  }

  say(thread, text) { return this.ask(`/threads/${thread}/messages`, { text, spoken: false, command: null }); }
  stop(thread) { return this.ask(`/threads/${thread}/actions`, { action: 'stop', turn_id: null }); }
  decide(ask, decision) { return this.ask('/answers', { ask_id: ask, decision }); }
}

/** idle, working, queued, allow? (it waits for the person), sending (it goes on by itself unless stopped), the end of a turn for a moment, off. */
function stateOf(thread, turn, pending, now) {
  if (thread.state === 'off') return 'off';
  if (pending) return pending.mode === 'veto' ? 'sending' : 'allow?';
  if (turn && OVER.has(turn.state) && now - ms(turn.ended_at) <= ENDED_SHOWN_MS && !thread.queue.length) return turn.state;
  if (thread.state === 'waiting') return thread.asks.length ? 'working' : 'allow?';
  return thread.state;
}

/** What it did, in one line: the name of the action and what it was done to. The words of an action are the bot's. */
function didOf({ name, args = {} }) {
  const about = [args.text, args.command, args.tab, args.path, args.name, args.target, args.title].find((x) => typeof x === 'string' && x);
  return [name.replaceAll('_', ' '), typeof args.action === 'string' ? args.action : '', about || ''].filter(Boolean).join(' ');
}

/** The last turn, one line for each thing it did. */
const stepsOf = (turn) => (!turn ? [] : [
  { kind: 'goal', text: turn.command || turn.text }, ...turn.steps.map((s) => ({ kind: s.outcome === 'failed' ? 'err' : 'info', text: didOf(s.action) })),
  ...turn.notes.map((text) => ({ kind: 'ok', text })), { kind: { done: 'ok', stopped: 'warn' }[turn.state] || 'err', text: turn.reply || (turn.problem ? turn.problem.message : '') },
]).filter((s) => s.text).slice(-STEPS);

/** The agents that wait for an answer in their own terminal: not of the bot, and answered at the same place. */
const blockedOf = (terminals) => terminals.filter((t) => t.status && t.status.state === 'blocked').map((t) => ({ session: t.session, tab: t.tab, name: t.title || t.name || t.tab, msg: t.status.msg || '' }));

/** `view`: null while the service does not answer, or when there is no bot. */
export function panelOf(view, terminals = [], now = Date.now()) {
  const blocked = blockedOf(terminals);
  const { id = '', name = '', installed = false, state: is = 'off' } = view ? view.bot : {};
  const thread = view && view.threads[0];
  if (!thread) return { bot: { id, name, installed }, up: is !== 'off', state: is, thread: 'default', pending: null, steps: [], blocked };
  const turn = view.turns.find((t) => t.id === thread.turn_id);
  const a = thread.asks.find((x) => x.kind === 'approval');
  const pending = a ? { id: a.id, mode: a.mode === 'countdown' ? 'veto' : 'approve', text: a.text, tab: a.tab || '', deadline: a.deadline ? ms(a.deadline) / 1000 : null } : null;
  return { bot: { id, name, installed }, up: is !== 'off', state: is === 'off' ? 'off' : stateOf(thread, turn, pending, now), thread: thread.id, pending, steps: stepsOf(turn), blocked };
}
