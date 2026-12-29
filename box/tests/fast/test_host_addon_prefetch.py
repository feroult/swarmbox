"""`swarmbox addon prefetch` and `swarmbox addon status` on the host (docs/addons.md, "The addon cache"): it fills the host's addon cache in a throwaway
container of the image, with no box and no workspace, and never forwards to a box; status reads the record of the start's installs in a
running box and never starts one. Podman is the fake of tests/support.
Run: python3 tests/fast/test_host_addon_prefetch.py
"""
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import DEFAULT_NAME  # noqa: E402
from host_support import IMAGE, UpBase  # noqa: E402

MOUNT = "/run/swarmbox-addon-cache"


class HostPrefetch(UpBase):
    def setUp(self):
        super().setUp()
        self.cache = os.path.join(self.home, ".cache", "swarmbox", "addons")

    def runs(self):
        return self.subs("run")

    def test_named_addons_run_in_a_throwaway_container_of_the_image(self):
        self.podman()
        r = self.run_h("addon", "prefetch", "claude", "codex")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.runs(), [["run", "--rm", "--userns=keep-id:uid=1000,gid=1000", "-v", self.cache + ":" + MOUNT, IMAGE,
                                        "addon", "prefetch", "--to", MOUNT, "claude", "codex"]])
        self.assertTrue(os.path.isdir(self.cache))
        self.assertEqual(oct(os.stat(self.cache).st_mode & 0o777), "0o700")
        # no box: nothing is looked up, started or entered
        self.assertEqual([c[0] for c in self.calls() if c[0] in ("exec", "start", "container")], [])

    def test_with_adds_the_addons_of_with_once_and_image_picks_the_image(self):
        self.podman()
        r = self.run_h("addon", "prefetch", "--with", "--image", "localhost/sb:dev", "codex",
                       env=self.env(SWARMBOX_WITH="claude,codex,sysop"))
        self.assertEqual(r.returncode, 0, r.stderr)
        argv = self.runs()[0]
        self.assertEqual(argv[argv.index("localhost/sb:dev"):], ["localhost/sb:dev", "addon", "prefetch", "--to", MOUNT,
                                                                 "codex", "claude", "sysop"])

    def test_nothing_to_prefetch_is_a_usage_error(self):
        self.podman()
        for args in ((), ("--with",), ("Bad",), ("--nope",)):
            with self.subTest(args=args):
                r = self.run_h("addon", "prefetch", *args)
                self.assertEqual(r.returncode, 2, r.stderr)
        self.assertEqual(self.runs(), [])

    def test_a_missing_image_is_pulled_first(self):
        self.podman(image={"rules": [{"match": ["exists"], "exit": 1}]}, pull={"stdout": ""})
        r = self.run_h("addon", "prefetch", "claude")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.subs("pull"), [["pull", "-q", IMAGE]])

    def test_the_exit_status_of_the_container_is_the_answer(self):
        self.podman(run={"exit": 1})
        self.assertEqual(self.run_h("addon", "prefetch", "claude").returncode, 1)

    def test_other_addon_words_still_go_to_the_box(self):
        self.podman()
        self.run_h("addon", "list")
        self.assertEqual([c for c in self.runs() if "prefetch" in c], [])
        self.assertIn(["swarmbox", "addon", "list"], [c[-3:] for c in self.subs("exec")])


class HostAddonStatus(UpBase):
    def test_a_running_box_answers_through_swarmbox_addon_status(self):
        self.podman()
        r = self.run_h("addon", "status", "--json", "--wait", "180")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.subs("exec"), [["exec", DEFAULT_NAME, "/usr/local/lib/swarmbox/bin/swarmbox-entrypoint", "addon", "status", "--json", "--wait", "180"]])

    def test_a_box_that_is_not_running_is_3_and_is_not_started(self):
        self.podman(container={"rules": [{"match": ["inspect", "State.Status"], "stdout": "exited\n", "rc": 0}]})
        r = self.run_h("addon", "status", "--json")
        self.assertEqual(r.returncode, 3)
        self.assertEqual(json.loads(r.stdout)["err"], "not_running")
        self.assertEqual([c[0] for c in self.calls() if c[0] in ("exec", "start", "run", "create")], [])


if __name__ == "__main__":
    unittest.main()
