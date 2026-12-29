#!/usr/bin/env node
// swarmbox-bots as a service of the box (docs/bots.md): `swarmbox-bots run` starts it, under the supervisor of entrypoint.sh.
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { checker } from '../api/schema.mjs';
import { serve } from '../api/service.mjs';
import { createServer } from './api.mjs';
import { createBots, definitionsIn } from './bots.mjs';

const { env } = process;
await serve({
  name: 'bots',
  sock: path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'bots', 'bots.sock'),
  crashAt: env.SWARMBOX_TEST_BOTS_CRASH,
  make({ log, crash }) {
    const bots = createBots({ env, log, crash, definitions: env.SWARMBOX_TEST_BOTS_DEFINITIONS ? definitionsIn(env.SWARMBOX_TEST_BOTS_DEFINITIONS, log) : null });
    const server = createServer(bots, { check: checker(path.join(path.dirname(fileURLToPath(import.meta.url)), 'contract')), log });
    return { server, start: () => bots.start(), stop: () => bots.stop(), about: () => `journal ${bots.journal.cursor()}, ${bots.bots.size} bots` };
  },
});
