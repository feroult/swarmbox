"""The model of the Sysop on the real core and the real Chat engine, with a fake Claude Code shut in for true: the goals of test_sysop_model.py. What only the
real ones can show is in test_sysop_model_falls.py.
Run with: python3 -W error tests/fast/test_sysop_model_engine.py"""
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "support")]
from sysop_world import NODE, RealWorld  # noqa: E402
from test_sysop_model import Scenarios  # noqa: E402


@unittest.skipUnless(NODE, "node not on PATH")
class OnTheEngine(Scenarios, unittest.TestCase):
    make = RealWorld


if __name__ == "__main__":
    unittest.main()
