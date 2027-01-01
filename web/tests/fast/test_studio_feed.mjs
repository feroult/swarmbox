// What the Studio draws from (app/feed.js, app/box-rows.js): one picture put together from the core's API, again when something of it is new, and what a
// connection that ends leaves on the page. The box here is made of the examples of the contract.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { test } from 'node:test';

const _setTimeout = globalThis.setTimeout;
globalThis.setTimeout = (fn, ms, ...a) => { const timer = _setTimeout(fn, ms === 40 ? 2 : ms, ...a); if (ms > 100) timer.unref(); return timer; }; // no test waits for the longer ones

const { createFeed } = await import('../../app/feed.js');
const example = (kind, name) => JSON.parse(fs.readFileSync(new URL(`../../../contracts/box-v1/examples/${kind}/${name}.json`, import.meta.url)));
const working = example('screen', 'an-agent-at-work');
const chat = example('screen', 'a-chat-that-waits');
const session = (name, more) => ({ ...example('session', name), ...more });
const until = async (look, what) => { for (const end = Date.now() + 2000; ;) { const v = look(); if (v) return v; assert.ok(Date.now() < end, what); await new Promise((ok) => { setTimeout(ok, 3); }); } };

/** A page before a box: `box` is what the box has now, `tell` what it says on its channel, `seen` the pictures the page got. */
function world(t, { sessions = [], screens = [working] } = {}) {
  const box = {
    sessions, reads: [], broken: new Set(), kept: { revision: 'k1', value: null }, missing: new Set(),
    groups: {
      settings: { items: [{ id: 'chat.enabled', value: true }, { id: 'theme', value: 'nord' }, { id: 'worktrees.when', value: 'auto' }] },
      agents: { default: 'claude', shells: ['bash'], agents: [{ id: 'codex', name: 'Codex', offered: true, terminal: {}, views: ['terminal'] }, { id: 'claude', name: 'Claude Code', offered: true, terminal: {}, views: ['chat', 'terminal'] }, { id: 'grok', name: 'Grok', offered: false, terminal: {}, views: [] }] },
      worktrees: { worktrees: [] }, folders: { home: '/home/agent', recent: [] },
    },
  };
  const sockets = [];
  const open = (where) => { const ws = { where, readyState: 0, sent: [], send(s) { this.sent.push(JSON.parse(s)); }, close() { this.readyState = 3; if (this.onclose) this.onclose(); } }; sockets.push(ws); return ws; };
  const feed = createFeed({
    socket: open,
    async read(group, { view = '', query = {} } = {}) {
      box.reads.push([group, view, query.path].filter(Boolean).join(' '));
      if (box.broken.has(group)) throw new Error('it cannot be read');
      if (group === 'clients') return box.kept;
      if (group === 'repositories') return { repo_root: query.path, branch: 'main', job: null, reads: box.reads.length };
      if (group === 'files') { if (box.missing.has(query.path)) throw Object.assign(new Error('gone'), { data: { error: 'not_found' } }); return {}; }
      return box.groups[group];
    },
    async call(_m, url) { return { sessions: url.includes('page=') ? box.sessions.slice(1) : box.sessions.slice(0, 1), next: url.includes('page=') || box.sessions.length < 2 ? null : 'p 2' }; },
    async act(_g, _a, _t, { value }) { box.kept = { revision: `${box.kept.revision}+`, value }; return { result: { revision: box.kept.revision } }; },
  });
  const seen = [];
  const others = [];
  let tell;
  const connect = () => {
    const c = feed.open();
    const ws = sockets.filter((s) => s.where === '/box/v1/listen').at(-1);
    c.onmessage = (m) => { if (m.type === 'picture') seen.push(m); else if (m.type !== 'beat') others.push(m); };
    tell = (m) => ws.onmessage({ data: JSON.stringify(m) });
    ws.readyState = 1;
    ws.onopen();
    tell({ op: 'screens', whole: true, screens, gone: [], front: { tab: 't3', by: null } });
    return ws;
  };
  t.after(() => feed.stop());
  return { box, feed, seen, others, connect, tell: (m) => tell(m), event: (type, data, about = null) => tell({ op: 'events', cursor: 'e1', events: [{ type, session_id: about, data }] }), last: () => seen.at(-1), told: (n) => until(() => seen.length >= n, `picture ${n}`) };
}

test('one picture has all the page draws, once everything it needs was read', async (t) => {
  const parked = session('parked', { folder: { root: 'home', path: 'old' } });
  const cut = session('interrupted', { id: 'ses_cut', folder: { root: 'home', path: 'cut' } });
  const w = world(t, { sessions: [session('waiting-for-an-answer', { id: chat.session }), parked, cut], screens: [working, chat] });
  w.box.missing.add('/home/agent/old');
  w.connect();
  assert.equal(w.seen.length, 0);
  await w.told(1);
  await until(() => w.last().parked[1]?.missing_cwd, 'the folder of the parked one is gone');
  const p = w.last();
  assert.deepEqual([p.terminals.map((r) => [r.address, r.session, r.kind]), p.active, p.home, p.theme, p.worktree_prefs.mode],
    [[working, chat].sort((a, b) => a.index - b.index).map((s) => [s.tab, s.session, s.kind]), 't3', '/home/agent', 'nord', 'auto']);
  assert.deepEqual([p.parked.map((s) => [s.id, s.cwd, s.interrupted]), Object.keys(p.asks)], [[[cut.id, '/home/agent/cut', true], [parked.id, '/home/agent/old', false]], [chat.tab]]);
  assert.deepEqual([p.installed_agents.map((a) => [a.id, a.default]), p.registry.agents.length], [[['claude', true], ['codex', false]], 3]);
  await until(() => w.last().repo_statuses[working.repository.root], 'its repository');
});

test('a worktree made elsewhere is left only when something in it waits, and a parked session whose worktree was cleaned can wake', async (t) => {
  const parked = session('parked', { folder: { root: 'home', path: 'w/gone' }, worktree: { id: 'wt_9', branch: 'b', base: 'main' } });
  const w = world(t, { sessions: [parked] });
  w.box.missing.add('/home/agent/w/gone');
  const at = (n, more) => ({ worktree: `wt_${n}`, path: `/home/agent/else/${n}`, branch: n, repo_root: '/home/agent/shop', outside: true, ...more });
  w.box.groups.worktrees = { worktrees: [at('idle', { empty: true }), at('work', { empty: false })] };
  w.connect();
  await w.told(1);
  await until(() => w.last().worktrees.length, 'the worktrees');
  await new Promise((ok) => { setTimeout(ok, 30); });
  assert.deepEqual([w.last().worktrees.map((x) => x.branch), w.last().parked[0].missing_cwd], [['work'], false]);
});

test('worktrees that cannot be read hide nothing of what is open', async (t) => {
  const w = world(t);
  w.box.broken.add('worktrees');
  w.connect();
  await w.told(1);
  assert.deepEqual(w.last().terminals.map((r) => r.address), [working.tab]);
});

test('what the box says is new makes another picture, and the same again makes none', async (t) => {
  const mine = session('idle-after-a-turn', { id: working.session, revision: 5 });
  const w = world(t, { sessions: [mine] });
  w.connect();
  await until(() => w.last()?.repo_statuses[working.repository.root], 'the first ones');
  const n = w.seen.length;
  w.event('session.changed', { session: { ...mine, revision: 4, stuck_since: '2026-12-28T22:00:00Z' } }, mine.id); // older than what the page has
  w.tell({ op: 'screens', whole: false, screens: [working], gone: [], front: { tab: 't3', by: null } });
  await new Promise((ok) => { setTimeout(ok, 12); });
  assert.equal(w.seen.length, n);
  w.event('session.changed', { session: { ...mine, revision: 6, stuck_since: '2026-12-28T22:00:00Z' } }, mine.id);
  await until(() => w.last().stuck[working.tab], 'it is stuck');
  w.box.groups.settings = { items: [{ id: 'chat.enabled', value: true }, { id: 'theme', value: 'rose-pine' }] };
  w.event('group.changed', { group: 'settings' });
  await until(() => w.last().theme === 'rose-pine', 'the theme');
  w.tell({ op: 'screens', whole: false, screens: [], gone: [working.tab], front: { tab: null, by: null } });
  await until(() => !w.last().terminals.length, 'its tab went');
});

test('the Chat turned off takes its tabs out of the list, and not their sessions', async (t) => {
  const w = world(t, { screens: [working, chat] });
  w.box.groups.settings = { items: [{ id: 'chat.enabled', value: false }] };
  w.connect();
  await w.told(1);
  assert.deepEqual([w.last().chat, w.last().terminals.map((r) => r.address), w.feed.facts.screens.has(chat.tab)], [false, [working.tab], true]);
});

test('what somebody asked to be shown goes to the page as it comes', async (t) => {
  const w = world(t);
  w.connect();
  await w.told(1);
  w.event('show.asked', { what: 'url', target: 'https://example.com/' });
  w.event('show.asked', { what: 'file', target: '/home/agent/a.md' });
  assert.deepEqual(w.others.map((m) => [m.type, m.url || m.path]), [['open_url', 'https://example.com/'], ['open_file', '/home/agent/a.md']]);
});

test('a connection that comes back gets a picture at once, with what changed meanwhile', async (t) => {
  const w = world(t);
  const ws = w.connect();
  await w.told(1);
  ws.close();
  w.box.groups.settings = { items: [{ id: 'chat.enabled', value: true }, { id: 'theme', value: 'tokyo-night' }] };
  const n = w.seen.length;
  w.connect();
  await w.told(n + 1);
  await until(() => w.last().theme === 'tokyo-night', 'the new theme');
});

test('a worktree with nobody in it shows as left, but not while its tab is closing', async (t) => {
  const w = world(t);
  w.box.groups.worktrees = { worktrees: [{ worktree: 'wt_1', path: '/home/agent/w/one', branch: 'sb/one', repo_root: '/home/agent/shop' }] };
  w.connect();
  await until(() => w.last()?.worktrees.length === 1, 'it is left');
  let end;
  const closing = w.feed.closing('/home/agent/w/one', () => new Promise((ok) => { end = ok; }));
  w.event('group.changed', { group: 'worktrees' });
  await until(() => !w.last().worktrees.length, 'it is being closed');
  w.box.groups.worktrees = { worktrees: [] };
  end();
  await closing;
  await new Promise((ok) => { setTimeout(ok, 12); });
  assert.deepEqual(w.seen.slice(-1)[0].worktrees, []);
});
