#!/usr/bin/env node
// The engine of the Chat as a service of the box (docs/chat-mode.md): `swarmbox-chat run` starts it, under the supervisor of entrypoint.sh.
//   main.mjs               the engine and its API
//   main.mjs stop-agents   the Chat was turned off: end the agents its engine left running
import fs from 'node:fs';
import http from 'node:http';
import net from 'node:net';
import path from 'node:path';
import { createApi, socketOf } from './api.mjs';
import { createEngine } from './engine.mjs';

const p = (n) => String(n).padStart(2, '0');
const say = (line) => {
  const d = new Date();
  console.log(`${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())} chat[${process.pid}]: ${line}`);
};

process.umask(0o077);
const sock = socketOf();

if (process.argv[2] === 'stop-agents') {
  const dir = path.dirname(sock);
  const names = fs.existsSync(dir) ? fs.readdirSync(dir).filter((f) => /^c\d+\.sock$/.test(f)) : [];
  await Promise.all(names.map((f) => new Promise((ok) => {
    const c = net.connect(path.join(dir, f), () => { c.write('{"from":0}\n{"stop":true}\n'); c.resume(); });
    c.on('close', ok);
    c.on('error', () => {});
  })));
  process.exit(0);
}

const engine = createEngine({ log: say });

// Two engines on one state would both write its logs: the second one leaves.
const answers = await new Promise((resolve) => {
  const req = http.get({ socketPath: sock, path: '/v1/health', timeout: 1000 }, (res) => { res.resume(); resolve(true); });
  req.on('error', () => resolve(false));
  req.on('timeout', () => { req.destroy(); resolve(false); });
});
if (answers) { say('another engine is running'); process.exit(0); }

await engine.start();
try { fs.unlinkSync(sock); } catch (_) {}
const server = createApi(engine);
server.listen(sock, () => {
  fs.chmodSync(sock, 0o600);
  say(`listening on ${sock}, ${engine.chats.size} chats`);
});

for (const s of ['SIGTERM', 'SIGINT']) {
  process.on(s, () => {
    engine.stop();
    try { fs.unlinkSync(sock); } catch (_) {}
    process.exit(0);
  });
}
process.on('unhandledRejection', (err) => say(`unhandled: ${(err && err.stack) || err}`));
