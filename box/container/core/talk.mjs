// A conversation as clients follow it: what the Chat engine streams, folded and told again in the words of box-v1, once for all who listen.
//
// Who listens is behind by some changes or by all of them, never waited for: a reader holds only the number it was given last, and takes what
// came since when its socket has room. When the changes it needs are gone it gets the whole conversation again.
import { randomBytes } from 'node:crypto';
import { askId, askOf, itemOf, liveOf, queuedOf } from './shape.mjs';
import { messageOf } from '../api/ids.mjs';
import { notFound, unavailable } from '../api/refusal.mjs';

const KEEP = 4000;       // changes kept
const LINGER_MS = 30000; // how long a conversation nobody listens to is still followed
const AWAY_MS = 2000;    // the engine starts again in less: longer than this is said
const PAGE = 200;
const CATCH_UP_MS = 2000;
const TOGETHER_MS = 15;

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

export class Talk {
  constructor({ session, address, ctx, chats, over, lingerMs = LINGER_MS, awayMs = AWAY_MS, keep = KEEP }) {
    Object.assign(this, { session, address, ctx, chats, over, lingerMs, awayMs, keep, id: randomBytes(5).toString('hex'), n: 0, changes: [], readers: new Set(), marks: new Set(), items: [], raw: new Map(), shown: new Map(), asks: new Map(), queue: new Map(), info: {}, older: 0, at: { n: -1, boot: '' }, tries: 0 });
    this.ready = new Promise((ok, no) => { this.isReady = ok; this.isLost = no; });
    this.ready.catch(() => {});
    this.open();
    this.rest();
  }

  open() {
    this.off = this.chats.stream(`chats/${this.address}/stream?after=${this.at.n}&boot=${this.at.boot}&limit=${PAGE}`, (o) => this.got(o), (err) => {
      if (this.ended) return;
      if (err.status === 404) { this.end(notFound('session')); return; }
      if (!this.there) this.isLost(unavailable('the chat engine is away'));
      if (!this.there && !this.readers.size) { this.end(null); return; }
      this.awayAt ??= Date.now();
      if (this.there && Date.now() - this.awayAt >= this.awayMs) { this.end(unavailable('the chat engine is away')); return; } // who follows is told, and comes back
      this.tries += 1;
      this.timer = setTimeout(() => this.open(), Math.min(5000, 50 * 2 ** this.tries));
    });
  }

  // ---- what the engine says

  got(o) {
    this.tries = 0;
    this.awayAt = null;
    this.fold(o);
    for (const f of [...this.marks]) f();
  }

  /** Once all that the engine had said up to its number `n` is here: who changed something reads it back changed. */
  reach({ boot, n }, ms = CATCH_UP_MS) {
    return new Promise((resolve) => {
      const done = () => { this.marks.delete(look); clearTimeout(timer); resolve(); };
      const look = () => { if (this.ended || (this.at.boot === boot && this.at.n >= n)) done(); };
      const timer = setTimeout(done, ms);
      this.marks.add(look);
      look();
    });
  }

  fold(o) {
    if (o.op === 'hello') { this.at.boot = o.boot; return; }
    if (o.op === 'gone') { this.end(notFound('session')); return; }
    if (o.n) this.at.n = o.n;
    if (o.op === 'all') {
      const again = this.there;
      this.raw = new Map(o.items.map((i) => [i.id, i]));
      this.order = o.items.map((i) => i.id);
      this.shown = new Map();
      for (const i of o.items) { const it = itemOf(i, this.ctx); if (it) this.shown.set(i.id, it); }
      this.asks = new Map(o.asks.map((a) => [a.id, a]));
      this.queue = new Map(o.wants.filter((w) => messageOf(w.id)).map((w) => [w.id, w]));
      this.info = o.info;
      this.live = liveOf(this.info);
      this.older = o.before;
      this.there = true;
      if (again) { this.n += 1; this.changes = []; this.wake(); } // nobody can go on: everybody takes the whole
      this.isReady();
      return;
    }
    const c = this.change(o);
    if (!c) return;
    this.n += 1;
    this.changes.push({ n: this.n, ...c });
    if (this.changes.length > this.keep) this.changes.splice(0, this.keep / 4);
    this.wake();
  }

  change(o) {
    switch (o.op) {
      case 'set': {
        let it = this.raw.get(o.id);
        if (it) Object.assign(it, o.patch); else { it = { id: o.id, ...o.patch }; this.raw.set(o.id, it); this.order.push(o.id); }
        const now = itemOf(it, this.ctx);
        const was = this.shown.get(o.id);
        if (now) this.shown.set(o.id, now); else this.shown.delete(o.id);
        if (!now) return was ? { op: 'item_gone', item_id: o.id } : null;
        return same(now, was) ? null : { op: 'item', item: now };
      }
      case 'append': {
        const it = this.raw.get(o.id);
        if (!it) return null;
        it[o.field] = (it[o.field] || '') + o.text;
        const was = this.shown.get(o.id);
        const now = itemOf(it, this.ctx);
        if (!now || same(now, was)) return null;
        this.shown.set(o.id, now);
        const field = o.field === 'typing' ? 'input' : o.field;
        const grew = was && typeof was[field] === 'string' && now[field] === was[field] + o.text && same({ ...was, [field]: '' }, { ...now, [field]: '' });
        return grew ? { op: 'append', item_id: o.id, field, text: o.text } : { op: 'item', item: now };
      }
      case 'info': {
        Object.assign(this.info, o.patch);
        const live = liveOf(this.info);
        if (same(live, this.live)) return null;
        this.live = live;
        return { op: 'live', live };
      }
      case 'ask': this.asks.set(o.ask.id, o.ask); return { op: 'ask', ask: askOf(o.ask, this.ctx) };
      case 'unask': { const a = this.asks.get(o.id); this.asks.delete(o.id); return a ? { op: 'ask_gone', ask_id: askId(a) } : null; }
      case 'want': if (!messageOf(o.want.id)) return null; this.queue.set(o.want.id, o.want); return { op: 'queued', queued: queuedOf(o.want, this.ctx) };
      case 'unwant': return this.queue.delete(o.id) ? { op: 'unqueued', message_id: messageOf(o.id) } : null;
      case 'wipe': Object.assign(this, { raw: new Map(), order: [], shown: new Map(), older: 0 }); return { op: 'cleared' };
      default: return null;
    }
  }

  // ---- what clients get

  cursor() { return `${this.id}:${this.n}`; }

  whole() {
    return {
      session_id: this.session, cursor: this.cursor(), items: this.order.map((id) => this.shown.get(id)).filter(Boolean).slice(-500), older: this.older,
      asks: [...this.asks.values()].map((a) => askOf(a, this.ctx)), queue: [...this.queue.values()].map((w) => queuedOf(w, this.ctx)), live: this.live,
    };
  }

  /** What a reader that has everything up to `n` needs: { changes } (maybe none) or { conversation }. */
  since(n, limit = 500) {
    const first = this.changes.length ? this.changes[0].n : this.n + 1;
    if (n === null || n > this.n || n < first - 1) return { conversation: this.whole(), n: this.n };
    const changes = this.changes.slice(n + 1 - first, n + 1 - first + limit);
    return { changes, n: changes.length ? changes.at(-1).n : n };
  }

  /** For who has no WebSocket: what came after the cursor, waited for when there is nothing yet. */
  async page(after, ms) {
    const n = after === null ? null : this.numberOf(after);
    if (n !== null && n >= this.n && ms > 0 && !this.ended) {
      await new Promise((resolve) => {
        let soon = null;
        const come = () => { soon ??= setTimeout(done, TOGETHER_MS); };
        const done = () => { clearTimeout(timer); clearTimeout(soon); off(); resolve(); };
        const timer = setTimeout(done, ms);
        const off = this.read(come);
      });
    } else this.read(() => {})(); // it is followed a while longer
    if (this.ended) throw this.why || unavailable('it is no longer followed');
    const s = this.since(n);
    return { cursor: `${this.id}:${s.n}`, changes: s.changes || [], conversation: s.conversation || null };
  }

  numberOf(cursor) {
    const [id, n] = String(cursor).split(':');
    return id === this.id ? Number(n) : null;
  }

  wake() { for (const f of this.readers) f(); }

  read(f) {
    clearTimeout(this.idle);
    this.readers.add(f);
    return () => { this.readers.delete(f); this.rest(); };
  }

  rest() {
    clearTimeout(this.idle);
    if (!this.readers.size && !this.ended) { this.idle = setTimeout(() => this.end(null), this.lingerMs); this.idle.unref(); }
  }

  /** `why`: a refusal for who still listens. */
  end(why) {
    if (this.ended) return;
    this.ended = true;
    this.why = why;
    clearTimeout(this.idle);
    clearTimeout(this.timer);
    if (this.off) this.off();
    this.isLost(why || unavailable('the chat engine is away'));
    this.over(this);
    this.wake();
    for (const f of [...this.marks]) f();
  }
}

/** The conversations somebody follows, one of each. */
export class Talks {
  constructor(options) { this.options = options; this.open = new Map(); }

  async of(session, address, ctx) {
    let t = this.open.get(session);
    if (t && t.address !== address) { t.end(unavailable('the session moved')); t = null; }
    if (!t) {
      t = new Talk({ ...this.options, session, address, ctx, over: (x) => { if (this.open.get(session) === x) this.open.delete(session); } });
      this.open.set(session, t);
    }
    await t.ready;
    return t;
  }

  stop() { for (const t of [...this.open.values()]) t.end(null); }
}
