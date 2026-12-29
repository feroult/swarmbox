// One client on the WebSocket of an API: what it listens to, each with its own place. Nothing is kept for it: it is given what comes after its
// place when its socket has room, so one that is slow costs a number and holds nobody.
import { Refusal, badRequest, refusalOf, unsupported } from './refusal.mjs';

const ROOM = 1 << 20;     // bytes a client may be behind before it waits
const TOGETHER_MS = 15;   // the pieces of an answer that come this close go in one message
const PING_MS = 20000;
const LOST_MS = 60000;    // no word, not even a pong

export function listen(ws, { journal, channels, check, here = () => {}, togetherMs = TOGETHER_MS, room = ROOM, pingMs = PING_MS, lostMs = LOST_MS }) {
  const on = new Map(); // id -> { give, stop }
  const say = (o) => ws.send(JSON.stringify(o));
  const free = () => ws.open && ws.behind < room;
  const refused = (id, err) => { const r = refusalOf(err); say({ op: 'refused', id, error: { code: r.code, message: r.message, retryable: r.retryable, request_id: null } }); };
  const drop = (id) => { const l = on.get(id); if (l) { on.delete(id); l.stop(); } };

  function add(id, give, watch) {
    let timer = null;
    let off = () => {};
    const l = {
      give: () => { while (on.get(id) === l && free() && give(l)); },
      stop: () => { clearTimeout(timer); off(); },
    };
    on.set(id, l);
    off = watch(() => { timer ??= setTimeout(() => { timer = null; l.give(); }, togetherMs); });
    l.give();
  }

  function events({ id, after, types }) {
    let n = journal.head;
    if (after !== null) {
      const p = journal.place(after);
      if (p.reset) { say({ op: 'reset', id, reason: p.reset }); return; }
      n = p.n;
    }
    const wanted = types && new Set(types);
    say({ op: 'listening', id, cursor: journal.cursor(n) });
    add(id, () => {
      if (n >= journal.head) return false;
      if (n < journal.oldest) { drop(id); say({ op: 'reset', id, reason: 'too_slow' }); return false; }
      const some = journal.after(n, 200);
      n = some.at(-1).n;
      const mine = some.map((e) => e.event).filter((e) => !wanted || wanted.has(e.type));
      if (mine.length) say({ op: 'events', id, events: mine, cursor: journal.cursor(n) });
      return true;
    }, (f) => { journal.watchers.add(f); return () => journal.watchers.delete(f); });
  }

  /** `open(message)` gives what is followed: `numberOf(cursor)`, `since(n)`, `read(f)` -> how to stop, `ended`, `why`. `tell` words what is new, or null. */
  async function follow({ open, tell }, m) {
    const { id, after = null } = m;
    const mine = { give: () => {}, stop: () => {} };
    on.set(id, mine);
    let t;
    try { t = await open(m); } catch (err) { if (on.get(id) === mine) { on.delete(id); refused(id, err); } return; }
    if (on.get(id) !== mine || !ws.open) return; // it changed its mind
    let n = after === null ? null : t.numberOf(after);
    if (n !== null && t.since(n).changes) say({ op: 'listening', id, cursor: `${t.id}:${n}` });
    add(id, () => {
      if (t.ended) { drop(id); refused(id, t.why || new Refusal('unavailable', 'it is no longer followed', 503, true)); return false; }
      const s = t.since(n);
      n = s.n;
      const words = tell(s);
      if (words) say({ ...words, id });
      return Boolean(words);
    }, (f) => t.read(f));
  }

  ws.on('message', (raw) => {
    let m = null;
    try { m = JSON.parse(raw); } catch (_) {}
    const id = m && typeof m.id === 'string' && /^[A-Za-z0-9_-]{1,64}$/.test(m.id) ? m.id : null;
    if (!id) { ws.close(1008, 'every message names itself (id)'); return; }
    const wrong = check('listen', m);
    if (wrong) { refused(id, badRequest(wrong)); return; }
    if (m.op === 'here') { here(ws, m); return; }
    drop(id);
    if (m.op === 'unlisten') say({ op: 'unlistened', id });
    else if (on.size >= 100) refused(id, unsupported('100 things at once are the most'));
    else if (m.channel === 'events') events(m);
    else follow(channels[m.channel], m);
  });
  ws.on('drain', () => { for (const l of [...on.values()]) l.give(); });
  const beat = setInterval(() => { if (Date.now() - ws.heard > lostMs) ws.socket.destroy(); else ws.ping(); }, pingMs);
  ws.on('close', () => { clearInterval(beat); here(ws, null); for (const id of [...on.keys()]) drop(id); });
}
