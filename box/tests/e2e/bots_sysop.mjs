// The Sysop with its real model, driven by bots-v1 only, and by the web port, as the Web Studio's panel asks it (bots_sysop.sh runs it in the box). Every answer
// of the service is checked against the contract by the client of the kit.
import { execFileSync } from 'node:child_process';
import { client as coreClient } from '../support/core/kit.mjs';
import { ask, assert, client, fold, fs, path, say, sleep, until } from '../support/bots/kit.mjs';
import { yes } from '../support/yes.mjs';

const [, , only = '', brain = 'auto'] = process.argv;
const HOME = process.env.HOME;
const LONG = 120000;
const api = client('/tmp/swarmbox/bots/bots.sock');
/** What the bots asked of the power of the box. */
const core = coreClient('/tmp/swarmbox/core/box.sock');
const asked = async (id) => (await core.group('power')).asked.find((a) => a.id === id);
let failed = 0;
async function step(name, f) {
  if (only && !name.includes(only)) return;
  const t = Date.now();
  try { const note = await f(); console.log('PASS', name, note ? `(${note})` : '', `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.stack).slice(0, 900), `${Date.now() - t} ms`); }
}
const sh = (...a) => execFileSync(a[0], a.slice(1), { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
const pidOf = (what) => Number(sh('pgrep', '-f', what).trim().split('\n')[0]);
const cursor = async () => (await api.get('/v1')).journal.head;
const since = async (c) => {
  const all = [];
  for (let more = true; more;) { const p = await api.get(`/v1/events?after=${c}`); all.push(...p.events); c = p.cursor; more = p.more; }
  return all;
};
const turn = async (id) => (await api.view()).turns.find((t) => t.id === id) || {};
const over = (id) => until(async () => { const t = await turn(id); return ['done', 'failed', 'stopped'].includes(t.state) && t; }, `the end of ${id}`, LONG);
const waits = (id) => until(async () => (await api.view()).threads.flatMap((t) => t.asks).find((a) => a.turn_id === id), `an ask of ${id}`, LONG);
/** Answers it, unless it was answered since it was read. */
const decide = async (id, decision) => { try { await api.to('answers', ask({ ask_id: id, decision })); return 1; } catch (err) { if (!/already_answered/.test(err.message)) throw err; return 0; } };
const tell = async (text, more) => (await api.says(text, more)).turn_id;
const settings = async (values) => { const { revision } = (await api.view()).blocks.settings; await api.patch('/v1/bots/sysop/settings', ask({ revision, values })); };

const { bot: first } = await api.view();
await step('a new box says it is not installed, and it works once it is', async () => {
  assert.deepEqual([first.state, first.installed, first.problem.code], ['off', false, 'not_installed']);
  assert.equal((await api.refused('threads/default/messages', say('hi'))).code, 'unavailable');
  sh('swarmbox-addon', 'install', 'sysop');
});
if (!first.installed) sh('swarmbox-addon', 'install', 'sysop');
await until(async () => (await api.view()).bot.state === 'idle', 'the bot ready', 60000);

if (brain !== 'auto') await settings({ brain });

await step('it answers, and who listens gets it word by word and holds the same view as who asks', async () => {
  const c = await cursor();
  const ws = await api.listen();
  ws.follow('bot', { bot_id: 'sysop', after: null }, 'v');
  ws.follow('live', { bot_id: 'sysop' }, 'l');
  const id = await tell('What is the capital of France? Answer with one word and do nothing in the box.');
  const t = await over(id);
  assert.equal(t.state, 'done', JSON.stringify(t.problem));
  assert.match(t.reply, /paris/i);
  const pieces = ws.of('l').filter((m) => m.op === 'live').flatMap((m) => m.events);
  assert.ok(pieces.some((p) => p.type === 'done' && /paris/i.test(p.data.text)), JSON.stringify(pieces.map((p) => p.type)));
  await until(async () => { const mine = fold(ws.of('v')); return JSON.stringify(mine.turns) === JSON.stringify((await api.view()).turns); });
  assert.deepEqual((await since(c)).filter((e) => e.type.startsWith('bot.turn')).map((e) => e.type), ['bot.turn_started', 'bot.turn_ended']);
  ws.close();
  return `${pieces.length} pieces`;
});

await step('it asks before it types in a terminal: refused it does not, allowed it does', async () => {
  await settings({ autonomy: 'confirm-all' });
  sh('swarmbox-tabs', 'open', '--cwd', path.join(HOME, 'lab'), '--name', 'work');
  const file = path.join(HOME, 'lab', 'made-by-it');
  const words = `In the tab named work, run exactly this command: touch ${file}`;
  const a = await tell(words);
  await decide((await waits(a)).id, 'deny');
  await until(async () => {
    const w = (await api.view()).threads.flatMap((t) => t.asks).find((x) => x.turn_id === a);
    if (w) await decide(w.id, 'deny');
    return ['done', 'failed', 'stopped'].includes((await turn(a)).state);
  }, 'the refused turn to end', LONG);
  assert.equal(fs.existsSync(file), false);
  const b = await tell(`I changed my mind, do it now. ${words}`);
  let asked = 0;
  await until(async () => {
    const w = (await api.view()).threads.flatMap((t) => t.asks).find((x) => x.turn_id === b);
    if (w) asked += await decide(w.id, 'allow');
    return ['done', 'failed', 'stopped'].includes((await turn(b)).state);
  }, 'the allowed turn to end', LONG);
  assert.equal(fs.existsSync(file), true);
  await settings({ autonomy: null });
  return `asked ${asked}`;
});

await step('what it is told to remember is in its memory and outlives the conversation', async () => {
  assert.equal((await over(await tell('Save a note called fruit that says: the favourite fruit of the owner is the jabuticaba.'))).state, 'done');
  const note = (await api.view()).blocks.memory.find((n) => /jabuticaba/i.test(n.preview));
  assert.ok(note, JSON.stringify((await api.view()).blocks.memory));
  await api.to('threads/default/actions', ask({ action: 'clear' }));
  assert.deepEqual((await api.view()).turns, []);
  assert.match((await over(await tell('What is my favourite fruit? One word.'))).reply, /jabuticaba/i);
  await api.to(`memory/${note.name}`, ask({ action: 'remove' }));
  assert.equal((await api.view()).blocks.memory.some((n) => n.name === note.name), false);
});

await step('a routine is made by words, runs, is paused and ends', async () => {
  assert.equal((await over(await tell('Create a schedule named Tick that every 60 seconds answers with the word tick and does nothing else.'))).state, 'done');
  const of = async () => (await api.view()).blocks.routines.find((r) => /tick/i.test(r.name));
  const r = await until(of, 'the routine', 5000);
  await until(() => asked('bots:schedule'), 'the box to know when to wake', 15000);
  await until(async () => (await of()).runs.all >= 1, 'its first run', LONG);
  await api.to(`routines/${r.id}`, ask({ action: 'pause' }));
  assert.equal((await of()).state, 'paused');
  await api.to(`routines/${r.id}`, ask({ action: 'cancel' }));
  assert.equal((await of()).state, 'ended');
  await until(async () => !(await asked('bots:schedule')), 'the box to have nothing to wake for', 15000);
  return `every ${r.every} s`;
});

await step('a command in a terminal ends while the engine is down: who asked to be told is told, once', async () => {
  const id = await tell('In the tab named work run exactly this command: sleep 20. When it ends, tell me the word finished and nothing else.');
  await over(id);
  const engine = () => Number(fs.readFileSync('/tmp/swarmbox/sysop/serve.pid', 'utf8'));
  const was = engine();
  const seen = () => Object.values(JSON.parse(fs.readFileSync('/tmp/swarmbox/sysop/feed.json', 'utf8')).known).filter((s) => s.agent === 'shell').map((s) => s.state);
  await until(() => seen().includes('working'), 'the feed to say that a command runs', 15000);
  process.kill(was, 'SIGKILL');
  await until(() => { try { return engine() !== was; } catch (_) { return false; } }, 'the engine back', 60000);
  const told = async () => (await api.view()).turns.filter((t) => t.id !== id && /finished/i.test(t.reply || ''));
  await until(async () => (await told()).length, 'the word', LONG);
  await sleep(8000);
  assert.equal((await told()).length, 1);
  assert.ok(!seen().includes('working'));
});

await step('an agent in a terminal gets its name from what it was asked, and the box says what it waits for', async () => {
  const open = ask({ agent: 'claude', view: 'terminal', folder: { root: 'home', path: 'lab' }, worktree: null, mode: null, model: null, title: null, resume: null, context: true, keep: true, message: null });
  const { session: { id } } = await core.good('POST', '/v1/sessions', open);
  const now = async () => { const x = await core.session(id); return x.session || x; };
  await until(async () => (await now()).state === 'idle', 'the agent ready', LONG);
  await core.act(id, 'messages', ask({ when: 'now', content: { text: 'I am choosing the paint of my garden fence. Use AskUserQuestion to ask whether I prefer red or blue, and wait for my answer.', images: [] } }));
  const s = await until(async () => { const x = await now(); return x.state === 'waiting' && x.waits_for && x; }, 'its question', LONG);
  assert.match(s.waits_for, /red|blue|colou?r|paint|fence/i);
  const named = await until(async () => { const x = await now(); return x.title && !/^(claude|lab)/i.test(x.title) && x; }, 'its name', LONG);
  await core.act(id, 'actions', ask({ action: 'close' }));
  return `${named.title} · ${s.waits_for}`;
});

await step('an agent that begins in a repository has read what the Sysop wrote of it', async () => {
  const dir = path.join(HOME, 'lab/pond');
  fs.mkdirSync(path.join(dir, 'src'), { recursive: true });
  fs.writeFileSync(path.join(dir, 'README.md'), '# Pond\n\nCounts the birds of a pond from a camera.\n\n## Tests\n\nRun every test with `make quokka-check`. There is no other way to run them.\n');
  fs.writeFileSync(path.join(dir, 'Makefile'), 'quokka-check:\n\tpython3 -m unittest\n');
  fs.writeFileSync(path.join(dir, 'src/count.py'), 'def count(birds):\n    return len(birds)\n');
  const git = (...a) => sh('git', '-C', dir, '-c', 'user.name=Lab', '-c', 'user.email=lab@example.invalid', ...a);
  git('init', '-q'); git('add', '.'); git('commit', '-qm', 'The pond');
  const notes = [];
  for (const agent of ['claude', 'codex', 'agy']) {
    const t = Date.now();
    const free = ((await core.get('/v1')).agents.find((a) => a.id === agent).modes.find((m) => m.role === 'bypass') || {}).id || null;
    const { session: { id } } = await core.good('POST', '/v1/sessions', ask({ agent, view: 'terminal', folder: { root: 'home', path: 'lab/pond' }, worktree: null, mode: free, model: null, title: null, resume: null, context: true, keep: true, message: null }));
    const { tab } = JSON.parse(sh('swarmbox-tabs', 'watch', '--once')).tabs.find((x) => x.session === id);
    const screen = () => JSON.parse(sh('swarmbox-tabs', 'screen', tab)).text;
    await until(async () => ['idle', 'waiting'].includes((await core.session(id)).state), `${agent} ready`, LONG);
    if ((await core.session(id)).state === 'waiting') await yes(tab);
    await until(async () => (await core.session(id)).state === 'idle', `${agent} idle`, LONG);
    notes.push(`${agent} ${Math.round((Date.now() - t) / 1000)} s`);
    await core.act(id, 'messages', ask({ when: 'now', content: { text: 'From what you were told of this repository, without reading a file or running anything: which make target runs its tests? If you were not told, say UNKNOWN.', images: [] } }));
    await until(() => /quokka-check/.test(screen()) || (/UNKNOWN/.test(screen().split('say UNKNOWN').pop()) && assert.fail(`${agent} was told nothing`)), `the answer of ${agent}: ${screen().slice(-600)}`, LONG);
    await core.act(id, 'actions', ask({ action: 'close' }));
  }
  return notes.join(', ');
});

await step('a turn is stopped; another waits for its end', async () => {
  const a = await tell('Count slowly: use wait to wait 100 seconds for the text NEVER in the tab named work, then say done.');
  await until(async () => (await turn(a)).steps?.length || (await turn(a)).doing, 'it at work', LONG);
  await until(() => asked('bots:work'), 'the box to be held for it', 15000);
  await api.to('threads/default/actions', ask({ action: 'stop', turn_id: a }));
  assert.equal((await over(a)).state, 'stopped');
  await until(async () => !(await asked('bots:work')), 'the box to be let go', 15000);
});

await step('the service of the bots is killed in the middle of a turn: the turn goes on, nothing is lost or told twice', async () => {
  const c = await cursor();
  const body = say('Use wait to wait 8 seconds for the text NEVER in the tab named work, then reply with the word survived.');
  const { turn_id: id } = await api.to('threads/default/messages', body);
  await until(async () => (await turn(id)).state === 'running', 'the turn begun', LONG);
  const pid = pidOf('bots/main.mjs');
  process.kill(pid, 'SIGKILL');
  const again = async (f) => { for (const end = Date.now() + 20000; ;) try { return await f(); } catch (err) { if (Date.now() > end) throw err; await sleep(100); } };
  assert.equal((await again(() => api.to('threads/default/messages', body))).turn_id, id, 'the same request is the same turn');
  const t = await over(id);
  assert.match(t.reply, /survived/i);
  assert.deepEqual((await since(c)).filter((e) => e.type.startsWith('bot.turn')).map((e) => e.type), ['bot.turn_started', 'bot.turn_ended']);
});

await step('its model is a closed session of the box that no list shows; its process and the Chat engine killed, the conversation goes on', async () => {
  assert.match((await over(await tell('The password of today is tangerine. Reply with the word noted and do nothing else.'))).reply, /noted/i);
  const model = (await core.get('/v1/sessions')).sessions.filter((s) => s.owner && s.owner.service === 'bots' && s.owner.id === 'sysop-default');
  assert.deepEqual(model.map((s) => [s.listed, s.view]), [[false, 'chat']]);
  if (brain !== 'auto') assert.equal(model[0].agent, brain);
  const home = `${HOME}/.local/state/swarmbox/chat/`;
  const inside = () => sh('bash', '-c', 'for p in /proc/[0-9]*; do tr "\\0" "\\n" < $p/environ 2>/dev/null | grep -q "^HOME=.*/chat/.*/home$" && echo "${p#/proc/}"; done; true').trim().split('\n').filter(Boolean).map(Number);
  assert.ok(fs.existsSync(home) && inside().length, 'its process');
  for (const p of inside()) { try { process.kill(p, 'SIGKILL'); } catch (_) { /* it went with the one before */ } }
  assert.match((await over(await tell('What is the password of today? Reply with that word and do nothing else.'))).reply, /tangerine/i);
  const cut = await tell('Use wait to wait 8 seconds for the text NEVER in the tab named work, then reply with the word lantern.');
  await until(async () => ((await turn(cut)).steps || []).length > 0, 'its first call', LONG);
  process.kill(pidOf('swarmbox/chat/main.mjs'), 'SIGKILL');
  const t = await over(cut);
  assert.equal(t.state, 'done', JSON.stringify(t.problem));
  assert.match(t.reply, /lantern/i);
  return model[0].agent;
});

await step('the engine is killed in the middle of a turn: the turn ends and says why, the engine comes back, and it answers', async () => {
  const engine = () => Number(fs.readFileSync('/tmp/swarmbox/sysop/serve.pid', 'utf8'));
  const was = engine();
  const cut = await tell('Use wait to wait 10 seconds for the text NEVER in the tab named work, then reply with the word lost.');
  await until(async () => (await turn(cut)).state === 'running', 'the turn begun', LONG);
  process.kill(was, 'SIGKILL');
  const t = await over(cut);
  assert.notEqual(t.state, 'done');
  assert.ok(t.problem || t.stopped_by, JSON.stringify(t));
  await until(async () => (await api.view()).bot.state === 'idle' && engine() !== was, 'it back', 60000);
  assert.match((await over(await tell('Reply with the word banana and do nothing else.'))).reply, /banana/i);
  return `${t.state}, ${t.problem ? t.problem.code : t.stopped_by}`;
});

await step('the panel of the Web Studio asks and shows it: the same service, at the web port', async () => {
  const at = 'http://127.0.0.1:7681';
  const get = async (where) => (await fetch(at + where)).json();
  assert.equal((await get('/bots/v1/bots/sysop')).bot.id, 'sysop');
  const post = (origin) => fetch(`${at}/bots/v1/bots/sysop/threads/default/messages`, { method: 'POST', headers: { 'Content-Type': 'application/json', Origin: origin }, body: JSON.stringify(say('Which word do you answer? Answer with the word studio.')) });
  assert.equal((await post('http://elsewhere.example')).status, 403, 'a page of elsewhere');
  const r = await post(at);
  const o = await r.json();
  assert.equal(r.status, 200, JSON.stringify(o));
  assert.match((await over(o.turn_id)).reply, /studio/i);
});

console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
