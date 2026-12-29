"""Fast tests for swarmbox-state: folder-grouped agents (a git folder is a repo), shells, parked sessions, pending worktrees, and system diagnostics.
Run with: python3 -W error tests/fast/test_state.py
"""
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STATE_PATH = os.path.join(ROOT, "container", "scripts", "swarmbox-state.py")


def load_state():
    spec = importlib.util.spec_from_file_location("swarmbox_state", STATE_PATH)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


sb_state = load_state()


class StateTests(unittest.TestCase):
    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="sbstate-"))
        self.addCleanup(lambda: shutil.rmtree(self.tmp, ignore_errors=True))
        self.home = os.path.join(self.tmp, "home")
        self.run_dir = os.path.join(self.tmp, "run")
        self.state_dir = os.path.join(self.tmp, "state")
        os.makedirs(self.home)
        os.makedirs(self.run_dir)
        os.makedirs(self.state_dir)
        self.env = {
            "HOME": self.home,
            "SB_RUN_DIR": self.run_dir,
            "SB_STATE_DIR": self.state_dir,
            "PATH": "/usr/bin:/bin",
            "SWARMBOX_WITH": "claude,antigravity",
        }

    def _mk_repo(self, rel, branch="main"):
        p = os.path.join(self.home, rel)
        os.makedirs(os.path.join(p, ".git"), exist_ok=True)
        with open(os.path.join(p, ".git", "HEAD"), "w", encoding="utf-8") as f:
            f.write("ref: refs/heads/%s\n" % branch)
        return p

    def test_workspace_groups_agents_by_repo_and_separates_shells_parked_and_pending_worktrees(self):
        repo_a = self._mk_repo("shop-api", "main")
        repo_b = self._mk_repo("payments", "develop")
        wt_live = os.path.join(self.tmp, "wt-1795")
        wt_pend = os.path.join(self.tmp, "wt-5f3e")
        os.makedirs(wt_live)
        os.makedirs(wt_pend)

        tabs = [
            {
                "tab": "t1", "name": "claude", "title": "Fix retries", "dir": wt_live, "cmd": "claude", "active": True,
                "status": {"state": "working", "progress": 74, "msg": "Running tests", "app": "claude"},
                "worktree": {"path": wt_live, "branch": "sb/wt-1795", "base": "main", "repo": repo_a},
            },
            {
                "tab": "t2", "name": "agy", "dir": repo_a, "cmd": "agy", "active": False,
                "status": {"state": "idle", "app": "antigravity"},
            },
            {
                "tab": "t3", "name": "shell", "dir": repo_a, "cmd": "bash", "active": False,
            },
        ]
        parked = [{"id": "ses_1", "title": "Billing fix", "agent": "claude", "folder": {"root": "box", "path": repo_b[1:]}, "worktree": None}]
        worktrees = [
            {"id": "wt-1795", "path": wt_live, "repo_root": repo_a, "branch": "sb/wt-1795", "base": "main", "dirty": False, "can_merge": True},
            {"id": "wt-5f3e", "path": wt_pend, "repo_root": repo_a, "branch": "sb/wt-5f3e", "base": "main", "dirty": False, "can_merge": True},
        ]

        ws = sb_state.build_workspace(env=self.env, tabs_list=tabs, parked_list=parked, worktrees_list=worktrees)
        self.assertEqual(ws["active"], "t1")
        self.assertEqual(ws["installed_agents"], ["agy", "claude"])

        # Repos: active repo first (shop-api), idle discovered repo second (payments)
        self.assertEqual([r["name"] for r in ws["folders"]], ["shop-api", "payments"])
        shop = ws["folders"][0]
        self.assertEqual(shop["branch"], "main")
        self.assertEqual(len(shop["agents"]), 2)
        self.assertEqual(shop["agents"][0]["name"], "Fix retries")
        self.assertEqual(shop["agents"][0]["state"], "working")
        self.assertEqual(shop["agents"][0]["progress"], 74)
        self.assertEqual(shop["agents"][0]["worktree"], "wt-1795")
        self.assertEqual(shop["agents"][1]["agent"], "agy")
        self.assertNotIn("worktree", shop["agents"][1])

        # Only detached worktree appears in pending_worktrees
        self.assertEqual([w["id"] for w in shop["pending_worktrees"]], ["wt-5f3e"])

        # Idle repo has empty agents list and no pending_worktrees key
        pay = ws["folders"][1]
        self.assertEqual(pay["agents"], [])
        self.assertNotIn("pending_worktrees", pay)

        # Plain shell separated from agents
        self.assertEqual(len(ws["shells"]), 1)
        self.assertEqual(ws["shells"][0]["tab"], "t3")
        self.assertEqual(ws["shells"][0]["name"], "shop-api")

        # The parked session
        self.assertEqual(len(ws["parked"]), 1)
        self.assertEqual(ws["parked"][0]["id"], "ses_1")
        self.assertEqual(ws["parked"][0]["title"], "Billing fix")

    def test_an_agent_in_a_folder_without_git_is_in_a_folder_that_says_so_and_a_renamed_tab_lists_its_older_names(self):
        repo = self._mk_repo("shop-api")
        notes = os.path.join(self.home, "notes")
        os.makedirs(notes)
        tabs = [
            {"tab": "t1", "name": "claude", "title": "Canal do Sysop", "past_titles": ["timer", "Canal do Sysop", ""], "dir": notes, "cmd": "claude"},
            {"tab": "t2", "name": "claude", "dir": repo, "cmd": "claude"},
            {"tab": "t3", "name": "shell", "title": "logs", "past_titles": ["build"], "dir": notes, "cmd": "bash"},
        ]
        ws = sb_state.build_workspace(env=self.env, tabs_list=tabs, parked_list=[], worktrees_list=[])
        self.assertNotIn("repos", ws)
        by = {f["name"]: f for f in ws["folders"]}
        self.assertEqual((by["notes"]["git"], by["shop-api"]["git"]), (False, True))
        self.assertNotIn("branch", by["notes"], "only a repo has a branch")
        self.assertEqual(by["notes"]["agents"][0]["was"], ["timer"], "the current name and an empty one are no older names")
        self.assertNotIn("was", by["shop-api"]["agents"][0])
        self.assertEqual(ws["shells"][0]["was"], ["build"])

    def test_system_section_reads_health_resources_and_addons(self):
        with open(os.path.join(self.run_dir, "ready"), "w", encoding="utf-8") as f:
            f.write("ok\n")
        with open(os.path.join(self.state_dir, "health"), "w", encoding="utf-8") as f:
            f.write("podman: slow start\n")
        sys_info = sb_state.build_system(env=self.env)
        self.assertEqual(sys_info["health"]["ready"], "ok")
        self.assertEqual(sys_info["health"]["warnings"], ["podman: slow start"])
        self.assertIn("disk_free_gb", sys_info["resources"])
        self.assertEqual(sys_info["addons"], ["antigravity", "claude"])

    def test_cli_usage_and_system_section(self):
        p = subprocess.run([sys.executable, STATE_PATH, "--section", "system"], env=self.env, capture_output=True, text=True, timeout=15)
        self.assertEqual(p.returncode, 0, p.stderr)
        data = json.loads(p.stdout)
        self.assertEqual(data["schema"], 2)
        self.assertIn("health", data)

        bad = subprocess.run([sys.executable, STATE_PATH, "--section", "bogus"], env=self.env, capture_output=True, text=True, timeout=15)
        self.assertEqual(bad.returncode, 2)
        self.assertEqual(json.loads(bad.stdout)["err"], "usage")

    def test_section_without_a_value_names_the_sections_and_points_to_help(self):
        p = subprocess.run([sys.executable, STATE_PATH, "--section"], env=self.env, capture_output=True, text=True, timeout=15)
        self.assertEqual(p.returncode, 2)
        self.assertEqual(json.loads(p.stdout), {"err": "usage", "msg": "--section takes workspace, system or all"})
        self.assertEqual(p.stderr, "try: swarmbox-state --help\n")


class ProgressTests(unittest.TestCase):
    """box_state tells a working agent that moves from a stalled one (last_activity_s, stalled)."""

    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp(prefix="sbstate-"))
        self.addCleanup(lambda: shutil.rmtree(self.tmp, ignore_errors=True))
        self.home = os.path.join(self.tmp, "home")
        self.run_dir = os.path.join(self.tmp, "run")
        os.makedirs(self.home)
        os.makedirs(os.path.join(self.run_dir, "sysop"))
        self.env = {"HOME": self.home, "SB_RUN_DIR": self.run_dir, "PATH": "/usr/bin:/bin", "SWARMBOX_STUCK_MINUTES": "2"}
        self.now_ms = int(time.time() * 1000)

    def agent(self, tabs):
        ws = sb_state.build_workspace(env=self.env, tabs_list=tabs, parked_list=[], worktrees_list=[])
        return {a["tab"]: a for f in ws["folders"] for a in f["agents"]}, {s["tab"]: s for s in ws.get("shells", [])}

    def stuck_tab(self, tab, msg="Editing app.py"):
        # what `swarmbox-tabs list` gives for a working agent whose status and transcript are 5 min old
        since = self.now_ms - 300000
        return {"tab": tab, "name": "claude", "dir": self.home, "cmd": "claude", "status": {"state": "working", "msg": msg, "app": "claude"},
                "stuck": {"since_ms": since, "idle_s": 300}}

    def test_a_working_agent_silent_past_the_threshold_is_stalled(self):
        agents, _ = self.agent([self.stuck_tab("t1")])
        self.assertTrue(agents["t1"]["stalled"])
        self.assertGreaterEqual(agents["t1"]["last_activity_s"], 299)

    def test_a_busy_command_is_working_not_stalled(self):
        tabs = [{"tab": "s1", "name": "shell", "dir": self.home, "cmd": "sleep"}, self.stuck_tab("t1", msg="Waiting for the test run")]
        agents, shells = self.agent(tabs)
        self.assertEqual(shells["s1"]["state"], "working", "a shell running `sleep 900` runs a command")
        self.assertFalse(agents["t1"]["stalled"], "an agent that says it waits on its command is not stalled")

    def test_fresh_activity_seen_by_the_sentinel_is_not_stalled(self):
        # status and transcript silent for 5 min, but the sysop's sentinel saw its screen move 30 s ago
        with open(os.path.join(self.run_dir, "sysop", "activity.json"), "w", encoding="utf-8") as f:
            json.dump({"schema": 1, "activity": {"t1": self.now_ms // 1000 - 30}}, f)
        agents, _ = self.agent([self.stuck_tab("t1")])
        self.assertFalse(agents["t1"]["stalled"])
        self.assertLess(agents["t1"]["last_activity_s"], 60)


class DetectAgent(unittest.TestCase):
    def test_the_names_an_agent_reports_map_to_its_command(self):
        # Claude Code reports `claude-code` as its OSC 7501 app; the addon of agy is named antigravity.
        self.assertEqual(sb_state.detect_agent({"cmd": "2.1.332", "status": {"app": "claude-code"}}), "claude")
        self.assertEqual(sb_state.detect_agent({"cmd": "node", "status": {"app": "antigravity"}}), "agy")
        self.assertEqual(sb_state.detect_agent({"cmd": "node", "agent": "antigravity"}), "agy")
        # the sticky label of a tab whose agent exited (back at its shell) names no running agent: one rule with the worktree check
        self.assertEqual(sb_state.detect_agent({"cmd": "bash", "agent": "antigravity"}), "")
        self.assertEqual(sb_state.detect_agent({"cmd": "opencode"}), "opencode")
        self.assertEqual(sb_state.detect_agent({"cmd": "bash"}), "")


if __name__ == "__main__":
    unittest.main()
