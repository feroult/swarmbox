"""A phone that pairs again with the key the box already has is the device it already is (no duplicate toward the cap), and
a revoked phone's events socket is closed with 4403 within about a second, not at the next heartbeat.

The real createGateway() on 127.0.0.1:0 with a fake HerdrClient, the image's `ws` module, the real heartbeat (25 s), a
hermetic HOME and the real swarmbox-mobile to unpair.

Run: python3 tests/fast/test_mobile_auth.py
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, stage_herdr_web  # noqa: E402

CLI = os.path.join(ROOT, "container", "scripts", "swarmbox-mobile.py")
WEB = os.path.join(ROOT, "container", "web", "herdr")
MODULES = [p for p in ("/usr/local/share/swarmbox/herdr-web/node_modules", os.path.join(WEB, "node_modules"))
           if os.path.isdir(os.path.join(p, "ws"))]

HARNESS = r"""
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { EventEmitter } from 'node:events';
import WebSocket from 'ws';
import { createGateway } from './server.mjs';
import { CLOSE_REVOKED } from './mobile-events.mjs';
import { createMobileSide } from './routes-mobile.mjs';

const { subtle } = globalThis.crypto;
class FakeHc extends EventEmitter {
  constructor() { super(); this.proc = {}; }
  listSnapshot() { return []; }
  async call() { return { terminals: [] }; }
  close() {}
}
const mobile = createMobileSide({ version: '0.9.0', log: () => {} });
const gw = createGateway({ hc: new FakeHc(), mobile });
await new Promise((resolve) => gw.server.listen(0, '127.0.0.1', resolve));
const port = gw.server.address().port;

function call(method, p, body) {
  return new Promise((resolve, reject) => {
    const r = http.request({ host: '127.0.0.1', port, method, path: `/m/v1${p}`, headers: { 'Content-Type': 'application/json' } },
      (res) => {
        let text = '';
        res.on('data', (c) => { text += c; });
        res.on('end', () => resolve({ status: res.statusCode, data: JSON.parse(text) }));
      });
    r.on('error', reject);
    r.end(body === undefined ? undefined : JSON.stringify(body));
  });
}

try {
  const key = await subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const spki = Buffer.from(await subtle.exportKey('spki', key.publicKey)).toString('base64url');
  const body = { device_public_key: spki, device_name: 'Phone', platform: 'android' };
  const devicesFile = path.join(mobile.store.dir, 'devices.json');
  const paired = () => JSON.parse(fs.readFileSync(devicesFile, 'utf8')).devices.filter((d) => !d.revoked);

  // Re-pairing twice with the same key: the same device, one entry.
  const first = await call('POST', '/pair', body);
  assert.equal(first.status, 200, JSON.stringify(first.data));
  for (const again of [1, 2]) {
    const r = await call('POST', '/pair', { ...body, device_name: `Phone ${again}` });
    assert.equal(r.status, 200, JSON.stringify(r.data));
    assert.equal(r.data.device_id, first.data.device_id, 'the device it already is');
    assert.deepEqual(r.data.scopes, first.data.scopes);
  }
  assert.equal(paired().length, 1, 'no duplicate toward the cap');

  // Logged in, the socket open; revoked by the CLI (another process): closed with 4403 within about a second.
  const device = first.data.device_id;
  const c = (await call('POST', '/auth/challenge', { device_id: device })).data;
  const signature = Buffer.from(await subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key.privateKey,
    new TextEncoder().encode(`${c.nonce}.${device}.${first.data.box_id}`))).toString('base64url');
  const token = (await call('POST', '/auth/token', { device_id: device, nonce: c.nonce, signature })).data.access_token;
  const ws = new WebSocket(`ws://127.0.0.1:${port}/m/v1/events/ws`, { headers: { Authorization: `Bearer ${token}` } });
  ws.on('error', () => {});
  const closed = new Promise((resolve) => ws.on('close', (code) => resolve(code)));
  await new Promise((resolve) => ws.once('message', resolve)); // hello
  execFileSync(process.env.PYTHON, [process.env.CLI, 'revoke', device], { env: process.env, encoding: 'utf8' });
  const revokedAt = Date.now();
  assert.equal(await closed, CLOSE_REVOKED);
  const took = Date.now() - revokedAt;
  assert.ok(took < 2000, `closed ${took} ms after the revocation, not at the 25 s heartbeat`);

  // Revoked, the same key pairs anew: a new device.
  const anew = await call('POST', '/pair', body);
  assert.equal(anew.status, 200, JSON.stringify(anew.data));
  assert.notEqual(anew.data.device_id, device);
  console.log('MOBILE_AUTH_OK');
} catch (err) {
  console.error(err);
  process.exitCode = 1;
} finally {
  gw.shutdown();
  process.exit(process.exitCode || 0);
}
"""


@unittest.skipUnless(shutil.which("node") and MODULES, "needs node and the ws module (the image's herdr-web)")
class MobileAuthTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-auth-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_repairing_keeps_one_device_and_a_revoked_socket_closes_at_once(self):
        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        os.symlink(MODULES[0], os.path.join(web, "node_modules"))
        run = os.path.join(web, "run.mjs")
        with open(run, "w", encoding="utf-8") as f:
            f.write(HARNESS)
        home = os.path.join(self.tmp, "home")
        os.makedirs(home)
        env = {
            "PATH": os.environ.get("PATH", "/usr/bin:/bin"),
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SB_BUS_SOCKET": os.path.join(self.tmp, "run", "bus.sock"),
            "SWARMBOX_TEST_VOICE_PORT": "1",  # no voice service: never the live box's
            "PYTHON": sys.executable,
            "CLI": CLI,
            "SWARMBOX_IMAGE_ADDONS_DIR": os.path.join(ROOT, "container", "addons"),
        }
        p = subprocess.run(["node", "--preserve-symlinks", run], cwd=web, env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-4000:], p.stderr[-4000:]))
        self.assertIn("MOBILE_AUTH_OK", p.stdout)


if __name__ == "__main__":
    unittest.main(verbosity=2)
