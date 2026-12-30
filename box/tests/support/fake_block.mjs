// A block of the box (its core, its bots) as another block sees it, written by a test: what it answers at each address, and a WebSocket that says what the
// test tells it to. For the tests of a block as one process.
import http from 'node:http';
import { accept } from '../../container/api/ws.mjs';
import { fs, path, until } from './api/kit.mjs';

/** A block that answers `gives[address]`, keeps the actions it is asked (`acts`: [address, action, target]) what it is told on its WebSocket. */
export async function block(t, sock, gives) {
  fs.mkdirSync(path.dirname(sock), { recursive: true });
  const b = { gives, asked: [], acts: [], heard: [], open: new Set() };
  const server = http.createServer(async (req, res) => { b.asked.push(req.url); let said = ''; for await (const d of req) said += d; if (said) { const o = JSON.parse(said); b.acts.push([req.url, o.action, o.target]); } res.statusCode = b.gives[req.url] ? 200 : 404; res.end(JSON.stringify(b.gives[req.url] || { error: { code: 'not_found', message: 'no', retryable: false } })); });
  server.on('upgrade', (req, socket) => { const ws = accept(req, socket); b.open.add(ws); ws.on('message', (m) => b.heard.push(JSON.parse(m))).on('close', () => b.open.delete(ws)); });
  await new Promise((ok) => { server.listen(sock, ok); });
  t.after(() => { b.cut(); server.close(); server.closeAllConnections(); });
  b.cut = () => { for (const ws of b.open) ws.socket.destroy(); };
  b.tell = (o) => { for (const ws of b.open) ws.send(JSON.stringify({ id: 'events', ...o })); };
  b.listens = (n) => until(() => b.heard.filter((m) => m.op === 'listen')[n - 1], `the listener ${n}`);
  return b;
}
