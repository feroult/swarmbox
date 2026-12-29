// Everything that says whether the app is whole, but the run against a box (tests/e2e): the types of the contracts, the types of the code, the tests, and the
// bundle of each telephone and of the browser.   npm run check [-- --fast]   (--fast: without the bundles)
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

process.chdir(path.join(path.dirname(fileURLToPath(import.meta.url)), '..'));
const out = fs.mkdtempSync(path.join(os.tmpdir(), 'swarmbox-test-app-'));
const tests = fs.readdirSync('tests').filter((f) => f.endsWith('.test.mjs')).map((f) => path.join('tests', f));
const steps = [
  ['the types of the contracts', process.execPath, ['scripts/types.mjs', '--check']],
  ['the types of the code', 'npx', ['tsc', '-p', '.']],
  ['the tests', process.execPath, ['--test', '--test-timeout=60000', ...tests]],
  ...(process.argv.includes('--fast') ? [] : [['the bundles', 'npx', ['expo', 'export', '-p', 'ios', '-p', 'android', '-p', 'web', '--output-dir', out]]]),
];
let bad = 0;
for (const [name, cmd, args] of steps) {
  const from = Date.now();
  const r = spawnSync(cmd, args, { encoding: 'utf8', env: { ...process.env, CI: '1', EXPO_NO_TELEMETRY: '1' } });
  console.log(`${r.status === 0 ? 'ok  ' : 'FAIL'} ${name} ${((Date.now() - from) / 1000).toFixed(1)} s`);
  if (r.status !== 0) { bad += 1; console.log((r.stdout + r.stderr).slice(-6000)); }
}
fs.rmSync(out, { recursive: true, force: true });
process.exit(bad ? 1 : 0);
