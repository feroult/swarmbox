// The events of a bot, from what its engine says happened. What was told is in the journal itself (`own.key`), so a restart tells what happened
// while the service was away, once, and what is older than the journal is never told.
import { start, time } from '../api/words.mjs';

const plain = (s) => start(String(s || '').replace(/[`*_~#>]/g, '').replace(/\s+/g, ' ').trim(), 280);
const REQUEST = /^req_[0-9A-HJKMNP-TV-Z]{10,26}$/;

export class Facts {
  constructor({ bot, journal, now }) {
    Object.assign(this, { bot, journal, now, asks: new Map() });
    this.told = new Set();
    for (const { event, own } of journal.after(0, Infinity)) {
      if (event.bot_id !== bot || !own) continue;
      this.told.add(own.key);
      if (event.type === 'bot.waiting') this.asks.set(event.data.ask.id, event.data.ask);
      if (event.type === 'bot.answered') this.asks.delete(event.data.ask_id);
    }
  }

  /** The first event of the journal: nothing from before it is news. */
  get from() { return this.journal.entries.length ? Date.parse(this.journal.entries[0].event.at) : Infinity; }

  add(type, key, at, { thread = null, turn = null, request = null }, data) {
    if (this.told.has(key)) return;
    this.told.add(key);
    if (at < this.from) return;
    this.journal.add({ type, at: time(at), bot_id: this.bot, thread_id: thread, turn_id: turn, request_id: REQUEST.test(request || '') ? request : null, data }, { key });
  }

  /** `card`: the bot as a list shows it. */
  tell({ card, asks, facts }) {
    const now = this.now();
    // the words of a bot that is doing something change all the time; an event is for what stays
    const is = JSON.stringify([card.name, card.installed, card.main, card.state === 'off', card.problem && card.problem.code]);
    if (this.is !== is) {
      const known = this.is === undefined ? this.journal.entries.findLast((e) => e.event.bot_id === this.bot && e.event.type === 'bot.changed') : null;
      if (!known || known.own.is !== is) this.journal.add({ type: 'bot.changed', at: time(now), bot_id: this.bot, thread_id: null, turn_id: null, request_id: null, data: { bot: card } }, { key: '', is });
      this.is = is;
    }
    const news = [];
    const turns = new Map(facts.turns.map((t) => [t.turn, t]));
    for (const t of facts.turns) {
      const where = { thread: t.thread, turn: t.turn, request: t.request };
      if (t.started) news.push(['bot.turn_started', `started ${t.turn}`, t.started * 1000, where, { source: t.source }]);
      if (t.ended) news.push(['bot.turn_ended', `ended ${t.turn}`, t.ended * 1000, where, { outcome: t.outcome, quiet: t.quiet, said: plain(t.said) }]);
    }
    for (const s of facts.said) news.push(['bot.said', `said ${s.id}`, s.at * 1000, s.turn ? { thread: s.turn.thread, turn: s.turn.id } : {}, { text: s.text, level: s.level }]);
    const open = new Set(asks.map((a) => a.id));
    for (const a of asks) {
      const where = { thread: a.thread_id, turn: a.turn_id, request: (turns.get(a.turn_id) || {}).request };
      if (!this.told.has(`waiting ${a.turn_id} ${a.id}`)) this.asks.set(a.id, a);
      news.push(['bot.waiting', `waiting ${a.turn_id} ${a.id}`, now, where, { ask: a }]);
    }
    for (const a of [...this.asks.values()]) {
      if (open.has(a.id)) continue;
      this.asks.delete(a.id);
      const d = facts.decided(a.turn_id).find((x) => x.approval_id === a.id);
      news.push(['bot.answered', `answered ${a.turn_id} ${a.id}`, d && d.decided_at ? d.decided_at * 1000 : now, { thread: a.thread_id, turn: a.turn_id }, { ask_id: a.id, outcome: (d && d.outcome) || 'answered' }]);
    }
    for (const n of news.sort((a, b) => a[2] - b[2])) this.add(...n);
    // what neither the journal nor the engine knows any more is not remembered
    if (this.told.size > 20000) this.told = new Set([...news.map((n) => n[1]), ...this.journal.after(0, Infinity).map((e) => e.own && e.own.key)]);
  }
}
