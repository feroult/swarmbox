"""The last open sessions are settled, in the browser: the list says so, and the stage offers them, out from under the loading animation.

The stack (tests/support/studio_support.py) shares nothing with the box it runs in. Needs SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh sets
it); skips when hc, node, chromium or node_modules are missing.
"""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()
LIST = "document.querySelectorAll('#sidebar-settled .agent-card').length"


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class TheLastOnesAreSettled(unittest.TestCase):
    def test_the_stage_offers_them_and_one_goes_on_from_there(self):
        stack = studio_support.StudioStack(tabs=("alpha", "beta"))
        self.addCleanup(stack.stop)
        stack.start()
        page = stack.browser.new_page()
        self.addCleanup(page.close)
        page.add_init_script("try { localStorage.setItem('swarmbox-herdr-tour-seen', '1'); } catch (_) {}")
        page.navigate(stack.url + "/")
        page.wait_for("import('/app/state.js').then((m) => m.state.bootDismissed && m.state.ptyConnected)", 20, "the terminal")
        for n, tab in enumerate([s["tab"] for s in stack.screens()], 1):
            stack.do(tab, "park")
            page.wait_for("%s === %d" % (LIST, n), 10, "%d under Settled" % n)
        # what a click in the middle of the first one meets is the row itself
        row = "document.querySelector('.stage-empty-parked')"
        page.wait_for("(() => { const r = %s?.getBoundingClientRect(); return Boolean(r) && Boolean(document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2)?.closest('.stage-empty-parked')); })()" % row,
                      10, "the settled ones on the stage")
        page.eval("%s.click(); true" % row)
        page.wait_for(LIST + " === 1", 10, "one at work again")


if __name__ == "__main__":
    unittest.main()
