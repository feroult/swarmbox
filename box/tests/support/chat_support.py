"""The chat engine as a process, with the fake agent of tests/support/chat, for the tests of what uses it. No model, no network."""
import os
import shutil
import subprocess
import tempfile

from helpers import ROOT

SERVE = os.path.join(ROOT, "tests", "support", "chat", "serve.mjs")


def chat_world(case, **extra):
    """(folder, env) of a running engine: its run folder is <folder>/run, its agent is `demo`, its work folder <folder>/work."""
    tmp = tempfile.mkdtemp(prefix="sbc-", dir="/tmp")      # short: a unix socket's path has at most 107 bytes
    case.addCleanup(shutil.rmtree, tmp, True)
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LANG": "C.UTF-8", "WORLD": tmp, "HOME": tmp + "/home", "SB_RUN_DIR": tmp + "/run",
           "XDG_STATE_HOME": tmp + "/state", "XDG_DATA_HOME": tmp + "/data", "XDG_CONFIG_HOME": tmp + "/config",
           "SWARMBOX_TEST_IMAGE_ADDONS": tmp + "/addons", "SWARMBOX_TEST_USER_ADDONS": tmp + "/none", "SWARMBOX_TEST_IMAGE_STATE": tmp + "/opt",
           "SWARMBOX_TEST_CHAT_TERM_MS": "50", "SWARMBOX_TEST_CHAT_KILL_MS": "1000", **extra}
    p = subprocess.Popen(["node", SERVE], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, universal_newlines=True)

    def end():
        p.stdin.close()
        try:
            p.wait(10)
        except subprocess.TimeoutExpired:
            p.kill()
            p.wait()
        p.stdout.close()
    case.addCleanup(end)
    case.assertEqual(p.stdout.readline().strip(), "ready")
    return tmp, env
