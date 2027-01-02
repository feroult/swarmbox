// The conformance suite of a chat adapter: the same cases for every agent, against its real program and a scripted model (models.mjs).
// An agent that does not pass has no Chat.
//   node conformance.mjs AGENT SOCKET LAB [only]     prints one line per case; exit 1 when one failed. LAB is an empty folder: each group works in a Git
//   repository of its own there
// CHAT_TERMINAL=1: also the cases that open the agent's own screen (a box with herdr-core). CHAT_STATE: the engine's state folder.
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import { Window, api, need, sleep, textOf, toolOf } from './client.mjs';

const [, , agent, socket, lab, only] = process.argv;
const a = api(socket);
const PNG = 'iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKElEQVR4nO3NsQ0AAAzCMP5/un0CNkuZ41wybXsHAAAAAAAAAAAAxR4yw/wuPL6QkAAAAABJRU5ErkJggg==';
const about = need((await a.get('/v1/agents')).agents.find((x) => x.id === agent), `${agent} has no chat here`);
const role = (r) => (about.modes.find((m) => m.role === r) || {}).id;
const terminal = process.env.CHAT_TERMINAL === '1';

const results = [];
async function run(name, f) {
  if (only && !name.includes(only)) return;
  const t = Date.now();
  try {
    const note = await f();
    const na = note === 'n/a';
    results.push({ name, ok: true, na });
    console.log(na ? 'N/A ' : 'PASS', name, note && !na ? `(${note})` : '', `${Date.now() - t} ms`);
  } catch (err) {
    results.push({ name, ok: false });
    console.log('FAIL', name, err.message);
  }
}
const mine = [];
function repo(name) {
  const cwd = `${lab}/${name}`;
  const git = (...x) => execFileSync('git', ['-C', cwd, '-c', 'user.name=t', '-c', 'user.email=t@t', ...x], { encoding: 'utf8' });
  fs.mkdirSync(cwd, { recursive: true });
  fs.writeFileSync(`${cwd}/calc.py`, 'def add(a, b):\n    return a + b\n');
  git('init', '-q');
  git('add', '.');
  git('commit', '-qm', 'first');
  return { cwd, git, clean: () => { git('checkout', '-q', '.'); git('clean', '-fdq', '-e', '.claude'); } };
}
async function chat(cwd, o = {}) {
  const { id } = await a.post('/v1/chats', { agent, cwd, mode: about.ask, ...o });
  mine.push(id);
  const c = await new Window(a, id).open();
  await c.until((x) => x.info.models.length || x.info.error, 20000, 'the agent');
  need(!c.info.error, `it did not start: ${c.info.error}`);
  return c;
}
const mode = async (c, m) => { await c.call('mode', { mode: m }); await c.until((x) => x.info.mode === m && x.info.proc, 12000, `mode ${m}`); };
// Say something in a terminal and wait for its answer. An agent that starts, or asks whether it trusts the folder, may eat the first words.
async function tell(tab, text) {
  const screen = () => { try { return JSON.parse(execFileSync('swarmbox-tabs', ['screen', tab], { encoding: 'utf8' })).text; } catch (_) { return ''; } };
  await sleep(2500);
  for (let i = 0; i < 4; i++) {
    try { execFileSync('swarmbox-tabs', ['send', tab, '--run', text], { stdio: 'pipe' }); } catch (_) {}
    for (let k = 0; k < 20; k++) { if (screen().includes(`You said: ${text}`)) return; await sleep(200); }
  }
  throw new Error(`no answer in the terminal: ${screen().replace(/\s*\n\s*/g, '\n').slice(-900)}`);
}
const editMode = (c) => role('edits') || (c.info.modes.find((m) => /edit/i.test(m.id)) || {}).id;

const groups = [
  async () => {
    const { cwd, git, clean } = repo('g1');
    const c = await chat(cwd);
    await run('an answer, as it is written', async () => {
      await c.say('story one');
      await c.until((x) => x.items.at(-1).type === 'text' && x.items.at(-1).text.length > 20);
      need(c.items.at(-1).live, 'not live');
      const l = await c.done(20000);
      need(textOf(l).includes('Step 4') && !l.some((i) => i.live), 'cut text');
      return `${c.grew} pieces`;
    });
    await run('thinking', async () => {
      await c.say('think');
      const l = await c.done();
      need((l.find((i) => i.type === 'thought') || {}).text?.includes('First I look'), 'no thought');
      need(textOf(l) === 'I thought about it.', textOf(l));
    });
    await run('a command: allowed', async () => {
      await c.say('run echo hi there > made.txt && cat made.txt');
      const q = await c.asked();
      need(q.kind === 'permission' && /echo hi there/.test(q.command), q);
      await c.answer(q, { option: q.options.find((o) => o.role === 'allow').id });
      const t = toolOf(await c.done(), 'execute');
      need(t.status === 'done' && /hi there/.test(t.output), t);
    });
    await run('a command: denied', async () => {
      await c.say('run echo no > no.txt');
      const q = await c.asked();
      await c.answer(q, { option: q.options.find((o) => o.role === 'deny').id });
      const l = await c.done();
      need(!fs.existsSync(`${cwd}/no.txt`), 'it ran');
      need(toolOf(l, 'execute').status === 'denied', toolOf(l));
    });
    await run('an edit: its diff before and after', async () => {
      await c.say('edit it');
      const q = await c.asked();
      need(q.diffs && q.diffs[0].hunks[0].lines.some((x) => /^\+.*None/.test(x)), q);
      await c.answer(q, { option: q.options.find((o) => o.role === 'allow').id });
      const d = (await c.done()).filter((i) => i.type === 'tool').at(-1);
      need(d.status === 'done' && d.diffs[0].hunks[0].lines.some((x) => x === ' def add(a, b):'), d);
      need(git('diff').includes('raise ValueError'), 'the file is as it was');
    });
    await run('a new file', async () => {
      await c.say('create one');
      const q = await c.asked();
      await c.answer(q, { option: q.options.find((o) => o.role === 'allow').id });
      need(toolOf(await c.done(), 'edit').diffs[0].hunks[0].lines.every((x) => x[0] === '+'), 'not all new');
    });
    await run('a question: an option', async () => {
      await c.say('ask me');
      const q = await c.asked();
      need(q.kind === 'question' && q.questions[0].options.length === 2, q);
      await c.answer(q, { answers: { [q.questions[0].id]: q.questions[0].options[1].id } });
      const l = await c.done();
      need(/Green/.test(JSON.stringify(toolOf(l).answers)) && /Green/.test(textOf(l) + toolOf(l).output), l);
    });
    await run('a question: own words', async () => {
      await c.say('ask me');
      const q = await c.asked();
      await c.answer(q, { answers: { [q.questions[0].id]: 'Purple, please' } });
      const l = await c.done();
      need(/Purple/.test(textOf(l) + toolOf(l).output), l);
    });
    await run('a question: closed', async () => {
      await c.say('ask me');
      await c.answer(await c.asked(), { option: 'cancel' });
      await c.done();
    });
    await run('a picture', async () => {
      await c.say('look', { images: [{ mime: 'image/png', data: PNG }] });
      const l = await c.done();
      need(l[0].images.length === 1 && /can see the picture/.test(textOf(l)), l);
    });
  },
  async () => {
    const { cwd } = repo('g2');
    const c = await chat(cwd);
    await run('stop while it writes', async () => {
      await c.say('story two');
      await c.until((x) => x.items.at(-1).type === 'text' && x.items.at(-1).text.length > 20);
      const t = Date.now();
      await c.call('stop');
      const l = await c.done();
      need(l.some((i) => i.type === 'notice' && i.code === 'stopped'), 'no word of it');
      need(!l.some((i) => i.live), 'still live');
      return `${Date.now() - t} ms`;
    });
    await run('stop a command', async () => {
      await mode(c, about.bypass);
      await c.say('run sleep 20');
      await c.until((x) => ['pending', 'running'].includes(x.items.at(-1).status));
      await sleep(400);
      await c.call('stop');
      need(!['pending', 'running'].includes(toolOf(await c.done()).status), 'still running');
    });
    await run('stop with a request open', async () => {
      await mode(c, about.ask);
      await c.say('run echo zz > zz.txt');
      await c.asked();
      await c.call('stop');
      await c.done();
      need(!fs.existsSync(`${cwd}/zz.txt`), 'it ran');
    });
    await run('a message after a stop', async () => {
      await c.say('hello again');
      need(/hello again/.test(textOf(await c.done())), 'no answer');
    });
    await run('a message during a turn', async () => {
      await c.say('story three');
      await c.until((x) => x.items.at(-1).type === 'text');
      const { mark } = c;
      const { id } = await c.call('prompt', { text: 'second one' });
      const at = () => (c.items.find((i) => i.id === id) || {}).delivery;
      await c.until((x) => (about.can.steer ? at() === 'sent' : x.wants.has(id)), 1000, 'the word that it waits');
      await c.done(25000);
      const l = c.items.slice(mark);
      need(/You said: second one/.test(textOf(l)) && /Step 4/.test(textOf(l)), textOf(l));
      const it = c.items.find((i) => i.id === id);
      need(about.can.steer ? it.delivery === 'read' && it.steered : !it.delivery, it);
      need(c.items.indexOf(it) < c.items.findIndex((i) => /You said: second one/.test(i.text || '')), 'answered above it');
    });
    await run('a message during a turn that is stopped', async () => {
      await c.say('long four');
      await c.until((x) => x.items.at(-1).type === 'text');
      const { id } = await c.call('prompt', { text: 'marker four' });
      await c.until((x) => x.wants.has(id) || x.items.some((i) => i.id === id), 12000, 'its message');
      await sleep(300);
      await c.call('stop');
      await c.done(20000);
      const at = () => c.items.find((i) => i.id === id).delivery;
      const was = at();
      need(['read', 'later', 'lost'].includes(was), was);
      await c.say('recall');
      const told = /marker four/.test(textOf(await c.done())); // what the model really has
      need(told === (was !== 'lost'), `${was}, and its model ${told ? 'has' : 'does not have'} it`);
      need(at() === (was === 'later' ? 'read' : was), at());
      return was;
    });
    await run('a message while a request is open', async () => {
      await mode(c, about.ask);
      await c.say('run echo yy > yy.txt');
      const q = await c.asked();
      const { id } = await c.call('prompt', { text: 'after the answer' });
      await sleep(300);
      need(c.asks.size && !c.items.some((i) => i.type === 'notice' && i.level === 'error' && i.at > q.at), 'it was refused');
      await c.answer(q, { option: q.options.find((o) => o.role === 'allow').id });
      await c.done();
      const it = c.items.find((i) => i.id === id);
      need(it && (!it.delivery || it.delivery === 'read'), it);
      await c.say('recall');
      need(/after the answer/.test(textOf(await c.done())), 'its model never had it');
    });
    await run('a command of the adapter during a turn', async () => {
      await mode(c, about.bypass);
      await c.say('run sleep 2; echo slept');
      await c.until((x) => ['pending', 'running'].includes(x.items.at(-1).status));
      const t = Date.now();
      const id = await c.say('/usage');
      await c.until((x) => x.items.some((i) => i.id === `${id}:answer` && i.text), 6000, 'the usage');
      const ms = Date.now() - t;
      need(c.info.turn, 'it waited for the turn');
      need(/Context/.test(c.items.find((i) => i.id === `${id}:answer`).text), c.items.at(-1));
      const l = await c.done();
      need(/slept/.test(textOf(l) + JSON.stringify(c.items.slice(-6))), 'the turn was cut');
      return `${ms} ms`;
    });
    await run('an error of the model', async () => {
      await c.say('fail now');
      const l = await c.done(20000);
      need(l.some((i) => /refused this/.test(i.text || '')), l);
      await c.say('hello');
      need(/hello/.test(textOf(await c.done())), 'dead after it');
    });
    await run('two tools at once', async () => {
      if (!about.can.helpers) return 'n/a';
      await mode(c, about.bypass);
      await c.say('both');
      const l = await c.done();
      need(l.filter((i) => i.type === 'tool' && i.status === 'done').length === 2, l);
    });
  },
  async () => {
    const { cwd, clean } = repo('g3');
    const c = await chat(cwd);
    await run('the models: a list, and a change', async () => {
      const concrete = c.info.models.filter((x) => x.id !== 'auto');
      if (concrete.length < 2) return 'n/a';
      const m = need(concrete.find((x) => /hydrogen-low|haiku/.test(x.id)) || concrete.find((x) => x.id !== c.info.model), concrete);
      await c.call('model', { model: m.id });
      await c.until((x) => x.info.model === m.id);
      return `${c.info.models.length} models`;
    });
    await run('the effort', async () => {
      const m = c.info.models.find((x) => /neon-high|sonnet|gpt-|grok-4\.6/.test(x.id))
        || c.info.models.find((x) => Array.isArray(x.efforts) && x.efforts.includes('low'))
        || c.info.models.find((x) => x.id !== c.info.model);
      if (m && m.id !== c.info.model) {
        await c.call('model', { model: m.id });
        await c.until((x) => x.info.model === m.id, 9000, 'model change');
      }
      if (!c.info.efforts.includes('low')) {
        await c.until((x) => x.info.efforts.includes('low'), 3000).catch(() => {});
      }
      if (!c.info.efforts.includes('low')) return 'n/a';
      await c.call('effort', { effort: 'low' });
      await c.until((x) => x.info.effort === 'low');
    });
    await run('ask, accept edits, auto-approve', async () => {
      const em = editMode(c);
      if (em) {
        await mode(c, em);
        await c.say('edit it');
        need((await c.done()).filter((i) => i.kind === 'edit').at(-1).status === 'done', 'it asked for an edit');
        clean();
      }
      await mode(c, about.bypass);
      await c.say('run echo free > yy.txt && cat yy.txt');
      need(/free/.test(toolOf(await c.done()).output), 'not free');
      need(only || !c.info.efforts.includes('low') || c.info.effort === 'low', 'the effort was lost');
    });
    await run('auto-approve keeps what the user denied', async () => {
      if (agent !== 'opencode') return 'n/a'; // the rule is in its config (real.sh)
      await c.say('run touch forbidden.txt');
      await c.done();
      need(!fs.existsSync(`${cwd}/forbidden.txt`), 'it ran');
    });
    await run('a review, and a skill by its name', async () => {
      if (agent !== 'codex') return 'n/a'; // its server reads no "/" in a message
      await c.say('/review');
      const l = await c.done(20000);
      need(l.length && !c.info.error, l);
      await c.say('/greet');
      need(/You said/.test(textOf(await c.done())), 'no answer');
      need(c.info.commands.some((x) => x.name === 'greet'), c.info.commands);
      const dump = fs.readFileSync(process.env.MODELS_DUMP, 'utf8');
      need(dump.includes('SKILL_MARKER_9K'), 'the model never got the skill');
      need(/review/i.test(dump.split('\n').find((x) => /uncommitted|staged/i.test(x)) || ''), 'no review was asked');
    });
    await run('a plan, refused and approved', async () => {
      if (!about.can.plan) return 'n/a';
      await mode(c, role('plan'));
      await c.say('plan it');
      let q = await c.asked();
      need(q.kind === 'plan' && /The plan/.test(q.text), q);
      await c.answer(q, { option: q.options.find((o) => o.role === 'plan_keep' || o.role === 'deny').id, text: 'shorter' });
      await c.done();
      need(c.info.mode === role('plan'), c.info.mode);
      await c.say('plan it');
      q = await c.asked();
      const approve = q.options.find((o) => o.role === 'plan_edits' || o.role === 'plan_ask' || o.role === 'allow');
      await c.answer(q, { option: approve.id });
      await c.done();
      await c.until((x) => x.info.mode !== role('plan'));
    });
    await run('its own commands', async () => {
      if (!c.info.commands.length) return 'n/a';
      need(!c.info.commands.some((x) => x.name === 'login'), 'a command that only works in the terminal');
      if (c.info.commands.some((x) => x.name === 'compact')) {
        await c.say(c.info.commands.some((x) => x.name === 'context') ? '/context' : '/compact');
        await c.done(15000);
      }
      return `${c.info.commands.length} commands`;
    });
    await run('the context, and the cost', async () => {
      await c.until((x) => x.info.context && x.info.context.size > 0);
      if (about.can.cost) need(c.info.cost > 0, 'no cost');
    });
    await run('a helper agent', async () => {
      if (!about.can.helpers) return 'n/a';
      await mode(c, about.bypass);
      await c.say('helper');
      await c.done(15000);
      await c.until((x) => x.items.some((i) => i.parent), 6000, 'a step of the helper');
    });
    await run('a background job', async () => {
      if (!about.can.tasks) return 'n/a';
      await c.say('background job');
      await c.until((x) => x.info.tasks.length, 6000, 'the job');
      await c.until((x) => !x.info.tasks.length, 9000, 'its end');
      await sleep(300);
      await c.done();
    });
    await run('/clear', async () => {
      if (!c.info.commands.some((x) => x.name === 'clear')) return 'n/a';
      await c.call('prompt', { text: '/clear' });
      await c.until((x) => x.items.some((i) => i.code === 'cleared'), 6000, 'an empty chat');
      await sleep(300);
      await c.say('recall');
      need(!/helper/.test(textOf(await c.done())), 'it remembers');
    });
  },
  async () => {
    const { cwd } = repo('g4');
    const c = await chat(cwd, { mode: about.bypass });
    await run('asleep and awake, with its memory', async () => {
      await c.say('alpha one');
      await c.done();
      await c.call('sleep');
      await c.until((x) => !x.info.proc);
      const n = c.items.length;
      const t = Date.now();
      await c.say('recall');
      need(/alpha one/.test(textOf(await c.done())), 'no memory');
      need(c.items.length === n + 2, `the history doubled: ${n}, ${c.items.length}`);
      return `${Date.now() - t} ms with the answer`;
    });
    await run('a window comes back', async () => {
      c.close();
      const { full } = c;
      await c.call('prompt', { text: 'beta two' });
      await sleep(500);
      await c.open();
      await c.until((x) => /You said: beta two/.test(textOf(x.items)));
      await c.done();
      need(c.full === full, 'all of it was sent again');
      const d = await new Window(a, c.id).open();
      const view = (x) => JSON.stringify(x.items.map((i) => [i.id, i.type, i.text, i.status]));
      need(view(c) === view(d), 'two windows differ');
      d.close();
    });
    await run('from chat to terminal, and back', async () => {
      if (!terminal) return 'n/a';
      const screen = () => { try { return JSON.parse(execFileSync('swarmbox-tabs', ['screen', c.info.tab], { encoding: 'utf8' })).text; } catch (_) { return ''; } };
      const shows = async (re, what) => { for (let i = 0; i < 80; i++) { if (re.test(screen())) return; await sleep(200); } throw new Error(`the terminal does not show ${what}: ${screen().replace(/\s*\n\s*/g, "\n").slice(-1200)}`); };
      await c.call('terminal');
      await c.until((x) => x.info.place === 'terminal');
      const refused = await c.call('prompt', { text: 'no' }).catch((e) => e.code);
      need(refused === 'in_terminal', refused);
      await shows(/beta two/, 'the history');
      await sleep(1000);
      execFileSync('swarmbox-tabs', ['send', c.info.tab, '--run', 'gamma from the terminal']);
      await shows(/You said: gamma/, 'the answer');
      for (let i = 0; i < 20; i++) { try { await c.call('chat'); break; } catch (e) { need(e.code === 'busy', e.message); await sleep(300); } }
      await c.until((x) => x.info.place === 'chat' && /You said: gamma/.test(textOf(x.items)), 9000, 'gamma in the chat');
      await c.say('recall');
      need(/alpha one.*beta two.*gamma/s.test(textOf(await c.done())), 'its memory');
    });
    await run('the terminal closed by hand', async () => {
      if (!terminal) return 'n/a';
      await c.call('terminal');
      await sleep(2500);
      execFileSync('swarmbox-tabs', ['close', c.info.tab]);
      await c.until((x) => x.info.place === 'chat', 9000, 'the chat again');
      await sleep(300);
      await c.say('hello after');
      await c.done();
      need(/hello after/.test(textOf(c.items.slice(-2))), 'dead'); // its history may come again after the message was written
    });
    await run('a terminal before the first message, and back', async () => {
      if (!terminal) return 'n/a';
      const d = await chat(cwd);
      const { tab } = await d.call('terminal');
      await tell(tab, 'delta from the terminal');
      for (let i = 0; i < 20; i++) { try { await d.call('chat'); break; } catch (e) { need(e.code === 'busy', e.message); await sleep(300); } }
      await d.until((x) => /You said: delta/.test(textOf(x.items)), 9000, 'delta in the chat');
      await d.call('close');
      mine.splice(mine.indexOf(d.id), 1);
    });
    await run('the terminal of the box goes on as a chat', async () => {
      if (!terminal) return 'n/a';
      const created = Date.now();
      const { tab } = JSON.parse(execFileSync('swarmbox-tabs', ['open', '--agent', agent, '--cwd', cwd], { encoding: 'utf8' }));
      await tell(tab, 'epsilon here');
      let id;
      for (let i = 0; i < 20 && !id; i++) { try { id = (await a.post('/v1/chats/adopt', { tab, argv: [], created })).id; } catch (e) { need(e.code === 'busy', e.message); await sleep(300); } }
      mine.push(id);
      const d = await new Window(a, id).open();
      await d.until((x) => /You said: epsilon/.test(textOf(x.items)), 9000, 'epsilon in the chat');
      await d.call('close');
      mine.splice(mine.indexOf(id), 1);
    });
    await run('an older conversation', async () => {
      const id = c.info.nativeId;
      const again = await a.post('/v1/chats', { agent, cwd, resume: id }).catch((e) => e.code);
      need(again === 'in_use', `two chats on one conversation: ${JSON.stringify(again)}`);
      const list = (await a.get(`/v1/past?agent=${agent}&cwd=${encodeURIComponent(cwd)}`)).past;
      need(list.some((p) => p.id === id && p.open), 'not listed');
      await c.call('close');
      mine.splice(mine.indexOf(c.id), 1);
      const d = await chat(cwd, { resume: id, mode: about.bypass });
      await d.until((x) => /alpha one/.test(JSON.stringify(x.items)), 9000, 'its history');
      await d.say('recall');
      need(/alpha one/.test(textOf(await d.done())), 'no memory');
      Object.assign(c, d);
      return `${list.length} listed`;
    });
    await run('the agent dies in a turn', async () => {
      const w = await new Window(a, c.id).open();
      await w.say('story four');
      await w.until((x) => x.items.at(-1).type === 'text');
      const log = fs.readFileSync(`${process.env.CHAT_STATE}/${w.id}/log.jsonl`, 'utf8').split('\n').filter((l) => l.includes('"d":"start"'));
      process.kill(JSON.parse(log.at(-1)).v.pid, 'SIGKILL');
      await w.until((x) => !x.info.proc);
      need(w.items.some((i) => i.code === 'died'), 'no word of it');
      await w.say('recall');
      need(/alpha one/.test(textOf(await w.done())), 'no memory');
      w.close();
    });
  },
];
await Promise.all(groups.map((g) => g().catch((err) => { console.log('FAIL group', err.message); results.push({ name: 'group', ok: false }); })));
for (const id of mine) await a.post(`/v1/chats/${id}/close`).catch(() => {});
const bad = results.filter((r) => !r.ok).length;
console.log(`${agent}: ${results.filter((r) => r.ok && !r.na).length} passed, ${bad} failed, ${results.filter((r) => r.na).length} do not apply`);
process.exit(bad ? 1 : 0);
