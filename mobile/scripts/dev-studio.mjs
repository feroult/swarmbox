// Serves the app's web build and lets it read the box's Web Studio, for previews against a real box before /m/v1
// (mobile/docs/plan.md, D-l). Node only, no package.
//
//   node scripts/dev-studio.mjs [--port 9898] [--host 0.0.0.0] [--studio http://127.0.0.1:7681] [--root app/build/web]
//   then http://localhost:9898/phone.html?studio
//
// It forwards one thing to the Studio: the read-only state socket, GET /ws/events, without the browser's Origin (the
// Studio refuses a foreign one). Nothing else reaches the Studio, and only the app's own page may open the socket, so
// another site in the same browser cannot use this to act on the box. 0.0.0.0 inside the box so the published port
// reaches it; the host publishes it on its own 127.0.0.1 only.
import { createReadStream, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { connect } from 'node:net';
import { extname, join, normalize, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const args = Object.fromEntries(
  process.argv.slice(2).reduce((pairs, a, i, all) => (a.startsWith('--') ? [...pairs, [a.slice(2), all[i + 1]]] : pairs), []),
);
const here = fileURLToPath(new URL('.', import.meta.url));
const port = Number(args.port ?? 9898);
const host = args.host ?? '0.0.0.0';
const studio = new URL(args.studio ?? 'http://127.0.0.1:7681');
const root = resolve(args.root ?? join(here, '..', 'app', 'build', 'web'));

const types = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.css': 'text/css', '.png': 'image/png', '.svg': 'image/svg+xml', '.ico': 'image/x-icon',
  '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff2': 'font/woff2', '.symbols': 'application/octet-stream',
};

/// Whether a request comes from the app's own page (or from no page at all, like a native client).
function ownPage(req) {
  const origin = req.headers.origin;
  if (!origin) return true;
  try {
    return new URL(origin).host === req.headers.host;
  } catch {
    return false;
  }
}

const server = createServer((req, res) => {
  if (req.method !== 'GET' && req.method !== 'HEAD') return refuse(res, 405, 'read-only');
  const path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  if (path.startsWith('/ws/') || path.startsWith('/api/')) return refuse(res, 403, 'only the state socket is forwarded');
  let file = normalize(join(root, path === '/' ? 'index.html' : path));
  if (!file.startsWith(root)) return refuse(res, 403, 'outside the build');
  try {
    if (statSync(file).isDirectory()) file = join(file, 'index.html');
  } catch {
    file = join(root, 'index.html'); // the app's own routes
  }
  res.writeHead(200, { 'content-type': types[extname(file)] ?? 'application/octet-stream', 'cache-control': 'no-cache' });
  createReadStream(file).pipe(res);
});

server.on('upgrade', (req, socket, head) => {
  const path = new URL(req.url, 'http://x').pathname;
  if (req.method !== 'GET' || path !== '/ws/events' || !ownPage(req)) {
    socket.end('HTTP/1.1 403 Forbidden\r\n\r\n');
    return;
  }
  const upstream = connect(Number(studio.port || 80), studio.hostname, () => {
    const headers = Object.entries(req.headers)
      .filter(([k]) => k !== 'origin' && k !== 'host')
      .map(([k, v]) => `${k}: ${v}`);
    upstream.write([`GET /ws/events HTTP/1.1`, `host: ${studio.host}`, ...headers, '', ''].join('\r\n'));
    if (head.length) upstream.write(head);
    upstream.pipe(socket).pipe(upstream);
  });
  const close = () => {
    socket.destroy();
    upstream.destroy();
  };
  upstream.on('error', close);
  socket.on('error', close);
});

function refuse(res, status, why) {
  res.writeHead(status, { 'content-type': 'text/plain' });
  res.end(`${why}\n`);
}

server.listen(port, host, () => {
  console.log(`dev-studio: http://localhost:${port}/phone.html?studio  (the app from ${root}, the state of ${studio.origin})`);
});
