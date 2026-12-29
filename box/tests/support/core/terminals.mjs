// The streams of herdr-core in memory, with its rule for the size of a terminal as measured with hc 0.1.21: an attach, a change of size, coming in front and
// anything written on a stream that is in front give the terminal the size of that stream; one that closes gives it the size of another that stays.
import { EventEmitter } from 'node:events';

export function fakeWire(sizes = { t1: [100, 30] }) {
  const terminals = new Map(Object.entries(sizes).map(([tab, [cols, rows]]) => [tab, { cols, rows, changes: [], streams: [] }]));
  const apply = (t, s) => {
    if (s.cols === t.cols && s.rows === t.rows) return;
    Object.assign(t, { cols: s.cols, rows: s.rows });
    t.changes.push(`${s.cols}x${s.rows}`);
  };
  const wire = {
    terminals, attached: [], waits: false, down: false,
    async connect() { if (wire.down) throw Object.assign(new Error('down'), { away: true }); },
    sizeOf: (tab) => { const t = terminals.get(tab); return t ? { cols: t.cols, rows: t.rows } : null; },
    attach(tab, size, history, { onData, onClose }) {
      const s = {
        tab, ...size, history, front: true, onData, onClose, wrote: [], held: 0, freed: 0, closed: false,
        write(b) { s.wrote.push(b.toString()); if (s.front) apply(terminals.get(tab), s); },
        resize(cols, rows) { Object.assign(s, { cols, rows }); apply(terminals.get(tab), s); },
        focus(on) { s.front = on; if (on) apply(terminals.get(tab), s); },
        close() { s.closed = true; const t = terminals.get(tab); if (!t) return; t.streams = t.streams.filter((x) => x !== s); if (t.streams.length) apply(t, t.streams.at(-1)); },
        pause() { s.held += 1; }, resume() { s.freed += 1; },
      };
      wire.attached.push(s);
      return new Promise((ok, no) => {
        s.lands = () => {
          const t = terminals.get(tab);
          if (!t) { no(Object.assign(new Error('no such terminal'), { kind: 'not_found' })); return; }
          t.streams.push(s);
          apply(t, s);
          ok(s);
        };
        if (!wire.waits) s.lands();
      });
    },
    stop() {},
  };
  return wire;
}

/** The socket of a client. */
export class FakeSocket extends EventEmitter {
  constructor() { super(); Object.assign(this, { open: true, behind: 0, sent: [], heard: Date.now(), code: null, socket: { destroy: () => this.gone() } }); }
  send(what) { this.sent.push(what); }
  ping() {}
  close(code = 1000) { this.code = code; this.gone(); }
  gone() { if (!this.open) return; this.open = false; this.emit('close'); }
  say(o) { this.emit('message', JSON.stringify(o)); }
  type(text) { this.emit('message', Buffer.from(text)); }
  get told() { return this.sent.filter((x) => typeof x === 'string').map((x) => JSON.parse(x)); }
  get drawn() { return Buffer.concat(this.sent.filter((x) => typeof x !== 'string')).toString(); }
}
