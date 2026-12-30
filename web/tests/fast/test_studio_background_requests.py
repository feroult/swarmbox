"""The Web Studio's background requests (web/app/background.js, box/docs/power.md "Background requests"): what a timer of the page
sends carries X-SwarmBox-Background: 1 (a WebSocket, swarmbox_background=1), what a person or the page's load causes does not; the
hourly update check skips a hidden tab and reads when it shows again (box-update.js); the previews badge polls every 30 s, every
5 minutes after 10 minutes without input, and at once on the next input (studio-dock.js); and a 503 a host answers keeps what shows,
without a toast.

Real programs: the page modules under node, on the stub page of test_studio_quiet_failures.py, with a clock, the timers and fetch
faked (fetch records each request's background mark).
Run with: python3 -W error tests/fast/test_studio_background_requests.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_studio_quiet_failures import run_node  # noqa: E402

# The clock is `now`; setInterval only records (run(ms) fires the intervals due as the clock moves on); the first-read setTimeout of
# box-update.js (4 s) is recorded too, the other timeouts are real. Each fetch is recorded as "<url> bg" or "<url> fg".
FAKE = r"""
Object.defineProperty(document, 'hidden', { get: () => globalThis.hidden });
let now = 1_800_000_000_000;
Date.now = () => now;
const realTimeout = globalThis.setTimeout;
const wait = (ms = 0) => new Promise((r) => realTimeout(r, ms));
const intervals = [];
const firsts = [];
globalThis.setInterval = (fn, ms) => { intervals.push({ fn, ms, next: now + ms }); return intervals.length; };
globalThis.setTimeout = (fn, ms, ...a) => (ms === 4000 ? firsts.push(fn) : realTimeout(fn, ms, ...a));
const run = async (ms) => {
  const end = now + ms;
  for (;;) {
    const due = intervals.filter((i) => i.next <= end).sort((a, b) => a.next - b.next)[0];
    if (!due) break;
    now = due.next; due.next += due.ms; due.fn(); await wait();
  }
  now = end; await wait();
};
const sent = [];
globalThis.fetch = async (url, opts = {}) => {
  const bg = Boolean(opts.headers && opts.headers['X-SwarmBox-Background'] === '1');
  sent.push(`${url} ${bg ? 'bg' : 'fg'}`);
  const a = globalThis.answer(opts.method || 'GET', url);
  if (!a) throw new TypeError('Failed to fetch');
  return { ok: a.status >= 200 && a.status < 300, status: a.status, json: async () => a.body };
};
const taken = () => sent.splice(0);
const asleep = () => ({ status: 503, body: null });
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Marks(unittest.TestCase):
    def test_the_mark_goes_in_a_header_and_in_a_websocket_query(self):
        got = run_node(self, r"""
const bg = await import('./background.js');
const init = bg.backgroundInit({ cache: 'no-store', headers: { 'Content-Type': 'application/json' } });
console.log(JSON.stringify({ init, urls: ['ws://b/ws/events?clientId=c1', 'ws://b/ws/browser/t1', 'ws://b/x?a=1#h']
  .map((u) => bg.backgroundUrl(u)) }));
""")
        self.assertEqual(got["init"], {"cache": "no-store", "headers": {"Content-Type": "application/json", "X-SwarmBox-Background": "1"}})
        self.assertEqual(got["urls"], ["ws://b/ws/events?clientId=c1&swarmbox_background=1", "ws://b/ws/browser/t1?swarmbox_background=1",
                                       "ws://b/x?a=1&swarmbox_background=1#h"])

    def test_an_input_handler_learns_how_long_the_page_was_quiet_before_it(self):
        got = run_node(self, r"""
const bg = await import('./background.js');
bg.noteInput(1000);
bg.noteInput(61000);
const gap = bg.inputGap();
bg.noteInput(62000);
console.log(JSON.stringify({ gap, next: bg.inputGap(), idle: bg.idleFor(70000) }));
""")
        self.assertEqual(got, {"gap": 60000, "next": 1000, "idle": 8000})

    def test_a_job_is_followed_with_background_reads(self):
        got = run_node(self, FAKE + r"""
globalThis.setTimeout = (fn, ms, ...a) => (ms === 4000 ? firsts.push(fn) : realTimeout(fn, 0, ...a));
const { followJob } = await import('./jobs.js');
globalThis.answer = () => ({ status: 200, body: { id: 'j1', state: 'done' } });
const ended = await followJob({ id: 'j1', state: 'running' });
console.log(JSON.stringify({ ended: ended.state, sent: taken() }));
""")
        self.assertEqual(got, {"ended": "done", "sent": ["/box/v1/jobs/j1 bg"]})


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class BoxUpdate(unittest.TestCase):
    def test_the_hourly_check_skips_a_hidden_tab_and_reads_when_it_shows_again(self):
        got = run_node(self, FAKE + r"""
const upd = await import('./box-update.js');
const offer = { newer: true, latest: '9.9.9', current: '0.5.1', settings: {} };
globalThis.answer = () => ({ status: 200, body: { group: 'box', state: { newer: false } } });
upd.initBoxUpdate();
firsts[0](); await wait();
const load = taken();
globalThis.hidden = true;
await run(3 * 3600000);
const hidden = taken();
globalThis.hidden = false; document.fire('visibilitychange'); await wait();
const shown = taken();
document.fire('visibilitychange'); await wait();
const shownAgain = taken();
await run(3600000);
const hourly = taken();
globalThis.answer = () => ({ status: 200, body: { group: 'box', state: offer } });
upd.applyBoxUpdate(offer);
const toastBefore = toast().text;
globalThis.answer = asleep;
await run(3600000);
console.log(JSON.stringify({ load, hidden, shown, shownAgain, hourly, asleep: taken(), kept: state.boxUpdate && state.boxUpdate.latest,
  toastBefore, toastAfter: toast().text }));
""")
        self.assertEqual(got["load"], ["/box/v1/box/updates fg"])
        self.assertEqual(got["hidden"], [])
        self.assertEqual(got["shown"], ["/box/v1/box/updates fg"])
        self.assertEqual(got["shownAgain"], [])
        self.assertEqual(got["hourly"], ["/box/v1/box/updates bg"])
        self.assertEqual(got["asleep"], ["/box/v1/box/updates bg"])
        self.assertEqual(got["kept"], "9.9.9")
        self.assertEqual(got["toastAfter"], got["toastBefore"])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class PreviewsBadge(unittest.TestCase):
    def test_the_poll_is_due_every_30_s_and_every_5_minutes_after_10_minutes_without_input(self):
        got = run_node(self, r"""
const dock = await import('./studio-dock.js');
const t0 = 1_800_000_000_000;
console.log(JSON.stringify([
  dock.pollDue(t0 + 30000, t0, 0), dock.pollDue(t0 + 29500, t0, 0), dock.pollDue(t0 + 20000, t0, 0),
  dock.pollDue(t0 + 60000, t0, 600000), dock.pollDue(t0 + 300000, t0, 600000), dock.pollDue(t0 + 30000, t0, 599999),
]));
""")
        self.assertEqual(got, [True, True, False, False, True, True])

    def test_the_badge_polls_in_the_background_slows_down_without_input_and_a_503_keeps_it(self):
        got = run_node(self, FAKE + r"""
globalThis.location = { hostname: 'localhost', port: '7681' };
const badge = document.body.appendChild(new El('span'));
badge.setAttribute('data-previews-up', '');
let up = 2;
globalThis.answer = () => ({ status: 200, body: { group: 'previews', view: null, state: { domains: [], hosts: [], previews: Array.from({ length: up }, () => ({ shared: true, status: 'up', urls: { public: [], local: [] } })) } } });
const dock = await import('./studio-dock.js');
dock.initStudioDock();
await wait();
const load = taken();
await run(5 * 60000);
const active = taken();
await run(12 * 60000);
const quiet = taken();
document.fire('keydown'); await wait();
const input = taken();
globalThis.answer = asleep;
await run(60000);
const asleepSent = taken();
globalThis.hidden = true;
await run(5 * 60000);
console.log(JSON.stringify({ load, active: active.length, activeKinds: [...new Set(active)], quiet: quiet.length,
  input, asleepSent, badge: badge.textContent, toast: toast().text, hidden: taken() }));
""")
        self.assertEqual(got["load"], ["/box/v1/previews fg"])
        self.assertEqual(got["active"], 10)                       # every 30 s for 5 minutes
        self.assertEqual(got["activeKinds"], ["/box/v1/previews bg"])
        self.assertEqual(got["quiet"], 10)                        # 30 s until 10 min without input (9), then every 5 minutes (1)
        self.assertEqual(got["input"], ["/box/v1/previews fg"])      # back from a quiet spell: read at once, a person's request
        self.assertEqual(got["asleepSent"], ["/box/v1/previews bg", "/box/v1/previews bg"])
        self.assertEqual(got["badge"], "2")
        self.assertEqual(got["toast"], "")
        self.assertEqual(got["hidden"], [])


if __name__ == "__main__":
    unittest.main()
