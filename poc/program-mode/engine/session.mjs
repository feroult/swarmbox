// One conversation in the box's own language, whatever the agent is. The state is only a fold of the log the holder writes: reading the
// log again gives the same state. Items: user, text, thought, tool, plan, notice. Asks: permission, question, plan.
export class Session {
  constructor(id, meta, adapter) { this.id = id; this.meta = meta; this.a = adapter; this.subs = new Set(); this.seq = 0; this.ops = []; this.now = 0; this.clear(); }

  clear() {
    this.items = []; this.byId = new Map(); this.asks = new Map();
    this.info = { agent: this.meta.agent, cwd: this.meta.cwd, title: this.meta.title || '', nativeId: null, model: this.meta.model || null, mode: this.meta.mode || null, effort: null, models: [], modes: [], efforts: [], commands: [], context: null, cost: null, tasks: [], turn: false, activity: '', login: false, proc: false, place: 'chat', tab: null, seg: 0, error: null };
    this.x = {}; // the adapter's own notes
  }

  op(o) { o.n = ++this.seq; o.t = this.now; this.ops.push(o); if (this.ops.length > 4000) this.ops.splice(0, 1000); for (const f of this.subs) f(o); }

  set(id, patch) {
    let it = this.byId.get(id);
    if (!it) { it = { id, at: this.now }; this.byId.set(id, it); this.items.push(it); }
    Object.assign(it, patch); this.op({ op: 'set', id, patch, at: it.at }); return it;
  }

  append(id, field, text) { const it = this.byId.get(id); if (!it || !text) return; it[field] = (it[field] || '') + text; this.op({ op: 'append', id, field, text }); }

  patch(p) { const d = {}; for (const k of Object.keys(p)) if (JSON.stringify(this.info[k]) !== JSON.stringify(p[k])) d[k] = p[k]; if (!Object.keys(d).length) return; Object.assign(this.info, d); this.op({ op: 'info', patch: d }); }

  ask(a) { this.asks.set(a.id, { ...a, at: this.now }); this.op({ op: 'ask', ask: this.asks.get(a.id) }); }

  unask(id) { if (this.asks.delete(id)) this.op({ op: 'unask', id }); }

  notice(text, level = 'info') { this.set(`n${this.items.length}-${this.now}`, { type: 'notice', level, text }); }

  // The conversation starts over (a /clear, or history read again): the settings stay.
  wipe() { this.items = []; this.byId = new Map(); this.op({ op: 'wipe' }); }

  // What a turn leaves open when it ends badly.
  close(status = 'stopped') { for (const it of this.items) if (it.type === 'tool' && /^(running|pending)$/.test(it.status)) this.set(it.id, { status }); else if (it.live) this.set(it.id, { live: false }); for (const id of [...this.asks.keys()]) this.unask(id); }

  // One line of the log.
  feed({ t, d, v }) {
    this.now = t || this.now;
    if (d === 'start') { this.patch({ proc: true, place: 'chat', tab: null, seg: this.info.seg + 1, error: null, turn: false }); this.x = { hist: this.x.hist }; this.a.begin?.(this, v); }
    else if (d === 'end') { const lost = this.info.turn; this.close(); this.patch({ proc: false, turn: false, activity: '', tasks: [] }); if (lost) this.notice(`The agent's process ended in the middle of a turn (${v.signal || `code ${v.code}`}).`, 'error'); }
    else if (d === 'i') this.a.sent(this, v);
    else if (d === 'o') this.a.got(this, v);
    else if (d === 'e') this.x.stderr = v;
    else if (d === 'place') { const was = this.info.tab; this.patch({ place: v.place, tab: v.tab || null, ...(v.nativeId ? { nativeId: v.nativeId } : {}) }); if (v.place === 'terminal') this.notice('Opened in the terminal.'); else if (was) this.notice('Back in the chat.'); }
    else if (d === 'hist') this.a.history(this, v); // a line of the agent's own record, written by its terminal
    else if (d === 'title') this.patch({ title: v });
  }

  status() { const i = this.info; return i.place === 'terminal' ? 'terminal' : i.login ? 'login' : this.asks.size ? 'needs' : i.turn ? 'working' : i.error ? 'error' : 'idle'; }

  summary() { const last = this.items.findLast((i) => i.type === 'text' || i.type === 'user'); return { id: this.id, agent: this.info.agent, cwd: this.info.cwd, title: this.info.title || this.items.find((i) => i.type === 'user')?.text?.slice(0, 60) || 'New chat', status: this.status(), activity: this.info.activity, last: (last?.text || '').slice(-140), at: this.items.at(-1)?.at || this.now, asks: [...this.asks.values()], proc: this.info.proc }; }
}
