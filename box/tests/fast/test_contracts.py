"""The box's reading of the /m/v1 contract agrees with the contract itself: every example of contracts/m-v1 is valid, every
example under invalid/ is refused, as the app's own check says (mobile/packages/swarmbox_protocol/test/contracts_test.dart).
The gateway's tests use the same validator on what the gateway answers."""
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402


def _examples(folder):
    path = os.path.join(contract.EXAMPLES, folder)
    return sorted(os.path.join(path, f) for f in os.listdir(path) if f.endswith(".json")) if os.path.isdir(path) else []


class ContractTests(unittest.TestCase):
    def test_every_example_is_valid_and_every_invalid_one_refused(self):
        folders = sorted(os.listdir(contract.EXAMPLES))
        self.assertIn("snapshot", folders)
        for folder in folders:
            for path in _examples(folder):
                with open(path, encoding="utf-8") as f:
                    self.assertEqual(contract.errors(folder, json.load(f)), [], path)
            for path in _examples(os.path.join(folder, "invalid")):
                with open(path, encoding="utf-8") as f:
                    self.assertNotEqual(contract.errors(folder, json.load(f)), [], path)

    def test_a_field_nobody_wrote_down_is_refused_by_name(self):
        with open(os.path.join(contract.EXAMPLES, "meta", "box-with-sysop.json"), encoding="utf-8") as f:
            meta = json.load(f)
        meta["uptime_s"] = 3
        self.assertEqual(contract.errors("meta", meta), ["$: uptime_s is not a field of the contract"])


if __name__ == "__main__":
    unittest.main()
