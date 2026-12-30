#!/usr/bin/env node
// The process that holds one agent in program mode: `node holder.mjs DIR` (what it does is in hold.mjs). It is one of its own so that the engine can
// stop, crash or be updated while the agent works.
import { spawn } from 'node:child_process';
import { hold } from './hold.mjs';

process.umask(0o077);
const { stop } = hold(process.argv[2], {
  spawn,
  env: process.env,
  pid: process.pid,
  termMs: Number(process.env.SWARMBOX_TEST_CHAT_TERM_MS || 400),
  killMs: Number(process.env.SWARMBOX_TEST_CHAT_KILL_MS || 3000),
  leave: () => setTimeout(() => process.exit(0), 100),
});
process.on('SIGHUP', () => {});
process.on('SIGTERM', stop);
process.on('SIGINT', stop);
