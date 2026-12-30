"""What runs the scripts of these tests in one Node process (_node_host.mjs, _node_runner.py) says what a process of each would have said, and one script
finds nothing of the one before it.

Run: python3 tests/fast/test_node_host.py
"""
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _node_runner  # noqa: E402
from _node_runner import LEAVE, run_node_script  # noqa: E402

WEB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
APP = os.path.join(WEB, "app")

# script -> exit code, standard output, a word of standard error: as `node --input-type=module -e` gives them (RealNode asks it)
ENDS = {
    "the top level": ("console.log('a'); process.stdout.write('b');", 0, "a\nb", ""),
    "an error at the top level": ("console.log('a'); throw new Error('here')", 1, "a\n", "Error: here"),
    "a rejection nobody catches": ("Promise.reject(new Error('late')); console.log('a')", 1, "a\n", "Error: late"),
    "a rejection some turns later": ("(async () => { for (let i = 0; i < 9; i++) await new Promise(setImmediate); throw new Error('late'); })(); console.log('a')", 1, "a\n", "Error: late"),
    "a rejection caught later in its turn": ("const p = Promise.reject(new Error('x')); queueMicrotask(() => p.catch(() => {}))", 0, "", ""),
    "an error in a timer": ("setTimeout(() => { throw new Error('late') }, 5); console.log('a')", 1, "a\n", "Error: late"),
    "an error after a file was read": ("import fs from 'node:fs'; fs.readFile('/dev/null', () => { throw new Error('late') })", 1, "", "Error: late"),
    "a check after the top level": ("setTimeout(() => { console.log('b') }, 5); console.log('a')", 0, "a\nb\n", ""),
    "a timer let go of": ("setTimeout(() => { throw new Error('never') }, 50).unref()", 0, "", ""),
    "exitCode": ("process.exitCode = 3", 3, "", ""),
    "exitCode, by exit()": ("process.exitCode = 3; process.exit()", 3, "", ""),
    "exit inside a try": ("try { process.exit(4) } catch { console.log('not here') }", 4, "", ""),
    "exit in a timer": ("setInterval(() => {}, 5); setTimeout(() => process.exit(5), 1); await new Promise(() => {})", 5, "", ""),
    "exit(0) before a rejection": ("setTimeout(() => {}, 9999); Promise.reject(new Error('x')); process.exit(0)", 0, "", ""),
    "a listener of exit": ("process.on('exit', (c) => { console.log(c); process.exitCode = 7 })", 7, "0\n", ""),
    "an error in a listener of exit": ("import assert from 'node:assert'; process.on('exit', () => assert.equal(1, 2))", 1, "", "AssertionError"),
    "beforeExit": ("process.once('beforeExit', () => setTimeout(() => console.log('b'), 1)); console.log('a')", 0, "a\nb\n", ""),
    "a listener of what nobody caught": ("process.on('unhandledRejection', (e) => console.log(e.message)); Promise.reject(new Error('x'))", 0, "x\n", ""),
    "an await that never ends": ("await new Promise(() => {})", 13, "", "unsettled top-level await"),
    "a module that is not there": ("await import('./none.mjs')", 1, "", "ERR_MODULE_NOT_FOUND"),
    "words that are no script": ("const = 1", 1, "", "SyntaxError"),
    "a page that leaves a clock running": ("setInterval(() => {}, 5); process.exitCode = 6;" + LEAVE, 6, "", ""),
}


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class NodeHost(unittest.TestCase):
    def run_js(self, script, **kw):
        kw.setdefault("cwd", self.dir)
        r = run_node_script(script, timeout=20, **kw)
        return r.returncode, r.stdout, r.stderr

    def setUp(self):
        self.dir = tempfile.mkdtemp(prefix="swarmbox-test-host-")
        self.addCleanup(shutil.rmtree, self.dir, True)

    def write(self, name, text):
        with open(os.path.join(self.dir, name), "w", encoding="utf-8") as f:
            f.write(text)

    def test_the_end_of_a_script_is_the_one_node_gives_it(self):
        for name, (script, code, out, err) in ENDS.items():
            with self.subTest(name):
                got = self.run_js(script)
                self.assertEqual(got[:2], (code, out), got[2])
                self.assertIn(err, got[2])
                if not err:
                    self.assertEqual(got[2], "")
        self.assertEqual(self.run_js("console.log('the next one is well')"), (0, "the next one is well\n", ""))

    def test_a_script_finds_nothing_of_the_one_before_it(self):
        self.write("kept.mjs", "export const seen = []; export default { n: 0 };")
        self.write("old.cjs", "module.exports = { n: 0 };")
        look = """
import kept, { seen } from './kept.mjs';
import { createRequire } from 'node:module';
import Words from %r;
const old = createRequire(process.cwd() + '/')('./old.cjs');
const now = () => JSON.stringify([typeof Words, seen.length, kept.n, old.n, typeof globalThis.mine, typeof document, typeof fetch, Math.random() < 1, Date.now() > 5, [].mine, ''.trim(), JSON.stringify(1),
  process.env.MINE, process.env.HOME === undefined, process.argv.length, process.cwd() === %r, process.listenerCount('exit'), process.listenerCount('SIGUSR2'), typeof console.log, performance.now() > 0,
  typeof navigator, typeof setTimeout(() => {}, 0).unref, typeof process.exit]);
console.log(now());
""" % ("file://" + os.path.realpath(os.path.join(APP, "i18n", "index.js")), os.path.realpath(self.dir))
        spoil = """
seen.push(1); kept.n = 1; old.n = 1;
globalThis.mine = 1; globalThis.document = {}; globalThis.fetch = 1; globalThis.setTimeout = () => 0;
Object.defineProperty(globalThis, 'navigator', { value: 1, configurable: true });
Math.random = () => 5; Date.now = () => 1; Array.prototype.mine = 1; String.prototype.trim = () => 'x'; JSON.stringify = () => 'x'; performance.now = () => -1; console.log = 0;
process.env.MINE = '1'; delete process.env.HOME; process.argv.push('x'); process.chdir('/'); process.on('SIGUSR2', () => {});
"""
        first = self.run_js(look + spoil)
        self.assertEqual((first[0], first[2]), (0, ""))
        self.assertEqual(self.run_js(look), first)
        given = dict(os.environ, MINE="given")
        self.assertIn('"given"', self.run_js(look, env=given)[1])
        self.assertEqual(self.run_js(look), first)

    def test_a_file_that_changed_is_read_again(self):
        for n in ("1", "2"):
            self.write("made.mjs", "export default %s;" % n)
            self.assertEqual(self.run_js("import n from './made.mjs'; console.log(n)")[1], n + "\n")

    def test_what_a_script_left_running_is_not_told_as_the_next_one_s(self):
        rc, out, err = self.run_js("setTimeout(() => { throw new Error('late') }, 60000); console.log('a');" + LEAVE)
        self.assertEqual((rc, out), (1, "a\n"), "what a page left for later is done before it leaves")
        self.assertIn("Error: late", err)
        self.assertEqual(self.run_js("setTimeout(() => { throw new Error('x') }, 1); (async () => { await new Promise(setImmediate); console.log('late'); throw new Error('y'); })(); process.exit(0)"), (0, "", ""))
        self.assertEqual(self.run_js("await new Promise((r) => setTimeout(r, 5)); console.log('mine')"), (0, "mine\n", ""))

    def test_a_node_that_died_fails_the_test_that_is_there_and_the_next_has_another(self):
        self.assertEqual(self.run_js("process.reallyExit(9)")[0], 1)
        self.assertEqual(self.run_js("console.log(1)")[1], "1\n")
        node = _node_runner._proc
        node.send_signal(signal.SIGKILL)
        node.wait(10)
        with self.assertRaisesRegex(AssertionError, "died"):
            self.run_js("console.log(1)")
        self.assertEqual(self.run_js("console.log(1)")[1], "1\n")

    def test_the_modules_loaded_once_import_nothing_and_keep_nothing(self):
        with open(_node_runner.HOST, encoding="utf-8") as f:
            pure = re.findall(r"'((?:app|viewer)/[a-z0-9-]+\.js)'", f.read().split("const PURE = ")[1].split(".map(")[0])
        self.assertGreater(len(pure), 5)
        words = [os.path.join("app", "i18n", n) for n in os.listdir(os.path.join(APP, "i18n"))]
        for name in pure + words:
            with open(os.path.join(WEB, name), encoding="utf-8") as f:
                text = f.read()
            with self.subTest(name):
                imports = re.findall(r"""(?m)^(?:import\b|export (?:\{[^}]*\}|\*) from)[^'"]*['"](.+?)['"]|\b(import)\(""", text)
                imports = [i or dynamic for i, dynamic in imports]
                self.assertTrue(all(name in words and i.startswith("./") for i in imports), imports)
                self.assertNotRegex(text, r"(?m)^(?:export )?(?:let|var) ", "a variable of the module")
                for kept in re.findall(r"(?m)^(?:export )?const (\w+) = (?:new (?:Map|Set|WeakMap)|\[|\{)", text):
                    self.assertNotRegex(text, r"\b%s(?:\.(?:set|add|delete|clear|push|pop|shift|unshift|splice|sort)\(|(?:\.\w+|\[[^\]]+\])\s*=[^=>])" % kept, "it is changed")


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class RealNode(unittest.TestCase):
    def test_the_table_of_the_ends_is_what_node_does(self):
        """All of it, each in a process of its own, some at a time."""
        for some in range(0, len(ENDS), 8):
            part = list(ENDS.items())[some:some + 8]
            ps = [subprocess.Popen(["node", "--input-type=module", "-e", script], cwd="/", stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) for _, (script, *_) in part]
            for (name, (_, code, out, err)), p in zip(part, ps):
                got_out, got_err = p.communicate(timeout=20)
                with self.subTest(name):
                    self.assertEqual((p.returncode, got_out), (code, out), got_err)
                    self.assertIn(err, got_err)


if __name__ == "__main__":
    unittest.main()
