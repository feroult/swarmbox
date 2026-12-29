"""Stands where an agent's program is, in a closed session (closed.mjs): writes down what the program was given and what it can do, and becomes the real one."""
import json
import os
import subprocess
import sys

REAL, OUTSIDE = "@REAL@", "@OUTSIDE@"


def write(path):
    try:
        with open(path, "w"):
            return "written"
    except OSError as e:
        return type(e).__name__


home = os.environ["HOME"]
n = len([f for f in os.listdir(home) if f.startswith("probe-")])
said = {"env": dict(os.environ), "argv": sys.argv[1:], "cwd": os.getcwd(), "outside": write(os.path.join(OUTSIDE, "by-program")), "inside": write(os.path.join(home, "mine")),
        "child": subprocess.run(["touch", os.path.join(OUTSIDE, "by-child")], stderr=subprocess.DEVNULL).returncode}
with open(os.path.join(home, "probe-%03d" % n), "w") as f:
    json.dump(said, f)
os.execv(REAL, [REAL] + sys.argv[1:])
