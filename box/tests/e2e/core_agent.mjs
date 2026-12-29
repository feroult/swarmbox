// One real agent, driven by box-v1 only (core_agents.sh runs it in the box). Every answer is checked against the contract by the client of the kit.
//   node core_agent.mjs AGENT [only]     E2E_TOGETHER=N: N of these run now; the core is restarted once, when all of them have a turn in progress
import { execFileSync } from 'node:child_process';
import { answering, assert, client, doing, fold, fs, opening, path, say, sleep, until } from '../support/core/kit.mjs';
import { yes } from '../support/yes.mjs';

const [, , agent, only = ''] = process.argv;
// The core is restarted under everybody's feet (a step below). A client then asks again, with the same request: it is done once.
const again = (f) => async (...a) => { for (let t = Date.now(); ; await sleep(100)) try { return await f(...a); } catch (err) { if (!['ENOENT', 'ECONNREFUSED', 'ECONNRESET'].includes(err.code) || Date.now() - t > 20000) throw err; } };
const api = Object.fromEntries(Object.entries(client('/tmp/swarmbox/core/box.sock')).map(([k, f]) => [k, typeof f === 'function' ? again(f) : f]));
const lab = path.join(process.env.HOME, 'lab', agent);
const LONG = Number(process.env.E2E_LONG_MS) || 90000;
let failed = 0;
// Typed in a terminal, and the agent did not begin (one that has just started may drop it): a person looks, and sends it again.
async function type(id, text) {
  try { await api.act(id, 'messages', say(text)); return ''; } catch (err) { if (!/outcome_unknown/.test(err.message)) throw err; }
  await api.act(id, 'messages', say(text));
  return 'sent twice';
}
async function step(name, f) {
  if (only && !name.includes(only)) return;
  const t = Date.now();
  try { const note = await f(); console.log('PASS', name, note ? `(${note})` : '', `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.message).slice(0, 600), `${Date.now() - t} ms`); }
}
const git = (...a) => execFileSync('git', ['-C', lab, '-c', 'user.name=t', '-c', 'user.email=t@t', ...a]);
fs.mkdirSync(lab, { recursive: true });
git('init', '-q'); git('commit', '-q', '--allow-empty', '-m', 'first');
const folder = { root: 'home', path: `lab/${agent}` };

const about = (await api.get('/v1')).agents.find((a) => a.id === agent);
assert.ok(about, `no agent ${agent}`);
const role = (r) => (about.modes.find((m) => m.role === r) || {}).id || null;
const cursor = async () => (await api.get('/v1/sessions')).cursor;
const since = async (c, id) => {
  const all = [];
  for (let more = true; more;) { const p = await api.get(`/v1/events?after=${c}`); all.push(...p.events); c = p.cursor; more = p.more; }
  return all.filter((e) => e.session_id === id);
};
const names = (l) => l.map((e) => e.type.slice(8)).filter((x) => x !== 'changed');
const ended = (c, id, n = 1) => until(async () => { const l = (await since(c, id)).filter((e) => e.type === 'session.turn_ended'); return l.length >= n && l; }, `the end of the turn ${n}`, LONG);
const talk = (id) => api.get(`/v1/sessions/${id}/conversation`);
const said = async (id) => (await talk(id)).items.filter((i) => i.type === 'text').map((i) => i.text).join('\n');
const open = async (message, more = {}) => (await api.post('/v1/sessions', opening({ agent, folder, mode: role('ask'), message: message && { text: message, images: [] }, ...more }))).session;

const before = (await api.get('/v1/sessions')).sessions.length;
let s;
let ws;
await step('a chat opens with a message and answers', async () => {
  const c = await cursor();
  s = await open('My favourite fruit is the pineapple. What is my favourite fruit? Answer in one short sentence.');
  ws = await api.listen();
  ws.talk(s.id);
  const [end] = await ended(c, s.id);
  assert.equal(end.data.outcome, 'done');
  assert.match((await api.session(s.id)).last_reply, /pineapple/i);
  assert.deepEqual(names(await since(c, s.id)), ['opened', 'turn_started', 'turn_ended']);
  return `${about.installed ? 'installed' : 'not installed'}, mode ${role('ask')}`;
});

await step('who listened holds the same conversation as who asks', async () => {
  for (let tries = 0; ; tries += 1) {
    const l = ws.closed === null ? ws : (ws = (await api.listen()).talk(s.id));
    const c = await cursor();
    await api.act(s.id, 'messages', say('Count from 1 to 15, one number a line, then stop.'));
    await ended(c, s.id);
    const whole = await talk(s.id);
    if (l.closed !== null && tries < 3) continue; // the core was restarted meanwhile
    await until(() => fold(l.of('c')).n >= Number(whole.cursor.split(':')[1]), 'the changes');
    const mine = fold(l.of('c'));
    assert.deepEqual([mine.items, mine.asks, mine.queue, mine.live], [whole.items, whole.asks, whole.queue, whole.live]);
    return `${l.of('c').length} messages`;
  }
});

await step('it asks before it runs a command, once allowed it does', async () => {
  if (!role('ask')) return 'n/a: it has no mode that asks';
  const c = await cursor();
  const file = path.join(lab, 'made.txt');
  await api.act(s.id, 'messages', say('Run this shell command, then say done: touch made.txt && date > made.txt'));
  let asks = 0;
  const end = until(async () => (await since(c, s.id)).some((e) => e.type === 'session.turn_ended'), 'the end', LONG).then(() => true);
  for (let over = false; !over;) {
    over = await Promise.race([end, sleep(300).then(() => false)]);
    for (const a of (await talk(s.id)).asks) {
      const yes = a.options.find((o) => o.role === 'allow') || a.options[0];
      try { await api.act(s.id, 'answers', answering(a.id, yes.id)); asks += 1; } catch (err) { if (!/already_answered/.test(err.message)) throw err; }
    }
  }
  assert.ok(fs.existsSync(file), 'the file is not there');
  const l = await since(c, s.id);
  const told = names(l);
  assert.equal(told.filter((x) => x === 'waiting').length, asks);
  assert.equal(told.filter((x) => x === 'answered').length, asks);
  for (const e of l.filter((x) => x.type === 'session.answered')) assert.equal(e.data.by.client, 'cli');
  assert.ok(asks > 0, 'it did not ask');
  return `${asks} asked`;
});

await step('a turn is stopped', async () => {
  const c = await cursor();
  await api.act(s.id, 'messages', say('Write a story of 1500 words about a lighthouse. Only write, run nothing.'));
  await until(async () => names(await since(c, s.id)).includes('turn_started'), 'the turn', LONG);
  await sleep(1500);
  const stop = doing('stop');
  await api.act(s.id, 'actions', stop);
  const [end] = await ended(c, s.id);
  assert.deepEqual([end.data.outcome, end.request_id], ['stopped', stop.request.id]);
});

await step('a message waits for the end of the turn, another is taken back', async () => {
  const c = await cursor();
  await api.act(s.id, 'messages', say('Write 200 words about rain. Only write, run nothing.'));
  await until(async () => (await api.session(s.id)).state === 'working', 'the turn', LONG);
  await api.act(s.id, 'messages', say('Name the yellow or orange tropical fruit whose name begins with the letters MAN. One word.', { when: 'idle' }));
  const { message_id: m } = await api.act(s.id, 'messages', say('Name the tropical fruit whose name begins with the letters PAP. One word.', { when: 'idle' }));
  assert.equal((await talk(s.id)).queue.length, 2);
  await api.act(s.id, 'actions', doing('unqueue', { message_id: m }));
  await ended(c, s.id, 2);
  await until(async () => (await api.session(s.id)).state === 'idle', 'idle', LONG);
  const all = await said(s.id);
  assert.match(all, /mango/i);
  assert.doesNotMatch(all, /papaya/i);
});

await step('the core falls in the middle of a turn: nothing is lost or told twice', async () => {
  const c = await cursor();
  await api.act(s.id, 'messages', say('Write 150 words about snow, then name the small bird of New Zealand that cannot fly and gives its name to a fruit. Only write, run nothing.'));
  await until(async () => names(await since(c, s.id)).includes('turn_started'), 'the turn', LONG);
  const at = path.join(process.env.HOME, 'lab', 'at-the-fall');
  fs.appendFileSync(at, `${agent}\n`);
  const here = () => fs.readFileSync(at, 'utf8').trim().split('\n');
  await until(() => here().length >= (Number(process.env.E2E_TOGETHER) || 1), 'the others', 240000);
  if (here().at(-1) === agent) execFileSync('swarmbox-core', ['restart']);
  await ended(c, s.id);
  assert.deepEqual(names(await since(c, s.id)), ['turn_started', 'turn_ended']);
  assert.match(await said(s.id), /kiwi/i);
});

await step('the same session in the terminal and back, with its memory', async () => {
  ({ session: s } = await api.act(s.id, 'actions', doing('to_terminal')));
  assert.equal(s.view, 'terminal');
  await until(async () => ['idle', 'waiting'].includes((await api.session(s.id)).state), 'the agent in the terminal', 60000);
  if ((await api.session(s.id)).state === 'waiting') { // does it trust this folder? A person says yes in the terminal
    await yes(JSON.parse(execFileSync('swarmbox-tabs', ['watch', '--once'], { encoding: 'utf8' })).tabs.find((x) => x.session === s.id).tab);
  }
  await until(async () => (await api.session(s.id)).state === 'idle', 'idle in the terminal', 30000);
  const c = await cursor();
  const note = await type(s.id, 'What is my favourite fruit? Answer in one short sentence.');
  await ended(c, s.id);
  const back = await api.act(s.id, 'actions', doing('to_chat'));
  assert.equal(back.session.view, 'chat');
  assert.ok((await api.get('/v1/sessions')).sessions.filter((x) => x.folder.path === folder.path).length === 1 || before, 'it became two sessions');
  await until(async () => /pineapple/i.test((await said(s.id)).split(/kiwi/i).pop()), 'what was said in the terminal', 30000);
  return note;
});

await step('it closes, with an event', async () => {
  const c = await cursor();
  assert.equal((await api.act(s.id, 'actions', doing('close'))).session.state, 'closed');
  assert.deepEqual(names(await since(c, s.id)), ['closed']);
});

await step('a terminal of its own: opened, told, closed', async () => {
  const c = await cursor();
  const t = await open(null, { view: 'terminal', mode: role('bypass') });
  assert.equal(t.view, 'terminal');
  await until(async () => (await api.session(t.id)).state === 'idle', 'idle', 90000);
  const note = await type(t.id, 'What is 6 times 7? Answer with the number.');
  await ended(c, t.id);
  assert.equal((await api.act(t.id, 'actions', doing('close'))).session.state, 'closed');
  return note;
});

await step('its agent is killed: a shell is there, which does not run what was written for the agent', async () => {
  const t = await open(null, { view: 'terminal', mode: role('bypass') });
  await until(async () => (await api.session(t.id)).state === 'idle', 'idle', 90000);
  const { tab } = JSON.parse(execFileSync('swarmbox-tabs', ['watch', '--once'], { encoding: 'utf8' })).tabs.find((x) => x.session === t.id);
  // while it changes its program there is a moment with none in front
  const front = () => { const o = JSON.parse(execFileSync('hc', ['get', '--json', tab], { encoding: 'utf8' })); return ((o.terminal || o).foreground || {}).pid; };
  process.kill(await until(front, 'its program', 10000), 'SIGKILL');
  const now = await until(async () => { const x = await api.session(t.id); return x.agent === null && x; }, 'the shell', 15000);
  assert.equal(now.state, 'idle');
  assert.equal((await api.bad('POST', `/v1/sessions/${t.id}/messages`, say('touch ~/oops'))).code, 'no_agent_here');
  assert.ok(!fs.existsSync(path.join(process.env.HOME, 'oops')));
  await api.act(t.id, 'actions', doing('close'));
});
if (ws) ws.close();
console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
