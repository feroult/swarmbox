// The power of the box with real agents, by the command and box-v1 (power.sh runs it in the box, before and after it was frozen).
//   node power.mjs before|after AGENT...
import { execFileSync, spawnSync } from 'node:child_process';
import { assert, client, doing, fs, opening, path, say, sleep, until } from '../support/core/kit.mjs';

const [, , phase, ...agents] = process.argv;
const api = client('/tmp/swarmbox/core/box.sock');
const lab = path.join(process.env.HOME, 'lab');
const kept = path.join(lab, 'power.json');
const LONG = 120000;
const tabs = (...a) => JSON.parse(execFileSync('swarmbox-tabs', a, { encoding: 'utf8' }));
const power = (tab, ...a) => { const r = spawnSync('swarmbox', ['power', ...a, '--json'], { encoding: 'utf8', env: { ...process.env, HC_TERMINAL_ID: tab || '' } }); return { rc: r.status, ...(r.stdout ? { o: JSON.parse(r.stdout) } : { err: r.stderr }) }; };
const rows = () => tabs('watch', '--once').tabs;
const tabOf = (id) => rows().find((x) => x.session === id).tab;
const screen = (id) => tabs('screen', tabOf(id)).text;
const cursor = async () => (await api.get('/v1/sessions')).cursor;
const since = async (c) => { const all = []; for (let more = true; more;) { const p = await api.get(`/v1/events?after=${c}`); all.push(...p.events); c = p.cursor; more = p.more; } return all; };
const ends = async (c, id) => (await since(c)).filter((e) => e.type === 'session.turn_ended' && e.session_id === id).length;
const free = async (id) => ((await api.get('/v1')).agents.find((a) => a.id === id).modes.find((m) => m.role === 'bypass') || {}).id || null;
let failed = 0;
async function step(name, f) {
  const t = Date.now();
  try { const note = await f(); console.log('PASS', name, note ? `(${note})` : '', `${Date.now() - t} ms`); } catch (err) { failed += 1; console.log('FAIL', name, String(err.message).slice(0, 3000), `${Date.now() - t} ms`); }
}
async function ready(id) {
  await until(async () => ['idle', 'waiting'].includes((await api.session(id)).state), 'the agent to be ready', LONG);
  if ((await api.session(id)).state !== 'waiting') return;
  const tab = tabOf(id);
  if (!/❯[^\n]*Yes/.test(tabs('screen', tab).text)) tabs('send', tab, '--input', '{Down}');
  await until(() => /❯[^\n]*Yes/.test(tabs('screen', tab).text), 'the choice of yes');
  tabs('send', tab, '--input', '{Enter}');
  await until(async () => (await api.session(id)).state === 'idle', 'idle', LONG);
}
async function open(agent, title) {
  const folder = `lab/${agent}-${title.length}`;
  fs.mkdirSync(path.join(process.env.HOME, folder), { recursive: true });
  const { id } = (await api.post('/v1/sessions', opening({ agent, view: 'terminal', folder: { root: 'home', path: folder }, title, mode: await free(agent) }))).session;
  await ready(id);
  return id;
}
async function turn(id, text) {
  const c = await cursor();
  await api.act(id, 'messages', say(text));
  await until(() => ends(c, id), 'the end of the turn', 180000);
}
const said = async (id, word) => until(() => screen(id).includes(word), `${word} on its screen: ${screen(id).slice(-300)}`, LONG);
const all = (what, f) => Promise.all(agents.map((a) => step(`${a}: ${what}`, () => f(a))));

if (phase === 'before') {
  const ids = {};
  await all('it asks the box to carry on in 15 s, and gets its message once', async (agent) => {
    ids[agent] = await open(agent, `The ${agent}`);
    const c = await cursor();
    const w = power(tabOf(ids[agent]), 'wake', '--in', '15s', 'Write the word banana in capital letters. Only the word.');
    assert.equal(w.rc, 0, JSON.stringify(w));
    assert.equal(w.o.session_id, ids[agent]);
    try { await until(() => ends(c, ids[agent]), 'its turn', LONG); } catch (err) { throw new Error(`${err.message}; ${JSON.stringify(await api.session(ids[agent]))} ${JSON.stringify((await since(c)).filter((e) => e.session_id === ids[agent]).map((e) => [e.type, (e.data.session || {}).state]))} its screen: ${screen(ids[agent]).replace(/\s*\n\s*\n+/g, '\n').slice(-900)}`, { cause: err }); }
    await said(ids[agent], 'BANANA');
    await sleep(12000); // nothing to wait for: that it does not come again
    assert.equal(await ends(c, ids[agent]), 1);
    assert.ok(!(await api.group('power')).asked.some((a) => a.id === w.o.id));
  });
  if (agents.includes('claude')) {
    let id;
    await step('claude: a command it left in the background is a wait that the box guesses', async () => {
      id = await open('claude', 'Waits');
      await turn(id, 'Run `sleep 240; echo deploy-ok` with the Bash tool, run_in_background true, and no other command. Reply "ok" and end your turn.');
      const s = await until(async () => { const p = await api.group('power'); return p.awake.some((a) => a.kind === 'wait' && a.session_id === id) && p; }, 'the wait');
      return s.awake.find((a) => a.kind === 'wait').what;
    });
    await step('claude: its hooks tell its monitor and the time of its scheduled prompt', async () => {
      const flag = path.join(lab, 'flag');
      await turn(id, `Do exactly this, then reply "ok": (1) Monitor: an until-loop waiting for the file ${flag} (sleep 5), timeout 600000; (2) CronCreate, recurring false, for the minute 30 minutes from now (run \`date\` first), prompt "say: cron".`);
      const p = await until(async () => { const o = await api.group('power'); return o.next_wake && /prompt at a time/.test(o.next_wake.what) && o; }, `the prompt: ${JSON.stringify(await api.group('power'))}`);
      assert.ok(p.awake.some((a) => /monitor/.test(a.what)), JSON.stringify(p.awake));
      assert.ok(Math.abs(Date.parse(p.next_wake.at) - Date.now() - 1800000) < 180000, p.next_wake.at);
      assert.ok(!fs.readFileSync(path.join(process.env.HOME, '.local/state/swarmbox/core/power.json'), 'utf8').includes('say: cron'), 'a prompt was kept');
    });
    await step('claude: they end with its session', async () => {
      await api.act(id, 'actions', doing('close'));
      await until(async () => { const p = await api.group('power'); return !p.next_wake && !p.awake.some((a) => a.kind === 'wait'); }, 'no wait');
    });
  }
  await step('the machine is refused while something holds the box, and learns only the minute of a wake', async () => {
    const h = power(null, 'hold', '10m', 'a secret reason');
    const w = power(tabOf(ids[agents[0]]), 'wake', '--in', '2h', 'a secret text');
    const p = power(null, 'prepare');
    assert.deepEqual([p.o.verdict, p.o.next_wake_at.endsWith(':00Z'), JSON.stringify(p.o).includes('secret')], ['veto', true, false]);
    assert.equal(power(null, 'release', h.o.id).rc + power(null, 'release', w.o.id).rc, 0);
  });
  const c = await cursor();
  for (const a of agents) assert.equal(power(tabOf(ids[a]), 'wake', '--in', '50s', 'Write the word cherry in capital letters. Only the word.').rc, 0);
  fs.writeFileSync(kept, JSON.stringify({ ids, cursor: c }));
}
if (phase === 'after') {
  const { ids, cursor: c } = JSON.parse(fs.readFileSync(kept, 'utf8'));
  await step('the box tells once that it was away', async () => {
    const [e] = await until(async () => { const l = (await since(c)).filter((x) => x.type === 'box.resumed'); return l.length && l; }, 'the word');
    const away = Date.parse(e.at) - Date.parse(e.data.slept_from);
    assert.ok(away > 90000 && away < 130000, `${away} ms`);
  });
  await all('the message whose time passed meanwhile comes, once', async (agent) => {
    await until(() => ends(c, ids[agent]), 'its turn', LONG);
    await said(ids[agent], 'CHERRY');
    await sleep(12000);
    assert.equal(await ends(c, ids[agent]), 1);
  });
  await step('and nothing more is told', async () => {
    assert.equal((await since(c)).filter((x) => x.type === 'box.resumed').length, 1);
    assert.deepEqual((await api.group('power')).asked, []);
  });
}
console.log(failed ? `${failed} FAILED` : 'ALL PASS');
process.exit(failed ? 1 : 0);
