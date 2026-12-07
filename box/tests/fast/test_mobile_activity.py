"""The sysop's activity on the mobile API (contracts/m-v1 1.14, capability sysop.activity; 04-contracts §4.11) through the real
gateway, over the sysop's own files and a fake swarmbox-sysop: events as the Studio's Events tab shows them (filtered by repo and
since), automations with pause, resume and cancel, notes with delete; the confirms the box enforces, the refusals, the audit, and the
Studio's routes running the same commands. Every /m/v1 answer is validated against the schemas.

Run: python3 tests/fast/test_mobile_activity.py
"""
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import contract  # noqa: E402
import test_mobile_admin as admin  # noqa: E402  (its gateway harness: pairing, signing, answers printed for the schemas)
from helpers import ROOT, stage_herdr_web  # noqa: E402

FAKE_SYSOP = r"""#!/bin/sh
echo "sysop $*" >> "$FAKE_LOG"
[ "$1 $2" = "automation resume" ] && { echo "a2 cannot resume now" >&2; exit 1; }
exit 0
"""

ACTIVITY = admin.COMMON + r"""
import { mobileSysopEvent } from './mobile-activity.mjs';
try {
  const meta = answer(await req('GET', '/m/v1/meta'), 200, 'meta');
  assert.ok(meta.capabilities.includes('sysop.activity'));
  const phone = await makeDevice();

  // ---- events: newest last; a digest's started folds into its end, session records stay out, a line without a kind is skipped
  const all = answer(await cmd(phone, 'GET', '/m/v1/sysop/events', undefined, { stepUp: false }), 200, 'sysop-event-list');
  assert.deepEqual(all.events.map((e) => [e.kind, e.phase]),
    [['autoname', null], ['autocontext', 'started'], ['autocontext', 'made'], ['automation', 'fired'], ['notify', null], ['other', null]]);
  assert.equal(all.truncated, false);
  const [rename, , made, fired, notify] = all.events;
  assert.equal(rename.text, 'zsh → Auth tests');
  assert.equal(rename.agent_id, 't3');
  assert.equal(made.took_ms, 18400);
  assert.equal(fired.automation_id, 'a1');
  assert.equal(notify.level, 'ok', 'info is ok on the wire');
  const shop = answer(await req('GET', '/m/v1/sysop/events?repo=shop-api', { headers: phone.auth }), 200, 'sysop-event-list');
  assert.deepEqual(shop.events.map((e) => [e.kind, e.repo]), [['autocontext', 'shop-api'], ['automation', 'shop-api']]);
  const late = answer(await req('GET', `/m/v1/sysop/events?since=${encodeURIComponent(fired.ts)}`, { headers: phone.auth }), 200, 'sysop-event-list');
  assert.deepEqual(late.events.map((e) => e.kind), ['notify', 'other']);
  assert.equal(code(await req('GET', '/m/v1/sysop/events?since=yesterday', { headers: phone.auth })), 'bad_request');
  assert.equal((await req('GET', '/m/v1/sysop/events')).status, 401);
  // a rename names only its tab: the repo is the agent's, when the box shows it
  assert.equal(mobileSysopEvent({ id: 'e', kind: 'autoname', ts: 1, tab: 't3', repo: '', old_title: '', new_title: 'X', text: '' },
    new Map([['t3', 'web']])).repo, 'web');

  // ---- automations: active, then paused, then just ended; one that ended long ago is gone
  const autos = answer(await req('GET', '/m/v1/sysop/automations', { headers: phone.auth }), 200, 'automation-list').automations;
  assert.deepEqual(autos.map((a) => [a.id, a.state]), [['a1', 'active'], ['a2', 'paused'], ['a3', 'ended']]);
  assert.equal(autos[1].agent_id, 't3');
  // 1.17: a name, what it does, who paused it, its run limit and failed runs; each absent when it has none
  assert.deepEqual([autos[0].name, autos[0].about, autos[0].max_runs, autos[0].failed_runs], ['Tests', 'Runs the tests each morning', 6, 2]);
  assert.equal(autos[1].paused_by, 'brain');
  assert.ok(!('name' in autos[1]) && !('paused_by' in autos[0]) && !('max_runs' in autos[1]) && !('failed_runs' in autos[1]));
  assert.equal(autos[0].next_at !== null && autos[1].next_at === null, true, 'only an active one has a next run');

  // ---- automation writes: the confirm is the box's, not only the app's
  const before = fakeLog();
  assert.equal(code(await cmd(phone, 'POST', '/m/v1/sysop/automations/a1', { action: 'cancel' }, { stepUp: false })), 'confirm_required');
  assert.equal(code(await cmd(phone, 'POST', '/m/v1/sysop/automations/a1', { action: 'cancel', confirm: false }, { stepUp: false })), 'confirm_required');
  assert.equal(code(await cmd(phone, 'POST', '/m/v1/sysop/automations/a1', { action: 'stop' }, { stepUp: false })), 'bad_body');
  assert.equal(code(await cmd(phone, 'POST', '/m/v1/sysop/automations/a3', { action: 'pause' }, { stepUp: false })), 'no_such_automation');
  assert.equal(code(await cmd(phone, 'POST', '/m/v1/sysop/automations/a99', { action: 'pause' }, { stepUp: false })), 'no_such_automation');
  assert.equal(code(await cmd(phone, 'POST', '/m/v1/sysop/automations/a1', { action: 'pause' }, { unsigned: true })), 'bad_signature');
  assert.equal(fakeLog(), before, 'a refused write runs nothing');
  answer(await cmd(phone, 'POST', '/m/v1/sysop/automations/a1', { action: 'pause' }, { stepUp: false }), 200, 'ack');
  answer(await cmd(phone, 'POST', '/m/v1/sysop/automations/a1', { action: 'cancel', confirm: true }, { stepUp: false }), 200, 'ack');
  assert.ok(fakeLog().includes('sysop automation pause --by phone a1') && fakeLog().includes('sysop automation cancel --by phone a1'),
    'the phone\'s cancel is said as from the phone in Events');
  // 1.17: the Studio's Undo, also for an automation no longer listed (the sysop says whether it can still be restored)
  answer(await cmd(phone, 'POST', '/m/v1/sysop/automations/a3', { action: 'restore' }, { stepUp: false }), 200, 'ack');
  assert.ok(fakeLog().includes('sysop automation restore --by phone a3'));
  assert.equal(code(await cmd(phone, 'POST', '/m/v1/sysop/automations/a2', { action: 'resume' }, { stepUp: false })), 'automation_failed');
  assert.deepEqual(audited('mobile.sysop.automation').map((e) => e.action), ['pause', 'cancel', 'restore', 'resume']);

  // ---- notes: by name, delete with confirm
  const notes = answer(await req('GET', '/m/v1/sysop/notes', { headers: phone.auth }), 200, 'sysop-note-list').notes;
  assert.deepEqual(notes.map((n) => n.name), ['deploy', 'style']);
  assert.equal(notes[0].preview, 'push to main after tests / tag releases');
  assert.equal(code(await cmd(phone, 'DELETE', '/m/v1/sysop/notes/deploy', undefined, { stepUp: false })), 'confirm_required');
  assert.equal(code(await cmd(phone, 'DELETE', '/m/v1/sysop/notes/deploy', { confirm: true, all: true }, { stepUp: false })), 'bad_body');
  assert.equal(code(await cmd(phone, 'DELETE', '/m/v1/sysop/notes/nope', { confirm: true }, { stepUp: false })), 'no_such_note');
  assert.ok(!fakeLog().includes('notes rm'));
  answer(await cmd(phone, 'DELETE', '/m/v1/sysop/notes/deploy', { confirm: true }, { stepUp: false }), 200, 'ack');
  assert.ok(fakeLog().includes('sysop notes rm deploy'));
  assert.equal(audited('mobile.sysop.note.delete').length, 1);

  // ---- the Studio's routes run the same commands
  const studio = await req('POST', '/api/sysop/automation', { body: { id: 'a2', action: 'pause' } });
  assert.equal(studio.status, 200, studio.text);
  assert.ok(fakeLog().includes('sysop automation pause a2'));
  assert.equal((await req('POST', '/api/sysop/automation', { body: { id: 'a3', action: 'restore' } })).status, 200, 'the Studio\'s Undo');
  assert.ok(fakeLog().includes('sysop automation restore a3'));
  assert.equal((await req('POST', '/api/sysop/note', { body: { name: 'style', action: 'delete' } })).status, 200);
  assert.ok(fakeLog().includes('sysop notes rm style'));
  console.log('MOBILE_ACTIVITY_OK');
} finally {
  mobile.stop();
  gw.server.close();
  gw.hub?.stop?.();
}
"""


@unittest.skipUnless(shutil.which("node") and admin.MODULES, "needs node and the ws module")
class MobileActivityTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-mobile-activity-")
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def seed(self, sysop):
        now = time.time()
        os.makedirs(os.path.join(sysop, "notes"))
        with open(os.path.join(sysop, "notes", "deploy.md"), "w", encoding="utf-8") as f:
            f.write("- push to main after tests\n- tag releases\n")
        with open(os.path.join(sysop, "notes", "style.md"), "w", encoding="utf-8") as f:
            f.write("short commits\n")
        with open(os.path.join(sysop, "notes", "Not A Note.md"), "w", encoding="utf-8") as f:
            f.write("ignored\n")
        items = [
            {"id": "a1", "kind": "schedule", "state": "active", "desc": "every day at 9:00", "prompt": "run the tests", "runs": 3,
             "next": now + 3600, "last": now - 600, "name": "Tests", "about": "Runs the tests each morning", "max_runs": 6,
             "failed_runs": 2, "paused_by": "user"},
            {"id": "a2", "kind": "trigger", "state": "paused", "desc": "when t3 is done", "prompt": "review it", "tab": "t3",
             "next": now + 60, "paused_by": "brain"},
            {"id": "a3", "kind": "schedule", "state": "ended", "desc": "once", "prompt": "x", "ended": now - 60, "why": "ran out"},
            {"id": "a4", "kind": "schedule", "state": "ended", "desc": "old", "prompt": "y", "ended": now - 8 * 3600},
        ]
        with open(os.path.join(sysop, "automations.json"), "w", encoding="utf-8") as f:
            json.dump({"items": items}, f)
        ctx = {"repo": "shop-api", "key": "k1", "commit": "abc"}
        events = [
            {"id": "ev1", "kind": "autoname", "ts": now - 500, "tab": "t3", "old_title": "zsh", "new_title": "Auth tests"},
            {"id": "ev2", "kind": "autocontext", "ts": now - 400, "phase": "started", "key": "k0", "commit": "c0", "repo": "web"},
            {"id": "ev3", "kind": "autocontext", "ts": now - 390, "phase": "started", **ctx},
            {"id": "ev4", "kind": "autocontext", "ts": now - 380, "phase": "made", "took": 18.4, **ctx},
            {"id": "ev5", "kind": "autocontext", "ts": now - 370, "phase": "session", **ctx},
            {"id": "ev6", "kind": "automation", "ts": now - 300, "phase": "fired", "auto": "a1", "text": "every day at 9:00",
             "repo": "shop-api"},
            {"id": "ev7", "kind": "notify", "ts": now - 200, "text": "Tests passed", "level": "info"},
            {"ts": now - 150, "text": "no kind"},
            {"id": "ev8", "kind": "future-kind", "ts": now - 100, "text": "something new"},
        ]
        with open(os.path.join(sysop, "system_events.jsonl"), "w", encoding="utf-8") as f:
            f.write("".join(json.dumps(e) + "\n" for e in events))
            f.write("not json\n")

    def test_sysop_activity(self):
        home = os.path.join(self.tmp, "home")
        data = os.path.join(home, ".local", "share", "swarmbox", "addons")
        os.makedirs(os.path.join(data, "claude", "self"))
        open(os.path.join(data, "claude", "self", ".swarmbox-env"), "w").close()
        self.seed(os.path.join(home, ".local", "state", "swarmbox", "sysop"))
        web = os.path.join(self.tmp, "web")
        stage_herdr_web(web)
        os.symlink(admin.MODULES[0], os.path.join(web, "node_modules"))
        with open(os.path.join(web, "run.mjs"), "w", encoding="utf-8") as f:
            f.write(ACTIVITY)
        fake = os.path.join(self.tmp, "fake-sysop")
        with open(fake, "w", encoding="utf-8") as f:
            f.write(FAKE_SYSOP)
        os.chmod(fake, stat.S_IRWXU)
        addons = os.path.join(ROOT, "container", "addons")
        env = {
            **os.environ,
            "HOME": home,
            "XDG_CONFIG_HOME": os.path.join(home, ".config"),
            "XDG_DATA_HOME": os.path.join(home, ".local", "share"),
            "XDG_STATE_HOME": os.path.join(home, ".local", "state"),
            "SB_RUN_DIR": os.path.join(self.tmp, "run"),
            "SWARMBOX_IMAGE_ADDONS_DIR": addons,
            "SWARMBOX_TEST_IMAGE_ADDONS": addons,
            "SWARMBOX_TEST_USER_ADDONS": os.path.join(self.tmp, "no-user-addons"),
            "SWARMBOX_TEST_SYSOP_BIN": fake,
            "FAKE_LOG": os.path.join(self.tmp, "fake.log"),
            "SWARMBOX_AGENT": "claude",
            "SWARMBOX_WITH": "",
        }
        for k in [k for k in env if k.startswith("SWARMBOX_SYSOP_")]:
            del env[k]
        p = subprocess.run(["node", "--preserve-symlinks", "run.mjs"], cwd=web, env=env, capture_output=True, text=True, timeout=90)
        self.assertEqual(p.returncode, 0, "stdout:\n%s\nstderr:\n%s" % (p.stdout[-6000:], p.stderr[-6000:]))
        self.assertIn("MOBILE_ACTIVITY_OK", p.stdout)
        answers = [line.split(" ", 2) for line in p.stdout.splitlines() if line.startswith("RESP ")]
        for _, name, body in answers:
            self.assertEqual(contract.errors(name, json.loads(body)), [], f"{name}: {body}")
        self.assertTrue({"sysop-event-list", "automation-list", "sysop-note-list", "ack"} <= {a[1] for a in answers})


if __name__ == "__main__":
    unittest.main()
