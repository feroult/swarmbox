// What `swarmbox-t3 WORD` does besides run and restart, for the core (core/groups/pages.mjs), as JSON. `link`: T3 Code's own link that lets one device in.
// `connect`: T3's own way from another machine (connect.mjs).
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { connection } from './connect.mjs';

const USAGE = `usage: swarmbox-t3 link URL TTL | connect start|status|off
  link      a link that opens T3 Code at URL in one device, for TTL (15m), as JSON. It is a password. People use: swarmbox t3 pair
  connect   T3 Connect: begin the sign-in, how it is, turn it off, as JSON. People use: swarmbox t3 connect
`;
const { env } = process;
const [word, ...args] = process.argv.slice(2);
const right = { link: args.length === 2 && /^https?:\/\/[^/]+$/.test(args[0]) && /^\d+m$/.test(args[1]), connect: args.length === 1 && ['start', 'status', 'off'].includes(args[0]) };
if (!Object.hasOwn(right, word || '') || !right[word]) {
  (word === '--help' ? process.stdout : process.stderr).write(USAGE);
  process.exit(word === '--help' ? 0 : 2);
}
const stop = (words) => { process.stderr.write(`swarmbox-t3: ${words}\n`); process.exit(1); };
const run = (file, argv, set = {}) => execFileSync(file, argv, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], env: { ...env, ...set } }).trim();
let bin = env.SWARMBOX_TEST_T3_BIN;
try { bin ||= run('swarmbox-addon', ['where', 't3', 't3']); } catch (_) { stop('T3 Code is not installed: swarmbox addon install t3'); }
try {
  let said;
  if (word === 'connect') said = await connection({ env, bin })[args[0]]();
  else said = { link: JSON.parse(run(bin, ['auth', 'pairing', 'create', '--ttl', args[1], '--label', 'SwarmBox', '--base-url', args[0], '--json'], { T3CODE_HOME: path.join(env.SB_STATE_DIR, 't3', 'home'), SWARMBOX_T3_ITSELF: '1' })).pairUrl };
  process.stdout.write(`${JSON.stringify(said)}\n`);
} catch (err) { stop(String(err.stderr || err.message).trim().split('\n').at(-1)); }
