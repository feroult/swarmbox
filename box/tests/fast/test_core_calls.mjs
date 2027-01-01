// What the core does with what a client asks of a session (container/core/core.mjs): what goes to the Chat engine or to the terminals, and what is refused
// before anything is done. Both are in memory.
// Run with: node --test tests/fast/test_core_calls.mjs
import { test } from 'node:test';
import { stateDirOf } from '../../container/core/core.mjs';
import { agentsIn, answering, ask, assert, doing, fakeTabs, fs, opening, path, say, serve, tempDir } from '../support/core/kit.mjs';
import { fakeChats } from '../support/core/chats.mjs';

const MODES = [{ id: 'careful', role: 'ask' }, { id: 'yolo', role: 'bypass' }];
async function world(t, { agents = [{ id: 'demo', modes: MODES }], worktree = '', env = {}, ...more } = {}) {
  const dir = fs.realpathSync(tempDir(t));
  const [tabs, chats] = [fakeTabs(), fakeChats(agents)];
  const program = path.join(dir, 'worktree');
  fs.writeFileSync(program, `#!/bin/sh\necho "$*" >> "$0.calls"\n${worktree}\n`, { mode: 0o755 });
  const C = await serve(t, dir, { tabs, chats, env: { SWARMBOX_AGENTS_CMD: agentsIn(dir), SWARMBOX_CORE_WORKTREE_CMD: program, ...env }, ...more });
  const { api } = C;
  return {
    ...C, dir, tabs, chats,
    look: async (chat) => { chats.told({ op: 'chat', chat }); await C.core.sessions.then(() => {}); return (await api.get('/v1/sessions')).sessions.find((s) => s.view === 'chat' && s.title === chat.title); },
    open: async (o) => (await api.post('/v1/sessions', opening({ view: 'terminal', ...o }))).session,
    code: async (id, what, body) => (await api.bad(what === 'settings' ? 'PATCH' : 'POST', `/v1/sessions/${id}${what === 'settings' ? '' : `/${what}`}`, body)).code,
    set: (id, more_) => api.good('PATCH', `/v1/sessions/${id}`, ask(more_)),
    posted: (what) => chats.posts.filter(([where]) => where.endsWith(`/${what}`)).map(([, body]) => body),
  };
}
const ends = (chats) => (body) => chats.chat({ title: body.title || '', labels: body.labels });

test('a chat is opened with what was asked and nothing more; what a chat cannot have is refused and opens nothing', async (t) => {
  const w = await world(t);
  w.chats.on.chats = ends(w.chats);
  await w.api.post('/v1/sessions', opening());
  await w.api.post('/v1/sessions', opening({ mode: 'yolo', model: 'm1', effort: 'high', title: 'Till', owner: { service: 'house', id: 'k' }, listed: false }));
  const [plain, full] = w.chats.posts.filter(([where]) => where === 'chats').map(([, b]) => b);
  assert.deepEqual([Object.keys(plain).sort(), plain.cwd], [['agent', 'context', 'cwd', 'labels'], w.home]);
  assert.deepEqual([full.mode, full.model, full.effort, full.title, full.title_source, full.owner, full.listed], ['yolo', 'm1', 'high', 'Till', 'user', { service: 'house', id: 'k' }, false]);
  const n = w.chats.posts.length;
  for (const more of [{ resume: 'last' }, { keep: false }, { view: 'terminal', effort: 'high' }]) assert.equal((await w.api.bad('POST', '/v1/sessions', opening(more))).code, 'unsupported', JSON.stringify(more));
  assert.equal(w.chats.posts.length, n);
});

test('a chat that was made when the core fell is found again by who asked for it, and no second one is made', async (t) => {
  const dir = fs.realpathSync(tempDir(t));
  const [tabs, chats] = [fakeTabs(), fakeChats()];
  const start = () => serve(t, dir, { tabs, chats, env: { SWARMBOX_AGENTS_CMD: agentsIn(dir) } });
  const one = await start();
  chats.chat({ labels: undefined });
  chats.chat({ labels: { 'swarmbox.session': `ses_${'0'.repeat(26)}` } });
  chats.on.chats = (b) => { chats.chat({ labels: b.labels, title: 'mine' }); one.kill(); return new Promise(() => {}); };
  const body = opening();
  await assert.rejects(one.api.post('/v1/sessions', body));
  const two = await start();
  const { session } = await two.api.post('/v1/sessions', body);
  assert.deepEqual([session.title, session.id, chats.list.length], ['mine', chats.list[2].labels['swarmbox.session'], 3]);
  for (const over of one.core.sessions.waiting.values()) over(null); // a process that fell waits for nothing
});

test('a chat is parked by a label once it rests: its name can change, and it is back when it is resumed or somebody writes in it', async (t) => {
  const w = await world(t);
  const chat = w.chats.chat({ title: 'Till', status: 'working' });
  const { id } = await w.look(chat);
  w.chats.on.labels = ({ labels }) => { Object.assign(chat.labels, labels); w.chats.told({ op: 'chat', chat }); return {}; };
  const act = async (action) => (await w.api.act(id, 'actions', doing(action))).session.state;
  for (const status of ['working', 'needs']) { await w.look(Object.assign(chat, { status, asks: status === 'needs' ? [{ id: 'q', title: 'May I?' }] : [] })); assert.equal(await w.code(id, 'actions', doing('park')), 'busy', status); }
  await w.look(Object.assign(chat, { status: 'idle', asks: [] }));
  assert.equal(await act('park'), 'parked');
  assert.deepEqual([(await w.api.session(id)).parked_for, await w.code(id, 'actions', doing('to_terminal')), await w.code(id, 'settings', ask({ effort: 'high' }))], ['settled', 'parked', 'parked']);
  await w.set(id, { title: 'Later' });
  assert.equal(await act('park'), 'parked');
  assert.deepEqual([w.posted('labels').filter((b) => 'swarmbox.parked' in b.labels).length, await act('resume'), await act('resume')], [1, 'idle', 'idle']);
  await act('park');
  const { session } = await w.api.act(id, 'messages', say('hello'));
  assert.deepEqual([session.state, session.parked_for, w.posted('prompt').map((b) => b.text)], ['idle', null, ['hello']]);
  await act('park');
  assert.equal((await w.look(Object.assign(chat, { status: 'working' }))).state, 'working', 'one that works is at work, whatever its label says');
});

test('a terminal goes on with its last conversation only in the mode of the box, and is no session of a service', async (t) => {
  const w = await world(t);
  await w.open({ resume: 'last', mode: 'yolo' });
  assert.ok(w.tabs.ran[0].includes('--resume'));
  for (const more of [{ resume: 'last', mode: 'careful' }, { owner: { service: 'house', id: 'k' } }, { listed: false }]) assert.equal((await w.api.bad('POST', '/v1/sessions', opening({ view: 'terminal', ...more }))).code, 'unsupported', JSON.stringify(more));
  assert.equal(w.tabs.rows.length, 1);
});

test('a session in a worktree of its own begins in the same folder of it; what the program says when it cannot is told', async (t) => {
  const w = await world(t, { worktree: 'case "$1 $4" in "create odd") echo "{\\"err\\": \\"not_a_repo\\", \\"msg\\": \\"no repository\\"}"; exit 1;; "create none") echo broken >&2; exit 1;; "create "*) echo "{\\"path\\": \\"$HOME/wt\\", \\"start_path\\": \\"$HOME/wt/api\\", \\"branch\\": \\"sb/x\\", \\"base\\": \\"main\\", \\"repo_root\\": \\"/r\\"}";; esac' });
  fs.mkdirSync(path.join(w.home, 'wt/api'), { recursive: true });
  const s = await w.open({ worktree: { base: null } });
  assert.deepEqual([s.folder.path, s.worktree.branch, w.tabs.ran[0][2]], ['wt/api', 'sb/x', path.join(w.home, 'wt/api')]);
  const no = async (base) => { const r = await w.api.call('POST', '/v1/sessions', opening({ view: 'terminal', worktree: { base } })); return [r.status, r.body.error.code]; };
  assert.deepEqual([await no('odd'), await no('none')], [[409, 'bad_request'], [500, 'worktree_failed']]);
  assert.equal(w.tabs.rows.length, 1);
});

test('a session opened in a worktree that is there is of that worktree, whoever made it, and in any other checkout of none', async (t) => {
  const w = await world(t, { worktree: '[ "$1" = inspect ] && cat "$2/said"' });
  const at = (name, said) => {
    const dir = path.join(w.home, name);
    fs.mkdirSync(dir);
    fs.writeFileSync(path.join(dir, '.git'), `gitdir: ${w.home}/shop/.git/worktrees/${name}\n`);
    fs.writeFileSync(path.join(dir, 'said'), JSON.stringify(said));
    return w.open({ folder: { root: 'home', path: name } });
  };
  const good = { is_worktree: true, managed: false, branch: 'sb/x', base: 'main', worktree_path: path.join(w.home, 'a') };
  assert.equal((await at('a', good)).worktree.branch, 'sb/x');
  for (const [name, more] of [['b', { is_worktree: false }], ['c', { branch: null }], ['d', { base: null }]]) assert.equal((await at(name, { ...good, ...more })).worktree, null, name);
});

test('an answer goes to the engine in its own words: an option by its label, what was written as it is', async (t) => {
  const w = await world(t);
  const chat = w.chats.chat({ status: 'needs', asks: [{ id: 'a1', at: 5, kind: 'question', questions: [{ id: 'color', options: [{ id: '1', label: 'blue' }, { id: '2', label: 'red' }] }, { id: 'why' }] }, { id: 'a2', at: 6, kind: 'permission', options: [] }] });
  const { id } = await w.look(chat);
  await w.api.act(id, 'answers', ask({ ask_id: 'a1.5', option: null, answers: { color: ['red', 'sand'], why: ['so'] }, note: 'soon' }));
  await w.api.act(id, 'answers', answering('a2.6', 'y'));
  assert.deepEqual(w.posted('answer'), [{ ask: 'a1', answers: { color: ['2', 'sand'], why: ['so'] }, text: 'soon' }, { ask: 'a2', option: 'y' }]);
  assert.equal(await w.code(id, 'answers', ask({ ask_id: 'a1.5', option: null, answers: { size: ['1'] }, note: null })), 'bad_request');
  assert.equal(await w.code(id, 'answers', ask({ ask_id: 'a2.6', option: null, answers: { size: ['1'] }, note: null })), 'bad_request', 'one that is no question has none');
  assert.equal(await w.code(id, 'answers', answering('a1.4', 'y')), 'already_answered', 'one of an earlier life of its agent');
  assert.equal(w.posted('answer').length, 2);
});

test('only what is given changes, and where: a chat by its engine, a terminal by its own words', async (t) => {
  const w = await world(t);
  const chat = w.chats.chat({ title: 'a' });
  const { id } = await w.look(chat);
  w.chats.posts.length = 0;
  await w.set(id, { title: 'Mine' });
  await w.set(id, { kept: true });
  await w.set(id, { effort: 'high' });
  assert.deepEqual(w.chats.posts, [['chats/c1/labels', { labels: { 'swarmbox.title': 'Mine', 'swarmbox.title_source': 'user' } }], ['chats/c1/effort', { effort: 'high' }]]);
  assert.deepEqual(w.tabs.ran, []);
  assert.equal(await w.code(id, 'settings', ask({ kept: false })), 'unsupported');
  Object.assign(chat, { labels: { 'swarmbox.title_source': 'user' } });
  await w.look(chat);
  assert.equal(await w.code(id, 'settings', ask({ title: 'Found', title_by: 'program' })), 'named_by_a_person');
  const s = await w.open();
  w.tabs.ran.length = 0;
  await w.set(s.id, { title: 'Till' });
  await w.set(s.id, { kept: true });
  assert.deepEqual(w.tabs.ran, [['rename', 't1', 'Till', '--source', 'user'], ['label', 't1', 'swarmbox.keep=']]);
  for (const k of ['mode', 'model', 'effort']) assert.equal(await w.code(s.id, 'settings', ask({ [k]: 'x' })), 'unsupported', k);
});

test('a parked session takes a name and whether it is kept, each by itself, and nothing for an agent that does not run', async (t) => {
  const w = await world(t);
  const s = await w.open({ title: 'Till' });
  await w.api.act(s.id, 'actions', doing('park'));
  for (const k of ['mode', 'model', 'effort']) assert.equal(await w.code(s.id, 'settings', ask({ [k]: 'x' })), 'parked', k);
  assert.deepEqual((({ title, kept }) => [title, kept])((await w.set(s.id, { kept: false })).session), ['Till', false]);
  assert.deepEqual((({ title, kept }) => [title, kept])((await w.set(s.id, { title: 'Later' })).session), ['Later', false]);
  await w.api.act(s.id, 'actions', doing('resume'));
  assert.ok(w.tabs.ran.at(-1).includes('swarmbox.keep=off'), 'what was said while it was parked');
});

test('a thing left running is stopped only by an agent that can, in its chat', async (t) => {
  const w = await world(t, { agents: [{ id: 'demo', can: { tasks: true } }, { id: 'plain' }] });
  const [a, b] = [await w.look(w.chats.chat({ title: 'a' })), await w.look(w.chats.chat({ title: 'b', agent: 'plain' }))];
  await w.api.act(a.id, 'actions', doing('stop_task', { task_id: 'x' }));
  assert.deepEqual(w.posted('task'), [{ task: 'x' }]);
  for (const s of [b, await w.open()]) assert.equal(await w.code(s.id, 'actions', doing('stop_task', { task_id: 'x' })), 'unsupported');
});

test('a chat is allowed or denied by an option of that kind; a question, and one that asks nothing, are not', async (t) => {
  const w = await world(t);
  const options = [{ id: 'y', role: 'allow' }, { id: 'n', role: 'deny' }];
  const chat = w.chats.chat();
  const { id } = await w.look(chat);
  const decide = (decision) => w.api.does('screens', 'answer', id, { decision });
  const no = async () => assert.equal((await w.api.refuses('screens', 'answer', id, { decision: 'allow' })).code, 'no_answer_keys');
  await no();
  await w.look(Object.assign(chat, { status: 'needs', asks: [{ id: 'q', at: 1, kind: 'question', options }] }));
  await no();
  await w.look(Object.assign(chat, { asks: [{ id: 'p', at: 1, kind: 'permission', options }] }));
  await decide('deny');
  assert.deepEqual(w.posted('answer'), [{ ask: 'p', option: 'n' }]);
});

test('a session, a page of them and a picture that are not there', async (t) => {
  const w = await world(t);
  for (const [what, body] of [['messages', say('x')], ['settings', ask({ title: 'x' })], ['actions', doing('close')]]) assert.equal(await w.code('ses_0000000000', what, body), 'not_found', what);
  for (const page of ['a', 'a~b', 'a~b~c', 'a~b~:1']) assert.equal((await w.api.bad('GET', `/v1/sessions?page=${encodeURIComponent(page)}`)).code, 'bad_request', page);
  const { id } = await w.look(w.chats.chat());
  const s = await w.open();
  const image = 'a'.repeat(16);
  w.chats.list[0].images = 1;
  const { get } = w.chats;
  let type = 'image/png';
  w.chats.get = async (where) => (where.includes('/images/') ? { type, raw: Buffer.from('png') } : get(where));
  const picture = (of, name) => w.api.call('GET', `/v1/sessions/${of}/images/${name}`, undefined, { raw: true }).then((r) => r.status);
  assert.deepEqual([await picture(id, image), await picture(s.id, image), await picture(id, 'a'.repeat(15)), await picture(id, 'A'.repeat(16))], [200, 404, 404, 404]);
  for (type of ['image/svg+xml', undefined]) assert.equal(await picture(id, image), 404, 'only a drawing that cannot do anything');
});

test('a full page of sessions with nothing after it says so', async (t) => {
  const w = await world(t);
  for (let i = 0; i < 200; i += 1) w.tabs.row({ created_ms: i + 1 });
  w.tabs.change();
  await w.core.sessions.then(() => {});
  const all = await w.api.get('/v1/sessions');
  assert.deepEqual([all.sessions.length, all.next], [200, null]);
});

test('where the core keeps its state: where the person says, when that is a whole path', () => {
  assert.deepEqual([{ HOME: '/h', XDG_STATE_HOME: '/s' }, { HOME: '/h', XDG_STATE_HOME: 's' }, { HOME: '/h' }, {}].map(stateDirOf), ['/s/swarmbox/core', '/h/.local/state/swarmbox/core', '/h/.local/state/swarmbox/core', '/.local/state/swarmbox/core']);
});
