"""The box's reading of the contracts agrees with the contracts themselves: every example of every family of contracts/ is valid,
every example under invalid/ is refused.
The gateway's tests use the same validator on what the gateway answers."""
import json
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import clean_env  # noqa: E402,F401
import contract  # noqa: E402


def _examples(folder, family):
    path = os.path.join(contract.examples_dir(family), folder)
    return sorted(os.path.join(path, f) for f in os.listdir(path) if f.endswith(".json")) if os.path.isdir(path) else []


class ContractTests(unittest.TestCase):
    def test_every_example_is_valid_and_every_invalid_one_refused(self):
        for family, one in (("box-v1", "event"), ("bots-v1", "event"), ("gateway-v1", "device"), ("voice-v1", "transcription"), ("power-v1", "state")):
            folders = sorted(os.listdir(contract.examples_dir(family)))
            self.assertIn(one, folders)
            for folder in folders:
                for path in _examples(folder, family):
                    with open(path, encoding="utf-8") as f:
                        self.assertEqual(contract.errors(folder, json.load(f), family), [], path)
                for path in _examples(os.path.join(folder, "invalid"), family):
                    with open(path, encoding="utf-8") as f:
                        self.assertNotEqual(contract.errors(folder, json.load(f), family), [], path)

    def test_every_schema_has_examples_and_its_id(self):
        for family in ("box-v1", "bots-v1", "gateway-v1", "voice-v1", "power-v1"):
            for name in sorted(os.listdir(os.path.join(contract.CONTRACTS, family, "schemas"))):
                s = contract.schema(name[: -len(".schema.json")], family)
                self.assertEqual(s["$id"], contract.BASE + family + "/" + name)
                if name != "common.schema.json":
                    self.assertTrue(_examples(name[: -len(".schema.json")], family), name)

    def test_what_two_contracts_share_is_the_same_word_for_word(self):
        box = contract.schema("common", "box-v1")["$defs"]
        for other in ("bots-v1", "gateway-v1", "voice-v1"):
            theirs = contract.schema("common", other)["$defs"]
            shared = sorted(set(box) & set(theirs))
            self.assertIn("request_id", shared)
            self.assertEqual({k: theirs[k] for k in shared}, {k: box[k] for k in shared})

    def test_a_field_nobody_wrote_down_is_refused_by_name(self):
        with open(_examples("hello", "box-v1")[0], encoding="utf-8") as f:
            hello = json.load(f)
        hello["uptime_s"] = 3
        self.assertEqual(contract.errors("hello", hello, "box-v1"), ["$: uptime_s is not a field of the contract"])


if __name__ == "__main__":
    unittest.main()
