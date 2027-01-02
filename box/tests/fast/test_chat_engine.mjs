// The engine of the Chat (container/chat/) with a small agent that speaks ACP (tests/support/chat/fake_agent.mjs) and the real API on its unix
// socket, in a temporary world with no model and no network. The holder and the agent live in the process of the test, with the rules, the log and the
// socket of the real ones (tests/support/chat/memory_holder.mjs); `real: true` starts their processes, where a process is what is tested.
// SWARMBOX_TEST_CHAT_REAL=1 starts them everywhere: both must give the same answers.
//
// What a person must never lose or see twice: a message, an answer, a conversation; and one process per conversation.
// The real agents are tested by tests/support/chat/real.sh (tests/slow/test_chat_real.py).
import fs from 'node:fs';
import { after, before, describe, test } from 'node:test';
import { FAKE_AGENT, boot as bootWorld, fakeTabs, heard as heardOf, hold as holdOf, logOf as logIn, need, release as releaseOf, sleep, textOf, toolOf, world as worldOf } from '../support/chat/fake_world.mjs';

const code = (p) => p.then(() => 'ok', (e) => e.code);
const said = (c) => textOf(c.items);

function envFor(dir, extra = {}) {
  return {
    SWARMBOX_TEST_CHAT_TERM_MS: '50',
    SWARMBOX_TEST_CHAT_KILL_MS: '1000',
    SWARMBOX_TEST_FAKE_SLOW_MS: '0',
    SWARMBOX_TEST_FAKE_TOUR_MS: '0',
    SWARMBOX_TEST_FAKE_HOLD_FILE: `${dir}/agent/hold`,
    ...extra,
  };
}

function sandbox(t, { realRegistry = false, real = false } = {}) {
  // a short folder: a unix socket's path has at most 107 bytes
  const T = fs.mkdtempSync('/tmp/sbc-');
  const live = [];
  const demo = { id: 'demo', label: 'Demo', cmd: FAKE_AGENT, dir: `${T}/addons/demo/agent`, installed: true, aliases: [], hooks: { chat: true } };
  const registry = realRegistry ? undefined : { list: async () => [demo], named: async (id) => (id === 'demo' ? demo : null) };
  t.after(async () => {
    releaseOf(T);
    for (const w of live.reverse()) await w.end().catch(() => {});
    fs.rmSync(T, { recursive: true, force: true });
  });
  return {
    T,
    boot: async (options = {}) => {
      const w = await bootWorld({ ...(registry ? { registry } : {}), real, ...options, dir: T, env: envFor(T, options.env) });
      live.push(w);
      return w;
    },
    world: (extra = {}) => worldOf(envFor(T, extra), T),
    heard: () => heardOf(T),
    logOf: (id) => logIn(id, T),
    hold: () => holdOf(T),
    release: () => releaseOf(T),
  };
}

const CONCURRENCY = process.env.SWARMBOX_RUNNER_PARALLEL ? 3 : 8;

describe('chat engine', { concurrency: CONCURRENCY }, () => {
  // ---- time (started first so its sleep overlaps with the shorter tests)

  test('an idle agent is put to sleep and a busy one is not', async (t) => {
    const { boot } = sandbox(t);
    const w = await boot({ env: { SWARMBOX_CHAT_SLEEP_MINUTES: '0.002' } });
    const b = await w.fresh();
    await b.say('ask'); await b.asked();
    const a = await w.fresh();
    await a.say('alpha'); await a.done();
    // the busy one is still for longer and is looked at first: the look that puts the idle one to sleep would have taken it too
    await a.until((x) => !x.info.proc); await sleep(100); need(b.info.proc && b.asks.size === 1, 'put to sleep with a request open');
  });

  // ---- messages

  test('a message is written down before it is sent and sent once', async (t) => {
    const { boot, heard, logOf } = sandbox(t, { real: true, realRegistry: true });
    const w = await boot(); const c = await w.fresh();
    const id = '11111111-1111-4111-8111-111111111111';
    await Promise.all([c.call('prompt', { text: 'one', id }), c.call('prompt', { text: 'one', id })]);
    await c.until((x) => /You said: one/.test(said(x)) && !x.info.turn);
    await c.call('prompt', { text: 'one', id }); // the window asks again: its answer was lost
    await sleep(40);
    need(heard().length === 1, heard());
    const l = logOf(c.id);
    need(l.findIndex((m) => m.d === 'want') < l.findIndex((m) => m.d === 'i' && m.w === id), 'sent before it was written');
  });

  test('a message the holder already sent is not sent again, whoever asks, and what the agent says on its stderr is kept', async (t) => {
    const { T, boot, heard, logOf } = sandbox(t);
    const w = await boot(); const c = await w.fresh();
    const id = await c.say('alpha'); await c.done();
    const again = logOf(c.id).find((m) => m.d === 'i' && m.w === id);
    w.engine.get(c.id).sock.write(`${JSON.stringify({ send: [{ v: again.v, w: id }] })}\n`); // an engine that died before it knew
    await c.say('beta'); await c.done();
    need(heard().join() === 'alpha,beta', heard());
    await c.call('sleep'); fs.writeFileSync(`${T}/agent/broken`, ''); await code(c.call('prompt', { text: 'gamma' }));
    need(logOf(c.id).some((m) => m.d === 'e' && /broken today/.test(m.v)), 'why it did not start is not in the log');
  });

  test('an agent that reads nothing in a turn gets one message for each turn, and a Stop leaves the others to be sent again', async (t) => {
    const { boot, heard, hold, release } = sandbox(t);
    const w = await boot(); const c = await w.fresh();
    w.engine.get(c.id).adapter.oneByOne = true;
    hold();
    await c.say('slow one');
    const ids = [];
    for (const text of ['two', 'three']) ids.push((await c.call('prompt', { text })).id);
    await c.until((x) => x.wants.size === 2);
    release();
    await c.done();
    need(heard().join() === 'slow one,two,three', heard());
    need(c.items.map((i) => (i.type === 'user' ? i.text : 'answer')).join() === 'slow one,answer,two,answer,three,answer', c.items); // each answer under its message
    hold();
    await c.say('slow two');
    const { id } = await c.call('prompt', { text: 'four' });
    await c.until((x) => x.wants.has(id));
    await c.call('stop');
    await c.done();
    need(c.items.find((i) => i.id === id).delivery === 'lost' && !heard().includes('four'), c.items.slice(-3));
    need((await c.call('prompt', { text: 'five' })).id && await c.done() && heard().at(-1) === 'five', heard());
    need(w.engine.get(c.id).facts.findLast((f) => f.what === 'turn_started').message === c.items.find((i) => i.text === 'five').id, 'the turn is of another message');
  });

  test('an agent that refuses messages while it waits for an answer gets them after it', async (t) => {
    const { boot, heard } = sandbox(t);
    const w = await boot(); const c = await w.fresh();
    w.engine.get(c.id).adapter.holds = (S) => S.asks.size > 0;
    await c.say('ask'); const q = await c.asked();
    const { id } = await c.call('prompt', { text: 'and this' });
    await c.until((x) => x.wants.has(id));
    need(heard().join() === 'ask', heard());
    await c.answer(q, { option: 'y' });
    await c.done();
    need(heard().join() === 'ask,and this', heard());
  });

  // ---- the commands an adapter answers itself

  test('a command of the adapter is answered during a turn and the agent never hears of it', async (t) => {
    const { boot, heard, hold, release } = sandbox(t);
    const w = await boot(); const c = await w.fresh();
    hold();
    await c.say('slow one'); await c.until((x) => x.items.at(-1).type === 'text');
    const id = await c.say('/clock 60');
    const answer = () => c.items.find((i) => i.id === `${id}:answer`);
    need(answer().looking && !answer().text, 'nothing says that it is on its way');
    await c.until(() => /noon/.test(answer().text));
    need(!answer().looking, 'it still says that it is on its way');
    need(c.info.turn && !c.items.find((i) => i.id === id).waiting, 'it waited for the turn');
    await c.say('/clock wind'); await c.until((x) => /Wound/.test(said(x)));
    release();
    await c.done();
    need(/39 40 the end/.test(c.items.find((i) => i.type === 'text').text), 'the answer that was written is cut');
    need(JSON.stringify(heard()) === '["slow one"]', heard());
    const S = w.engine.get(c.id);
    need(S.title() === 'slow one' && /the end/.test(S.lastText()) && S.requests().length === 1, [S.title(), S.lastText()]);
  });

  test('a command of the adapter that fails says why and one it passes on is a message', async (t) => {
    const { boot, heard } = sandbox(t);
    const w = await boot({ asideMs: 80 }); const c = await w.fresh();
    await c.say('/broken'); await c.until((x) => x.items.some((i) => i.code === 'agent_error' && /no clock/.test(i.text)));
    await c.say('/clock 5000'); await c.until((x) => x.items.some((i) => /in time/.test(i.text)));
    const id = await c.say('/pass on'); await c.until((x) => /You said: .pass on/.test(said(x))); await c.done();
    need(c.items.find((i) => i.id === `${id}:answer`).hidden && !c.items.some((i) => i.looking), c.items);
    need(c.items.filter((i) => i.id === id).length === 1 && !c.items.find((i) => i.id === id).aside, c.items);
    await c.say('/clockwork'); await c.done();
    need(JSON.stringify(heard()) === '["/pass on","/clockwork"]', heard());
  });

  test('a command with no answer when the engine ended says so', async (t) => {
    const { boot } = sandbox(t);
    const w = await boot(); const c = await w.fresh();
    await c.say('/clock 9000');
    w.crash();
    const v = await boot(); const S = v.engine.get(c.id);
    need(S.items.some((i) => /restarted/.test(i.text)) && !S.asides.size, S.items);
  });

  test('a request with the number of one of the process before is answered', async (t) => {
    const { boot } = sandbox(t);
    const w = await boot(); const c = await w.fresh(); const ids = [];
    for (let i = 0; i < 2; i += 1) {
      await c.say('ask'); const a = await c.asked(); ids.push(a.id);
      await c.answer(a, { option: a.options[0].id }); await c.done(); await c.call('sleep'); await c.until((x) => !x.info.proc);
    }
    need(ids[0] === ids[1] && !c.asks.size, ids);
  });

  // ---- what is said to an agent that runs, in one conversation: a start is two processes

  describe('one conversation, one test after the other', { concurrency: 1 }, () => {
    const { boot } = sandbox({ after });
    let w; let c;
    before(async () => { w = await boot(); c = await w.fresh(); });
    const since = () => c.items.slice(c.mark); // what came with the last message

    test('text with unicode line separators arrives whole', async () => {
      await c.say('a\u2028b'); const l = await c.done();
      need(textOf(l).includes('a\u2028b'), textOf(l));
    });

    test('stop ends the turn and the next message works', async () => {
      await c.say('slower'); await c.until(() => /3 /.test(textOf(since())));
      await c.call('stop'); const l = await c.done();
      need(l.some((i) => i.code === 'stopped') && !c.items.some((i) => i.live) && !/the end/.test(textOf(l)), l);
      await c.say('after'); const next = textOf(await c.done()); need(/You said: after/.test(next), next);
    });

    test('stop with a request or a question open answers it', async () => {
      for (const what of ['ask', 'form']) {
        await c.say(what); await c.asked(); await c.call('stop'); await c.done();
      }
      need(!c.asks.size, 'still asked');
    });

    test('one request gets one answer', async () => {
      await c.say('ask'); const q = await c.asked();
      need(await code(c.answer(q, { option: 'zz' })) === 'bad_option', 'took an option that is not there');
      const r = await Promise.all([code(c.answer(q, { option: 'y' })), code(c.answer(q, { option: 'n' }))]);
      need(r.join() === 'ok,answered', r);
      const l = await c.done(); need(toolOf(l).status === 'done' && /It is made/.test(textOf(l)), l);
    });

    test('a question takes an option or own words', async () => {
      await c.say('form'); let q = await c.asked();
      need(await code(c.answer(q, { answers: {} })) === 'bad_option', 'took no answer');
      await c.answer(q, { answers: { color: 'green' } }); let words = textOf(await c.done());
      need(/"color":"green"/.test(words), words);
      await c.say('form'); q = await c.asked();
      await c.answer(q, { answers: { color: 'red' } }); words = textOf(await c.done());
      need(/"color_other":"red"/.test(words), words);
    });

    test('a request the box does not know is refused not left waiting', async () => {
      await c.say('odd'); const words = textOf(await c.done()); need(/refused: -32601/.test(words), words);
    });

    test('the text a program reads has the request and its numbered options', async () => {
      await c.say('ask'); await c.asked();
      const text = (await w.a.get(`/v1/chats/${c.id}/text`)).text.split(/^(?=> )/m).at(-1);
      need(/^> ask$/m.test(text) && /Do you allow run: make it\?/.test(text) && /1\. Allow\n {2}2\. Deny/.test(text), text);
    });
  });

  describe('one conversation whose agent sleeps, falls and starts again, one test after the other', { concurrency: 1 }, () => {
    const { T, boot, heard, hold, logOf, release } = sandbox({ after });
    let c;
    before(async () => { c = await (await boot()).fresh(); });

    test('a message waits for an agent that sleeps and wakes it', async () => {
      await c.say('alpha'); await c.done();
      await c.call('sleep'); await c.until((x) => !x.info.proc);
      await c.say('recall'); await c.done();
      need(/before: alpha/.test(said(c)) && c.items.filter((i) => i.type === 'user').length === 2, c.items); // the first of the group: nothing was said before
    });

    test('a command of the adapter leaves an agent that sleeps asleep unless it asks it', async () => {
      await c.say('alpha'); await c.done(); await c.call('sleep'); await c.until((x) => !x.info.proc);
      await c.say('/clock'); await c.until((x) => /noon/.test(said(x)));
      need(!c.info.proc, 'it woke for nothing');
      await c.say('/settle'); await c.until((x) => /\{\}/.test(said(x)));
      need(c.info.proc && c.info.model === 'm2', c.info.model);
    });

    test('a message that could not be sent is not kept and says why', async () => {
      await c.say('alpha'); await c.done(); await c.call('sleep');
      fs.writeFileSync(`${T}/agent/broken`, '');
      need(await code(c.call('prompt', { text: 'beta' })) === 'no_start', 'no word');
      await c.until((x) => x.info.error && !x.wants.size);
      need(/broken today|code 3/.test(c.info.error) && !c.wants.size, [c.info.error, c.wants.size]);
      fs.unlinkSync(`${T}/agent/broken`);
      await c.say('gamma'); await c.done();
      need(!c.info.error && !heard().includes('beta'), heard());
    });

    test('a setting chosen asleep is there awake', async () => {
      await c.say('alpha'); await c.done(); await c.call('model', { model: 'm1' }); await c.until((x) => x.info.model === 'm1');
      await c.call('sleep'); const had = logOf(c.id).length;
      await c.call('model', { model: 'm2' }); await c.call('mode', { mode: 'edits' }); need(c.info.model === 'm2' && !c.info.proc, c.info);
      await c.say('beta'); await c.done();
      const sent = logOf(c.id).slice(had).filter((m) => m.d === 'i').map((m) => JSON.stringify(m.v.params));
      need(sent.some((x) => /"modelId":"m2"/.test(x)) && sent.some((x) => /"modeId":"edits"/.test(x)), sent);
    });

    test('an agent that dies says so and the conversation goes on', async () => {
      await c.say('alpha'); await c.done(); await c.say('die');
      await c.until((x) => x.items.some((i) => i.code === 'died'));
      await c.say('recall'); const words = textOf(await c.done()); need(/before: .*alpha/.test(words), words);
    });

    test('a mode of the process starts it again with its memory', async () => {
      await c.say('alpha'); await c.done(); await c.call('mode', { mode: 'free' });
      await c.until((x) => x.info.mode === 'free' && x.info.proc);
      need(logOf(c.id).filter((m) => m.d === 'start').at(-1).v.args.join() === '--free', 'not told');
      hold();
      await c.say('slow');
      await c.until((x) => x.info.turn);
      need(await code(c.call('mode', { mode: 'default' })) === 'busy', 'cut its work');
      release();
    });
  });

  // ---- the engine dies

  test('an engine that dies in a turn loses nothing', async (t) => {
    const { boot, heard, hold, logOf, release } = sandbox(t, { real: true });
    let w = await boot(); let c = await w.fresh();
    hold();
    await c.say('slow'); await c.until((x) => /3 /.test(said(x)));
    w.crash(); await sleep(20);
    w = await boot(); release(); c = await w.open(c.id); // the agent still works when the next one comes
    await c.until((x) => /the end/.test(said(x)) && !x.info.turn);
    need(c.items.length === 2 && logOf(c.id).filter((m) => m.d === 'start').length === 1 && heard().length === 1, c.items);
  });

  test('an engine that dies with a request open finds it again', async (t) => {
    const { boot } = sandbox(t);
    let w = await boot(); let c = await w.fresh();
    await c.say('ask'); await c.asked(); w.crash();
    w = await boot(); c = await w.open(c.id);
    await c.answer(await c.asked(), { option: 'y' }); await c.until((x) => /It is made/.test(said(x)));
  });

  test('a message written and never sent is sent by the next engine', async (t) => {
    const { T, boot, heard } = sandbox(t);
    let w = await boot(); let c = await w.fresh();
    await c.say('alpha'); await c.done(); await c.call('sleep'); w.crash();
    const id = '22222222-2222-4222-8222-222222222222';
    fs.appendFileSync(`${T}/state/swarmbox/chat/${c.id}/log.jsonl`, `${JSON.stringify({ t: 1, d: 'want', v: { id, text: 'beta' } })}\n{"t":2,"d":"o","v":{"cut`);
    w = await boot(); c = await w.open(c.id);
    await c.until((x) => /You said: beta/.test(said(x)));
    need(heard().join() === 'alpha,beta', heard());
  });

  test('a box that stopped in a turn says so', async (t) => {
    const { T, boot, hold, logOf, release } = sandbox(t, { real: true });
    let w = await boot(); let c = await w.fresh();
    hold();
    await c.say('slow'); await c.until((x) => /3 /.test(said(x))); w.crash();
    const { holder, pid } = logOf(c.id).find((m) => m.d === 'start').v;
    process.kill(holder, 'SIGKILL');
    try { process.kill(pid, 'SIGKILL'); } catch (e) { need(e.code === 'ESRCH', e.code); } // its input ended with the holder: it may be gone already
    release();
    fs.rmSync(`${T}/run/chat`, { recursive: true, force: true });
    w = await boot(); c = await w.open(c.id);
    need(!c.info.turn && !c.info.proc && c.items.some((i) => i.code === 'died' && i.args.why === 'the box stopped'), c.items);
    await c.say('recall'); await c.done(); need(/before: slow/.test(said(c)), said(c));
  });

  // ---- one place per conversation

  test('a conversation is open in one place', async (t) => {
    const { T, boot } = sandbox(t);
    const tabs = fakeTabs(); const w = await boot({ tabs }); const c = await w.fresh();
    await c.say('alpha'); await c.done();
    const make = (resume) => code(w.a.post('/v1/chats', { agent: 'demo', cwd: `${T}/work`, resume }));
    need(await make(c.info.nativeId) === 'in_use', 'two chats');
    tabs.held['s-9'] = 't7'; need(await make('s-9') === 'in_use_tab', 'a chat and a tab');
    const native = c.info.nativeId; await c.call('sleep'); tabs.held[native] = 't8';
    need(await code(c.call('prompt', { text: 'x' })) === 'in_use_tab', 'woke beside a tab');
  });

  test('to the terminal and back with what was said there', async (t) => {
    const { T, boot } = sandbox(t);
    const tabs = fakeTabs(); const w = await boot({ tabs }); const c = await w.fresh();
    await c.say('alpha'); await c.done();
    const native = c.info.nativeId; await c.call('terminal'); await c.until((x) => x.info.place === 'terminal');
    need(!c.info.proc && tabs.opened[0].args.join() === `--resume,${native}` && tabs.opened[0].chat === c.id && !tabs.opened[0].yolo, tabs.opened);
    need(await code(c.call('prompt', { text: 'x' })) === 'in_terminal' && await code(c.call('mode', { mode: 'edits' })) === 'in_terminal', 'two places');
    fs.writeFileSync(`${T}/agent/${native}.json`, '["alpha","beta in the terminal"]');
    tabs.rows[0].status = { state: 'working' }; need(await code(c.call('chat')) === 'busy', 'cut its work');
    tabs.rows[0].status = { state: 'blocked' }; need(await code(c.call('chat')) === 'terminal_asks', 'dropped its question');
    tabs.rows[0].status = { state: 'idle' }; await c.call('chat');
    await c.until((x) => /beta in the terminal/.test(said(x)) && x.info.proc);
    need(tabs.closed.join() === 't1' && c.info.nativeId === native, tabs.closed);
  });

  test('a terminal of the box goes on as a chat', async (t) => {
    const { T, boot } = sandbox(t);
    const launch = async (a) => ({ cmd: a.cmd, yolo: ['--all'], mcp: [], context: [], env: {} });
    const tabs = fakeTabs(); const w = await boot({ tabs, launch }); const old = await w.fresh();
    await old.say('alpha'); await old.done(); const native = old.info.nativeId; await w.a.post(`/v1/chats/${old.id}/close`, {});
    const row = { tab: 't5', agent: 'demo', dir: `${T}/work`, title: 'Fix it', title_source: 'auto', status: { state: 'working' } };
    tabs.rows = [row]; tabs.sessions.t5 = native;
    const go = (o) => w.a.post('/v1/chats/adopt', { tab: 't5', argv: ['demo', '--all'], ...o });
    need(await code(go()) === 'busy' && !tabs.closed.length, 'cut its work');
    row.status = { state: 'idle' };
    const c = await w.open((await go()).id); await c.until((x) => x.info.proc && /alpha/.test(said(x)));
    need(tabs.closed.join() === 't5' && c.info.nativeId === native && /alpha/.test(said(c)), 'not the same conversation');
    const { labels } = await w.a.get(`/v1/chats/${c.id}`);
    need(labels['swarmbox.title'] === 'Fix it' && labels['swarmbox.title_source'] === 'auto', labels);
    need(await code(go()) === 'no_such_tab', 'a tab that is gone');
  });

  test('a message takes the word that it is parked from a chat', async (t) => {
    const { boot } = sandbox(t);
    const w = await boot(); const c = await w.fresh();
    const labels = async () => (await w.a.get(`/v1/chats/${c.id}`)).labels;
    await c.call('labels', { labels: { 'swarmbox.parked': '1', other: 'x' } });
    need((await labels())['swarmbox.parked'] === '1', 'not parked');
    await c.say('alpha'); await c.done();
    need(JSON.stringify(await labels()) === '{"other":"x"}', await labels());
  });

  test('a move asked again while it is made is the same move', async (t) => {
    // The core fell in the middle and asks again under the same request: it was told `it is already moving`, and the client that nothing was done.
    const { T, boot } = sandbox(t);
    const tabs = fakeTabs(); const w = await boot({ tabs }); const c = await w.fresh(); await c.say('alpha'); await c.done();
    const [a, b, other] = await Promise.all([c.call('terminal'), c.call('terminal'), code(c.call('chat'))]);
    need(a.tab === 't1' && b.tab === 't1' && tabs.opened.length === 1 && other === 'moving', [a, b, other]);
    tabs.rows[0].status = { state: 'idle' }; await Promise.all([c.call('chat'), c.call('chat')]); await c.until((x) => x.info.place === 'chat');
    need(tabs.closed.join() === 't1', tabs.closed);
    await c.call('close'); tabs.rows = [{ tab: 't5', agent: 'demo', dir: `${T}/work`, status: { state: 'idle' } }];
    const go = () => w.a.post('/v1/chats/adopt', { tab: 't5', argv: [] });
    const { close } = tabs; let come; const asked = new Promise((ok) => { come = ok; });
    tabs.close = async (tab) => { await asked; return close(tab); };
    const both = [go(), go()]; await w.a.get('/v1/chats'); come();
    const [x, y] = await Promise.all(both);
    need(x.id === y.id && tabs.closed.join() === 't1,t5', [x, y, tabs.closed]);
  });

  test('a terminal whose conversation is not found stays open', async (t) => {
    const { T, boot, logOf, world } = sandbox(t);
    world();
    const adapter = `${T}/addons/demo/agent/chat.mjs`; // an agent with a transcript of its own
    fs.writeFileSync(adapter, `${fs.readFileSync(adapter, 'utf8').replace('export default', 'const make =')}
      export default (kit) => ({ ...make(kit), record: (S) => S.info.cwd + '/' + S.info.nativeId + '.jsonl', begun: (f) => fs.existsSync(f), wanted: () => true, history() {} });`);
    const tabs = fakeTabs(); const w = await boot({ tabs });
    const go = () => w.a.post('/v1/chats/adopt', { tab: 't5', argv: [] });
    tabs.rows = [{ tab: 't5', agent: 'demo', dir: `${T}/work`, status: { state: 'idle' } }]; tabs.sessions.t5 = 'n1'; tabs.records.t5 = `${T}/home/n1.jsonl`;
    fs.writeFileSync(tabs.records.t5, '{}\n');
    need(await code(go()) === 'not_carried' && !tabs.closed.length && !w.engine.chats.size, 'an empty chat in its place');
    fs.renameSync(tabs.records.t5, `${T}/work/n1.jsonl`);
    const { id } = await go();
    need(tabs.closed.join() === 't5' && logOf(id)[0].v.nativeId === 'n1', logOf(id)[0]);
  });

  test('a terminal that names no conversation is taken only when it can be told', async (t) => {
    const { T, boot, logOf } = sandbox(t);
    const tabs = fakeTabs(); const w = await boot({ tabs });
    const row = (tab) => ({ tab, agent: 'demo', dir: `${T}/work`, status: { state: 'idle' } });
    const write = (id, at) => { fs.writeFileSync(`${T}/agent/${id}.json`, '["alpha"]'); fs.utimesSync(`${T}/agent/${id}.json`, at / 1000, at / 1000); };
    const now = Date.now(); const go = (o) => w.a.post('/v1/chats/adopt', { tab: 't5', argv: ['demo'], created: now - 5000, ...o });
    tabs.rows = [row('t5'), row('t6')]; write('old', now - 60000); write('n1', now);
    need(await code(go()) === 'not_told' && !tabs.closed.length, 'another tab may have it');
    tabs.rows = [row('t5')]; write('n2', now);
    need(await code(go()) === 'not_told' && !tabs.closed.length, 'two of them');
    need(await code(go({ created: now + 60000, argv: ['demo', 'resume', '--last'] })) === 'not_told' && !tabs.closed.length, 'an older one, not named');
    fs.rmSync(`${T}/agent/n2.json`);
    need(logOf((await go()).id)[0].v.nativeId === 'n1' && tabs.closed.join() === 't5', 'the only one');
    tabs.rows = [row('t5')];
    need(logOf((await go({ argv: ['demo', 'resume', 'old'] })).id)[0].v.nativeId === 'old', 'the one it was started with');
  });

  test('a chat nobody wrote in starts new in the terminal and brings back what was said there', async (t) => {
    const { T, boot } = sandbox(t);
    const tabs = fakeTabs(); const w = await boot({ tabs }); const c = await w.fresh();
    await c.until((x) => x.info.nativeId); const first = c.info.nativeId; fs.rmSync(`${T}/agent/${first}.json`, { force: true });
    await c.call('terminal');
    need(!tabs.opened[0].args.length, tabs.opened[0].args);
    await sleep(20); fs.writeFileSync(`${T}/agent/there.json`, '["alpha in the terminal"]');
    tabs.rows[0].status = { state: 'idle' }; await c.call('chat');
    await c.until((x) => x.info.nativeId === 'there' && /alpha in the terminal/.test(said(x)));
  });

  test('a terminal closed by hand brings the conversation back', async (t) => {
    const { boot } = sandbox(t);
    const tabs = fakeTabs(); const w = await boot({ tabs }); const c = await w.fresh();
    await c.say('alpha'); await c.done(); await c.call('terminal');
    tabs.list = async () => null; await sleep(70); // the multiplexer does not answer: nothing is known
    need((await w.a.get(`/v1/chats/${c.id}`)).place === 'terminal', 'taken back on no news');
    tabs.list = async () => []; await c.until((x) => x.info.place === 'chat');
  });

  // ---- settings

  // ---- time

  test('a closed conversation is kept its days and then deleted', async (t) => {
    const { T, boot } = sandbox(t);
    const w = await boot({ env: { SWARMBOX_CHAT_KEEP_DAYS: '2' } });
    const c = await w.fresh(); await c.say('alpha'); await c.done(); await c.call('close');
    const dir = `${T}/state/swarmbox/chat/closed/${c.id}`;
    need(fs.existsSync(`${dir}/log.jsonl`) && !w.engine.chats.has(c.id), 'not kept');
    w.crash(); const o = JSON.parse(fs.readFileSync(`${dir}/closed.json`));
    fs.writeFileSync(`${dir}/closed.json`, JSON.stringify({ ...o, at: Date.now() - 1.9 * 86400000 }));
    let e = await boot({ env: { SWARMBOX_CHAT_KEEP_DAYS: '2' } }); need(fs.existsSync(dir), 'too soon'); e.crash();
    fs.writeFileSync(`${dir}/closed.json`, JSON.stringify({ ...o, at: Date.now() - 2.1 * 86400000 }));
    e = await boot({ env: { SWARMBOX_CHAT_KEEP_DAYS: '2' } }); need(!fs.existsSync(dir), 'never deleted');
    need((await e.fresh()).id !== c.id, 'an address used twice');
  });

  test('a closed conversation is open again as it was, by its label; not when its folder is gone', async (t) => {
    const { T, boot } = sandbox(t);
    const w = await boot(); const at = `${T}/gone`; fs.mkdirSync(at);
    const back = (value) => w.a.post('/v1/chats/reopen', { label: 'k', value }).then((o) => o.id, (err) => err.code);
    const c = await w.fresh({ labels: { k: 'one', 'swarmbox.parked': '1' } }); await c.say('alpha'); await c.done(); const native = c.info.nativeId;
    const d = await w.fresh({ cwd: at, labels: { k: 'two' } }); await c.call('close'); await d.call('close'); fs.rmdirSync(at);
    const got = [...await Promise.all([back('one'), back('one')]), await back('two'), await back('three'), await back('')];
    need(got.join() === [c.id, c.id, 'folder_gone', 'no_such_chat', 'no_such_chat'].join(), got);
    const e = await w.open(c.id); need(/You said: alpha/.test(said(e)) && !w.engine.get(c.id).meta.labels['swarmbox.parked'], 'not as it was');
    await e.call('prompt', { text: 'beta' }); await e.until((x) => /You said: beta/.test(said(x)) && !x.info.turn);
    need(e.info.nativeId === native, 'another conversation');
  });

  test('zero days deletes at once but never the only copy', async (t) => {
    const { T, boot } = sandbox(t);
    const w = await boot({ env: { SWARMBOX_CHAT_KEEP_DAYS: '0' } }); const closed = `${T}/state/swarmbox/chat/closed`;
    const a = await w.fresh(); await a.say('alpha'); await a.done(); await a.call('close');
    need(!fs.existsSync(`${closed}/${a.id}`), 'kept');
    const b = await w.fresh(); await b.say('beta'); await b.done(); fs.unlinkSync(`${T}/agent/${b.info.nativeId}.json`); await b.call('close');
    need(fs.existsSync(`${closed}/${b.id}/log.jsonl`), 'the only copy was deleted');
  });

  // ---- windows

  test('a window that comes back gets only what it missed', async (t) => {
    const { boot } = sandbox(t);
    const w = await boot(); const c = await w.fresh(); await c.say('alpha'); await c.done();
    c.close(); await c.call('prompt', { text: 'beta' });
    const S = w.engine.get(c.id);
    for (const end = Date.now() + 8000; Date.now() < end && (S.info.turn || !/You said: beta/.test(textOf(S.items)));) await sleep(10);
    await c.open(); await c.until((x) => /You said: beta/.test(said(x)) && !x.info.turn); need(c.full === 1, 'sent whole again');
    const d = await w.open(c.id); need(JSON.stringify(d.items) === JSON.stringify(c.items), 'two windows differ');
  });

});
