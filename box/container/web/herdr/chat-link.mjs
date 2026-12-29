// The Studio's side of the chat engine (chat/api.mjs, docs/chat-mode.md): the conversations of the Chat as rows of the tab list, with the
// shape herdr-core gives its terminals, so the list, its cards, the worktrees and the tab events work on both without asking which is which.
//
//   HerdrClient asks `rows()` for its snapshot, `get(address)` for one, and gives `call(method, params)` what is meant for a chat
//   `changed(event)` is told of every change: the shape of an hc event, or null when the list itself changed
//
// Without an engine (it restarts) there are no rows, and the link looks for it again. With the Chat off in the Studio (`shown`) it does not look.
import http from 'node:http';
import path from 'node:path';
import { ApiError } from './http-utils.mjs';

export const CHAT_ID_RE = /^c\d+$/;
const RETRY_MS = 1000;
const RETRY_MAX_MS = 5000;
const BEAT_LOST_MS = 40000; // the engine says something at least every 15 s
const CALL_MS = 60000;      // a message may have to start the agent first
// the engine's word for a chat -> the state a terminal reports (OSC 7501)
const STATES = new Map([['needs', 'blocked'], ['login', 'blocked'], ['working', 'working'], ['error', 'error']]);

// What the engine refuses, as a route answers it: `more` holds the rest of its answer (the tab that has the conversation open).
export class ChatRefusal extends ApiError {
  constructor(status, { error, message, ...more }) {
    super(status, error || 'chat', message || error || `the chat engine answered ${status}`);
    this.more = more;
  }
}

const askWords = (ask) => (ask.kind === 'question' ? ask.questions[0]?.text : ask.title) || '';

const off = () => new ChatRefusal(409, { error: 'chat_off', message: 'the Chat is off in this box' });

export function rowOf(c) {
  const ask = c.asks[0];
  const state = STATES.get(c.status) || (c.prompt ? 'done' : 'idle');
  const msg = ask ? askWords(ask) : c.status === 'error' ? c.error : '';
  return {
    address: c.id,
    kind: 'chat',
    name: c.id,
    state: 'live',
    cwd: c.cwd,
    argv: [],
    created_ms: c.created,
    labels: { ...c.labels, 'swarmbox.agent': c.agent, ...(c.title ? { 'swarmbox.title': c.title } : {}) },
    foreground: { name: c.agent, cwd: c.cwd },
    reported: true,
    status: {
      state, app: c.agent, ...(msg ? { msg: String(msg).slice(0, 200) } : {}),
      ...(ask ? { kind: ask.kind === 'question' ? 'question' : 'permission' } : c.status === 'login' ? { kind: 'auth' } : {}),
      ...(c.tasks && state !== 'working' ? { background: c.tasks } : {}),
    },
    status_ms: c.since || c.last_ms || c.created,
    chat: { status: c.status, activity: c.activity },
  };
}

export class ChatLink {
  constructor({ env = process.env, socketPath = path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'chat', 'engine.sock'), retryMs = RETRY_MS, shown = () => true } = {}) {
    this.shown = shown;
    this.socketPath = socketPath;
    this.retryMs = retryMs;
    this.wait = retryMs;
    this.chats = new Map();
    this.byId = new Map(); // the rows, kept until a chat changes: a snapshot is built many times between two changes
    this.changed = () => {};
    this.up = false;
    this.closed = false;
    this.timer = null;
    this.req = null;
  }

  start() { if (!this.req && !this.closed && this.shown()) this._follow(); return this; }

  /** The setting may have changed: the Chat comes or goes. */
  refresh() {
    clearTimeout(this.timer);
    if (this.shown()) this.start();
    else if (this.req) this.req.destroy(new Error('the Chat was turned off'));
  }

  close() {
    this.closed = true;
    clearTimeout(this.timer);
    if (this.req) this.req.destroy();
  }

  _follow() {
    const req = http.get({ socketPath: this.socketPath, path: '/v1/stream' });
    this.req = req;
    let over = false;
    const lost = () => {
      if (over) return;
      over = true;
      req.destroy();
      this.req = null;
      if (this.up) { this.up = false; this.chats.clear(); this.byId.clear(); this.changed(null); }
      if (this.closed || !this.shown()) return;
      this.timer = setTimeout(() => this._follow(), this.wait);
      if (this.timer.unref) this.timer.unref();
      this.wait = Math.min(this.wait * 1.5, RETRY_MAX_MS);
    };
    req.setTimeout(BEAT_LOST_MS, lost);
    req.on('error', lost);
    req.on('response', (res) => {
      let rest = '';
      res.setEncoding('utf8');
      res.on('data', (chunk) => {
        const lines = (rest + chunk).split('\n');
        rest = lines.pop();
        for (const line of lines) if (line) this._take(JSON.parse(line));
      });
      res.on('error', lost);
      res.on('close', lost);
    });
  }

  _put(c) {
    const before = this.byId.get(c.id);
    const old = this.chats.get(c.id);
    this.chats.set(c.id, c);
    if (c.place === 'terminal') { this.byId.delete(c.id); return { before, row: null }; }
    const row = rowOf(c);
    this.byId.set(c.id, row);
    // an answer being written changes a summary many times a second, and nothing the list shows
    const same = before && JSON.stringify([before, old.prompt]) === JSON.stringify([row, c.prompt]);
    return { before, row, same };
  }

  _take(o) {
    if (o.op === 'chats') {
      this.up = true;
      this.wait = this.retryMs;
      this.chats.clear();
      this.byId.clear();
      for (const c of o.chats) this._put(c);
      this.changed(null);
    } else if (o.op === 'gone') {
      this.chats.delete(o.id);
      this.byId.delete(o.id);
      this.changed(null);
    } else if (o.op === 'chat') {
      const { before, row, same } = this._put(o.chat);
      if (same || (!before && !row)) return;
      if (!before || !row) this.changed(null);
      if (!row) return;
      const [was, now] = [before && before.status.state, row.status.state];
      const say = (type) => this.changed({ type, terminal: row.address, data: { status: row.status } });
      if (was === now) say('chat');
      // a turn that ends right after an answer is not always seen working in between: its end is said as such
      else if (was === 'blocked' && now !== 'working') say('turn');
      // a chat made with its first message is seen working at once: the bus hears that it started
      else if (was || now === 'working') say('status');
    }
  }

  rows() { return [...this.byId.values()]; }
  get(address) { return this.byId.get(address); }
  /** The summary of a chat, one that is open in a terminal too. */
  chat(id) { return this.chats.get(id); }

  /** The last answers of the quiet chats, as last-reply.mjs gives a terminal's. */
  replies() {
    const quiet = this.rows().filter((r) => r.status.state === 'done').map((r) => this.chats.get(r.address)).filter((c) => c.last);
    return Object.fromEntries(quiet.map((c) => [c.id, { text: c.last, at: c.last_ms }]));
  }

  /** The newest message of each chat, as prompt-store.mjs gives a terminal's; its `id` is its place in the conversation. */
  prompts() {
    return Object.fromEntries(this.rows().map((r) => this.chats.get(r.address)).filter((c) => c.prompt).map((c) => [c.id, { src: 'terminal', ...c.prompt }]));
  }

  /** The messages the person sent to a chat, oldest first. */
  async promptList(id) { return (await this.request('GET', `chats/${id}/prompts`)).prompts; }

  async request(method, where, body) {
    if (!this.shown()) throw off();
    return new Promise((resolve, reject) => {
      const data = body === undefined ? null : JSON.stringify(body);
      const req = http.request({
        socketPath: this.socketPath, method, path: `/v1/${where}`, timeout: CALL_MS,
        headers: data === null ? {} : { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(data) },
      }, (res) => {
        const parts = [];
        res.on('data', (c) => parts.push(c));
        res.on('error', reject);
        res.on('end', () => {
          let o = {};
          try { o = JSON.parse(Buffer.concat(parts).toString('utf8')); } catch (_) {}
          if (res.statusCode >= 300) reject(new ChatRefusal(res.statusCode, o)); else resolve(o);
        });
      });
      req.on('timeout', () => req.destroy(new Error('no answer in time')));
      req.on('error', (err) => reject(new ChatRefusal(503, { error: 'chat_off', message: `the chat engine does not answer: ${err.message}` })));
      req.end(data === null ? undefined : data);
    });
  }

  post(id, what, body = {}) { return this.request('POST', `chats/${id}/${what}`, body); }

  /** Answer the oldest open request with the option of a role (allow, deny). */
  async answer(id, role) {
    const ask = this.chats.get(id)?.asks[0];
    const option = ask && ask.kind !== 'question' && ask.options.find((o) => o.role === role);
    if (!option) throw new ChatRefusal(409, { error: 'no_answer_keys', message: 'answer it in the chat' });
    return this.post(id, 'answer', { ask: ask.id, option: option.id });
  }

  // What the Studio asks of a terminal, for a chat.
  async call(method, { terminal, labels, text }) {
    switch (method) {
      case 'terminal.label': return this.post(terminal, 'labels', { labels });
      case 'terminal.kill': return this.post(terminal, 'close');
      case 'terminal.interrupt': return this.post(terminal, 'stop');
      case 'terminal.send': return this.post(terminal, 'prompt', { text });
      case 'terminal.get': return this.get(terminal);
      case 'terminal.keep': case 'terminal.rm': return {};
      default: throw new ChatRefusal(409, { error: 'not_a_terminal', message: `${terminal} is a chat, not a terminal` });
    }
  }
}

// A Studio with no way to the engine (a test's, or a client of its own): no chats, and every question about them has an answer.
const NONE = { up: false, socketPath: '', rows: () => [], get: () => undefined, chat: () => undefined, prompts: () => ({}), replies: () => ({}), refresh() {}, close() {}, request: async () => { throw off(); } };
/** The chats beside the terminals of a client (hc-client.mjs setChats). */
export const chatsOf = (hc) => hc.chats || NONE;
