// The core for its tests: the real modules of container/core with the neighbours a test chooses. Everything the core says goes through the
// schemas of the contract: an answer that is not box-v1 fails the test that got it.
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createServer } from '../../../container/core/api.mjs';
import { createCore } from '../../../container/core/core.mjs';
import { newId } from '../../../container/core/ids.mjs';
import { checker } from '../../../container/core/schema.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
export const CONTRACT = path.join(HERE, '..', '..', '..', '..', 'contracts', 'box-v1');
export const CORE = path.join(HERE, '..', '..', '..', 'container', 'core');
export const check = checker(path.join(CONTRACT, 'schemas'));
export const valid = (name, v) => { const w = check(name, v); assert.equal(w, '', `${name}: ${w}\n${JSON.stringify(v).slice(0, 600)}`); return v; };
export const sleep = (ms) => new Promise((r) => { setTimeout(r, ms); });

export async function until(test, what = String(test).slice(0, 120), ms = 15000) {
  for (const end = Date.now() + ms; ;) {
    const v = await test();
    if (v) return v;
    if (Date.now() > end) assert.fail(`waited ${ms} ms for ${what}`);
    await sleep(5);
  }
}

export function tempDir(t, name = 'sbk-') {
  const dir = fs.mkdtempSync(path.join('/tmp', name)); // short: a unix socket's path has at most 107 bytes
  t.after(() => fs.rmSync(dir, { recursive: true, force: true }));
  return dir;
}

export const AUTHOR = { client: 'cli', device: null, actor: null };
export const ask = (more = {}) => ({ request: { id: newId('req'), author: AUTHOR }, ...more });
export const opening = (more = {}) => ask({ agent: 'demo', view: 'chat', folder: { root: 'home', path: '' }, worktree: null, mode: null, model: null, title: null, message: null, ...more });
export const say = (text, more = {}) => ask({ content: { text, images: [] }, when: 'now', ...more });
export const answering = (askId, option, more = {}) => ask({ ask_id: askId, option, answers: null, note: null, ...more });
export const doing = (action, more = {}) => ask({ action, ...more });

const SHAPES = [[/^GET \/v1$/, 'hello'], [/^GET \/v1\/sessions(\?|$)/, 'session-list'], [/^GET \/v1\/sessions\/[^/?]+$/, 'session'], [/\/conversation(\?|$)/, 'conversation'], [/^GET \/v1\/events/, 'event-page']];

/** A client of a socket: { status, body } of each call, checked. */
export function client(socketPath) {
  const call = (method, where, body, { raw = false } = {}) => new Promise((resolve, reject) => {
    const data = body === undefined ? null : typeof body === 'string' ? body : JSON.stringify(body);
    const req = http.request({ socketPath, method, path: where, headers: data === null ? {} : { 'Content-Length': Buffer.byteLength(data) } }, (res) => {
      const parts = [];
      res.on('data', (d) => parts.push(d));
      res.on('error', reject);
      res.on('end', () => {
        const all = Buffer.concat(parts);
        if (raw && res.statusCode === 200) { resolve({ status: 200, type: res.headers['content-type'], body: all }); return; }
        const o = JSON.parse(all);
        try {
          valid(res.statusCode >= 300 ? 'error' : method === 'GET' ? SHAPES.find(([rx]) => rx.test(`${method} ${where}`))[1] : 'done', o);
          resolve({ status: res.statusCode, body: o });
        } catch (err) { reject(err); }
      });
    });
    req.on('error', reject);
    req.end(data);
  });
  const good = async (...a) => { const r = await call(...a); assert.equal(r.status, 200, JSON.stringify(r.body)); return r.body; };
  const bad = async (...a) => { const r = await call(...a); assert.notEqual(r.status, 200, JSON.stringify(r.body).slice(0, 300)); return r.body.error; };
  return {
    socketPath, call, good, bad,
    get: (where) => good('GET', where), post: (where, body) => good('POST', where, body),
    listen: () => new Listener(socketPath).open(),
    session: (id) => good('GET', `/v1/sessions/${id}`),
    act: (id, what, body) => good('POST', `/v1/sessions/${id}/${what}`, body),
  };
}

/** A client of the WebSocket. `reading = false` leaves what comes in the socket, as a phone in a pocket does. */
export class Listener {
  constructor(socketPath) { Object.assign(this, { socketPath, heard: [], rest: Buffer.alloc(0), closed: null }); }

  open() {
    return new Promise((resolve, reject) => {
      this.socket = net.connect(this.socketPath, () => {
        this.socket.write(`GET /v1/listen HTTP/1.1\r\nHost: box\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: ${randomBytes(16).toString('base64')}\r\n\r\n`);
      });
      let up = false;
      this.socket.on('error', reject);
      this.socket.on('close', () => { this.closed ??= 1006; });
      this.socket.on('data', (d) => {
        this.rest = Buffer.concat([this.rest, d]);
        if (!up) {
          const end = this.rest.indexOf('\r\n\r\n');
          if (end < 0) return;
          up = true;
          this.head = this.rest.subarray(0, end).toString();
          this.rest = this.rest.subarray(end + 4);
          resolve(this);
        }
        this.read();
      });
    });
  }

  read() {
    for (;;) {
      const b = this.rest;
      if (b.length < 2) return;
      let n = b[1] & 127;
      let at = 2;
      if (n === 126) { if (b.length < 4) return; n = b.readUInt16BE(2); at = 4; } else if (n === 127) { if (b.length < 10) return; n = Number(b.readBigUInt64BE(2)); at = 10; }
      if (b.length < at + n) return;
      const data = b.subarray(at, at + n);
      this.rest = b.subarray(at + n);
      const op = b[0] & 15;
      if (op === 1) this.heard.push(valid('told', JSON.parse(data)));
      else if (op === 8) this.closed = data.length ? data.readUInt16BE(0) : 1005;
      else if (op === 9) { this.pings = (this.pings || 0) + 1; this.frame(10, data); }
    }
  }

  frame(op, data, first = 0x80 | op) {
    const mask = randomBytes(4);
    const n = data.length;
    const head = n < 126 ? Buffer.from([first, 0x80 | n]) : Buffer.from([first, 0x80 | 126, n >> 8, n & 255]);
    this.socket.write(Buffer.concat([head, mask, Buffer.from(data.map((x, i) => x ^ mask[i & 3]))]));
  }

  send(o) { this.frame(1, Buffer.from(typeof o === 'string' ? o : JSON.stringify(o))); return this; }
  events(after = null, types = null, id = 'e') { return this.send({ op: 'listen', id, channel: 'events', after, types }); }
  talk(session, after = null, id = 'c') { return this.send({ op: 'listen', id, channel: 'conversation', session_id: session, after }); }
  until(test, what) { return until(() => this.heard.find(test), what || String(test).slice(0, 120)); }
  of(id) { return this.heard.filter((h) => h.id === id); }
  get told() { return this.heard.filter((h) => h.op === 'events').flatMap((h) => h.events); }
  close() { this.socket.destroy(); }
}

/** A conversation as a client keeps it: folded from what it was told. */
export function fold(list) {
  let c = null;
  for (const h of list) {
    if (h.op === 'conversation') { c = structuredClone(h.conversation); c.n = Number(c.cursor.split(':')[1]); }
    if (h.op !== 'changes') continue;
    for (const x of h.changes) {
      assert.equal(x.n, c.n + 1, 'a gap in the conversation');
      c.n = x.n;
      const at = c.items.findIndex((i) => i.id === (x.item ? x.item.id : x.item_id));
      switch (x.op) {
        case 'item': if (at < 0) c.items.push(x.item); else c.items[at] = x.item; break;
        case 'item_gone': c.items.splice(at, 1); break;
        case 'append': c.items[at][x.field] += x.text; break;
        case 'ask': c.asks.push(x.ask); break;
        case 'ask_gone': c.asks = c.asks.filter((a) => a.id !== x.ask_id); break;
        case 'queued': c.queue.push(x.queued); break;
        case 'unqueued': c.queue = c.queue.filter((q) => q.message_id !== x.message_id); break;
        case 'live': c.live = x.live; break;
        case 'cleared': c.items = []; break;
        default: assert.fail(x.op);
      }
    }
  }
  return c;
}

/** Terminals without herdr-core: what swarmbox-tabs would say and do, in memory. */
export function fakeTabs() {
  let at = 0;
  let told = () => {};
  const t = {
    rows: [], ran: [], made: 0,
    async now() { return structuredClone({ at: (at += 1), tabs: t.rows }); },
    follow(f) { told = f; t.change(); },
    change(passed = []) { told(structuredClone({ at: (at += 1), tabs: t.rows, passed })); },
    set(tab, status, ...before) { Object.assign(t.rows.find((r) => r.tab === tab), { status }); t.change([...before, status].map((s) => ({ tab, status: s }))); },
    row(more) { t.made += 1; const row = { tab: `t${t.made}`, name: `n${t.made}`, dir: '~', cmd: 'bash', created_ms: Date.now(), argv: [], ...more }; t.rows.push(row); return row; },
    async run(args, stdin) {
      t.ran.push([...args, ...(stdin ? [stdin] : [])]);
      if (t.fails) throw t.fails;
      const [cmd, tab] = args;
      const of = (name) => { const i = args.indexOf(name); return i < 0 ? undefined : args[i + 1]; };
      if (cmd === 'open') {
        const labels = Object.fromEntries(args.flatMap((a, i) => (a === '--label' ? [args[i + 1].split(/=(.*)/s).slice(0, 2)] : [])));
        const wt = labels['swarmbox.worktree'];
        const row = t.row({
          dir: of('--cwd'), agent: of('--agent'), title: of('--title'), session: labels['swarmbox.session'], chat: labels['swarmbox.chat'],
          ...(wt ? { worktree: { path: wt, branch: labels['swarmbox.branch'], base: labels['swarmbox.base'] } } : {}),
        });
        return { ok: true, tab: row.tab };
      }
      const row = t.rows.find((r) => r.tab === tab);
      if (!row) throw Object.assign(new Error(`no tab ${tab}`), { code: 'no_such_tab' });
      if (cmd === 'close') t.rows = t.rows.filter((r) => r !== row);
      if (cmd === 'rename') row.title = args[2];
      if (cmd === 'send' && args.includes('--run') && row.status?.state === 'working' && !args.includes('--queue')) throw Object.assign(new Error('busy'), { code: 'busy_tab' });
      return { ok: true };
    },
    stop() { told = () => {}; },
  };
  return t;
}

/** A core on a socket: { core, api, stop, kill }. `dir` is its world: its state survives it. */
export async function serve(t, dir, { env = {}, listening, ...options } = {}) {
  const home = path.join(dir, 'home');
  const run = path.join(dir, 'run');
  for (const d of [home, run]) fs.mkdirSync(d, { recursive: true });
  const all = { PATH: process.env.PATH, HOME: home, SB_RUN_DIR: run, XDG_STATE_HOME: path.join(dir, 'state'), ...env, SWARMBOX_NAME: 'swarmbox-test-core' };
  const lines = [];
  const core = createCore({ env: all, log: (l) => lines.push(l), ...options });
  const server = createServer(core, { check: checker(path.join(CORE, 'contract')), listening, log: (l) => lines.push(l) });
  const sock = path.join(run, `core-${randomBytes(3).toString('hex')}.sock`);
  await new Promise((ok) => { server.listen(sock, ok); });
  core.start();
  let up = true;
  const kill = () => { // what a crash leaves: nothing said, nothing saved
    if (!up) return;
    up = false;
    server.closeAllConnections();
    server.close();
    core.sessions.stop = () => {};
    core.journal.close = () => {};
    core.stop();
  };
  t.after(kill);
  return { core, api: client(sock), sock, lines, home, kill, stop: () => { if (!up) return; up = false; server.closeAllConnections(); server.close(); core.stop(); } };
}
export { assert, fs, os, path };
