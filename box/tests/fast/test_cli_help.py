"""The in-box commands (container/scripts/swarmbox-*) answer --help, -h, help and an unknown option the same way.

The convention: `--help`, `-h` and `help` print the help on stdout and exit 0; an unknown command or option prints one line and
"try: <cmd> --help" on stderr and exits 2. The commands whose contract is JSON on stdout (swarmbox-tabs, -worktree, -state)
print their {"err": "usage", ...} there instead, still with exit 2; swarmbox-addon's usage error is 64, the code the host's
`swarmbox addon` shares (test_addon_manifest). Each command runs once per word, with a temporary HOME and no box; the commands with
subcommands also run `<cmd> <sub> --help` for every subcommand their help lists. The wording rule is checked here too: no "(s)" or
"(es)" plural in the commands of the box, the host's script included.
"""
import concurrent.futures
import glob
import json
import os
import re
import runpy
import selectors
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import clean_env  # noqa: E402,F401

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPTS = os.path.join(ROOT, "container", "scripts")
HOST_FILES = (os.path.join(ROOT, "container", "host", "swarmbox-host"), os.path.join(ROOT, "cloudflare-setup.py"))

JSON_ERRORS = {"swarmbox-tabs.py", "swarmbox-worktree.py", "swarmbox-state.py"}
# not covered here, each for its reason
OTHERS = {
    "swarmbox-doctor.py": "its command line is being reworked with its log checks",
    "swarmbox-install.sh": "runs as `podman run IMAGE install`, outside the box; it has no `help` word",
    "swarmbox-attach.sh": "sourced by the shell, not a command",
    "swarmbox-connector.sh": "the entry of the container of `swarmbox connect`, on the host; its arguments are the program to become",
}
USAGE_64 = {"swarmbox-addon.sh"}
# the commands whose subcommands are checked too
WITH_SUBCOMMANDS = ("swarmbox-addon.sh", "swarmbox-tabs.py", "swarmbox-stack.py",
                    "swarmbox-box.py", "swarmbox-podman.py", "swarmbox-disk.py")
WORDS = ("--help", "-h", "help", "--bogus")
# a plural written as word(s) or word(es); code such as len(s) and the http(s) of a URL are not plurals
PLURAL = re.compile(r"(?<![\w.])(?!len\(|https?\()[a-z]+\((?:s|es)\)(?=[ :\"',])")


def scripts():
    return sorted(n for n in os.listdir(SCRIPTS) if n.startswith("swarmbox-") and n.endswith((".py", ".sh")) and n not in OTHERS)


def interpreter(path):
    with open(path) as f:
        first = f.readline()
    if "python" in first:
        return [sys.executable]
    return ["bash"] if "bash" in first else ["sh"]


def subcommands(name, help_text):
    """The subcommands a help lists: `  swarmbox-x SUB ...` lines (swarmbox-addon's list is `  SUB ...`)."""
    pattern = r"^  ([a-z][a-z-]*) " if name == "swarmbox-addon.sh" else r"^  %s ([a-z][a-z-]*)" % re.escape(name.rsplit(".", 1)[0])
    return sorted(set(re.findall(pattern, help_text, re.M)))


class Help(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.mkdtemp(prefix="swarmbox-test-clihelp-")
        self.addCleanup(shutil.rmtree, tmp, True)
        self.tmp = tmp
        self.env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": tmp, "LANG": "C.UTF-8",
               "XDG_CONFIG_HOME": os.path.join(tmp, "config"), "XDG_DATA_HOME": os.path.join(tmp, "data"),
               "XDG_STATE_HOME": os.path.join(tmp, "state"), "XDG_RUNTIME_DIR": os.path.join(tmp, "run"),
               "SB_RUN_DIR": os.path.join(tmp, "run"), "SWARMBOX_TEST_RUN_DIR": os.path.join(tmp, "run"),
               "SWARMBOX_TEST_LIB": SCRIPTS}

    def _fork_spawn_py(self, path, words):
        """Fork a child to run a Python CLI script without Python interpreter cold-start; returns (pid, r_out, r_err)."""
        r_out, w_out = os.pipe()
        r_err, w_err = os.pipe()
        sys.stdout.flush()
        sys.stderr.flush()
        pid = os.fork()
        if pid == 0:
            try:
                os.close(r_out)
                os.close(r_err)
                devnull = os.open(os.devnull, os.O_RDONLY)
                os.dup2(devnull, 0)
                os.close(devnull)
                os.dup2(w_out, 1)
                os.dup2(w_err, 2)
                os.close(w_out)
                os.close(w_err)
                os.environ.clear()
                os.environ.update(self.env)
                os.chdir(self.tmp)
                sys.argv = [path] + list(words)
                script_dir = os.path.dirname(path)
                if script_dir not in sys.path:
                    sys.path.insert(0, script_dir)
                rc = 0
                try:
                    runpy.run_path(path, run_name="__main__")
                except SystemExit as e:
                    if isinstance(e.code, int):
                        rc = e.code
                    elif e.code is None:
                        rc = 0
                    else:
                        sys.stderr.write(str(e.code) + "\n")
                        rc = 1
                except BaseException:
                    import traceback
                    traceback.print_exc()
                    rc = 1
                sys.stdout.flush()
                sys.stderr.flush()
                os._exit(rc)
            except BaseException:
                os._exit(1)
        os.close(w_out)
        os.close(w_err)
        os.set_blocking(r_out, False)
        os.set_blocking(r_err, False)
        return pid, r_out, r_err

    def _fork_run_py_batch(self, py_items, max_procs=4):
        """Run [(idx, name, words, path), ...] via concurrent os.fork() with non-blocking pipe reads (single-threaded, fork-safe)."""
        results = {}
        pending = list(py_items)
        active = {}   # pid -> [idx, name, words, path, r_out, r_err, out_buf, err_buf, open_fds]
        sel = selectors.DefaultSelector()
        try:
            while pending or active:
                while pending and len(active) < max_procs:
                    idx, name, words, path = pending.pop(0)
                    pid, r_out, r_err = self._fork_spawn_py(path, words)
                    rec = [idx, name, words, path, r_out, r_err, bytearray(), bytearray(), 2]
                    active[pid] = rec
                    sel.register(r_out, selectors.EVENT_READ, (pid, 6))
                    sel.register(r_err, selectors.EVENT_READ, (pid, 7))
                for key, _ in sel.select(timeout=0.05):
                    pid, buf_idx = key.data
                    rec = active[pid]
                    try:
                        chunk = os.read(key.fd, 65536)
                    except BlockingIOError:
                        continue
                    if chunk:
                        rec[buf_idx].extend(chunk)
                    else:
                        sel.unregister(key.fd)
                        os.close(key.fd)
                        rec[8] -= 1
                        if rec[8] == 0:
                            _, status = os.waitpid(pid, 0)
                            rc = os.waitstatus_to_exitcode(status)
                            del active[pid]
                            cp = subprocess.CompletedProcess(
                                [sys.executable, rec[3], *rec[2]], rc,
                                rec[6].decode("utf-8", "replace"), rec[7].decode("utf-8", "replace"),
                            )
                            results[rec[0]] = (rec[1], rec[2], cp)
        finally:
            sel.close()
            for pid, rec in list(active.items()):
                for fd in (rec[4], rec[5]):
                    try:
                        os.close(fd)
                    except OSError:
                        pass
                try:
                    os.kill(pid, 9)
                except OSError:
                    pass
                try:
                    os.waitpid(pid, 0)
                except OSError:
                    pass
        return results

    def run_all(self, items):
        def run_sub(item):
            name, words = item
            path = os.path.join(SCRIPTS, name)
            r = subprocess.run(interpreter(path) + [path] + list(words), env=self.env, cwd=self.tmp, capture_output=True,
                               text=True, stdin=subprocess.DEVNULL, timeout=30)
            return name, words, r

        if sys.platform == "linux" and hasattr(os, "fork"):
            # Run Python scripts via concurrent fork first (single-threaded, fork-safe, zero Python startup cost),
            # then shell scripts (few in number) via subprocess.
            py_items = []
            sh_items = []
            for idx, item in enumerate(items):
                name, words = item
                path = os.path.join(SCRIPTS, name)
                if interpreter(path) == [sys.executable]:
                    py_items.append((idx, name, words, path))
                else:
                    sh_items.append((idx, item))
            max_procs = 4 if os.environ.get("SWARMBOX_RUNNER_PARALLEL") else 8
            results = self._fork_run_py_batch(py_items, max_procs=max_procs) if py_items else {}
            if sh_items:
                workers = min(len(sh_items), 4)
                with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
                    for (idx, _), res in zip(sh_items, pool.map(lambda x: run_sub(x[1]), sh_items)):
                        results[idx] = res
            return [results[i] for i in range(len(items))]

        with concurrent.futures.ThreadPoolExecutor(max_workers=4 if os.environ.get("SWARMBOX_RUNNER_PARALLEL") else 8) as pool:
            return list(pool.map(run_sub, items))

    def test_every_command_answers_help_and_an_unknown_option_alike(self):
        results = [(n, w[0], r) for n, w, r in self.run_all([(n, (w,)) for n in scripts() for w in WORDS])]
        self.assertGreaterEqual(len(results), 40)
        for name, word, r in results:
            base = name.rsplit(".", 1)[0]
            with self.subTest(cmd=name, word=word):
                if word != "--bogus":
                    self.assertEqual((r.returncode, r.stderr), (0, ""))
                    self.assertTrue(r.stdout.strip())
                elif name in JSON_ERRORS:
                    self.assertEqual(r.returncode, 2)
                    self.assertEqual(json.loads(r.stdout)["err"], "usage")
                else:
                    self.assertEqual((r.returncode, r.stdout), (64 if name in USAGE_64 else 2, ""))
                    self.assertIn("%s --help" % base, r.stderr)

    def test_every_subcommand_answers_help(self):
        tops = self.run_all([(n, ("--help",)) for n in WITH_SUBCOMMANDS])
        items = [(n, (sub, "--help")) for n, _, r in tops for sub in subcommands(n, r.stdout)]
        self.assertGreaterEqual(len(items), 40)
        for name, words, r in self.run_all(items):
            with self.subTest(cmd=name, sub=words[0]):
                self.assertEqual((r.returncode, r.stderr), (0, ""))
                self.assertIn(words[0], r.stdout)

    def test_no_plural_is_written_with_parentheses(self):
        files = [p for p in sorted(glob.glob(os.path.join(SCRIPTS, "*"))) if os.path.isfile(p)] + list(HOST_FILES)
        found = []
        for path in files:
            with open(path, encoding="utf-8", errors="replace") as f:
                for i, line in enumerate(f, 1):
                    found += ["%s:%d: %s" % (os.path.relpath(path, ROOT), i, m.group(0)) for m in PLURAL.finditer(line)]
        self.assertEqual(found, [])


if __name__ == "__main__":
    unittest.main()
