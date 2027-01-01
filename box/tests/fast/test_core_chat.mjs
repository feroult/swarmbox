// swarmbox-core with the real Chat engine and a fake agent, by box-v1 only: what a client can do with a conversation, and what it is told.
import { after, describe, test } from 'node:test';
import { answering, ask, assert, doing, fakeTabs, fold, fs, opening, say, serve, tempDir, until } from '../support/core/kit.mjs';
import { engine } from '../support/core/engine.mjs';
import { Chats } from '../../container/core/chats.mjs';

process.env.SWARMBOX_TEST_CHATS_BACKOFF_MS = '15';
const ends = [];
const dir = tempDir({ after: (f) => ends.push(f) });
const E = await engine(dir);
const tabs = fakeTabs();
const C = await serve({ after: (f) => ends.unshift(f) }, dir, { env: E.env, tabs, awayMs: 120 });
const { api } = C;
ends.unshift(E.end);
after(async () => { for (const f of ends) await f(); });

const cursor = async () => (await api.get('/v1/sessions')).cursor;
const since = async (c, id) => (await api.get(`/v1/events?after=${c}`)).events.filter((e) => e.session_id === id);
const types = (l) => l.map((e) => e.type.slice(8)).filter((x) => x !== 'changed');
const idle = (id) => until(async () => { const s = await api.session(id); return s.state === 'idle' && s; }, 'the end of the turn');
const turning = (c, id) => until(async () => (await since(c, id)).some((e) => e.type === 'session.turn_started'), 'the turn');
const open = async (more) => { const { session } = await api.post('/v1/sessions', opening({ mode: 'default', ...more })); await until(async () => (await api.session(session.id)).state !== 'starting', 'the agent'); return session; };

describe('chat sessions', { concurrency: process.env.SWARMBOX_RUNNER_PARALLEL ? 2 : 4 }, () => {
test('hello says what the box is, what it serves and its agents', async () => {
  const h = await api.get('/v1');
  assert.deepEqual([h.draft, h.box.name, Object.keys(h.capabilities).slice(0, 4)], [true, 'swarmbox-test-core', ['events', 'sessions', 'conversations', 'jobs']]);
  assert.ok(['box', 'settings', 'usage'].every((k) => h.capabilities[k]), 'the administration is told too');
  assert.deepEqual(h.agents.map((a) => [a.id, a.installed, a.views, a.modes.map((m) => m.role)]), [['demo', true, ['chat', 'terminal'], ['ask', 'bypass']], ['plain', false, ['terminal'], []]]);
  assert.equal((await api.get('/v1')).box.id, h.box.id);
});

test('a conversation read once is let go: nobody follows it any more', async (t) => {
  const chats = new Chats({ runDir: `${dir}/run` });
  const { stream } = chats;
  let followed = 0;
  chats.stream = (where, ...a) => { const off = stream.call(chats, where, ...a); if (!/^chats\/.*\/stream/.test(where)) return off; followed += 1; return () => { followed -= 1; off(); }; };
  const other = await serve(t, tempDir(t), { env: E.env, tabs: fakeTabs(), chats, lingerMs: 150 });
  const { session } = await other.api.post('/v1/sessions', opening({ mode: 'default' }));
  assert.equal((await other.api.get(`/v1/sessions/${session.id}/conversation`)).session_id, session.id);
  assert.equal(followed, 1);
  await until(() => followed === 0, 'the end of its stream');
});

test('a closed chat that is resumed is the same session with its conversation, and goes on; one nobody kept is not found', async () => {
  const s = await open({ title: 'To come back', message: { text: 'remember me', images: [] } });
  await idle(s.id);
  const closed = (await api.act(s.id, 'actions', doing('close'))).session;
  await until(async () => (await api.bad('GET', `/v1/sessions/${s.id}`)).code === 'not_found', 'the end');
  const c = await cursor();
  const { session: back } = await api.act(s.id, 'actions', doing('resume'));
  const same = ({ id, title, state, created_at: at, opened_by: by }) => [id, title, state, at, by];
  assert.deepEqual([same(back), back.revision > closed.revision], [same({ ...s, state: 'idle' }), true]);
  assert.deepEqual(types(await since(c, s.id)), ['opened'], 'what was told before is not told again');
  await api.act(s.id, 'messages', say('and now'));
  await until(async () => /and now/.test((await api.session(s.id)).last_reply || ''), 'the answer');
  assert.deepEqual((await api.get(`/v1/sessions/${s.id}/conversation`)).items.filter((i) => i.type === 'user').map((i) => i.text), ['remember me', 'and now']);
  assert.equal((await api.bad('POST', `/v1/sessions/ses_${'0'.repeat(26)}/actions`, doing('resume'))).code, 'not_found');
});

test('a chat whose worktree was removed has it again with the next message, parked, closed or not', async (t) => {
  const at = `${tempDir(t)}/wt`;
  const make = () => { fs.mkdirSync(at); fs.writeFileSync(`${at}/.git`, 'gitdir: /r/.git/worktrees/wt'); };
  const cmd = `${tempDir(t)}/wt.sh`;
  fs.writeFileSync(cmd, `#!/bin/sh\necho "$@" >> ${cmd}.asked\ncase $1 in inspect) echo '{"is_worktree": true, "branch": "b", "base": "main", "worktree_path": "${at}", "repo_root": "/r"}';; restore) mkdir -p ${at}; echo '{"ok": true}';; esac\n`, { mode: 0o755 });
  make();
  const w = await serve(t, tempDir(t), { env: { ...E.env, SWARMBOX_CORE_WORKTREE_CMD: cmd }, tabs: fakeTabs() });
  const { session: s } = await w.api.post('/v1/sessions', opening({ mode: 'default', folder: { root: 'box', path: at.slice(1) }, message: { text: 'one', images: [] } }));
  const says = (what) => until(async () => { const x = await w.api.session(s.id); return x.state === 'idle' && what.test(x.last_reply || ''); }, `${what}`);
  await says(/one/);
  const gone = async (...first) => { for (const a of first) await w.api.act(s.id, 'actions', doing(a)); if (first.includes('close')) await until(async () => (await w.api.bad('GET', `/v1/sessions/${s.id}`)).code === 'not_found', 'the end'); fs.rmSync(at, { recursive: true }); };
  await gone();
  await w.api.act(s.id, 'messages', say('two'));
  await says(/two/);
  await gone('park');
  await w.api.act(s.id, 'messages', say('three'));
  await says(/three/);
  await gone('close');
  assert.equal((await w.api.act(s.id, 'actions', doing('resume'))).session.worktree.branch, 'b');
  assert.deepEqual(fs.readFileSync(`${cmd}.asked`, 'utf8').trim().split('\n').filter((l) => l.startsWith('restore')), Array(3).fill(`restore ${at} --repo /r --branch b --base main`));
});

test('a session opened with a message: its answer, its events with who asked, its last words', async () => {
  const c = await cursor();
  const body = opening({ title: 'The api', message: { text: 'hello there', images: [] } });
  const r = await api.post('/v1/sessions', body);
  assert.deepEqual([r.repeated, r.session.title, r.session.opened_by, r.session.folder, r.session.view], [false, 'The api', body.request.author, { root: 'home', path: '' }, 'chat']);
  const s = await idle(r.session.id);
  assert.match(s.last_reply, /You said: hello there/);
  const told = await since(c, s.id);
  assert.deepEqual(types(told), ['opened', 'turn_started', 'turn_ended']);
  assert.equal(told[0].request_id, body.request.id);
  const began = told.find((e) => e.type === 'session.turn_started');
  assert.deepEqual([began.data.message, began.request_id], [r.message_id, body.request.id]);
  assert.equal(told.at(-1).data.session.revision, s.revision);
  assert.deepEqual(told.map((e) => e.data.session.revision), told.map((_, i) => i + 1));
  const talk = await api.get(`/v1/sessions/${s.id}/conversation`);
  assert.deepEqual([talk.items[0].by, talk.items[0].message_id, talk.items[0].text], [body.request.author, r.message_id, 'hello there']);
});

test('the same request again gets the first answer, and another one under its name is refused', async () => {
  const s = await open();
  const body = say('only once');
  const [a, b] = await Promise.all([api.act(s.id, 'messages', body), api.act(s.id, 'messages', body)]);
  assert.deepEqual([a.repeated, b.repeated, a.message_id], [false, true, b.message_id]);
  await idle(s.id);
  assert.deepEqual({ ...await api.act(s.id, 'messages', body), repeated: false }, a);
  assert.equal(E.heard().filter((l) => l === 'only once').length, 1);
  assert.equal((await api.bad('POST', `/v1/sessions/${s.id}/messages`, { ...body, when: 'idle' })).code, 'request_reused');
});

test('a refused request may be asked again under its name', async () => {
  const s = await open();
  await api.act(s.id, 'messages', say('ask'));
  await until(async () => (await api.session(s.id)).state === 'waiting', 'the request');
  const body = say('not now', { when: 'if_idle' });
  assert.deepEqual(await api.bad('POST', `/v1/sessions/${s.id}/messages`, body), { code: 'busy', message: 'it is working: stop it or wait', retryable: true, request_id: body.request.id });
  const { asks: [a] } = await api.get(`/v1/sessions/${s.id}/conversation`);
  await api.act(s.id, 'answers', answering(a.id, 'y'));
  await idle(s.id);
  assert.equal((await api.act(s.id, 'messages', body)).repeated, false);
  await idle(s.id);
});

test('an answer goes to the agent once, and the events say who gave it', async () => {
  const s = await open();
  const c = await cursor();
  await api.act(s.id, 'messages', say('ask'));
  const waits = await until(async () => { const x = await api.session(s.id); return x.state === 'waiting' && x; }, 'the request');
  assert.equal(waits.asks, 1);
  const { asks: [a] } = await api.get(`/v1/sessions/${s.id}/conversation`);
  assert.deepEqual([a.kind, a.command, a.options.map((o) => o.role)], ['permission', 'make it', ['allow', 'deny']]);
  assert.equal((await api.bad('POST', `/v1/sessions/${s.id}/answers`, answering(a.id, 'maybe'))).code, 'bad_request');
  const body = answering(a.id, 'y');
  await api.act(s.id, 'answers', body);
  assert.equal((await api.bad('POST', `/v1/sessions/${s.id}/answers`, answering(a.id, 'n'))).code, 'already_answered');
  await idle(s.id);
  const told = await since(c, s.id);
  assert.deepEqual(types(told), ['turn_started', 'waiting', 'answered', 'turn_ended']);
  const answered = told.find((e) => e.type === 'session.answered');
  assert.deepEqual([answered.data.ask_id, answered.data.by, answered.request_id], [a.id, body.request.author, body.request.id]);
});

test('a question is answered by the words of an option', async () => {
  const s = await open();
  await api.act(s.id, 'messages', say('form'));
  const a = await until(async () => (await api.get(`/v1/sessions/${s.id}/conversation`)).asks[0], 'the question');
  assert.deepEqual(a.questions, [{ id: 'color', text: 'Which color?', many: false, free: true, options: [{ label: 'blue', about: null, preview: null }, { label: 'green', about: null, preview: null }] }]);
  assert.equal((await api.bad('POST', `/v1/sessions/${s.id}/answers`, ask({ ask_id: a.id, option: null, answers: { size: ['1'] }, note: null }))).code, 'bad_request');
  await api.act(s.id, 'answers', ask({ ask_id: a.id, option: null, answers: { color: ['green'] }, note: null }));
  assert.match((await idle(s.id)).last_reply, /"color":"green"/);
});

test('stop ends the turn as stopped; a message for later waits for the end, and can be taken back', async () => {
  const s = await open();
  const c = await cursor();
  await api.act(s.id, 'messages', say('slower'));
  await turning(c, s.id);
  const [later, never] = [await api.act(s.id, 'messages', say('later one', { when: 'idle' })), await api.act(s.id, 'messages', say('never', { when: 'idle' }))];
  const { queue } = await api.get(`/v1/sessions/${s.id}/conversation`);
  assert.deepEqual(queue.map((q) => [q.message_id, q.text, q.by.client]), [[later.message_id, 'later one', 'cli'], [never.message_id, 'never', 'cli']]);
  await api.act(s.id, 'actions', doing('unqueue', { message_id: never.message_id }));
  await api.act(s.id, 'actions', doing('unqueue', { message_id: later.message_id }));
  await api.act(s.id, 'messages', say('the later one', { when: 'idle' }));
  assert.ok(!E.heard().includes('the later one'));
  const stop = doing('stop');
  await api.act(s.id, 'actions', stop);
  const ended = await until(async () => (await since(c, s.id)).find((e) => e.type === 'session.turn_ended'), 'the end');
  assert.deepEqual([ended.data.outcome, ended.request_id], ['stopped', stop.request.id]);
  assert.ok(!E.heard().includes('never'));
});

test('a thing it left running is stopped by its name, and only where its agent can', async () => {
  const s = await open();
  await api.act(s.id, 'messages', say('hello'));
  await idle(s.id);
  await api.act(s.id, 'actions', doing('stop_task', { task_id: 'b1' }));
  assert.equal(fs.readFileSync(`${dir}/agent/stopped.txt`, 'utf8'), 'b1\n');
  assert.equal((await api.bad('POST', `/v1/sessions/${s.id}/actions`, doing('stop_task'))).code, 'bad_request');
});

test('who follows a conversation ends with the same as who asks for it whole', async () => {
  const s = await open();
  const ws = await api.listen();
  ws.talk(s.id);
  await ws.until((h) => h.op === 'conversation', 'the conversation');
  await api.act(s.id, 'messages', say('tour'));
  await idle(s.id);
  const whole = await api.get(`/v1/sessions/${s.id}/conversation`);
  const mine = await until(() => { const f = fold(ws.of('c')); return f.n === Number(whole.cursor.split(':')[1]) && f; }, 'the last change');
  assert.deepEqual([mine.items, mine.asks, mine.queue, mine.live], [whole.items, whole.asks, whole.queue, whole.live]);
  assert.deepEqual([...new Set(whole.items.map((i) => i.type))].sort(), ['plan', 'text', 'thought', 'tool', 'user']);
  const edit = whole.items.find((i) => i.kind === 'edit');
  assert.deepEqual(edit.diffs[0].file, { root: 'session', path: 'src/api.py' });
  assert.ok(ws.of('c').some((h) => h.op === 'changes' && h.changes.some((x) => x.op === 'append')), 'the text came in pieces');
  // going on from a number brings only what came after it
  const again = await api.listen();
  again.talk(s.id, whole.cursor);
  await again.until((h) => h.op === 'listening');
  await api.act(s.id, 'messages', say('one more'));
  await idle(s.id);
  await again.until((h) => h.op === 'changes');
  assert.ok(!again.heard.some((h) => h.op === 'conversation'));
  const before = await api.get(`/v1/sessions/${s.id}/conversation?before=${encodeURIComponent(whole.items[3].id)}`);
  assert.deepEqual(before.items, whole.items.slice(0, 3));
  ws.close(); again.close();
});

test('title, model and mode change, and only what was given', async () => {
  const s = await open();
  const c = await cursor();
  const body = ask({ title: 'New name' });
  assert.equal((await api.good('PATCH', `/v1/sessions/${s.id}`, body)).session.title, 'New name');
  assert.equal((await since(c, s.id)).find((e) => e.data.session.title === 'New name').request_id, body.request.id);
  await until(async () => (await api.get(`/v1/sessions/${s.id}/conversation`)).live.models.length, 'the settings of the agent');
  await api.good('PATCH', `/v1/sessions/${s.id}`, ask({ model: 'm2', mode: 'edits' }));
  const { live } = await until(async () => { const x = await api.get(`/v1/sessions/${s.id}/conversation`); return x.live.mode === 'edits' && x.live.model === 'm2' && x; }, 'the mode and the model');
  assert.deepEqual(live.models.map((m) => m.id), ['m1', 'm2']);
  assert.equal((await api.bad('PATCH', `/v1/sessions/${s.id}`, ask({ mode: 'fly' }))).code, 'bad_request');
});

test('a picture is sent, named by its hash and fetched', async () => {
  const s = await open();
  const png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
  await api.act(s.id, 'messages', ask({ content: { text: '', images: [{ mime: 'image/png', data: png }] }, when: 'now' }));
  await idle(s.id);
  const [image] = (await api.get(`/v1/sessions/${s.id}/conversation`)).items[0].images;
  const got = await api.call('GET', `/v1/sessions/${s.id}/images/${image.id}`, undefined, { raw: true });
  assert.deepEqual([got.type, got.body.toString('base64')], ['image/png', png]);
  assert.equal((await api.bad('GET', `/v1/sessions/${s.id}/images/${'0'.repeat(16)}`)).code, 'not_found');
});

test('a closed session is gone from the list, with an event, for who listened to it too', async () => {
  const s = await open();
  const c = await cursor();
  const ws = await api.listen();
  ws.talk(s.id);
  await ws.until((h) => h.op === 'conversation');
  const body = doing('close');
  assert.equal((await api.act(s.id, 'actions', body)).session.state, 'closed');
  assert.equal((await api.act(s.id, 'actions', body)).repeated, true);
  assert.equal((await api.bad('GET', `/v1/sessions/${s.id}`)).code, 'not_found');
  const [e] = await since(c, s.id);
  assert.deepEqual([e.type, e.request_id, e.data.session.state], ['session.closed', body.request.id, 'closed']);
  assert.equal((await ws.until((h) => h.op === 'refused')).error.code, 'not_found');
  ws.close();
});

test('to the terminal and back it is one session', async () => {
  const s = await open();
  await api.act(s.id, 'messages', say('first'));
  await idle(s.id);
  assert.deepEqual((({ view, state }) => [view, state])((await api.act(s.id, 'actions', doing('to_terminal'))).session), ['terminal', 'starting']);
  assert.equal((await api.bad('PATCH', `/v1/sessions/${s.id}`, ask({ model: 'm1' }))).code, 'unsupported');
  assert.equal((await api.get(`/v1/sessions/${s.id}/conversation`)).items[0].text, 'first');
  assert.equal((await api.act(s.id, 'actions', doing('to_chat'))).session.view, 'chat');
  await api.act(s.id, 'messages', say('second'));
  assert.match((await idle(s.id)).last_reply, /second/);
});

test('what cannot be done is refused in the words of the contract', async () => {
  const s = await open();
  const post = (b) => api.bad('POST', '/v1/sessions', b);
  assert.equal((await post(opening({ agent: 'nobody' }))).code, 'bad_request');
  assert.equal((await post(opening({ agent: 'plain' }))).code, 'unsupported');
  assert.equal((await post(opening({ folder: { root: 'home', path: 'not/there' } }))).code, 'bad_request');
  assert.equal((await post(opening({ folder: { root: 'session', path: '' } }))).code, 'bad_request');
  assert.equal((await post('{')).code, 'bad_request');
  assert.equal((await post({ ...opening(), more: 1 })).message, 'session-open.more is not known');
  for (const where of ['/v1/nothing', '/v2', '/v1/sessions/ses_0000000000', `/v1/sessions/${s.id}/nothing`, '/v1/sessions/%', `/v1/sessions/${s.id}/images/..%2fx`]) assert.match((await api.bad('GET', where)).code, /^(not_found|bad_request)$/);
  assert.equal((await api.bad('POST', `/v1/sessions/${s.id}/messages`, say('x', { when: 'soon' }))).code, 'bad_request');
  assert.equal((await api.bad('POST', `/v1/sessions/${s.id}/actions`, doing('unqueue', { message_id: 'msg_0000000000' }))).code, 'not_found');
  assert.equal((await api.bad('GET', '/v1/events?after=nonsense')).code, 'bad_request');
});

test('a chat is a screen as a terminal is: what it asks and answered, and it is allowed from there', async () => {
  const s = await open({ title: 'Till' });
  const l = await api.listen();
  ends.unshift(() => l.close());
  l.follow('screens', {}, 's');
  const sees = (test_) => until(() => { const x = l.of('s').flatMap((h) => h.screens).findLast((o) => o.session === s.id); return x && test_(x) && x; }, String(test_));
  const first = await sees(() => true);
  assert.deepEqual([first.kind, first.title, first.agent, first.dir, first.status.state, first.asked, first.replied, first.size], ['chat', 'Till', 'demo', '~', 'idle', null, null, null]);
  const { message_id: message } = await api.act(s.id, 'messages', { ...say('ask'), request: { ...ask().request, author: { client: 'bots', device: null, actor: 'sysop' } } });
  const asks = await sees((x) => x.status.state === 'blocked');
  assert.deepEqual([asks.status.kind, asks.asked.text, asks.asked.by, asks.asked.count, asks.replied], ['permission', 'ask', 'program', 1, null]);
  assert.equal((await api.get(`/v1/sessions/${s.id}/conversation`)).items.find((i) => i.message_id === message).id, asks.asked.item_id);
  await api.does('screens', 'answer', s.id, { decision: 'allow' });
  const done = await sees((x) => x.status.state === 'done');
  assert.ok(done.replied.text);
  assert.equal((await api.refuses('screens', 'answer', s.id, { decision: 'deny' })).code, 'no_answer_keys');
  await api.does('screens', 'focus', s.id, { by: 'me' });
  await until(() => l.of('s').at(-1).front.tab === done.tab);
});
});

test('messages for later go one by one, each in a turn of its own', async () => {
  const s = await open();
  const c = await cursor();
  E.hold();
  try {
    await api.act(s.id, 'messages', say('slow'));
    await turning(c, s.id);
    for (const w of ['first of two', 'second of two']) await api.act(s.id, 'messages', say(w, { when: 'idle' }));
  } finally { E.release(); }
  await until(async () => types(await since(c, s.id)).filter((x) => x === 'turn_ended').length === 3, 'three turns');
  assert.deepEqual(types(await since(c, s.id)), ['turn_started', 'turn_ended', 'turn_started', 'turn_ended', 'turn_started', 'turn_ended']);
});

test('who follows a conversation is told when its engine stays away, and goes on when it is back', async () => {
  const s = await open();
  const l = await api.listen();
  ends.unshift(() => l.close());
  l.talk(s.id);
  await until(() => l.of('c').some((h) => h.op === 'conversation'), 'the conversation');
  E.crash();
  await until(() => l.of('c').some((h) => h.op === 'refused' && h.error.code === 'unavailable'), 'why nothing comes');
  assert.equal((await api.session(s.id)).state, 'idle', 'the session stays');
  await E.again();
  const agents = await until(async () => { const { agents: a } = await api.group('agents'); return a[0].views.includes('chat') && a; }, 'an agent with a Chat again');
  assert.deepEqual([agents[0].modes.map((m) => m.role), agents[1].views], [['ask', 'bypass'], ['terminal']]);
  l.talk(s.id);
  await api.act(s.id, 'messages', say('again'));
  await until(() => JSON.stringify(l.of('c').slice(-3)).includes('again'), 'the message');
});
