"""The order and folding of the Studio's agent list, as rules (web/app/sidebar-order.js, box/docs/sidebar-order.md).

The page draws the list with these functions and the server keeps the order with the same group keys: the tabs in the user's order
(groups, then cards, then shells), a group's colour from its key, a move, the tide (a quiet card dozes, then docks), and what waits on
the user.

Real program: the module under node. Run with: python3 -W error tests/fast/test_sidebar_order.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
from helpers import WEB  # noqa: E402

MODULE = os.path.join(WEB, "app", "sidebar-order.js")

SCRIPT = r"""
const m = await import(process.argv[1]);
const agent = (address, created_ms, root) => ({ address, created_ms, repo: { root, name: root.split('/').pop() } });
const isAgent = (t) => !t.shell;
const a1 = agent('t1', 1, '/w/alpha'), b1 = agent('t2', 2, '/w/beta'), a2 = agent('t3', 3, '/w/alpha'), sh = { address: 't4', shell: true };
const addrs = (l) => l.map((t) => t.address);
const out = {};
// no layout: groups in the order their first agent came, the shells after the agents
out.noLayout = addrs(m.orderTabs([a1, sh, b1, a2], null, isAgent));
// the layout's order wins over the order the terminals came in
const layout = { groups: ['repo:/w/beta', 'repo:/w/alpha'], cards: { 'repo:/w/alpha': ['t3@3', 't1@1'], 'repo:/w/beta': ['t2@2'] } };
out.layout = addrs(m.orderTabs([a1, sh, b1, a2], layout, isAgent));
// closing the first agent of the first group moves no group (the regression: the next group came up)
out.afterClose = addrs(m.orderTabs([b1, a2], { groups: ['repo:/w/alpha', 'repo:/w/beta'], cards: { 'repo:/w/alpha': ['t3@3'] } }, isAgent));
// a group or a card the layout does not know yet goes after the known ones
const g1 = agent('t5', 5, '/w/gamma'), a3 = agent('t6', 6, '/w/alpha');
out.unknown = addrs(m.orderTabs([g1, a3, a1, b1], layout, isAgent));
// the group key: the repository, its label, the folder, the home
out.keys = [
  m.repoGroupInfo(a1).key,
  m.repoGroupInfo({ labels: { 'swarmbox.repo': '/w/delta/' } }).name,
  m.repoGroupInfo({ foreground: { cwd: '/w/notes/' } }).key,
  m.repoGroupInfo({ cwd: '/home/agent' }).key,
];
out.cardKey = [m.cardKey(a1), m.cardKey({ address: 't9' })];
const pal = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];
out.accent = [m.accentOf('repo:/w/alpha', pal) === m.accentOf('repo:/w/alpha', pal), m.accentOf('x', []),
  m.accentOf('repo:/w/alpha', pal, { accents: { 'repo:/w/alpha': 3 } }), m.accentOf('k', pal, { accents: { k: 99 } }) === m.accentOf('k', pal)];
out.pick = [m.pickAccent('k', [], 6) === m.pickAccent('k', [], 6), m.pickAccent('k', [0, 1, 2, 3, 5], 6), m.pickAccent('k', [0, 0, 1, 1, 2, 3, 4, 5, 5], 6)];
const L = ['a', 'b', 'c', 'd'];
out.moves = [m.moveKey(L, 'c', -1), m.moveKey(L, 'b', 1), m.moveKey(L, 'd', 'top'), m.moveKey(L, 'a', 'bottom'), m.moveKey(L, 'd', { before: 'b' }), m.moveKey(L, 'a', { before: null })];
out.noMove = [m.moveKey(L, 'a', -1) === L, m.moveKey(L, 'd', 'bottom') === L, m.moveKey(L, 'z', 1) === L, m.moveKey(L, 'b', { before: 'c' }) === L];
// groups moved on screen keep the places of the empty ones
out.placeLive = [m.placeLive(['a', 'x', 'b', 'y', 'c'], ['c', 'a', 'b']), m.placeLive(['a', 'b'], ['b', 'n', 'a'])];
out.letters = ['shop', 'shop-media', 'ShopMedia', 'my.big_app', 'x', '~'].map((n) => m.projectLetters(n));
out.quiet = ['idle', 'done', 'working', 'blocked', 'stuck', 'starting'].map((a) => m.isQuiet(a));
// the tide: 15 minutes to a doze, three times that to the dock; now is minute 100
const MIN = 60000, now = 100 * MIN;
const q = (o) => ({ axis: 'idle', afterMin: 15, sinceMs: now - 20 * MIN, now, ...o });
out.tide = {
  fresh: m.tideOf(q({ sinceMs: now - 5 * MIN })),
  doze: m.tideOf(q()),
  dock: m.tideOf(q({ sinceMs: 0 })),
  done: m.tideOf(q({ axis: 'done' })),
  open: m.tideOf(q({ sinceMs: 0, active: true })),
  unread: m.tideOf(q({ sinceMs: 0, axis: 'done', unseen: true })),
  working: m.tideOf(q({ sinceMs: 0, axis: 'working' })),
  background: m.tideOf(q({ sinceMs: 0, axis: 'done', background: 1, density: 'focus' })),
  folded: m.tideOf(q({ axis: 'working', override: true })),
  awake: m.tideOf(q({ sinceMs: 0, override: false })),
  never: m.tideOf(q({ sinceMs: 0, afterMin: 0 })),
  all: m.tideOf(q({ sinceMs: 0, density: 'all' })),
  focus: m.tideOf(q({ sinceMs: now - MIN, density: 'focus' })),
  focusWoken: m.tideOf(q({ sinceMs: 0, density: 'focus', wokeMs: now - 2 * MIN })),
  focusWokenLong: m.tideOf(q({ sinceMs: 0, density: 'focus', wokeMs: now - 20 * MIN })),
};
out.fuse = [m.fuseOf(q({ sinceMs: now - 5 * MIN })), m.fuseOf(q({ axis: 'working' })), m.fuseOf(q({ sinceMs: now - 5 * MIN, density: 'focus' })),
  m.fuseOf(q()), m.fuseOf(q({ sinceMs: now - 5 * MIN, override: false })), m.fuseOf(q({ sinceMs: now - 5 * MIN, background: 1 }))];
out.running = [m.sectionOf('done', false, 1), m.sectionOf('idle', true, 1), m.sectionOf('blocked', false, 1), m.sectionOf('idle', false, 0)];
// a card read: the pointer or the focus on it for READ_MS; a pass over it is nothing
out.read = [m.readOf({ address: 't1', since: now - m.READ_MS }, now), m.readOf({ address: 't1', since: now - m.READ_MS + 1 }, now),
  m.readOf(null, now), m.readOf({ address: '', since: 0 }, now)];
const entries = [
  { address: 't1', axis: 'done', unseen: true }, { address: 't2', axis: 'blocked' }, { address: 't3', axis: 'idle' },
  { address: 't4', axis: 'blocked', unseen: true }, { address: 't5', axis: 'done', unseen: true },
];
out.attention = m.attentionOf(entries);
out.next = [m.nextAttention(out.attention, 't2'), m.nextAttention(out.attention, 't5'), m.nextAttention(out.attention, 'zz'), m.nextAttention([], 't1')];
console.log(JSON.stringify(out));
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class SidebarOrderTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        r = subprocess.run(["node", "--input-type=module", "-e", SCRIPT, "file://" + MODULE], capture_output=True, text=True, timeout=30)
        if r.returncode != 0:
            raise RuntimeError(r.stderr)
        cls.out = json.loads(r.stdout)

    def test_without_a_layout_groups_come_in_the_order_of_their_first_agent_and_shells_follow(self):
        self.assertEqual(self.out["noLayout"], ["t1", "t3", "t2", "t4"])

    def test_the_layout_orders_the_groups_and_the_cards(self):
        self.assertEqual(self.out["layout"], ["t2", "t3", "t1", "t4"])

    def test_closing_the_first_agent_of_the_first_group_moves_no_group(self):
        self.assertEqual(self.out["afterClose"], ["t3", "t2"])

    def test_what_the_layout_does_not_know_goes_after_what_it_knows(self):
        self.assertEqual(self.out["unknown"], ["t2", "t1", "t6", "t5"])

    def test_a_group_is_its_repository_else_its_folder_else_the_home(self):
        self.assertEqual(self.out["keys"], ["repo:/w/alpha", "delta", "dir:/w/notes", "dir:~"])
        self.assertEqual(self.out["cardKey"], ["t1@1", "t9@0"])

    def test_a_groups_colour_is_the_layouts_else_from_its_key(self):
        self.assertEqual(self.out["accent"], [True, "", "d", True])

    def test_a_new_group_takes_a_colour_no_other_group_on_screen_has_else_the_least_used(self):
        self.assertEqual(self.out["pick"], [True, 4, 2])

    def test_the_studio_has_as_many_group_colours_as_the_layout_gives(self):
        with open(os.path.join(os.path.dirname(MODULE), "icons.js"), encoding="utf-8") as f:
            palette = re.search(r"REPO_GROUP_ACCENTS = \[([^\]]*)\]", f.read()).group(1)
        self.assertEqual(len(re.findall(r"'#[0-9a-f]{6}'", palette)), 6)

    def test_a_key_moves_one_place_to_an_edge_or_before_another(self):
        self.assertEqual(self.out["moves"], [["a", "c", "b", "d"], ["a", "c", "b", "d"], ["d", "a", "b", "c"], ["b", "c", "d", "a"],
                                             ["a", "d", "b", "c"], ["b", "c", "d", "a"]])
        self.assertEqual(self.out["noMove"], [True, True, True, True])

    def test_a_move_on_screen_keeps_the_places_of_the_empty_groups(self):
        self.assertEqual(self.out["placeLive"], [["c", "x", "a", "y", "b"], ["b", "a", "n"]])

    def test_the_two_letters_of_a_project_are_of_its_first_and_last_word_or_of_its_only_one(self):
        self.assertEqual(self.out["letters"], ["SH", "SM", "SM", "MA", "X", "~"])

    def test_only_an_idle_or_done_agent_is_quiet(self):
        self.assertEqual(self.out["quiet"], [True, True, False, False, False, False])

    def test_a_quiet_card_dozes_after_the_minutes_and_docks_after_three_times_that(self):
        tide = self.out["tide"]
        self.assertEqual([tide[k] for k in ("fresh", "doze", "dock", "done")], ["card", "doze", "dock", "doze"])

    def test_the_open_tab_an_unread_answer_and_a_working_agent_stay_cards(self):
        tide = self.out["tide"]
        self.assertEqual([tide[k] for k in ("open", "unread", "working", "background")], ["card"] * 4)
        self.assertEqual(self.out["running"], ["working", "needs", "needs", "quiet"], "a command left running: with those at work, after what needs the user")

    def test_the_users_word_wins_folded_dozes_awake_stays_a_card(self):
        self.assertEqual([self.out["tide"]["folded"], self.out["tide"]["awake"]], ["doze", "card"])

    def test_never_and_all_keep_cards_focus_docks_at_once_but_a_woken_one_for_a_round(self):
        tide = self.out["tide"]
        self.assertEqual([tide[k] for k in ("never", "all", "focus", "focusWoken", "focusWokenLong")], ["card", "card", "dock", "card", "dock"])

    def test_the_fuse_is_what_is_left_of_a_quiet_cards_way_to_its_doze(self):
        self.assertAlmostEqual(self.out["fuse"][0], 2 / 3, places=6)
        self.assertEqual(self.out["fuse"][1:], [None] * 5)

    def test_a_card_is_read_once_the_pointer_or_the_focus_stays_on_it_for_a_moment(self):
        self.assertEqual(self.out["read"], ["t1", "", "", ""])

    def test_what_needs_the_user_comes_before_the_new_answers_each_in_list_order(self):
        self.assertEqual(self.out["attention"], [{"address": "t2", "kind": "needs"}, {"address": "t4", "kind": "needs"},
                                                 {"address": "t1", "kind": "ready"}, {"address": "t5", "kind": "ready"}])

    def test_the_next_one_goes_round_and_starts_at_the_first(self):
        self.assertEqual(self.out["next"], ["t4", "t2", "t2", ""])


if __name__ == "__main__":
    unittest.main()
