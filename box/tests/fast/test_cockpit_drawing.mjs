// What the cockpit draws: where each part goes, how wide a text is, the terminal that follows the size of its pane, the words in both languages.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import * as A from '../../container/cockpit/ansi.mjs';
import { panelOf } from '../../container/cockpit/bot.mjs';
import { helpEntries } from '../../container/cockpit/keys.mjs';
import { LOCALES, TABLES, resolveLocale } from '../../container/cockpit/words.mjs';
import { cockpit, drawn, row, skip, still } from '../support/cockpit/kit.mjs';

const FAMILY = '\u{1F468}\u200d\u{1F469}\u200d\u{1F467}';
const of = (c) => c.layout().pane;
const terminal = (cols, rows, text = '') => { const t = new cockpit.Terminal({ cols, rows, scrollback: 2000, allowProposedApi: true }); return new Promise((ok) => { t.write(text, () => ok(t)); }); };
async function withPane(cols, options) {
  const c = still(cols, 30, options);
  c.sidebarPref = false;
  const resizes = [];
  const { innerW, h } = of(c);
  Object.assign(c, { xterm: await terminal(innerW, h), xtermCols: innerW, xtermRows: h, stream: { write() {}, resize: (w, r) => resizes.push([w, r]) } });
  return { c, resizes };
}

test('where each part goes, from the smallest screen to a large one', () => {
  const box = (b) => b && [b.x, b.w];
  for (const priority of ['sidebar', 'panel']) {
    const at = (w, h) => { const L = A.computeLayout(w, h, { sidebarOpen: true, panelOpen: true, priority }); return [box(L.sidebar), [L.pane.x, L.pane.w, L.pane.innerW, L.pane.h], box(L.panel)]; };
    assert.deepEqual(at(40, 12), [null, [0, 40, 40, 10], null]);
    assert.deepEqual(at(72, 20), [[0, 19], [20, 52, 50, 18], null], 'the panel does not fit: the list stays, whatever comes first');
    assert.deepEqual(at(80, 24), [[0, 19], [20, 33, 33, 22], [54, 26]]);
    assert.deepEqual(at(124, 40), [[0, 24], [25, 64, 62, 38], [90, 34]]);
    assert.deepEqual(at(200, 60), [[0, 25], [26, 137, 135, 58], [164, 36]]);
  }
  assert.deepEqual([A.computeLayout(30, 8).W, A.computeLayout(30, 8).H], [40, 12]);
});

test('how wide a text is: a letter with its accent is one, a drawing, a flag and a family are two', () => {
  const wide = { a: 1, 漢: 2, Ａ: 2, 'e\u0301': 1, [FAMILY]: 2, '\u{1F1E7}\u{1F1F7}': 2, '❤\ufe0f': 2, '❤': 1, '☀\ufe0f': 2, '\u{1F44D}\u{1F3FD}': 2, '\u{1F600}': 2, '\u0301': 0, 한: 2 };
  assert.deepEqual(Object.fromEntries(Object.keys(wide).map((s) => [s, A.visibleWidth(s)])), wide);
  const mixed = `Olá 漢字 ${FAMILY} \u{1F1E7}\u{1F1F7} ❤\ufe0f cafe\u0301 ok`;
  for (const w of [10, 17, 25, 40]) assert.equal(A.visibleWidth(A.buildRow(w, '', [{ text: mixed, style: '\x1b[1m' }])), w);
  assert.deepEqual([6, 7, 9].map((w) => A.clipText('漢字漢字漢字', w)), ['漢字…', '漢字漢…', '漢字漢字…']);
  assert.equal(A.clipText(`ab${FAMILY}${FAMILY}`, 5), `ab${FAMILY}…`);
  assert.deepEqual(A.wrapText(`漢字漢字漢字 ${FAMILY}${FAMILY} ok`, 6, 6), ['漢字漢', '字漢字', FAMILY + FAMILY, 'ok']);
});

test('a terminal is called by the name it was given, else by its folder, else by its program, and by its agent when the name does not say it', () => {
  const name = (more) => A.smartTabName(row('t1', more));
  assert.equal(name({ title: 'Fix the login', agent: 'codex' }), 'Fix the login [codex]');
  assert.equal(name({ name: 'claude-2', agent: 'claude' }), 'claude-2');
  assert.equal(name({ dir: '~/work/shop/' }), 'shop');
  assert.equal(name({ dir: '~', cmd: 'make', runs: true }), 'make');
  assert.equal(name({ name: 'shell-2' }), 'shell-2');
  assert.deepEqual([2, 0].map((background) => A.statusMeta({ status: { state: 'idle', background } }, {}).label), ['idle ⟳2', 'idle']);
});

test('the panel: what waits on the person, what the bot does, and the end of a turn for a moment', () => {
  const now = Date.parse('2026-12-29T10:00:00Z');
  const view = (thread, turn = {}) => ({
    bot: { id: 'ana', name: 'Ana', installed: true, state: 'idle' }, threads: [{ id: 'main', state: 'idle', turn_id: 'g1', queue: [], asks: [], ...thread }],
    turns: [{ id: 'g1', text: 'run them', command: null, state: 'done', steps: [], notes: [], reply: 'All pass.', problem: null, ended_at: '2026-12-29T09:59:55Z', ...turn }],
  });
  const state = (...a) => panelOf(view(...a), [], now).state;
  assert.deepEqual([state(), state({}, { ended_at: '2026-12-29T09:59:00Z' }), state({ state: 'working' }, { state: 'running', ended_at: null })], ['done', 'idle', 'working']);
  const ask = { id: 'a1', kind: 'approval', mode: 'countdown', text: 'push?', tab: 't2', deadline: '2026-12-29T10:00:30Z' };
  const sends = panelOf(view({ state: 'waiting', asks: [ask] }), [], now);
  assert.deepEqual([sends.state, sends.thread, sends.pending], ['sending', 'main', { id: 'a1', mode: 'veto', text: 'push?', tab: 't2', deadline: now / 1000 + 30 }]);
  assert.equal(state({ state: 'waiting', asks: [{ ...ask, mode: 'ask', deadline: null }] }), 'allow?');
  const steps = [{ action: { name: 'read_tab', args: { tab: 't2' } }, outcome: 'ok' }, { action: { name: 'run', args: { command: 'make' } }, outcome: 'failed' }];
  assert.deepEqual(panelOf(view({}, { steps })).steps, [{ kind: 'goal', text: 'run them' }, { kind: 'info', text: 'read tab t2' }, { kind: 'err', text: 'run make' }, { kind: 'ok', text: 'All pass.' }]);
  const nobody = panelOf(null, [row('t2', { title: 'Tests', status: { state: 'blocked', msg: 'Allow edit?' } })]);
  assert.deepEqual([nobody.up, nobody.state, nobody.blocked], [false, 'off', [{ session: 's_t2', tab: 't2', name: 'Tests', msg: 'Allow edit?' }]]);
});

test('the language is that of the box, else of the terminal; both tables say the same things', () => {
  assert.deepEqual([['pt-BR', { LANG: 'en_US.UTF-8' }], ['auto', { LANG: 'pt_BR.UTF-8' }], ['auto', { LC_ALL: 'C.UTF-8', LANG: 'pt_BR.UTF-8' }], ['auto', { LC_MESSAGES: 'pt_PT', LANG: 'en_US' }], ['auto', {}]].map((a) => resolveLocale(...a)),
    ['pt-BR', 'pt-BR', 'en-US', 'pt-BR', 'en-US']);
  const [en, pt] = LOCALES.map((l) => Object.fromEntries(Object.entries(TABLES[l]).sort().map(([k, v]) => [k, (v.match(/\{\w+\}/g) || []).sort()])));
  assert.deepEqual(pt, en);
});

test('every state in both languages asks for words that are there', { skip }, () => {
  const states = [{ up: false, state: 'off' }, { up: false, state: 'off', bot: { id: 'ana', name: 'Ana', installed: false } }, {}, { state: 'allow?', pending: { mode: 'approve', text: 'run', tab: 't1', deadline: Date.now() / 1000 + 30 } },
    { state: 'sending', pending: { mode: 'veto', text: '', tab: 't2', deadline: null } }, { steps: [{ kind: 'goal', text: 'x' }], blocked: [{ name: 'claude', session: 's_t2', msg: '' }] }];
  for (const locale of LOCALES) {
    cockpit.setLocale(locale);
    for (const s of states) for (const size of [[80, 24], [124, 40], [30, 8]]) {
      const c = still(...size);
      c.shows(s);
      for (const now of [{}, { prefixMode: true }, { prefixMode: false, focus: 'goal' }, { focus: 'terminal', scrollOffset: 3 }, { helpOpen: true }, { helpOpen: false, hcDown: true }]) { Object.assign(c, now, { prevRows: [] }); c.render(); }
    }
    for (const what of ['fail.attach', 'fail.shell', 'fail.new_tab', 'fail.close', 'fail.goal', 'fail.answer', 'fail.bot']) for (const code of ['unavailable', 'not_found', 'timeout', 'not_installed', 'bot_away', 'not_waiting', 'already_answered', 'no_answer_keys', 'odd']) cockpit.wordFailure(what, { code, message: 'x' });
  }
  cockpit.setLocale('en-US');
  assert.deepEqual([...cockpit.missingKeys], []);
});

test('a failure is a sentence, and one nobody knows keeps its end', { skip }, () => {
  cockpit.setBotName('Ana');
  const say = cockpit.wordFailure;
  assert.equal(say('fail.attach', { code: 'unavailable' }), 'Could not show this tab. The terminals are not reachable; the cockpit is reconnecting, try again in a moment.');
  assert.equal(say('fail.close', { code: 'not_found' }), 'Could not close the tab. That tab is gone; pick another one in the tab list.');
  const odd = say('fail.bot', new Error(`${'a strange thing went wrong in a deep place, '.repeat(4)}END`));
  assert.match(odd, /^Ana did not take it\. Error: ….{44}END$/);
});

test('the help has every key, in two columns when one is too tall, and says how many it could not show', { skip }, async () => {
  cockpit.setBotName(''); // the words of this file are those of another copy
  const at = async (cols, rows) => { const c = still(cols, rows); c.helpOpen = true; c.render(); return drawn(c.out.bytes, cols, rows); };
  const without = (rows) => helpEntries().filter(([, label]) => !rows.some((r) => r.includes(label)));
  assert.deepEqual(without(await at(124, 40)), []);
  const wide = await at(120, 20);
  assert.deepEqual([without(wide), wide.some((r) => r.includes('more:'))], [[], false]);
  assert.match((await at(80, 12)).join('\n'), /… 14 more: make the terminal taller/);
});

test('the footer, and a screen that is too small', { skip }, async () => {
  const c = still(200, 30);
  c.render();
  assert.equal((await drawn(c.out.bytes, 200, 30))[29].trim(), '^A prefix · ^A ? help · Alt+1-9 tab · Alt+N shell · Alt+B tabs · Alt+S bot · Alt+G goal · Alt+T theme · ^A d/q detach');
  c.prefixMode = true;
  c.render();
  assert.match((await drawn(c.out.bytes, 200, 30))[29], /X stop/);
  const s = still(30, 8);
  s.render();
  assert.deepEqual((await drawn(s.out.bytes, 30, 8)).filter((r) => r.trim()), ['    Needs 40×12, now 30×8']);
});

test('only what changed is written, and what is past the end of a line is blank', { skip }, async () => {
  const c = still(100, 20);
  Object.assign(c, { sidebarPref: false, panelPref: false, xterm: await terminal(20, 10, `${'x'.repeat(19)}Z`) }); // narrower than its pane
  c.render();
  assert.equal((await drawn(c.out.bytes, 100, 20))[1].trim(), `${'x'.repeat(19)}Z`);
  const n = c.out.writes;
  c.render();
  c.render();
  assert.equal(c.out.writes, n);
  await new Promise((ok) => { c.xterm.write('\r\n', ok); }); // only the cursor
  c.render();
  assert.equal(c.out.writes, n + 1);
});

test('the terminal takes the size of its pane when the panel opens by itself and when the goal box closes, once', { skip }, async () => {
  const { c, resizes } = await withPane(100);
  const before = of(c).innerW;
  c.shows({ pending: { id: 'x', mode: 'approve', text: 'rm', tab: '', deadline: null } });
  c.render();
  c.render();
  const after = of(c).innerW;
  assert.ok(after < before);
  assert.deepEqual([resizes, c.xterm.cols], [[[after, 28]], after]);
  c.shows();
  c.focus = 'goal';
  c.render();
  c.focus = 'terminal';
  c.render();
  assert.deepEqual([resizes.at(-1), c.xterm.cols], [[before, 28], before]);
});

test('a window being dragged: drawn at once, and the terminal gets its last size only', { skip }, async () => {
  const { c, resizes } = await withPane(100, { resizeDebounceMs: 10 });
  c.scheduleRender = () => c.render();
  for (let i = 0; i < 10; i += 1) { c.out.columns = 101 + i * 3; c._onResize(); }
  assert.deepEqual([c.out.writes > 0, resizes], [true, []]);
  while (!resizes.length) await new Promise((ok) => { setTimeout(ok, 5); });
  assert.deepEqual([resizes, c.xterm.cols], [[[of(c).innerW, 28]], of(c).innerW]);
});

test('the wheel: the history of a shell, arrows for a program on the whole screen, the mouse for one that asked for it', { skip }, async () => {
  const lines = Array.from({ length: 100 }, (_, i) => `line ${i}`).join('\r\n');
  const wheel = async (text) => {
    const c = still(120, 40);
    const writes = [];
    Object.assign(c, { xterm: await terminal(80, 20, text + lines), stream: { write: (b) => writes.push(Buffer.from(b).toString('latin1')) } });
    const P = of(c);
    for (const [b, x, y] of [[64, P.x + P.pad + 10, P.y + 5], [65, P.x + P.pad + 10, P.y + 5], [64, 1, 1]]) c._onStdin(Buffer.from(`\x1b[<${b};${x};${y}M`)); // up, down, and up outside the pane
    return [c.scrollOffset, writes];
  };
  assert.deepEqual(await wheel(''), [3, []]);
  assert.deepEqual(await wheel('\x1b[?1049h'), [0, ['\x1b[A'.repeat(3), '\x1b[B'.repeat(3)]]);
  assert.deepEqual((await wheel('\x1b[?1049h\x1b[?1h'))[1], ['\x1bOA'.repeat(3), '\x1bOB'.repeat(3)]);
  assert.deepEqual(await wheel('\x1b[?1049h\x1b[?1000h\x1b[?1006h'), [0, ['\x1b[<64;10;5M', '\x1b[<65;10;5M']]);
  assert.deepEqual((await wheel('\x1b[?1000h'))[1], [64, 65].map((b) => `\x1b[M${String.fromCharCode(32 + b, 33 + 9, 33 + 4)}`));
});

test('what is decided goes to who waits: the bot, then an agent in its terminal; a veto with nothing waiting stops what runs', { skip }, async () => {
  cockpit.setBotName('Ana');
  const c = still(100, 30);
  c.shows({ pending: { id: 'a1' }, blocked: [{ session: 's_t2', name: 'claude' }] });
  await c._decide('approve');
  c.shows({ blocked: [{ session: 's_t2', name: 'claude' }] });
  await c._decide('veto');
  assert.equal(c.toast, 'Denied claude');
  c.shows();
  await c._decide('veto');
  assert.deepEqual(c.asked, [['decide', 'a1', 'allow'], ['answer', 's_t2', 'deny'], ['stop', 'default']]);
  await c._decide('approve');
  assert.equal(c.toast, 'Ana did not take it. Nothing is waiting for a decision.');
  c.refuses = () => ({ code: 'unavailable' });
  c.shows({ bot: { id: 'ana', name: 'Ana', installed: false } });
  c.goalDraft = 'run the tests';
  await c._submitGoal();
  assert.equal(c.toast, 'The goal was not sent. Ana is not installed; swarmbox addon list says what is.');
  c.terminals = c.terminals.slice(0, 1);
  await c._closeActiveTab();
  assert.match(c.toast, /This is the last tab/);
});
