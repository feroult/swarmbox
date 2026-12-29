// The cockpit on a pty of its own, its screen read as a person would see it (cockpit.sh runs it in the box).
//   node cockpit.mjs AGENT
import { execFileSync, spawn } from 'node:child_process';
import { assert, until } from '../support/core/kit.mjs';

const { default: xterm } = await import('/usr/local/share/swarmbox/cockpit/node_modules/@xterm/headless/lib-headless/xterm-headless.js');
const agent = process.argv[2];
const [cols, rows] = [140, 40];
const swarmbox = (...args) => JSON.parse(execFileSync('swarmbox', [...args, '--json'], { encoding: 'utf8' }));
const sessions = () => swarmbox('session', 'list').filter((s) => s.view === 'terminal');

function open() {
  const view = new xterm.Terminal({ cols, rows, allowProposedApi: true });
  const p = spawn('script', ['-qfec', `stty cols ${cols} rows ${rows}; exec swarmbox-attach`, '/dev/null'], { env: { ...process.env, TERM: 'xterm-256color', LANG: 'en_US.UTF-8' } });
  p.stdout.on('data', (d) => view.write(d));
  const ended = new Promise((ok) => { p.on('exit', ok); });
  const screen = () => Array.from({ length: rows }, (_, y) => view.buffer.active.getLine(y)?.translateToString(true) ?? '').join('\n');
  return { ended, screen, keys: (s) => p.stdin.write(s), shows: (what, ms = 20000) => until(() => (what instanceof RegExp ? what.test(screen()) : screen().includes(what)), `${what} on the screen`, ms) };
}

let failed = 0;
let c = open();
async function step(name, f) {
  const t = Date.now();
  try { await f(); console.log('PASS', name, `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.message).slice(0, 500), `${Date.now() - t} ms\n${c.screen()}`); }
}

await step('it opens on a shell of the box, and what is typed there runs', async () => {
  await c.shows('TERMINALS');
  await c.shows(/╰─ ❯/); // the prompt of the box
  c.keys('echo sum-$((40+2))\r');
  await c.shows('sum-42');
});
await step('a new shell is opened, and is in the list of the box', async () => {
  const before = sessions().length;
  c.keys('\x01cecho second-$((1+1))\r'); // nobody waits for the prompt
  await until(() => sessions().length === before + 1, 'one more session', 20000);
  await c.shows('second-2');
});
await step('a terminal opened by another program of the box is in the list, and is chosen by its number', async () => {
  swarmbox('session', 'open', '--title', 'From outside');
  await c.shows('From outside');
  c.keys('\x011');
  await c.shows('sum-42');
});
await step(`${agent} is opened as a program and answers what is typed`, async () => {
  swarmbox('session', 'open', '--agent', agent, '--title', 'The agent');
  await c.shows('The agent');
  const n = sessions().findIndex((s) => s.title === 'The agent') + 1;
  c.keys(`\x01${n}`);
  await until(() => sessions().find((s) => s.title === 'The agent')?.state === 'idle', 'the agent to be ready', 60000);
  c.keys('Reply with the word made of "pine" and "apple", in capitals, and nothing else.');
  await c.shows('nothing else.');
  c.keys('\r');
  await c.shows('PINEAPPLE', 90000);
});
await step('the core starts again: the cockpit comes back by itself', async () => {
  execFileSync('swarmbox-core', ['restart']);
  await c.shows('Reconnected to the terminals', 30000);
  c.keys('\x011');
  await c.shows('sum-42');
  c.keys('echo back-$((3+4))\r');
  await c.shows('back-7');
});
await step('the help, the theme, and the way out: the terminals stay', async () => {
  c.keys('\x01?');
  await c.shows('SwarmBox Terminal Cockpit · keys');
  c.keys(' ');
  const { length } = sessions();
  c.keys('\x01d');
  assert.equal(await c.ended, 0);
  assert.equal(sessions().length, length);
  c = open();
  await c.shows('From outside');
  c.keys('\x01d');
  await c.ended;
});
console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
