"""swarmbox-podman (docs/nested-podman.md, "Freeing space"): status reads what the nested Podman holds, prune frees one kind, rm
removes by name and never forces.

The real script over a fake podman (SWARMBOX_PODMAN_PROGRAM): a Python program that answers from a JSON state file, logs its
arguments, and changes the state as a prune or a removal would. HOME is a mktemp folder; nothing reaches the Podman of the box.

Run with: python3 tests/fast/test_containers.py
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import clean_env  # noqa: E402,F401
from run_program import run_program  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SCRIPT = os.path.join(ROOT, "container", "scripts", "swarmbox-podman.py")

# The fake podman: state.json holds images, containers and volumes; df sums them. Each call is one line of log.
FAKE = '#!%s -IS\n' % sys.executable + r'''import json, os, sys
here = os.path.dirname(os.path.abspath(__file__))
args = sys.argv[1:]
with open(os.path.join(here, "log"), "a") as f:
    f.write(" ".join(args) + "\n")
path = os.path.join(here, "state.json")
st = json.load(open(path))
def save():
    json.dump(st, open(path, "w"))
def out(v):
    print(json.dumps(v))
live = ("running", "paused")
if args[:2] == ["system", "df"]:
    ims, cs = st["images"], st["containers"]
    out([{"Type": "Images", "Total": len(ims), "Active": sum(1 for i in ims if i["Containers"]),
          "RawSize": sum(i["Size"] for i in ims), "RawReclaimable": sum(i["Size"] for i in ims if not i["Containers"])},
         {"Type": "Containers", "Total": len(cs), "Active": sum(1 for c in cs if c["State"] in live), "RawSize": 10 * len(cs),
          "RawReclaimable": 10 * sum(1 for c in cs if c["State"] not in live)},
         {"Type": "Local Volumes", "Total": len(st["volumes"]), "Active": 0, "RawSize": 0, "RawReclaimable": 0}])
elif args[:1] == ["images"]:
    out(st["images"])
elif args[:2] == ["ps", "-a"]:
    out(st["containers"])
elif args[:2] == ["volume", "ls"]:
    vols = st["volumes"]
    if "dangling=true" in args:
        vols = [v for v in vols if not v.get("used")]
    out([{"Name": v["Name"], "CreatedAt": "2026-12-01T10:00:00Z"} for v in vols])
elif args[:2] == ["container", "prune"]:
    gone = [c for c in st["containers"] if c["State"] not in live and not c.get("Pod")]
    st["containers"] = [c for c in st["containers"] if c not in gone]
    save(); print("\n".join(c["Id"] for c in gone))
elif args[:2] == ["pod", "rm"]:
    if any(c.get("Pod") == args[-1] and c["State"] in live for c in st["containers"]):
        sys.stderr.write("Error: pod has running containers\n"); sys.exit(125)
    st["containers"] = [c for c in st["containers"] if c.get("Pod") != args[-1]]; save(); print(args[-1])
elif args[:2] == ["image", "prune"]:
    gone = [i for i in st["images"] if not i["Containers"] and ("--all" in args or not i.get("Names"))]
    st["images"] = [i for i in st["images"] if i not in gone]
    save(); print("\n".join(i["Id"] for i in gone))
elif args[:2] == ["volume", "prune"]:
    gone = [v for v in st["volumes"] if not v.get("used")]
    st["volumes"] = [v for v in st["volumes"] if v not in gone]
    save(); print("\n".join(v["Name"] for v in gone))
elif args[:2] == ["container", "inspect"]:
    c = [c for c in st["containers"] if args[-1] in c["Names"]]
    if not c:
        sys.stderr.write("Error: no such container %s\n" % args[-1]); sys.exit(125)
    print(c[0]["State"])
elif args[:1] == ["rm"]:
    st["containers"] = [c for c in st["containers"] if args[-1] not in c["Names"]]; save(); print(args[-1])
elif args[:1] == ["rmi"]:
    im = [i for i in st["images"] if i["Id"].startswith(args[-1])]
    if not im or im[0]["Containers"]:
        sys.stderr.write("Error: image used by a container: image is in use by a container\n"); sys.exit(2)
    st["images"].remove(im[0]); save(); print("Untagged: x")
elif args[:2] == ["volume", "rm"]:
    st["volumes"] = [v for v in st["volumes"] if v["Name"] != args[-1]]; save(); print(args[-1])
else:
    sys.stderr.write("fake podman: unexpected %s\n" % args); sys.exit(99)
'''

STATE = {
    "images": [
        {"Id": "aaa111" * 8, "Names": ["docker.io/library/mongo:7"], "Size": 700, "Created": 100, "Containers": 1},
        {"Id": "bbb222" * 8, "Names": None, "Size": 300, "Created": 200, "Containers": 0, "Dangling": True},
        {"Id": "ccc333" * 8, "Names": ["localhost/old:latest"], "Size": 900, "Created": 50, "Containers": 0},
    ],
    "containers": [
        {"Id": "c1" * 32, "Names": ["old-api"], "Image": "localhost/old:latest", "State": "exited", "Status": "Exited (0) 2 days ago",
         "Created": 10, "PodName": "", "IsInfra": False},
        {"Id": "c2" * 32, "Names": ["mongo"], "Image": "docker.io/library/mongo:7", "State": "running", "Status": "Up 1 hour",
         "Created": 5, "PodName": "", "IsInfra": False},
        {"Id": "c3" * 32, "Names": ["abc-infra"], "Image": "", "State": "exited", "Status": "Exited (0)", "Created": 20,
         "PodName": "abc", "Pod": "abc123", "IsInfra": True},
        {"Id": "c4" * 32, "Names": ["abc-worker"], "Image": "localhost/old:latest", "State": "created", "Status": "Created", "Created": 21,
         "PodName": "abc", "Pod": "abc123", "IsInfra": False},
        {"Id": "c5" * 32, "Names": ["web-infra"], "Image": "", "State": "running", "Status": "Up", "Created": 30,
         "PodName": "web", "Pod": "web456", "IsInfra": True},
        {"Id": "c6" * 32, "Names": ["web-sidecar"], "Image": "localhost/old:latest", "State": "exited", "Status": "Exited (1)", "Created": 31,
         "PodName": "web", "Pod": "web456", "IsInfra": False},
    ],
    "volumes": [{"Name": "mongo-data", "used": True}, {"Name": "scratch"}],
}


class ContainersCli(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-containers-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.fake = os.path.join(self.tmp, "podman")
        with open(self.fake, "w") as f:
            f.write(FAKE)
        os.chmod(self.fake, 0o755)
        with open(os.path.join(self.tmp, "state.json"), "w") as f:
            json.dump(STATE, f)
        self.env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": self.tmp, "LANG": "C.UTF-8",
                    "SWARMBOX_PODMAN_PROGRAM": self.fake}

    def run_cli(self, *args, **extra):
        return run_program(SCRIPT, *args, env=dict(self.env, **extra))

    def calls(self):
        path = os.path.join(self.tmp, "log")
        if not os.path.exists(path):
            return []
        with open(path) as f:
            return f.read().splitlines()

    def changes(self):
        """The calls that change something (not the reads of status and df)."""
        reads = ("system df", "images", "ps -a", "volume ls", "container inspect")
        return [c for c in self.calls() if not c.startswith(reads)]

    def test_status_json_lists_what_podman_holds_and_what_each_prune_would_take(self):
        r = self.run_cli("status", "--json")
        self.assertEqual(r.returncode, 0, r.stderr)
        st = json.loads(r.stdout)
        self.assertTrue(st["available"])
        self.assertEqual(st["space"]["images"], {"total": 3, "active": 1, "size": 1900, "reclaimable": 1200})
        self.assertEqual([i["id"] for i in st["images"]], ["ccc333ccc333", "aaa111aaa111", "bbb222bbb222"], "largest first")
        self.assertEqual([i["dangling"] for i in st["images"]], [False, False, True])
        self.assertEqual([c["name"] for c in st["containers"]],
                         ["web-infra", "mongo", "web-sidecar", "abc-worker", "abc-infra", "old-api"], "running first, then newest")
        self.assertEqual([(c["running"], c["infra"], c["pod"]) for c in st["containers"]],
                         [(True, True, "web"), (True, False, ""), (False, False, "web"), (False, False, "abc"), (False, True, "abc"),
                          (False, False, "")])
        self.assertEqual([(v["name"], v["in_use"]) for v in st["volumes"]], [("mongo-data", True), ("scratch", False)])
        # stopped: old-api and the pod abc, where nothing runs; not web-sidecar, part of the pod web that runs
        self.assertEqual(st["prune"], {"stopped": 3, "dangling": 1, "unused": 2, "volumes": 1})
        self.assertEqual(self.changes(), [])

    def test_status_without_podman_is_unavailable_as_json_and_exit_3_as_text(self):
        missing = os.path.join(self.tmp, "no-podman")
        r = self.run_cli("status", "--json", SWARMBOX_PODMAN_PROGRAM=missing)
        self.assertEqual((r.returncode, json.loads(r.stdout)["available"]), (0, False))
        r = self.run_cli("status", SWARMBOX_PODMAN_PROGRAM=missing)
        self.assertEqual((r.returncode, r.stdout), (3, ""))

    def test_prune_all_removes_idle_pods_and_stopped_containers_then_unused_images_and_never_volumes(self):
        r = self.run_cli("prune", "all")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.changes(), ["pod rm abc123", "container prune --force", "image prune --force --all"],
                         "a pod none of whose containers runs goes without --force; the pod web runs")
        with open(os.path.join(self.tmp, "state.json")) as f:
            st = json.load(f)
        self.assertEqual([c["Names"][0] for c in st["containers"]], ["mongo", "web-infra", "web-sidecar"])
        self.assertEqual([i["Names"] for i in st["images"]], [["docker.io/library/mongo:7"]])
        self.assertEqual(len(st["volumes"]), 2)
        self.assertEqual(r.stderr.splitlines()[-1], "swarmbox-podman: freed 1.2 kB")

    def test_prune_dangling_takes_only_images_without_a_name(self):
        self.assertEqual(self.run_cli("prune", "dangling").returncode, 0)
        self.assertEqual(self.changes(), ["image prune --force"])

    def test_prune_dangling_older_than_passes_the_until_filter(self):
        self.assertEqual(self.run_cli("prune", "dangling", "--older-than", "24h").returncode, 0)
        self.assertEqual(self.changes(), ["image prune --force --filter until=24h"])

    def test_prune_older_than_without_a_duration_is_a_usage_error_that_touches_nothing(self):
        self.assertEqual(self.run_cli("prune", "dangling", "--older-than", "soon").returncode, 2)
        self.assertEqual(self.calls(), [])

    def test_prune_volumes_takes_only_unused_volumes(self):
        self.assertEqual(self.run_cli("prune", "volumes").returncode, 0)
        self.assertEqual(self.changes(), ["volume prune --force"])

    def test_prune_of_an_unknown_kind_is_a_usage_error_that_touches_nothing(self):
        r = self.run_cli("prune", "everything")
        self.assertEqual(r.returncode, 2)
        self.assertIn("swarmbox-podman --help", r.stderr)
        self.assertEqual(self.calls(), [])

    def test_rm_refuses_a_running_container_without_removing_it(self):
        r = self.run_cli("rm", "container", "mongo")
        self.assertEqual(r.returncode, 1)
        self.assertIn("mongo is running: stop it first", r.stderr)
        self.assertEqual(self.changes(), [])

    def test_rm_never_forces_and_goes_on_after_a_refusal(self):
        r = self.run_cli("rm", "image", "aaa111", "ccc333")
        self.assertEqual(r.returncode, 1, "one of them was refused")
        self.assertEqual(self.changes(), ["rmi aaa111", "rmi ccc333"])
        self.assertIn("image aaa111: image used by a container", r.stderr)
        self.assertIn("removed image ccc333", r.stderr)

    def test_rm_takes_no_option_for_a_name(self):
        r = self.run_cli("rm", "volume", "--force")
        self.assertEqual(r.returncode, 2)
        self.assertEqual(self.calls(), [])


class ApiMode(unittest.TestCase):
    """swarmbox-podman api: the mode of the API service in <config>/podman.json, and USR1 to its supervisor so that it applies at once"""

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-containers-api-")
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.run_dir = os.path.join(self.tmp, "run")
        self.proc = os.path.join(self.tmp, "proc")
        os.makedirs(self.run_dir)
        os.makedirs(self.proc)
        self.env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": self.tmp, "LANG": "C.UTF-8",
                    "SWARMBOX_TEST_RUN_DIR": self.run_dir, "SWARMBOX_TEST_PROC": self.proc}

    def run_cli(self, *args):
        return run_program(SCRIPT, "api", *args, env=self.env)

    def status(self):
        r = self.run_cli("--json")
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    def supervisor(self):
        """a stand-in supervisor: writes a line for each USR1"""
        got = os.path.join(self.tmp, "usr1")
        p = subprocess.Popen([sys.executable, "-c", "import signal, sys, time\n"
                              "signal.signal(signal.SIGUSR1, lambda *a: open(sys.argv[1], 'a').write('usr1\\n'))\n"
                              "print('ready', flush=True)\n"
                              "time.sleep(30)\n", got], stdout=subprocess.PIPE, text=True)
        self.addCleanup(lambda: (p.kill(), p.wait(), p.stdout.close()))
        p.stdout.readline()
        with open(os.path.join(self.run_dir, "podman-supervisor.pid"), "w") as f:
            f.write("%d\n" % p.pid)
        return got

    def test_the_default_is_on_demand_and_a_running_service_is_seen(self):
        self.assertEqual(self.status(), {"mode": "on-demand", "running": False, "supervised": False})
        os.makedirs(os.path.join(self.proc, "42"))
        with open(os.path.join(self.proc, "42", "cmdline"), "wb") as f:
            f.write(b"podman\0system\0service\0--time=120\0")
        self.assertTrue(self.status()["running"])

    def test_a_choice_is_saved_and_the_supervisor_restarts_the_service(self):
        got = self.supervisor()
        # the program as a process of its own, once; the other tests run it in this one
        r = subprocess.run([sys.executable, SCRIPT, "api", "always"], env=self.env, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        with open(os.path.join(self.tmp, ".config", "swarmbox", "podman.json")) as f:
            self.assertEqual(json.load(f), {"api": "always"})
        self.assertEqual(self.status()["mode"], "always")
        deadline = time.monotonic() + 10
        while not (os.path.exists(got) and os.path.getsize(got)) and time.monotonic() < deadline:
            time.sleep(0.02)
        with open(got) as f:
            self.assertEqual(f.read(), "usr1\n")
        self.assertEqual(self.run_cli("on-demand").returncode, 0)
        self.assertEqual(self.status()["mode"], "on-demand")

    def test_without_a_supervisor_the_choice_waits_for_the_next_start(self):
        r = self.run_cli("always")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("next start", r.stderr)

    def test_an_unknown_mode_is_a_usage_error_that_saves_nothing(self):
        r = self.run_cli("sometimes")
        self.assertEqual(r.returncode, 2)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, ".config", "swarmbox", "podman.json")))


if __name__ == "__main__":
    unittest.main()
