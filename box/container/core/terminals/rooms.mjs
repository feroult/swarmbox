// Who looks at each terminal, and whose size it has. A terminal has one size for all: that of the client the person uses, which types, claims, or opened
// it. The others are told, and draw that size.
//
// herdr-core gives a terminal the size of whichever stream last attached, resized, came in front or wrote anything, an answer of a client's own terminal
// among it (measured with hc 0.1.21). So every stream of a terminal is kept at the size the terminal has: then none of these changes anything, and the size
// changes only where it is decided here.
import { Modes, WHOLE, typed } from './output.mjs';
import { Picture } from './picture.mjs';
import { cols, rows } from './wire.mjs';

const BEHIND = 2 << 20;       // bytes a client has not taken: its stream waits, and no other
const EARLY = 64 << 10;       // bytes typed before the stream is there
const HAND_OFF_MS = 2500;     // the client that had the size may only have lost its network
const HISTORY = { usual: 3000, most: 10000 };
const SAYS = { keys: 'keys', resize: 'resize', focus: 'focus', asked: 'message' };
const PING_MS = 20000;
const LOST_MS = 60000;

export const historyOf = (v) => { const n = Math.floor(Number(v)); return v === null || v === '' || !Number.isFinite(n) ? HISTORY.usual : Math.max(0, Math.min(HISTORY.most, n)); };
const same = (a, b) => Boolean(a && b) && a.cols === b.cols && a.rows === b.rows;
const word = (s) => (s ? `${s.cols}x${s.rows}` : '?');

export class Rooms {
  /**
   * `wire`: wire.mjs. `about(tab)`: { app, agent }: whether its program says what it does, and the TERM_* of its agent. `front(tab, client)`: the person is
   * there. `asked(session, text)`: they typed a message. `ended(session)`: why its terminal is no more. `check`: of what a client says.
   */
  constructor({ wire, about, front, asked, ended, check, trace = () => {}, now = Date.now, handOffMs = HAND_OFF_MS, behind = BEHIND, pingMs = PING_MS, lostMs = LOST_MS }) {
    Object.assign(this, { wire, about, front, asked, ended, check, trace, now, handOffMs, behind, pingMs, lostMs, rooms: new Map(), modes: new Map(), inUse: null, seen: 0 });
    wire.sized = (tab, size) => { const room = this.rooms.get(tab); if (room) { room.size = size; this.note(room, null, 'hc'); } };
    wire.gone = (tab) => this.forget(tab);
  }

  roomOf(tab) {
    if (!this.rooms.has(tab)) this.rooms.set(tab, { tab, viewers: new Set(), owner: null, size: null });
    return this.rooms.get(tab);
  }

  modesOf(tab) { if (!this.modes.has(tab)) this.modes.set(tab, new Modes()); return this.modes.get(tab); }
  /** What was read of a terminal goes with it, once nobody looks at it. */
  forget(tab) { if (!this.rooms.has(tab) && !this.wire.sizeOf(tab)) this.modes.delete(tab); }

  /** Is this client still at some terminal? */
  isHere(client) { return [...this.rooms.values()].some((room) => [...room.viewers].some((v) => v.client === client && v.ws.open)); }

  sizeOf(room) { return (room.owner && room.owner.streamed) || room.size || this.wire.sizeOf(room.tab); }

  /** A change of size or of owner, said once. */
  note(room, viewer, reason) {
    const [size, owner] = [word(room.size), room.owner ? room.owner.name : '-'];
    if (room.size && size !== room.saidSize) { this.trace('size', { term: room.tab, from: room.saidSize || '?', to: size, by: viewer ? viewer.name : 'hc', reason, owner, clients: room.viewers.size }); room.saidSize = size; }
    if (owner !== room.saidOwner) { if (room.saidOwner) this.trace('owner', { term: room.tab, from: room.saidOwner, to: owner, reason, size }); room.saidOwner = owner; }
  }

  /** Every other stream takes the size the terminal has. */
  align(room) {
    for (const v of room.viewers) if (v.stream && !same(v.streamed, room.size)) { v.stream.resize(room.size.cols, room.size.rows); v.streamed = room.size; }
  }

  /** The program draws again for all of them. */
  mask(room, but) { for (const v of room.viewers) if (v !== but && v.stream && v.picture.mask()) v.picture.telling(); }

  /** The terminal is `viewer`'s, at the size of its window. True when that is another size. */
  claim(room, viewer, reason) {
    const was = this.sizeOf(room);
    room.owner = viewer;
    if (viewer.client) this.inUse = viewer.client;
    viewer.usedAt = this.now();
    viewer.denied = null;
    const changes = !same(was, viewer.window);
    if (changes) this.mask(room, viewer);
    if (viewer.stream && !same(viewer.streamed, viewer.window)) { viewer.stream.resize(viewer.window.cols, viewer.window.rows); viewer.streamed = viewer.window; }
    room.size = viewer.window;
    this.align(room);
    this.note(room, viewer, reason);
    return changes;
  }

  /** Its owner went and did not come back: it takes the size of the window that shows it and was used last. */
  handOff(room) {
    if (room.owner || this.rooms.get(room.tab) !== room) return;
    const [next] = [...room.viewers].filter((v) => v.stream && v.focused && v.ws.open).sort((a, b) => b.usedAt - a.usedAt);
    if (!next || same(next.window, room.size)) return;
    if (next.picture.mask()) next.picture.telling();
    this.claim(room, next, 'handoff');
    next.stream.focus(true);
  }

  /** A client opens the terminal `tab` of a session. `asks`: { cols, rows, history, client, mode, view }. */
  async open(ws, { session, tab, asks, origin = {} }) {
    this.seen += 1;
    const again = asks.mode === 'again';
    const active = !again && asks.mode !== 'background';
    const client = asks.client || null;
    const v = {
      ws, session, tab, client, name: `${client ? client.slice(0, 8) : 'anon'}#${this.seen}`, window: { cols: cols(asks.cols), rows: rows(asks.rows) },
      stream: null, streamed: null, focused: active, usedAt: active ? this.now() : 0, early: [], earlySize: 0, held: false,
    };
    const tell = (o) => { if (ws.open) ws.send(JSON.stringify(o)); };
    let room = null;
    v.picture = new Picture({
      show: (b) => { if (ws.open) { ws.send(b); this.press(v); } }, tell, now: this.now,
      size: () => ({ ...(room.size || v.streamed || v.window), owner: room.owner === v }),
      whole: () => this.modesOf(tab).whole || Boolean((this.about(tab) || {}).app), timings: () => ({ ...WHOLE, ...(this.about(tab) || {}).term }),
    });
    v.tell = tell;
    const beat = setInterval(() => { if (Date.now() - ws.heard > this.lostMs) ws.socket.destroy(); else ws.ping(); }, this.pingMs);
    ws.on('message', (data) => this.heard(room, v, data));
    ws.on('drain', () => { if (v.held && v.stream) { v.held = false; v.stream.resume(); } });
    ws.on('close', () => { clearInterval(beat); this.leave(room, v); });
    const lost = () => ws.close(1012, 'the terminals do not answer');

    try { await this.wire.connect(); } catch (_) { lost(); return; }
    if (!ws.open) return;
    room = this.roomOf(tab);
    room.viewers.add(v);
    const { owner } = room;
    const was = this.sizeOf(room);
    // one that comes back, or is not looked at, takes the size only where that disturbs nobody
    const elsewhere = this.inUse && client !== this.inUse && this.isHere(this.inUse);
    const takes = active || (again && client && client === this.inUse) || (!owner && !elsewhere) || !was;
    const size = takes ? v.window : was;
    const resizes = !same(size, was);
    if (takes) { room.owner = v; if (client) this.inUse = client; room.size = v.window; }
    if (active) this.front(tab, client);
    this.trace('attach', { term: tab, client: v.name, mode: again ? 'again' : active ? 'active' : 'background', want: word(v.window), pty: `${word(was)}->${word(size)}`, claim: takes ? 'yes' : 'no', owner: owner ? owner.name : '-', clients: room.viewers.size, view: asks.view, ...origin });
    if (resizes) this.mask(room, v);

    const modes = this.modesOf(tab);
    let over = null;
    const closed = ({ lost: gone }) => {
      over = { gone };
      if (!ws.open) return;
      v.picture.ends();
      if (gone) lost(); else { tell({ type: 'closed', reason: this.ended(session) }); ws.close(); }
    };
    let stream;
    try {
      stream = await this.wire.attach(tab, size, historyOf(asks.history), { onData: (b) => { modes.push(b); if (ws.open) v.picture.push(b); }, onClose: closed });
    } catch (err) {
      this.trace('attach-failed', { term: tab, client: v.name, error: err.message });
      if (err.away) lost(); else if (err.kind === 'not_found' || err.kind === 'finished') { tell({ type: 'closed', reason: this.ended(session) }); ws.close(); } else ws.close(1011, 'the terminal cannot be shown');
      return;
    }
    if (!ws.open || over) { stream.close(); return; }
    v.stream = stream;
    v.streamed = size;
    if (room.owner === v) this.align(room);
    else if (room.size && !same(size, room.size)) { this.mask(room, v); this.align(room); } // another one took it meanwhile, and this stream gave it back its old size
    this.note(room, v, 'attach');
    v.picture.begins({ resizes });
    const early = v.early;
    v.early = [];
    for (const m of early) this.heard(room, v, m);
  }

  /** A client that is slow: its stream gets no more credit until it took what it has. */
  press(v) {
    if (v.held || !v.stream || v.ws.behind <= this.behind) return;
    v.held = true;
    v.stream.pause();
    this.trace('backpressure', { term: v.tab, client: v.name, buffered: v.ws.behind });
  }

  heard(room, v, data) {
    const m = typeof data === 'string' ? this.read(v, data) : { type: 'keys', data };
    if (!m) return;
    if (m.type === 'ping') { v.tell({ type: 'pong' }); return; }
    if (v.stream) { this[SAYS[m.type]](room, v, m); return; }
    v.early.push(data);
    v.earlySize += data.length;
    if (v.earlySize > EARLY) v.ws.close(1013, 'the terminal is not there yet');
  }

  read(v, text) {
    let m = null;
    try { m = JSON.parse(text); } catch (_) {}
    const wrong = m ? this.check('terminal-say', m) : 'it is not JSON';
    if (wrong) { v.ws.close(1008, String(wrong).slice(0, 100)); return null; }
    return m;
  }

  // ---- what a client says

  keys(room, v, { data }) {
    if (typed(data)) {
      if (v.picture.state === 'masked') v.picture.settle(); // who types looks at it
      const other = room.owner !== v;
      this.claim(room, v, 'input');
      if (other) { this.front(v.tab, v.client); v.stream.focus(true); if (v.picture.state === 'live') v.picture.resized(); }
    }
    v.stream.write(data);
  }

  resize(room, v, m) {
    v.window = { cols: cols(m.cols), rows: rows(m.rows) };
    const seq = m.seq || 0;
    if (room.owner && room.owner !== v && !m.claim) {
      if (v.denied !== word(v.window)) { v.denied = word(v.window); this.trace('resize-denied', { term: v.tab, client: v.name, want: v.denied, pty: word(room.size), owner: room.owner.name, view: m.view }); }
      v.picture.resized(seq);
      return;
    }
    const changes = !same(this.sizeOf(room), v.window);
    if (changes) v.picture.mask({ seq });
    this.claim(room, v, m.view ? `resize view=${m.view}` : 'resize');
    if (!changes && v.picture.state === 'live') v.picture.resized(seq);
  }

  focus(room, v, m) {
    if (m.cols && m.rows) v.window = { cols: cols(m.cols), rows: rows(m.rows) };
    if (!m.focused) { v.focused = false; v.stream.focus(false); return; }
    const mine = room.owner === v;
    if (!m.claim && room.owner && !mine) return;
    const changes = !same(this.sizeOf(room), v.window);
    if (changes && v.picture.mask()) v.picture.telling();
    this.claim(room, v, m.claim ? 'focus-claim' : 'focus');
    if (!mine || !v.focused) { this.front(v.tab, v.client); v.stream.focus(true); }
    v.focused = true;
    if (!changes && v.picture.state === 'live') v.picture.resized();
  }

  message(_, v, { text }) { this.asked(v.session, text); }

  leave(room, v) {
    v.picture.stop();
    v.early = [];
    if (room) {
      room.viewers.delete(v);
      const had = room.owner === v;
      if (had) room.owner = null;
      this.trace('detach', { term: v.tab, client: v.name, clients: room.viewers.size, owner: room.owner ? room.owner.name : '-' });
      if (!room.viewers.size) { this.rooms.delete(v.tab); this.forget(v.tab); } else if (had) { clearTimeout(room.timer); room.timer = setTimeout(() => this.handOff(room), this.handOffMs); room.timer.unref(); }
    }
    if (v.stream) { v.stream.close(); v.stream = null; }
  }

  stop() {
    for (const room of this.rooms.values()) { clearTimeout(room.timer); for (const v of [...room.viewers]) v.ws.close(1012, 'the core stops'); }
    this.wire.stop();
  }
}
