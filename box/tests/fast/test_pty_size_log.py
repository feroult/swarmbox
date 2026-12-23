"""Fast tests for the Web Studio's PTY bridge (container/web/herdr/pty-bridge.mjs): its size log (size-log.mjs), and which attach
names the active tab.

A PTY has one size for every client attached to it; the log says who attached, from where, and who changed the size.
Zero real `hc` daemon, zero network: a fake hc and fake sockets, driven from Node.
Run: python3 tests/fast/test_pty_size_log.py
"""
import os
import subprocess
import sys
import tempfile
import shutil
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import stage_herdr_web  # noqa: E402

HARNESS = r"""
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { EventEmitter } from 'node:events';
import { createPtyBridge } from './pty-bridge.mjs';
import { createSizeLog } from './size-log.mjs';

class FakeWs extends EventEmitter {
  constructor() { super(); this.readyState = 1; this.sent = []; }
  send(d) { this.sent.push(d); }
  close() { this.readyState = 3; this.emit('close'); }
}
const terminals = new Map([['t1', { address: 't1', name: 'claude', state: 'live', cols: 100, rows: 30 }]]);
const hc = {
  terminals,
  async attach(termId, cols, rows) {
    const t = terminals.get(termId); t.cols = cols; t.rows = rows;
    return { write() {}, resize(c, r) { t.cols = c; t.rows = r; }, focus() {}, close() {} };
  },
};
const file = process.argv[2];
const bridge = createPtyBridge({ hc, eventClients: new Set(), writeActiveTab() {}, sizeLog: createSizeLog(file) });
const tick = () => new Promise((r) => setTimeout(r, 5));

// The Mac, through the tunnel, opens the agent at 180x50
const mac = new FakeWs();
const req = { headers: {
  'cf-connecting-ip': '203.0.113.7',
  'user-agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
}, socket: { remoteAddress: '127.0.0.1' } };
await bridge.handlePtyConnection(mac, new URL('http://x/ws/pty/t1?cols=180&rows=50&clientId=macclient1&view=win1440x900,dpr2'), req);
await tick();
// The phone opens the same agent full screen: the PTY goes to its size
await bridge.holdSize('t1', 'mobile:d_phone', 58, 40);
// The Mac's window asks for its size again while the phone holds it: refused
mac.emit('message', Buffer.from(JSON.stringify({ type: 'resize', cols: 181, rows: 50, seq: 1, view: 'win1450x900' })), false);
mac.emit('message', Buffer.from(JSON.stringify({ type: 'resize', cols: 181, rows: 50, seq: 2, view: 'win1450x900' })), false);
// A key on the Mac takes the size back; the phone lets go; the Mac leaves
mac.emit('message', Buffer.from(JSON.stringify({ type: 'input', data: 'a' })), false);
bridge.releaseSize('t1', 'mobile:d_phone');
mac.close();

const lines = fs.readFileSync(file, 'utf8').trim().split('\n');
const ev = (l) => l.split(' ')[1];
const of = (name) => lines.filter((l) => ev(l) === name);
assert.match(lines[0], /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}[+-]\d\d:\d\d attach /);
assert.match(of('attach')[0], /term=t1 client=macclien#1 mode=active want=180x50 .*via=tunnel ip=203\.0\.113\.7 ua="Chrome 131 macOS"/);
assert.match(of('attach')[0], /view=win1440x900,dpr2/);
assert.ok(of('hold').some((l) => /client=mobile:d_phone want=58x40 pty=180x50/.test(l)), lines.join('\n'));
const sizes = of('size').map((l) => /from=(\S+) to=(\S+) by=(\S+)/.exec(l).slice(1).join(' '));
assert.deepEqual(sizes, ['? 180x50 macclien#1', '180x50 58x40 mobile:d_phone', '58x40 181x50 macclien#1']);
assert.equal(of('resize-denied').length, 1, 'a refused size is said once');
assert.match(of('resize-denied')[0], /want=181x50 pty=58x40 owner=mobile:d_phone view=win1450x900/);
assert.ok(of('owner').some((l) => /from=macclien#1 to=mobile:d_phone reason=mobile-hold/.test(l)));
assert.ok(of('release').some((l) => /client=mobile:d_phone why=released/.test(l)));
assert.match(of('detach')[0], /client=macclien#1 clients=0/);
console.log('ok');
"""

# A restarted server: no room has an owner, and the page reattaches its cached panes, the background ones with focused=0
ACTIVE_HARNESS = r"""
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { createPtyBridge } from './pty-bridge.mjs';

class FakeWs extends EventEmitter {
  constructor() { super(); this.readyState = 1; this.sent = []; }
  send(d) { this.sent.push(d); }
  close() { this.readyState = 3; this.emit('close'); }
}
const terminals = new Map(['t1', 't2'].map((a) => [a, { address: a, name: a, state: 'live', cols: 100, rows: 30 }]));
const hc = { terminals, async attach() { return { write() {}, resize() {}, focus() {}, close() {} }; } };
const written = [];
const bridge = createPtyBridge({ hc, eventClients: new Set(), writeActiveTab(a) { written.push(a); } });
const req = { headers: {}, socket: { remoteAddress: '127.0.0.1' } };
await bridge.handlePtyConnection(new FakeWs(), new URL('http://x/ws/pty/t1?cols=100&rows=30&reconnect=1&clientId=c1'), req);
await bridge.handlePtyConnection(new FakeWs(), new URL('http://x/ws/pty/t2?cols=100&rows=30&reconnect=1&focused=0&clientId=c1'), req);
assert.deepEqual(written, [], 'a reconnect or a background pane named itself the active tab');
await bridge.handlePtyConnection(new FakeWs(), new URL('http://x/ws/pty/t2?cols=100&rows=30&clientId=c1'), req);
assert.deepEqual(written, ['t2']);
console.log('ok');
"""


class PtySizeLogTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-sizelog-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def run_harness(self, source, *args):
        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        harness = os.path.join(web, "run.mjs")
        with open(harness, "w", encoding="utf-8") as f:
            f.write(source)
        r = subprocess.run(["node", harness, *args], capture_output=True, text=True, timeout=30, cwd=web)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_the_log_says_who_attached_and_who_changed_the_size(self):
        self.run_harness(HARNESS, os.path.join(self.tmp, "state", "pty-size.log"))

    def test_a_reconnect_or_a_background_pane_never_names_the_active_tab(self):
        self.run_harness(ACTIVE_HARNESS)

    def test_chrome_on_an_iphone_is_named_chrome_not_left_as_the_raw_string(self):
        # its string has CriOS/ (WebKit inside), no Chrome/ and no Version/: the log must still say which browser it was
        self.run_harness(r"""
import assert from 'node:assert/strict';
import { shortAgent } from './size-log.mjs';
const iphone = 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)';
assert.equal(shortAgent(iphone + ' CriOS/120.0.6099.119 Mobile/15E148 Safari/604.1'), 'Chrome 120 iOS');
assert.equal(shortAgent(iphone + ' Version/17.0 Mobile/15E148 Safari/604.1'), 'Safari 17 iOS');
console.log('ok');
""")


if __name__ == "__main__":
    unittest.main()
