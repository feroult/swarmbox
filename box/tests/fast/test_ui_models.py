"""Settings › Local models in the Web Studio (public/app/settings-models.js): a failure reads as one sentence, what happened and what to
do next, with the service's own words as its detail: never the `swarmbox-models: ` prefix or a Python exception's class name, an
error code the catalogue knows keeps its own sentence, and a failure with no words says so.

Real program: the module under node, with a stub document (a Proxy that answers anything) and a stub localStorage. The words
themselves are checked by tests/fast/test_ui_i18n.py. Run with: python3 -W error tests/fast/test_ui_models.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT  # noqa: E402

MODELS_JS = "file://" + os.path.join(ROOT, "container", "web", "herdr", "public", "app", "settings-models.js")

STUB = r"""
const any = () => new Proxy(function () {}, { get: (t, k) => (k === Symbol.toPrimitive ? () => '' : any()), apply: () => any(), construct: () => any() });
globalThis.document = any();
globalThis.window = globalThis;
globalThis.localStorage = { getItem: () => null, setItem() {} };
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class FailureSentence(unittest.TestCase):
    def test_says_what_failed_and_what_to_do_never_a_raw_exception(self):
        body = """
const M = await import(%s);
const raw = { error: 'engine_update_failed', message: 'swarmbox-models: update failed: Traceback (most recent call last) ValueError: no asset for this GPU.' };
console.log(JSON.stringify({
  raw: M.failText('settings.models_engine_update_failed', raw, { engine: 'llama.cpp' }),
  known: M.failText('settings.models_download_failed_detail', { error: 'models_not_installed', message: 'the local-models addon is not installed' }),
  empty: M.failText('settings.models_unload_failed', {}),
}));
""" % json.dumps(MODELS_JS)
        r = subprocess.run(["node", "--input-type=module", "-e", STUB + body], capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        out = json.loads(r.stdout)
        self.assertEqual(out["raw"], "llama.cpp could not be updated: no asset for this GPU. The engine in use did not change; try again later.")
        self.assertEqual(out["known"], "The local-models addon is not installed.")
        self.assertTrue(out["empty"].startswith("The model could not be unloaded: no reason given. Try again"), out["empty"])


if __name__ == "__main__":
    unittest.main()
