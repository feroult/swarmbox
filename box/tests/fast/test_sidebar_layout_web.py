"""The order of the Studio's agent list on the server (layout-store.mjs, session-hub.mjs, GET/PATCH /api/layout, docs/sidebar-order.md).

The store keeps the user's order of the repository groups and of the cards of each, what is folded or kept awake, the tide's
preferences (after how many quiet minutes a card dozes, the list's density) and its clocks (when the user was last on a card, woke it): what is new goes at the end, what is gone leaves without moving anything else, a group that empties keeps its place, and a
move that names unknown keys or forgets some is mended. The gateway puts the layout and the last answers of the quiet agents in each
snapshot and sends every page a `layout` message when a page changes it.

Real programs: the server modules under node, a fake herdr client and a fake `ws`.
Run with: python3 -W error tests/fast/test_sidebar_layout_web.py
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

ADDONS = os.path.join(ROOT, "container", "addons")

STORE = r"""
import fs from 'node:fs';
import { createLayoutStore, MAX_GROUPS } from './layout-store.mjs';
const dir = process.argv[2];
const tab = (address, created_ms, root, state = 'idle') => ({ address, created_ms, repo: { root, name: root }, status: { state } });
const out = {};
const s = createLayoutStore();
const a1 = tab('t1', 1, '/w/a'), b1 = tab('t2', 2, '/w/b'), a2 = tab('t3', 3, '/w/a');
out.first = [s.sync([a1, b1, a2]), s.get()];
out.again = s.sync([a1, b1, a2]);
// the user puts b first and t3 before t1
out.moved = [s.patch({ groups: ['repo:/w/b', 'repo:/w/a'] }), s.patch({ cards: { 'repo:/w/a': ['t3@3', 't1@1'] } })];
// a group's only agent closes: the group keeps its place, and the new agent of that repository comes back there
s.sync([a1, a2]);
out.emptied = s.get();
s.sync([a1, a2, tab('t4', 4, '/w/b'), tab('t5', 5, '/w/c')]);
out.back = s.get();
// a move from a page a step behind: unknown keys dropped, forgotten ones kept after the named ones
s.patch({ cards: { 'repo:/w/a': ['zz@9', 't1@1'] }, groups: ['repo:/w/c', 'nope'] });
out.mended = s.get();
// folds and the preference
s.patch({ collapsed: { 'repo:/w/c': true, 'repo:/w/none': true, 'repo:/w/a': 'yes' }, folded: { 't1@1': true, 't3@3': false, 'zz@9': true } });
out.folds = [s.get().collapsed, s.get().folded];
out.unchanged = s.patch({ collapsed: { 'repo:/w/c': true }, folded: { 't1@1': true } });
s.patch({ folded: { 't1@1': null } });
out.unfolded = s.get().folded;
s.patch({ folded: { 't1@1': true } });
s.sync([tab('t3', 3, '/w/a'), tab('t4', 4, '/w/b'), tab('t5', 5, '/w/c')]);
out.closedFold = s.get().folded;
// a card kept awake goes back to the tide once it works again
s.sync([tab('t3', 3, '/w/a', 'working'), tab('t4', 4, '/w/b'), tab('t5', 5, '/w/c')]);
out.awakeWorks = s.get().folded;
// the tide's preferences: only the choices the page offers
out.prefs = [s.patch({ prefs: { fold_after_min: 5, density: 'focus' } }), s.patch({ prefs: { fold_after_min: 7, density: 'x' } }), s.get().prefs];
// the tide's clocks (a page's Date.now()): seen only goes forward, woke is set or put back (null); unknown cards, bad times and one an
// hour or more ahead of the server are refused; a closed card's clocks are forgotten
const T = Date.now(), ago = (m) => Object.fromEntries(Object.entries(m).map(([k, v]) => [k, T - v]));
out.clocks = [
  s.patch({ seen: { 't4@4': T - 5000, 'zz@9': T, 't5@5': 'x' }, woke: { 't4@4': T - 9000, 't5@5': T + 2 * 3600000 } }),
  s.patch({ seen: { 't4@4': T - 9000 } }),
];
out.clocks.push(ago(s.get().seen), ago(s.get().woke));
s.patch({ woke: { 't4@4': null } });
out.wokeUndone = s.get().woke;
s.patch({ seen: { 't5@5': T } });
s.sync([tab('t3', 3, '/w/a', 'working'), tab('t4', 4, '/w/b')]);
out.closedClock = ago(s.get().seen);
// past the cap, the earliest groups with no agent go
const big = createLayoutStore();
for (let i = 0; i < MAX_GROUPS + 3; i++) big.sync([tab(`t${i}`, i, `/w/g${i}`)]);
const g = big.get().groups;
out.cap = [g.length, g[0], g[g.length - 1]];
// saved private, read back; a broken file is an empty layout; a saved file of the wrong shape is mended
const file = `${dir}/state/layout.json`;
const saved = createLayoutStore({ file, saveDelayMs: 0 });
saved.sync([a1, b1]);
saved.patch({ groups: ['repo:/w/b', 'repo:/w/a'], collapsed: { 'repo:/w/b': true } });
saved.flush();
out.mode = (fs.statSync(file).mode & 0o777).toString(8);
out.reloaded = createLayoutStore({ file }).get();
fs.writeFileSync(`${dir}/broken.json`, '{not json');
out.broken = createLayoutStore({ file: `${dir}/broken.json` }).get().groups;
fs.writeFileSync(`${dir}/odd.json`, JSON.stringify({ groups: ['g', 'g', 7], cards: { g: 'x', h: ['k'] }, collapsed: ['g', 'gone'], folded: { k: 'yes', j: true, i: false }, accents: { g: 2, gone: 1, x: 9 }, prefs: { fold_after_min: 3 }, seen: { k: 5, j: 'x' }, woke: { k: -1 } }));
out.odd = createLayoutStore({ file: `${dir}/odd.json` }).get();
// colours: every group on screen its own while there are enough, kept when the groups move and when others come and go
const c = createLayoutStore();
const seven = Array.from({ length: 6 }, (_, i) => tab(`c${i}`, i, `/w/c${i}`));
c.sync(seven);
const acc = () => c.get().accents;
out.colours = { six: new Set(Object.values(acc())).size };
const before = acc();
c.patch({ groups: c.get().groups.slice().reverse() });
c.sync(seven.slice(1));
out.colours.kept = Object.keys(before).slice(1).every((g) => acc()[g] === before[g]);
c.sync(seven.slice(1).concat([tab('n1', 50, '/w/new')]));
out.colours.newTakesTheFreeOne = acc()['repo:/w/new'] === before['repo:/w/c0'];
c.sync(seven.slice(1).concat([tab('n1', 50, '/w/new'), tab('n2', 51, '/w/c0')]));
out.colours.seventh = Object.keys(acc()).length;
console.log(JSON.stringify(out));
"""

GATEWAY = r"""
import fs from 'node:fs';
import { EventEmitter } from 'node:events';
import { FakeWs } from './node_modules/ws/index.js';
const { createGateway } = await import('./server.mjs');
const dir = process.argv[2];
// the claude tab's transcript, bound by the statusline's session file
const tdir = `${dir}/.claude/projects/-w-a`;
fs.mkdirSync(tdir, { recursive: true });
fs.writeFileSync(`${tdir}/s.jsonl`, [
  { type: 'user', message: { role: 'user', content: 'refatora o compositor' } },
  { type: 'assistant', message: { content: [{ type: 'text', text: 'Pronto: **compositor** refeito, testes verdes.' }] } },
].map((r) => JSON.stringify(r)).join('\n') + '\n');
fs.mkdirSync(`${dir}/run/tabs`, { recursive: true });
fs.writeFileSync(`${dir}/run/tabs/t1.session.json`, JSON.stringify({ transcript_path: `${tdir}/s.jsonl` }));
fs.writeFileSync(`${dir}/run/tabs/t3.session.json`, JSON.stringify({ transcript_path: `${tdir}/s.jsonl` }));
class FakeHc extends EventEmitter {
  constructor() {
    super();
    const t = (address, created_ms, cwd, state) => ({ address, name: 'claude', state: 'live', cols: 100, rows: 30, created_ms, argv: ['claude'],
      foreground: { cwd }, labels: { 'swarmbox.repo': cwd }, status: { app: 'claude-code', state } });
    this.terminals = new Map([
      ['t1', t('t1', 1, '/w/a', 'idle')],
      ['t2', { address: 't2', name: 'shell', state: 'live', cols: 100, rows: 30, created_ms: 2, argv: ['bash', '-l'], labels: {} }],
      ['t3', t('t3', 3, '/w/b', 'working')],
    ]);
  }
  async start() {}
  close() {}
  listSnapshot() { return Array.from(this.terminals.values()); }
  async call() { return { ok: true }; }
  async attach() { return { write() {}, resize() {}, focus() {}, close() {} }; }
}
const hc = new FakeHc();
const { server, wss, shutdown } = createGateway({ hc, layoutFile: `${dir}/layout.json` });
const tick = () => new Promise((r) => setTimeout(r, 5));
const msgs = (ws, type) => ws.sent.map((m) => { try { return JSON.parse(m); } catch (_) { return null; } }).filter((m) => m && m.type === type);
const ev = new FakeWs();
wss.emit('connection', ev, {}, new URL('http://127.0.0.1:7681/ws/events?clientId=desk'));
await tick();
const out = {};
const snap = msgs(ev, 'snapshot')[0];
out.snapLayout = snap.layout;
out.replies = snap.replies;
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;
const patch = (body) => fetch(`${base}/api/layout`, { method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
const r1 = await patch({ groups: ['repo:/w/b', 'repo:/w/a'] });
out.patch = [r1.status, (await r1.json()).layout.groups];
await tick();
out.broadcast = msgs(ev, 'layout').map((m) => m.layout.groups);
const r2 = await patch({ groups: ['repo:/w/b', 'repo:/w/a'] });
await tick();
out.samePatch = [r2.status, msgs(ev, 'layout').length];
const r3 = await patch([1, 2]);
out.bad = [r3.status, (await r3.json()).error];
out.get = (await (await fetch(`${base}/api/layout`)).json()).layout.groups;
await new Promise((r) => server.close(r));
shutdown();
out.saved = JSON.parse(fs.readFileSync(`${dir}/layout.json`, 'utf8')).groups;
console.log(JSON.stringify(out));
process.exit(0);
"""


def run(script, cwd):
    path = os.path.join(cwd, "run.mjs")
    with open(path, "w", encoding="utf-8") as f:
        f.write(script)
    env = dict(os.environ, HOME=cwd, XDG_STATE_HOME=os.path.join(cwd, "xdg-state"), XDG_CONFIG_HOME=os.path.join(cwd, "xdg-config"),
               XDG_DATA_HOME=os.path.join(cwd, "xdg-data"), SB_RUN_DIR=os.path.join(cwd, "run"), SWARMBOX_TEST_IMAGE_ADDONS=ADDONS,
               SWARMBOX_MOBILE_ENABLED="0")
    for k in ("HC_TERMINAL_SOCKET", "HC_SCOPE", "HC_TERMINAL_ID", "CLAUDE_CONFIG_DIR", "CODEX_HOME"):
        env.pop(k, None)
    r = subprocess.run(["node", path, cwd], cwd=cwd, env=env, capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        raise RuntimeError(r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class LayoutStoreTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="swarmbox-test-layout.")
        stage_herdr_web(cls.tmp)
        cls.out = run(STORE, cls.tmp)

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, True)

    def test_the_first_sync_keeps_the_order_the_agents_came_in_and_a_second_changes_nothing(self):
        changed, layout = self.out["first"]
        self.assertTrue(changed)
        self.assertEqual(layout["groups"], ["repo:/w/a", "repo:/w/b"])
        self.assertEqual(layout["cards"], {"repo:/w/a": ["t1@1", "t3@3"], "repo:/w/b": ["t2@2"]})
        self.assertFalse(self.out["again"])

    def test_the_users_moves_are_kept(self):
        self.assertEqual(self.out["moved"], [True, True])

    def test_a_group_that_empties_keeps_its_place_and_its_next_agent_comes_back_there(self):
        self.assertEqual(self.out["emptied"]["groups"], ["repo:/w/b", "repo:/w/a"])
        self.assertNotIn("repo:/w/b", self.out["emptied"]["cards"])
        self.assertEqual(self.out["back"]["groups"], ["repo:/w/b", "repo:/w/a", "repo:/w/c"])
        self.assertEqual(self.out["back"]["cards"]["repo:/w/a"], ["t3@3", "t1@1"])

    def test_a_move_from_a_page_a_step_behind_is_mended(self):
        self.assertEqual(self.out["mended"]["cards"]["repo:/w/a"], ["t1@1", "t3@3"])
        self.assertEqual(self.out["mended"]["groups"], ["repo:/w/c", "repo:/w/b", "repo:/w/a"])

    def test_only_known_groups_and_cards_fold_or_stay_awake_and_a_fold_given_again_changes_nothing(self):
        self.assertEqual(self.out["folds"], [["repo:/w/c"], {"t1@1": True, "t3@3": False}])
        self.assertFalse(self.out["unchanged"])
        self.assertEqual(self.out["unfolded"], {"t3@3": False})

    def test_a_closed_cards_fold_is_forgotten(self):
        self.assertEqual(self.out["closedFold"], {"t3@3": False})

    def test_a_card_kept_awake_goes_back_to_the_tide_when_it_works_again(self):
        self.assertEqual(self.out["awakeWorks"], {})

    def test_the_tides_preferences_take_only_the_offered_choices(self):
        self.assertEqual(self.out["prefs"], [True, False, {"fold_after_min": 5, "density": "focus"}])

    def test_the_tides_clocks_seen_only_goes_forward_and_woke_is_set_or_put_back(self):
        self.assertEqual(self.out["clocks"], [True, False, {"t4@4": 5000}, {"t4@4": 9000}])
        self.assertEqual(self.out["wokeUndone"], {})

    def test_a_closed_cards_clocks_are_forgotten(self):
        self.assertEqual(self.out["closedClock"], {"t4@4": 5000})

    def test_past_the_cap_the_earliest_empty_groups_go(self):
        n, first, last = self.out["cap"]
        self.assertEqual(n, 200)
        self.assertEqual(first, "repo:/w/g3")
        self.assertEqual(last, "repo:/w/g202")

    def test_the_layout_is_saved_private_and_read_back_and_a_bad_file_is_mended_or_empty(self):
        self.assertEqual(self.out["mode"], "600")
        self.assertEqual(self.out["reloaded"]["groups"], ["repo:/w/b", "repo:/w/a"])
        self.assertEqual(self.out["reloaded"]["collapsed"], ["repo:/w/b"])
        self.assertEqual(self.out["broken"], [])
        self.assertEqual(self.out["odd"], {"groups": ["g"], "cards": {"h": ["k"]}, "collapsed": ["g"], "folded": {"j": True, "i": False},
                                           "accents": {"g": 2}, "prefs": {"fold_after_min": 15, "density": "tide"},
                                           "seen": {"k": 5}, "woke": {}})

    def test_each_group_on_screen_has_its_own_colour_and_keeps_it(self):
        self.assertEqual(self.out["colours"], {"six": 6, "kept": True, "newTakesTheFreeOne": True, "seventh": 7})


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class GatewayLayoutTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.mkdtemp(prefix="swarmbox-test-layout-web.")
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

    def test_the_snapshot_has_the_layout_of_the_agent_tabs_only(self):
        layout = self.out["snapLayout"]
        self.assertEqual(layout["groups"], ["repo:/w/a", "repo:/w/b"])
        self.assertEqual(layout["cards"], {"repo:/w/a": ["t1@1"], "repo:/w/b": ["t3@3"]})

    def test_the_snapshot_has_the_last_answer_of_the_quiet_agents_only(self):
        self.assertEqual(list(self.out["replies"]), ["t1"])
        self.assertEqual(self.out["replies"]["t1"]["text"], "Pronto: compositor refeito, testes verdes.")

    def test_a_move_is_answered_and_sent_to_every_page_once(self):
        self.assertEqual(self.out["patch"], [200, ["repo:/w/b", "repo:/w/a"]])
        self.assertEqual(self.out["broadcast"], [["repo:/w/b", "repo:/w/a"]])
        self.assertEqual(self.out["samePatch"], [200, 1])
        self.assertEqual(self.out["get"], ["repo:/w/b", "repo:/w/a"])

    def test_a_body_that_is_not_an_object_is_refused(self):
        self.assertEqual(self.out["bad"], [400, "bad_layout"])

    def test_the_layout_is_saved_when_the_server_stops(self):
        self.assertEqual(self.out["saved"], ["repo:/w/b", "repo:/w/a"])


if __name__ == "__main__":
    unittest.main()
