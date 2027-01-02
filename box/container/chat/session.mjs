// One conversation in the box's own words, whatever the agent (docs/chat-mode.md, "The common format"). Its state is only a fold of the
// log the holder writes: the same log read again gives the same state, so an engine that crashed or was updated loses nothing.
//
//   items   user, text, thought, tool, plan, notice: what the page draws, in order
//   asks    permission, question, plan: what waits for the person
//   wants   the person's messages the agent has not been given yet
//           one it was given in the middle of a turn says how far it got (`delivery`): sent, read, later, lost
//   asides  the commands the adapter answers itself that have no answer yet: never a message to the agent
//   info    the settings and the state of the agent
//   facts   what happened, in order: a turn began or ended, a request opened or went away. Who was away reads on from the last one it knows
//
// A window gets numbered changes (`ops`): all, set, append, info, ask, unask, want, unwant, wipe.
import { createHash } from 'node:crypto';

const MAX_OPS = 4000;          // changes kept for a window that comes back
const OPEN = new Set(['writing', 'pending', 'running']);
// The first words of a message, cut between two of them
const shortTitle = (text, max = 60) => {
  const s = text.replace(/\s+/g, ' ').trim();
  return s.length <= max ? s : `${s.slice(0, max).replace(/\s+\S*$/, '')}…`;
};

const MAX_FACTS = 500;          // facts kept for who comes back
const MAX_PROMPTS = 50;         // messages of the person the last-prompt bar goes back to
export const MAX_OUTPUT = 60000; // characters of a tool's output kept in an item

const same = (a, b) => a === b || JSON.stringify(a) === JSON.stringify(b);

export class Session {
  constructor(id, meta, adapter) {
    this.id = id;
    this.meta = meta;
    this.adapter = adapter;
    this.subs = new Set();
    this.seq = 0;
    this.ops = [];
    this.now = 0;
    this.last = 0; // when anything last passed between the box and the agent
    this.items = [];
    this.byId = new Map();
    this.asks = new Map();
    this.wants = new Map();
    this.asides = new Map();
    this.calls = new Map(); // what the engine asked the running agent and waits for: { resolve, reject } by the message's name
    this.images = new Map();
    this.facts = [];
    this.x = {}; // the adapter's own notes on the running process
    this.info = {
      agent: meta.agent, cwd: meta.cwd, title: meta.title || '', nativeId: null,
      model: meta.model || null, mode: meta.mode || null, effort: null,
      models: [], modes: adapter.modes || [], efforts: [], commands: [],
      context: null, cost: null, tasks: [],
      turn: false, activity: '', since: 0,
      proc: false, run: 0, place: 'chat', tab: null, login: false, error: null,
      can: adapter.can || {},
    };
  }

  // ---- what the adapters use

  op(o) {
    o.n = ++this.seq;
    this.ops.push(o);
    if (this.ops.length > MAX_OPS) this.ops.splice(0, 1000);
    for (const f of this.subs) f(o);
  }

  has(id) { return this.byId.has(id); }
  get(id) { return this.byId.get(id); }

  set(id, patch) {
    let it = this.byId.get(id);
    if (!it) {
      it = { id, at: this.now, ...patch };
      this.byId.set(id, it);
      this.items.push(it);
      this.op({ op: 'set', id, add: true, patch: { at: it.at, ...patch } });
      return it;
    }
    const diff = {};
    for (const k of Object.keys(patch)) if (!same(it[k], patch[k])) diff[k] = patch[k] === undefined ? null : patch[k];
    if (Object.keys(diff).length) {
      Object.assign(it, diff);
      this.op({ op: 'set', id, patch: diff });
    }
    return it;
  }

  append(id, field, text) {
    const it = this.byId.get(id);
    if (!it || !text) return;
    it[field] = (it[field] || '') + text;
    this.op({ op: 'append', id, field, text });
  }

  patch(p) {
    const diff = {};
    for (const k of Object.keys(p)) if (!same(this.info[k], p[k])) diff[k] = p[k];
    if ('turn' in diff) diff.since = this.now;
    if (!Object.keys(diff).length) return;
    const stopping = this.info.activity === 'stopping';
    Object.assign(this.info, diff);
    if (diff.turn) this.turnBegan();
    else if (diff.turn === false) this.fact('turn_ended', { outcome: stopping ? 'stopped' : this.info.error ? 'failed' : this.outcome, said: this.lastText().slice(0, 280) });
    this.op({ op: 'info', patch: diff });
  }

  // Named by its time and its place among those of the same moment: the same log read again gives the same names.
  fact(what, more = {}) {
    if (this.reading) return; // the agent's own transcript tells the past
    const last = this.facts.at(-1);
    this.facts.push({ id: `${this.now}.${last && last.at === this.now ? Number(last.id.split('.')[1]) + 1 : 0}`, at: this.now, what, ...more });
    if (this.facts.length > MAX_FACTS) this.facts.splice(0, 100);
  }

  // The facts after one; the older ones may be gone.
  factsAfter(id) {
    const i = this.facts.findIndex((f) => f.id === id);
    if (i >= 0) return this.facts.slice(i + 1);
    const at = Number(String(id).split('.')[0]) || 0;
    return this.facts.filter((f) => f.at > at);
  }

  turnBegan() {
    this.outcome = 'done';
    const said = this.items.findLast((i) => i.type === 'user' && !i.parent && !i.aside && !['later', 'lost'].includes(i.delivery));
    const message = said && said.id !== this.begun ? said.id : null; // null: the agent began by itself
    if (message) this.begun = message;
    this.fact('turn_started', { message });
  }

  ask(a) {
    const full = { ...a, at: this.now };
    this.asks.set(a.id, full);
    this.fact('waiting', { ask: { id: a.id, at: this.now, kind: a.kind, title: a.title || (a.questions && a.questions[0] ? a.questions[0].text : '') } });
    this.op({ op: 'ask', ask: publicAsk(full) });
  }

  unask(id) {
    const a = this.asks.get(id);
    if (!a) return;
    this.asks.delete(id);
    this.fact('answered', { ask: { id, at: a.at } });
    this.op({ op: 'unask', id });
  }

  // The adapter read the agent's answer to a message: whoever waits for it gets it. A log read again has nobody waiting.
  reply(w, value, error = '') {
    const c = this.calls.get(w);
    if (!c) return;
    this.calls.delete(w);
    if (error) c.reject(Object.assign(new Error(error), { code: 'refused' })); else c.resolve(value);
  }

  // The box's own words. `code` is what the page translates, `text` what everything else reads.
  notice(code, text, { level = 'info', ...args } = {}) {
    if (code === 'stopped') this.outcome = 'stopped';
    else if (level === 'error' && this.outcome === 'done') this.outcome = 'failed';
    this.set(`n${this.info.run}.${this.items.length}.${this.now}`, { type: 'notice', level, code, text, args });
  }

  // A picture is kept once, by its hash; an item names it and the page asks for it by that name.
  image(mime, data) {
    const id = createHash('sha256').update(data).digest('hex').slice(0, 16);
    if (!this.images.has(id)) this.images.set(id, { mime, data });
    return { id, mime };
  }

  // The conversation starts over (a /clear, or its history read again): the settings stay.
  wipe() {
    this.items = [];
    this.byId = new Map();
    this.op({ op: 'wipe' });
  }

  // What a turn leaves open when it ends badly.
  settle(status = 'stopped') {
    for (const it of this.items) {
      if (it.type === 'tool' && OPEN.has(it.status)) this.set(it.id, { status });
      if (it.live) this.set(it.id, { live: false });
    }
    for (const id of [...this.asks.keys()]) this.unask(id);
  }

  // The agent's model has this message now. In the middle of a turn that goes on, it steered it.
  read(id) {
    const it = this.byId.get(id);
    if (!it || !['sent', 'later'].includes(it.delivery)) return;
    const steered = it.delivery === 'sent' && this.info.turn && this.info.activity !== 'stopping' && this.outcome !== 'stopped';
    this.set(id, { delivery: 'read', ...(steered ? { steered } : {}) });
  }

  // The turn ended before the agent read what it was given: `later`, with the next message; `lost`, never.
  unread(how) { for (const it of this.items) if (it.delivery === 'sent') this.set(it.id, { delivery: how }); }

  quiet() { for (const it of this.items) if (it.live) this.set(it.id, { live: false }); }

  // ---- one line of the log

  feed({ t, d, v, w }) {
    this.now = t || this.now;
    if (d === 'i' || d === 'o' || d === 'hist') this.last = this.now;
    switch (d) {
      case 'start':
        this.stderr = '';
        this.x = {};
        this.patch({ proc: true, run: this.info.run + 1, place: 'chat', tab: null, error: null, turn: false, activity: '' });
        this.adapter.begin(this, v);
        break;
      case 'end': {
        const lost = this.info.turn;
        if (lost) this.outcome = 'failed';
        this.settle();
        this.unread('lost');
        this.patch({ proc: false, turn: false, activity: '', tasks: [] });
        if (lost) this.notice('died', `The agent's process ended in the middle of a turn (${v.signal || `code ${v.code}`}).`, { level: 'error', why: String(v.signal || v.code), ...(this.stderr ? { said: this.stderr.slice(-500) } : {}) });
        else if (v.code && !v.asked && !this.info.login && !(this.info.nativeId && this.adapter.ready(this))) { // it never came to listen
          const why = this.stderr || `code ${v.code}`;
          this.patch({ error: why });
          this.notice('no_start', `The agent did not start: ${why}`, { level: 'error', why });
        }
        break;
      }
      case 'i':
        if (w && this.wants.delete(w)) this.op({ op: 'unwant', id: w });
        this.adapter.sent(this, v);
        break;
      case 'o': this.adapter.got(this, v); break;
      case 'e': this.stderr = String(v); break;
      case 'aside':
        this.asides.set(v.id, v);
        this.set(v.id, { type: 'user', text: v.text, aside: true });
        this.set(`${v.id}:answer`, { type: 'text', text: '', aside: true, looking: true }); // its answer comes here, whatever is written meanwhile
        break;
      case 'answer':
        if (!this.asides.delete(v.id)) break;
        this.set(`${v.id}:answer`, { looking: undefined, ...(v.error ? { type: 'notice', level: 'error', code: 'agent_error', text: v.error, args: { why: v.error } } : { text: v.text }) });
        break;
      case 'want':
        if (this.asides.delete(v.id)) { // it is one for the agent after all
          this.set(v.id, { aside: undefined });
          this.set(`${v.id}:answer`, { looking: undefined, hidden: true });
        }
        this.wants.set(v.id, v);
        this.op({ op: 'want', want: publicWant(this, v) });
        break;
      case 'unwant': {
        const was = this.wants.get(v.id);
        if (!was) break;
        if (v.lost) { // a Stop came first: its words stay, for who wants to send them again
          const { images } = publicWant(this, was);
          this.set(v.id, { type: 'user', text: was.text, ...(images.length ? { images } : {}), delivery: 'lost' });
        }
        this.wants.delete(v.id);
        this.op({ op: 'unwant', id: v.id });
        break;
      }
      case 'place':
        this.patch({ place: v.place, tab: v.tab || null, ...(v.nativeId || v.nativeId === null ? { nativeId: v.nativeId } : {}) });
        this.placed = this.now;
        if (v.place === 'terminal') this.notice('to_terminal', 'Opened in the terminal.');
        else if (v.back) this.notice('to_chat', 'Back in the chat.');
        break;
      case 'hist': { // a line of the agent's own transcript: what it holds was said when the line says so
        const read = this.now;
        this.now = Date.parse(v.timestamp) || read;
        this.reading = true;
        try { this.adapter.history(this, v); } finally { this.reading = false; }
        this.now = read;
        break;
      }
      case 'wipe': this.wipe(); break;
      case 'note': this.notice(v.code, v.text, v.args); break;
      case 'title': this.patch({ title: v }); break;
      case 'settings': this.patch(v); break; // model, mode or effort chosen while the agent sleeps
      default:
    }
  }

  // ---- what the windows and the rest of the box read

  status() {
    const i = this.info;
    if (i.place === 'terminal') return 'terminal';
    if (i.login) return 'login';
    if (this.asks.size) return 'needs';
    if (i.turn) return 'working';
    if (i.error) return 'error';
    return this.wants.size ? 'working' : 'idle';
  }

  title() {
    const given = (this.meta.labels || {})['swarmbox.title'];
    if (given) return given;
    const first = this.items.find((i) => i.type === 'user' && i.text && !i.aside);
    return this.info.title || (first ? shortTitle(first.text) : '');
  }

  lastText() {
    const it = this.items.findLast((i) => i.type === 'text' && i.text && !i.parent && !i.aside);
    return it ? it.text : '';
  }

  // The last messages of the person, oldest first: the history of the last-prompt bar (docs/last-prompt.md).
  prompts(limit = MAX_PROMPTS) {
    return this.items.filter((i) => i.type === 'user' && i.text && !i.parent).slice(-limit).map(({ id, text, at }) => ({ id, text, at }));
  }

  // The newest of them, and how many the history has
  lastPrompt() {
    const all = this.prompts();
    return all.length ? { ...all[all.length - 1], n: all.length } : null;
  }

  // Their words alone: what the conversation is named after.
  requests(limit = 20) { return this.prompts(limit).filter((p) => !this.get(p.id).aside).map((p) => p.text); }

  summary() {
    const i = this.info;
    return {
      id: this.id, agent: i.agent, cwd: i.cwd, title: this.title(), labels: this.meta.labels || {}, status: this.status(),
      activity: i.activity, since: i.since, last_ms: this.last, last: this.lastText().slice(0, 2000), prompt: this.lastPrompt(),
      asks: [...this.asks.values()].map(publicAsk), tasks: i.tasks.length, proc: i.proc, run: i.run, place: i.place, tab: i.tab,
      native_id: i.nativeId, mode: i.mode, error: i.error, created: this.meta.created || 0,
      fact: this.facts.length ? this.facts.at(-1).id : '', owner: this.meta.owner || null, listed: this.meta.listed !== false,
    };
  }

  // The state a window starts from: the newest `limit` items and how many came before them.
  snapshot(limit = 200) {
    const from = Math.max(0, this.items.length - limit);
    return {
      op: 'all', n: this.seq, before: from, items: this.items.slice(from), asks: [...this.asks.values()].map(publicAsk),
      wants: [...this.wants.values()].map((v) => publicWant(this, v)), info: this.info,
    };
  }

  // The items before one, for a reader who goes up.
  older(id, limit = 200) {
    const at = this.items.findIndex((i) => i.id === id);
    if (at < 0) return null;
    const from = Math.max(0, at - limit);
    return { before: from, items: this.items.slice(from, at) };
  }
}

// `raw` is the agent's own message, kept for the answer: the windows do not get it.
export function publicAsk({ raw, ...rest }) { return rest; }

function publicWant(S, v) {
  return { id: v.id, text: v.text, at: v.at || S.now, images: (v.images || []).map((i) => S.image(i.mime, i.data)) };
}
