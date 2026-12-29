"""The Previews page in headless Chromium: its 5 s refresh keeps the cards that did not change, so a focused, armed "Stop sharing?"
keeps its focus and its armed state through the refresh, and a second press stops the share.

The page runs on the isolated stack (tests/support/studio_support.py); the group `previews` is answered in the page itself (its latency
changes on every call, as a real one does), so the core is not asked. Needs SWARMBOX_TEST_REAL=1, like every browser test:
SWARMBOX_TEST_REAL=1 python3 tests/slow/test_previews_browser.py
"""
import os
import sys
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import studio_support  # noqa: E402

REAL = os.environ.get("SWARMBOX_TEST_REAL") == "1"
MISSING = studio_support.missing()

FAKE_API = r"""
(() => {
  window.__deleted = [];
  const answer = (o) => new Response(JSON.stringify(o), OK);
  let calls = 0;
  const OK = { status: 200, headers: { 'X-SwarmBox-Instance': 'fake' } };   // the box's own answer (box-call.js)
  const share = (port, name) => ({ port, name, title: name, status: 'up', http_status: 200, latency_ms: 1, shared: true,
    shared_at: null, urls: { local: ['http://' + name + '.localhost/'], public: [] }, repository: null, command: '' });
  const real = window.fetch.bind(window);
  window.fetch = async (url, opts = {}) => {
    const u = String(url);
    if (u === '/box/v1/previews') {
      calls++;
      window.__polls = calls;
      const list = [share(5173, 'web'), share(8000, 'api'), share(9000, 'docs')].filter((p) => !window.__deleted.includes(p.port));
      list.forEach((p) => { p.latency_ms = calls; });
      return answer({ group: 'previews', view: null, state: { domains: [], hosts: [], previews: list } });
    }
    if (u === '/box/v1/previews/actions') {
      const { action, target } = JSON.parse(opts.body);
      if (action === 'stop') window.__deleted.push(Number(target));
      return answer({ job: null, result: { stopped: [Number(target)] } });
    }
    return real(url, opts);
  };
})();
"""
REMOVE = "document.querySelector('.card[data-port=\"8000\"] .btn.danger')"


@unittest.skipUnless(REAL, "starts a real herdr-core and Chromium: set SWARMBOX_TEST_REAL=1 (sh dev/test-slow.sh does)")
@unittest.skipIf(MISSING, MISSING or "")
class PreviewsRefresh(unittest.TestCase):
    def setUp(self):
        self.stack = studio_support.StudioStack(tabs=("alpha",))
        try:
            self.stack.start()
        except BaseException:
            self.stack.stop()
            raise
        self.addCleanup(self.stack.stop)

    def test_an_armed_stop_sharing_keeps_focus_through_two_refreshes_and_a_second_press_removes_the_share(self):
        page = self.stack.browser.new_page(1280, 800, False)
        self.addCleanup(page.close)
        page.add_init_script(FAKE_API)
        page.navigate(self.stack.url + "/previews")
        page.wait_for("document.querySelectorAll('#shared .card').length === 3", 10, "three shared previews")
        page.eval("%s.focus(), %s.click(), true" % (REMOVE, REMOVE))
        polls = page.eval("window.__polls")
        page.wait_for("window.__polls >= %d" % (polls + 2), 15, "two refreshes")
        time.sleep(0.3)
        got = page.eval("(() => { const a = document.activeElement; return [a.classList.contains('danger') ? 'remove' : a.tagName,"
                        " a.closest('.card')?.getAttribute('data-port'), a.classList.contains('confirm')]; })()")
        self.assertEqual(got, ["remove", "8000", True], "the armed button lost its focus or its armed state")
        page.eval("document.activeElement.click(), true")
        page.wait_for("document.querySelectorAll('#shared .card').length === 2", 10, "the share to go")
        self.assertEqual(page.eval("window.__deleted"), [8000])


if __name__ == "__main__":
    unittest.main()
