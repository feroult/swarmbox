#!/usr/bin/env python3
"""Fast tests for parallel Sysop sessions (sessions.py, service.py, cli.py, sysop-store.mjs)."""
import json
import os
import stat
import subprocess
import sys
import tempfile
import threading
import time
import unittest

BOX_DIR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(BOX_DIR, "container", "addons", "sysop", "lib"))
sys.path.insert(0, os.path.join(BOX_DIR, "tests", "support"))

from swarmbox_sysop import actions, automations, cli, config, history, ipc, paths, service, sessions
import sysop_support as sup


def _wait_for(pred, timeout=5.0, step=0.02):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        if pred():
            return True
        time.sleep(step)
    return pred()


class TestSessionsRegistry(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="sb-sess-reg-")
        self.env = {"SB_RUN_DIR": os.path.join(self.tmp, "run"), "SB_STATE_DIR": os.path.join(self.tmp, "state")}
        self.pth = paths.Paths(self.env).make()

    def tearDown(self):
        import shutil
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_crud_and_private_permissions(self):
        items = sessions.list_sessions(self.pth)
        self.assertEqual([x["id"] for x in items], ["default"])

        created = sessions.create(self.pth, "Billing API", scope="repo/billing", autonomy="full-auto")
        self.assertEqual(created["id"], "billing-api")
        self.assertEqual(created["scope"], "repo/billing")
        self.assertEqual(created["autonomy"], "full-auto")
        self.assertFalse(created["archived"])

        # Private permissions on sessions dir and registry file
        sdir = sessions.session_dir(self.pth, created["id"])
        self.assertEqual(stat.S_IMODE(os.stat(sdir).st_mode), 0o700)
        self.assertEqual(stat.S_IMODE(os.stat(sessions.registry_path(self.pth)).st_mode), 0o600)

        # Update metadata
        upd = sessions.update(self.pth, created["id"], name="Billing", scope="all", autonomy=None)
        self.assertEqual(upd["name"], "Billing")
        self.assertEqual(upd["scope"], "all")
        self.assertIsNone(upd["autonomy"])

        # Archive hides from active list, keeps in include_archived
        sessions.archive(self.pth, created["id"], archived=True)
        self.assertEqual([x["id"] for x in sessions.list_sessions(self.pth)], ["default"])
        self.assertEqual([x["id"] for x in sessions.list_sessions(self.pth, include_archived=True)], ["default", "billing-api"])

        # Default cannot be archived or renamed
        with self.assertRaises(sessions.SessionError):
            sessions.archive(self.pth, "default")
        with self.assertRaises(sessions.SessionError):
            sessions.update(self.pth, "default", name="other")

    def test_archive_pauses_session_automations(self):
        s = sessions.create(self.pth, "billing")
        def _add(d):
            d["items"].append({
                "id": "a1", "kind": "schedule", "state": "active", "session": s["id"],
                "desc": "every 10m", "prompt": "check", "created": 100.0, "next": 200.0,
            })
        automations.update(self.pth, _add)
        sessions.archive(self.pth, s["id"], archived=True)
        after = automations.load(self.pth)["items"][0]
        self.assertEqual(after["state"], "paused")

    def test_clear_conversation_isolated_per_session(self):
        s = sessions.create(self.pth, "mobile")
        history.save_session_id(self.pth, "sid-default", session="default")
        history.save_session_id(self.pth, "sid-mobile", session=s["id"])
        sessions.clear_conversation(self.pth, s["id"], clock=lambda: 1234.5)
        self.assertEqual(history.session_id(self.pth, session="default"), "sid-default")
        self.assertEqual(history.session_id(self.pth, session=s["id"]), "")
        self.assertEqual(history.since(self.pth, session=s["id"]), 1234.5)


class TestParallelSessionsExecution(unittest.TestCase):
    def setUp(self):
        self.e = sup.Env()
        self.addCleanup(self.e.cleanup)
        self.bus_srv = sup.FakeBus(self.e.paths.socket)
        self.bus_srv.start()
        self.addCleanup(self.bus_srv.stop)
        self.gate_a = os.path.join(self.e.dir, "gate_a")
        self.started_a = os.path.join(self.e.dir, "started_a")
        self.started_b = os.path.join(self.e.dir, "started_b")
        # Fake brain script: if goal text contains HOLD_A, touch started_a and wait for gate_a
        self.brain_py = os.path.join(self.e.dir, "fake_brain.py")
        with open(self.brain_py, "w", encoding="utf-8") as f:
            f.write(
                "import json, os, sys, time\n"
                "text = sys.stdin.read()\n"
                "if 'HOLD_A' in text:\n"
                "    open(%r, 'w').close()\n"
                "    end = time.time() + 10\n"
                "    while time.time() < end and not os.path.exists(%r):\n"
                "        time.sleep(0.02)\n"
                "if 'RUN_B' in text:\n"
                "    open(%r, 'w').close()\n"
                "print(json.dumps({'type': 'result', 'result': 'ok:' + ('A' if 'HOLD_A' in text else 'B')}))\n"
                % (self.started_a, self.gate_a, self.started_b)
            )
        os.chmod(self.brain_py, 0o700)
        old_sb = os.environ.get("SWARMBOX_SYSOP_SANDBOX")
        os.environ["SWARMBOX_SYSOP_SANDBOX"] = "0"
        self.addCleanup(lambda: os.environ.__setitem__("SWARMBOX_SYSOP_SANDBOX", old_sb) if old_sb is not None else os.environ.pop("SWARMBOX_SYSOP_SANDBOX", None))
        cfg = self.e.cfg(brain="%s %s {mcp_config}" % (sys.executable, self.brain_py), autonomy="confirm-risky")
        self.svc = service.Service(cfg, self.e.paths, backoff=(0.02, 0.05), log=lambda m: None)
        self.thr = threading.Thread(target=self.svc.run, daemon=True)
        self.thr.start()
        self.addCleanup(self._stop_svc)
        self.assertTrue(self.svc.wait_ready(5))
        self.assertTrue(_wait_for(lambda: self.svc.bus_state == "connected", 5))

    def _stop_svc(self):
        open(self.gate_a, "w").close()
        self.svc.shutdown()
        self.thr.join(timeout=5)

    def test_two_sessions_run_in_parallel_and_stop_is_isolated(self):
        billing = sessions.create(self.e.paths, "billing", scope="repo/billing", autonomy="full-auto")
        bus = self.svc.bus

        # Start a blocking goal in `default`
        gid_a, _ = actions.publish_goal(bus, "HOLD_A in default", source="web", session="default")
        self.assertTrue(_wait_for(lambda: os.path.exists(self.started_a), 5))

        # While `default` is blocked, send a goal to `billing` — it must complete in parallel!
        gid_b, _ = actions.publish_goal(bus, "RUN_B in billing", source="web", session=billing["id"])
        self.assertTrue(_wait_for(lambda: os.path.exists(self.started_b), 5))
        self.assertTrue(_wait_for(lambda: (ipc.read_json(os.path.join(self.e.paths.goal_dir(gid_b), "state.json")) or {}).get("state") == "done", 5))

        # Verify context.json for billing received its autonomy override and scope
        ctx_b = ipc.read_json(os.path.join(self.e.paths.goal_dir(gid_b), "context.json"))
        self.assertEqual(ctx_b["session"], "billing")
        self.assertEqual(ctx_b["scope"], "repo/billing")
        self.assertEqual(ctx_b["autonomy"], "full-auto")

        # Verify default is STILL running while billing finished
        st_a = ipc.read_json(os.path.join(self.e.paths.goal_dir(gid_a), "state.json"))
        self.assertEqual(st_a["state"], "running")

        # Stop only `billing` (no-op since idle) must NOT stop `default`
        res = actions.stop(self.e.paths, session="billing", wait=2.0)
        self.assertTrue(res.ok)
        time.sleep(0.1)
        st_a2 = ipc.read_json(os.path.join(self.e.paths.goal_dir(gid_a), "state.json"))
        self.assertEqual(st_a2["state"], "running")

        # Release gate_a and verify default completes
        open(self.gate_a, "w").close()
        self.assertTrue(_wait_for(lambda: (ipc.read_json(os.path.join(self.e.paths.goal_dir(gid_a), "state.json")) or {}).get("state") == "done", 5))

        # Verify archived session rejects new goals
        sessions.archive(self.e.paths, "billing", archived=True)
        gid_c, _ = actions.publish_goal(bus, "after archive", source="web", session="billing")
        self.assertTrue(_wait_for(lambda: (ipc.read_json(os.path.join(self.e.paths.goal_dir(gid_c), "state.json")) or {}).get("state") == "failed", 5))
        st_c = ipc.read_json(os.path.join(self.e.paths.goal_dir(gid_c), "state.json"))
        self.assertIn("archived", st_c["error"])


class TestHerdrSysopSessionsSnapshot(unittest.TestCase):
    def test_sysop_store_returns_isolated_sessions(self):
        tmp = tempfile.mkdtemp(prefix="sb-herdr-sess-")
        self.addCleanup(lambda: __import__("shutil").rmtree(tmp, ignore_errors=True))
        run_dir = os.path.join(tmp, "run")
        xdg_state = os.path.join(tmp, "xdg_state")
        pth = paths.Paths({"SB_RUN_DIR": run_dir, "XDG_STATE_HOME": xdg_state}).make()
        sessions.create(pth, "billing", scope="repo/billing", autonomy="full-auto")

        # Write fake live status.json pointing to our own PID
        ipc.write_json(pth.status, {
            "pid": os.getpid(), "version": "1.0.0", "started": time.time(), "updated": time.time(),
            "bus": "connected", "current": None, "queue": [],
            "sessions": {
                "default": {"current": None, "queue": [], "busy": False, "sleeping": False},
                "billing": {"current": None, "queue": [], "busy": False, "sleeping": True},
            },
            "settings": {"autonomy": "confirm-risky"},
        })
        now = time.time()
        for gid, sess, text in (("g1", "default", "hello general"), ("g2", "billing", "check webhooks")):
            gdir = paths.private_dir(pth.goal_dir(gid))
            ipc.write_json(os.path.join(gdir, "state.json"), {
                "id": gid, "source": "web", "session": sess, "text": text, "state": "done",
                "created": now - 5, "started": now - 4, "ended": now - 1, "summary": "done " + sess,
                "say": [], "calls": [],
            })

        store = os.path.join(BOX_DIR, "container", "web", "herdr", "sysop-store.mjs")
        script = (
            "import { readSysopSnapshot } from %r;\n"
            "const snap = readSysopSnapshot([]);\n"
            "console.log(JSON.stringify(snap));\n"
        ) % ("file://" + store)
        env = dict(os.environ, SB_RUN_DIR=run_dir, XDG_STATE_HOME=xdg_state)
        out = subprocess.check_output(["node", "--input-type=module", "-e", script], env=env, text=True)
        snap = json.loads(out)
        self.assertTrue(snap["up"])
        self.assertEqual([s["id"] for s in snap["sessions"]], ["default", "billing"])
        by_id = {s["id"]: s for s in snap["sessions"]}
        self.assertNotIn("turns", by_id["default"])     # its turns are the top-level ones, sent once
        self.assertEqual([t["prompt"] for t in by_id["billing"]["turns"]], ["check webhooks"])
        self.assertTrue(by_id["billing"]["sleeping"])
        self.assertEqual(by_id["billing"]["scope"], "repo/billing")
        self.assertEqual(by_id["billing"]["autonomy"], "full-auto")
        # The default session's turns are the top-level ones
        self.assertEqual([t["prompt"] for t in snap["turns"]], ["hello general"])

    def test_turns_keep_the_order_they_were_sent_a_queued_goal_stays_above_a_later_timer_run(self):
        tmp = tempfile.mkdtemp(prefix="sb-herdr-order-")
        self.addCleanup(lambda: __import__("shutil").rmtree(tmp, ignore_errors=True))
        run_dir, xdg_state = os.path.join(tmp, "run"), os.path.join(tmp, "xdg_state")
        pth = paths.Paths({"SB_RUN_DIR": run_dir, "XDG_STATE_HOME": xdg_state}).make()
        now = time.time()
        ipc.write_json(pth.status, {"pid": os.getpid(), "version": "1.0.0", "started": now, "updated": now, "bus": "connected",
                                    "current": None, "queue": [], "settings": {}})
        # the user's goal was sent first and waited in the queue; the timer run was created after it but started before it
        for gid, extra in (("g1", {"source": "web", "text": "check beta", "created": now - 60, "started": now - 10}),
                           ("g2", {"source": "schedule", "automation": "a1", "text": "test loop", "created": now - 40, "started": now - 40})):
            ipc.write_json(os.path.join(paths.private_dir(pth.goal_dir(gid)), "state.json"),
                           dict(extra, id=gid, session="default", state="done", ended=now - 5, summary="ok", say=[], calls=[]))
        store = os.path.join(BOX_DIR, "container", "web", "herdr", "sysop-store.mjs")
        script = ("import { readSysopSnapshot } from %r;\n"
                  "console.log(JSON.stringify(readSysopSnapshot([]).turns.map((t) => t.id)));\n") % ("file://" + store)
        out = subprocess.check_output(["node", "--input-type=module", "-e", script], text=True,
                                      env=dict(os.environ, SB_RUN_DIR=run_dir, XDG_STATE_HOME=xdg_state))
        self.assertEqual(json.loads(out), ["g1", "g2"])


if __name__ == "__main__":
    unittest.main()
