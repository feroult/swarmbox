"""public/app/touch-scroll.js through node: the zoom and pinch thresholds, and the drag and flick physics driven by fake touch events
on a fake terminal (a fake clock and a hand-driven requestAnimationFrame, so no frame depends on the machine's speed).

One node process answers every case; each test reads its own part.
Run: python3 tests/fast/test_touch_scroll.py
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
const ts = await import('./app/touch-scroll.js');
const { dom, state } = await import('./app/state.js');
const out = {};

// ---- the thresholds, before and with a window
const vv = { scale: 1, offsetTop: 0, offsetLeft: 0, width: 400 };
out.noWindow = [ts.isOpticalZoomed(), ts.isViewportPinchingOrBouncing()];
let clock = 1000;
Object.defineProperty(globalThis, 'performance', { value: { now: () => clock }, configurable: true });
globalThis.window = { visualViewport: vv, performance: globalThis.performance, addEventListener() {} };
globalThis.document = { documentElement: { clientWidth: 400 } };
const views = (patch) => { Object.assign(vv, { scale: 1, offsetTop: 0, offsetLeft: 0, width: 400 }, patch); return [ts.isOpticalZoomed(), ts.isViewportPinchingOrBouncing()]; };
out.zoom = [views({}), views({ scale: 1.01 }), views({ scale: 1.05 }), views({ scale: 0.98 }), views({ offsetTop: -2 }), views({ width: 403 }), views({ width: 402 })];
views({});

ts.setZoomCooldown(650);
out.cooldown = [ts.isTouchPinchOrCooldown(), ts.isZoomCooldownElapsed()];
ts.setZoomCooldown(-1);
out.cooldown.push(ts.isTouchPinchOrCooldown(), ts.isZoomCooldownElapsed());

out.mouseMode = [ts.sessionMouseMode(null), ts.sessionMouseMode({ term: { _core: { coreMouseService: { activeProtocol: 'VT200' } } } }),
  ts.sessionMouseMode({ term: { get _core() { throw new Error('gone'); } } })];

// ---- a terminal with scrollback (rows of 20 px) and touch events on its wrapper
let frames = [];
globalThis.requestAnimationFrame = (fn) => { frames.push(fn); return frames.length; };
globalThis.cancelAnimationFrame = () => { frames = []; };
const scrolled = [];
const buf = { type: 'normal', baseY: 100, viewportY: 50 };
const sess = {
  term: {
    buffer: { active: buf },
    options: { fontSize: 12, lineHeight: 1.2 },
    _core: { _renderService: { dimensions: { css: { cell: { height: 20 } } } } },
    scrollLines(n) { scrolled.push(n); buf.viewportY = Math.max(0, Math.min(buf.baseY, buf.viewportY + n)); },
  },
};
state.tabSessions.set('t1', sess);
state.activeId = 't1';
state.terminals = [];
const listeners = {};
dom.termWrapEl = { addEventListener(type, fn) { (listeners[type] = listeners[type] || []).push(fn); } };
ts.attachTouchScroll();
const fire = (type, ys) => {
  const ev = { touches: ys.map((y, i) => ({ identifier: i + 1, clientY: y, clientX: 10 })), target: null, cancelable: true, prevented: false,
    preventDefault() { this.prevented = true; }, stopPropagation() {} };
  for (const fn of listeners[type] || []) fn(ev);
  return ev;
};
const runFrames = (max) => {
  let n = 0;
  while (frames.length && n < max) { const fn = frames.shift(); clock += 16; fn(); n += 1; }
  return n;
};

// a jitter under the drag threshold leaves the page alone; a 40 px drag up scrolls 40 * 1.8 / 20 = 3.6 rows: 3 now, the rest kept
fire('touchstart', [500]);
clock += 16;
const jitter = fire('touchmove', [500 - ts.TOUCH_DRAG_PX + 1]);
out.jitter = [jitter.prevented, scrolled.length];
clock += 16;
const drag = fire('touchmove', [460]);
out.drag = [drag.prevented, scrolled.slice(), sess.touchRowAccum];
// a lift long after the last move is no flick: nothing coasts, the kept fraction is dropped
clock += 300;
fire('touchend', []);
out.slowLift = [frames.length, ts.isTouchActive(), sess.touchRowAccum];

// a fast flick up coasts on, slower each frame, then stops by itself
scrolled.length = 0;
buf.baseY = 100000;
buf.viewportY = 10;
fire('touchstart', [600]);
for (const y of [580, 540, 500, 460]) { clock += 10; fire('touchmove', [y]); }
const dragged = scrolled.reduce((a, b) => a + b, 0);
clock += 5;
fire('touchend', []);
out.flickStarts = [frames.length, ts.isTouchActive()];
const before = scrolled.length;
const n = runFrames(400);
const coast = scrolled.slice(before);
out.flick = { dragged, frames: n, coast, active: ts.isTouchActive(), pending: frames.length, end: buf.viewportY };

// a flick towards the end stops at the end of the scrollback
buf.baseY = 100;
buf.viewportY = 95;
scrolled.length = 0;
fire('touchstart', [600]);
for (const y of [570, 520, 470, 420]) { clock += 10; fire('touchmove', [y]); }
clock += 5;
fire('touchend', []);
out.boundary = { frames: runFrames(400), end: buf.viewportY, pending: frames.length, active: ts.isTouchActive() };

// a second finger is a pinch: no scroll, and the zoom cooldown holds
scrolled.length = 0;
fire('touchstart', [300, 340]);
fire('touchmove', [250, 400]);
out.pinch = [scrolled.length, ts.isTouchPinchOrCooldown()];
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node"), "node is not installed")
class TouchScroll(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        p = subprocess.run(["node", "--input-type=module", "-e", SCRIPT], cwd=PUBLIC, capture_output=True, text=True, timeout=30,
                           env={"PATH": os.environ.get("PATH", "/usr/bin:/bin")})
        if p.returncode != 0:
            raise AssertionError(p.stderr)
        cls.got = json.loads(p.stdout.strip().splitlines()[-1])

    def test_no_window_is_neither_zoomed_nor_pinching(self):
        self.assertEqual(self.got["noWindow"], [False, False])

    def test_zoom_and_bounce_thresholds(self):
        # [zoomed, pinching or bouncing]: normal, 1.01 (under 1.02), 1.05, 0.98 (under 0.99), pulled down, 3 px wider, 2 px wider
        self.assertEqual(self.got["zoom"], [[False, False], [False, False], [True, True], [False, True], [False, True],
                                            [False, True], [False, False]])

    def test_the_zoom_cooldown_holds_then_elapses(self):
        self.assertEqual(self.got["cooldown"], [True, False, False, True])

    def test_the_mouse_mode_of_a_session(self):
        self.assertEqual(self.got["mouseMode"], ["NONE", "VT200", "UNKNOWN"])

    def test_a_jitter_under_the_threshold_does_nothing(self):
        self.assertEqual(self.got["jitter"], [False, 0])

    def test_a_drag_scrolls_whole_rows_and_keeps_the_fraction(self):
        prevented, scrolled, accum = self.got["drag"]
        self.assertTrue(prevented)
        self.assertEqual(scrolled, [3])
        self.assertAlmostEqual(accum, 0.6, places=6)

    def test_a_slow_lift_does_not_coast(self):
        self.assertEqual(self.got["slowLift"], [0, False, 0])

    def test_a_flick_coasts_on_slowing_down_and_stops_by_itself(self):
        self.assertEqual(self.got["flickStarts"], [1, True])
        f = self.got["flick"]
        self.assertGreater(f["dragged"], 0)
        self.assertGreater(len(f["coast"]), 1, "the flick goes on after the finger left")
        self.assertTrue(all(n > 0 for n in f["coast"]), "in the direction of the flick")
        self.assertGreater(f["coast"][0], f["coast"][-1], "slower each frame")
        self.assertLess(f["frames"], 400, "the friction ends the coast")
        self.assertEqual([f["active"], f["pending"]], [False, 0])
        self.assertLess(f["end"], 100000)

    def test_a_coast_stops_at_the_end_of_the_scrollback(self):
        b = self.got["boundary"]
        self.assertEqual([b["end"], b["pending"], b["active"]], [100, 0, False])

    def test_two_fingers_are_a_pinch_and_never_scroll(self):
        self.assertEqual(self.got["pinch"], [0, True])


if __name__ == "__main__":
    unittest.main()
