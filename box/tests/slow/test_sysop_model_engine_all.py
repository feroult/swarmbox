"""Every goal of fast/test_sysop_model.py on the real core and the real Chat engine (fast/test_sysop_model_engine.py plays two of them): what the fake
core says there is what the real one does. Needs node only.
Run with: python3 -W error tests/slow/test_sysop_model_engine_all.py"""
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, "..", "fast"), os.path.join(HERE, "..", "support")]
import clean_env  # noqa: E402,F401
import test_sysop_model  # noqa: E402
import test_sysop_model_engine  # noqa: E402


@unittest.skipUnless(test_sysop_model_engine.NODE, "needs node")
class AllOnTheEngine(test_sysop_model_engine.Engine, test_sysop_model.Scenarios, unittest.TestCase):
    pass


if __name__ == "__main__":
    unittest.main()
