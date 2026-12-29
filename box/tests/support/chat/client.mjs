// A client of the chat engine for the tests: what a window keeps, folded from the changes as the page folds them.
import http from 'node:http';

export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
export const need = (v, why) => { if (!v) throw new Error(typeof why === 'string' ? why : JSON.stringify(why).slice(0, 900)); return v; };

export function api(socketPath) {
  const call = (method, path, body) => new Promise((resolve, reject) => {
    const data = body === undefined ? undefined : JSON.stringify(body);
    const req = http.request({ socketPath, method, path, headers: data ? { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(data) } : {} }, (res) => {
      let raw = '';
      res.on('data', (d) => { raw += d; });
      res.on('end', () => {
        const o = raw ? JSON.parse(raw) : {};
        if (res.statusCode < 300) resolve(o);
        else reject(Object.assign(new Error(o.message), { code: o.error, status: res.statusCode, body: o }));
      });
    });
    req.on('error', reject);
    req.end(data);
  });
  return { socketPath, get: (p) => call('GET', p), post: (p, b = {}) => call('POST', p, b) };
}

export class Window {
  constructor(a, id) { Object.assign(this, { a, id, items: [], asks: new Map(), wants: new Map(), info: {}, n: -1, boot: '', full: 0, grew: 0, ops: [] }); }

  open() {
    return new Promise((resolve, reject) => {
      this.req = http.get({ socketPath: this.a.socketPath, path: `/v1/chats/${this.id}/stream?after=${this.n}&boot=${this.boot}` }, (res) => {
        let rest = '';
        res.setEncoding('utf8');
        res.on('data', (d) => {
          rest += d;
          for (let i = rest.indexOf('\n'); i >= 0; i = rest.indexOf('\n')) {
            const l = rest.slice(0, i);
            rest = rest.slice(i + 1);
            if (l) this.got(JSON.parse(l));
          }
          resolve(this);
        });
        res.on('error', () => {});
      });
      this.req.on('error', reject);
    });
  }

  close() { this.req.destroy(); }

  got(o) {
    this.ops.push(o);
    if (o.n) this.n = o.n;
    const it = o.id && this.items.find((i) => i.id === o.id);
    switch (o.op) {
      case 'hello': this.boot = o.boot; break;
      case 'all':
        this.full += 1;
        Object.assign(this, { items: o.items, before: o.before, asks: new Map(o.asks.map((x) => [x.id, x])), wants: new Map(o.wants.map((x) => [x.id, x])), info: o.info });
        break;
      case 'set': if (o.add) this.items.push({ id: o.id, ...o.patch }); else if (it) Object.assign(it, o.patch); break;
      case 'append': if (it) { it[o.field] = (it[o.field] || '') + o.text; this.grew += 1; } break;
      case 'info': Object.assign(this.info, o.patch); break;
      case 'ask': this.asks.set(o.ask.id, o.ask); break;
      case 'unask': this.asks.delete(o.id); break;
      case 'want': this.wants.set(o.want.id, o.want); break;
      case 'unwant': this.wants.delete(o.id); break;
      case 'wipe': this.items = []; break;
      default:
    }
  }

  async until(test, ms = 12000, what = String(test).slice(0, 100)) {
    const t = Date.now();
    while (!test(this)) {
      if (Date.now() - t > ms) throw new Error(`waited ${ms} ms for ${what}; last items: ${JSON.stringify(this.items.slice(-2)).slice(0, 300)}; info: ${JSON.stringify({ turn: this.info.turn, error: this.info.error, proc: this.info.proc })}`);
      await sleep(10);
    }
    return Date.now() - t;
  }

  call(what, body) { return this.a.post(`/v1/chats/${this.id}/${what}`, body); }

  async say(text, more = {}) {
    this.mark = this.items.length;
    const { id } = await this.call('prompt', { text, ...more });
    await this.until((c) => c.items.some((i) => i.id === id), 12000, 'its message');
    return id;
  }

  async done(ms) {
    await this.until((c) => !c.info.turn && !c.asks.size && !c.wants.size, ms, 'the end of the turn');
    return this.items.slice(this.mark);
  }

  async asked() {
    await this.until((c) => c.asks.size, 12000, 'a request');
    return [...this.asks.values()].at(-1);
  }

  answer(ask, r) { return this.call('answer', { ask: ask.id, ...r }); }
}

export const textOf = (l) => l.filter((i) => i.type === 'text').map((i) => i.text).join('\n');
export const toolOf = (l, kind) => l.find((i) => i.type === 'tool' && (!kind || i.kind === kind));
