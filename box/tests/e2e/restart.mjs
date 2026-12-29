// The sessions of every real agent over two restarts of the box, by box-v1 only (restart.sh runs it in the box, once before and once after each).
//   node restart.mjs first|second|third AGENT...
import { execFileSync } from 'node:child_process';
import { assert, client, doing, fs, opening, path, say, sleep, until } from '../support/core/kit.mjs';

const [, , phase, ...agents] = process.argv;
const api = client('/tmp/swarmbox/core/box.sock');
const lab = path.join(process.env.HOME, 'lab');
const kept = path.join(lab, 'restart.json');
const LONG = 120000;
const tabs = (...a) => JSON.parse(execFileSync('swarmbox-tabs', a, { encoding: 'utf8' }));
const list = async () => (await api.get('/v1/sessions')).sessions;
const rows = () => tabs('watch', '--once').tabs;
const cursor = async () => (await api.get('/v1/sessions')).cursor;
const since = async (c) => { const all = []; for (let more = true; more;) { const p = await api.get(`/v1/events?after=${c}`); all.push(...p.events); c = p.cursor; more = p.more; } return all; };
const free = async (id) => ((await api.get('/v1')).agents.find((a) => a.id === id).modes.find((m) => m.role === 'bypass') || {}).id || null;
let failed = 0;
async function step(name, f) {
  const t = Date.now();
  try { const note = await f(); console.log('PASS', name, note ? `(${note})` : '', `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.message).slice(0, 700), `${Date.now() - t} ms`); }
}
/** The agent is ready in its terminal; does it trust this folder? A person says yes. */
async function ready(id) {
  await until(async () => ['idle', 'waiting'].includes((await api.session(id)).state), 'the agent to be ready', LONG);
  if ((await api.session(id)).state !== 'waiting') return;
  const { tab } = rows().find((x) => x.session === id);
  if (!/❯[^\n]*Yes/.test(tabs('screen', tab).text)) tabs('send', tab, '--input', '{Down}');
  await until(() => /❯[^\n]*Yes/.test(tabs('screen', tab).text), 'the choice of yes');
  tabs('send', tab, '--input', '{Enter}');
  await until(async () => (await api.session(id)).state === 'idle', 'idle', LONG);
}
async function turn(id, text) {
  const c = await cursor();
  let note = '';
  try { await api.act(id, 'messages', say(text)); } catch (err) { // one that has just started may drop what is typed: a person sends it again
    if (!/outcome_unknown/.test(err.message)) throw err;
    note = 'sent twice';
    const { tab } = rows().find((x) => x.session === id);
    const seen = tabs('screen', tab).text.replace(/\s*\n\s*\n+/g, '\n').slice(-900);
    try { await api.act(id, 'messages', say(text)); } catch (e2) { throw new Error(`typed twice and it did not begin; its screen: ${seen}`, { cause: e2 }); }
  }
  await until(async () => (await since(c)).some((e) => e.type === 'session.turn_ended' && e.session_id === id), 'the end of the turn', LONG);
  return note;
}
/** It knows what was said before the restart: the word is on its screen in capitals only as an answer. */
async function remembers(id) {
  await ready(id);
  const note = await turn(id, 'Write the name of my favourite fruit again, now in capital letters. Only the name.');
  const { tab } = rows().find((x) => x.session === id);
  await until(() => tabs('screen', tab).text.includes('PINEAPPLE'), `the fruit on its screen: ${tabs('screen', tab).text.slice(-300)}`, 15000);
  return note;
}
const all = (what, f) => Promise.all(agents.map((a) => step(`${a}: ${what}`, () => f(a))));

if (phase === 'first') {
  const ids = {};
  await all('at work in a terminal, and it learns something', async (agent) => {
    fs.mkdirSync(path.join(lab, agent), { recursive: true });
    ids[agent] = (await api.post('/v1/sessions', opening({ agent, view: 'terminal', folder: { root: 'home', path: `lab/${agent}` }, title: `The ${agent}`, mode: await free(agent) }))).session.id;
    await ready(ids[agent]);
    return turn(ids[agent], 'My favourite fruit is the pineapple. Say ok.');
  });
  await step('a chat, a shell and an agent parked by hand', async () => {
    const open = async (o) => (await api.post('/v1/sessions', opening({ folder: { root: 'home', path: 'lab' }, ...o }))).session.id;
    ids.chat = await open({ agent: agents[0], title: 'A chat' });
    ids.shell = await open({ agent: null, view: 'terminal' });
    ids.hand = await open({ agent: agents[0], view: 'terminal', title: 'By hand' });
    await until(async () => (await api.session(ids.hand)).state === 'idle', 'it to be ready', LONG);
    assert.equal((await api.act(ids.hand, 'actions', doing('park'))).session.state, 'parked');
  });
  fs.writeFileSync(kept, JSON.stringify({ ids, cursor: await cursor() }));
}
if (phase === 'second') {
  const { ids, cursor: c } = JSON.parse(fs.readFileSync(kept, 'utf8'));
  await all('at work again under the same id, with its name and what it knew', async (agent) => {
    const s = await until(async () => (await list()).find((x) => x.id === ids[agent] && x.state !== 'parked'), 'it to come back', LONG);
    assert.equal(s.title, `The ${agent}`);
    return remembers(s.id);
  });
  await step('the chat is there, the shell is an empty one in its folder, the one parked by hand waits, and each terminal is one', async () => {
    await until(async () => (await api.session(ids.chat)).state === 'idle', 'the chat', LONG);
    const now = await list();
    assert.deepEqual(['shell', 'hand'].map((k) => (now.find((s) => s.id === ids[k]) || {}).state || 'over'), ['idle', 'parked']);
    const shells = now.filter((s) => !s.agent).map((s) => s.id); // the box's own first one too
    assert.deepEqual(rows().filter((r) => r.kind !== 'chat').map((r) => r.session).sort(), [...agents.map((a) => ids[a]), ...shells].sort());
    const l = (await since(c)).filter((e) => e.session_id === ids.shell);
    assert.deepEqual(l.map((e) => e.type).filter((x) => x !== 'session.changed'), []);
  });
  await step('from now on they wait parked', async () => {
    const { revision } = await api.group('settings');
    await api.does('settings', 'set', null, { revision, values: { 'sessions.at_start': 'parked' } });
  });
}
if (phase === 'third') {
  const { ids } = JSON.parse(fs.readFileSync(kept, 'utf8'));
  const terminals = () => rows().filter((r) => r.kind !== 'chat' && r.agent);
  await step('all of them wait, with no terminal', async () => {
    await until(async () => { const now = await list(); return agents.every((a) => (now.find((s) => s.id === ids[a]) || {}).state === 'parked') && terminals().length === 0; }, 'them to be parked', LONG);
    await sleep(2000); // nothing to wait for: that none comes
    assert.equal(terminals().length, 0);
  });
  await all('resumed, it goes on', async (agent) => { await api.act(ids[agent], 'actions', doing('resume')); return remembers(ids[agent]); });
}
console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
