"""The layout of tests/: fast, slow, e2e and support, one runner, one list for the macOS job, and the test image recipe.

What the folders mean is in tests/README.md. These checks keep the layout from rotting: no test file outside its folder, no fast file that
needs a slow one, the macOS list made of real fast files, and the pins of dev/test-image/Containerfile equal to the root Dockerfile.
Run: python3 tests/fast/test_layout.py
"""
import ast
import os
import re
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, WEB  # noqa: E402
import areas  # noqa: E402
import runner  # noqa: E402

TESTS = os.path.join(ROOT, "tests")


def names(layer):
    return sorted(f for f in os.listdir(os.path.join(TESTS, layer)) if f.endswith(".py"))


def fast_test_names():
    out = [f for f in os.listdir(os.path.join(TESTS, "fast")) if re.match(r"test_.*\.(py|mjs)$", f)]
    out += [f for f in os.listdir(os.path.join(WEB, "tests", "fast")) if re.match(r"test_.*\.(py|mjs)$", f)]
    return sorted(out)


def test_path(name):
    """The file of a name as the runner prints it: fast/x.py, or web/fast/x.py for a test of the pages."""
    return os.path.join(WEB, "tests", name[len("web/"):]) if name.startswith("web/") else os.path.join(TESTS, name)


def read(*parts):
    with open(os.path.join(ROOT, *parts), encoding="utf-8") as f:
        return f.read()


class Layout(unittest.TestCase):
    def test_a_test_file_lives_in_fast_or_slow_and_nowhere_else(self):
        for sub in ("", "support", "e2e"):
            stray = [f for f in os.listdir(os.path.join(TESTS, sub)) if re.match(r"test_.*\.py$", f)]
            self.assertEqual(stray, [], "test files belong in tests/fast or tests/slow, not in tests/%s" % sub)
        self.assertEqual(set(n for n in names("fast") if n.startswith("test_")) & set(names("slow")), set(), "one file, one layer")
        of_web = [f for f in os.listdir(os.path.join(WEB, "tests", "fast")) if f.startswith("test_")]
        self.assertEqual([f for f in of_web if os.path.exists(os.path.join(TESTS, "fast", f))], [], "a name is one file: --only and the areas go by it")
        self.assertEqual([d for d in os.listdir(os.path.join(WEB, "tests")) if d != "fast"], [],
                         "what starts a box or a browser is in box/tests")
        for layer in ("fast", "slow"):
            for f in names(layer):
                if f.startswith("test_"):
                    break
            else:
                self.fail("tests/%s has no test file" % layer)

    def test_a_fast_file_never_imports_a_slow_one(self):
        slow = set(os.path.splitext(f)[0] for f in names("slow"))
        for f in names("fast"):
            for m in re.finditer(r"(?m)^\s*(?:import|from) (\w+)", read("tests", "fast", f)):
                self.assertNotIn(m.group(1), slow, "tests/fast/%s imports tests/slow/%s.py: move the shared part to tests/support" % (f, m.group(1)))

    def test_every_fast_file_runs_in_the_environment_of_a_ci_runner(self):
        # support/clean_env.py: by itself, by helpers.py or by another file that has it
        def imports(name):
            for path in (os.path.join(TESTS, "support", name + ".py"), os.path.join(TESTS, "fast", name + ".py"), test_path("web/fast/%s.py" % name)):
                if os.path.exists(path):
                    with open(path, encoding="utf-8") as f:
                        return set(re.findall(r"(?m)^(?:import|from) (\w+)", f.read()))
            return set()
        for f in names("fast") + [f for f in os.listdir(os.path.join(WEB, "tests", "fast")) if f.endswith(".py")]:
            seen, left = set(), [f[:-3]]
            while left and "clean_env" not in seen:
                one = left.pop()
                seen.add(one)
                left.extend(imports(one) - seen)
            self.assertIn("clean_env", seen, "%s: `import clean_env` before the code of the box, or it reads the box it runs in" % f)

    def test_the_macos_list_names_existing_fast_files(self):
        listed = [ln.split("#")[0].strip() for ln in read("tests", "support", "macos.list").splitlines()]
        listed = [x for x in listed if x]
        self.assertTrue(listed)
        self.assertEqual(sorted(set(listed)), sorted(listed), "a name twice")
        self.assertEqual([x for x in listed if x not in names("fast")], [])

    def test_every_fast_file_belongs_to_an_area_and_lists_have_no_dead_entries(self):
        all_fast = set(fast_test_names())
        in_areas = set(f for files in areas.AREAS.values() for f in files)
        self.assertEqual(sorted(all_fast - in_areas), [], "fast test file missing from support/areas.py AREAS")
        missing_in_areas = sorted((a, f) for a, files in areas.AREAS.items() for f in files if f not in all_fast)
        self.assertEqual(missing_in_areas, [], "support/areas.py AREAS names nonexistent test file(s)")

    def test_what_waits_for_the_push_exists_and_can_be_left_out(self):
        listed = [ln.split("#")[0].strip() for ln in read("tests", "support", "push.list").splitlines()]
        listed = [x for x in listed if x]
        self.assertEqual(sorted(set(listed)), sorted(listed), "a name twice in support/push.list")
        self.assertLessEqual(len(listed), 16, "each name is a debt: make a test cheaper before one more waits for the push")
        files, classes = runner.push_tier()
        self.assertEqual(sorted((files | set(classes)) - set(fast_test_names())), [], "support/push.list names nonexistent file(s)")
        self.assertEqual(sorted(files & set(areas.GUARDS)), [], "a guard runs in every loop and commit")
        for name, out in classes.items():
            path = os.path.join(TESTS, "fast", name)
            table = runner.class_table(path if os.path.exists(path) else test_path("web/fast/" + name))
            self.assertTrue(table, "%s cannot be run class by class: name the file, or make it so" % name)
            have = {c for c, _ in table}
            self.assertEqual(sorted(out - have), [], "%s: no such class" % name)
            self.assertTrue(have - out, "%s: every class waits: name the file" % name)

    def test_no_fast_test_sleeps_for_a_time(self):
        """A pause under half a second may show that something does not happen; what does happen is waited for (support/waiting.py, until() of support/api/kit.mjs)."""
        long = []
        for name in fast_test_names():
            here = os.path.join(TESTS, "fast", name)
            with open(here if os.path.exists(here) else test_path("web/fast/" + name), encoding="utf-8") as f:
                text = f.read()
            if name.endswith(".py"):      # not what is in a string: a program that hangs on purpose
                found = [(n.lineno, n.args[0].value) for n in ast.walk(ast.parse(text)) if isinstance(n, ast.Call) and getattr(n.func, "attr", getattr(n.func, "id", "")) == "sleep"
                         and n.args and isinstance(n.args[0], ast.Constant)] if "sleep(" in text else []
            else:
                found = [(text.count("\n", 0, m.start()) + 1, int(m[1]) / 1000) for m in re.finditer(r"await sleep\((\d+)\)", text)]
            long += ["%s:%d sleeps %g s" % (name, line, s) for line, s in found if s >= 0.5]
        self.assertEqual(long, [])

    def test_no_path_rule_is_shadowed_by_shared_infra_or_an_earlier_rule(self):
        seen = []
        for pattern, kind, targets in areas.PATH_RULES:
            sample = pattern + "x" if pattern.endswith("/") else (pattern[:-1] + "x" if pattern.endswith("*") else pattern)
            self.assertFalse(areas.is_shared_infra(sample), "PATH_RULES entry %r is shadowed by SHARED_INFRA" % (pattern,))
            shadow = [prev for prev in seen if areas._matches(prev, sample)]
            self.assertEqual(shadow, [], "PATH_RULES entry %r is shadowed by earlier rule(s) %r" % (pattern, shadow))
            seen.append(pattern)
            if kind == "areas":
                for area in targets:
                    self.assertIn(area, areas.AREAS, "PATH_RULES %r references unknown area %r" % (pattern, area))

    def test_the_test_image_has_no_tmux_or_ttyd_either(self):
        recipe = read("dev", "test-image", "Containerfile")
        self.assertNotRegex(recipe, r"(?i)\btmux\b")
        self.assertNotRegex(recipe, r"(?i)\bttyd\b")

    def test_every_test_the_regression_ledger_names_exists(self):
        # tests/regressions.md: bug -> test id -> layer. An id is `layer/test_file.py::Class` or `::Class::test_name`,
        # or `layer/test_file.mjs::the test's name`;
        # renaming or deleting a test that guards a past bug must be a decision, so the ledger has to be changed with it.
        import ast
        ledger = read("tests", "regressions.md")
        ids = re.findall(r"`((?:web/)?(?:fast|slow)/test_\w+\.py(?:::\w+){1,2})`", ledger)
        self.assertGreater(len(ids), 60, "the ledger lists the tests that guard the bugs of version 1")
        for name, title in re.findall(r"`((?:web/)?(?:fast|slow)/test_\w+\.mjs)::([^`]+)`", ledger):
            with open(test_path(name), encoding="utf-8") as f:
                self.assertTrue("test('%s'" % title in f.read(), "%s: no such test: %s" % (name, title))
        tree = {}
        for i in sorted(set(ids)):
            path, *rest = i.split("::")
            if path not in tree:
                with open(test_path(path), encoding="utf-8") as f:
                    tree[path] = {c.name: {m.name for m in c.body if isinstance(m, ast.FunctionDef)}
                                  for c in ast.parse(f.read()).body if isinstance(c, ast.ClassDef)}
            self.assertIn(rest[0], tree[path], "%s: no such class" % i)
            if len(rest) == 2:
                self.assertIn(rest[1], tree[path][rest[0]], "%s: no such test" % i)

    def test_the_scripts_of_the_layout_parse(self):
        for rel in ("tests/run.sh", "dev/test-slow.sh", "dev/check.sh"):
            r = subprocess.run(["sh", "-n", os.path.join(ROOT, rel)], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, rel + r.stderr)


if __name__ == "__main__":
    unittest.main()
