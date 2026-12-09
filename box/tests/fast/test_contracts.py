"""The box's reading of the contracts agrees with the contracts themselves: every example of contracts/m-v1 and contracts/power-v1 is valid, every
example under invalid/ is refused, as the app's own check says (mobile/packages/swarmbox_protocol/test/contracts_test.dart).
The gateway's tests use the same validator on what the gateway answers."""
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import contract  # noqa: E402


def _examples(folder, family="m-v1"):
    path = os.path.join(contract.examples_dir(family), folder)
    return sorted(os.path.join(path, f) for f in os.listdir(path) if f.endswith(".json")) if os.path.isdir(path) else []


class ContractTests(unittest.TestCase):
    def test_every_example_is_valid_and_every_invalid_one_refused(self):
        for family, one in (("m-v1", "snapshot"), ("power-v1", "state")):
            folders = sorted(os.listdir(contract.examples_dir(family)))
            self.assertIn(one, folders)
            for folder in folders:
                for path in _examples(folder, family):
                    with open(path, encoding="utf-8") as f:
                        self.assertEqual(contract.errors(folder, json.load(f), family), [], path)
                for path in _examples(os.path.join(folder, "invalid"), family):
                    with open(path, encoding="utf-8") as f:
                        self.assertNotEqual(contract.errors(folder, json.load(f), family), [], path)

    def test_every_power_schema_has_examples_and_its_id(self):
        schemas = os.path.join(contract.CONTRACTS, "power-v1", "schemas")
        for name in sorted(os.listdir(schemas)):
            s = contract.schema(name[: -len(".schema.json")], "power-v1")
            self.assertEqual(s["$id"], contract.BASE + "power-v1/" + name)
            if name != "common.schema.json":
                self.assertTrue(_examples(name[: -len(".schema.json")], "power-v1"), name)

    def test_a_field_nobody_wrote_down_is_refused_by_name(self):
        with open(os.path.join(contract.EXAMPLES, "meta", "box-with-sysop.json"), encoding="utf-8") as f:
            meta = json.load(f)
        meta["uptime_s"] = 3
        self.assertEqual(contract.errors("meta", meta), ["$: uptime_s is not a field of the contract"])


if __name__ == "__main__":
    unittest.main()
