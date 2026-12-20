"""The prompts the user sends to each agent tab, on the server (prompt-store.mjs, session-hub.mjs recordPrompt, docs/last-prompt.md).

The store keeps the newest prompts of each tab (a tab is its address and its created_ms), saved to one file; the gateway records what
a page sends as {type: 'prompt'} on a PTY socket, what a Studio button types (POST /api/tabs/<t>/send), and gives the newest of each
agent tab to every page (a `prompts` message, and the `prompts` of each snapshot) and the list on GET /api/tabs/<t>/prompts. A shell
tab is never recorded.

Real programs: the server modules under node, a fake herdr client and a fake `ws`.
Run with: python3 -W error tests/fast/test_last_prompt_web.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, stage_herdr_web  # noqa: E402

WEB = os.path.join(ROOT, "container", "web", "herdr")
ADDONS = os.path.join(ROOT, "container", "addons")

STORE = r"""
import fs from 'node:fs';
import { createPromptStore, MAX_PER_TAB, MAX_CHARS, MAX_TABS } from './prompt-store.mjs';
const dir = process.argv[2];
let clock = 1000;
const now = () => clock;
const out = {};
const t1 = { address: 't1', created_ms: 5 };
let s = createPromptStore({ now });
out.added = [s.add(t1, '  primeiro\r\n pedido  ', 'terminal'), s.add(t1, 'primeiro\n pedido'), s.add({ address: 't1' }, '')];
clock += 2500;
out.again = s.add(t1, 'primeiro\n pedido', 'studio');
out.list = s.list(t1);
out.otherTerminal = s.list({ address: 't1', created_ms: 6 });
s.add({ address: 't1', created_ms: 6 }, 'novo terminal no mesmo endereço');
out.afterReuse = s.list({ address: 't1', created_ms: 6 }).map((p) => p.text);
out.badSrc = (s.add({ address: 't9', created_ms: 1 }, 'x y', 'whatever'), s.list({ address: 't9', created_ms: 1 })[0].src);
for (let i = 0; i < MAX_PER_TAB + 5; i++) { clock += 3000; s.add({ address: 't2', created_ms: 1 }, `pedido ${i}`); }
const l2 = s.list({ address: 't2', created_ms: 1 });
out.cap = { n: l2.length, first: l2[0].text, last: l2[l2.length - 1].text };
out.clip = s.add({ address: 't3', created_ms: 1 }, 'a'.repeat(MAX_CHARS + 50)) && s.list({ address: 't3', created_ms: 1 })[0].text.length;
out.last = s.lastByTab([{ address: 't2', created_ms: 1 }, { address: 't4', created_ms: 1 }, { address: 't1', created_ms: 9 }]);
// at most MAX_TABS tabs: the least recently prompted goes
const many = createPromptStore({ now });
for (let i = 0; i <= MAX_TABS; i++) { clock += 10; many.add({ address: `a${i}`, created_ms: 1 }, `pedido ${i}`); }
out.tabs = { size: many.size(), oldestGone: many.list({ address: 'a0', created_ms: 1 }).length, newestKept: many.list({ address: `a${MAX_TABS}`, created_ms: 1 }).length };
// saved and read back; a broken file is an empty store
const file = `${dir}/state/prompts.json`;
const saved = createPromptStore({ file, now, saveDelayMs: 0 });
saved.add(t1, 'salvo em disco');
saved.flush();
out.mode = (fs.statSync(file).mode & 0o777).toString(8);
out.reloaded = createPromptStore({ file }).list(t1).map((p) => p.text);
// a pinned session: woken in a new terminal (another address, another created_ms), it keeps its prompts, saved under its pin
const pinned = createPromptStore({ file: `${dir}/state/pinned.json`, now, saveDelayMs: 0 });
const before = { address: 'p1', created_ms: 10, labels: { 'swarmbox.pin_id': 'p_abc' } };
pinned.add(before, 'antes de estacionar');
const woken = { address: 'p7', created_ms: 70, labels: { 'swarmbox.pin_id': 'p_abc' } };
pinned.add(woken, 'depois de acordar');
pinned.flush();
const reread = createPromptStore({ file: `${dir}/state/pinned.json` });
out.woken = { list: reread.list(woken).map((p) => p.text), last: reread.lastByTab([woken]).p7 && reread.lastByTab([woken]).p7.n,
  oldAddress: reread.list({ address: 'p1', created_ms: 10 }).length };
// a pinned tab of an older store, kept by its address, moves to its pin at its next prompt
const older = createPromptStore({ now });
older.add({ address: 'q1', created_ms: 3 }, 'guardado pelo endereço');
const q = { address: 'q1', created_ms: 3, labels: { 'swarmbox.pin_id': 'p_q' } };
out.migrated = { seen: older.list(q).map((p) => p.text) };
older.add(q, 'já pelo pin');
out.migrated.after = older.list({ address: 'q9', created_ms: 9, labels: { 'swarmbox.pin_id': 'p_q' } }).map((p) => p.text);
out.migrated.size = older.size();
fs.writeFileSync(`${dir}/broken.json`, '{not json');
out.broken = createPromptStore({ file: `${dir}/broken.json` }).size();
console.log(JSON.stringify(out));
"""

GATEWAY = r"""
import { EventEmitter } from 'node:events';
import { FakeWs } from './node_modules/ws/index.js';
const { createGateway } = await import('./server.mjs');
const dir = process.argv[2];
class FakeHc extends EventEmitter {
  constructor() {
    super();
    this.terminals = new Map([
      ['t1', { address: 't1', name: 'claude', state: 'live', cols: 100, rows: 30, created_ms: 1, argv: ['claude'],
               status: { app: 'claude-code', state: 'idle' } }],
      ['t2', { address: 't2', name: 'shell', state: 'live', cols: 100, rows: 30, created_ms: 2, argv: ['bash', '-l'], labels: {} }],
    ]);
    this.sent = [];
  }
  async start() {}
  close() {}
  listSnapshot() { return Array.from(this.terminals.values()); }
  async call(method, params) { if (method === 'terminal.send') this.sent.push(params); return { ok: true }; }
  async attach() { return { write() {}, resize() {}, focus() {}, close() {} }; }
}
const hc = new FakeHc();
const { server, wss, shutdown } = createGateway({ hc, promptsFile: `${dir}/prompts.json` });
const tick = () => new Promise((r) => setTimeout(r, 5));
const msgs = (ws, type) => ws.sent.map((m) => { try { return JSON.parse(m); } catch (_) { return null; } }).filter((m) => m && m.type === type);
const ev = new FakeWs();
wss.emit('connection', ev, {}, new URL('http://127.0.0.1:7681/ws/events?clientId=desk'));
async function pty(termId) {
  const ws = new FakeWs();
  wss.emit('connection', ws, {}, new URL(`http://127.0.0.1:7681/ws/pty/${termId}?cols=100&rows=30`));
  await tick();
  return ws;
}
const out = {};
const p1 = await pty('t1');
p1.emit('message', Buffer.from(JSON.stringify({ type: 'prompt', text: 'refatora o compositor' })), false);
await tick();
out.broadcast = msgs(ev, 'prompts').map((m) => m.prompts);
const p2 = await pty('t2');
p2.emit('message', Buffer.from(JSON.stringify({ type: 'prompt', text: 'ls -la no shell' })), false);
await tick();
out.shellBroadcasts = msgs(ev, 'prompts').length;
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;
const send = await fetch(`${base}/api/tabs/t1/send`, { method: 'POST', headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({ text: 'faz o push e abre o PR', force: true }) });
out.sendStatus = send.status;
out.hcSent = hc.sent.map((p) => p.text);
out.list = (await (await fetch(`${base}/api/tabs/t1/prompts`)).json()).prompts.map((p) => [p.text, p.src]);
out.shellList = (await (await fetch(`${base}/api/tabs/t2/prompts`)).json()).prompts;
out.unknown = (await fetch(`${base}/api/tabs/t9/prompts`)).status;
const ev2 = new FakeWs();
wss.emit('connection', ev2, {}, new URL('http://127.0.0.1:7681/ws/events?clientId=late'));
const snap = msgs(ev2, 'snapshot')[0];
out.snapshot = Object.fromEntries(Object.entries(snap.prompts).map(([k, v]) => [k, [v.text, v.src, v.n]]));
const record = (tab, body) => fetch(`${base}/api/tabs/${tab}/prompts`, { method: 'POST', headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify(body) });
const rec = await record('t1', { text: 'roda os testes lentos', src: 'sysop' });
out.sysopRecord = [rec.status, (await rec.json()).recorded];
out.sysopBadSrc = (await record('t1', { text: 'x y', src: 'studio' })).status;
out.sysopShell = (await (await record('t2', { text: 'ls -la', src: 'sysop' })).json()).recorded;
out.sysopList = (await (await fetch(`${base}/api/tabs/t1/prompts`)).json()).prompts.map((p) => [p.text, p.src]).slice(-1);
out.sysopHcSent = hc.sent.length;
await new Promise((r) => server.close(r));
shutdown();
out.saved = JSON.parse((await import('node:fs')).readFileSync(`${dir}/prompts.json`, 'utf8')).tabs.t1.prompts.map((p) => p.text);
console.log(JSON.stringify(out));
process.exit(0);
"""


def run(script, cwd, args=()):
    path = os.path.join(cwd, "run.mjs")
    with open(path, "w", encoding="utf-8") as f:
        f.write(script)
    env = dict(os.environ, HOME=cwd, XDG_STATE_HOME=os.path.join(cwd, "xdg-state"), XDG_CONFIG_HOME=os.path.join(cwd, "xdg-config"),
               XDG_DATA_HOME=os.path.join(cwd, "xdg-data"), SB_RUN_DIR=os.path.join(cwd, "run"), SWARMBOX_TEST_IMAGE_ADDONS=ADDONS,
               SWARMBOX_MOBILE_ENABLED="0")
    for k in ("HC_TERMINAL_SOCKET", "HC_SCOPE", "HC_TERMINAL_ID"):
        env.pop(k, None)
    r = subprocess.run(["node", path, cwd] + list(args), cwd=cwd, env=env, capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        raise RuntimeError(r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class PromptStoreTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="swarmbox-test-prompts.")
        shutil.copy(os.path.join(WEB, "prompt-store.mjs"), cls.tmp)
        cls.out = run(STORE, cls.tmp)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, True)

    def test_a_prompt_is_kept_trimmed_and_the_same_one_at_once_only_once(self):
        self.assertEqual(self.out["added"], [True, False, False])
        self.assertEqual(self.out["again"], True)
        self.assertEqual([(p["text"], p["src"]) for p in self.out["list"]],
                         [("primeiro\n pedido", "terminal"), ("primeiro\n pedido", "studio")])

    def test_a_new_terminal_at_an_old_address_starts_with_no_prompts(self):
        self.assertEqual(self.out["otherTerminal"], [])
        self.assertEqual(self.out["afterReuse"], ["novo terminal no mesmo endereço"])

    def test_a_pinned_session_keeps_its_prompts_in_a_new_terminal(self):
        self.assertEqual(self.out["woken"], {"list": ["antes de estacionar", "depois de acordar"], "last": 2, "oldAddress": 0})

    def test_a_pinned_tab_kept_by_its_address_moves_to_its_pin(self):
        self.assertEqual(self.out["migrated"], {"seen": ["guardado pelo endereço"],
                                                "after": ["guardado pelo endereço", "já pelo pin"], "size": 1})

    def test_an_unknown_source_is_a_terminal_one(self):
        self.assertEqual(self.out["badSrc"], "terminal")

    def test_a_tab_keeps_its_newest_prompts_each_clipped(self):
        self.assertEqual(self.out["cap"], {"n": 20, "first": "pedido 5", "last": "pedido 24"})
        self.assertEqual(self.out["clip"], 4000)

    def test_the_snapshot_has_the_newest_prompt_of_each_live_tab_that_has_one(self):
        last = self.out["last"]
        self.assertEqual(sorted(last), ["t2"])
        self.assertEqual((last["t2"]["text"], last["t2"]["n"]), ("pedido 24", 20))

    def test_the_least_recently_prompted_tab_goes_past_the_cap(self):
        self.assertEqual(self.out["tabs"], {"size": 80, "oldestGone": 0, "newestKept": 1})

    def test_prompts_are_saved_private_and_read_back_and_a_broken_file_is_empty(self):
        self.assertEqual(self.out["mode"], "600")
        self.assertEqual(self.out["reloaded"], ["salvo em disco"])
        self.assertEqual(self.out["broken"], 0)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class GatewayPromptsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="swarmbox-test-prompts-web.")
        web = os.path.join(cls.tmp, "web")
        stage_herdr_web(web)
        ws_dir = os.path.join(web, "node_modules", "ws")
        os.makedirs(ws_dir)
        with open(os.path.join(ws_dir, "package.json"), "w", encoding="utf-8") as f:
            json.dump({"name": "ws", "type": "module", "main": "index.js"}, f)
        with open(os.path.join(ws_dir, "index.js"), "w", encoding="utf-8") as f:
            f.write("import { EventEmitter } from 'node:events';\n"
                    "export class WebSocketServer extends EventEmitter {\n"
                    "  constructor() { super(); this.clients = new Set(); }\n"
                    "  handleUpgrade(_req, _sock, _head, cb) { cb(new FakeWs()); }\n"
                    "  close() {}\n"
                    "}\n"
                    "export class FakeWs extends EventEmitter {\n"
                    "  constructor() { super(); this.readyState = 1; this.sent = []; }\n"
                    "  send(d) { this.sent.push(d); }\n"
                    "  ping() {}\n"
                    "  close() { this.readyState = 3; this.emit('close'); }\n"
                    "}\n")
        with open(os.path.join(web, "package.json"), "w", encoding="utf-8") as f:
            f.write('{"type": "module"}')
        cls.out = run(GATEWAY, web)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, True)

    def test_a_prompt_typed_in_an_agent_tab_goes_to_every_page(self):
        b = self.out["broadcast"]
        self.assertEqual(len(b), 1)
        self.assertEqual((b[0]["t1"]["text"], b[0]["t1"]["src"], b[0]["t1"]["n"]), ("refatora o compositor", "terminal", 1))

    def test_a_shell_tab_is_never_recorded(self):
        self.assertEqual(self.out["shellBroadcasts"], 1)   # still only the agent tab's
        self.assertEqual(self.out["shellList"], [])

    def test_a_studio_button_send_is_recorded_and_listed_oldest_first(self):
        self.assertEqual(self.out["sendStatus"], 200)
        self.assertEqual(self.out["hcSent"], ["faz o push e abre o PR"])
        self.assertEqual(self.out["list"], [["refatora o compositor", "terminal"], ["faz o push e abre o PR", "studio"]])

    def test_an_unknown_tab_has_no_prompts_to_list(self):
        self.assertEqual(self.out["unknown"], 404)

    def test_a_page_that_connects_later_gets_the_newest_prompt_in_its_snapshot(self):
        self.assertEqual(self.out["snapshot"], {"t1": ["faz o push e abre o PR", "studio", 2]})

    def test_a_prompt_the_sysop_typed_past_the_studio_is_recorded_for_an_agent_only(self):
        # swarmbox-tabs types into the terminal itself: the sysop tells the Studio, which types nothing more
        self.assertEqual(self.out["sysopRecord"], [200, True])
        self.assertEqual(self.out["sysopList"], [["roda os testes lentos", "sysop"]])
        self.assertEqual(self.out["sysopHcSent"], 1)
        self.assertEqual(self.out["sysopBadSrc"], 400)
        self.assertFalse(self.out["sysopShell"])

    def test_the_prompts_are_saved_when_the_server_stops(self):
        self.assertEqual(self.out["saved"], ["refatora o compositor", "faz o push e abre o PR", "roda os testes lentos"])


if __name__ == "__main__":
    unittest.main()
