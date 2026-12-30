// The bot the panel shows (contracts/bots-v1, box/docs/bots.md): the main one of the box, followed on the WebSocket of the bots service, and what a person asks
// of it here. It never asks which bot that is.
//
//   panel(rows)            the bot as the panel draws it (bot-view.js), also while the service does not answer
//   ask(method, where, o)  a request about that bot; it is over when this page shows what it did
//   changed(), live(o)     told of every change of the view, and of the turns being written while the page is before a person (watch)
import { panelOf, piecesOf, summariesOf } from './bot-view.js';

const RETRY_MS = 500;
const RETRY_MAX_MS = 15000;
const SHOWN_MS = 5000;     // how long an answer waits for the view to show what it did

/** `call(method, url, body)`: box-api.js's `api`; `socket()`: a new WebSocket on /bots/v1/listen. */
export function createBotLink({ call, socket, retryMs = RETRY_MS }) {
  let ws = null;
  let timer = null;
  let wait = retryMs;
  let closed = true;
  let watched = false;
  let view = null;
  let id = null;
  let bots = [];
  const written = new Map();  // turn -> the pieces of one being written
  const waiting = new Set();

  const say = (o) => { if (ws && ws.readyState === 1) ws.send(JSON.stringify(o)); };
  const show = () => { for (const f of [...waiting]) f(); link.changed(); };
  const listen = () => { if (id) say(watched ? { op: 'listen', id: 'live', channel: 'live', bot_id: id } : { op: 'unlisten', id: 'live' }); };

  function connect() {
    clearTimeout(timer);
    if (closed || ws) return;
    const s = socket();
    ws = s;
    s.onopen = () => { wait = retryMs; say({ op: 'listen', id: 'cards', channel: 'events', after: null, types: ['bot.changed'] }); choose(); };
    s.onmessage = (e) => { if (ws === s) take(JSON.parse(e.data)); };
    s.onclose = () => { if (ws === s) lost(); };
  }

  function lost() {
    ws = null;
    id = null;
    written.clear();
    if (view) { view = away(view); show(); }
    if (closed) return;
    timer = setTimeout(connect, wait);
    wait = Math.min(wait * 1.7, RETRY_MAX_MS);
  }

  /** The bot the panel shows: the main one, or the first that talks. */
  async function choose() {
    const mine = ws;
    let hello;
    try { hello = await call('GET', '/bots/v1', undefined, { background: true }); } catch (_) { return; }
    if (ws !== mine) return;
    bots = hello.bots;
    const next = hello.main_bot || (bots.find((b) => b.blocks.includes('conversation')) || {}).id || null;
    if (next === id) return;
    id = next;
    written.clear();
    if (id) {
      say({ op: 'listen', id: 'bot', channel: 'bot', bot_id: id, after: null });
      listen();
      return;
    }
    view = null;
    for (const x of ['bot', 'live']) say({ op: 'unlisten', id: x });
    show();
  }

  function take(m) {
    if (m.id === 'cards') { if (m.op === 'events' || m.op === 'reset') choose(); if (m.op === 'reset') say({ op: 'listen', id: 'cards', channel: 'events', after: null, types: ['bot.changed'] }); return; }
    if (m.op === 'view') { view = m.view; show(); return; }
    if (m.op === 'changes' && view) { for (const c of m.changes) change(c); show(); return; }
    if (m.op !== 'live') return;
    const pieces = piecesOf(m.events);
    written.set(m.turn_id, joined([...(m.whole ? [] : written.get(m.turn_id) || []), ...pieces]));
    link.live({ gid: m.turn_id, events: pieces, ...(m.whole ? { replay: true } : {}) });
  }

  function change({ cursor, part, id: which, value }) {
    view.cursor = cursor;
    if (part === 'bot') { view.bot = value; return; }
    if (which === 'all') { view.blocks = { ...view.blocks, [part]: value }; return; }
    const list = view[`${part}s`];
    const at = list.findIndex((x) => x.id === which);
    if (value === null) { if (at >= 0) list.splice(at, 1); } else if (at < 0) list.push(value); else list[at] = value;
    if (part === 'turn' && (!value || value.ended_at)) written.delete(which); // one that is over is told whole by the view
  }

  function shown(cursor) {
    const there = () => {
      if (!view || !cursor) return true;
      const [a, n] = view.cursor.split(':');
      const [b, m] = cursor.split(':');
      return a !== b || Number(n) >= Number(m);
    };
    if (there()) return null;
    return new Promise((ok) => {
      const over = () => { clearTimeout(limit); waiting.delete(look); ok(); };
      const look = () => { if (there()) over(); };
      const limit = setTimeout(over, SHOWN_MS);
      waiting.add(look);
    });
  }

  const link = {
    changed: () => {}, live: () => {},
    start() { closed = false; connect(); },
    /** Now, and not when its turn comes. */
    retry() { wait = retryMs; if (!ws) connect(); },
    close() { closed = true; clearTimeout(timer); const s = ws; ws = null; if (s) { s.onclose = null; s.close(); } },
    /** Whether a person looks: only then does it take the turns as they are written, and is the bot told so. */
    watch(on) { if (on !== watched) { watched = on; if (!on) written.clear(); listen(); } },
    get up() { return Boolean(id); },
    get bots() { return bots; },
    get id() { return id; },
    /** What it says of each tab in one line, by its address. */
    summaries: () => summariesOf(view),
    panel: (rows, home) => panelOf(view, { terminals: rows, home }),
    /** The turns being written, from their beginning. */
    begun: () => [...written].filter(([, events]) => events.length).map(([gid, events]) => ({ gid, events, replay: true })),
    async ask(method, where, body, options) {
      const done = await call(method, `/bots/v1/bots/${id || 'none'}${where}`, body, { patience: id ? undefined : 0, ...options });
      await shown(done.cursor);
      return done;
    },
    /** What the bot has that the view only names. */
    read: (where, options) => call('GET', `/bots/v1/bots/${id || 'none'}${where}`, undefined, { patience: id ? undefined : 0, ...options }),
  };
  return link;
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
