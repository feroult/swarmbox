// A WebSocket (RFC 6455), as much of it as an API needs: text messages both ways, bytes where they are asked for, pieces of a message, ping and close. No
// compression. Who breaks the protocol, or says more than MAX in one message, is closed. Both sides are here: the block that answers (accept) and
// the one that asks (connect).
import { createHash, randomBytes } from 'node:crypto';
import { EventEmitter } from 'node:events';
import net from 'node:net';

const MAX = 1 << 20;        // what a client may say
const MAX_TOLD = 64 << 20;  // what it may be told: a whole conversation
const GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
const NONE = Buffer.alloc(0);

function frame(op, data, asks = false) {
  if (asks) {
    const mask = randomBytes(4);
    const plain = frame(op, data);
    const at = plain.length - data.length;
    plain[1] |= 0x80;
    for (let i = 0; i < data.length; i++) plain[at + i] ^= mask[i & 3];
    return Buffer.concat([plain.subarray(0, at), mask, plain.subarray(at)]);
  }
  const n = data.length;
  let head;
  if (n < 126) head = Buffer.from([0x80 | op, n]);
  else if (n < 65536) { head = Buffer.from([0x80 | op, 126, 0, 0]); head.writeUInt16BE(n, 2); } else { head = Buffer.alloc(10); head[0] = 0x80 | op; head[1] = 127; head.writeBigUInt64BE(BigInt(n), 2); }
  return Buffer.concat([head, data]);
}

/** Events: message(text, or a Buffer where `bytes` are taken), drain, close. `asks`: this is the client's side. */
export class WebSocket extends EventEmitter {
  constructor(socket, { asks = false, bytes = false } = {}) {
    super();
    Object.assign(this, { socket, asks, bytes, max: asks ? MAX_TOLD : MAX, rest: NONE, parts: null, size: 0, open: true, heard: Date.now() });
    socket.setNoDelay?.(true);
    socket.setTimeout?.(0);
    socket.on('data', (d) => this.read(d));
    socket.on('drain', () => this.emit('drain'));
    socket.on('error', () => {});
    socket.on('end', () => socket.destroy()); // Node leaves the sockets of an HTTP server half open: a client that left would stay for ever
    socket.on('close', () => { this.open = false; this.emit('close'); });
  }

  /** Bytes the client has not taken yet. */
  get behind() { return this.socket.writableLength; }
  send(what) { if (this.open) this.socket.write(typeof what === 'string' ? frame(1, Buffer.from(what), this.asks) : frame(2, what, this.asks)); }
  ping() { if (this.open) this.socket.write(frame(9, NONE, this.asks)); }

  close(code = 1000, why = '') {
    if (!this.open) return;
    this.open = false;
    const data = Buffer.alloc(2 + Buffer.byteLength(why));
    data.writeUInt16BE(code);
    data.write(why, 2);
    this.socket.end(frame(8, data, this.asks));
    setTimeout(() => this.socket.destroy(), 2000).unref(); // one that does not take the goodbye
  }

  read(d) {
    this.heard = Date.now();
    this.rest = this.rest.length ? Buffer.concat([this.rest, d]) : d;
    while (this.open) {
      const b = this.rest;
      if (b.length < 2) return;
      const last = b[0] & 0x80;
      const op = b[0] & 15;
      let n = b[1] & 127;
      let at = 2;
      if (b[0] & 0x70 || Boolean(b[1] & 0x80) === this.asks || (op > 7 && (!last || n > 125))) { this.close(1002, 'not a frame of the other side'); return; }
      if (n === 126) { if (b.length < 4) return; n = b.readUInt16BE(2); at = 4; } else if (n === 127) { if (b.length < 10) return; const big = b.readBigUInt64BE(2); n = big > BigInt(this.max) ? this.max + 1 : Number(big); at = 10; }
      if (n + this.size > this.max) { this.close(1009, 'too big'); return; }
      const from = this.asks ? at : at + 4;
      if (b.length < from + n) return;
      const data = Buffer.from(b.subarray(from, from + n));
      if (!this.asks) { const mask = b.subarray(at, at + 4); for (let i = 0; i < n; i++) data[i] ^= mask[i & 3]; }
      this.rest = b.subarray(from + n);
      this.take(op, last, data);
    }
  }

  take(op, last, data) {
    if (op === 8) { this.close(data.length >= 2 ? data.readUInt16BE(0) : 1000); return; }
    if (op === 9) { this.socket.write(frame(10, data, this.asks)); return; }
    if (op === 10) return;
    if (op === 2 && !this.bytes) { this.close(1003, 'text only'); return; }
    if ((op !== 0) === Boolean(this.parts) || op > 2) { this.close(1002, 'pieces out of order'); return; }
    if (op) this.op = op;
    (this.parts ||= []).push(data);
    this.size += data.length;
    if (!last) return;
    const all = Buffer.concat(this.parts);
    this.parts = null;
    this.size = 0;
    this.emit('message', this.op === 1 ? all.toString('utf8') : all);
  }
}

/** Answer an upgrade. Null when it is not one of a WebSocket: then the socket was closed. */
export function accept(req, socket, options) {
  const key = req.headers['sec-websocket-key'];
  if (!/^websocket$/i.test(req.headers.upgrade || '') || req.headers['sec-websocket-version'] !== '13' || !/^[A-Za-z0-9+/]{22}==$/.test(key || '')) {
    socket.end('HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n');
    return null;
  }
  const answer = createHash('sha1').update(key + GUID).digest('base64');
  socket.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${answer}\r\n\r\n`);
  return new WebSocket(socket, options);
}

/** The WebSocket at `where` of a block's socket. It fails when nobody answers there. */
export function connect(socketPath, where, { bytes = false, headers = {} } = {}) {
  return new Promise((resolve, reject) => {
    const key = randomBytes(16).toString('base64');
    const socket = net.connect(socketPath, () => socket.write(`GET ${where} HTTP/1.1\r\nHost: box\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: ${key}\r\n${Object.entries(headers).map(([k, v]) => `${k}: ${v}\r\n`).join('')}\r\n`));
    let head = NONE;
    const fail = (err) => { socket.destroy(); reject(err); };
    const over = () => fail(new Error('it closed the connection'));
    const take = (d) => {
      head = Buffer.concat([head, d]);
      const end = head.indexOf('\r\n\r\n');
      if (end < 0) return;
      socket.off('data', take).off('error', fail).off('close', over);
      if (!head.subarray(0, end).toString().startsWith('HTTP/1.1 101')) { fail(new Error(head.subarray(0, head.indexOf('\r\n')).toString())); return; }
      const ws = new WebSocket(socket, { asks: true, bytes });
      resolve(ws);
      const rest = head.subarray(end + 4);
      if (rest.length) setImmediate(() => ws.read(rest)); // once who asked listens
    };
    socket.on('data', take).on('error', fail).on('close', over);
  });
}
