"""The Web Studio's module graph stays one the esbuild bundles can run.

esbuild (package.json "build") turns a module that the bundle also loads with import() into a lazy init, and so every module it
reaches; with the top-level await of app/i18n.js those inits are async. A static import cycle among them then waits on itself:
init_settings awaited init_settings_models, which awaited init_settings, so the bundled /app.js never ran and the Studio stayed
on its splash with no error (a dynamic import('./settings.js') in voice.js did it). The guard: no module that a page script
imports dynamically reaches a static import cycle.

Reads public/ of container/web/herdr; no program runs. Run with: python3 -W error tests/fast/test_web_module_graph.py
"""
import json
import os
import re
import unittest

HERDR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "container", "web", "herdr")

STATIC = re.compile(r"^\s*(?:import|export)\b[^;'\"]*?\bfrom\s*['\"]([^'\"]+)['\"]|^\s*import\s*['\"]([^'\"]+)['\"]", re.M)
DYNAMIC = re.compile(r"\bimport\(\s*['\"]([^'\"]+)['\"]\s*\)")


def bundle_entries():
    with open(os.path.join(HERDR, "package.json")) as f:
        build = json.load(f)["scripts"]["build"]
    return [os.path.join(HERDR, p) for p in re.findall(r"(public/\S+\.js)", build)]


def imports(path):
    with open(path) as f:
        src = re.sub(r"/\*.*?\*/", "", f.read(), flags=re.S)
    src = "\n".join(line for line in src.splitlines() if not line.lstrip().startswith("//"))
    base = os.path.dirname(path)
    rel = lambda spec: os.path.normpath(os.path.join(base, spec))  # noqa: E731
    static = [rel(a or b) for a, b in STATIC.findall(src) if (a or b).startswith(".")]
    dynamic = [rel(s) for s in DYNAMIC.findall(src) if s.startswith(".")]
    return static, dynamic


def graph(entries):
    edges, dynamic, todo = {}, set(), list(entries)
    while todo:
        f = todo.pop()
        if f in edges:
            continue
        static, dyn = imports(f)
        edges[f] = static
        dynamic.update(dyn)
        todo.extend(static + dyn)
    return edges, dynamic


def cycle_from(start, edges):
    """A static import cycle reachable from start, as a list of modules, or None."""
    state, stack = {}, []

    def visit(f):
        state[f] = 1
        stack.append(f)
        for d in edges.get(f, []):
            if state.get(d) == 1:
                return stack[stack.index(d):] + [d]
            if d not in state:
                found = visit(d)
                if found:
                    return found
        stack.pop()
        state[f] = 2
        return None

    return visit(start)


class BundledModuleGraph(unittest.TestCase):
    def test_no_dynamically_imported_module_reaches_an_import_cycle(self):
        edges, dynamic = graph(bundle_entries())
        for target in sorted(dynamic):
            with self.subTest(target=os.path.relpath(target, HERDR)):
                found = cycle_from(target, edges)
                self.assertIsNone(found, found and " -> ".join(os.path.relpath(f, HERDR) for f in found))


if __name__ == "__main__":
    unittest.main()
