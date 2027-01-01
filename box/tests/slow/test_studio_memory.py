"""The Web Studio does not grow with tab switches: 16 tabs (twice the terminals the page keeps), 100 switches in headless Chromium,
and the page's JS event listeners and heap (after a forced GC) stay flat between the 50th and the 100th. The heap is counted from a heap
snapshot without V8's compiled code: the JIT keeps optimizing hot functions for minutes (300 KB in two, dropped later), which is not
the page holding on to anything. A cached tab keeps its
scrollback over a switch, and the active terminal comes back when the server restarts. With 40 tabs whose programs report a status
tick (OSC 7501) 20 times a second in all, two minutes leave the heap and the listeners flat as well.

The stack is tests/support/studio_support.py, as in test_studio_browser.py, and it skips the same way: it needs SWARMBOX_TEST_REAL=1
(sh dev/test-slow.sh sets it; on a development box: SWARMBOX_TEST_REAL=1 python3 tests/slow/test_studio_memory.py) and hc, node,
chromium and the Studio's node_modules.
"""
import json
import os
import sys
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()
TABS = tuple("tab-%02d" % i for i in range(16))
ROWS = "[...document.querySelectorAll('#sidebar-tabs [role=tab]')]"
ACTIVE_PANE = "document.querySelector('#terminal .term-pane.active')"
# settled: the active pane has its replay and the stage no loader
SETTLED = ("(() => { const p = %s; return !!p && !p.classList.contains('hydrating')"
           " && !document.getElementById('term-wrap').classList.contains('term-loading'); })()" % ACTIVE_PANE)
# what the heap may grow by between two measures: about 5% of the page's 5 MB of JS (a leak of 100 bytes a status tick, in two minutes)
HEAP_SLACK = 250000


def metrics(page):
    """(JS event listeners, bytes the page holds) after a forced GC: the second from a heap snapshot, every node but V8's code (the
    JIT's compiled functions, which tier up for minutes and are flushed later)."""
    chunks = []
    handler = page.browser._handlers[page.session]

    def collect(method, params):
        if method == "HeapProfiler.addHeapSnapshotChunk":
            chunks.append(params["chunk"])
        else:
            handler(method, params)
    page.browser._handlers[page.session] = collect
    try:
        page.send("HeapProfiler.enable")
        page.send("HeapProfiler.collectGarbage")
        page.send("HeapProfiler.collectGarbage")
        page.send("HeapProfiler.takeHeapSnapshot", {"reportProgress": False}, timeout=120)
    finally:
        page.browser._handlers[page.session] = handler
    snap = json.loads("".join(chunks))
    fields = snap["snapshot"]["meta"]["node_fields"]
    code = snap["snapshot"]["meta"]["node_types"][0].index("code")
    width, kind, size, nodes = len(fields), fields.index("type"), fields.index("self_size"), snap["nodes"]
    held = sum(nodes[i + size] for i in range(0, len(nodes), width) if nodes[i + kind] != code)
    return min(listeners(page) for _ in range(5)), held


def listeners(page):
    """Those of the page after a forced GC. A redraw that falls in between leaves the listeners of the rows it replaced, until the next GC:
    the fewest of a few looks are those the page holds."""
    page.send("HeapProfiler.collectGarbage")
    return int(next(x["value"] for x in page.send("Performance.getMetrics")["metrics"] if x["name"] == "JSEventListeners"))


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class StudioMemory(unittest.TestCase):
    def setUp(self):
        self.stack = studio_support.StudioStack(tabs=TABS)
        try:
            self.stack.start()
        except BaseException:
            self.stack.stop()
            raise
        self.addCleanup(self.stack.stop)
        page = self.page = self.stack.browser.new_page(1280, 860, False)
        self.addCleanup(page.close)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); } catch (_) {}")
        page.navigate(self.stack.url + "/")
        page.wait_for("%s.length >= %d && !!document.querySelector('#terminal .xterm')" % (ROWS, len(TABS)), 30,
                      "the Studio to list its %d tabs" % len(TABS))
        page.send("Performance.enable")

    def switch(self, name):
        self.page.eval("(() => { const r = %s.find((x) => x.textContent.includes(%r)); r.click(); return true; })()" % (ROWS, name))

    def metrics(self):
        return metrics(self.page)

    def run_switches(self, start, count):
        for i in range(start, start + count):
            self.switch(TABS[i % len(TABS)])
            time.sleep(0.1)
        self.page.wait_for(SETTLED, 10, "the last tab settled")
        time.sleep(1)   # the warm-up of the glyph atlas runs in idle time

    def test_switches_stay_flat_scrollback_stays_and_reconnect_works(self):
        page = self.page
        self.run_switches(1, 50)
        listeners50, heap50 = self.metrics()
        self.run_switches(51, 50)
        listeners100, heap100 = self.metrics()
        # a leak grows in every round; what the page or V8 fills once (a cache, a pool) does not
        start, rounds = 101, [heap50, heap100]
        while rounds[-1] - rounds[-2] > HEAP_SLACK and len(rounds) < 5:
            self.run_switches(start, 50)
            start += 50
            rounds.append(self.metrics()[1])
        self.switch(TABS[0])
        page.wait_for(SETTLED, 10, "the first tab again")
        # the terminal that made room for this one is let go in a moment
        studio_support.wait_until(lambda: self.metrics()[0] <= listeners100 + 10, 5, 0.5)
        listeners_back, _ = self.metrics()
        report = "listeners %d -> %d (back on the first tab %d), heap %s MB" % (
            listeners50, listeners100, listeners_back, " -> ".join("%.2f" % (h / 1e6) for h in rounds))
        self.assertLessEqual(listeners100 - listeners50, 10, report)
        self.assertLessEqual(rounds[-1] - rounds[-2], HEAP_SLACK, report)
        self.assertLessEqual(listeners_back, listeners100 + 10, report)
        self.assertLessEqual(page.eval("document.querySelectorAll('#terminal .xterm').length"), 8, "more terminals kept than the cache's 8")

        # a cached tab: the same pane and the same scrollback after a switch away and back
        r = self.stack._hc("send", TABS[0], "seq 1 400")
        self.assertEqual(r.returncode, 0, r.stderr)
        height = "%s.querySelector('.xterm-viewport').scrollHeight" % ACTIVE_PANE
        tall = page.wait_for("(() => { const h = %s; return h > 3 * %s.clientHeight && h; })()" % (height, ACTIVE_PANE), 10,
                             "400 lines of scrollback in the first tab")
        page.eval("(%s.__kept = true)" % ACTIVE_PANE)
        self.switch(TABS[1])
        page.wait_for(SETTLED, 10, "the second tab")
        self.switch(TABS[0])
        page.wait_for(SETTLED, 10, "the first tab once more")
        self.assertTrue(page.eval("%s.__kept === true" % ACTIVE_PANE), "the cached tab's terminal was made again")
        self.assertEqual(page.eval(height), tall, "the cached tab lost scrollback")

        # the gateway falls and comes back on its port: the active terminal reconnects and takes typing again
        self.stack.end("gateway")
        page.wait_for("document.getElementById('term-wrap').classList.contains('term-loading')"
                      " || document.getElementById('term-wrap').classList.contains('term-offline')", 10, "the page seeing the gateway gone")
        self.stack.start_gateway()
        page.wait_for(SETTLED + " && !document.getElementById('term-wrap').classList.contains('term-offline')", 20, "the terminal reconnecting")
        # the background panes reattach too: none of them takes the selection
        selected = page.eval("%s.filter((r) => r.getAttribute('aria-selected') === 'true').map((r) => r.textContent)" % ROWS)
        self.assertTrue(len(selected) == 1 and TABS[0] in selected[0], "the fall moved the selection: %r" % selected)
        # typed where a user types: a click in the pane
        x, y = page.eval("(() => { const r = %s.querySelector('.xterm-screen').getBoundingClientRect();"
                         " return [r.left + r.width / 2, r.top + r.height / 2]; })()" % ACTIVE_PANE)
        for kind in ("mousePressed", "mouseReleased"):
            page.send("Input.dispatchMouseEvent", {"type": kind, "x": x, "y": y, "button": "left", "clickCount": 1})
        page.wait_for("%s.contains(document.activeElement)" % ACTIVE_PANE, 5, "the clicked pane taking the keyboard")
        page.send("Input.insertText", {"text": "echo back-$((6*7))"})
        page.key("Enter")
        deadline = time.time() + 10
        screen = ""
        while time.time() < deadline and "back-42" not in screen:
            screen = self.stack._hc("read", TABS[0]).stdout.decode("utf-8", "replace")
            time.sleep(0.2)
        self.assertIn("back-42", screen, "typing after the reconnect did not reach the shell")


MANY = tuple("tick-%02d" % i for i in range(40))
# one tab's program: a working status with a new progress and message (base64, as OSC 7501 wants it) every 2 s, after $1 seconds
TICKER = ("sleep $1; i=0; while :; do i=$((i+1)); m=$(printf 'step %d' $i | base64); "
          "printf '\\033]7501;state=working:progress=%d:msg=%s\\007' $((i%100)) \"$m\"; sleep 2; done\n")


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class ManyTabsTicking(unittest.TestCase):
    def setUp(self):
        self.stack = studio_support.StudioStack(tabs=MANY)
        try:
            self.stack.start()
        except BaseException:
            self.stack.stop()
            raise
        self.addCleanup(self.stack.stop)
        page = self.page = self.stack.browser.new_page(1280, 860, False)
        self.addCleanup(page.close)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); } catch (_) {}")
        page.navigate(self.stack.url + "/")
        page.wait_for("%s.length >= %d" % (ROWS, len(MANY)), 60, "the Studio to list its %d tabs" % len(MANY))
        page.send("Performance.enable")

    def metrics(self):
        return metrics(self.page)

    def test_forty_tabs_and_two_minutes_of_status_ticks_stay_flat(self):
        ticker = os.path.join(self.stack.dir, "work", "tick.sh")
        with open(ticker, "w") as f:
            f.write(TICKER)
        for i, name in enumerate(MANY):   # 40 tabs, each every 2 s, spread over the 2 s: 20 status events a second
            r = self.stack._hc("send", name, "bash %s %.2f" % (ticker, i * 0.05))
            self.assertEqual(r.returncode, 0, r.stderr)
        self.page.wait_for("%s.some((r) => /step \\d/.test(r.textContent))" % ROWS, 20, "a status tick on the rows")
        time.sleep(20)   # warm-up: every row has its status, the caches are full
        listeners0, heap0 = self.metrics()
        time.sleep(100)
        listeners1, heap1 = self.metrics()
        report = "listeners %d -> %d, heap %.2f -> %.2f MB" % (listeners0, listeners1, heap0 / 1e6, heap1 / 1e6)
        self.assertLessEqual(listeners1 - listeners0, 10, report)
        self.assertLessEqual(heap1 - heap0, HEAP_SLACK, report)
        self.assertEqual(self.page.eval("%s.length" % ROWS), len(MANY), "a row went missing")


if __name__ == "__main__":
    unittest.main()
