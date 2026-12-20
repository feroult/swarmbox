"""public/app/sysop-zoom.js through node: the Sysop chat's own text size on a touch screen, driven by fake touch events on a fake feed
(rows whose height follows the scale, a fake clock and a fake localStorage).

A two-finger pinch over the feed sets its --sysop-text (in 5% steps, 85% to 200%), keeps it on the device and keeps the row under the
fingers where it was; a two-finger double tap puts it back to 100%; the page itself never zooms there.
One node process answers every case; each test reads its own part.
Run: python3 tests/fast/test_sysop_zoom.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

PUBLIC = os.path.join(ROOT, "container", "web", "herdr", "public")

SCRIPT = r"""
const store = new Map();
globalThis.localStorage = { getItem: (k) => (store.has(k) ? store.get(k) : null), setItem: (k, v) => store.set(k, String(v)), removeItem: (k) => store.delete(k) };
let clock = 100000;
Date.now = () => clock;
globalThis.setTimeout = () => 0;
globalThis.clearTimeout = () => {};
const el = () => ({ className: '', textContent: '', classList: { add() {}, remove() {} }, setAttribute() {}, appendChild() {} });
globalThis.document = { createElement: el, body: el() };
const { initSysopZoom } = await import('./app/sysop-zoom.js');
const KEY = 'swarmbox.sysop.textScale.v1';

// a feed 400 px tall at the top of the screen, with rows of 100 px at 100% (their height follows the scale)
function makeFeed() {
  const listeners = {};
  const props = {};
  const badges = [];
  const feed = {
    dataset: {}, scrollTop: 0, clientHeight: 400, children: [],
    parentElement: { appendChild: (b) => badges.push(b) },
    style: { setProperty: (k, v) => { props[k] = v; }, removeProperty: (k) => { delete props[k]; }, getPropertyValue: (k) => props[k] || '' },
    getBoundingClientRect: () => ({ top: 0, bottom: 400, height: 400 }),
    addEventListener(type, fn) { (listeners[type] = listeners[type] || []).push(fn); },
  };
  const scale = () => parseFloat(props['--sysop-text'] || '1');
  for (let i = 0; i < 20; i++) {
    feed.children.push({ i, getBoundingClientRect() { const h = 100 * scale(); const top = i * h - feed.scrollTop; return { top, bottom: top + h, height: h }; } });
  }
  const fire = (type, ys) => {
    const ev = { touches: ys.map((y) => ({ clientX: 100, clientY: y })), prevented: false, preventDefault() { this.prevented = true; } };
    for (const fn of listeners[type] || []) fn(ev);
    return ev;
  };
  return { feed, props, badges, listeners, fire, text: () => props['--sysop-text'] || null };
}
const pinch = (f, from, to) => {
  f.fire('touchstart', [200 - from, 200 + from]);
  const moves = [];
  for (let d = from; from < to ? d <= to : d >= to; d += from < to ? 10 : -10) { clock += 16; moves.push(f.fire('touchmove', [200 - d, 200 + d]).prevented); }
  clock += 16;
  f.fire('touchend', []);
  return moves;
};
const twoTap = (f, gap) => { f.fire('touchstart', [190, 210]); clock += 60; f.fire('touchend', []); clock += gap; };
const out = {};

// a size kept on the device is read at once; a broken or out-of-range one is mended
out.kept = [];
for (const v of [null, '1.3', 'big', '9', '0.1']) {
  if (v === null) store.delete(KEY); else store.set(KEY, v);
  const f = makeFeed();
  initSysopZoom(f.feed);
  out.kept.push(f.text());
}
store.clear();

// a pinch out to 1.5 times the fingers' distance: 150%, the page kept from zooming, the size kept, the badge says it
{
  const f = makeFeed();
  initSysopZoom(f.feed);
  f.feed.scrollTop = 250; // the row under y=200 is row 4 (top 150), 50% down
  const moves = pinch(f, 40, 60);
  const row = f.feed.children[4].getBoundingClientRect();
  out.pinchOut = { text: f.text(), prevented: moves.every(Boolean), kept: store.get(KEY), badge: f.badges[0] && f.badges[0].textContent,
    anchor: row.top + row.height / 2 };
  // pinching in far: never under 85%
  pinch(f, 100, 20);
  out.floor = [f.text(), store.get(KEY)];
  pinch(f, 20, 200);
  out.ceiling = [f.text(), store.get(KEY)];

  // a two-finger double tap: back to 100%, the property and the kept size gone
  twoTap(f, 150);
  twoTap(f, 150);
  out.reset = [f.text(), store.has(KEY), f.badges[0].textContent];
}

// one two-finger tap, or two too far apart, leave the size alone
{
  store.set(KEY, '1.5');
  const f = makeFeed();
  initSysopZoom(f.feed);
  twoTap(f, 150);
  out.oneTap = f.text();
  clock += 1000;
  twoTap(f, 600);
  twoTap(f, 600);
  out.slowTaps = f.text();
  store.clear();
}

// one finger scrolls as before, three fingers change nothing, Safari's gesture events never zoom the page there
{
  const f = makeFeed();
  initSysopZoom(f.feed);
  f.fire('touchstart', [200]);
  const one = f.fire('touchmove', [150]).prevented;
  f.fire('touchend', []);
  f.fire('touchstart', [150, 200, 250]);
  const three = f.fire('touchmove', [100, 200, 300]).prevented;
  f.fire('touchend', []);
  const gesture = { prevented: false, preventDefault() { this.prevented = true; } };
  for (const fn of f.listeners.gesturestart) fn(gesture);
  out.others = { one, three, text: f.text(), gesture: gesture.prevented };
  initSysopZoom(f.feed);
  out.once = f.listeners.touchmove.length;
}
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node"), "node is not installed")
class SysopZoom(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        p = subprocess.run(["node", "--input-type=module", "-e", SCRIPT], cwd=PUBLIC, capture_output=True, text=True, timeout=30,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin")})
        if p.returncode != 0:
            raise AssertionError(p.stderr)
        cls.got = json.loads(p.stdout.strip().splitlines()[-1])

    def test_the_kept_size_is_read_and_mended(self):
        self.assertEqual(self.got["kept"], [None, "1.30", None, "2.00", "0.85"])

    def test_a_pinch_out_scales_the_text_and_keeps_it(self):
        got = self.got["pinchOut"]
        self.assertEqual([got["text"], got["prevented"], got["kept"], got["badge"]], ["1.50", True, "1.5", "150%"])

    def test_the_row_under_the_fingers_stays_put(self):
        self.assertAlmostEqual(self.got["pinchOut"]["anchor"], 200, delta=1)

    def test_the_size_stays_between_85_and_200_percent(self):
        self.assertEqual(self.got["floor"], ["0.85", "0.85"])
        self.assertEqual(self.got["ceiling"], ["2.00", "2"])

    def test_a_two_finger_double_tap_resets_to_100_percent(self):
        self.assertEqual(self.got["reset"], [None, False, "100%"])

    def test_one_tap_or_slow_taps_change_nothing(self):
        self.assertEqual([self.got["oneTap"], self.got["slowTaps"]], ["1.50", "1.50"])

    def test_scroll_three_fingers_and_page_zoom(self):
        self.assertEqual(self.got["others"], {"one": False, "three": False, "text": None, "gesture": True})

    def test_a_second_init_adds_no_listeners(self):
        self.assertEqual(self.got["once"], 1)


if __name__ == "__main__":
    unittest.main()
