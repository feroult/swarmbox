// What `swarmbox-t3 WORD` does besides run and restart. `link`: T3 Code's own link that lets one device in, as JSON; the core asks for it (core/groups/pages.mjs).
import { execFileSync } from 'node:child_process';
import path from 'node:path';

const { env } = process;
const [word, url, ttl, ...more] = process.argv.slice(2);
if (word !== 'link' || !/^https?:\/\/[^/]+$/.test(url || '') || !/^\d+m$/.test(ttl || '') || more.length) {
  (word === '--help' ? process.stdout : process.stderr).write('usage: swarmbox-t3 link URL TTL\n  link      a link that opens T3 Code at URL in one device, for TTL (15m), as JSON. It is a password. People use: swarmbox t3 pair\n');
  process.exit(word === '--help' ? 0 : 2);
}
const stop = (words) => { process.stderr.write(`swarmbox-t3: ${words}\n`); process.exit(1); };
const run = (file, args, set = {}) => execFileSync(file, args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], env: { ...env, ...set } }).trim();
let bin = env.SWARMBOX_TEST_T3_BIN;
try { bin ||= run('swarmbox-addon', ['where', 't3', 't3']); } catch (_) { stop('T3 Code is not installed: swarmbox addon install t3'); }
try {
  const out = run(bin, ['auth', 'pairing', 'create', '--ttl', ttl, '--label', 'SwarmBox', '--base-url', url, '--json'], { T3CODE_HOME: path.join(env.SB_STATE_DIR, 't3', 'home'), SWARMBOX_T3_ITSELF: '1' });
  process.stdout.write(`${JSON.stringify({ link: JSON.parse(out).pairUrl })}\n`);
} catch (err) { stop(String(err.stderr || err.message).trim().split('\n').at(-1)); }
