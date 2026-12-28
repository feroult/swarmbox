// The little of the package `ws` that a gateway test needs to feed a real client over a real socket, where the package is not installed:
// the handshake, text messages out, and the close either way. What the client says is not read.
import { createHash } from 'node:crypto';
import { EventEmitter } from 'node:events';

function frame(op, data) {
  const n = data.length;
  const head = n < 126 ? Buffer.from([0x80 | op, n]) : n < 65536 ? Buffer.alloc(4) : Buffer.alloc(10);
  if (n >= 126) { head[0] = 0x80 | op; head[1] = n < 65536 ? 126 : 127; if (n < 65536) head.writeUInt16BE(n, 2); else head.writeBigUInt64BE(BigInt(n), 2); }
  return Buffer.concat([head, data]);
}

class Ws extends EventEmitter {
  constructor(socket) {
    super();
    this.socket = socket;
    this.readyState = 1;
    socket.on('data', (d) => { if ((d[0] & 15) === 8) this.close(); });
    socket.on('error', () => {});
    socket.on('close', () => { this.readyState = 3; this.emit('close'); });
  }
  get bufferedAmount() { return this.socket.writableLength; }
  send(text) { if (this.readyState === 1) this.socket.write(frame(1, Buffer.from(String(text)))); }
  ping() { if (this.readyState === 1) this.socket.write(frame(9, Buffer.alloc(0))); }
  close(code = 1000) {
    if (this.readyState !== 1) return;
    this.readyState = 2;
    const data = Buffer.alloc(2);
    data.writeUInt16BE(code);
    this.socket.end(frame(8, data));
  }
  terminate() { this.socket.destroy(); }
}

export class WebSocketServer extends EventEmitter {
  constructor() { super(); this.clients = new Set(); }
  handleUpgrade(req, socket, head, done) {
    const accept = createHash('sha1').update(`${req.headers['sec-websocket-key']}258EAFA5-E914-47DA-95CA-C5AB0DC85B11`).digest('base64');
    socket.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
    const ws = new Ws(socket);
    this.clients.add(ws);
    ws.on('close', () => this.clients.delete(ws));
    done(ws);
  }
  close() {}
}
