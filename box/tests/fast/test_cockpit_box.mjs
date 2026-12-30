// The cockpit on the real core and the real bots service, with the multiplexer in memory: what a person sees and does from their terminal.
import { describe, test } from 'node:test';
import { agentsIn, assert, fakeTabs, fs, path, serve, tempDir, until } from '../support/core/kit.mjs';
import { definition, engine, serve as serveBots } from '../support/bots/kit.mjs';
import { fakeWire } from '../support/core/terminals.mjs';
import { cockpit, drawn, skip, stdin, stdout } from '../support/cockpit/kit.mjs';

async function world(t, { shells = 2, cols = 100, bots = null, patienceMs, ...more } = {}) {
  const dir = tempDir(t);
  const tabs = fakeTabs();
  const wire = fakeWire(Object.fromEntries([1, 2, 3, 4].map((n) => [`t${n}`, [80, 24]])));
  for (let i = 0; i < shells; i += 1) tabs.row({ name: `shell-${i + 1}`, dir: `~/p${i + 1}` });
  const E = bots && await engine(dir);
  if (E) t.after(E.close);
  const options = { tabs, wire, env: { SWARMBOX_AGENTS_CMD: agentsIn(dir) }, ...more };
  const w = { dir, tabs, wire, E, core: await serve(t, dir, options) };
  if (E) w.bots = await serveBots(t, E, bots);
  const door = path.join(dir, 'core.sock'); // the core of the box, whichever runs
  const link = () => { fs.rmSync(door, { force: true }); fs.symlinkSync(w.core.sock, door); };
  link();
  w.again = async () => { w.core = await serve(t, dir, options); link(); };
  const out = stdout(cols, 30);
  const c = new cockpit.Cockpit({
    againMs: 50, patienceMs, stdin: stdin(), stdout: out, env: { LANG: 'en_US.UTF-8' }, box: new cockpit.Box({ socketPath: door, retryMs: 20 }), bots: new cockpit.BotLink({ socketPath: E ? w.bots.sock : path.join(dir, 'none.sock'), retryMs: 20 }),
  });
  t.after(() => c.shutdown(null));
  await c.start();
  w.screen = async () => (await drawn(out.bytes, cols, 30)).join('\n');
  w.shows = (what) => until(async () => (await w.screen()).includes(what), `"${what}" on the screen`);
  w.keys = (s) => c._onStdin(Buffer.from(s, 'latin1'));
  w.stream = () => wire.attached.filter((s) => !s.closed).at(-1);
  w.drawn = async (tab) => { await until(() => c.stream && !c.stream.refusing && c.attached === tab && w.stream()?.tab === tab, `${tab} drawn`); return w.stream(); };
  return Object.assign(w, { c, out });
}

describe('cockpit', { concurrency: 6 }, () => {
test('the terminal in front is drawn in the size of its pane; another is chosen, and the box is told', { skip }, async (t) => {
  const w = await world(t);
  const s = await w.drawn('t1');
  const { innerW, h } = w.c.layout().pane;
  assert.deepEqual([s.cols, s.rows], [innerW, h]);
  s.onData(Buffer.from('hello from the shell'));
  await w.shows('hello from the shell');
  w.keys('ls\r');
  await until(() => s.wrote.join('') === 'ls\r', 'the keys');
  w.keys('\x012');
  await w.drawn('t2');
  assert.equal(s.closed, true);
  await until(() => w.tabs.front === 't2', 'the box to know who is in front');
  w.keys('\x1bb'); // the list closes: the terminal gets its room
  await until(() => w.stream().cols === w.c.layout().pane.innerW, 'the new size');
  assert.ok(w.stream().cols > innerW);
});

test('a page that types in the same terminal gives it its size: what is drawn here follows', { skip }, async (t) => {
  const w = await world(t);
  await w.drawn('t1');
  const id = w.c.terminals[0].session;
  const { connect } = await import('../../container/api/ws.mjs');
  const page = await connect(w.core.sock, `/v1/sessions/${id}/terminal?cols=60&rows=20&client=page&mode=active`, { bytes: true });
  t.after(() => page.close());
  await until(() => w.c.xterm.cols === 60 && w.c.xterm.rows === 20, 'the size of the page');
  w.keys('x');
  await until(() => w.c.xterm.cols === w.c.xtermCols, 'its own size back');
});

test('a box with no terminal gets a shell; one more, an agent, and the last one stays', { skip }, async (t) => {
  const w = await world(t, { shells: 0 });
  await w.drawn('t1');
  w.keys('\x01C');
  await w.drawn('t2');
  const { sessions } = await w.core.api.get('/v1/sessions');
  assert.deepEqual(sessions.map((s) => s.agent).sort(), ['demo', null].sort());
  assert.match(w.c.toast, /^Opened /);
  w.keys('\x01x');
  await w.drawn('t1');
  assert.match(w.c.toast, /^Closed /);
  w.keys('\x01x');
  assert.match(w.c.toast, /last tab/);
  assert.equal(w.tabs.rows.length, 1);
});

test('what is typed right after a terminal is chosen or opened is for that one, whole', { skip }, async (t) => {
  const w = await world(t);
  w.keys('early '); // before the first one is here
  const first = await w.drawn('t1');
  await until(() => first.wrote.join('') === 'early ', 'what was typed first');
  w.keys('\x012');
  w.keys('for two');
  const second = await w.drawn('t2');
  await until(() => second.wrote.join('') === 'for two', 'the keys of the second');
  w.keys('\x01c');
  w.keys('ls');
  w.keys('\r');
  const third = await w.drawn('t3');
  await until(() => third.wrote.join('') === 'ls\r', 'the keys of the new one');
  assert.deepEqual([first.wrote.join(''), second.wrote.join('')], ['early ', 'for two']);
});

test('the core falls: a bar says so, what is typed is refused with one word, and it is all back by itself', { skip }, async (t) => {
  const w = await world(t, { patienceMs: 300 });
  await w.drawn('t1');
  const said = [];
  const { setToast } = w.c;
  w.c.setToast = function heard(m, ...a) { said.push(m); return setToast.call(this, m, ...a); };
  w.core.kill();
  await w.shows('Reconnecting to the terminals…');
  w.keys('l');
  w.keys('s');
  w.keys('\x012'); // chosen while it is away
  await w.shows('The box does not answer. Ctrl+A d leaves;');
  await w.again();
  await w.drawn('t2');
  assert.equal(said.filter((m) => m.startsWith('Not sent')).length, 1);
  assert.ok(said.includes('Reconnected to the terminals'));
  assert.equal(w.stream().wrote.join(''), '');
});

test('a stream that breaks alone is taken again', { skip }, async (t) => {
  const w = await world(t);
  const s = await w.drawn('t1');
  s.onClose({ reason: 'away' });
  await until(() => w.wire.attached.length > 1 && w.c.stream && !w.c.stream.refusing, 'another stream', 5000);
  assert.equal(w.stream().tab, 't1');
});

test('a program of the box puts a terminal in front: the person goes there, unless they are typing here; a page moves only itself', { skip }, async (t) => {
  const w = await world(t);
  await w.drawn('t1');
  const [one, two] = w.c.terminals.map((x) => x.session);
  await w.core.api.does('screens', 'focus', two, { by: 'a-page' });
  await until(() => w.c.box.front.tab === 't2', 'the news');
  assert.equal(w.c.active, 't1');
  await w.core.api.does('screens', 'focus', one, {});
  await until(() => w.c.box.front.tab === 't1', 'the news');
  await w.core.api.does('screens', 'focus', two, {});
  await w.drawn('t2');
  w.keys('a');
  await w.core.api.does('screens', 'focus', one, {});
  await until(() => w.c.box.front.tab === 't1', 'the news');
  assert.equal(w.c.active, 't2');
});

test('an address and a file that a program asks to open are on the clipboard and a press away', { skip }, async (t) => {
  const w = await world(t);
  assert.equal((await w.core.api.does('show', 'url', 'https://login.example/x?code=1')).result.seen_by, 1);
  await w.shows('Open login.example/x (copied');
  assert.ok(w.out.bytes.includes(`\x1b]52;c;${Buffer.from('https://login.example/x?code=1').toString('base64')}\x07`));
  fs.writeFileSync(path.join(w.core.home, 'report.md'), 'x');
  await w.core.api.does('show', 'file', '~/report.md');
  await w.shows('A file for you: ');
});
});

// the language and the name of the bot are of the whole process: these two run alone
test('the theme and the language are those of the box, changed here or elsewhere', { skip }, async (t) => {
  const w = await world(t, { cols: 200 });
  await w.shows('Catppuccin');
  w.keys('\x1bt');
  await until(async () => (await w.core.api.group('settings')).items.find((i) => i.id === 'theme').value === 'purple-glow', 'the choice in the box');
  const { revision } = await w.core.api.group('settings');
  await w.core.api.does('settings', 'set', null, { revision, values: { theme: 'nord', 'language.people': 'pt-BR' } });
  await w.shows('Nord');
  await w.shows('TERMINAIS');
});

test('the panel is that of the main bot, whatever it is called: a goal, what it waits for, and the end', { skip }, async (t) => {
  const w = await world(t, { cols: 160, bots: { definitions: [definition('sysop', 'Bia', { blocks: ['conversation', 'approvals'] })] } });
  await w.shows('Ready for goals.');
  await w.shows('BIA');
  w.keys('\x01g');
  w.keys('run the tests');
  w.keys('\r');
  const g = await until(() => w.E.asked.find((q) => q.op === 'goal'), 'the goal');
  assert.equal(g.text, 'run the tests');
  const [{ id }] = [...w.E.goals.values()];
  w.E.begin(id);
  w.E.asks(id);
  await w.shows('ALLOW?');
  w.keys('\x01a');
  const said = await until(() => w.E.asked.find((q) => q.op !== 'goal'), 'the answer');
  assert.match(JSON.stringify(said), /allow|approve/);
});
