// The cockpit for its tests: its real modules, a terminal of the person that keeps what is written to it, and what a screen of that size would show of it.
// @xterm/headless is where the image has it (or SWARMBOX_TEST_COCKPIT_MODULES says): without it `cockpit` is null, and `skip` says why.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const CONTAINER = path.resolve(HERE, '../../../container');
const MODULES = [process.env.SWARMBOX_TEST_COCKPIT_MODULES, path.join(CONTAINER, 'cockpit/node_modules'), '/usr/local/share/swarmbox/cockpit/node_modules']
  .find((d) => d && fs.existsSync(path.join(d, '@xterm/headless')));
export const skip = MODULES ? false : '@xterm/headless is not installed';

/** A copy of the modules beside the packages they need: what { main, session, xterm } give. */
async function load() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'swarmbox-test-cockpit.'));
  process.on('exit', () => fs.rmSync(dir, { recursive: true, force: true }));
  for (const d of ['cockpit', 'api']) fs.cpSync(path.join(CONTAINER, d), path.join(dir, d), { recursive: true, filter: (f) => path.basename(f) !== 'node_modules' });
  fs.symlinkSync(fs.realpathSync(MODULES), path.join(dir, 'cockpit/node_modules'));
  const at = (f) => import(pathToFileURL(path.join(dir, 'cockpit', f)).href);
  const [main, session, words, xterm] = [await at('main.mjs'), await at('session.mjs'), await at('words.mjs'), await at('node_modules/@xterm/headless/lib-headless/xterm-headless.js')];
  return { ...main, ...await at('box.mjs'), ...await at('bot.mjs'), ...session, ...words, Terminal: (xterm.default || xterm).Terminal };
}
export const cockpit = MODULES ? await load() : null;

export const stdin = () => ({ on() {}, off() {}, resume() {} });
/** The terminal of the person. */
export const stdout = (columns, rows) => ({ bytes: '', writes: 0, columns, rows, write(s) { this.bytes += s; this.writes += 1; }, on() {}, off() {} });
export async function drawn(bytes, cols, rows) {
  const v = new cockpit.Terminal({ cols, rows, allowProposedApi: true });
  await new Promise((ok) => { v.write(bytes, ok); });
  return Array.from({ length: rows }, (_, y) => v.buffer.active.getLine(y).translateToString(true));
}

/** A terminal of the box, as its list says it. */
export const row = (tab, more = {}) => ({ session: `s_${tab}`, tab, kind: 'terminal', name: 'shell', title: null, dir: '~', cmd: 'bash', runs: false, agent: null, status: null, active: false, index: Number(tab.slice(1)), ...more });
const quiet = { state: 'idle', up: true, thread: 'default', steps: [], blocked: [], pending: null, bot: { id: 'ana', name: 'Ana', installed: true } };
export const panel = (more = {}) => ({ ...quiet, ...more });

/** A cockpit with nobody behind it: a test sets what it shows and calls render() itself. `asked`: what it asked of the box and of the bot. */
export function still(cols, rows, { terminals = [row('t1', { status: { state: 'idle' } }), row('t2', { title: 'claude', status: { state: 'working', progress: 40, msg: 'tests' } })], ...options } = {}) {
  const out = stdout(cols, rows);
  const asked = [];
  let shown = quiet;
  const does = (name) => async (...a) => { asked.push([name, ...a]); const no = c.refuses && c.refuses(name); if (no) throw Object.assign(new Error(no.message || 'no'), { code: no.code }); return {}; };
  const c = new cockpit.Cockpit({
    stdin: stdin(), stdout: out, box: { up: true, close: does('close'), answer: does('answer'), focus: does('focus'), choose: does('choose'), open: does('open'), attach: does('attach') },
    bots: { panel: () => shown, say: does('say'), stop: does('stop'), decide: does('decide') }, ...options,
  });
  c.scheduleRender = () => {};
  Object.assign(c, { terminals, active: 't1', asked, out, shows: (more) => { shown = panel(more); c.panel = shown; } });
  return c;
}
