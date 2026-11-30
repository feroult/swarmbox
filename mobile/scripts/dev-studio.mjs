// Serves the app's web build and lets it read the box's Web Studio, for previews against a real box before /m/v1
// (mobile/docs/plan.md, D-l). Node only, no package.
//
//   node scripts/dev-studio.mjs [--port 9898] [--host 0.0.0.0] [--studio http://127.0.0.1:7681] [--root app/build/web]
//                               [--box http://127.0.0.1:<port>] [--mobile 'swarmbox-mobile']
//   then http://localhost:9898/phone.html?studio, or with --box: http://localhost:9898/phone.html and pair with the
//   address localhost:9898
//
// With --box it also forwards /m/v1 to that box, as the native app would call it: a box refuses a browser (an Origin,
// any Sec-Fetch-* header), so the page's own calls go through without those headers, the cookie or the referer; a call
// from another site (its Sec-Fetch-Site is not same-origin, or a foreign Origin) is refused here.
//
// Pairing without a code (plan D-n) stands in for Access here: a box pairs a phone without a code when the phone comes
// through the box's Cloudflare login, which the box reads from Access's assertion. The web preview cannot bring that
// assertion (the Studio keeps the login away from a preview), so a POST /m/v1/pair without a code gets one from the box's
// own command (--mobile, `swarmbox-mobile` by default, run with this process's environment, so the same state folder),
// as the owner would type it. Only the app's own page may ask, and the page is reached only through the box's login
// (port<N>.<domain>, behind the Studio's Access) or the host's own loopback, as the Studio is.
//
// It forwards one thing to the Studio: the read-only state socket, GET /ws/events, without the browser's Origin (the
// Studio refuses a foreign one). Nothing else reaches the Studio, and only the app's own page may open the socket, so
// another site in the same browser cannot use this to act on the box. 0.0.0.0 inside the box so the published port
// reaches it; the host publishes it on its own 127.0.0.1 only.
import { execFile } from 'node:child_process';
import { createReadStream, statSync } from 'node:fs';
import { createServer, request } from 'node:http';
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
const box = args.box ? new URL(args.box) : null;
const BROWSER_HEADERS = /^(origin|referer|cookie|sec-fetch-.*|host)$/i;
const mobileCmd = (args.mobile ?? 'swarmbox-mobile').split(' ').filter(Boolean);

const types = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.css': 'text/css', '.png': 'image/png', '.svg': 'image/svg+xml', '.ico': 'image/x-icon',
  '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff2': 'font/woff2', '.symbols': 'application/octet-stream',
};

/// Whether a request comes from the app's own page (or from no page at all, like a native client).
function ownPage(req) {
  const site = req.headers['sec-fetch-site'];
  if (site !== undefined && site !== 'same-origin' && site !== 'none') return false;
  const origin = req.headers.origin;
  if (!origin) return true;
  try {
    return new URL(origin).host === req.headers.host;
  } catch {
    return false;
  }
}

/** /m/v1 to the box, without the browser's headers; a pairing without a code gets one (see the top). */
async function forwardToBox(req, res) {
  if (!ownPage(req)) return refuse(res, 403, 'only the app\'s own page');
  const headers = Object.fromEntries(Object.entries(req.headers).filter(([k]) => !BROWSER_HEADERS.test(k)));
  let body = null;
  if (req.method === 'POST' && new URL(req.url, 'http://x').pathname === '/m/v1/pair') {
    body = await readBody(req);
    try {
      const pair = JSON.parse(body.toString('utf8'));
      if (pair && typeof pair === 'object' && pair.code === undefined) {
        pair.code = await openCode();
        body = Buffer.from(JSON.stringify(pair));
        console.log('dev-studio: a pairing without a code: one opened with the box\'s command, as through Access');
      }
    } catch (err) {
      if (err && err.code === 'NO_CODE') return refuse(res, 502, `the box's command gave no code: ${err.message}`);
      // not JSON: the box says so
    }
    headers['content-length'] = String(body.length);
    delete headers['transfer-encoding'];
  }
  const upstream = request(
    { host: box.hostname, port: Number(box.port || 80), method: req.method, path: req.url, headers },
    (answer) => {
      res.writeHead(answer.statusCode ?? 502, answer.headers);
      answer.pipe(res);
    },
  );
  upstream.on('error', () => refuse(res, 502, 'the box did not answer'));
  if (body) upstream.end(body);
  else req.pipe(upstream);
}

function readBody(req) {
  return new Promise((done, fail) => {
    const chunks = [];
    let size = 0;
    req.on('data', (c) => {
      size += c.length;
      if (size <= 64 * 1024) chunks.push(c);
    });
    req.on('end', () => done(Buffer.concat(chunks)));
    req.on('error', fail);
  });
}

/** A one-time code from the box's own command (`swarmbox-mobile pair --json`). */
function openCode() {
  return new Promise((done, fail) => {
    execFile(mobileCmd[0], [...mobileCmd.slice(1), 'pair', '--json'], { timeout: 10_000 }, (err, out) => {
      try {
        if (err) throw err;
        done(JSON.parse(out).code);
      } catch (e) {
        fail(Object.assign(new Error(e && e.message ? e.message : String(e)), { code: 'NO_CODE' }));
      }
    });
  });
}

const server = createServer((req, res) => {
  if (box && /^\/m\/v1\//.test(req.url)) return forwardToBox(req, res);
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
  if (box && path === '/m/v1/events/ws') return forwardSocket(req, socket, head, box, req.url, BROWSER_HEADERS);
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

/** A WebSocket upgrade to `target` as written (`path`), without the headers `drop` names; only from the app's own page. */
function forwardSocket(req, socket, head, target, path, drop) {
  if (req.method !== 'GET' || !ownPage(req)) {
    socket.end('HTTP/1.1 403 Forbidden\r\n\r\n');
    return;
  }
  const upstream = connect(Number(target.port || 80), target.hostname, () => {
    const headers = Object.entries(req.headers)
      .filter(([k]) => !drop.test(k))
      .map(([k, v]) => `${k}: ${v}`);
    upstream.write([`GET ${path} HTTP/1.1`, `host: ${target.host}`, ...headers, '', ''].join('\r\n'));
    if (head.length) upstream.write(head);
    upstream.pipe(socket).pipe(upstream);
  });
  const close = () => {
    socket.destroy();
    upstream.destroy();
  };
  upstream.on('error', close);
  socket.on('error', close);
}

function refuse(res, status, why) {
  res.writeHead(status, { 'content-type': 'text/plain' });
  res.end(`${why}\n`);
}

server.listen(port, host, () => {
  console.log(`dev-studio: http://localhost:${port}/phone.html?studio  (the app from ${root}, the state of ${studio.origin})`);
  if (box) console.log(`dev-studio: /m/v1 goes to ${box.origin}: pair with the address localhost:${port}`);
});
