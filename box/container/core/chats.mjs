// The Chat engine, as the core uses it: HTTP on its unix socket (container/chat/api.mjs). It may be away: then calls fail with
// `away`, and what it told before still stands.
import http from 'node:http';
import path from 'node:path';

const BEAT_LOST_MS = 40000; // the engine says every 15 s that it lives

export class Chats {
  constructor({ runDir, log = () => {}, backoff = [50, 200, 1000, 3000] }) {
    Object.assign(this, { socketPath: path.join(runDir, 'chat', 'engine.sock'), log, backoff, here: false, stopped: false, came() {} });
  }

  request(method, where, body, { timeout = 60000 } = {}) {
    return new Promise((resolve, reject) => {
      const data = body === undefined ? null : JSON.stringify(body);
      const away = (err) => reject(Object.assign(new Error(`the chat engine does not answer: ${err.message}`), { away: true }));
      const req = http.request({
        socketPath: this.socketPath, method, path: `/v1/${where}`, timeout,
        headers: data === null ? {} : { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(data) },
      }, (res) => {
        const parts = [];
        res.on('data', (d) => parts.push(d));
        res.on('error', away);
        res.on('end', () => {
          const raw = Buffer.concat(parts);
          const type = res.headers['content-type'] || '';
          if (res.statusCode < 300 && !type.includes('json')) { resolve({ type, raw }); return; }
          let o;
          try { o = JSON.parse(raw); } catch (err) { away(err); return; }
          if (res.statusCode < 300) resolve(o);
          else reject(Object.assign(new Error(o.message || o.error), { code: o.error, status: res.statusCode, ...(o.labels ? { labels: o.labels } : {}) }));
        });
      });
      req.on('error', away);
      req.on('timeout', () => req.destroy(new Error(`nothing in ${timeout} ms`)));
      req.end(data);
    });
  }

  get(where, o) { return this.request('GET', where, undefined, o); }
  post(where, body = {}, o) { return this.request('POST', where, body, o); }

  /** One JSON object a line, until the end: then `end(err)`, once. Returns what stops it. */
  stream(where, line, end) {
    let over = false;
    let timer = null;
    const done = (err) => { if (over) return; over = true; clearTimeout(timer); req.destroy(); end(err); };
    const alive = () => { clearTimeout(timer); timer = setTimeout(() => done(new Error('it went silent')), BEAT_LOST_MS); };
    const req = http.get({ socketPath: this.socketPath, path: `/v1/${where}` }, (res) => {
      if (res.statusCode !== 200) { res.resume(); done(Object.assign(new Error(`refused: ${res.statusCode}`), { status: res.statusCode })); return; }
      const rest = [];
      res.on('data', (d) => {
        alive();
        for (let from = 0; ;) {
          const at = d.indexOf(10, from);
          if (at < 0) { rest.push(d.subarray(from)); break; }
          const whole = Buffer.concat([...rest.splice(0), d.subarray(from, at)]).toString('utf8');
          from = at + 1;
          if (whole && !over) line(JSON.parse(whole));
        }
      });
      res.on('error', done);
      res.on('close', () => done(new Error('the engine closed')));
    });
    req.on('error', done);
    alive();
    return () => { over = true; clearTimeout(timer); req.destroy(); };
  }

  /** Every chat's summary, now and at each change, for ever. */
  follow(told) {
    let tries = 0;
    const open = () => {
      if (this.stopped) return;
      this.off = this.stream('stream?all=1', (o) => { tries = 0; const was = this.here; this.here = true; if (!was) this.came(); told(o); }, (err) => {
        if (this.here) this.log(`the chat engine is away: ${err.message}`);
        this.here = false;
        this.timer = setTimeout(open, this.backoff[Math.min(tries, this.backoff.length - 1)]);
        tries += 1;
      });
    };
    open();
  }

  stop() { this.stopped = true; clearTimeout(this.timer); if (this.off) this.off(); }
}
