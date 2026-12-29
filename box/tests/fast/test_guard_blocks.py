"""Architectural guard: a block of the box (docs/core.md) reaches another one by its API only. It does not import its files, does not open what it
keeps on disk, and only the terminals' block speaks to the multiplexer.

What still does is in KNOWN, which may only get shorter: a new name fails, and so does one that is no longer true.

Run: python3 tests/fast/test_guard_blocks.py
"""
import os
import posixpath
import re
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import repo_scan  # noqa: E402

# The first prefix that fits names the block. What no prefix names (the host's CLI, the installers) is not a block yet.
BLOCKS = (
    ("container/core/", "core"),
    ("container/web/herdr/chat/", "chat"),
    ("container/web/", "studio"),
    # what answers for the bots, and the engine of the first one: container/bots/goals is the only code that knows that engine
    ("container/bots/", "bots"),
    ("container/addons/sysop/", "bots"),
    ("container/addons/voice/", "voice"),
    ("container/addons/local-models/", "models"),
    ("container/scripts/swarmbox-tabs.py", "terminals"),
    ("container/scripts/swarmbox_tabs", "terminals"),
    ("container/scripts/swarmbox_chats.py", "terminals"),
    ("container/scripts/mux/", "terminals"),
    ("container/scripts/swarmbox-bus", "bus"),
    ("container/scripts/swarmbox-pins.py", "pins"),
    ("container/scripts/swarmbox-power.py", "power"),
    ("container/scripts/swarmbox-worktree.py", "worktrees"),
    ("container/scripts/swarmbox-state.py", "state"),
)

IMPORT_JS = re.compile(r"""(?:\bfrom\s*|\bimport\s*\(?\s*)['"](\.{1,2}/[^'"]+)['"]""")
IMPORT_PY = re.compile(r"^\s*(?:from\s+(\w+)[\w.]*\s+import|import\s+(\w+))", re.M)
HC = re.compile(r"""\bHC_BIN\b|\b(?:spawn|execFile|run|Popen|check_output)\w*\(\s*\[?\s*['"]hc['"]|(?:\bor|\|\|)\s*['"]hc['"]""")
# <state or run folder>/<block>: what a block keeps on disk. Its socket is its API
KEPT = {b: re.compile(r"""(?i)(?:state|run)_?(?:dir|root)?\w*\b[^\n;]{0,40}['"`/]%s['"/](?![^\n;]{0,20}\.sock)""" % names)
        for b, names in (("bots", "(?:sysop|bots)"), ("chat", "chat"), ("core", "core"))}

KNOWN = {
    ("container/addons/sysop/lib/swarmbox_sysop/agent.py", "speaks to the multiplexer"),
    ("container/addons/sysop/lib/swarmbox_sysop/sentinel.py", "speaks to the multiplexer"),
    ("container/scripts/swarmbox-pins.py", "speaks to the multiplexer"),
    ("container/scripts/swarmbox-power.py", "opens the files of bots"),
    ("container/scripts/swarmbox-state.py", "opens the files of bots"),
    ("container/web/herdr/admin-ops.mjs", "opens the files of bots"),
    ("container/web/herdr/chat/engine.mjs", "imports studio"),
    ("container/web/herdr/cockpit.mjs", "speaks to the multiplexer"),
    ("container/web/herdr/hc-client.mjs", "speaks to the multiplexer"),
    ("container/web/herdr/server.mjs", "speaks to the multiplexer"),
    ("container/web/herdr/studio-watching.mjs", "opens the files of bots"),
    ("container/web/herdr/sysop-store.mjs", "opens the files of bots"),
}


def block_of(rel):
    return next((name for prefix, name in BLOCKS if rel.startswith(prefix)), None)


def code(rel, text):
    if rel.endswith(".py"):
        text = re.sub(r'"""[\s\S]*?"""', "", text)
        return re.sub(r"(?m)^\s*#.*$", "", text)
    return re.sub(r"(?m)^\s*(?://|#|\*).*$", "", text)


def crossings(files):
    """{(file, what it reaches)}: files is {path: text}."""
    modules = {posixpath.basename(f)[:-3]: block_of(f) for f in files if f.endswith(".py") and block_of(f)}
    modules["swarmbox_sysop"] = "bots"
    found = set()
    for rel, text in files.items():
        mine = block_of(rel)
        if not mine or not text or not re.search(r"\.(py|mjs|js|sh)$", rel):
            continue
        body = code(rel, text)
        if rel.endswith((".mjs", ".js")):
            for to in IMPORT_JS.findall(body):
                other = block_of(posixpath.normpath(posixpath.join(posixpath.dirname(rel), to)))
                if other and other != mine:
                    found.add((rel, "imports " + other))
        elif rel.endswith(".py"):
            for a, b in IMPORT_PY.findall(body):
                other = modules.get(a or b)
                if other and other != mine:
                    found.add((rel, "imports " + other))
        if mine != "terminals" and HC.search(body):
            found.add((rel, "speaks to the multiplexer"))
        for other, rx in KEPT.items():
            if other != mine and "/public/" not in rel and rx.search(body):
                found.add((rel, "opens the files of " + other))
    return found


class Blocks(unittest.TestCase):
    def test_no_block_reaches_into_another_but_where_it_is_known(self):
        found = crossings({rel: repo_scan.read(rel) for rel in repo_scan.repo_files() if rel.startswith("container/")})
        self.assertEqual(sorted(found - KNOWN), [], "ask the other block by its API (docs/core.md)")
        self.assertEqual(sorted(KNOWN - found), [], "no longer true: take it out of KNOWN")

    def test_what_it_sees(self):
        there = {"container/scripts/swarmbox_tabs_base.py": ""}
        for rel, text, want in (
            ("container/core/a.mjs", "import { x } from '../web/herdr/chat/engine.mjs';", ["imports chat"]),
            ("container/core/a.mjs", "import { x } from './files.mjs';\n// from '../web/herdr/server.mjs'", []),
            ("container/web/herdr/a.mjs", "const m = await import('../../core/ids.mjs');", ["imports core"]),
            ("container/addons/sysop/lib/a.py", "import swarmbox_tabs_base", ["imports terminals"]),
            ("container/addons/voice/a.py", "from swarmbox_sysop import store", ["imports bots"]),
            ("container/core/a.mjs", "spawn('hc', ['ls'])", ["speaks to the multiplexer"]),
            ("container/scripts/swarmbox-tabs.py", 'subprocess.run(["hc", "ls"])', []),
            ("container/web/herdr/a.mjs", "path.join(stateDir, 'sysop', 'goals.json')", ["opens the files of bots"]),
            ("container/core/a.mjs", "path.join(runDir, 'chat', 'engine.sock')", []),
            ("container/scripts/other.py", "import swarmbox_sysop", []),
        ):
            self.assertEqual(sorted(w for _, w in crossings(dict(there, **{rel: text}))), want, text)


if __name__ == "__main__":
    unittest.main()
