"""The language the sysop writes to agents in: swarmbox_sysop/language.py, from the settings of the box, at each goal.

Run with: python3 -W error tests/fast/test_agent_language.py
"""
import os
import shutil
import sys
import tempfile
import types
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from settings_file import choose  # noqa: E402
import sysop_support  # noqa: E402,F401  (puts the sysop package on sys.path)

from swarmbox_sysop import language, paths, service  # noqa: E402


class SysopLanguage(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp(prefix="swarmbox-test-lang.")
        self.addCleanup(shutil.rmtree, self.home, True)
        self.env = {"HOME": self.home, "XDG_CONFIG_HOME": os.path.join(self.home, "config"),
                    "SB_STATE_DIR": os.path.join(self.home, "state"), "SB_RUN_DIR": os.path.join(self.home, "run")}

    def test_the_agents_choice_wins_then_the_interface_s_then_the_language_seen(self):
        self.assertIsNone(language.resolve(self.env))
        for chosen, want in (({"language.seen": "pt-BR"}, "pt-BR"), ({"language.people": "en-US"}, "en-US"), ({"language.agents": "pt-BR"}, "pt-BR")):
            choose(self.env, chosen)
            self.assertEqual(language.resolve(self.env), want)
        for bad in ("{", "[]", '{"values": 3}'):
            with open(language.path(self.env), "w") as f:
                f.write(bad)
            self.assertIsNone(language.resolve(self.env), bad)

    def test_each_goal_starts_with_the_box_s_language(self):
        host = types.SimpleNamespace(paths=paths.Paths(self.env).make())
        self.assertNotIn("[language of this box", service.Service.memory_block(host))
        choose(self.env, {"language.agents": "pt-BR"})
        self.assertIn("[language of this box: Brazilian Portuguese (pt-BR).", service.Service.memory_block(host))


if __name__ == "__main__":
    unittest.main()
