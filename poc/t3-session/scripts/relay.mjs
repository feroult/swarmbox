// T3 listens on the test box's own 127.0.0.1, which Podman's -p does not reach. Two halves joined by a socket file in the workspace:
//   inside:  relay.mjs in  SOCKET PORT      SOCKET -> 127.0.0.1:PORT
//   outside: relay.mjs out SOCKET PORT      127.0.0.1:PORT -> SOCKET
import fs from 'node:fs';
import net from 'node:net';

const [side, sock, port] = process.argv.slice(2);
const inside = side === 'in';
if (inside) fs.rmSync(sock, { force: true });
net.createServer((a) => {
  const b = net.connect(inside ? { host: '127.0.0.1', port: Number(port) } : { path: sock });
  a.pipe(b).pipe(a);
  a.on('error', () => b.destroy());
  b.on('error', () => a.destroy());
}).listen(inside ? { path: sock } : { host: '127.0.0.1', port: Number(port) });
