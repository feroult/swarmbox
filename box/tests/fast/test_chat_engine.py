"""The engine of the Chat (container/chat/) with a small agent that speaks ACP (tests/support/chat/fake_agent.mjs): real processes,
a real holder and the real API on its unix socket, in a temporary world with no model and no network.

What a person must never lose or see twice: a message, an answer, a conversation; and one process per conversation.
The real agents are tested by tests/support/chat/real.sh (tests/slow/test_chat_real.py).
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

WORLD = os.path.join(ROOT, "tests", "support", "chat", "fake_world.mjs")
PRELUDE = """
import { T, boot, fakeTabs, finish, fs, heard, logOf, need, sleep, textOf, toolOf } from %s;
const code = (p) => p.then(() => 'ok', (e) => e.code);
const said = (c) => textOf(c.items);
try {
%%s
} catch (err) { console.error(err.stack); await Promise.race([finish(1), sleep(3000)]); process.exit(1); }
await finish();
""" % json.dumps(WORLD)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Chat(unittest.TestCase):
    def run_js(self, body):
        # a short folder: a unix socket's path has at most 107 bytes
        tmp = tempfile.mkdtemp(prefix="sbc-", dir="/tmp")
        self.addCleanup(shutil.rmtree, tmp, True)
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LANG": "C.UTF-8", "WORLD": tmp, "HOME": tmp,
               "SWARMBOX_TEST_CHAT_TERM_MS": "50", "SWARMBOX_TEST_CHAT_KILL_MS": "1000"}
        p = subprocess.run(["node", "--input-type=module", "-"], input=PRELUDE % body, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                           universal_newlines=True, timeout=60)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)

    # ---- messages

    def test_a_message_is_written_down_before_it_is_sent_and_sent_once(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        const id = '11111111-1111-4111-8111-111111111111';
        await Promise.all([c.call('prompt', { text: 'one', id }), c.call('prompt', { text: 'one', id })]);
        await c.until((x) => /You said: one/.test(said(x)) && !x.info.turn);
        await c.call('prompt', { text: 'one', id }); // the window asks again: its answer was lost
        await sleep(100);
        need(heard().length === 1, heard());
        const l = logOf(c.id);
        need(l.findIndex((m) => m.d === 'want') < l.findIndex((m) => m.d === 'i' && m.w === id), 'sent before it was written');
        """)

    def test_a_message_waits_for_an_agent_that_sleeps_and_wakes_it(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('alpha'); await c.done();
        await c.call('sleep'); await c.until((x) => !x.info.proc);
        await c.say('recall'); await c.done();
        need(/before: alpha/.test(said(c)) && c.items.filter((i) => i.type === 'user').length === 2, c.items);
        """)

    def test_a_message_that_could_not_be_sent_is_not_kept_and_says_why(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('alpha'); await c.done(); await c.call('sleep');
        fs.writeFileSync(`${T}/agent/broken`, '');
        need(await code(c.call('prompt', { text: 'beta' })) === 'no_start', 'no word');
        await c.until((x) => x.info.error && !x.wants.size);
        need(/broken today|code 3/.test(c.info.error) && !c.wants.size, [c.info.error, c.wants.size]);
        fs.unlinkSync(`${T}/agent/broken`);
        await c.say('gamma'); await c.done();
        need(!c.info.error && !heard().includes('beta'), heard());
        """)

    # ---- the commands an adapter answers itself

    def test_a_command_of_the_adapter_is_answered_during_a_turn_and_the_agent_never_hears_of_it(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('slow one'); await c.until((x) => x.items.at(-1).type === 'text');
        const id = await c.say('/clock 200');
        const answer = () => c.items.find((i) => i.id === `${id}:answer`);
        need(answer().looking && !answer().text, 'nothing says that it is on its way');
        await c.until(() => /noon/.test(answer().text));
        need(!answer().looking, 'it still says that it is on its way');
        need(c.info.turn && !c.items.find((i) => i.id === id).waiting, 'it waited for the turn');
        await c.say('/clock wind'); await c.until((x) => /Wound/.test(said(x)));
        await c.done();
        need(/39 40 the end/.test(c.items.find((i) => i.type === 'text').text), 'the answer that was written is cut');
        need(JSON.stringify(heard()) === '["slow one"]', heard());
        const S = w.engine.get(c.id);
        need(S.title() === 'slow one' && /the end/.test(S.lastText()) && S.requests().length === 1, [S.title(), S.lastText()]);
        """)

    def test_a_command_of_the_adapter_leaves_an_agent_that_sleeps_asleep_unless_it_asks_it(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('alpha'); await c.done(); await c.call('sleep'); await c.until((x) => !x.info.proc);
        await c.say('/clock'); await c.until((x) => /noon/.test(said(x)));
        need(!c.info.proc, 'it woke for nothing');
        await c.say('/settle'); await c.until((x) => /\\{\\}/.test(said(x)));
        need(c.info.proc && c.info.model === 'm2', c.info.model);
        """)

    def test_a_command_of_the_adapter_that_fails_says_why_and_one_it_passes_on_is_a_message(self):
        self.run_js("""
        const w = await boot({ asideMs: 300 }); const c = await w.fresh();
        await c.say('/broken'); await c.until((x) => x.items.some((i) => i.code === 'agent_error' && /no clock/.test(i.text)));
        await c.say('/clock 5000'); await c.until((x) => x.items.some((i) => /in time/.test(i.text)));
        const id = await c.say('/pass on'); await c.until((x) => /You said: .pass on/.test(said(x))); await c.done();
        need(c.items.find((i) => i.id === `${id}:answer`).hidden && !c.items.some((i) => i.looking), c.items);
        need(c.items.filter((i) => i.id === id).length === 1 && !c.items.find((i) => i.id === id).aside, c.items);
        await c.say('/clockwork'); await c.done();
        need(JSON.stringify(heard()) === '["/pass on","/clockwork"]', heard());
        """)

    def test_a_command_with_no_answer_when_the_engine_ended_says_so(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('/clock 9000');
        w.engine.stop(); w.server?.close?.();
        const v = await boot(); const S = v.engine.get(c.id);
        need(S.items.some((i) => /restarted/.test(i.text)) && !S.asides.size, S.items);
        """)

    def test_text_with_unicode_line_separators_arrives_whole(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('a\\u2028b'); await c.done();
        need(said(c).includes('a\\u2028b'), said(c));
        """)

    def test_stop_ends_the_turn_and_the_next_message_works(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('slower'); await c.until((x) => /3 /.test(said(x)));
        await c.call('stop'); await c.done();
        need(c.items.some((i) => i.code === 'stopped') && !c.items.some((i) => i.live) && !/the end/.test(said(c)), c.items);
        await c.say('after'); await c.done(); need(/You said: after/.test(said(c)), said(c));
        """)

    def test_a_request_with_the_number_of_one_of_the_process_before_is_answered(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh(); const ids = [];
        for (let i = 0; i < 2; i++) {
          await c.say('ask'); const a = await c.asked(); ids.push(a.id);
          await c.answer(a, { option: a.options[0].id }); await c.done(); await c.call('sleep'); await c.until((x) => !x.info.proc);
        }
        need(ids[0] === ids[1] && !c.asks.size, ids);
        """)

    def test_stop_with_a_request_or_a_question_open_answers_it(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        for (const what of ['ask', 'form']) {
          await c.say(what); await c.asked(); await c.call('stop'); await c.done();
        }
        need(!c.asks.size, 'still asked');
        """)

    # ---- requests

    def test_one_request_gets_one_answer(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('ask'); const q = await c.asked();
        need(await code(c.answer(q, { option: 'zz' })) === 'bad_option', 'took an option that is not there');
        const r = await Promise.all([code(c.answer(q, { option: 'y' })), code(c.answer(q, { option: 'n' }))]);
        need(r.join() === 'ok,answered', r);
        await c.done(); need(toolOf(c.items).status === 'done' && /It is made/.test(said(c)), c.items);
        """)

    def test_a_question_takes_an_option_or_own_words(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('form'); let q = await c.asked();
        need(await code(c.answer(q, { answers: {} })) === 'bad_option', 'took no answer');
        await c.answer(q, { answers: { color: 'green' } }); await c.done();
        need(/"color":"green"/.test(said(c)), said(c));
        await c.say('form'); q = await c.asked();
        await c.answer(q, { answers: { color: 'red' } }); await c.done();
        need(/"color_other":"red"/.test(said(c)), said(c));
        """)

    def test_a_request_the_box_does_not_know_is_refused_not_left_waiting(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('odd'); await c.done(); need(/refused: -32601/.test(said(c)), said(c));
        """)

    # ---- the engine dies

    def test_an_engine_that_dies_in_a_turn_loses_nothing(self):
        self.run_js("""
        let w = await boot(); let c = await w.fresh();
        await c.say('slow'); await c.until((x) => /3 /.test(said(x)));
        w.crash(); await sleep(150);
        w = await boot(); c = await w.open(c.id);
        await c.until((x) => /the end/.test(said(x)) && !x.info.turn);
        need(c.items.length === 2 && logOf(c.id).filter((m) => m.d === 'start').length === 1 && heard().length === 1, c.items);
        """)

    def test_an_engine_that_dies_with_a_request_open_finds_it_again(self):
        self.run_js("""
        let w = await boot(); let c = await w.fresh();
        await c.say('ask'); await c.asked(); w.crash();
        w = await boot(); c = await w.open(c.id);
        await c.answer(await c.asked(), { option: 'y' }); await c.until((x) => /It is made/.test(said(x)));
        """)

    def test_a_message_written_and_never_sent_is_sent_by_the_next_engine(self):
        self.run_js("""
        let w = await boot(); let c = await w.fresh();
        await c.say('alpha'); await c.done(); await c.call('sleep'); w.crash();
        const id = '22222222-2222-4222-8222-222222222222';
        fs.appendFileSync(`${T}/state/swarmbox/chat/${c.id}/log.jsonl`, `${JSON.stringify({ t: 1, d: 'want', v: { id, text: 'beta' } })}\\n{"t":2,"d":"o","v":{"cut`);
        w = await boot(); c = await w.open(c.id);
        await c.until((x) => /You said: beta/.test(said(x)));
        need(heard().join() === 'alpha,beta', heard());
        """)

    def test_a_box_that_stopped_in_a_turn_says_so(self):
        self.run_js("""
        let w = await boot(); let c = await w.fresh();
        await c.say('slow'); await c.until((x) => /3 /.test(said(x))); w.crash();
        const { holder, pid } = logOf(c.id).find((m) => m.d === 'start').v;
        process.kill(holder, 'SIGKILL'); process.kill(pid, 'SIGKILL');
        fs.rmSync(`${T}/run/chat`, { recursive: true });
        w = await boot(); c = await w.open(c.id);
        need(!c.info.turn && !c.info.proc && c.items.some((i) => i.code === 'died'), c.items);
        await c.say('recall'); await c.done(); need(/before: slow/.test(said(c)), said(c));
        """)

    def test_an_agent_that_dies_says_so_and_the_conversation_goes_on(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('alpha'); await c.done(); await c.say('die');
        await c.until((x) => x.items.some((i) => i.code === 'died'));
        await c.say('recall'); await c.done(); need(/before: alpha/.test(said(c)), said(c));
        """)

    # ---- one place per conversation

    def test_a_conversation_is_open_in_one_place(self):
        self.run_js("""
        const tabs = fakeTabs(); const w = await boot({ tabs }); const c = await w.fresh();
        await c.say('alpha'); await c.done();
        const make = (resume) => code(w.a.post('/v1/chats', { agent: 'demo', cwd: `${T}/work`, resume }));
        need(await make(c.info.nativeId) === 'in_use', 'two chats');
        tabs.held['s-9'] = 't7'; need(await make('s-9') === 'in_use_tab', 'a chat and a tab');
        const native = c.info.nativeId; await c.call('sleep'); tabs.held[native] = 't8';
        need(await code(c.call('prompt', { text: 'x' })) === 'in_use_tab', 'woke beside a tab');
        """)

    def test_to_the_terminal_and_back_with_what_was_said_there(self):
        self.run_js("""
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
        """)

    def test_a_terminal_of_the_box_goes_on_as_a_chat(self):
        self.run_js("""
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
        """)

    def test_a_move_asked_again_while_it_is_made_is_the_same_move(self):
        """The core fell in the middle and asks again under the same request: it was told `it is already moving`, and the client that nothing was done."""
        self.run_js("""
        const tabs = fakeTabs(); const w = await boot({ tabs }); const c = await w.fresh(); await c.say('alpha'); await c.done();
        const [a, b, other] = await Promise.all([c.call('terminal'), c.call('terminal'), code(c.call('chat'))]);
        need(a.tab === 't1' && b.tab === 't1' && tabs.opened.length === 1 && other === 'moving', [a, b, other]);
        tabs.rows[0].status = { state: 'idle' }; await Promise.all([c.call('chat'), c.call('chat')]); await c.until((x) => x.info.place === 'chat');
        need(tabs.closed.join() === 't1', tabs.closed);
        await c.call('close'); tabs.rows = [{ tab: 't5', agent: 'demo', dir: `${T}/work`, status: { state: 'idle' } }];
        const go = () => w.a.post('/v1/chats/adopt', { tab: 't5', argv: [] });
        const { close } = tabs; let come; const asked = new Promise((ok) => { come = ok; });
        tabs.close = async (t) => { await asked; return close(t); };
        const both = [go(), go()]; await w.a.get('/v1/chats'); come();
        const [x, y] = await Promise.all(both);
        need(x.id === y.id && tabs.closed.join() === 't1,t5', [x, y, tabs.closed]);
        """)

    def test_a_terminal_whose_conversation_is_not_found_stays_open(self):
        self.run_js("""
        const { world } = await import(%s); world();
        const adapter = `${T}/addons/demo/agent/chat.mjs`; // an agent with a transcript of its own
        fs.writeFileSync(adapter, `${fs.readFileSync(adapter, 'utf8').replace('export default', 'const make =')}
          export default (kit) => ({ ...make(kit), record: (S) => S.info.cwd + '/' + S.info.nativeId + '.jsonl', begun: (f) => fs.existsSync(f), wanted: () => true, history() {} });`);
        const tabs = fakeTabs(); const w = await boot({ tabs });
        const go = () => w.a.post('/v1/chats/adopt', { tab: 't5', argv: [] });
        tabs.rows = [{ tab: 't5', agent: 'demo', dir: `${T}/work`, status: { state: 'idle' } }]; tabs.sessions.t5 = 'n1'; tabs.records.t5 = `${T}/home/n1.jsonl`;
        fs.writeFileSync(tabs.records.t5, '{}\\n');
        need(await code(go()) === 'not_carried' && !tabs.closed.length && !w.engine.chats.size, 'an empty chat in its place');
        fs.renameSync(tabs.records.t5, `${T}/work/n1.jsonl`);
        const { id } = await go();
        need(tabs.closed.join() === 't5' && logOf(id)[0].v.nativeId === 'n1', logOf(id)[0]);
        """ % json.dumps(WORLD))

    def test_a_terminal_that_names_no_conversation_is_taken_only_when_it_can_be_told(self):
        self.run_js("""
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
        """)

    def test_a_chat_nobody_wrote_in_starts_new_in_the_terminal_and_brings_back_what_was_said_there(self):
        self.run_js("""
        const tabs = fakeTabs(); const w = await boot({ tabs }); const c = await w.fresh();
        await c.until((x) => x.info.nativeId); const first = c.info.nativeId; fs.rmSync(`${T}/agent/${first}.json`, { force: true });
        await c.call('terminal');
        need(!tabs.opened[0].args.length, tabs.opened[0].args);
        await sleep(20); fs.writeFileSync(`${T}/agent/there.json`, '["alpha in the terminal"]');
        tabs.rows[0].status = { state: 'idle' }; await c.call('chat');
        await c.until((x) => x.info.nativeId === 'there' && /alpha in the terminal/.test(said(x)));
        """)

    def test_a_terminal_closed_by_hand_brings_the_conversation_back(self):
        self.run_js("""
        const tabs = fakeTabs(); const w = await boot({ tabs }); const c = await w.fresh();
        await c.say('alpha'); await c.done(); await c.call('terminal');
        tabs.list = async () => null; await sleep(120); // the multiplexer does not answer: nothing is known
        need((await w.a.get(`/v1/chats/${c.id}`)).place === 'terminal', 'taken back on no news');
        tabs.list = async () => []; await c.until((x) => x.info.place === 'chat');
        """)

    # ---- settings

    def test_a_mode_of_the_process_starts_it_again_with_its_memory(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh();
        await c.say('alpha'); await c.done(); await c.call('mode', { mode: 'free' });
        await c.until((x) => x.info.mode === 'free' && x.info.proc);
        need(logOf(c.id).filter((m) => m.d === 'start').at(-1).v.args.join() === '--free', 'not told');
        await c.say('slow'); need(await code(c.call('mode', { mode: 'default' })) === 'busy', 'cut its work');
        """)

    def test_a_setting_chosen_asleep_is_there_awake(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh(); await c.say('alpha'); await c.done(); await c.call('sleep');
        await c.call('model', { model: 'm2' }); await c.call('mode', { mode: 'edits' }); need(c.info.model === 'm2' && !c.info.proc, c.info);
        await c.say('beta'); await c.done();
        const sent = logOf(c.id).filter((m) => m.d === 'i').map((m) => JSON.stringify(m.v.params));
        need(sent.some((x) => /"modelId":"m2"/.test(x)) && sent.some((x) => /"modeId":"edits"/.test(x)), sent);
        """)

    # ---- time

    def test_an_idle_agent_is_put_to_sleep_and_a_busy_one_is_not(self):
        self.run_js("""
        const w = await boot({ env: { SWARMBOX_CHAT_SLEEP_MINUTES: '0.005' } });
        const a = await w.fresh(); const b = await w.fresh();
        await a.say('alpha'); await a.done(); await b.say('ask'); await b.asked();
        await a.until((x) => !x.info.proc); await sleep(300); need(b.info.proc && b.asks.size === 1, 'put to sleep with a request open');
        """)

    def test_a_closed_conversation_is_kept_its_days_and_then_deleted(self):
        self.run_js("""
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
        """)

    def test_zero_days_deletes_at_once_but_never_the_only_copy(self):
        self.run_js("""
        const w = await boot({ env: { SWARMBOX_CHAT_KEEP_DAYS: '0' } }); const closed = `${T}/state/swarmbox/chat/closed`;
        const a = await w.fresh(); await a.say('alpha'); await a.done(); await a.call('close');
        need(!fs.existsSync(`${closed}/${a.id}`), 'kept');
        const b = await w.fresh(); await b.say('beta'); await b.done(); fs.unlinkSync(`${T}/agent/${b.info.nativeId}.json`); await b.call('close');
        need(fs.existsSync(`${closed}/${b.id}/log.jsonl`), 'the only copy was deleted');
        """)

    # ---- windows

    def test_a_window_that_comes_back_gets_only_what_it_missed(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh(); await c.say('alpha'); await c.done();
        c.close(); await c.call('prompt', { text: 'beta' }); await sleep(150);
        await c.open(); await c.until((x) => /You said: beta/.test(said(x)) && !x.info.turn); need(c.full === 1, 'sent whole again');
        const d = await w.open(c.id); need(JSON.stringify(d.items) === JSON.stringify(c.items), 'two windows differ');
        """)

    def test_the_text_a_program_reads_has_the_request_and_its_numbered_options(self):
        self.run_js("""
        const w = await boot(); const c = await w.fresh(); await c.say('ask'); await c.asked();
        const { text } = await w.a.get(`/v1/chats/${c.id}/text`);
        need(/^> ask$/m.test(text) && /Do you allow run: make it\\?/.test(text) && /1\\. Allow\\n {2}2\\. Deny/.test(text), text);
        """)


if __name__ == "__main__":
    unittest.main()
