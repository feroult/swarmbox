// The screens as they change (box-v1, channel `screens`; container/core/screens.mjs) and what a list draws beside a session: what was asked and answered,
// its repository, a shell that loads its programs, who put it in front; how an agent is allowed or denied; the agents of the box. The terminals are in memory.
import { execFileSync } from 'node:child_process';
import test from 'node:test';
import { AUTHOR, agentsIn, ask, assert, fakeTabs, fs, opening, path, serve, sleep, tempDir, until } from '../support/core/kit.mjs';

const DEMO = {
  id: 'demo', label: 'Demo', installed: true, aliases: ['demo-code'], color: '#123456', reserved_prefixes: ['/'], answer: { allow: ['1'], deny: ['esc'] }, addon: 'demo', hooks: { icon: true },
  term: { copy_prompt_glyphs: '>', copy_gutter_glyphs: '|', image_paste: 'ctrl_v' }, reply: { format: 'claude-jsonl', dir: '.demo', dir_env: '' },
};
const PLAIN = { id: 'plain', label: 'Plain', installed: false, addon: 'plain', hooks: {}, answer: { allow: [], deny: [] } };

async function world(t, { agents = [DEMO, PLAIN], ...more } = {}) {
  const dir = fs.realpathSync(tempDir(t));
  const tabs = fakeTabs();
  for (const a of agents) a.dir = path.join(dir, 'addons', a.id, 'agent');
  const bin = agentsIn(dir, agents);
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
  fs.mkdirSync(DEMO.dir, { recursive: true });
  fs.writeFileSync(path.join(DEMO.dir, 'icon.svg'), '<svg viewBox="0 0 1 1"></svg>\n');
  const read = () => w.api.group('agents');
  const [demo, plain] = (await read()).agents;
  assert.deepEqual(demo, {
    id: 'demo', name: 'Demo', command: 'demo', aliases: ['demo-code'], color: '#123456', icon_svg: '<svg viewBox="0 0 1 1"></svg>', installed: true, coming: null, offered: true, reserved_prefixes: ['/'], answers: true,
    views: ['terminal'], modes: [], can: [], terminal: { copy_prompt_glyphs: '>', copy_gutter_glyphs: '|', image_paste: 'ctrl_v' },
  });
  assert.deepEqual([plain.offered, plain.coming, plain.answers, (await read()).default, (await read()).shells], [false, null, false, 'demo', ['bash', 'sh']]);
  fs.writeFileSync(path.join(w.dir, 'run/addons.json'), JSON.stringify({ addons: [{ name: 'plain', state: 'installing' }, { name: 'demo', state: 'failed' }] }));
  fs.writeFileSync(path.join(DEMO.dir, 'icon.svg'), '<svg onload="x()"></svg>');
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
