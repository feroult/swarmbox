// The screens as they change (box-v1, channel `screens`; container/core/screens.mjs) and what a list draws beside a session: what was asked and answered,
// its repository, a shell that loads its programs, who put it in front; how an agent is allowed or denied; the agents of the box. The terminals are in memory.
import { execFileSync } from 'node:child_process';
import { describe, test } from 'node:test';
import { AUTHOR, agentsIn, ask, assert, fakeTabs, fs, opening, path, say, serve, sleep, tempDir, until } from '../support/core/kit.mjs';
import { uuidOf } from '../../container/api/ids.mjs';
import { Screens } from '../../container/core/screens.mjs';
import { fakeChats } from '../support/core/chats.mjs';

const DEMO = {
  id: 'demo', label: 'Demo', installed: true, aliases: ['demo-code'], color: '#123456', reserved_prefixes: ['/'], answer: { allow: ['1'], deny: ['esc'] }, addon: 'demo', hooks: { icon: true },
  term: { copy_prompt_glyphs: '>', copy_gutter_glyphs: '|', image_paste: 'ctrl_v' }, reply: { format: 'claude-jsonl', dir: '.demo', dir_env: '' },
};
const PLAIN = { id: 'plain', label: 'Plain', installed: false, addon: 'plain', hooks: {}, answer: { allow: [], deny: [] } };

async function world(t, { agents = [DEMO, PLAIN], ...more } = {}) {
  const dir = fs.realpathSync(tempDir(t));
  const tabs = fakeTabs();
  const bin = agentsIn(dir, agents.map((a) => ({ ...a, dir: path.join(dir, 'addons', a.id, 'agent') })));
  const start = () => serve(t, dir, { tabs, env: { SWARMBOX_AGENTS_CMD: bin }, ...more });
  const s = await start();
  return { ...s, dir, tabs, start, open: async (o = {}) => (await s.api.post('/v1/sessions', opening({ view: 'terminal', ...o }))).session };
}
async function follow(t, w) {
  const l = await w.api.listen();
  t.after(() => l.close());
  l.follow('screens', {}, 's');
  await l.until((h) => h.op === 'screens' && h.whole);
  /** The screens as this client keeps them. */
  l.kept = () => {
    let all = new Map();
    let front = null;
    for (const h of l.of('s')) {
      if (h.whole) all = new Map();
      for (const s of h.screens) all.set(s.tab, s);
      for (const tab of h.gone) all.delete(tab);
      front = h.front;
    }
    return { all, front };
  };
  l.sees = (tab, test_) => until(() => { const s = l.kept().all.get(tab); return s && test_(s) && s; }, `a screen of ${tab}: ${test_}`);
  return l;
}

describe('screens', { concurrency: 6 }, () => {
test('who follows gets all of them once, then only what changed and what is gone', async (t) => {
  const w = await world(t);
  const [a, b] = [await w.open({ title: 'Till' }), await w.open({ agent: null })];
  const l = await follow(t, w);
  const [ta, tb] = w.tabs.rows.map((r) => r.tab);
  assert.deepEqual([...l.kept().all.values()].map((s) => [s.session, s.title, s.agent, s.status]), [[a.id, 'Till', 'demo', null], [b.id, null, null, null]]);
  w.tabs.rows[0].since_ms = Date.parse('2026-12-29T10:00:00Z');
  w.tabs.set(ta, { state: 'blocked:permission', msg: 'Run it?', kind: 'permission', app: 'demo' });
  const s = await l.sees(ta, (x) => x.status);
  assert.deepEqual(s.status, { state: 'blocked', since: '2026-12-29T10:00:00.000Z', msg: 'Run it?', kind: 'permission', app: 'demo' });
  assert.deepEqual(l.of('s').at(-1).screens.map((x) => x.tab), [ta], 'only the one that changed');
  const n = l.of('s').length;
  w.tabs.change();
  await sleep(80);
  assert.equal(l.of('s').length, n, 'nothing new, nothing said');
  await w.api.act(b.id, 'actions', ask({ action: 'close' }));
  await until(() => !l.kept().all.has(tb));
  assert.deepEqual(l.of('s').at(-1).gone, [tb]);
  const late = await follow(t, w);
  assert.deepEqual([...late.kept().all.keys()], [ta]);
});

test('one is put in front by a client, who knows its own word, or by a program of the box, and an old word of the terminals does not undo it', async (t) => {
  const w = await world(t);
  await w.open();
  await w.open();
  const [ta, tb] = w.tabs.rows.map((r) => r.tab);
  const l = await follow(t, w);
  assert.deepEqual(l.kept().front, { tab: null, by: null });
  await w.api.does('screens', 'focus', tb, { by: 'page-1' });
  await until(() => l.kept().front.tab === tb);
  assert.deepEqual([l.kept().front.by, (await l.sees(tb, (s) => s.active)).tab, l.kept().all.get(ta).active], ['page-1', tb, false]);
  w.tabs.front = ta; // `swarmbox-tabs focus` typed by somebody
  w.tabs.change();
  await until(() => l.kept().front.tab === ta);
  assert.equal(l.kept().front.by, null);
  const { run } = w.tabs;
  w.tabs.run = async (args) => { if (args[0] === 'focus') w.tabs.change(); return run(args); }; // a list from before its file changed
  await w.api.does('screens', 'focus', tb, { by: 'page-2' });
  await until(() => l.kept().front.tab === tb);
  assert.ok(!l.of('s').slice(-1)[0].front.by || l.kept().front.by === 'page-2');
  assert.deepEqual((await w.api.group('screens')).front, { tab: tb, by: 'page-2' });
  assert.equal((await w.api.refuses('screens', 'focus', tb, { by: 'two\nlines' })).code, 'bad_request');
});

test('what was asked in a terminal is kept with its session, by whom, through a park and a restart of the core', async (t) => {
  const w = await world(t);
  const s = await w.open();
  const [{ tab }] = w.tabs.rows;
  w.tabs.set(tab, { state: 'idle', app: 'demo' });
  const { run } = w.tabs;
  w.tabs.run = async (args, stdin) => (args[0] === 'redact' ? { text: stdin.trim().replace('sk-1', '[secret]') } : run(args, stdin));
  const send = (text, author = AUTHOR) => w.api.act(s.id, 'messages', { ...ask({ content: { text, images: [] }, when: 'now' }), request: { ...ask().request, author } });
  await send('fix it with sk-1\r\n');
  await send('and then\nthat', { client: 'bots', device: null, actor: 'sysop' });
  await send('and then\nthat');
  const one = async (api) => (await api.group('screens')).screens.find((x) => x.session === s.id).asked;
  const last = await one(w.api);
  assert.deepEqual({ ...last, at: '' }, { text: 'and then\nthat', at: '', by: 'program', count: 2, item_id: null }, 'the same one at once is one message');
  assert.deepEqual((await w.api.group(`screens/asked?session=${s.id}`)).requests.map((r) => [r.text, r.by]), [['fix it with [secret]', 'person'], ['and then\nthat', 'program']]);
  w.stop();
  const again = await w.start();
  assert.deepEqual(await one(again.api), last);
  assert.deepEqual((await again.api.group('screens/asked?session=' + (await again.api.post('/v1/sessions', opening({ agent: null, view: 'terminal' }))).session.id)).requests, []);
});

test('a list shows the branch, the last answer and a shell that loads its programs as they change, with nobody telling it', async (t) => {
  const w = await world(t);
  const repo = path.join(w.home, 'shop');
  execFileSync('git', ['init', '-q', '-b', 'main', repo]);
  await w.open({ folder: { root: 'home', path: 'shop' } });
  const [row] = w.tabs.rows;
  row.dir = '~/shop';
  w.tabs.set(row.tab, { state: 'idle', app: 'demo' });
  w.core.screens.tickMs = 20;
  const l = await follow(t, w);
  assert.deepEqual((await l.sees(row.tab, (s) => s.repository)).repository, { root: repo, name: 'shop', branch: 'main', worktree: false });
  const file = path.join(w.home, '.demo/a.jsonl');
  fs.mkdirSync(path.join(w.dir, 'run/tabs'), { recursive: true });
  fs.mkdirSync(path.dirname(file));
  fs.writeFileSync(file, `${JSON.stringify({ type: 'assistant', timestamp: '2026-12-29T10:00:00Z', message: { content: 'All **done**, see [it](file:///x.md)' } })}\n`);
  fs.writeFileSync(path.join(w.dir, 'run/tabs', `${row.tab}.session.json`), JSON.stringify({ transcript_path: file }));
  row.created_ms += 1; // looked for at once: it is another terminal
  w.tabs.change();
  assert.deepEqual((await l.sees(row.tab, (s) => s.replied)).replied, { text: 'All done, see it', at: '2026-12-29T10:00:00.000Z' });
  assert.deepEqual((await w.api.group(`screens/links?session=${row.tab}`)).links, [{ label: 'it', target: 'file:///x.md' }]);
  fs.mkdirSync(path.join(w.dir, 'run/stack-loading'));
  const mark = path.join(w.dir, 'run/stack-loading', row.tab);
  fs.writeFileSync(mark, `shop\t${Math.floor(Date.now() / 1000) - 700}\n`);
  await sleep(60);
  assert.equal(l.kept().all.get(row.tab).loading, null, 'an old mark is of a shell that died');
  fs.writeFileSync(mark, `shop\t${Math.floor(Date.now() / 1000)}\n`);
  assert.equal((await l.sees(row.tab, (s) => s.loading)).loading.project, 'shop');
  fs.rmSync(mark);
  await l.sees(row.tab, (s) => !s.loading);
  w.tabs.set(row.tab, { state: 'working', app: 'demo' });
  assert.equal((await l.sees(row.tab, (s) => s.status.state === 'working')).replied, null, 'at work it has no last answer');
});

test('an agent is allowed or denied with the keys it names, and one that names none is answered where it asks', async (t) => {
  const w = await world(t, { agents: [DEMO, { ...PLAIN, installed: true }] });
  await w.open();
  await w.open({ agent: 'plain' });
  await w.open({ agent: null });
  const tabs = w.tabs.rows.map((r) => r.tab);
  w.tabs.ran.length = 0;
  await w.api.does('screens', 'answer', tabs[0], { decision: 'allow' });
  await w.api.does('screens', 'answer', tabs[0], { decision: 'deny' });
  assert.deepEqual(w.tabs.ran, [['send', tabs[0], '--input', '1'], ['send', tabs[0], '--input', '{Esc}']]);
  for (const tab of tabs.slice(1)) assert.equal((await w.api.refuses('screens', 'answer', tab, { decision: 'allow' })).code, 'no_answer_keys');
  assert.equal((await w.api.refuses('screens', 'answer', tabs[0], { decision: 'maybe' })).code, 'bad_request');
});

test('the agents of the box, with what the start still brings and only an icon that is a drawing', async (t) => {
  const w = await world(t);
  const demoDir = path.join(w.dir, 'addons/demo/agent');
  fs.mkdirSync(demoDir, { recursive: true });
  fs.writeFileSync(path.join(demoDir, 'icon.svg'), '<svg viewBox="0 0 1 1"></svg>\n');
  const read = () => w.api.group('agents');
  const [demo, plain] = (await read()).agents;
  assert.deepEqual(demo, {
    id: 'demo', name: 'Demo', command: 'demo', aliases: ['demo-code'], color: '#123456', icon_svg: '<svg viewBox="0 0 1 1"></svg>', installed: true, coming: null, offered: true, reserved_prefixes: ['/'], answers: true,
    views: ['terminal'], modes: [], can: [], terminal: { copy_prompt_glyphs: '>', copy_gutter_glyphs: '|', image_paste: 'ctrl_v' },
  });
  assert.deepEqual([plain.offered, plain.coming, plain.answers, (await read()).default, (await read()).shells], [false, null, false, 'demo', ['bash', 'sh']]);
  fs.writeFileSync(path.join(w.dir, 'run/addons.json'), JSON.stringify({ addons: [{ name: 'plain', state: 'installing' }, { name: 'demo', state: 'failed' }] }));
  fs.writeFileSync(path.join(demoDir, 'icon.svg'), '<svg onload="x()"></svg>');
  const after = (await read()).agents;
  assert.deepEqual(after.map((a) => [a.coming, a.offered, a.icon_svg]), [[null, true, ''], ['installing', true, '']]);
});

test('the word of the core that comes back late does not take the person from where they went meanwhile', async (t) => {
  const w = await world(t);
  await w.open();
  await w.open();
  const [a, b] = w.tabs.rows.map((r) => r.tab);
  const { front } = w.core;
  const both = [front.put(a, 'me'), front.put(b, 'me')];
  await Promise.all(both);
  assert.deepEqual(w.tabs.ran.filter((x) => x[0] === 'focus').map((x) => x[1]), [a, b], 'one at a time');
  assert.deepEqual(w.core.screens.front, { tab: b, by: 'me' });
  w.tabs.front = a; // a program of the box
  w.tabs.change();
  await until(() => w.core.screens.front.tab === a);
  assert.equal(w.core.screens.front.by, null);
});

test('a program puts a terminal in front that the person was just in, too quickly for the box to have seen', async (t) => {
  const w = await world(t);
  await w.open();
  await w.open();
  const [a, b] = w.tabs.rows.map((r) => r.tab);
  const { front } = w.core;
  await front.put(a, 'me');
  const { change } = w.tabs;
  w.tabs.change = () => {}; // b and a again, between two looks
  await front.put(b, 'me');
  await front.put(a, 'me');
  w.tabs.change = change;
  await sleep(3);
  w.tabs.front = b;
  w.tabs.change();
  await until(() => w.core.screens.front.tab === b);
  assert.equal(w.core.screens.front.by, null);
});

test('a word of the terminals from before the last one of the core is old, and one that the core could not write is nobody\'s', async (t) => {
  const w = await world(t);
  await w.open();
  await w.open();
  const [a, b] = w.tabs.rows.map((r) => r.tab);
  const { front, screens } = w.core;
  w.tabs.change = () => {}; // between two looks
  await front.put(a, 'me');
  const late = { ...await w.tabs.now(), at: 0 }; // it began before either
  await front.put(b, 'me');
  screens.sawTabs(late);
  assert.deepEqual(screens.front, { tab: b, by: 'me' });
  screens.sawTabs(await w.tabs.now());
  w.tabs.fails = new Error('no');
  await assert.rejects(front.put(a, 'me'), /no/);
  w.tabs.fails = null;
  await front.put(b, 'me');
  screens.sawTabs({ ...await w.tabs.now(), at: 0, front: a }); // a program put there the one that the core could not
  assert.deepEqual(screens.front, { tab: a, by: null });
});

test('a chat is a row as a terminal is: where it is, what it does, what was asked by whom and what it answered', async (t) => {
  const chats = fakeChats();
  const w = await world(t, { chats });
  const at = Date.parse('2026-12-29T10:00:00Z');
  await w.open();
  chats.on.chats = (body) => chats.chat({ labels: body.labels, cwd: path.join(w.home, 'shop'), created: at });
  const { session } = await w.api.post('/v1/sessions', opening({ folder: { root: 'home', path: '' } }));
  const c = { ...chats.list[0] };
  const tell = (more) => { chats.list[0] = { ...c, ...more }; chats.told({ op: 'chat', chat: chats.list[0] }); };
  const row = async (more) => { tell(more); await w.core.sessions.then(() => {}); return (await w.api.group('screens')).screens.find((s) => s.kind === 'chat'); };
  const fresh = await row({});
  assert.deepEqual([fresh.session, fresh.tab, fresh.label, fresh.dir, fresh.opened_at], [session.id, 'c1', '2:c1', '~/shop', '2026-12-29T10:00:00.000Z']);
  assert.deepEqual([fresh.status, fresh.title, fresh.title_source, fresh.worktree, fresh.asked, fresh.replied, fresh.runs], [{ state: 'idle', since: '2026-12-29T10:00:00.000Z', app: 'demo' }, null, null, null, null, null, false]);
  chats.on.messages = () => ({});
  const send = async (actor) => (await w.api.act(session.id, 'messages', { ...say('go'), request: { ...ask().request, author: { client: 'cli', device: null, actor } } })).message_id;
  const prompt = async (actor, n) => ({ id: uuidOf(await send(actor)), text: 'go', at, n });
  const mine = await prompt(null, 1);
  const done = await row({ prompt: mine, last: 'Done.', last_ms: at + 1000, tasks: 2, title: 'Till', labels: { ...c.labels, 'swarmbox.title_source': 'user', 'swarmbox.worktree': '/w', 'swarmbox.branch': 'b', 'swarmbox.base': 'main', 'swarmbox.repo': '/r' } });
  assert.deepEqual([done.asked, done.replied], [{ text: 'go', at: '2026-12-29T10:00:00.000Z', by: 'person', count: 1, item_id: mine.id }, { text: 'Done.', at: '2026-12-29T10:00:01.000Z' }]);
  assert.deepEqual([done.status, done.title, done.title_source, done.worktree], [{ state: 'done', since: '2026-12-29T10:00:01.000Z', app: 'demo', background: 2 }, 'Till', 'user', { path: '/w', branch: 'b', base: 'main', repo: '/r' }]);
  const works = await row({ prompt: await prompt('sysop', 2), status: 'working', since: at + 5000, last: 'Done.', tasks: 2 });
  assert.deepEqual([works.asked.by, works.replied, works.status], ['program', null, { state: 'working', since: '2026-12-29T10:00:05.000Z', app: 'demo' }]);
  const says = async (more) => { const { state, msg, kind } = (await row({ prompt: mine, ...more })).status; return [state, msg, kind]; };
  assert.deepEqual([
    await says({ status: 'needs', asks: [{ kind: 'permission', title: 'Run\nit?' }, { kind: 'question', questions: [] }] }), await says({ status: 'needs', asks: [{ kind: 'question', title: 'no', questions: [{ text: 'Which?' }, { text: 'And?' }] }] }), await says({ status: 'needs', asks: [{ kind: 'question', questions: [] }] }),
    await says({ status: 'error', error: 'no money' }), await says({ status: 'login', error: 'old' }),
  ], [['blocked', 'Run it?', 'permission'], ['blocked', 'Which?', 'question'], ['blocked', undefined, 'question'], ['error', 'no money', undefined], ['blocked', undefined, 'auth']]);
  tell({ place: 'terminal', status: 'terminal' });
  await w.core.sessions.then(() => {});
  assert.deepEqual((await w.api.group('screens')).screens.map((s) => s.kind), ['terminal'], 'one that went to a terminal is that terminal');
});

test('what was asked in a chat is the engine\'s to say, and who asked the core\'s', async (t) => {
  const chats = fakeChats();
  const w = await world(t, { chats });
  chats.on.chats = (body) => chats.chat({ labels: body.labels });
  chats.on.messages = () => ({});
  const { session } = await w.api.post('/v1/sessions', opening());
  const sent = async (actor) => uuidOf((await w.api.act(session.id, 'messages', { ...say('go'), request: { ...ask().request, author: { client: 'cli', device: null, actor } } })).message_id);
  const ids = [await sent(null), await sent('sysop'), 'from-before-the-core'];
  chats.list[0].prompts = ids.map((id, i) => ({ id, text: `t${i}`, at: 1e12 }));
  w.tabs.run = async (args, stdin) => ({ text: stdin.trim() });
  const { requests } = await w.api.group(`screens/asked?session=${session.id}`);
  assert.deepEqual(requests.map((r) => [r.text, r.by, r.item_id]), [['t0', 'person', ids[0]], ['t1', 'program', ids[1]], ['t2', 'person', ids[2]]]);
});

test('an agent has its chat as soon as the engine that was away answers', async (t) => {
  const chats = fakeChats();
  const w = await world(t, { chats });
  chats.fails = Object.assign(new Error('away'), { away: true });
  const views = async () => (await w.api.get('/v1')).agents.find((a) => a.id === 'demo').views;
  assert.deepEqual(await views(), ['terminal']);
  chats.fails = null;
  assert.deepEqual(await views(), ['chat', 'terminal']);
});

test('the chats come after the terminals, in the order they were made', async (t) => {
  const chats = fakeChats();
  for (let i = 0; i < 11; i += 1) chats.chat({ prompt: null });
  const w = await world(t, { chats });
  await w.open();
  for (const chat of [...chats.list].reverse()) chats.told({ op: 'chat', chat });
  await w.core.sessions.then(() => {});
  assert.deepEqual((await w.api.group('screens')).screens.map((s) => s.label), ['1:n1', ...Array.from({ length: 11 }, (_, i) => `${i + 2}:c${i + 1}`)]);
});

test('what a terminal says of itself is told only when it is something', async (t) => {
  const w = await world(t);
  await w.open();
  const [row] = w.tabs.rows;
  const told = async (status, more = {}) => { Object.assign(row, more); w.tabs.set(row.tab, status); await w.core.sessions.then(() => {}); return (await w.api.group('screens')).screens[0]; };
  assert.deepEqual((await told({ state: 'odd', background: 0, progress: 0 })).status, { state: 'idle', progress: 0 });
  assert.deepEqual((await told({ state: 'done', background: 1, progress: 'x' })).status, { state: 'done', background: 1 });
  assert.deepEqual([(await told({ state: 'idle' }, { size: [0, 24] })).size, (await told({ state: 'idle' }, { size: [80, 0] })).size, (await told({ state: 'idle' }, { size: null })).size, (await told({ state: 'idle' }, { size: [80, 24] })).size], [null, null, null, { cols: 80, rows: 24 }]);
  assert.deepEqual([(await told({ state: 'idle' }, { dir: w.home })).dir, (await told({ state: 'idle' }, { bare: true })).agent], [w.home, null]);
});

test('who comes back is told what changed and what went since, once each, or all of it when too much went', async (t) => {
  const dir = tempDir(t);
  const s = new Screens({ sessions: { byId: new Map(), byAddress: new Map() }, registry: { said: { agents: [] } }, asked: { list: () => [] }, author: () => null, home: dir, run: dir, env: {} });
  const rows = (n, from = 0) => Array.from({ length: n }, (_, i) => ({ tab: `t${from + i}`, name: 'n', dir: '~', created_ms: 1 }));
  const see = async (tabs) => { s.sawTabs({ at: 1, tabs }); await s.look(); return s.since(null).n; };
  const first = await see(rows(3));
  const [a, b, c] = rows(3);
  const second = await see([a, c]);
  await see([a, { ...b, name: 'again' }, c]);
  const now = await see([a, { ...b, name: 'again' }]);
  const brief = ({ whole, none, screens, gone }) => [Boolean(whole), Boolean(none), (screens || []).map((x) => x.tab), gone];
  assert.deepEqual([brief(s.since(first)), brief(s.since(second)), brief(s.since(now)), brief(s.since(null))], [[false, false, ['t1'], ['t2']], [false, false, ['t1'], ['t2']], [false, true, [], undefined], [true, false, ['t0', 't1'], []]]);
  await see(rows(1000, 10));
  const many = await see(rows(1000, 10));
  assert.equal(many, s.since(null).n, 'the same ones again are nothing new');
  await see([]);
  assert.deepEqual([s.since(first).whole, s.since(many).whole, s.since(s.n).none], [true, true, true]);
  const last = await see([a]);
  await see([]);
  assert.deepEqual(brief(s.since(last)), [false, false, [], ['t0']]);
});
});
