"""`swarmbox power` on the host (docs/power.md): it runs swarmbox-power in a running box, and never starts a box that is not running:
it answers the power-v1 error not_running instead, so a host asking whether it may suspend gets an answer, not a started box."""
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402
from helpers import DEFAULT_NAME  # noqa: E402
from host_support import UpBase  # noqa: E402


class HostPower(UpBase):
    def test_a_running_box_answers_through_swarmbox_power(self):
        self.podman()
        r = self.run_h("power", "state", "--json")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.subs("exec"), [["exec", "-e", "TERM", DEFAULT_NAME, "swarmbox-entrypoint", "power", "state", "--json"]])

    def test_a_box_that_is_not_running_is_not_started(self):
        for state in ("exited\n", ""):
            with self.subTest(state=state):
                self.podman(container={"rules": [{"match": ["inspect", "State.Status"], "stdout": state, "rc": 0 if state else 125}]})
                r = self.run_h("power", "prepare", "--json")
                self.assertEqual(r.returncode, 3)
                answer = json.loads(r.stdout)
                self.assertEqual(contract.errors("error", answer, "power-v1"), [])
                self.assertEqual(answer["err"], "not_running")
                self.assertEqual([c[0] for c in self.calls() if c[0] in ("exec", "start", "run", "create")], [])


if __name__ == "__main__":
    unittest.main()
