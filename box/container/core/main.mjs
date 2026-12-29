#!/usr/bin/env node
// swarmbox-core as a service of the box (docs/core.md): `swarmbox-core run` starts it, under the supervisor of entrypoint.sh.
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { checker } from '../api/schema.mjs';
import { serve } from '../api/service.mjs';
import { createServer } from './api.mjs';
import { createCore } from './core.mjs';

const { env } = process;
await serve({
  name: 'core',
  sock: path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'core', 'box.sock'),
  crashAt: env.SWARMBOX_TEST_CORE_CRASH,
  make({ log, crash }) {
    const limit = Number(env.SWARMBOX_TEST_CORE_JOURNAL) || undefined;
    const check = checker(path.join(path.dirname(fileURLToPath(import.meta.url)), 'contract'));
    const core = createCore({ env, log, crash, check, ...(limit ? { journal: { limit } } : {}) });
    const server = createServer(core, { check, log });
    return { server, start: () => core.start(), stop: () => core.stop(), about: () => `journal ${core.journal.cursor()}, ${core.sessions.byId.size} sessions` };
  },
});
