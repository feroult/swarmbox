"""The order and folding of the Studio's agent list, as rules (public/app/sidebar-order.js, docs/sidebar-order.md).

The page draws the list with these functions and the server keeps the order with the same group keys: the tabs in the user's order
(groups, then cards, then shells), a group's colour from its key, a move, a fold, and what waits on the user.

Real program: the module under node. Run with: python3 -W error tests/fast/test_sidebar_order.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

MODULE = os.path.join(ROOT, "container", "web", "herdr", "public", "app", "sidebar-order.js")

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
const min = 60000;
const f = (o) => m.foldOf({ axis: 'idle', foldAfterMin: 15, sinceMs: 0, now: 16 * min, ...o });
out.fold = {
  quiet: f({}),
  early: f({ now: 14 * min }).folded,
  off: f({ foldAfterMin: 0 }).folded,
  unseen: f({ axis: 'done', unseen: true }).folded,
  seenDone: f({ axis: 'done' }).folded,
  active: f({ active: true }).folded,
  working: f({ axis: 'working' }).folded,
  blocked: f({ axis: 'blocked' }).folded,
  userFolded: m.foldOf({ axis: 'working', override: true }),
  keptOpen: f({ override: false }),
};
const entries = [
  { address: 't1', axis: 'done', unseen: true }, { address: 't2', axis: 'blocked' }, { address: 't3', axis: 'idle' },
  { address: 't4', axis: 'blocked', unseen: true }, { address: 't5', axis: 'done', unseen: true },
];
out.attention = m.attentionOf(entries);
out.next = [m.nextAttention(out.attention, 't2'), m.nextAttention(out.attention, 't5'), m.nextAttention(out.attention, 'zz'), m.nextAttention([], 't1')];
out.choices = [m.FOLD_CHOICES, m.FOLD_CHOICES.includes(m.FOLD_DEFAULT)];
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

    def test_only_a_quiet_card_the_user_has_seen_folds_by_itself_after_the_minutes(self):
        fold = self.out["fold"]
        self.assertEqual(fold["quiet"], {"folded": True, "auto": True})
        self.assertEqual([fold[k] for k in ("early", "off", "unseen", "active", "working", "blocked")], [False] * 6)
        self.assertTrue(fold["seenDone"])

    def test_the_users_fold_wins_both_ways(self):
        self.assertEqual(self.out["fold"]["userFolded"], {"folded": True, "auto": False})
        self.assertEqual(self.out["fold"]["keptOpen"], {"folded": False, "auto": False})

    def test_what_needs_the_user_comes_before_the_new_answers_each_in_list_order(self):
        self.assertEqual(self.out["attention"], [{"address": "t2", "kind": "needs"}, {"address": "t4", "kind": "needs"},
                                                 {"address": "t1", "kind": "ready"}, {"address": "t5", "kind": "ready"}])

    def test_the_next_one_goes_round_and_starts_at_the_first(self):
        self.assertEqual(self.out["next"], ["t4", "t2", "t2", ""])

    def test_the_default_fold_is_one_of_the_choices(self):
        self.assertEqual(self.out["choices"], [[0, 5, 15, 60], True])


if __name__ == "__main__":
    unittest.main()
