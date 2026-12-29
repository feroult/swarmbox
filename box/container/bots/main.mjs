#!/usr/bin/env node
// swarmbox-bots as a service of the box (docs/bots.md): `swarmbox-bots run` starts it, under the supervisor of entrypoint.sh.
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { checker } from '../api/schema.mjs';
import { Client } from '../api/client.mjs';
import { serve } from '../api/service.mjs';
import { createServer } from './api.mjs';
import { createBots, definitionsIn } from './bots.mjs';
import { createPower } from './power.mjs';

const { env } = process;
const runDir = env.SB_RUN_DIR || '/tmp/swarmbox';
await serve({
  name: 'bots',
  sock: path.join(runDir, 'bots', 'bots.sock'),
  crashAt: env.SWARMBOX_TEST_BOTS_CRASH,
  make({ log, crash }) {
    const bots = createBots({ env, log, crash, definitions: env.SWARMBOX_TEST_BOTS_DEFINITIONS ? definitionsIn(env.SWARMBOX_TEST_BOTS_DEFINITIONS, log) : null });
    const server = createServer(bots, { check: checker(path.join(path.dirname(fileURLToPath(import.meta.url)), 'contract')), log });
    const power = createPower({ core: new Client({ socketPath: path.join(runDir, 'core', 'box.sock'), name: 'bots', patienceMs: 0 }), bots: bots.needs, log });
    return { server, start() { bots.start(); power.start(); }, stop() { power.stop(); bots.stop(); }, about: () => `journal ${bots.journal.cursor()}, ${bots.bots.size} bots` };
  },
});
