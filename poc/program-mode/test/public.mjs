// The way the owner's browser comes: the box's preview proxy, with the public name. node public.mjs HOST
import { createRequire } from 'node:module'; import http from 'node:http'; const WebSocket = createRequire('/usr/local/share/swarmbox/herdr-web/package.json')('ws'); const host = process.argv[2]; let bad = 0;
const post = (origin) => new Promise((r) => { const q = http.request({ port: 7681, path: '/api/nothing', method: 'POST', headers: { host, origin, 'content-type': 'application/json' } }, (s) => r(s.statusCode)); q.end('{}'); });
const ws = (origin) => new Promise((r) => { const w = new WebSocket('ws://127.0.0.1:7681/api/stream', { headers: { host, origin } }); w.on('message', (d) => { r(JSON.parse(d).op); w.close(); }); w.on('error', () => r('refused')); });
for (const [what, got, want] of [['own page orders', await post(`https://${host}`), 404], ['own page listens', await ws(`https://${host}`), 'chats'], ['another site orders', await post('https://evil.example'), 403], ['another site listens', await ws('https://evil.example'), 'refused']]) { if (got !== want) bad = 1; console.log(got === want ? 'PASS' : 'FAIL', what, got); }
process.exit(bad);
