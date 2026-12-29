// The streams of the terminals, over one `hc connect`: JSON-RPC in frames (channel u32, kind u8, length u32, all little endian; then the bytes), each stream
// on a channel of its own with credit. What the terminals are (their names, their agents) comes from swarmbox-tabs; here are only their bytes and their
// size, which herdr-core tells in order with what this side asks.
//
// It is connected while somebody looks at a terminal, and for a while after.
import { spawn } from 'node:child_process';

const DATA = 0;
const CREDIT = 1;
const CLOSE = 2;
const RESIZE = 3;
const FOCUS = 4;
const NONE = Buffer.alloc(0);
const LINE_MAX = 1 << 20;   // before the frames begin hc speaks lines: a longer one is not hc's
const HELLO_MS = 10000;
const REST_MS = 60000;

export const cols = (n) => Math.max(20, Math.min(400, Number(n) || 100));
export const rows = (n) => Math.max(6, Math.min(200, Number(n) || 30));

export class Wire {
  constructor({ env = process.env, bin = env.SWARMBOX_TEST_HC_BIN || 'hc', helloMs = HELLO_MS, restMs = REST_MS, log = () => {} } = {}) {
    Object.assign(this, { env, bin, helloMs, restMs, log, link: null, sized: () => {}, gone: () => {} });
  }

  /** The size of a terminal as herdr-core has it, or null. */
  sizeOf(tab) { return (this.link && this.link.sizes.get(tab)) || null; }

  /** The link, once it is ready. One that is lost ends its streams, and the next who asks begins another. */
  connect() {
    if (this.link) return this.link.ready;
    const p = spawn(this.bin, ['connect'], { stdio: ['pipe', 'pipe', 'pipe'], env: this.env });
    const link = { p, framed: false, next: 1, asked: new Map(), streams: new Map(), sizes: new Map(), chunks: [], length: 0, over: false };
    this.link = link;
    link.ready = new Promise((ok, no) => { Object.assign(link, { ok, no }); });
    link.ready.catch(() => {});
    const lost = (why) => this.lost(link, why);
    link.timer = setTimeout(() => lost(`herdr-core did not answer in ${this.helloMs} ms`), this.helloMs);
    p.on('error', (err) => lost(err.message));
    p.on('exit', (code, signal) => lost(`hc connect ended (${signal || code})`));
    p.stdin.on('error', (err) => lost(err.message));
    p.stderr.on('data', (d) => { const s = String(d).trim(); if (s) this.log(`hc: ${s}`); });
    p.stdout.on('data', (d) => { if (!link.over) this.read(link, d); });
    this.ask(link, 'hello', { framed: true, generation: 1 })
      .then(() => { link.framed = true; return this.ask(link, 'events.subscribe', {}); })
      .then((said) => {
        for (const t of said.terminals || []) this.size(link, t.address, t);
        if (said.channel > 0) link.streams.set(said.channel, { onData: (b) => { for (const line of b.toString('utf8').split('\n')) if (line.trim()) this.told(link, line); }, onClose: () => lost('herdr-core stopped telling its events') });
        clearTimeout(link.timer);
        link.ok(link);
        this.rest();
      })
      .catch((err) => lost(err.message));
    return link.ready;
  }

  lost(link, why) {
    if (link.over) return;
    link.over = true;
    clearTimeout(link.timer);
    if (this.link === link) this.link = null;
    try { link.p.kill(); } catch (_) {}
    const err = Object.assign(new Error(why), { away: true });
    for (const a of link.asked.values()) a.no(err);
    link.no(err);
    if (!this.stopped && why) this.log(`the link to herdr-core is lost: ${why}`);
    for (const s of link.streams.values()) s.onClose({ lost: true });
  }

  /** Nobody looks any more: the link goes after a while. */
  rest() {
    clearTimeout(this.resting);
    this.resting = setTimeout(() => { if (this.link && this.link.streams.size < 2) this.lost(this.link, ''); }, this.restMs);
    this.resting.unref();
  }

  // ---- what comes

  read(link, d) {
    link.chunks.push(d);
    link.length += d.length;
    const whole = () => { if (link.chunks.length > 1) link.chunks = [Buffer.concat(link.chunks, link.length)]; return link.chunks[0]; };
    const used = (n) => { const [head] = link.chunks; if (head.length === n) link.chunks.shift(); else link.chunks[0] = head.subarray(n); link.length -= n; };
    if (!link.framed) {
      let at;
      while (!link.framed && link.length && (at = whole().indexOf(10)) >= 0) {
        const line = link.chunks[0].subarray(0, at).toString('utf8');
        used(at + 1);
        if (this.told(link, line)) link.framed = true; // the answer to hello: the frames begin right after it
      }
      if (!link.framed) { if (link.length > LINE_MAX) this.lost(link, 'it does not speak as hc does'); return; }
    }
    while (link.length >= 9) {
      if (link.chunks[0].length < 9) whole();
      const n = 9 + link.chunks[0].readUInt32LE(5);
      if (link.length < n) return;
      if (link.chunks[0].length < n) whole();
      const [head] = link.chunks;
      const [channel, kind, data] = [head.readUInt32LE(0), head[4], head.subarray(9, n)];
      used(n);
      if (channel === 0 && kind === DATA) this.told(link, data.toString('utf8'));
      const s = link.streams.get(channel);
      if (!s) continue;
      if (kind === DATA) {
        s.onData(data);
        if (s.paused) s.owed += data.length; else this.credit(link, channel, data.length);
      } else if (kind === CLOSE) {
        link.streams.delete(channel);
        s.onClose({ lost: false });
      }
    }
  }

  /** True for the answer to a question. */
  told(link, line) {
    let m = null;
    try { m = JSON.parse(line); } catch (_) {}
    if (!m || typeof m !== 'object') return false;
    const a = link.asked.get(m.id);
    if (a) {
      link.asked.delete(m.id);
      if (m.error) a.no(Object.assign(new Error(m.error.message || 'refused'), { kind: (m.error.data || {}).kind })); else a.ok(m.result);
      return !m.error;
    }
    const e = m.method === 'event' ? m.params : null;
    if (!e || !e.terminal && e.type !== 'missed') return false;
    if (e.type === 'size' || e.type === 'created' || e.type === 'restarted') this.size(link, e.terminal, e.data || {}, true);
    else if (e.type === 'removed') { link.sizes.delete(e.terminal); this.gone(e.terminal); } else if (e.type === 'missed') this.ask(link, 'terminal.list', { all: false }).then((o) => { for (const t of o.terminals || []) this.size(link, t.address, t, true); }, () => {});
    return false;
  }

  size(link, tab, t, tell = false) {
    if (!(t.cols > 0 && t.rows > 0)) return;
    link.sizes.set(tab, { cols: cols(t.cols), rows: rows(t.rows) });
    if (tell) this.sized(tab, link.sizes.get(tab));
  }

  // ---- what goes

  frame(link, channel, kind, data = NONE) {
    if (link.over || !link.p.stdin.writable) return;
    const head = Buffer.allocUnsafe(9);
    head.writeUInt32LE(channel, 0);
    head[4] = kind;
    head.writeUInt32LE(data.length, 5);
    link.p.stdin.write(data.length ? Buffer.concat([head, data]) : head);
  }

  credit(link, channel, n) { if (n) { const b = Buffer.allocUnsafe(4); b.writeUInt32LE(n); this.frame(link, channel, CREDIT, b); } }

  ask(link, method, params) {
    return new Promise((ok, no) => {
      const id = link.next;
      link.next += 1;
      link.asked.set(id, { ok, no });
      const text = JSON.stringify({ jsonrpc: '2.0', id, method, params });
      if (link.framed) this.frame(link, 0, DATA, Buffer.from(text)); else link.p.stdin.write(`${text}\n`);
    });
  }

  /** A stream of a terminal: its history and screen, then what it writes. `onClose({ lost })`: it ended, or the link did. */
  async attach(tab, size, history, { onData, onClose }) {
    const link = await this.connect();
    const stream = { onData, onClose, paused: false, owed: 0 };
    let channel = 0;
    await new Promise((ok, no) => {
      this.ask(link, 'terminal.attach', { terminal: tab, cols: cols(size.cols), rows: rows(size.rows), history }).catch(no);
      const id = link.next - 1;
      const asked = link.asked.get(id);
      // at once, before the next frame is read: it is already of this stream
      link.asked.set(id, { ok: (o) => { channel = o.channel; link.streams.set(channel, stream); asked.ok(o); ok(); }, no: asked.no });
    });
    const there = () => link.streams.get(channel) === stream;
    return {
      write: (b) => this.frame(link, channel, DATA, b),
      resize: (c, r) => { const b = Buffer.alloc(4); b.writeUInt16LE(cols(c), 0); b.writeUInt16LE(rows(r), 2); this.frame(link, channel, RESIZE, b); },
      focus: (on) => this.frame(link, channel, FOCUS, Buffer.from([on ? 1 : 0])),
      /** While it is paused herdr-core gets no credit for what was read, so it stops when its window is full. */
      pause: () => { stream.paused = true; },
      resume: () => { stream.paused = false; const n = stream.owed; stream.owed = 0; if (there()) this.credit(link, channel, n); },
      close: () => { if (there()) { link.streams.delete(channel); this.frame(link, channel, CLOSE); } this.rest(); },
    };
  }

  stop() {
    this.stopped = true;
    clearTimeout(this.resting);
    if (this.link) this.lost(this.link, 'the core stops');
  }
}
