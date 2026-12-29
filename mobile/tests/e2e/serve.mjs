// The app's web build and the gateway of a box behind one address, as a browser needs it: the telephone itself has no such rule. Only for the tests.
import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import path from 'node:path';

const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.ttf': 'font/ttf', '.ico': 'image/x-icon' };

export async function serve(dir, port) {
  const open = new Set();
  const own = ({ origin, host, ...rest }) => ({ ...rest, host: `127.0.0.1:${port}` }); // a telephone says no origin
  const server = http.createServer((req, res) => {
    if (req.url.startsWith('/device/')) {
      const to = http.request({ host: '127.0.0.1', port, method: req.method, path: req.url, headers: own(req.headers) }, (r) => { res.writeHead(r.statusCode, r.headers); r.pipe(res); });
      to.on('error', () => { if (!res.headersSent) res.writeHead(502); res.end(); });
      req.pipe(to);
      return;
    }
    const at = path.join(dir, path.normalize(decodeURIComponent(req.url.split('?')[0])));
    const file = at.startsWith(dir) && fs.existsSync(at) && fs.statSync(at).isFile() ? at : path.join(dir, 'index.html');
    res.writeHead(200, { 'content-type': TYPES[path.extname(file)] || 'application/octet-stream' });
    fs.createReadStream(file).pipe(res);
  });
  server.on('connection', (s) => { open.add(s); s.on('close', () => open.delete(s)); });
  server.on('upgrade', (req, socket, head) => {
    const to = net.connect(port, '127.0.0.1', () => {
      to.write(`${req.method} ${req.url} HTTP/1.1\r\n${Object.entries(own(req.headers)).map(([k, v]) => `${k}: ${v}\r\n`).join('')}\r\n`);
      if (head.length) to.write(head);
      to.pipe(socket).pipe(to);
    });
    for (const s of [to, socket]) s.on('error', () => { to.destroy(); socket.destroy(); }).on('close', () => { to.destroy(); socket.destroy(); });
  });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  return { url: `http://127.0.0.1:${server.address().port}`, stop: () => { for (const s of open) s.destroy(); server.close(); } };
}
