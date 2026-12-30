"""A failure of the brain is worded in the box language (G64): model.error_fields gives it a code and fields (quota with the time it
comes back, parsed from the CLI's "limit reached|<epoch>"), the store passes them on (and reads them from the sentence of a goal written
before), and the chat says one sentence, with the raw text behind the steps; failed runs of one schedule with one cause are its row's line, the
reason said once and short, ending with the breaker's pause (G79), their sentences in the opened list.

Real programs: model.py; the bots service over a state folder; the panel's modules under Node, over test_sysop_labels.py's fake document.
Run with: python3 -W error tests/fast/test_sysop_brain_errors.py
"""
import os
import shutil
import sys
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "box", "container", "addons", "sysop", "lib"))
from swarmbox_sysop import model  # noqa: E402
from test_sysop_labels import run_node, store_turns, RUNS  # noqa: E402

QUOTA = "the brain exited with status 1: Claude AI usage limit reached|%d"


class ErrorFields(unittest.TestCase):
    def test_each_failure_of_the_brain_has_its_code_and_the_quota_its_time(self):
        cases = {
            QUOTA % 1796700000: {"code": "brain_quota", "until": 1796700000},
            "the brain is not logged in (claude). log in": {"code": "brain_login"},
            "the brain exited with status 1: overloaded_error": {"code": "brain_overloaded"},
            "the time budget of 600 s is spent: the brain was stopped": {"code": "brain_timeout"},
            "the brain exited with status 2; it left no message": {"code": "brain_exit", "status": 2},
            "the brain reported an error: boom": {"code": "brain_error"},
            "the MCP server of the goal could not start: x": {"code": ""},
        }
        self.assertEqual({e: model.error_fields(e) for e in cases}, cases)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class StoreAndChat(unittest.TestCase):
    def test_the_code_the_time_and_the_status_of_a_failure_reach_the_page(self):
        until = int(time.time()) + 3600
        got = store_turns(self, {"items": []}, {
            "g1": {"state": "failed", "summary": "", "error": QUOTA % until, "error_code": "brain_quota", "error_until": until},
            "g2": {"state": "failed", "summary": "", "error": "the brain exited with code 1: overloaded", "error_code": "brain_overloaded"},
            "g3": {"state": "failed", "summary": "", "error": "the brain exited with status 3; it left no message", "error_code": "brain_exit", "error_status": 3}})
        self.assertEqual([(t["error_code"], t.get("error_until"), t.get("error_status"), t["error_raw"][:9]) for t in got],
                         [("brain_quota", until * 1000, None, "the brain"), ("brain_overloaded", None, None, "the brain"),
                          ("brain_exit", None, 3, "the brain")])

    def test_three_quota_failures_of_a_schedule_are_its_rows_line_with_the_pause_in_en_and_pt_and_no_epoch_is_visible(self):
        got = run_node(self, RUNS + r"""
const until = now + 2 * 3600000;
const raw = 'the brain exited with status 1: Claude AI usage limit reached|' + Math.floor(until / 1000);
let loc = '';
const fail = (n, code) => run(n, { id: loc[0] + n, state: 'failed', quiet: false, reply: raw, error_raw: raw, error_code: code, error_until: until });
const over = { ...run(5, { id: 'u0', source: 'web', automation: '', prompt: 'hi', state: 'failed', quiet: false }),
  reply: 'the brain exited with code 1: overloaded', error_raw: 'the brain exited with code 1: overloaded', error_code: 'brain_overloaded' };
// what a person sees: the text of every element that is not hidden
const seen = (n) => n.nodeType === 3 ? n.data : (n.hidden ? '' : n.childNodes.map(seen).join(''));
const out = {};
for (loc of ['en-US', 'pt-BR']) {
  I.setLocale(loc);
  chat.renderSysopFeed({ up: true, settings: {}, turns: [fail(1, 'brain_quota'), fail(2, 'brain_quota'),
    fail(3, 'brain_paused_quota'), { ...over, id: loc === 'en-US' ? 'u0' : 'u0pt' }] });   // a goal's words, once shown, are kept (G85)
  const visible = seen(feed);
  const shut = lines();
  const failed = feed.querySelector('.run-fail').textContent;
  feed.querySelector('.run-line').click();
  out[loc] = { lines: shut, fail: failed, gids: feed.children.filter((e) => e.dataset.gid).map((e) => e.dataset.gid), visible,
    opened: seen(feed.querySelector('.run-detail')) };
}
console.log(JSON.stringify(out));
""")
        en, pt = got["en-US"], got["pt-BR"]
        self.assertEqual((en["gids"], pt["gids"]), (["e1", "u0"], ["p1", "u0pt"]))
        # the row's line names the runs, the dim line under it says the reason once and short, with the breaker's pause (G79)
        self.assertRegex(en["lines"][0], r"^TEST LOOP·runs 1–3·last [^·]+▸$")
        self.assertRegex(pt["lines"][0], r"^TEST LOOP·execuções 1–3·última [^·]+▸$")
        self.assertRegex(en["fail"], r"^failed: out of quota until \d\d:\d\d [AP]M · schedules paused$")
        self.assertRegex(pt["fail"], r"^falhou: sem cota até \d\d:\d\d · agendamentos pausados$")
        self.assertEqual((en["visible"].count("out of quota"), pt["visible"].count("sem cota")), (1, 1))     # said once, not per run
        self.assertIn("Sysop is overloaded.", en["visible"])
        self.assertIn("Sysop está sobrecarregado.", pt["visible"])
        self.assertRegex(en["opened"], r"Sysop is out of quota until [^.]*\d\d:\d\d [AP]M\. Schedules are paused\.")
        self.assertRegex(pt["opened"], r"Sysop está sem cota até [^:]*\d\d:\d\d\. Os agendamentos estão pausados\.")
        for g in (en, pt):
            self.assertNotRegex(g["visible"] + g["opened"], r"\d{9}|exited with|usage limit")    # never the raw text, even opened (G84)

if __name__ == "__main__":
    unittest.main()
