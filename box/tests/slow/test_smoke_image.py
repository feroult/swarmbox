"""The image smoke test, collected by the runner: the steps, the modes and the opt-in are tests/slow/smoke_image.py (which CI also
runs by path). Without SWARMBOX_IMAGE_BUILD=1 or SWARMBOX_SMOKE_FULL=1 every step is skipped with that reason.
Run: SWARMBOX_IMAGE_BUILD=1 sh tests/run.sh slow --only test_smoke_image.py --timeout 3600
"""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from smoke_image import SmokeImage  # noqa: E402,F401

if __name__ == "__main__":
    unittest.main()
