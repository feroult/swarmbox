// The Studio's side of the bots of the box (contracts/bots-v1, docs/bots.md): the bot its panel shows, which is the main bot, followed on the
// WebSocket of the bots service, and what a page asks of it. It never asks which bot that is.
//
//   panel(terminals)          the bot as the panel draws it (bots-view.mjs), also while the service does not answer
//   ask(method, where, body)  a request about that bot, done once; it is over when this link shows what it did
//   changed(), live(pieces)   told of every change of the view, and of the turns being written while somebody watches (watch)
import { randomBytes } from 'node:crypto';
import http from 'node:http';
import path from 'node:path';
import { ApiError } from './http-utils.mjs';
import { panelOf, piecesOf, summariesOf } from './bots-view.mjs';

const RETRY_MS = 250;
const RETRY_MAX_MS = 5000;
const LOST_MS = 45000;     // the service pings every 20 s
const CALL_MS = 35000;
const SHOWN_MS = 5000;     // how long an answer waits for the view to show what it did
const CARDS = ['bot.changed'];

export class BotRefusal extends ApiError {}

export class BotsLink {
  constructor({ env = process.env, home = env.HOME || '', client = 'studio', socketPath = path.join(env.SB_RUN_DIR || env.SWARMBOX_TEST_RUN_DIR || '/tmp/swarmbox', 'bots', 'bots.sock'), retryMs = RETRY_MS } = {}) {
    Object.assign(this, { socketPath, home, client, retryMs, wait: retryMs, bots: [], view: null, id: null, ws: null, timer: null, closed: false, watched: false, written: new Map() });
    this.changed = () => {};
    this.live = () => {};
    this.waiting = new Set();
  }

  /** It is over once the first view is here, or the service does not answer. */
  start() { this.closed = false; return this._connect(); }

  close() {
    this.closed = true;
    clearTimeout(this.timer);
    if (this.ws) this.ws.terminate();
  }

  async _connect() {
    const { WebSocket } = await import('ws'); // only who follows a bot needs it
    if (this.closed) return null;
    return new Promise((ready) => {
      const ws = new WebSocket(`ws+unix://${this.socketPath}:/v1/listen`, { perMessageDeflate: false });
      this.ws = ws;
      this.ready = ready;
      let beat = null;
      const alive = () => { clearTimeout(beat); beat = setTimeout(() => ws.terminate(), LOST_MS); if (beat.unref) beat.unref(); };
      ws.on('open', () => { this.wait = this.retryMs; alive(); this._say({ op: 'listen', id: 'cards', channel: 'events', after: null, types: CARDS }); this._choose(); });
      ws.on('ping', alive);
      ws.on('message', (raw) => { alive(); this._take(JSON.parse(raw)); });
      ws.on('error', () => {});
      ws.on('close', () => {
        clearTimeout(beat);
        this.ws = null;
        this.id = null;
        this.written.clear();
        if (this.view) { this.view = away(this.view); this._show(); }
        ready();
        if (this.closed) return;
        this.timer = setTimeout(() => this._connect(), this.wait);
        if (this.timer.unref) this.timer.unref();
        this.wait = Math.min(this.wait * 1.5, RETRY_MAX_MS);
      });
    });
  }

  _say(o) { if (this.ws && this.ws.readyState === 1) this.ws.send(JSON.stringify(o)); }

  /** The bot the panel shows: the main one, or the first that talks. */
  async _choose() {
    let hello;
    try { hello = await this._request('GET', '/v1'); } catch (_) { return; }
    this.bots = hello.bots;
    const id = hello.main_bot || (hello.bots.find((b) => b.blocks.includes('conversation')) || {}).id || null;
    if (id === this.id) return;
    this.id = id;
    this.written.clear();
    if (!id) { this.view = null; this._say({ op: 'unlisten', id: 'bot' }); this._say({ op: 'unlisten', id: 'live' }); this._show(); this.ready(); return; }
    this._say({ op: 'listen', id: 'bot', channel: 'bot', bot_id: id, after: null });
    this._listen();
  }

  _listen() { if (this.id) this._say(this.watched ? { op: 'listen', id: 'live', channel: 'live', bot_id: this.id } : { op: 'unlisten', id: 'live' }); }

  /** Whether somebody looks: only then does it take the turns as they are written, and is the bot told so. */
  watch(on) { if (on !== this.watched) { this.watched = on; if (!on) this.written.clear(); this._listen(); } }

  _take(m) {
    if (m.id === 'cards') { if (m.op === 'events' || m.op === 'reset') this._choose(); return; }
    if (m.op === 'view') { this.view = m.view; this._show(); this.ready(); return; }
    if (m.op === 'changes' && this.view) {
      for (const c of m.changes) this._change(c);
      this._show();
      return;
    }
    if (m.op !== 'live') return;
    const pieces = piecesOf(m.events);
    const had = m.whole ? [] : this.written.get(m.turn_id) || [];
    this.written.set(m.turn_id, joined([...had, ...pieces]));
    this.live({ thread: m.thread_id, turn: m.turn_id, events: pieces, whole: m.whole });
  }

  _change({ cursor, part, id, value }) {
    const v = this.view;
    v.cursor = cursor;
    if (part === 'bot') v.bot = value;
    else if (id === 'all') v.blocks = { ...v.blocks, [part]: value };
    else {
      const list = v[`${part}s`];
      const at = list.findIndex((x) => x.id === id);
      if (value === null) list.splice(at, 1);
      else if (at < 0) list.push(value);
      else list[at] = value;
      // a turn that is over is told whole by the view
      if (part === 'turn' && (!value || value.ended_at)) this.written.delete(id);
    }
  }

  _show() { for (const f of [...this.waiting]) f(); this.changed(); }

  /** What it says of each tab in one line, by its address. */
  summaries() { return summariesOf(this.view); }

  /** The settings of the bot, with what each one takes: { revision, items }, or null. */
  settings() { return (this.view && this.view.blocks.settings) || null; }

  panel(terminals = []) { return panelOf(this.view, { terminals, home: this.home }); }

  /** The turns being written, from their beginning, for a page that comes in the middle. */
  begun() { return [...this.written].filter(([, events]) => events.length).map(([turn, events]) => ({ turn, events })); }

  async ask(method, where, body) {
    if (!this.id) throw new BotRefusal(503, 'unavailable', 'the bots of the box do not answer');
    const done = await this._request(method, `/v1/bots/${this.id}${where}`, { request: this._named(), ...body });
    await this._shown(done.cursor);
    return done;
  }

  /** Who takes what is said when no conversation is open, and whom the panel shows; null: nobody in particular. */
  async setMain(id) {
    await this._request('PATCH', '/v1', { request: this._named(), main_bot: id });
    await this._choose();
  }

  _named() { return { id: `req_${ulid()}`, author: { client: this.client, device: null, actor: null } }; }

  /** What the bot has that the view only names. */
  async read(where) {
    if (!this.id) throw new BotRefusal(503, 'unavailable', 'the bots of the box do not answer');
    return this._request('GET', `/v1/bots/${this.id}${where}`);
  }

  _shown(cursor) {
    const there = () => {
      if (!this.view || !cursor) return true;
      const [a, n] = this.view.cursor.split(':');
      const [b, m] = cursor.split(':');
      return a !== b || Number(n) >= Number(m);
    };
    if (there()) return null;
    return new Promise((ok) => {
      const over = () => { clearTimeout(timer); this.waiting.delete(look); ok(); };
      const look = () => { if (there()) over(); };
      const timer = setTimeout(over, SHOWN_MS);
      this.waiting.add(look);
    });
  }

  _request(method, where, body) {
    return new Promise((resolve, reject) => {
      const data = body === undefined ? null : JSON.stringify(body);
      const away = (why) => reject(new BotRefusal(503, 'unavailable', `the bots of the box do not answer: ${why}`));
      const req = http.request({ socketPath: this.socketPath, method, path: where, timeout: CALL_MS, headers: data === null ? {} : { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(data) } }, (res) => {
        const parts = [];
        res.on('data', (c) => parts.push(c));
        res.on('error', (err) => away(err.message));
        res.on('end', () => {
          let o = null;
          try { o = JSON.parse(Buffer.concat(parts).toString('utf8')); } catch (_) { away('not JSON'); return; }
          if (res.statusCode < 300) resolve(o); else reject(new BotRefusal(res.statusCode, o.error.code, o.error.message));
        });
      });
      req.on('timeout', () => req.destroy(new Error('no answer in time')));
      req.on('error', (err) => away(err.message));
      req.end(data === null ? undefined : data);
    });
  }
}

/** The last view while the service is away: all of it stays to be read, and nothing of it runs. */
const away = (v) => ({
  ...v, bot: { ...v.bot, state: 'off', problem: { code: 'restarting', message: 'the bots of the box do not answer', fields: {}, until: null } },
  threads: v.threads.map((t) => ({ ...t, state: 'off', asks: [] })),
});

/** Pieces of one text that follow each other are one. */
export function joined(pieces) {
  const out = [];
  for (const p of pieces) {
    const last = out.at(-1);
    if (last && p.type.endsWith('.delta') && last.type === p.type && last.block === p.block) out[out.length - 1] = { ...p, text: last.text + p.text };
    else out.push(p);
  }
  return out;
}

const LETTERS = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
function ulid() {
  let time = '';
  for (let i = 0, t = Date.now(); i < 10; i++, t = Math.floor(t / 32)) time = LETTERS[t % 32] + time;
  return time + [...randomBytes(16)].map((b) => LETTERS[b & 31]).join('');
}

// A client with no bots service (a test's): a panel with nobody in it.
const nobody = async () => { throw new BotRefusal(503, 'unavailable', 'no bots here'); };
const NONE = { bots: [], panel: (terminals) => panelOf(null, { terminals }), summaries: () => ({}), settings: () => null, begun: () => [], watch() {}, close() {}, ask: nobody, read: nobody };
/** The bots beside the terminals of a client (server.mjs). */
export const botsOf = (hc) => hc.bots || NONE;
