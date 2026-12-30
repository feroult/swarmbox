// The bot of the panel, from the bots service to the page: the link that follows it (app/bot-link.js), what the page makes of it (bot-view.js) and what a
// person asks there (bot-ask.js). The service is the real one, over the engine written by hand of the kit.
import { test } from 'node:test';
import { ask, assert, definition, engine, fs, path, serve, sleep, tempDir, until } from '../../../box/tests/support/bots/kit.mjs';
import { joinPage } from '../../../box/tests/support/page_net.mjs';

const sockets = {};
joinPage(sockets);
const APP = '../../app';
const { createBotLink } = await import(`${APP}/bot-link.js`);
const { api } = await import(`${APP}/box-api.js`);
const { theFeed } = await import(`${APP}/feed.js`);
const { state } = await import(`${APP}/state.js`);
const page = await import(`${APP}/bot-ask.js`);
const S = () => Date.now() / 1000;
state.serverHomeDir = '/home/me';
const HOME = '/home/me';

/** The service and a page that follows it: tests go one after the other, so there is one page at a time. */
async function followed(t, { make, ...options } = {}) {
  const E = await engine(tempDir(t));
  t.after(E.close);
  if (make) await make(E);
  const world = await serve(t, E, options);
  return { E, link: await linked(t, world.sock), ...world };
}
async function linked(t, sock) {
  sockets.bots = sock;
  const link = createBotLink({ call: api, socket: () => new WebSocket('ws://box/bots/v1/listen'), retryMs: 20 });
  const panel = link.panel;
  link.panel = (rows = [], home = HOME) => panel(rows, home);
  t.after(() => link.close());
  theFeed().bots = link;
  link.start();
  if (fs.existsSync(sock)) await until(() => link.up && link.panel().bot.name !== '');
  return link;
}

test('the panel follows the main bot, and what is asked is on it when the answer comes', async (t) => {
  const { E, link } = await followed(t);
  assert.deepEqual([link.panel().bot.name, link.panel().state, link.panel().up, link.panel().down], ['Sysop', 'idle', true, '']);
  let told = 0;
  link.changed = () => { told += 1; };
  const { turn_id: id } = await link.ask('POST', '/threads/default/messages', { text: 'build it', spoken: false, command: null });
  assert.deepEqual(link.panel().turns.map((x) => [x.id, x.prompt, x.state]), [[id, 'build it', 'queued']]);
  assert.deepEqual([told > 0, E.asked[0].source], [true, 'web']);
  E.begin(id);
  await until(() => link.panel().state === 'working');
  E.end(id, { summary: 'It builds.' });
  await until(() => link.panel().turns[0].reply === 'It builds.');
  await assert.rejects(link.ask('POST', '/routines/a9', { action: 'pause' }), (err) => err.data.error === 'not_found' && err.status === 404);
});

test('while the service is away the last view stays, as off; then it is followed again', async (t) => {
  const w = await followed(t, { make: (E) => { E.begin('g1', { text: 'long work' }); } });
  assert.equal(w.link.panel().state, 'working');
  w.stop();
  await until(() => !w.link.panel().up);
  const { down, state, turns, bot } = w.link.panel();
  assert.deepEqual([down, state, turns[0].prompt, turns[0].running, bot.name], ['restarting', 'off', 'long work', false, 'Sysop']);
  await assert.rejects(w.link.ask('POST', '/threads/default/messages', { text: 'x', spoken: false, command: null }), (err) => err.data.error === 'unavailable' && err.status === 503);
  const again = await serve(t, w.E, {});
  fs.symlinkSync(again.sock, w.sock);
  await until(() => w.link.panel().state === 'working');
});

test('with no service there is nobody, and the link finds it when it comes', async (t) => {
  const E = await engine(tempDir(t));
  t.after(E.close);
  const sock = path.join(E.dir, 'late.sock');
  const link = await linked(t, sock);
  assert.deepEqual([link.panel().up, link.panel().bot.id, link.panel().turns, link.summaries()], [false, '', [], {}]);
  const { sock: real } = await serve(t, E, {});
  fs.symlinkSync(real, sock);
  await until(() => link.panel().up);
});

test('another main bot takes the panel, and with nobody chosen it is the first that talks', async (t) => {
  const { link, api: service } = await followed(t, { definitions: [definition('sysop', 'Sysop'), definition('quiet', 'Quiet', { blocks: ['history'] }), definition('ana', 'Ana', { blocks: ['conversation'] })] });
  assert.equal(link.panel().bot.name, 'Sysop');
  await service.call('PATCH', '/v1', { ...ask(), main_bot: 'ana' });
  await until(() => link.panel().bot.name === 'Ana');
  assert.deepEqual(link.panel().bot.blocks, ['conversation']);
  await service.call('PATCH', '/v1', { ...ask(), main_bot: null });
  await until(() => link.panel().bot.name === 'Sysop');
});

test('a turn being written comes only while somebody watches, and whole to who comes in the middle', async (t) => {
  const { E, link } = await followed(t, { make: (e) => { e.begin('g1'); e.live('g1', { type: 'text.delta', block: 1, text: 'Look' }); } });
  const got = [];
  link.live = (m) => got.push(m);
  E.live('g1', { type: 'text.delta', block: 1, text: 'ing' });
  await sleep(60);
  assert.deepEqual([got, link.begun()], [[], []]);
  link.watch(true);
  await until(() => got.length);
  E.live('g1', { type: 'text.delta', block: 1, text: ' at it' });
  await until(() => (link.begun()[0] || { events: [] }).events.map((e) => e.text).join('') === 'Looking at it');
  assert.deepEqual([link.begun().length, link.begun()[0].gid, link.begun()[0].events.length, got[0].replay], [1, 'g1', 1, true]);
  assert.equal(fs.existsSync(path.join(E.run, 'watching.json')), true);
  link.watch(false);
  await until(() => !fs.existsSync(path.join(E.run, 'watching.json')));
});

test('what a person asks on the page becomes a request of the bot', async (t) => {
  const { E } = await followed(t, { make(e) {
    e.write('sessions.json', { items: [{ id: 'default' }, { id: 'api', name: 'The API' }] });
    e.write('automations.json', { items: [{ id: 'a1', kind: 'schedule', state: 'active', name: 'Watch', every: 600, next: S() + 60 }] });
    e.write('notes/build.md', '# Build\n');
    e.write(`digests/repos/${'a'.repeat(16)}.json`, { repo: 'app', top: e.env.HOME, base: 'abc123', at: S() - 100 });
    e.write(`digests/repos/${'a'.repeat(16)}.md`, 'What app is.');
    e.does = (q) => (q.op === 'session_new' ? { session: 'new' } : q.op === 'context_check' ? { need: 'behind', wait: true, changes: 4, at: S() } : {});
  } });
  const last = () => { const { client_id, again, by, ...q } = E.asked.at(-1); return q; };

  const { turn_id: id } = await page.sayToBot(' build it ');
  assert.deepEqual([last(), id], [{ op: 'goal', text: 'build it', source: 'web', session: 'default' }, 'g1']);
  await page.sayToBot('why?', { label: 'Explain\nthis', language: 'pt-BR', session: 'api' });
  assert.deepEqual(last(), { op: 'goal', text: '[ui-action lang=pt-BR: Explain this]\nwhy?', source: 'ui', session: 'api' });
  await page.sayToBot('said', { spoken: true });
  assert.equal(last().source, 'voice');
  await page.stopTurn(id);
  assert.deepEqual(last(), { op: 'stop', session: 'default', goal: id, all: false });
  await page.clearThread();
  assert.equal(last().op, 'session_clear');
  await page.changeRoutine('a1', 'pause');
  assert.deepEqual(last(), { op: 'automation', id: 'a1', action: 'pause' });
  await page.forgetNote('build');
  assert.deepEqual(last(), { op: 'note_remove', name: 'build' });
  assert.equal(await page.newThread('Docs', 'all', 'inherit'), 'new');
  assert.deepEqual([last().name, last().autonomy], ['Docs', null]);
  await page.archiveThread('api', true);
  assert.equal(last().archived, true);
  await page.botLogin('code', 'abc#def');
  assert.deepEqual(last(), { op: 'connect', action: 'code', code: 'abc#def' });
  await page.botLogin('forget');
  assert.equal(last().action, 'forget');
  await page.rewriteRepository('a'.repeat(16), 't1');
  assert.equal(last().tab, 't1');
  assert.deepEqual(await page.repositoryText('', 'a'.repeat(16)).then((o) => [o.kind, o.text]), ['repository', 'What app is.']);
  state.serverHomeDir = E.env.HOME;
  const check = await page.repositoryCheck(E.env.HOME);
  state.serverHomeDir = HOME;
  assert.deepEqual([check.need, check.wait, check.changes, check.at > 1e12], ['behind', true, 4, true]);
});

test('an approval and a question are answered once, and a refusal has a code the page words', async (t) => {
  const { E, link, stop } = await followed(t, { make(e) { e.begin('g1'); e.asks('g1', { id: 'p1' }); } });
  assert.equal(link.panel().pending.id, 'p1');
  await page.decideForBot('p1', true);
  assert.deepEqual([E.asked[0].op, E.asked[0].id, E.asked[0].allow, E.asked[0].by], ['decide', 'p1', true, 'web']);
  const refused = (does) => does.then(() => 'taken', (err) => err.data.error);
  assert.equal(await refused(page.decideForBot('p7', false)), 'approval_expired');
  assert.equal(await refused(page.answerBot('q1', 'yes')), 'answer_failed');
  assert.equal(await refused(page.sayToBot('  ')), 'empty_goal');
  assert.equal(await refused(page.forgetNote('../x')), 'note_failed');
  E.refuses = { ok: false, code: 'not_waiting', message: 'nothing runs' };
  assert.equal(await refused(page.stopTurn('g1')), 'stop_failed');
  assert.equal(await refused(page.botLogin('code', 'abc')), 'connect_not_waiting');
  assert.equal((await page.botLogin('cancel')) !== undefined, true); // it is over, which is what was asked
  E.refuses = { ok: false, code: 'queue_full', message: 'too many' };
  assert.equal(await refused(page.sayToBot('x')), 'bot_goal_failed');
  stop();
  await until(() => !link.panel().up);
  assert.equal(await refused(page.sayToBot('x')), 'bot_unavailable');
});

test('a button of the page names what it asks, on one line, and a language that is none is left out', async (t) => {
  const { E } = await followed(t);
  const text = async (words, o) => { await page.sayToBot(words, o); return E.asked.at(-1).text; };
  assert.equal(await text('x', { label: 'One\nTwo\r\n  Three', language: 'bad lang!' }), '[ui-action: One Two Three]\nx');
  assert.equal((await text('x', { label: 'a'.repeat(260) })).match(/a+(?=\])/)[0].length, 200);
});

test('the history has all it did by itself, without what is empty; the stops the chat draws are those since the conversation began', async (t) => {
  const { link } = await followed(t, { make(E) {
    E.add('system_events.jsonl', { id: 'ev0', kind: 'interrupted', ts: S() - 60, agents: [] });
    E.write('conversation.json', { since: S() - 30 });
    E.add('system_events.jsonl', { id: 'ev1', kind: 'autoname', ts: S() - 5, tab: 't1', old_title: 'shop-api', new_title: 'Fix Cache', error: '' });
    E.add('system_events.jsonl', { id: 'ev2', kind: 'autocontext', ts: S() - 4, phase: 'failed', repo: 'shop', key: 'k1', commit: 'abc123', tab: 't1', agent: 'claude', error: 'not logged in', retry_min: 10 });
    E.add('system_events.jsonl', { id: 'ev3', kind: 'interrupted', ts: S() - 3, agents: [{ tab: 't1', name: 'api', agent: 'claude' }] });
  } });
  const { events, system_events: stops } = link.panel();
  assert.deepEqual(events.map((e) => e.id), ['ev0', 'ev1', 'ev2', 'ev3']);
  assert.deepEqual([events[1].new_title, 'error' in events[1]], ['Fix Cache', false]);
  const { phase, repo, commit, error, retry_min: retry } = events[2];
  assert.deepEqual([phase, repo, commit, error, retry], ['failed', 'shop', 'abc123', 'not logged in', 10]);
  assert.deepEqual(stops.map((e) => [e.id, e.agents[0].name]), [['ev3', 'api']]);
});

test('what it knows of the repositories: each one with how its text is, and the sessions of the open tabs only', async (t) => {
  const [A, B, C, D] = ['a', 'b', 'c', 'd'].map((x) => x.repeat(16));
  const { E, link } = await followed(t, { make(e) {
    const call = (key, phase, ago, more = {}) => e.add('system_events.jsonl', { kind: 'autocontext', phase, key, repo: 'shop', commit: 'c'.repeat(12), ts: S() - ago, ...more });
    e.write(`digests/repos/${A}.json`, { base: 'a'.repeat(40), at: S() - 60, repo: 'calc', top: e.env.HOME });
    e.write('digests/sessions/t1.json', { agent: 'claude', cwd: e.env.HOME, repo: 'calc', key: A, commit: 'b'.repeat(12), context: true, base: 'a'.repeat(12), base_at: S() - 60, changes: 3, at: S() - 5 });
    e.write('digests/sessions/t1.md', 'exactly this\n');
    e.write('digests/sessions/t2.json', { repo: 'shop', key: B, waiting: true, reason: 'behind', changes: 120, at: S() - 2 });
    e.write('digests/sessions/t9.json', { context: true });
    call(A, 'failed', 120, { error: 'x' });       // older than the text there is: over
    call(B, 'started', 3, { reason: 'new' });     // its first text is being written
    call(C, 'started', 600);                      // long ago, and never ended
    call(D, 'failed', 4, { top: e.env.HOME, error: 'x' });
    call(A, 'session', 5, { tab: 't1' });
  } });
  const live = ['t1', 't2'].map((address) => ({ address, name: address, labels: {} }));
  const { context, events } = link.panel(live);
  const repo = Object.fromEntries(context.repos.map((r) => [r.key, r]));
  assert.deepEqual([A, B, C, D].map((k) => repo[k].state), ['ready', 'writing', 'stuck', 'failed']);
  assert.deepEqual([repo[A].repo, repo[A].base, repo[A].top, repo[B].call.reason], ['calc', 'a'.repeat(12), '/home/me', 'new']);
  assert.deepEqual(Object.keys(context.sessions), ['t1', 't2']);
  const { t1, t2 } = context.sessions;
  assert.deepEqual([t1.context, t1.changes, t1.base, t2.waiting, t2.context, t2.reason, t2.changes], [true, 3, 'a'.repeat(12), true, false, 'behind', 120]);
  assert.equal(events.some((e) => e.phase === 'session'), false);
  // the text a session began with, and nothing for a name that is none
  assert.deepEqual(await page.repositoryText('t1').then((o) => [o.kind, o.text]), ['session', 'exactly this\n']);
  for (const [tab, key] of [['../secret'], ['t5'], ['', 'nothex'], ['', B]]) assert.equal(await page.repositoryText(tab, key), null, tab || key);
  // written again where its folder is known, also when there was never a text
  await page.rewriteRepository(D);
  assert.deepEqual([E.asked.at(-1).op, E.asked.at(-1).tab, E.asked.at(-1).folder || E.asked.at(-1).dir || E.asked.at(-1).top], ['context_write', null, E.env.HOME]);
  await assert.rejects(page.rewriteRepository(B), (err) => err.data.error === 'no_repo');
});
