#!/usr/bin/env node
// swarmbox-t3 as a service of the box (docs/t3.md), while the addon t3 is installed: T3 Code's server and the bridge that joins it to the box.
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import net from 'node:net';
import path from 'node:path';
import { Client } from '../api/client.mjs';
import { outside } from '../api/run.mjs';
import { logger } from '../api/service.mjs';
import { Peer } from './acp.mjs';
import { BotsSide } from './bots.mjs';
import { BoxSide } from './box.mjs';
import { Bridge } from './bridge.mjs';
import { T3 } from './t3.mjs';

const { env } = process;
const log = logger('t3');
const run = env.SB_RUN_DIR || '/tmp/swarmbox';
const dir = path.join(env.SB_STATE_DIR || path.join(env.HOME, '.local', 'state', 'swarmbox'), 't3');
const socketPath = path.join(run, 't3', 'bridge.sock');
const name = 't3';
process.umask(0o077);
fs.mkdirSync(path.dirname(socketPath), { recursive: true, mode: 0o700 });
fs.mkdirSync(dir, { recursive: true, mode: 0o700 });

const answers = await new Promise((ok) => { const s = net.connect(socketPath, () => { s.destroy(); ok(true); }); s.on('error', () => ok(false)); });
if (answers) { log('another one is running'); process.exit(3); }

const bin = env.SWARMBOX_TEST_T3_BIN || execFileSync('swarmbox-addon', ['where', 't3', 't3'], { encoding: 'utf8' }).trim();
const t3 = new T3({ bin, dir, socketPath, port: Number(env.SWARMBOX_T3_PORT) || 3773, env: outside(env), log });
const box = new BoxSide({ socketPath: path.join(run, 'core', 'box.sock'), name, home: env.HOME, studio: `http://localhost:${Number(env.SWARMBOX_WEB_PORT) || 7681}`, log });
const bots = new BotsSide({ socketPath: path.join(run, 'bots', 'bots.sock'), name, log });
const bridge = new Bridge({ sides: [box, bots], t3, file: path.join(dir, 'bridge.json'), log });
bots.mine = bridge.memory.mine;
bots.on('owns', () => bridge.save());
box.known = bridge.memory.known;
box.on('learned', () => bridge.save());

t3.clear();
fs.writeFileSync(path.join(run, 't3', 'program'), bin); // prepare.sh of the addon looks whether it is the installed one
fs.rmSync(socketPath, { force: true });
const server = net.createServer((sock) => new Peer(sock, bridge, log));
const core = new Client({ socketPath: path.join(run, 'core', 'box.sock'), name });
let models = '';
for (const s of [box, bots]) {
  s.on('models', async () => {
    const now = JSON.stringify(bridge.models());
    if (now === models || !bridge.models().length) return;
    const first = !models;
    models = now;
    if (first || !bridge.tellModels()) t3.configure(createHash('sha256').update(now).digest('hex').slice(0, 12), box.worktrees);
    if (!first) return;
    await t3.welcome(env.HOME);
    t3.serve(); // T3 asks for the agents when it starts: it starts once they are known
    t3.follow((x) => bridge.named(x));
    log(`T3 Code on 127.0.0.1:${t3.port}`);
    core.ask('/v1/pages/actions', { action: 'share', target: 't3', args: {} }).catch((err) => log(`T3 Code has no address: ${err.message}`));
  });
}
server.listen(socketPath, () => { log(`listening on ${socketPath}`); box.start(); bots.start(); });

let stopping = false;
const leave = async ({ removed = false } = {}) => {
  if (stopping) return;
  stopping = true;
  bridge.close();
  box.stop();
  bots.stop();
  if (removed) await core.ask('/v1/previews/actions', { action: 'stop', target: String(t3.port), args: {} }).catch((err) => log(`its address is still shared: ${err.message}`));
  await t3.stop();
  fs.rmSync(socketPath, { force: true });
  process.exit(0);
};
for (const s of ['SIGTERM', 'SIGINT']) process.on(s, () => leave());
// the addon was removed: the supervisor runs this again, which then waits for the next install
setInterval(() => { if (!fs.existsSync(bin)) { log('T3 Code is not installed any more'); leave({ removed: true }); } }, Number(env.SWARMBOX_TEST_T3_LOOK_MS) || 10000);
process.on('unhandledRejection', (err) => log(`unhandled: ${(err && err.stack) || err}`));
