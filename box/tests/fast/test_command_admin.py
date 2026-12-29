"""The groups of the administration in the command of the box, against the real core. The programs behind it are stand-ins: what each action asks of them is
in test_core_groups.mjs.

Run: python3 tests/fast/test_command_admin.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from command_support import Command  # noqa: E402
from core_support import CoreWorld  # noqa: E402


def write_exec(path, text):
    with open(path, "w") as f:
        f.write(text)
    os.chmod(path, 0o755)


STAND_IN = """#!/bin/sh
echo "$*" >> "$0.calls"
case "$(basename "$0") $1" in
'swarmbox-disk status') echo '{"disk": {"used": 5000000000, "total": 10000000000, "free": 5000000000, "level": "ok"}, "buckets": {"nix": {"size": 2048, "reclaimable": 1024}}}';;
'swarmbox-disk clean') echo working >&2; [ "$2" != nix ] || { echo 'swarmbox-disk: nix is busy' >&2; exit 1; }; echo freed >&2;;
'swarmbox-stack info') echo '{"project": "/p", "trusted": false, "packages": ["jq"]}';;
'swarmbox-stack status') echo '{"state": "ready", "projects": []}';;
'swarmbox-stack global') echo '{"packages": [{"attr": "jq", "version": "1.7"}]}';;
'swarmbox-worktree list') echo '[{"path": "/w/shop/a", "branch": "sb/a", "repo_name": "shop", "ahead": 2, "behind": 0}]';;
'swarmbox-worktree status') echo '{"ok": true, "path": "/w/shop/a", "branch": "sb/a", "ahead": 2}';;
'swarmbox-mcp list') echo '{"servers": [{"name": "db", "state": "ready", "transport": "stdio"}]}';;
'swarmbox-mcp secret') cat > "$0.secret"; echo '{"ok": true, "server": {"name": "db", "state": "ready"}}';;
'swarmbox-usage --json') t='"tokens": {"input": 1500, "output": 20, "cache_read": 0, "cache_write": 0}, "sessions": 1, "cost": 0.5'; echo "{\\"rows\\": [{\\"agent\\": \\"claude\\", $t}], \\"total\\": {$t}}";;
'swarmbox-state --section') echo '{"folders": [{"name": "shop", "path": "/shop", "git": true, "branch": "main", "agents": [], "pending_worktrees": [{"branch": "sb/a"}]}]}';;
*) echo done >&2;;
esac
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Administration(CoreWorld, Command):
    def setUp(self):
        super().setUp()
        self.bin = self.env["PATH"].split(":")[0]
        for name in ("disk", "stack", "worktree", "mcp", "usage", "state", "addon"):
            write_exec(os.path.join(self.bin, "swarmbox-" + name), STAND_IN)

    def calls(self, name):
        with open(os.path.join(self.bin, "swarmbox-%s.calls" % name)) as f:
            return f.read().splitlines()

    def test_each_group_shows_what_is_there(self):
        for argv, shows in ((("storage",), "2.0 KB"), (("stack",), "none"), (("package",), "jq"), (("worktree",), "sb/a"), (("worktree", "status", "sb/a"), "branch"), (("mcp",), "ready"),
                            (("usage", "--by", "agent"), "1.5k"), (("status",), "nobody is in it  sb/a"), (("setting",), "language.agents")):
            with self.subTest(argv=argv):
                self.assertIn(shows, self.ok(*argv))
        self.assertIn("status /w/shop/a", self.calls("worktree"))

    def test_a_long_work_is_followed_to_its_end_and_its_failure_is_the_command_s(self):
        rc, out, err = self.cli("storage", "clean", "caches")
        self.assertEqual([rc, out], [0, "freed\n"], err)
        rc, out, err = self.cli("storage", "clean", "nix")
        self.assertEqual([rc, out, err.splitlines()[-1]], [1, "", "nix is busy"])
        job = self.ok("storage", "clean", "agents", "--no-wait")
        self.assertRegex(job, "^job_")
        self.assertEqual(self.ok("job", "wait", job), "freed")
        self.assertIn(job, self.ok("job"))
        self.no("not_found", "job", "show", "job_0000000000")

    def test_a_project_is_the_nearest_folder_with_an_environment(self):
        at = os.path.join(self.env["HOME"], "shop", "src")
        os.makedirs(at)
        self.no("unknown_project", "stack", "info", at)
        with open(os.path.join(os.path.dirname(at), ".envrc"), "w"):
            pass
        self.assertIn("jq", self.ok("stack", "info", at))
        self.assertIn("info %s --json" % os.path.realpath(os.path.dirname(at)), self.calls("stack"))
        self.assertEqual(self.ok("stack", "add", "gh", "--in", at), "done")
        self.assertEqual(self.calls("stack")[-1], "add gh")

    def test_a_secret_is_read_and_never_on_a_line(self):
        self.ok("mcp", "secret", "db", "TOKEN", stdin="s3cret\n")
        with open(os.path.join(self.bin, "swarmbox-mcp.secret")) as f:
            self.assertEqual(f.read(), "s3cret\n")
        self.assertNotIn("s3cret", "\n".join(self.calls("mcp")))

    def test_what_cannot_be_taken_back_is_asked_first(self):
        write_exec(os.path.join(self.bin, "swarmbox-box"), STAND_IN)
        self.assertEqual(self.cli("box", "restart")[0], 2)
        self.assertFalse(os.path.exists(os.path.join(self.bin, "swarmbox-box.calls")))

    def test_a_setting_is_changed_in_the_type_it_has(self):
        self.assertEqual(self.ok("setting", "set", "chat.enabled", "off"), "changed")
        self.assertEqual(self.ok("setting", "get", "chat.enabled"), "false")
        self.ok("setting", "unset", "chat.enabled")
        self.no("unknown_setting", "setting", "get", "nothing.at.all")


if __name__ == "__main__":
    unittest.main(verbosity=2)
