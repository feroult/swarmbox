"""What a person asks of the box while it is away (docs/web-terminal.md "When the box does not answer"): the page keeps the action until
the box answers and sends it once (public/app/box-call.js); the box runs one action id once and gives its answer again
(box-actions.mjs); two launches at once take two names (routes-tabs.mjs).

Real programs: the server's handler over HTTP, and the page's module, under node; the page's fetch is the test's.
Run with: python3 -W error tests/fast/test_box_calls.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

SERVER = os.path.join(ROOT, "container", "web", "herdr")

SERVE = r"""
import http from 'node:http';
import { withActions, INSTANCE } from './box-actions.mjs';
import { readBody, sendJson } from './http-utils.mjs';
let runs = 0;
let release = () => {};
let gate = Promise.resolve();
const hold = () => { gate = new Promise((ok) => { release = ok; }); };
const server = http.createServer(withActions(async (req, res) => {
  if (req.url !== '/api/x' || req.method !== 'POST') {   // the box's Previews look at each new port (GET /): not an action of the test
    sendJson(res, 404, {});
    return;
  }
  const body = await readBody(req);
  runs += 1;
  const n = runs;
  await gate;
  sendJson(res, 201, { n, body });
}, { keep: 2 }));
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const base = `http://127.0.0.1:${server.address().port}`;
const ask = async (id, extra = {}, path = '/api/x', init = {}) => {
  const r = await fetch(base + path, { method: 'POST', body: '{"a":1}', ...init, headers: { ...(id ? { 'X-SwarmBox-Action': id } : {}), ...extra } });
  return { status: r.status, box: r.headers.get('X-SwarmBox-Instance') === INSTANCE, body: await r.json() };
};
const done = (v) => { console.log(JSON.stringify(v)); server.closeAllConnections(); server.close(); };
"""

PAGE = r"""
let clock = 1000000;
let timers = [];
let seq = 0;
Date.now = () => clock;
globalThis.setTimeout = (fn, ms = 0) => { const t = { fn, at: clock + ms, id: ++seq, unref() {} }; timers.push(t); return t; };
globalThis.clearTimeout = (t) => { timers = timers.filter((x) => x !== t); };
const settle = async () => { for (let i = 0; i < 60; i += 1) await Promise.resolve(); await new Promise((ok) => setImmediate(ok)); };
const run = async (ms) => {
  const until = clock + ms;
  for (;;) {
    await settle();
    const next = timers.filter((t) => t.at <= until).sort((a, b) => a.at - b.at || a.id - b.id)[0];
    if (!next) break;
    timers = timers.filter((t) => t !== next);
    clock = Math.max(clock, next.at);
    next.fn();
  }
  clock = until;
  await settle();
};
// the box: up, or its answers fail ('down'), or never come ('held'), or are a proxy's ('proxy'); `ran` is what it did, once per id
let mode = 'up';
let instance = 'one';
let loseAnswer = '';       // the box does it, the answer is cut, and the box is then in this mode
const sent = [];
const ran = [];
const seen = new Map();
const reply = (status, body, own = true) => new Response(JSON.stringify(body), { status, headers: own ? { 'X-SwarmBox-Instance': instance } : {} });
globalThis.fetch = (url, init = {}) => new Promise((resolve, reject) => {
  if (init.signal) init.signal.addEventListener('abort', () => reject(new Error('aborted')));
  if (url !== '/api/health') sent.push(`${mode} ${init.body || url}`);
  if (mode === 'down') { reject(new TypeError('network')); return; }
  if (mode === 'held') return;
  if (mode === 'proxy') { resolve(reply(503, { error: 'waking' }, false)); return; }
  if (url === '/api/health' || !init.method) { resolve(reply(200, { ok: true })); return; }
  const h = init.headers;
  const id = h['X-SwarmBox-Action'];
  const repeat = h['X-SwarmBox-Action-Repeat'];
  if (!seen.has(id)) {
    if (repeat && repeat !== instance) { resolve(reply(409, { error: 'action_unknown' })); return; }
    ran.push(init.body);
    seen.set(id, { ok: init.body });
  }
  if (loseAnswer) { mode = loseAnswer; loseAnswer = ''; reject(new TypeError('cut')); return; }
  resolve(reply(200, seen.get(id)));
});
const { state, dom } = await import('./state.js');
const conn = await import('./connection.js');
const { boxFetch, boxNow, boxReady, initBoxCalls, cancelBoxCalls } = await import('./box-call.js');
state.eventsConnected = true;
const card = { dataset: {} };
dom.connCardEl = card;
dom.connHintEl = {};
initBoxCalls();
const out = {};
state.settingsOpen = true; // what goes to the layout from Settings is a setting (box-call.js)
const post = (name, url = '/api/layout') => {
  boxFetch(url, { method: 'POST', body: name }).then(async (r) => { out[name] = [r.status, await r.json()]; }, (e) => { out[name] = String(e); });
};
const done = (v) => { console.log(JSON.stringify(v)); process.exit(0); };
"""


def node(test, cwd, script):
    home = tempfile.mkdtemp(prefix="sb-box-calls-")
    test.addCleanup(shutil.rmtree, home, True)
    r = subprocess.run(["node", "--input-type=module", "-e", script], cwd=cwd, capture_output=True, text=True, timeout=30,
                       env={"PATH": os.environ["PATH"], "HOME": home, "XDG_RUNTIME_DIR": home, "SB_RUN_DIR": os.path.join(home, "run")})
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class TheBox(unittest.TestCase):
    def serve(self, body):
        return node(self, SERVER, SERVE + body)

    def test_a_repeated_action_gets_the_first_answer_also_while_it_still_runs(self):
        got = self.serve(r"""
hold();
const first = ask('action-0001');
while (!runs) await new Promise((ok) => setTimeout(ok, 5));
const second = ask('action-0001', { 'X-SwarmBox-Action-Repeat': INSTANCE });
await new Promise((ok) => setTimeout(ok, 30));
release();
const both = [await first, await second];
done({ both, later: await ask('action-0001'), other: await ask('action-0002'), plain: [await ask(''), await ask('')], runs });
""")
        self.assertEqual([(a["status"], a["body"]["n"]) for a in got["both"]], [(201, 1), (201, 1)])
        self.assertEqual(got["later"]["body"], {"n": 1, "body": {"a": 1}})
        self.assertEqual(got["other"]["body"]["n"], 2)
        self.assertEqual([a["body"]["n"] for a in got["plain"]], [3, 4], "with no id, each request runs")
        self.assertTrue(got["later"]["box"] and got["plain"][0]["box"], "an answer without the box's id")

    def test_a_repeat_from_before_a_restart_is_refused_not_run(self):
        got = self.serve(r"""
done({ old: await ask('action-0001', { 'X-SwarmBox-Action-Repeat': 'another-process' }), runs });
""")
        self.assertEqual((got["old"]["status"], got["old"]["body"]["error"], got["runs"]), (409, "action_unknown", 0))

    def test_a_request_cut_before_its_body_ended_did_not_start(self):
        got = self.serve(r"""
import net from 'node:net';
const s = net.connect(server.address().port, '127.0.0.1');
s.write('POST /api/x HTTP/1.1\r\nHost: x\r\nX-SwarmBox-Action: action-0001\r\nContent-Length: 50\r\n\r\n{"a"');
await new Promise((ok) => setTimeout(ok, 50));
s.destroy();
await new Promise((ok) => setTimeout(ok, 50));
const before = runs;
done({ before, again: await ask('action-0001', { 'X-SwarmBox-Action-Repeat': INSTANCE }) });
""")
        self.assertEqual((got["before"], got["again"]["body"]["n"]), (0, 1))

    def test_the_limit_of_a_route_holds_and_the_memory_is_bounded(self):
        got = self.serve(r"""
const big = await ask('action-0000', {}, '/api/x', { body: JSON.stringify({ t: 'x'.repeat(300 * 1024) }) }).catch((e) => ({ status: String(e) }));
for (const n of [1, 2, 3]) await ask(`action-000${n}`);
done({ big: big.status, kept: (await ask('action-0003')).body.n, forgotten: (await ask('action-0001')).body.n });
""".replace("await ask('action-0000', {}, '/api/x', { body: JSON.stringify({ t: 'x'.repeat(300 * 1024) }) }).catch((e) => ({ status: String(e) }))",
            "await import('./http-utils.mjs').then((m) => m.readBody({ rawBody: Buffer.alloc(300 * 1024, 32) })).catch((e) => e)"))
        self.assertEqual(got, {"big": 413, "kept": 3, "forgotten": 4})

    def test_two_tabs_launched_at_once_take_two_names(self):
        got = node(self, SERVER, r"""
import { createTabSession } from './routes-tabs.mjs';
const names = [];
const hc = { terminals: new Map(), listSnapshot: () => [], call: async (_m, p) => {
  names.push(p.name);
  await new Promise((ok) => setTimeout(ok, 20));
  return { address: `t${names.length}`, name: p.name };
} };
const ctx = { hc, hub: { broadcast() {}, buildSnapshot: () => ({}) }, worktreeHub: {}, runWt: async () => ({}) };
await Promise.all([1, 2, 3].map(() => createTabSession({ preset: 'shell' }, ctx)));
console.log(JSON.stringify(names));
process.exit(0);
""")
        self.assertEqual(got, ["shell", "shell-2", "shell-3"])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ThePage(unittest.TestCase):
    def page(self, body):
        return node(self, os.path.join(SERVER, "public", "app"), PAGE + body)

    def test_an_action_waits_for_the_box_and_goes_once_whatever_stands_before_it(self):
        for mode in ("down", "held", "proxy"):
            with self.subTest(mode=mode):
                got = self.page(r"""
mode = '%s';
post('a');
await run(200000);
const before = [sent.length, ran.length];
const told = [card.dataset.state, dom.connHintEl.textContent.includes('the change in Settings')];
mode = 'up';
await run(25000);
done({ before, told, after: card.dataset.state, sent, ran, out });
""" % mode)
                self.assertEqual(got["before"], [0, 0], "sent to a box that gave no sign of life")
                self.assertEqual((got["told"], got["after"]), (["lost", True], "none"), "the card, with what waits by its name")
                self.assertEqual((got["sent"], got["ran"]), (["up a"], ["a"]))
                self.assertEqual(got["out"]["a"][0], 200)

    def test_an_answer_that_was_lost_is_asked_for_again_and_the_action_runs_once(self):
        got = self.page(r"""
loseAnswer = 'down';
post('cut');
await run(10000);
mode = 'up';
await run(10000);
post('warm');
await run(100);
mode = 'held';                       // sent, and the box freezes with it
post('held');
await run(30000);
mode = 'up';
await run(30000);
done({ ran, out, sent });
""")
        self.assertEqual(got["ran"], ["cut", "warm", "held"])
        self.assertEqual({k: v[0] for k, v in got["out"].items()}, {"cut": 200, "warm": 200, "held": 200})

    def test_what_a_block_of_the_box_is_asked_is_sent_again_as_it_was_and_goes_in_order(self):
        # its body has its name, which the block keeps on disk: no name of this page beside it, and a box that restarted meanwhile answers too
        got = self.page(r"""
const marks = [];
const real = fetch;
let lost = true;
globalThis.fetch = (url, init = {}) => {
  if (!url.startsWith('/box/v1/')) return real(url, init);
  marks.push([init.body, Object.keys(init.headers || {}).filter((h) => h.startsWith('X-SwarmBox-Action')).length]);
  if (lost) { lost = false; mode = 'down'; return Promise.reject(new TypeError('cut')); }
  return Promise.resolve(reply(200, { ok: init.body }));
};
const change = (name, lane) => boxFetch('/box/v1/settings/actions', { method: 'POST', body: name, lane }).then((r) => { out[name] = r.status; });
change('one', 'theme'); change('two', 'theme');
await run(130000);
const told = dom.connHintEl.textContent.includes('2 actions');
mode = 'up'; instance = 'two';
await run(20000);
done({ marks, told, out });
""")
        self.assertEqual(got, {"marks": [["one", 0], ["one", 0], ["two", 0]], "told": True, "out": {"one": 200, "two": 200}})

    def test_a_box_that_restarted_with_the_answer_is_not_asked_to_do_it_again(self):
        got = self.page(r"""
loseAnswer = 'down';
post('a');
await run(2000);
mode = 'up'; instance = 'two'; seen.clear();
await run(10000);
done({ ran, out });
""")
        self.assertEqual((got["ran"], got["out"]["a"]), (["a"], [409, {"error": "action_unknown"}]))

    def test_cancel_drops_what_waits_and_says_what_became_of_it(self):
        got = self.page(r"""
mode = 'down';
post('one'); post('two');
await run(3000);
cancelBoxCalls();
await run(0);
mode = 'up';
await run(60000);
const first = { ...out };
post('warm');
await run(100);
mode = 'held';
post('sent');
await run(5000);
cancelBoxCalls();
await run(0);
done({ first, sent: out.sent, ran });
""")
        self.assertEqual(got["first"], {"one": [499, {"error": "action_cancelled"}], "two": [499, {"error": "action_cancelled"}]})
        self.assertEqual(got["sent"], [499, {"error": "action_cancelled_sent"}])
        self.assertEqual(got["ran"], ["warm"])

    def test_two_changes_of_one_setting_arrive_in_their_order(self):
        got = self.page(r"""
mode = 'down';
post('dark'); post('light');
await run(3000);
mode = 'up';
await run(10000);
done({ ran });
""")
        self.assertEqual(got["ran"], ["dark", "light"])

    def test_a_sign_of_life_stuck_on_a_dead_connection_does_not_hold_the_action(self):
        got = self.page(r"""
mode = 'held';
post('a');
await run(100);
mode = 'up';                         // the first request never ends; a new one is answered
await run(2500);
done({ ran, out, card: card.dataset.state || 'none' });
""")
        self.assertEqual((got["ran"], got["out"]["a"][0], got["card"]), (["a"], 200, "none"))

    def test_a_slow_action_of_a_box_that_answers_is_left_alone(self):
        got = self.page(r"""
const real = fetch;
globalThis.fetch = (url, init) => (url === '/api/slow' ? new Promise((ok) => { sent.push('slow'); setTimeout(() => ok(reply(200, {})), 90000); }) : real(url, init));
post('slow', '/api/slow');
let shown = 0;
for (let i = 0; i < 95; i += 1) { await run(1000); if ((card.dataset.state || 'none') !== 'none') shown += 1; }
done({ sent, shown, out });
""")
        self.assertEqual((got["sent"], got["shown"], got["out"]["slow"][0]), (["slow"], 0, 200))

    def test_a_key_is_not_kept_for_a_box_that_is_away(self):
        got = self.page(r"""
const key = (name) => boxNow('/api/tabs/t1/keys', { method: 'POST', body: name, headers: {} }).then((r) => { out[name] = r.status; });
key('up');
await run(100);
mode = 'held';
key('late');                         // the box stops with it on its way: let go, not left to arrive at any time
await run(6000);
mode = 'down';
post('a');                           // a call waits: the box is known to be away
await run(3000);
key('away');
await run(0);
const before = sent.filter((s) => s.includes('away')).length;
mode = 'up';
await run(60000);
done({ out, before, ran });
""")
        self.assertEqual({k: got["out"][k] for k in ("up", "late", "away")}, {"up": 200, "late": 499, "away": 499})
        self.assertEqual((got["before"], got["ran"]), (0, ["up", "a"]))

    def test_a_clock_the_page_tells_by_itself_is_not_named_as_something_asked_for(self):
        got = self.page(r"""
const { noteSeen, patchLayout } = await import('./sidebar-layout.js');
state.settingsOpen = false;
state.terminals = [{ id: 't1', address: 't1', name: 'one', labels: {} }];
state.layout = { groups: [], cards: {}, collapsed: [], folded: {}, seen: {}, woke: {}, accents: {}, prefs: {} };
mode = 'down';
state.eventsConnected = false;
conn.syncConnection();
await run(3000);
noteSeen('t1', Date.now());
await run(3000);
const own = dom.connHintEl.textContent;
patchLayout({ collapsed: ['x'] }, { draw: false });
await run(3000);
done({ own, asked: dom.connHintEl.textContent });
""")
        self.assertEqual(got["own"], "")
        self.assertIn("the change in the sidebar", got["asked"])

    def test_an_upload_waits_for_the_box_and_cancel_ends_the_wait(self):
        got = self.page(r"""
mode = 'down';
boxReady('your recording').then((ok) => { out.first = ok; });
await run(3000);
const told = [out.first === undefined, dom.connHintEl.textContent.includes('your recording')];
cancelBoxCalls();
await run(0);
boxReady('your recording').then((ok) => { out.second = ok; });
mode = 'up';
await run(10000);
done({ told, out, card: card.dataset.state });
""")
        self.assertEqual(got, {"told": [True, True], "out": {"first": False, "second": True}, "card": "none"})


PUBLIC = os.path.join(SERVER, "public")
# The requests that go straight to fetch, and why each may. Anything else a person asks for goes through box-call.js (or box-host.js), so
# that a box that is away is told by the one card and the action is kept; a timer's goes through background.js.
DIRECT = {
    "app/background.js": 1,       # backgroundFetch itself
    "app/box-call.js": 5,         # boxFetch, boxNow and the sign of life
    "app/box-host.js": 1,         # no card anywhere
    "app/i18n.js": 1,             # the boot's language, under the splash
    "app/state.js": 1,            # the agents' registry read again: the page keeps the one it has
    "app/terminal.js": 1,         # an image, after boxReady
    "app/voice.js": 3,            # a recording, after boxReady; the voice addon's own health; the trace of Speak
    "app/touch-scroll.js": 1,     # a debug trace
    "usage.js": 1, "view-boot.js": 1, "viewer/controller.js": 1,   # the theme of a page that has one already
}


class NoRequestAroundTheCard(unittest.TestCase):
    def test_every_other_request_of_the_page_goes_through_the_calls_that_wait(self):
        found = {}
        for folder, dirs, names in os.walk(PUBLIC):
            dirs[:] = [d for d in dirs if d != "dist"]
            for name in names:
                if not name.endswith(".js"):
                    continue
                path = os.path.join(folder, name)
                with open(path, encoding="utf-8") as f:
                    code = [line for line in f if not line.lstrip().startswith(("//", "*", "/*"))]
                n = sum(len(re.findall(r"(?<![\w.])fetch\(", line.split(" // ")[0])) for line in code)
                if n:
                    found[os.path.relpath(path, PUBLIC).replace(os.sep, "/")] = n
        self.assertEqual(found, DIRECT, "use boxFetch, boxNow, hostFetch or backgroundFetch (docs/web-terminal.md)")


if __name__ == "__main__":
    unittest.main()
