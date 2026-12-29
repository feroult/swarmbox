// The server's side of a WebSocket (RFC 6455), as much of it as an API that only talks needs: text messages both ways, pieces of a message, ping
// and close. No compression. A client that breaks the protocol, or says more than MAX in one message, is closed.
import { createHash } from 'node:crypto';
import { EventEmitter } from 'node:events';

const MAX = 1 << 20;
const GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
const NONE = Buffer.alloc(0);

function frame(op, data) {
  const n = data.length;
  let head;
  if (n < 126) head = Buffer.from([0x80 | op, n]);
  else if (n < 65536) { head = Buffer.from([0x80 | op, 126, 0, 0]); head.writeUInt16BE(n, 2); } else { head = Buffer.alloc(10); head[0] = 0x80 | op; head[1] = 127; head.writeBigUInt64BE(BigInt(n), 2); }
  return Buffer.concat([head, data]);
}

/** Events: message(text), drain, close. */
export class WebSocket extends EventEmitter {
  constructor(socket) {
    super();
    Object.assign(this, { socket, rest: NONE, parts: null, size: 0, open: true, heard: Date.now() });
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
  send(text) { if (this.open) this.socket.write(frame(1, Buffer.from(text))); }
  ping() { if (this.open) this.socket.write(frame(9, NONE)); }

  close(code = 1000, why = '') {
    if (!this.open) return;
    this.open = false;
    const data = Buffer.alloc(2 + Buffer.byteLength(why));
    data.writeUInt16BE(code);
    data.write(why, 2);
    this.socket.end(frame(8, data));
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
      if (b[0] & 0x70 || !(b[1] & 0x80) || (op > 7 && (!last || n > 125))) { this.close(1002, 'not a frame of a client'); return; }
      if (n === 126) { if (b.length < 4) return; n = b.readUInt16BE(2); at = 4; } else if (n === 127) { if (b.length < 10) return; const big = b.readBigUInt64BE(2); n = big > BigInt(MAX) ? MAX + 1 : Number(big); at = 10; }
      if (n + this.size > MAX) { this.close(1009, 'too big'); return; }
      if (b.length < at + 4 + n) return;
      const mask = b.subarray(at, at + 4);
      const data = Buffer.from(b.subarray(at + 4, at + 4 + n));
      for (let i = 0; i < n; i++) data[i] ^= mask[i & 3];
      this.rest = b.subarray(at + 4 + n);
      this.take(op, last, data);
    }
  }

  take(op, last, data) {
    if (op === 8) { this.close(data.length >= 2 ? data.readUInt16BE(0) : 1000); return; }
    if (op === 9) { this.socket.write(frame(10, data)); return; }
    if (op === 10) return;
    if (op === 2) { this.close(1003, 'text only'); return; }
    if ((op === 1) === Boolean(this.parts) || op > 1) { this.close(1002, 'pieces out of order'); return; }
    (this.parts ||= []).push(data);
    this.size += data.length;
    if (!last) return;
    const text = Buffer.concat(this.parts).toString('utf8');
    this.parts = null;
    this.size = 0;
    this.emit('message', text);
  }
}

/** Answer an upgrade. Null when it is not one of a WebSocket: then the socket was closed. */
export function accept(req, socket) {
  const key = req.headers['sec-websocket-key'];
  if (!/^websocket$/i.test(req.headers.upgrade || '') || req.headers['sec-websocket-version'] !== '13' || !/^[A-Za-z0-9+/]{22}==$/.test(key || '')) {
    socket.end('HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n');
    return null;
  }
  const answer = createHash('sha1').update(key + GUID).digest('base64');
  socket.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${answer}\r\n\r\n`);
  return new WebSocket(socket);
}
