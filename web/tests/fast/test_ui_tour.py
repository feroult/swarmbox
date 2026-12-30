"""The Web Studio's first-run tour: web/app/tour.js (when it starts on its own, where its card goes, its steps and how it ends).

Real program: the module under node, with a small stub page (document, elements, keyboard events) and a stub localStorage. The steps'
words are checked by tests/fast/test_ui_i18n.py (every key exists in every locale). Run with: python3 -W error tests/fast/test_ui_tour.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "box", "tests", "support"))
from helpers import WEB  # noqa: E402
from _node_runner import run_node_script  # noqa: E402

PUBLIC = WEB
TOUR_JS = "file://" + os.path.join(PUBLIC, "app", "tour.js")

# A stub page: enough of document and its elements for startTour, and a Map-backed localStorage.
STUB = r"""
class El {
  constructor(tag) { this.tag = tag; this.children = []; this.parent = null; this.style = {}; this.dataset = {}; this.attrs = {};
    this.listeners = {}; this.hidden = false; this.textContent = ''; this.className = ''; this.id = ''; }
  setAttribute(k, v) { this.attrs[k] = String(v); }
  append(...ns) { for (const n of ns) this.appendChild(n); }
  appendChild(n) { n.parent = this; this.children.push(n); return n; }
  replaceChildren(...ns) { this.children = []; this.append(...ns); }
  remove() { if (this.parent) this.parent.children = this.parent.children.filter((c) => c !== this); this.parent = null; }
  addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); }
  click() { for (const fn of this.listeners.click || []) fn({ target: this }); }
  focus() { doc.activeElement = this; }
  getBoundingClientRect() { return this.rect || { left: 0, top: 0, width: 0, height: 0 }; }
}
const docListeners = {};
const win = { innerWidth: 1280, innerHeight: 800, addEventListener() {}, removeEventListener() {} };
const targets = {};
const doc = {
  body: new El('body'), activeElement: null, defaultView: win,
  createElement: (tag) => new El(tag),
  querySelector: (sel) => targets[sel] || null,
  addEventListener: (type, fn) => { (docListeners[type] ||= []).push(fn); },
  removeEventListener: (type, fn) => { docListeners[type] = (docListeners[type] || []).filter((f) => f !== fn); },
};
const key = (k) => { for (const fn of [...(docListeners.keydown || [])]) fn({ key: k, preventDefault() {}, stopPropagation() {} }); };
const store = (init = {}) => { const m = new Map(Object.entries(init));
  return { getItem: (k) => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), m }; };
const find = (root, cls) => { if (String(root.className).split(' ').includes(cls)) return root;
  for (const c of root.children) { const f = find(c, cls); if (f) return f; } return null; };
"""


def run_node(test, body):
    r = run_node_script(STUB + body, cwd=PUBLIC, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Tour(unittest.TestCase):
    def test_three_to_five_steps_and_every_target_is_a_control_of_the_page(self):
        out = run_node(self, "const T = await import(%s); console.log(JSON.stringify(T.TOUR_STEPS));" % json.dumps(TOUR_JS))
        self.assertTrue(3 <= len(out) <= 5, len(out))
        with open(os.path.join(PUBLIC, "index.html"), encoding="utf-8") as f:
            html = f.read()
        ids = set(re.findall(r'\bid="([^"]+)"', html))
        classes = {c for m in re.findall(r'\bclass="([^"]+)"', html) for c in m.split()}
        for step in out:
            for sel in step["targets"]:
                if sel.startswith("#"):
                    self.assertIn(sel[1:], ids, "%s: %s" % (step["id"], sel))
                elif sel.startswith("."):
                    self.assertIn(sel[1:], classes, "%s: %s" % (step["id"], sel))
                else:
                    self.fail("unexpected selector %s" % sel)

    def test_starts_on_its_own_only_for_a_new_browser(self):
        out = run_node(self, """
const T = await import(%s);
const fresh = store(), seen = store({ [T.TOUR_SEEN_KEY]: '1' }), back = store({ 'swarmbox-herdr-sysop-open': '0' });
console.log(JSON.stringify({ fresh: T.shouldAutoStart(fresh), seen: T.shouldAutoStart(seen), back: T.shouldAutoStart(back),
  backMarked: back.getItem(T.TOUR_SEEN_KEY), none: T.shouldAutoStart(null) }));
""" % json.dumps(TOUR_JS))
        self.assertEqual(out, {"fresh": True, "seen": False, "back": False, "backMarked": "1", "none": False})

    def test_card_goes_below_above_or_center_and_stays_on_screen(self):
        out = run_node(self, """
const T = await import(%s);
const card = { width: 340, height: 200 };
console.log(JSON.stringify([
  T.placeCard(null, card, 1000, 800),
  T.placeCard({ left: 10, top: 20, width: 100, height: 30 }, card, 1000, 800),
  T.placeCard({ left: 900, top: 740, width: 90, height: 40 }, card, 1000, 800),
]));
""" % json.dumps(TOUR_JS))
        self.assertEqual(out[0], {"left": 330, "top": 300, "side": "center"})
        self.assertEqual(out[1], {"left": 12, "top": 62, "side": "below"})
        self.assertEqual(out[2], {"left": 648, "top": 528, "side": "above"})

    def test_walks_the_steps_and_lights_a_target_big_enough_to_point_at(self):
        out = run_node(self, """
const T = await import(%s);
const empty = new El('div'); empty.rect = { left: 4, top: 90, width: 250, height: 8 };  // no agents yet: a thin strip
const shown = new El('div'); shown.rect = { left: 40, top: 60, width: 200, height: 40 };
targets['#sidebar-agents-section'] = empty; targets['#sidebar-shells-section'] = shown;
const s = store();
const tour = T.startTour({ doc, storage: s });
const layer = doc.body.children[0];
const seen = [[tour.step(), layer.dataset.lit, find(layer, 'tour-back').hidden]];
tour.next();
seen.push([tour.step(), layer.dataset.lit, find(layer, 'tour-back').hidden, find(layer, 'tour-title').textContent]);
key('ArrowLeft');
seen.push([tour.step()]);
console.log(JSON.stringify({ seen, open: T.tourOpen(), stored: s.getItem(T.TOUR_SEEN_KEY) }));
""" % json.dumps(TOUR_JS))
        self.assertEqual(out["seen"], [
            ["welcome", "0", True],
            ["tabs", "1", False, "Agents and shells live in tabs"],
            ["welcome"],
        ])
        self.assertTrue(out["open"])
        self.assertIsNone(out["stored"], "seen is written when the tour ends, not when it starts")

    def test_escape_skip_or_done_ends_it_once_and_marks_it_seen(self):
        out = run_node(self, """
const T = await import(%s);
const ends = [];
const run = (how) => {
  const s = store(); let closed = 0;
  const tour = T.startTour({ doc, storage: s, onClose: () => { closed += 1; } });
  const layer = doc.body.children[0];
  if (how === 'esc') key('Escape');
  if (how === 'skip') find(layer, 'tour-skip').click();
  if (how === 'done') { for (let i = 1; i < T.TOUR_STEPS.length; i++) tour.next(); find(layer, 'tour-next').click(); }
  tour.close();
  ends.push({ how, closed, left: doc.body.children.length, open: T.tourOpen(), stored: s.getItem(T.TOUR_SEEN_KEY),
    listening: (docListeners.keydown || []).length });
};
run('esc'); run('skip'); run('done');
console.log(JSON.stringify(ends));
""" % json.dumps(TOUR_JS))
        for end in out:
            self.assertEqual(end, {"how": end["how"], "closed": 1, "left": 0, "open": False, "stored": "1", "listening": 0})

    def test_tour_layer_stacks_above_empty_state_and_overlays(self):
        out = run_node(self, """
const T = await import(%s);
const s = store();
T.startTour({ doc, storage: s });
const layer = doc.body.children[0];
const mountedOnBody = layer.parent === doc.body && layer.className === 'tour-layer';
layer.click();
console.log(JSON.stringify({ mountedOnBody, openAfterBackdropClick: T.tourOpen(), stored: s.getItem(T.TOUR_SEEN_KEY) }));
""" % json.dumps(TOUR_JS))
        self.assertEqual(out, {"mountedOnBody": True, "openAfterBackdropClick": False, "stored": "1"})

        with open(os.path.join(PUBLIC, "app.css"), encoding="utf-8") as f:
            css = f.read()
        tour_block = re.search(r"\.tour-layer\s*\{([^}]+)\}", css)
        self.assertIsNotNone(tour_block)
        tb = tour_block.group(1)
        self.assertIn("position: fixed", tb)
        self.assertIn("inset: 0", tb)
        self.assertIn("isolation: isolate", tb)
        tour_z = int(re.search(r"z-index:\s*(\d+)", tb).group(1))
        # Every interactive surface/overlay (everything except the non-interactive #sb-boot splash) must sit below .tour-layer.
        css_no_boot = re.sub(r"#sb-boot\s*\{[^}]+\}", "", css)
        other_zs = [int(z) for z in re.findall(r"z-index:\s*(\d+)", css_no_boot) if int(z) != tour_z]
        self.assertGreater(tour_z, max(other_zs))
        spot_z = int(re.search(r"\.tour-spot\s*\{[^}]*z-index:\s*(\d+)", css).group(1))
        card_z = int(re.search(r"\.tour-card\s*\{[^}]*z-index:\s*(\d+)", css).group(1))
        self.assertGreater(card_z, spot_z)

    def test_toolbar_step_targets_visible_dock_per_layout(self):
        out = run_node(self, """
const T = await import(%s);
const step = T.TOUR_STEPS.find((s) => s.id === 'toolbar');
const make = (rect, parentElement = null) => Object.assign(new El('div'), { rect, parentElement });
const hiddenSidebar = make({ left: 0, top: 0, width: 0, height: 800 });
const openSidebar = make({ left: 0, top: 0, width: 262, height: 800 });
win.getComputedStyle = (el) => ({ overflow: el === hiddenSidebar || el === openSidebar ? 'hidden' : 'visible' });
win.document = doc;

// Desktop, sidebar open -> .studio-dock-side
targets['.studio-dock-side'] = make({ left: 8, top: 740, width: 246, height: 48, right: 254, bottom: 788 }, openSidebar);
targets['.studio-dock-status'] = make({ left: 0, top: 0, width: 0, height: 0, right: 0, bottom: 0 });
targets['#btn-mobile-switcher'] = make({ left: 0, top: 0, width: 0, height: 0, right: 0, bottom: 0 });
const deskOpen = T.findTarget(step, doc) === targets['.studio-dock-side'];

// Desktop, sidebar collapsed (overflow:hidden width 0) -> .studio-dock-status
targets['.studio-dock-side'] = make({ left: 8, top: 740, width: 246, height: 48, right: 254, bottom: 788 }, hiddenSidebar);
targets['.studio-dock-status'] = make({ left: 6, top: 774, width: 210, height: 20, right: 216, bottom: 794 });
const deskHidden = T.findTarget(step, doc) === targets['.studio-dock-status'];

// Phone -> #btn-mobile-switcher
targets['.studio-dock-side'] = make({ left: 0, top: 0, width: 0, height: 0, right: 0, bottom: 0 });
targets['.studio-dock-status'] = make({ left: 0, top: 0, width: 0, height: 0, right: 0, bottom: 0 });
targets['#btn-mobile-switcher'] = make({ left: 12, top: 8, width: 160, height: 34, right: 172, bottom: 42 });
const phone = T.findTarget(step, doc) === targets['#btn-mobile-switcher'];

console.log(JSON.stringify({ deskOpen, deskHidden, phone }));
""" % json.dumps(TOUR_JS))
        self.assertEqual(out, {"deskOpen": True, "deskHidden": True, "phone": True})

    def test_sysop_step_lights_the_open_panel_else_its_toggle(self):
        out = run_node(self, """
const T = await import(%s);
const step = T.TOUR_STEPS.find((s) => s.id === 'sysop');
const make = (rect) => Object.assign(new El('div'), { rect });
win.getComputedStyle = () => ({ overflow: 'visible' });
win.document = doc;
const off = { left: 0, top: 0, width: 0, height: 0, right: 0, bottom: 0 };

// Desktop, panel open -> the panel itself
targets['#sysop-panel'] = make({ left: 964, top: 0, width: 316, height: 800, right: 1280, bottom: 800 });
targets['#btn-toggle-sysop'] = make({ left: 1200, top: 8, width: 32, height: 28, right: 1232, bottom: 36 });
targets['#mobile-capsule'] = make(off);
const open = T.findTarget(step, doc) === targets['#sysop-panel'];

// Desktop, panel closed (grid column 0px) -> its toggle
targets['#sysop-panel'] = make({ left: 1280, top: 0, width: 0, height: 800, right: 1280, bottom: 800 });
const closed = T.findTarget(step, doc) === targets['#btn-toggle-sysop'];

// Phone, sheet slid below the screen -> the capsule
win.innerWidth = 390; win.innerHeight = 844;
targets['#sysop-panel'] = make({ left: 0, top: 868, width: 390, height: 709, right: 390, bottom: 1577 });
targets['#btn-toggle-sysop'] = make(off);
targets['#mobile-capsule'] = make({ left: 12, top: 780, width: 366, height: 48, right: 378, bottom: 828 });
const phone = T.findTarget(step, doc) === targets['#mobile-capsule'];

console.log(JSON.stringify({ open, closed, phone }));
""" % json.dumps(TOUR_JS))
        self.assertEqual(out, {"open": True, "closed": True, "phone": True})

    def test_welcome_copy_omits_keyboard_shortcuts_on_phone(self):
        out = run_node(self, """
const T = await import(%s);
win.innerWidth = 1280;
let tour = T.startTour({ doc, storage: store() });
const deskBody = find(doc.body.children[0], 'tour-body').textContent;
tour.close();
win.innerWidth = 390;
tour = T.startTour({ doc, storage: store() });
const phoneBody = find(doc.body.children[0], 'tour-body').textContent;
tour.close();
console.log(JSON.stringify({ deskBody, phoneBody }));
""" % json.dumps(TOUR_JS))
        self.assertIn("Ctrl+K", out["deskBody"])
        for shortcut in ("Ctrl+K", "Cmd+K", "Alt+", "Esc"):
            self.assertNotIn(shortcut, out["phoneBody"])


if __name__ == "__main__":
    unittest.main()
