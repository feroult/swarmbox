// What happens in the box, as its core tells it (contracts/box-v1, "Events"), for the Studio's own server and the cockpit: `told(event)` for each one from
// now on, `lost()` when some were missed (the core was away, or it began to count again). What is true is asked of the core (blocks.mjs).
import { socketOf } from './blocks.mjs';

const RETRY_MS = 250;
const RETRY_MAX_MS = 5000;
const LOST_MS = 45000; // the core pings every 20 s

export class CoreLink {
  constructor({ types = null, told = () => {}, lost = () => {}, opened = () => {}, socketPath = socketOf('box'), retryMs = RETRY_MS } = {}) {
    Object.assign(this, { types, told, lost, opened, socketPath, retryMs, wait: retryMs, cursor: null, ws: null, timer: null, closed: false });
  }

  async start() {
    const { WebSocket } = await import('ws');
    if (this.closed) return;
    const ws = new WebSocket(`ws+unix://${this.socketPath}:/v1/listen`, { perMessageDeflate: false });
    this.ws = ws;
    let beat = null;
    const alive = () => { clearTimeout(beat); beat = setTimeout(() => ws.terminate(), LOST_MS); if (beat.unref) beat.unref(); };
    ws.on('open', () => {
      this.wait = this.retryMs;
      alive();
      ws.send(JSON.stringify({ op: 'listen', id: 'events', channel: 'events', after: this.cursor, ...(this.types ? { types: this.types } : {}) }));
      this.opened();
      if (!this.cursor) this.lost();
    });
    ws.on('ping', alive);
    ws.on('message', (raw) => {
      alive();
      const m = JSON.parse(raw);
      if (m.cursor) this.cursor = m.cursor;
      if (m.op === 'reset') this.lost();
      if (m.op === 'events') for (const e of m.events) this.told(e);
    });
    ws.on('error', () => {});
    ws.on('close', () => {
      clearTimeout(beat);
      this.ws = null;
      if (this.closed) return;
      this.timer = setTimeout(() => this.start(), this.wait);
      if (this.timer.unref) this.timer.unref();
      this.wait = Math.min(this.wait * 1.5, RETRY_MAX_MS);
    });
  }

  /** Who is here (presence.mjs), on this socket; false while there is none. */
  here(m) {
    if (!this.ws || this.ws.readyState !== 1) return false;
    this.ws.send(JSON.stringify({ op: 'here', id: m.what, ...m }));
    return true;
  }

  close() { this.closed = true; clearTimeout(this.timer); if (this.ws) this.ws.terminate(); }
}
