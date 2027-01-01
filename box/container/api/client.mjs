// A client of a block's API, for the blocks that use another one: it asks, once whatever falls meanwhile, and it listens for as long as it lives.
import http from 'node:http';
import { newId } from './ids.mjs';
import { Refusal, unavailable } from './refusal.mjs';
import { connect } from './ws.mjs';

const RETRY_MS = 250;
const RETRY_MAX_MS = 5000;
const LOST_MS = 45000;     // the block pings every 20 s
const CALL_MS = 60000;
const PATIENCE_MS = 20000; // how long a request waits for a block that is starting again

export class Client {
  /** `name`: who asks, as the author of its requests. */
  constructor({ socketPath, name, retryMs = RETRY_MS, patienceMs = PATIENCE_MS }) {
    Object.assign(this, { socketPath, name, retryMs, patienceMs, wait: retryMs, ws: null, closed: false });
  }

  /** The body of the answer; a refusal is thrown as one. `raw`: the bytes. `ms`: how long it may take. */
  call(method, where, body, { raw = false, ms = CALL_MS } = {}) {
    return new Promise((resolve, reject) => {
      const data = body === undefined ? null : JSON.stringify(body);
      const headers = data === null ? {} : { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(data) };
      const req = http.request({ socketPath: this.socketPath, method, path: where, timeout: ms, headers }, (res) => {
        const parts = [];
        res.on('data', (c) => parts.push(c));
        res.on('error', (err) => reject(unavailable(err.message)));
        res.on('end', () => {
          const all = Buffer.concat(parts);
          if (raw && res.statusCode === 200) { resolve(all); return; }
          let o;
          try { o = JSON.parse(all.toString('utf8')); } catch (_) { reject(unavailable('the answer is not JSON')); return; }
          if (res.statusCode < 300) resolve(o); else reject(new Refusal(o.error.code, o.error.message, res.statusCode, o.error.retryable));
        });
      });
      req.on('timeout', () => req.destroy(new Error('no answer in time')));
      req.on('error', (err) => reject(unavailable(err.message)));
      req.end(data === null ? undefined : data);
    });
  }

  get(where, options) { return this.call('GET', where, undefined, options); }

  /** Something that changes the box. It keeps its name while it is asked again, so it is done once. */
  async ask(where, body, { method = 'POST', id = newId('req'), ms } = {}) {
    const all = { request: { id, author: { client: this.name, device: null, actor: null } }, ...body };
    for (const end = Date.now() + this.patienceMs; ;) {
      try { return await this.call(method, where, all, { ms }); } catch (err) {
        if (err.code !== 'unavailable' || this.closed || Date.now() > end) throw err;
        await new Promise((r) => { setTimeout(r, this.retryMs); });
      }
    }
  }

  /** `up()` each time it is connected, to say what it follows; `told(message)`; `down()` each time it is lost. */
  async listen(on) {
    let ws;
    try { ws = await connect(this.socketPath, '/v1/listen'); } catch (_) { this.again(on); return; }
    if (this.closed) { ws.close(); return; }
    this.ws = ws;
    this.wait = this.retryMs;
    const look = setInterval(() => { if (Date.now() - ws.heard > LOST_MS) ws.socket.destroy(); }, LOST_MS / 3);
    look.unref();
    ws.on('message', (text) => on.told(JSON.parse(text)));
    ws.on('close', () => {
      clearInterval(look);
      this.ws = null;
      if (on.down) on.down();
      this.again(on);
    });
    on.up();
  }

  again(on) {
    if (this.closed) return;
    this.timer = setTimeout(() => this.listen(on), this.wait);
    this.wait = Math.min(this.wait * 1.5, RETRY_MAX_MS);
  }

  say(o) { if (this.ws) this.ws.send(JSON.stringify(o)); }

  close() {
    this.closed = true;
    clearTimeout(this.timer);
    if (this.ws) this.ws.close();
  }
}
