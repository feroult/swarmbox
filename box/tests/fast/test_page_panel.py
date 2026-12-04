"""The Studio's pages in a side panel (public/app/page-panel.js): the top-bar buttons and the palette open /swarm and /usage with
?embed=1 in a side panel (a sheet on a phone) instead of a new browser tab, and an agent picked in the swarm overview opens its tab.

Real programs: the page modules under node, over a fake document of the few elements the panel touches.
Run with: python3 -W error tests/fast/test_page_panel.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

APP = os.path.join(ROOT, "container", "web", "herdr", "public", "app")

DOM = r"""
const cls = (init) => { const s = new Set(init); return { add: (c) => s.add(c), remove: (c) => s.delete(c), contains: (c) => s.has(c),
  toggle: (c, on) => (on ? s.add(c) : s.delete(c)) }; };
const frameWin = {};
const btn = () => ({ classList: cls([]), addEventListener() {} });
const els = {
  'btn-swarm': btn(), 'btn-usage': btn(),
  'page-panel': { classList: cls([]) },
  'page-panel-backdrop': { classList: cls(['hidden']), addEventListener() {} },
  'page-panel-frame': { src: 'about:blank', contentWindow: frameWin },
  'page-panel-title': { textContent: '' },
  'btn-panel-newtab': { href: '' },
  'btn-panel-close': { focus() {}, addEventListener() {} },
};
globalThis.document = { getElementById: (id) => els[id] || null };
globalThis.location = { origin: 'http://studio' };
const opened = [];
globalThis.window = { open: (url) => opened.push(url), addEventListener() {} };
const { state, registerActions } = await import('./state.js');
const panel = await import('./page-panel.js');
const picked = [];
registerActions({ connectPty: (id) => picked.push(id), openPanel: panel.openPanel });
const view = () => ({ page: state.pagePanel, hidden: els['page-panel-backdrop'].classList.contains('hidden'),
  src: els['page-panel-frame'].src, newtab: els['btn-panel-newtab'].href, wide: els['page-panel'].classList.contains('wide'),
  swarmOn: els['btn-swarm'].classList.contains('active'), usageOn: els['btn-usage'].classList.contains('active') });
"""


def run_node(test, body):
    r = subprocess.run(["node", "--input-type=module", "-e", DOM + body], cwd=APP, capture_output=True, text=True, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class PagePanel(unittest.TestCase):
    def test_a_page_loads_embedded_another_takes_its_place_and_close_blanks_the_frame_so_it_stops_polling(self):
        got = run_node(self, r"""
panel.openPanel('swarm');
const swarm = view();
panel.openPanel('usage');
const usage = view();
panel.closePanel();
console.log(JSON.stringify({ swarm, usage, closed: view() }));
""")
        self.assertEqual(got["swarm"], {"page": "swarm", "hidden": False, "src": "/swarm?embed=1", "newtab": "/swarm", "wide": False,
                                        "swarmOn": True, "usageOn": False})
        self.assertEqual(got["usage"], {"page": "usage", "hidden": False, "src": "/usage?embed=1", "newtab": "/usage", "wide": True,
                                        "swarmOn": False, "usageOn": True})
        self.assertEqual(got["closed"], {"page": "", "hidden": True, "src": "about:blank", "newtab": "/usage", "wide": True,
                                         "swarmOn": False, "usageOn": False})

    def test_an_agent_picked_in_the_frame_opens_its_tab_and_closes_the_panel_and_other_senders_are_ignored(self):
        got = run_node(self, r"""
panel.openPanel('swarm');
panel.handlePanelMessage({ source: {}, origin: 'http://studio', data: { type: 'panel:open-tab', id: 't9' } });
panel.handlePanelMessage({ source: frameWin, origin: 'http://evil', data: { type: 'panel:open-tab', id: 't8' } });
const still = view().page;
panel.handlePanelMessage({ source: frameWin, origin: 'http://studio', data: { type: 'panel:open-tab', id: 't2' } });
console.log(JSON.stringify({ still, picked, after: view().page }));
""")
        self.assertEqual(got, {"still": "swarm", "picked": ["t2"], "after": ""})

    def test_the_palette_opens_the_panel_and_a_new_tab_only_when_the_page_has_no_panel(self):
        got = run_node(self, r"""
const { buildCommands } = await import('./palette.js');
const run = (id) => buildCommands([]).find((c) => c.id === id).run();
run('act:usage');
const inPanel = { page: view().page, opened: opened.slice() };
panel.closePanel();
delete els['page-panel-frame'];
run('act:swarm');
console.log(JSON.stringify({ inPanel, opened }));
""")
        self.assertEqual(got["inPanel"], {"page": "usage", "opened": []})
        self.assertEqual(got["opened"], ["/swarm"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
