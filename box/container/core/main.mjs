#!/usr/bin/env node
// swarmbox-core as a service of the box (docs/core.md): `swarmbox-core run` starts it, under the supervisor of entrypoint.sh.
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createServer } from './api.mjs';
import { createCore } from './core.mjs';
import { checker } from './schema.mjs';

const { env } = process;
const p = (n, l = 2) => String(n).padStart(l, '0');
const say = (line) => {
  const d = new Date();
  console.log(`${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())} core[${process.pid}]: ${line}`);
};

process.umask(0o077);
const sock = path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'core', 'box.sock');
fs.mkdirSync(path.dirname(sock), { recursive: true, mode: 0o700 });

// Two cores on one journal would give two events one number: the second one leaves.
const answers = await new Promise((resolve) => {
  const req = http.get({ socketPath: sock, path: '/v1/events', timeout: 2000 }, (res) => { res.resume(); resolve(true); });
  req.on('error', () => resolve(false));
  req.on('timeout', () => { req.destroy(); resolve(true); }); // somebody holds it, however slow
});
if (answers) { say('another core is running'); process.exit(3); }

// Test only: die like a crash at a named place (SWARMBOX_TEST_CORE_CRASH=begun|done|ended).
const crash = (where) => { if (env.SWARMBOX_TEST_CORE_CRASH === where) process.kill(process.pid, 'SIGKILL'); };
const limit = Number(env.SWARMBOX_TEST_CORE_JOURNAL) || undefined;
const core = createCore({ env, log: say, crash, ...(limit ? { journal: { limit } } : {}) });
const server = createServer(core, { check: checker(path.join(path.dirname(fileURLToPath(import.meta.url)), 'contract')), log: say });
fs.rmSync(sock, { force: true });
server.listen(sock, () => {
  fs.chmodSync(sock, 0o600);
  core.start();
  say(`listening on ${sock}, journal ${core.journal.cursor()}, ${core.sessions.byId.size} sessions`);
});

let stopping = false;
for (const s of ['SIGTERM', 'SIGINT']) {
  process.on(s, () => {
    if (stopping) return;
    stopping = true;
    const gone = core.stop();
    fs.rmSync(sock, { force: true });
    const leave = () => process.exit(0);
    setTimeout(leave, 1000);
    Promise.resolve(gone).then(leave);
  });
}
process.on('unhandledRejection', (err) => say(`unhandled: ${(err && err.stack) || err}`));
