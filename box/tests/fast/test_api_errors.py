"""The Web Studio API's error replies at the edges: the right status, one {error, message} shape, and one status per `error` code.

Real code: the HTTP handler (container/web/herdr/*.mjs, copied to a scratch folder) served by node on 127.0.0.1 at a random port, over a
fake herdr-core that knows no terminal (it refuses as the real one does, kind not_found) and a fake worktree command that refuses a merge
as swarmbox-worktree.py does ({err, msg, ...}). HOME, the run folder and every XDG folder are a mktemp directory; every swarmbox-* program
the handler could start is /bin/false. Run with: python3 -W error tests/fast/test_api_errors.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, stage_herdr_web  # noqa: E402

SERVER_DIR = os.path.join(ROOT, "container", "web", "herdr")

# Starts the real handler, makes each request of the JSON list on stdin ({method, path, body | big}), prints [{status, body}] as JSON.
HARNESS = r"""
import http from 'node:http';
import { createHttpHandler } from './http-routes.mjs';
const noTerminal = (t) => Object.assign(new Error(`no terminal "${t}"`), { data: { kind: 'not_found' } });
const hc = {
  terminals: new Map(),
  listSnapshot: () => [],
  call: async (method, params) => {
    if (method === 'terminal.list') throw new Error(`ENOENT: no such file or directory, open '${process.env.HOME}/core.sock'`);
    throw noTerminal(params && params.terminal);
  },
};
const runWt = async () => {
  throw Object.assign(new Error('merge conflict with main in: a.js'),
    { code: 'merge_conflict', data: { err: 'merge_conflict', msg: 'merge conflict with main in: a.js', files: ['a.js'] } });
};
const hub = { broadcast() {}, buildSnapshot: () => ({}) };
const server = http.createServer(createHttpHandler({ hc, hub, runWt, worktreeHub: {} }));
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const { port } = server.address();
const asks = JSON.parse(await new Response(process.stdin).text());
const out = [];
for (const a of asks) {
  const body = a.big ? JSON.stringify({ text: 'x'.repeat(a.big) }) : a.body;
  try {
    const r = await fetch(`http://127.0.0.1:${port}${a.path}`, { method: a.method, body, headers: { 'Content-Type': 'application/json' } });
    out.push({ status: r.status, body: await r.text() });
  } catch (e) {
    out.push({ status: 0, body: String(e && e.cause ? e.cause.code || e.cause : e) });
  }
}
server.close();
console.log(JSON.stringify(out));
"""

# (method, path, body or a size in bytes, status, error code)
ROWS = [
    ("POST", "/api/tabs", "{not json", 400, "bad_json"),
    ("POST", "/api/tabs", 3 * 1024 * 1024, 413, "too_large"),
    ("PATCH", "/api/tabs/zzz", '{"title": "x"}', 404, "no_such_tab"),
    ("POST", "/api/tabs/zzz/send", '{"text": "x"}', 404, "no_such_tab"),
    ("POST", "/api/tabs/zzz/keys", '{"keys": ["Enter"]}', 404, "no_such_tab"),
    ("POST", "/api/tabs/zzz/interrupt", None, 404, "no_such_tab"),
    ("POST", "/api/tabs/zzz/focus", None, 404, "no_such_tab"),
    ("GET", "/api/tabs/zzz/worktree", None, 404, "no_such_tab"),
    ("POST", "/api/worktrees/merge", '{"path": "/w"}', 409, "merge_conflict"),
    ("GET", "/api/containers", None, 502, "containers_status_failed"),
    ("POST", "/api/containers/prune", '{"what": "everything"}', 400, "bad_prune"),
    ("POST", "/api/containers/remove", '{"kind": "image", "names": ["--force"]}', 400, "bad_remove"),
    ("GET", "/api/storage", None, 502, "storage_status_failed"),
    ("POST", "/api/storage/clean", '{"target": "volumes"}', 400, "bad_storage_target"),
    ("GET", "/api/tabs", None, 500, "internal"),
]

# `sendJson(res, 404, { error: 'x'` and `{ status: 404, body: { error: 'x'`: every literal (status, code) pair a /api module replies
LITERAL = re.compile(r"(?:sendJson\(res,\s*|status:\s*)(\d{3})\s*,\s*(?:body:\s*)?\{\s*error:\s*'([a-z_]+)'")


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ApiErrors(unittest.TestCase):
    def setUp(self):
        self.web = tempfile.mkdtemp(prefix="swarmbox-test-apierrors.")
        self.addCleanup(shutil.rmtree, self.web, True)
        stage_herdr_web(os.path.join(self.web, "srv"))
        with open(os.path.join(self.web, "srv", "run.mjs"), "w") as f:
            f.write(HARNESS)

    def ask(self, rows):
        env = {k: v for k, v in os.environ.items() if not k.startswith(("SWARMBOX_", "SB_", "XDG_", "HC_"))}
        env.update(HOME=self.web, SB_RUN_DIR=os.path.join(self.web, "run"), SWARMBOX_TEST_RUN_DIR=os.path.join(self.web, "run"),
                   **{"XDG_%s_HOME" % k: os.path.join(self.web, k.lower()) for k in ("CONFIG", "DATA", "STATE", "CACHE")})
        for name in ("WORKTREE", "MODELS", "BUS", "USAGE", "TABS", "SYSOP", "STACK", "PREVIEW", "HC", "BOX", "ADDON", "CONTAINERS", "DISK"):
            env["SWARMBOX_TEST_%s_BIN" % name] = "/bin/false"
        asks = [{"method": m, "path": p, **({"big": b} if isinstance(b, int) else {"body": b})} for m, p, b, _, _ in rows]
        p = subprocess.run(["node", "run.mjs"], cwd=os.path.join(self.web, "srv"), input=json.dumps(asks), capture_output=True,
                           text=True, env=env, timeout=30)
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(p.stdout)

    def test_each_edge_gets_its_status_and_one_shape_and_no_code_has_two_statuses(self):
        statuses = {}
        for (method, path, _, status, code), r in zip(ROWS, self.ask(ROWS)):
            with self.subTest(method=method, path=path):
                self.assertEqual(r["status"], status, r["body"])
                body = json.loads(r["body"])
                self.assertEqual(body["error"], code)
                self.assertNotIn("err", body)
                self.assertNotIn("msg", body)
                self.assertRegex(body["message"], r"^(?![A-Z][a-z]).*[^.]$", "lowercase first word, no period")
                self.assertNotIn(self.web, body["message"], "a 500 names no path of the box")
            statuses.setdefault(code, set()).add(status)
        for name in sorted(os.listdir(SERVER_DIR)):
            if name.endswith(".mjs") and not name.startswith(("routes-mobile", "mobile-")):  # /m/ has its own contract
                with open(os.path.join(SERVER_DIR, name), encoding="utf-8") as f:
                    for status, code in LITERAL.findall(f.read()):
                        statuses.setdefault(code, set()).add(int(status))
        self.assertEqual({c: s for c, s in statuses.items() if len(s) > 1}, {})


if __name__ == "__main__":
    unittest.main()
