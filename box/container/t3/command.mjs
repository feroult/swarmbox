// What `swarmbox-t3 WORD` does besides run and restart. `pair`: the address of T3 Code with a link that lets one device in.
import { execFileSync } from 'node:child_process';
import path from 'node:path';
import { Client } from '../api/client.mjs';

const TTL = '15m';
const { env } = process;
const [word, ...more] = process.argv.slice(2);
if (word !== 'pair' || more.length) {
  (word === '--help' ? process.stdout : process.stderr).write('usage: swarmbox-t3 pair\n  pair      a link that opens T3 Code in one browser or phone, for 15 minutes. It is a password: do not share it\n');
  process.exit(word === '--help' ? 0 : 2);
}
const stop = (words) => { process.stderr.write(`swarmbox-t3: ${words}\n`); process.exit(1); };
const run = (file, args, more = {}) => execFileSync(file, args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], env: { ...env, ...more } }).trim();
let bin = env.SWARMBOX_TEST_T3_BIN;
try { bin ||= run('swarmbox-addon', ['where', 't3', 't3']); } catch (_) { stop('T3 Code is not installed: swarmbox-addon install t3'); }
const port = env.SWARMBOX_T3_PORT || '3773';
try {
  const core = new Client({ socketPath: path.join(env.SB_RUN_DIR || '/tmp/swarmbox', 'core', 'box.sock'), name: 't3' });
  const { urls } = (await core.ask('/v1/previews/actions', { action: 'share', target: port, args: { name: 't3' } })).result;
  const url = [...urls.public, ...urls.local][0].replace(/\/$/, '');
  const out = JSON.parse(run(bin, ['auth', 'pairing', 'create', '--ttl', TTL, '--label', 'SwarmBox', '--base-url', url, '--json'], { T3CODE_HOME: path.join(env.SB_STATE_DIR, 't3', 'home') }));
  process.stdout.write(`${out.pairUrl}\n`);
  process.stderr.write(`For one device, until ${TTL.replace('m', ' minutes')} from now. It is a password: do not share it. After that the address is ${url}\n`);
} catch (err) { stop(`T3 Code did not answer: ${String(err.stderr || err.message).trim().split('\n').at(-1)}`); }
