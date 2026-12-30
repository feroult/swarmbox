// What the tests of every block with an API share (container/api): a client of its socket that checks every answer against the contract, a listener
// of its WebSocket, waiting for a condition, a short folder.
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { newId } from '../../../container/api/ids.mjs';
import { checker } from '../../../container/api/schema.mjs';

const TOP = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', '..', '..');
export const contractOf = (name) => path.join(TOP, '..', 'contracts', name);
export const blockOf = (name) => path.join(TOP, 'container', name);
/** `valid(schema, value)` gives the value, or fails the test. */
export function validOf(contract) {
  const check = checker(path.join(contract, 'schemas'));
  return (name, v) => { const w = check(name, v); assert.equal(w, '', `${name}: ${w}\n${JSON.stringify(v).slice(0, 600)}`); return v; };
}
export const sleep = (ms) => new Promise((r) => { setTimeout(r, ms); });

export async function until(test, what = String(test).slice(0, 120), ms = 15000) {
  for (const end = Date.now() + ms; ;) {
    const v = await test();
    if (v) return v;
    if (Date.now() > end) assert.fail(`waited ${ms} ms for ${what}`);
    await sleep(5);
  }
}

const dirs = [];
process.on('exit', () => { for (const d of dirs) fs.rmSync(d, { recursive: true, force: true }); });
/** A folder until the end of the process: `t.after` runs in the order it was asked, so what a test starts in the folder would write in it once it is gone. */
export function tempDir(t, name = 'sbk-') {
  const dir = fs.mkdtempSync(path.join('/tmp', name)); // short: a unix socket's path has at most 107 bytes
  dirs.push(dir);
  return dir;
}

/**
 * A block that falls and comes back in this process. What is on its disk at the moment it falls is copied for the next one, so whatever the one that fell
 * still does reaches nobody: `at()` is where the one that runs keeps its state, `start({ crash })` starts one, `where` is the place it dies at by itself (begun,
 * done, ended). -> what `start` gives, with `kill()`, and `gone`, resolved once it fell.
 */
export function lives(dir) {
  let n = 0;
  const at = () => path.join(dir, `life${n}`);
  return {
    at,
    async next(where, start) {
      let one = null;
      let fell;
      const gone = new Promise((ok) => { fell = ok; });
      const kill = () => {
        if (!fell) return;
        const was = at();
        n += 1;
        fs.cpSync(was, at(), { recursive: true });
        one.kill();
        fell();
        fell = null;
      };
      one = await start({ crash: (place) => { if (place !== where) return; kill(); throw new Error(`it fell: ${place}`); } });
      return { ...one, kill, gone };
    },
  };
}

export const AUTHOR = { client: 'cli', device: null, actor: null };
export const ask = (more = {}) => ({ request: { id: newId('req'), author: AUTHOR }, ...more });

/** A client of a socket: { status, body } of each call, checked. `shapes`: [what is asked, the schema of its answer] for each GET; what changes something answers `done` when none says else. */
export function clientOf(socketPath, { valid, shapes }) {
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
          valid(res.statusCode >= 300 ? 'error' : shapes.find(([rx]) => rx.test(`${method} ${where}`))?.[1] || (assert.notEqual(method, 'GET', `no schema for ${where}`), 'done'), o);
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
    get: (where) => good('GET', where), post: (where, body) => good('POST', where, body), patch: (where, body) => good('PATCH', where, body),
    listen: () => new Listener(socketPath, valid).open(),
  };
}

/** A client of the WebSocket. `reading = false` leaves what comes in the socket, as a phone in a pocket does. */
export class Listener {
  constructor(socketPath, valid) { Object.assign(this, { socketPath, valid, heard: [], rest: Buffer.alloc(0), closed: null }); }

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
      if (op === 1) this.heard.push(this.valid('told', JSON.parse(data)));
      else if (op === 8) { this.closed = data.length ? data.readUInt16BE(0) : 1005; this.why = data.subarray(2).toString(); }
      else if (op === 9) { this.pings = (this.pings || 0) + 1; this.frame(10, data); }
      else if (op === 10) this.pong = data;
    }
  }

  frame(op, words, first = 0x80 | op) {
    const mask = randomBytes(4);
    const data = Buffer.from(words);
    const n = data.length;
    const head = n < 126 ? Buffer.from([first, 0x80 | n]) : Buffer.from([first, 0x80 | 126, n >> 8, n & 255]);
    this.socket.write(Buffer.concat([head, mask, data.map((x, i) => x ^ mask[i & 3])]));
  }

  send(o) { this.frame(1, Buffer.from(typeof o === 'string' ? o : JSON.stringify(o))); return this; }
  events(after = null, types = null, id = 'e') { return this.send({ op: 'listen', id, channel: 'events', after, types }); }
  talk(session, after = null, id = 'c') { return this.follow('conversation', { session_id: session, after }, id); }
  follow(channel, more, id) { return this.send({ op: 'listen', id, channel, ...more }); }
  until(test, what) { return until(() => this.heard.find(test), what || String(test).slice(0, 120)); }
  of(id) { return this.heard.filter((h) => h.id === id); }
  get told() { return this.heard.filter((h) => h.op === 'events').flatMap((h) => h.events); }
  close() { this.socket.destroy(); }
}

/** The copies of the request schemas beside a block are the contract's, and refuse what it refuses. */
export function sameSchemas(dir, contract) {
  const check = checker(dir);
  for (const f of fs.readdirSync(dir)) {
    assert.equal(fs.readFileSync(path.join(dir, f), 'utf8'), fs.readFileSync(path.join(contract, 'schemas', f), 'utf8'), `copy ${f} from ${contract}/schemas`);
    const name = f.replace('.schema.json', '');
    if (name === 'common') continue;
    for (const [sub, good] of [['', true], ['invalid', false]]) {
      const at = path.join(contract, 'examples', name, sub);
      for (const e of fs.readdirSync(at).filter((x) => x.endsWith('.json'))) assert.equal(!check(name, JSON.parse(fs.readFileSync(path.join(at, e), 'utf8'))), good, `${name}/${sub}/${e}`);
    }
  }
}
export { assert, fs, path };
