// The bot of the panel, from the bots service to a page and the cockpit: the link that follows it (bots-link.mjs), what a page asks (/api/bot/*) and its
// settings. The service is the real one, over the engine written by hand of the kit.
import { after, test as nodeTest } from 'node:test';
import http from 'node:http';
import os from 'node:os';
import { assert, definition, engine, fs, path, serve, sleep, tempDir, until } from '../support/bots/kit.mjs';
import { absent } from '../support/studio_modules.mjs';

const S = () => Date.now() / 1000;
const WEB = '../../container/web/herdr';
// the modules of the Studio read where they are when they load
const HOME = fs.mkdtempSync(path.join(os.tmpdir(), 'sbp-'));
after(() => fs.rmSync(HOME, { recursive: true, force: true }));
for (const k of ['XDG_CONFIG_HOME', 'XDG_STATE_HOME', 'SB_STATE_DIR', 'SB_RUN_DIR']) delete process.env[k];
Object.assign(process.env, { HOME, SB_RUN_DIR: path.join(HOME, 'run') });
const { BotsLink } = absent ? {} : await import(`${WEB}/bots-link.mjs`);
const test = (name, does) => nodeTest(name, { skip: absent }, does);

/** The service and a link that follows it. */
async function followed(t, { make, link: more, ...options } = {}) {
  const dir = tempDir(t);
  const E = await engine(dir);
  t.after(E.close);
  if (make) await make(E);
  const world = await serve(t, E, options);
  const link = await linked(t, world.sock, more);
  return { E, link, ...world };
}
async function linked(t, socketPath, more) {
  const link = new BotsLink({ socketPath, home: '/home/me', retryMs: 20, ...more });
  t.after(() => link.close());
  await link.start();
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
  await assert.rejects(link.ask('POST', '/routines/a9', { action: 'pause' }), { code: 'not_found', status: 404 });
});

test('while the service is away the last view stays, as off; then it is followed again', async (t) => {
  const w = await followed(t, { make: (E) => { E.begin('g1', { text: 'long work' }); } });
  assert.equal(w.link.panel().state, 'working');
  w.stop();
  await until(() => !w.link.panel().up);
  const { down, state, turns, bot } = w.link.panel();
  assert.deepEqual([down, state, turns[0].prompt, turns[0].running, bot.name], ['restarting', 'off', 'long work', false, 'Sysop']);
  await assert.rejects(w.link.ask('POST', '/threads/default/messages', { text: 'x', spoken: false, command: null }), { code: 'unavailable', status: 503 });
  const again = await serve(t, w.E, {});
  fs.symlinkSync(again.sock, w.sock);
  await until(() => w.link.panel().state === 'working');
});

test('with no service there is nobody, and the link finds it when it comes', async (t) => {
  const E = await engine(tempDir(t));
  t.after(E.close);
  const sock = path.join(E.dir, 'late.sock');
  const link = await linked(t, sock);
  assert.deepEqual([link.panel().up, link.panel().bot.id, link.panel().turns, link.summaries(), link.settings()], [false, '', [], {}, null]);
  const { sock: real } = await serve(t, E, {});
  fs.symlinkSync(real, sock);
  await until(() => link.panel().up);
});

test('another main bot takes the panel, and with nobody chosen it is the first that talks', async (t) => {
  const { link } = await followed(t, { definitions: [definition('sysop', 'Sysop'), definition('quiet', 'Quiet', { blocks: ['history'] }), definition('ana', 'Ana', { blocks: ['conversation'] })] });
  assert.equal(link.panel().bot.name, 'Sysop');
  await link.setMain('ana');
  await until(() => link.panel().bot.name === 'Ana');
  assert.deepEqual(link.panel().bot.blocks, ['conversation']);
  await link.setMain(null);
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
  assert.deepEqual([link.begun().length, link.begun()[0].turn, link.begun()[0].events.length, got[0].whole], [1, 'g1', 1, true]);
  assert.equal(fs.existsSync(path.join(E.run, 'watching.json')), true);
  link.watch(false);
  await until(() => !fs.existsSync(path.join(E.run, 'watching.json')));
});

/** A Studio of its own, with the routes of the bot and of the settings: `post(where, body)` gives [status, body]. */
async function studio(t, options) {
  const w = await followed(t, options);
  const { handleBotRoutes } = await import(`${WEB}/routes-bot.mjs`);
  const { ApiError, sendJson } = await import(`${WEB}/http-utils.mjs`);
  const shown = [];
  const hc = { bots: w.link, listSnapshot: () => [] };
  const hub = { buildSnapshot: (o) => o, broadcast: (o) => shown.push(o.type) };
  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url, 'http://x');
    try { if (!await handleBotRoutes(req, res, url, url.pathname, { hc, hub })) sendJson(res, 404, { error: 'none' }); } catch (err) {
      if (err instanceof ApiError) sendJson(res, err.status, { ...err.more, error: err.code, message: err.message }); else sendJson(res, 500, { error: String(err.stack) });
    }
  });
  await new Promise((ok) => { server.listen(0, '127.0.0.1', ok); });
  t.after(() => { server.closeAllConnections(); server.close(); });
  const at = `http://127.0.0.1:${server.address().port}/api/bot/`;
  const took = async (r) => [r.status, await r.json()];
  return { ...w, hc, hub, shown, post: async (where, body = {}) => took(await fetch(at + where, { method: 'POST', body: JSON.stringify(body) })), get: async (where) => took(await fetch(at + where)) };
}

test('what a page asks becomes a request of the bot', async (t) => {
  const { E, post, get, shown } = await studio(t, { make(e) {
    e.write('sessions.json', { items: [{ id: 'default' }, { id: 'api', name: 'The API' }] });
    e.write('automations.json', { items: [{ id: 'a1', kind: 'schedule', state: 'active', name: 'Watch', every: 600, next: S() + 60 }] });
    e.write('notes/build.md', '# Build\n');
    e.write(`digests/repos/${'a'.repeat(16)}.json`, { repo: 'app', top: e.env.HOME, base: 'abc123', at: S() - 100 });
    e.write(`digests/repos/${'a'.repeat(16)}.md`, 'What app is.');
    e.does = (q) => (q.op === 'session_new' ? { session: 'new' } : q.op === 'context_check' ? { need: 'behind', wait: true, changes: 4, at: S() } : {});
  } });
  const last = () => { const { client_id, again, by, ...q } = E.asked.at(-1); return q; };
  const does = async (where, body) => { const [status, o] = await post(where, body); assert.equal(status, 200, JSON.stringify(o)); return [last(), o]; };

  const [goal, { goal_id: id }] = await does('goal', { goal: ' build it ' });
  assert.deepEqual([goal, id], [{ op: 'goal', text: 'build it', source: 'web', session: 'default' }, 'g1']);
  assert.deepEqual((await does('goal', { goal: 'why?', source: 'ui', label: 'Explain\nthis', lang: 'pt-BR', session: 'api' }))[0], { op: 'goal', text: '[ui-action lang=pt-BR: Explain this]\nwhy?', source: 'ui', session: 'api' });
  assert.equal((await does('goal', { goal: 'said', source: 'voice' }))[0].source, 'voice');
  assert.deepEqual((await does('stop', { goal_id: id }))[0], { op: 'stop', session: 'default', goal: id, all: false });
  assert.equal((await does('new'))[0].op, 'session_clear');
  assert.deepEqual((await does('automation', { id: 'a1', action: 'pause' }))[0], { op: 'automation', id: 'a1', action: 'pause' });
  assert.deepEqual((await does('note', { name: 'build', action: 'delete' }))[0], { op: 'note_remove', name: 'build' });
  const [made, { session }] = await does('sessions', { name: 'Docs', scope: 'all', autonomy: 'inherit' });
  assert.deepEqual([made.name, made.autonomy, session.id], ['Docs', null, 'new']);
  assert.equal((await does('sessions/api/archive', { archived: true }))[0].archived, true);
  assert.deepEqual((await does('sessions/api/update', { scope: 'repo/x' }))[0], { op: 'session_set', session: 'api', scope: 'repo/x' });
  assert.deepEqual((await does('connect', { action: 'code', code: 'abc#def' }))[0], { op: 'connect', action: 'code', code: 'abc#def' });
  assert.equal((await does('connect', { action: 'disconnect' }))[0].action, 'forget');
  assert.equal((await does('context/rewrite', { key: 'a'.repeat(16), tab: 't1' }))[0].tab, 't1');
  assert.deepEqual(await get(`context?key=${'a'.repeat(16)}`).then(([s, o]) => [s, o.kind, o.text]), [200, 'repository', 'What app is.']);
  const [, check] = await get(`context/check?cwd=${encodeURIComponent(E.env.HOME)}`);
  assert.deepEqual([check.need, check.wait, check.changes, check.at > 1e12], ['behind', true, 4, true]);
  assert.equal(shown.includes('sysop'), true);
});

test('an approval and a question are answered once, and a refusal has a code the page words', async (t) => {
  const { E, link, post, stop } = await studio(t, { make(e) { e.begin('g1'); e.asks('g1', { id: 'p1' }); } });
  assert.equal(link.panel().pending.id, 'p1');
  assert.equal((await post('approve', { id: 'p1' }))[0], 200);
  assert.deepEqual([E.asked[0].op, E.asked[0].id, E.asked[0].allow, E.asked[0].by], ['decide', 'p1', true, 'web']);
  const refused = async (where, body) => { const [status, o] = await post(where, body); return [status, o.error]; };
  assert.deepEqual(await refused('veto', { id: 'p7' }), [409, 'approval_expired']);
  assert.deepEqual(await refused('answer', { id: 'q1', answer: 'yes' }), [409, 'answer_failed']);
  assert.deepEqual(await refused('goal', { goal: '  ' }), [400, 'empty_goal']);
  assert.deepEqual(await refused('note', { name: '../x', action: 'delete' }), [400, 'bad_arg']);
  assert.deepEqual(await refused('connect', { action: 'code', code: 'a\nb' }), [400, 'bad_code']);
  E.refuses = { ok: false, code: 'not_waiting', message: 'nothing runs' };
  assert.deepEqual(await refused('stop', {}), [409, 'stop_failed']);
  assert.deepEqual(await refused('connect', { action: 'code', code: 'abc' }), [409, 'connect_not_waiting']);
  assert.equal((await post('connect', { action: 'cancel' }))[0], 200);
  E.refuses = { ok: false, code: 'queue_full', message: 'too many' };
  assert.deepEqual(await refused('goal', { goal: 'x' }), [429, 'bot_goal_failed']);
  stop();
  await until(() => !link.panel().up);
  assert.deepEqual(await refused('goal', { goal: 'x' }), [503, 'bot_unavailable']);
});

test('the settings of the bot are read and changed at the bot, each value as it takes it', async (t) => {
  const { E, hc, hub, link } = await studio(t, {});
  const { applyBoxSettings } = await import(`${WEB}/admin-ops.mjs`);
  const { readBoxConfigSnapshot } = await import(`${WEB}/box-config.mjs`);
  const of = (cfg, k) => { const { value, custom, box } = cfg.bot.settings[`bot.${k}`]; return [value, custom, box]; };
  assert.deepEqual(of(readBoxConfigSnapshot(link, {}), 'autoname'), ['1', false, false]);
  const set = (settings) => applyBoxSettings({ settings }, { hc, hub });
  const { config } = await set({ 'bot.countdown': '9', 'bot.autoname': '0', 'bot.model': 'opus' });
  assert.deepEqual([of(config, 'countdown'), of(config, 'autoname'), of(config, 'model')], [['9', true, true], ['0', true, true], ['opus', true, true]]);
  const file = () => JSON.parse(fs.readFileSync(path.join(E.state, 'config.json'), 'utf8'));
  assert.deepEqual([file().countdown, file().autoname], [9, false]);
  assert.deepEqual(of((await set({ 'bot.countdown': null })).config, 'countdown'), ['4', false, false]);
  await Promise.all([set({ 'bot.countdown': '5' }), set({ 'bot.max_steps': '7' }), set({ 'bot.autocontext': '0' })]);
  assert.deepEqual([file().countdown, file().max_steps, file().autocontext], [5, 7, false]);
  for (const [k, v] of [['bot.countdown', 'soon'], ['bot.countdown', '99'], ['bot.autoname', 'yes'], ['bot.nothing', '1'], ['bots.main', 'nobody']]) await assert.rejects(set({ [k]: v }), { status: 400, code: 'bad_box_settings' });
  fs.writeFileSync(path.join(E.state, 'config.json'), '{broken');
  await assert.rejects(set({ 'bot.countdown': '6' }), { status: 409, code: 'bot_settings_damaged' });
});

test('a button of the page names what it asks, on one line; the box\'s language wins over the browser\'s', async () => {
  const { messageOf } = await import(`${WEB}/routes-bot.mjs`);
  assert.deepEqual(messageOf({ goal: ' look ' }), { text: 'look', spoken: false, command: null });
  assert.deepEqual(messageOf({ goal: 'x', source: 'ui', label: 'One\nTwo\r\n  Three', lang: 'bad lang!' }).command, { label: 'One Two Three', language: null });
  assert.equal(messageOf({ goal: 'x', source: 'ui', label: 'a'.repeat(260) }).command.label.length, 200);
  assert.equal(messageOf({ goal: 'x', source: 'ui', label: 'L', lang: 'en' }, 'pt-BR').command.language, 'pt-BR');
  assert.deepEqual(messageOf({ goal: 'x', source: 'BAD SOURCE!', label: 'L' }), { text: 'x', spoken: false, command: null });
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
  const { E, link, get, post } = await studio(t, { make(e) {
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
  assert.deepEqual(await get('context?tab=t1').then(([s, o]) => [s, o.kind, o.text]), [200, 'session', 'exactly this\n']);
  for (const q of ['tab=..%2Fsecret', 'tab=t5', 'key=nothex', `key=${B}`, '']) assert.equal((await get(`context?${q}`))[0], 404, q);
  assert.equal((await get('context/check?cwd=calc'))[0], 400);
  // written again where its folder is known, also when there was never a text; a tab that is no name is left out
  assert.equal((await post('context/rewrite', { key: D, tab: 't1; rm -rf ~' }))[0], 200);
  assert.deepEqual([E.asked.at(-1).op, E.asked.at(-1).tab, E.asked.at(-1).folder || E.asked.at(-1).dir || E.asked.at(-1).top], ['context_write', null, E.env.HOME]);
  assert.equal((await post('context/rewrite', { key: B }))[0], 404);
});
