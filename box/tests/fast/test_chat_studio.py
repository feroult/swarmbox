"""The Studio with the conversations of the Chat (chat-link.mjs, routes-chat.mjs, docs/chat-mode.md): a chat is in the tab list beside the
terminals, made, renamed, prompted, answered and closed by the routes of a tab, and its page is fed over the gateway, for no other site.
The real gateway on 127.0.0.1:0, a herdr-core that is away, and the real engine with the fake agent.

Run: python3 tests/fast/test_chat_studio.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from chat_support import chat_world  # noqa: E402
from helpers import ROOT, stage_herdr_web  # noqa: E402

PRELUDE = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { createGateway } from './server.mjs';
import { HerdrClient } from './hc-client.mjs';
import { ChatLink } from './chat-link.mjs';
const W = process.env.WORLD;
const hc = new HerdrClient('/nonexistent', { quiet: true });
const link = new ChatLink({ retryMs: 20 });
const opened = [];
const gw = createGateway({ hc, chats: link, promptsFile: '', layoutFile: '', sysopPollMs: 60000, burstMs: 5, runWorktreeCmd: async (a) => {
  opened.push(a.join(' '));
  return a[0] === 'create' ? { path: `${W}/work`, branch: 'sb/x', base: 'main', repo_root: W } : { ok: true };
}, core: {
  group: async (name) => ({ worktrees: [], repositories: [], here: [], beside: [] }),
  act: async (name, action, dir) => { if (action !== 'used') opened.push(`${action} ${dir}`); return { result: { removed: true } }; },
  sessions: async () => [],
  actOn: async (id) => { await link.post(id.slice(4), 'close'); return { session: { id, state: 'closed', revision: 1 } }; },
} });
// the core names each chat it sees
const named = new Set();
const name = ({ terminals }) => { for (const { address: a, kind } of terminals) if (kind === 'chat' && !named.has(a)) { named.add(a); link.post(a, 'labels', { labels: { 'swarmbox.session': `ses_${a}` } }).catch(() => named.delete(a)); } };
hc.on('hc-event', name);
hc.on('snapshot', (terminals) => name({ terminals }));
await new Promise((ok) => gw.server.listen(0, '127.0.0.1', ok));
const base = `http://127.0.0.1:${gw.server.address().port}`;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function until(test, what = String(test)) {
  for (let i = 0; i < 1000; i++) { const v = await test(); if (v) return v; await sleep(10); }
  throw new Error(`waited for ${what}`);
}
async function api(method, p, body, origin = base) {
  const r = await fetch(base + p, { method, headers: { 'Content-Type': 'application/json', Origin: origin }, body: body === undefined ? undefined : JSON.stringify(body) });
  return { status: r.status, body: await r.json().catch(() => ({})) };
}
const row = (id) => hc.listSnapshot().find((t) => t.address === id);
const make = async (o = {}) => (await api('POST', '/api/tabs', { preset: 'agent', agent: 'demo', view: 'chat', cwd: `${W}/work`, worktree_choice: 'same', ...o })).body.address;
const ws = (p, origin = base) => { const s = new WebSocket(base.replace('http', 'ws') + p, { headers: { Origin: origin } }); s.got = []; s.onmessage = (e) => s.got.push(JSON.parse(e.data)); s.onclose = (e) => { s.code = e.code; }; return s; };
await until(() => link.up);
try {
%s
} catch (err) { console.error(err.stack); process.exitCode = 1; }
gw.shutdown();
process.exit();
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Studio(unittest.TestCase):
    def run_js(self, body):
        tmp, env = chat_world(self)
        web = os.path.join(tmp, "web")
        stage_herdr_web(web)
        shutil.copytree(os.path.join(ROOT, "container", "web", "herdr", "chat"), os.path.join(web, "chat"))
        ws = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws)
        shutil.copyfile(os.path.join(ROOT, "tests", "support", "tiny_ws.mjs"), os.path.join(ws, "index.js"))
        with open(os.path.join(ws, "package.json"), "w") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        p = subprocess.run(["node", "--input-type=module", "-"], input=PRELUDE.replace("%s", body), env=env, cwd=web, stdout=subprocess.PIPE,
                           stderr=subprocess.PIPE, universal_newlines=True, timeout=60)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)

    def test_a_page_that_takes_a_chat_for_a_terminal_does_not_make_it_the_active_tab(self):
        self.run_js("""
        const a = await make(); const b = await make();
        await until(() => row(a) && row(b));
        await api('POST', `/api/tabs/${b}/focus?by=page`, {});
        const { readActiveTab } = await import('./hc-client.mjs');
        assert.equal(readActiveTab(), b);
        const s = ws(`/ws/pty/${a}?cols=100&rows=30&clientId=old`);
        await until(() => s.code);
        assert.deepEqual(s.got.map((m) => m.type), ['closed']);
        assert.equal(readActiveTab(), b);
        """)

    def test_a_message_of_the_page_arrives_and_a_repeat_of_its_request_sends_it_once(self):
        # box-call.js names each action (X-SwarmBox-Action), so the gateway reads the body before the route passes it on
        self.run_js(r"""
        const id = await make();
        const post = () => fetch(`${base}/api/chat/chats/${id}/prompt`, { method: 'POST', signal: AbortSignal.timeout(5000), body: JSON.stringify({ text: 'x'.repeat(5 << 20) }),
          headers: { 'Content-Type': 'application/json', Origin: base, 'X-SwarmBox-Action': 'action-0001' } });
        assert.equal((await post()).status, 200);
        assert.equal((await post()).status, 200);
        const page = ws(`/ws/chat/${id}`);
        const seen = () => page.got.flatMap((m) => (m.op === 'all' ? m.items : m.op === 'set' && m.add ? [{ id: m.id, ...m.patch }] : []));
        await until(() => seen().some((i) => i.type === 'text'));
        const items = seen();
        assert.equal(items.filter((i) => i.type === 'user').length, 1);
        """)

    def test_a_chat_lives_in_the_tab_list(self):
        self.run_js(r"""
        const page = ws('/ws/events');
        const last = () => page.got.filter((m) => m.terminals).at(-1);
        const id = await make({ title: 'The api', text: 'hello there' });
        const t = await until(() => (last()?.terminals || []).find((x) => x.address === id && x.status.state === 'done'));
        assert.deepEqual([t.kind, t.cwd, t.labels['swarmbox.title'], t.status.app], ['chat', `${W}/work`, 'The api', 'demo']);
        assert.equal(last().chat, true);
        assert.equal(last().active, id);
        assert.equal(last().prompts[id].text, 'hello there');
        assert.match(last().replies[id].text, /You said: hello there/);
        // one that is open is not parked
        assert.deepEqual(last().parked, []);

        assert.equal((await api('PATCH', `/api/tabs/${id}`, { title: 'Backend' })).status, 200);
        await until(() => row(id).labels['swarmbox.title'] === 'Backend' && row(id).labels['swarmbox.past_titles'] === '["The api"]');
        assert.equal((await api('POST', `/api/tabs/${id}/keys`, { keys: ['enter'] })).status, 409);
        assert.equal((await api('DELETE', `/api/tabs/${id}`)).status, 200);
        await until(() => !row(id));
        assert.equal((await api('POST', `/api/tabs/${id}/focus`)).status, 404);
        """)

    def test_its_messages_are_the_history_of_the_last_prompt_bar(self):
        self.run_js(r"""
        const page = ws('/ws/events');
        const id = await make({ text: 'the first' });
        await until(() => row(id).status.state === 'done');
        assert.equal((await api('POST', `/api/tabs/${id}/send`, { text: 'the second' })).status, 200);
        const p = await until(() => page.got.filter((m) => m.prompts).map((m) => m.prompts[id]).find((x) => x && x.text === 'the second'));
        const { prompts } = await (await fetch(`${base}/api/tabs/${id}/prompts`)).json();
        assert.deepEqual(prompts.map((x) => x.text), ['the first', 'the second']);
        assert.deepEqual([p.n, p.id], [2, prompts[1].id]);
        """)

    def test_it_is_prompted_answered_and_stopped_as_a_tab(self):
        self.run_js(r"""
        const id = await make({ title_source: 'auto' });
        const state = (s) => until(() => row(id)?.status.state === s, s);
        await until(() => row(id));
        const events = [];
        hc.on('hc-event', ({ event }) => events.push([event.type, event.data.status.state]));
        const heard = (from, ...types) => events.slice(from).filter((e) => types.includes(e[0])).map((e) => e.join(' '));
        await api('POST', `/api/tabs/${id}/send`, { text: 'ask' });
        await state('blocked');
        assert.equal(row(id).status.msg, 'make it');
        assert.equal((await api('POST', `/api/tabs/${id}/answer`, { decision: 'allow' })).status, 200);
        await state('done');
        assert.match(link.replies()[id].text, /It is made/);
        // the rest of the box hears the start, the request and the end, whether or not the work after the answer was seen
        const told = heard(0, 'status', 'turn');
        assert.deepEqual(told.slice(0, 2), ['status working', 'status blocked']);
        assert.ok(['turn done', 'status working,status done'].includes(told.slice(2).join()), told.join());
        assert.equal((await api('POST', `/api/tabs/${id}/answer`, { decision: 'allow' })).status, 409);
        await api('POST', `/api/tabs/${id}/send`, { text: 'slow' });
        await state('working');
        // what the list shows does not change with each word
        await sleep(200);
        const n = events.length;
        await sleep(300);
        assert.equal(events.length, n, JSON.stringify(events.slice(n)));
        assert.equal((await api('POST', `/api/tabs/${id}/interrupt`)).status, 200);
        await state('done');
        """)

    def test_its_page_is_fed_through_the_gateway(self):
        self.run_js(r"""
        const id = await make();
        const s = ws(`/ws/chat/${id}`);
        await until(() => s.got.find((m) => m.op === 'all'));
        const want = '11111111-1111-4111-8111-111111111111';
        assert.equal((await api('POST', `/api/chat/chats/${id}/prompt`, { text: 'hello', id: want })).body.id, want);
        await until(() => s.got.some((m) => m.op === 'info' && m.patch.turn === false));
        // back after a cut: only what it missed
        const { boot } = s.got[0];
        const n = s.got.findLast((m) => m.n).n;
        s.close();
        await api('POST', `/api/chat/chats/${id}/prompt`, { text: 'again' });
        const b = ws(`/ws/chat/${id}?after=${n}&boot=${boot}`);
        await until(() => b.got.some((m) => m.op === 'info' && m.patch.turn === false));
        assert.ok(!b.got.some((m) => m.op === 'all'));
        assert.equal((await api('GET', '/api/chat/agents')).body.agents[0].id, 'demo');
        assert.equal((await api('GET', `/api/chat/chats/${id}/items?before=${want}`)).status, 200);
        // a refusal comes with its code; what is not the page's is not there
        assert.deepEqual([(await api('POST', `/api/chat/chats/${id}/prompt`, { text: ' ' })).body.error, (await api('POST', `/api/chat/chats/${id}/close`, {})).status, (await api('POST', '/api/chat/chats', {})).status], ['empty', 404, 404]);
        // a quiet conversation still says that its connection lives
        await until(() => b.got.some((m) => m.op === 'beat'));
        await api('DELETE', `/api/tabs/${id}`);
        await until(() => b.code);
        const gone = ws(`/ws/chat/${id}`);
        await until(() => gone.code);
        assert.equal(gone.code, 4404);
        """)

    def test_another_site_reaches_nothing(self):
        self.run_js(r"""
        const id = await make();
        const evil = 'https://example.org';
        assert.equal((await api('POST', `/api/chat/chats/${id}/prompt`, { text: 'rm' }, evil)).status, 403);
        const s = ws(`/ws/chat/${id}`, evil);
        await until(() => s.code);
        assert.equal(s.got.length, 0);
        assert.equal(row(id).status.state, 'idle');
        """)

    def test_a_worktree_is_offered_as_for_a_tab_and_not_left_behind(self):
        self.run_js(r"""
        const id = await make({ worktree_choice: 'new' });
        await until(() => row(id));
        assert.equal(row(id).labels['swarmbox.branch'], 'sb/x');
        await api('DELETE', `/api/tabs/${id}`);
        assert.ok(opened.includes(`tidy ${W}/work`));
        opened.length = 0;
        const open = await make();
        const resume_id = await until(() => link.chat(open)?.native_id);
        const r = await api('POST', '/api/tabs', { preset: 'agent', agent: 'demo', view: 'chat', cwd: `${W}/work`, worktree_choice: 'new', resume_id });
        assert.deepEqual([r.status, r.body.error, r.body.chat], [409, 'in_use', open]);
        assert.deepEqual(opened, [`create ${W}/work`, `remove ${W}/work`]);
        """)

    def test_no_engine_no_chats_and_they_come_back_with_it(self):
        self.run_js(r"""
        const id = await make();
        await until(() => row(id));
        link.req.destroy();
        await until(() => !link.up);
        await until(() => link.up && row(id));
        fs.renameSync(link.socketPath, `${link.socketPath}.away`);
        link.req.destroy();
        await until(() => !link.up);
        await sleep(60);
        assert.equal(row(id), undefined);
        assert.deepEqual([(await api('GET', '/api/chat/agents')).status, (await api('POST', '/api/tabs', { preset: 'agent', agent: 'demo', view: 'chat' })).body.error], [503, 'chat_off']);
        fs.renameSync(`${link.socketPath}.away`, link.socketPath);
        await until(() => row(id));
        """)

    def test_the_setting_hides_the_chat_and_ends_nothing(self):
        self.run_js(r"""
        const id = await make();
        await until(() => row(id));
        const { shown } = link;
        link.shown = () => false;
        link.refresh();
        await until(() => !link.up && !row(id));
        await sleep(60); // it does not look for the engine again
        assert.equal(link.up, false);
        assert.equal((await api('POST', '/api/tabs', { preset: 'agent', agent: 'demo', view: 'chat', cwd: `${W}/work`, worktree_choice: 'same' })).body.error, 'chat_off');
        link.shown = shown;
        link.refresh();
        await until(() => link.up && row(id));
        """)


if __name__ == "__main__":
    unittest.main(verbosity=2)
