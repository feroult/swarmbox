"""`create-flags`, `fingerprint` and the workspace checks of the host helper.

The helper runs as a real program, copied with a fixture `addon-ports` into a mktemp folder (the repository has none: the
image build writes it), with a cleared environment: PATH, a mktemp HOME and the variables a case sets. Nothing calls
Podman. Nothing touches the real home or a Windows drive: the WSL probe and the OS are test-overridable
(SWARMBOX_TEST_PROC_VERSION, SWARMBOX_TEST_OS), the local time file is SWARMBOX_LOCALTIME_FILE.
Run: python3 tests/fast/test_host_create_flags.py
"""
import itertools
import os
import random
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import DEFAULT_NAME, DEFAULT_IMAGE_REPO, DEFAULT_VOLUME  # noqa: E402
from host_support import CreateFlagsBase as _CreateFlagsBase, CANARY, FIXTURES, HELPER_SRC, PLAIN_VERSION, TOKEN, VERSION, WINDOWS_DRIVE_MSG, WSL_VERSION, env_hash, fingerprint, pairs_of, values  # noqa: E402


class Base(_CreateFlagsBase):
    def fp_of(self, flags):
        """The fingerprint the box is labelled with: that of `fingerprint` (FingerprintTest)."""
        return next(v for v in values(flags, "--label") if v.startswith("swarmbox.fingerprint=")).split("=", 1)[1]


# ============================================================================ the flag set: golden files

class GoldenTest(Base):
    def state_dir(self):
        return os.path.join(self.home, ".local", "state", "swarmbox")

    def golden(self, name, subs):
        with open(os.path.join(FIXTURES, name)) as f:
            text = f.read()
        subs = dict(subs, **{"@NAME@": DEFAULT_NAME, "@IMAGE_REPO@": DEFAULT_IMAGE_REPO})   # from container/host/DEFAULTS
        for k, v in subs.items():
            text = text.replace(k, v)
        return text.split("\n")[:-1]

    def test_default_flag_set_equals_the_golden_file(self):
        out = self.flags()
        ehash = env_hash([])
        fpr = fingerprint(self.fp_lines(), ehash)
        want = self.golden("create-flags.default.golden", {"@WS@": self.ws, "@VERSION@": VERSION, "@ENVHASH@": ehash, "@FP@": fpr,
                                                           "@STATE@": self.state_dir(), "@BOX@": DEFAULT_NAME})
        self.assertEqual(out, want)

    def test_full_flag_set_equals_the_golden_file(self):
        self.make_helper("clasp\t43323\nclasp\t43324\ngcloud\t8085\n")
        cfg = ("HOSTNAME=devbox\nTZ=Europe/Lisbon\nPORTS=3000,8080:80,0.0.0.0:9000:9000\nHOST_ACCESS=1\nBROWSER_URL=9222\n"
               "WEB_PORT=8000\nWITH=clasp,claude\nAGENT=claude\nYOLO=0\nENV_KEYS=ALPHA_KEY,BETA_KEY,GONE_KEY\nIMAGE=localhost:5000/sb:2.0.1\n")
        out = self.flags(cfg=cfg, env={"SWARMBOX_INIT": "1", "SWARMBOX_NAME": "second", "ALPHA_KEY": "a-secret", "BETA_KEY": ""})
        ehash = env_hash([("ALPHA_KEY", "a-secret"), ("BETA_KEY", ""), ("GONE_KEY", None)])
        lines = self.fp_lines({
            "HOSTNAME": "devbox", "TZ": "Europe/Lisbon", "HOST_ACCESS": "1", "INIT": "1", "NAME": "second",
            "PORTS": "127.0.0.1:3000:3000,127.0.0.1:8080:80,0.0.0.0:9000:9000,127.0.0.1:43323:43323,127.0.0.1:43324:43324",
            "BROWSER_URL": "http://host.containers.internal:9222", "WEB_PORT": "8000", "WITH": "clasp,claude",
            "AGENT": "claude", "YOLO": "0", "ENV_KEYS": "ALPHA_KEY,BETA_KEY,GONE_KEY", "IMAGE": "localhost:5000/sb:2.0.1",
        })
        fpr = fingerprint(lines, ehash)
        want = self.golden("create-flags.full.golden", {"@WS@": self.ws, "@ENVHASH@": ehash, "@FP@": fpr,
                                                        "@STATE@": self.state_dir(), "@BOX@": "second"})
        self.assertEqual(out, want)

# ============================================================================ one test per key of the config table

class KeyTest(Base):
    """Three boxes, made once and read by the tests of the keys: one of the defaults, and two that set the keys in two ways."""
    ONE = {"SWARMBOX_NAME": "other", "SWARMBOX_TZ": "Europe/Lisbon", "SWARMBOX_INIT": "1", "SWARMBOX_PORTS": "3000", "SWARMBOX_WEB_PORT": "8000",
           "SWARMBOX_AGENT": "opencode", "SWARMBOX_WITH": "claude", "SWARMBOX_PREVIEWS_FLAT": "mybox.swarmbox.app",
           "SWARMBOX_ENV_KEYS": "SET_ONE,UNSET_ONE,EMPTY_ONE", "SET_ONE": CANARY, "EMPTY_ONE": ""}
    TWO = {"SWARMBOX_TZ": "off", "SWARMBOX_INIT": "0", "SWARMBOX_WEB": "0", "SWARMBOX_WITH": "clasp,claude"}

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        w = cls("make")
        cls.addClassCleanup(w.doCleanups)
        w.setUp()
        w.make()

    def make(self):
        os.makedirs(self.ws, exist_ok=True)
        type(self).dflt, type(self).one, type(self).two = self.many_flags({}, self.ONE, self.TWO)

    def test_name_names_the_volume_and_the_label_not_a_flag(self):
        out, out2 = self.dflt, self.one
        self.assertIn(("-v", (DEFAULT_VOLUME + ":/home/agent/.local/share/containers")), pairs_of(out))
        self.assertIn(("-e", "SWARMBOX_NAME=" + DEFAULT_NAME), pairs_of(out))
        self.assertNotIn("--name", out)   # `up` adds --name itself
        self.assertIn(("-v", "other-containers:/home/agent/.local/share/containers"), pairs_of(out2))
        self.assertIn(("-v", "other-nix:/nix"), pairs_of(out2))   # the stack store follows the name too
        self.assertIn(("-e", "SWARMBOX_NAME=other"), pairs_of(out2))

    def test_tz_local_zone_and_off(self):
        self.assertIn("--tz=local", self.dflt)
        self.assertIn("--tz=Europe/Lisbon", self.one)
        self.assertFalse([l for l in self.two if l.startswith("--tz")])

    def test_init_1_emits_init_0_does_not(self):
        self.assertIn("--init", self.one)
        self.assertNotIn("--init", self.two)

    def test_ports_default_is_loopback_only(self):
        out = self.one
        self.assertIn(("-p", "127.0.0.1:3000:3000"), pairs_of(out))
        self.assertIn(("--label", "swarmbox.ports=127.0.0.1:3000:3000"), pairs_of(out))

    def test_web_port_maps_to_7681_on_loopback_and_web_0_drops_it(self):
        self.assertIn(("-p", "127.0.0.1:7681:7681"), pairs_of(self.dflt))
        self.assertIn(("-p", "127.0.0.1:8000:7681"), pairs_of(self.one))
        self.assertFalse([v for v in values(self.two, "-p") if v.endswith(":7681")])

    def agent_of(self, out):
        return [v for k, v in pairs_of(out) if k == "-e" and v.startswith("SWARMBOX_AGENT=")]

    def test_without_an_agent_setting_no_agent_is_recorded_and_with_goes_as_it_is(self):
        # the host cannot tell an agent from another addon (WITH=clasp,claude): the box picks the first agent of WITH from its registry
        self.assertEqual(self.agent_of(self.two), [])
        self.assertIn("SWARMBOX_WITH=clasp,claude", values(self.two, "-e"))
        self.assertEqual(self.agent_of(self.dflt), [])

    def test_the_agent_setting_wins_even_when_it_is_not_in_with(self):
        self.assertEqual(self.agent_of(self.one), ["SWARMBOX_AGENT=opencode"])

    def test_env_keys_are_passed_by_name_only_when_set(self):
        out = self.one
        es = values(out, "-e")
        self.assertIn("SET_ONE", es)
        self.assertIn("EMPTY_ONE", es)       # set, but empty: still passed (it is set)
        self.assertNotIn("UNSET_ONE", es)
        self.assertNotIn(CANARY, "\n".join(out))

    def test_flat_previews_reach_the_box_only_when_set(self):
        self.assertNotIn("SWARMBOX_PREVIEWS_FLAT", "\n".join(self.dflt))
        self.assertIn("SWARMBOX_PREVIEWS_FLAT=mybox.swarmbox.app", values(self.one, "-e"))
        flags = self.flags(cfg="previews.flat=mybox.swarmbox.app\n")
        self.assertIn("SWARMBOX_PREVIEWS_FLAT=mybox.swarmbox.app", values(flags, "-e"))
        self.assertNotEqual(self.fp_of(flags), fingerprint(self.fp_lines(), env_hash([])), "a change asks for a reset")


class AlwaysAppliedTest(Base):
    def setUp(self):
        super().setUp()
        os.makedirs(self.ws, exist_ok=True)

    def test_the_always_applied_flags_of_8_3(self):
        out = self.flags()
        self.assertIn("--userns=keep-id:uid=1000,gid=1000", out)
        self.assertIn("--pids-limit=16384", out)
        pr = pairs_of(out)
        self.assertIn(("--tmpfs", "/tmp/swarmbox:mode=1777"), pr)   # without the mode, a restarted box gets it root-owned 1755
        self.assertIn(("--device", "/dev/net/tun"), pr)
        self.assertIn(("--security-opt", "unmask=/proc/*"), pr)
        self.assertIn(("-v", (DEFAULT_VOLUME + ":/home/agent/.local/share/containers")), pr)

    def test_the_tests_only_no_nested_switch_drops_what_a_third_level_cannot_honour(self):
        # the real throwaway-box smoke test runs inside the development box (a nested level), where /dev/net/tun,
        # the unmasked /proc and a private UTS namespace (--hostname) are refused; the switch removes exactly those three
        # and adds the variable the box's serve reads for the same purpose. Without the switch nothing changes (the goldens).
        b_out, l_out = self.many_flags({}, {"SWARMBOX_TEST_NO_NESTED": "1"})
        base = pairs_of(b_out)
        low = pairs_of(l_out)
        self.assertEqual(sorted(set(base) - set(low)),
                         sorted([("--device", "/dev/net/tun"), ("--security-opt", "unmask=/proc/*"), ("--hostname", DEFAULT_NAME)]))
        self.assertEqual(sorted(set(low) - set(base)), [("-e", "SWARMBOX_TEST_NO_NESTED=1")])
        self.assertEqual(len(low), len(base) - 3 + 1)

    def test_macos_extras_only_with_the_override(self):
        darwin, linux = self.many_flags({"SWARMBOX_TEST_OS": "Darwin"}, {"SWARMBOX_TEST_OS": "Linux"})
        self.assertIn(("--security-opt", "label=disable"), pairs_of(darwin))
        self.assertNotIn(("--security-opt", "label=disable"), pairs_of(linux))

# ============================================================================ the host's addon cache (swarmbox addon prefetch)

class AddonCacheTest(Base):
    """The cache is mounted read-only only when the host has one of its own; it changes neither the fingerprint nor anything else."""
    def setUp(self):
        super().setUp()
        os.makedirs(self.ws, exist_ok=True)
        self.cache = os.path.join(self.home, ".cache", "swarmbox", "addons")

    def test_a_cache_folder_is_mounted_read_only_and_the_fingerprint_stays(self):
        without = self.flags()
        self.assertNotIn("/run/swarmbox-addon-cache", "\n".join(without))
        os.makedirs(self.cache)
        flags = self.flags()
        self.assertIn(("-v", self.cache + ":/run/swarmbox-addon-cache:ro"), pairs_of(flags))
        self.assertEqual(self.fp_of(flags), self.fp_of(without))

    def test_xdg_cache_home_moves_it(self):
        other = os.path.join(self.tmp, "xdg-cache")
        os.makedirs(os.path.join(other, "swarmbox", "addons"))
        self.assertIn(("-v", other + "/swarmbox/addons:/run/swarmbox-addon-cache:ro"),
                      pairs_of(self.flags(env={"XDG_CACHE_HOME": other})))

    def test_a_max_age_reaches_the_box_only_when_it_is_not_the_default(self):
        dflt, seven = self.many_flags({"SWARMBOX_ADDONS_CACHE_MAX_AGE": "30"}, {"SWARMBOX_ADDONS_CACHE_MAX_AGE": "7"})
        self.assertNotIn("SWARMBOX_ADDONS_CACHE_MAX_AGE=30", values(dflt, "-e"))
        self.assertIn("SWARMBOX_ADDONS_CACHE_MAX_AGE=7", values(seven, "-e"))


# ============================================================================ the host's GPU (docs/gpu.md)

class GpuTest(Base):
    CDI = "cdiVersion: 0.5.0\nkind: nvidia.com/gpu\ndevices:\n- name: all\n"

    def gpu_root(self, *files):
        """A fake root under SWARMBOX_TEST_GPU_ROOT holding FILES ((path, text) pairs; a path ending in / is a folder)."""
        root = os.path.join(self.tmp, "gpu-root")
        for path, text in files:
            full = os.path.join(root, path.lstrip("/"))
            if path.endswith("/"):
                os.makedirs(full, exist_ok=True)
                continue
            os.makedirs(os.path.dirname(full), exist_ok=True)
            with open(full, "w") as f:
                f.write(text)
        return {"SWARMBOX_TEST_GPU_ROOT": root}

    def test_wsl_alone_gives_dxg_the_driver_files_read_only_and_a_fingerprint_that_names_the_gpu(self):
        env = self.gpu_root(("/dev/dxg", ""), ("/usr/lib/wsl/lib/libcuda.so.1", ""))
        flags = self.flags(env=env)
        got = pairs_of(flags)
        self.assertEqual(self.fp_of(flags), fingerprint(self.fp_lines() + ["GPU=auto:wsl"], env_hash([])))
        self.assertIn(("--device", "/dev/dxg"), got)
        self.assertIn(("-v", "/usr/lib/wsl:/usr/lib/wsl:ro"), got)
        self.assertNotIn(("--device", "nvidia.com/gpu=all"), got)

    def test_a_cdi_spec_wins_over_the_wsl_files(self):
        env = self.gpu_root(("/var/run/cdi/nvidia.json", '{"kind":"nvidia.com/gpu"}'), ("/dev/dxg", ""), ("/usr/lib/wsl/lib/libcuda.so.1", ""))
        got = pairs_of(self.flags(env=env))
        self.assertIn(("--device", "nvidia.com/gpu=all"), got)
        self.assertIn(("-e", "SWARMBOX_GPU=auto"), got)
        self.assertNotIn(("--device", "/dev/dxg"), got)

    def test_wsl_with_a_gpu_of_another_vendor_gives_no_gpu(self):
        env = self.gpu_root(("/dev/dxg", ""), ("/usr/lib/wsl/lib/libd3d12.so", ""))
        self.assertEqual([l for l in self.flags(env=env) if "dxg" in l or "gpu" in l.lower()], [])

    def test_a_cdi_spec_of_the_host_gives_the_box_the_cdi_device_and_gpu_box_is_passed_as_it_is(self):
        env = dict(self.gpu_root(("/etc/cdi/nvidia.yaml", self.CDI)), SWARMBOX_GPU="box")
        got = pairs_of(self.flags(env=env))
        self.assertIn(("-e", "SWARMBOX_GPU=box"), got)
        self.assertIn(("--device", "nvidia.com/gpu=all"), got)

    def test_off_and_macos_give_no_gpu_and_neither_does_a_spec_of_another_vendor(self):
        def gpu_lines(flags):
            return [l for l in flags if "gpu" in l.lower() or "dxg" in l]
        nv = self.gpu_root(("/etc/cdi/nvidia.yaml", self.CDI))
        off, mac = self.many_flags(dict(nv, SWARMBOX_GPU="off"), dict(nv, SWARMBOX_TEST_OS="Darwin"))
        self.assertEqual((gpu_lines(off), gpu_lines(mac)), ([], []))
        self.assertEqual(self.fp_of(off), fingerprint(self.fp_lines(), env_hash([])), "the box gets no GPU: the fingerprint names none")
        os.remove(os.path.join(nv["SWARMBOX_TEST_GPU_ROOT"], "etc", "cdi", "nvidia.yaml"))
        self.assertEqual(gpu_lines(self.flags(env=self.gpu_root(("/etc/cdi/amd.yaml", "kind: amd.com/gpu\n")))), [])

    def test_an_nvidia_driver_without_a_spec_gets_the_command_and_the_box_starts_without(self):
        env = self.gpu_root(("/proc/driver/nvidia/version", "NVRM version: 570\n"))
        p = self.cf(env=env)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml", p.stderr)
        self.assertNotIn("nvidia.com/gpu=all", p.stdout)
        self.assertNotIn("nvidia-ctk", self.run_h("fingerprint", env=env).stderr)   # only a creation says it


# ============================================================================ the host's /dev/kvm (docs/kvm.md)

class KvmTest(Base):
    def kvm_root(self, mode):
        """A fake /dev/kvm with MODE under SWARMBOX_TEST_KVM_ROOT (a plain file this user owns: -r/-w and the mode bits are what count)."""
        root = os.path.join(self.tmp, "kvm-here")   # not kvm-root, the empty root of every other test
        os.makedirs(os.path.join(root, "dev"), exist_ok=True)
        dev = os.path.join(root, "dev", "kvm")
        open(dev, "w").close()
        os.chmod(dev, mode)
        return {"SWARMBOX_TEST_KVM_ROOT": root}

    def kvm_lines(self, flags):
        return [l for l in flags if "kvm" in l.lower() or "keep-groups" in l]

    def test_a_kvm_anyone_may_open_gives_the_device_alone(self):
        got = pairs_of(self.flags(env=self.kvm_root(0o666)))
        self.assertIn(("--device", "/dev/kvm"), got)
        self.assertIn(("-e", "SWARMBOX_KVM=dev"), got)
        self.assertNotIn(("--group-add=keep-groups", None), got)

    def test_a_kvm_open_through_a_group_also_keeps_the_users_groups(self):
        flags = self.flags(env=self.kvm_root(0o660))
        self.assertEqual(self.fp_of(flags), fingerprint(self.fp_lines() + ["KVM=auto:group"], env_hash([])), "the fingerprint names it")
        got = pairs_of(flags)
        self.assertIn(("--device", "/dev/kvm"), got)
        self.assertIn(("--group-add=keep-groups", None), got)
        self.assertIn(("-e", "SWARMBOX_KVM=group"), got)

    def test_off_macos_and_no_device_give_no_kvm(self):
        env = self.kvm_root(0o666)
        outs = self.many_flags(dict(env, SWARMBOX_KVM="off"), dict(env, SWARMBOX_TEST_OS="Darwin"), {})
        for out in outs:
            self.assertEqual(self.kvm_lines(out), [])
        self.assertEqual(self.fp_of(outs[0]), fingerprint(self.fp_lines(), env_hash([])))

    @unittest.skipIf(os.geteuid() == 0, "root opens any file")
    def test_a_kvm_the_user_cannot_open_gets_the_command_and_the_box_starts_without(self):
        env = self.kvm_root(0o600)
        os.chmod(os.path.join(env["SWARMBOX_TEST_KVM_ROOT"], "dev", "kvm"), 0)
        p = self.cf(env=env)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertIn("sudo usermod -aG kvm", p.stderr)
        self.assertNotIn("/dev/kvm", p.stdout)
        self.assertNotIn("usermod", self.run_h("fingerprint", env=env).stderr)   # only a creation says it


# ============================================================================ framing

class FramingTest(Base):
    NASTY = "wo rk 'q\" $HOME `x` *?[a] \\ back"

    def test_one_line_is_one_argument_for_a_workspace_with_spaces_quotes_dollar_and_globs(self):
        ws = os.path.join(self.tmp, self.NASTY)
        p = self.cf(env={"SWARMBOX_WORKSPACE": ws})
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertTrue(os.path.isdir(ws))
        lines = p.stdout.split("\n")[:-1]
        self.assertIn(ws + ":/home/agent", lines)
        self.assertIn("swarmbox.workspace=" + ws, lines)
        # the read loop of the generated function, in a real sh: one line must become one argument, byte for byte
        flags = os.path.join(self.tmp, "flags")
        with open(flags, "w") as f:
            f.write(p.stdout)
        script = ('f=$1\nset --\nwhile IFS= read -r line; do set -- "$@" "$line"; done < "$f"\n'
                  'printf "%s\\0" "$@"\n')
        shells = [sh for sh in (["sh"], ["dash"], ["bash", "--posix"], ["busybox", "sh"]) if shutil.which(sh[0])]
        for sh in shells:
            r = subprocess.run(sh + ["-c", script, "x", flags], capture_output=True, timeout=30)
            self.assertEqual(r.returncode, 0)
            got = r.stdout.decode().split("\0")[:-1]
            self.assertEqual(got, lines, sh)

# ============================================================================ addon ports

class AddonPortsTest(Base):
    TP = "clasp\t43323\ngcloud\t8085\ngcloud\t8086\n"

    def test_with_selects_only_its_addons_ports(self):
        self.make_helper(self.TP)
        out = self.flags(env={"SWARMBOX_WITH": "clasp"})
        ps = values(out, "-p")
        self.assertIn("127.0.0.1:43323:43323", ps)
        self.assertFalse([p for p in ps if ":8085:" in p])

    def test_a_port_the_user_already_publishes_is_not_added_twice(self):
        self.make_helper(self.TP)
        os.makedirs(self.ws, exist_ok=True)
        users = ("43323", "0.0.0.0:43323:80")      # every other form is one of these once it is read (PortsParityTest)
        outs = self.many_flags(*({"SWARMBOX_WITH": "clasp", "SWARMBOX_PORTS": u} for u in users))
        for user, out in zip(users, outs):
            ps = [p for p in values(out, "-p") if not p.endswith(":7681")]
            self.assertEqual(len([p for p in ps if p.split(":")[1] == "43323"]), 1, (user, ps))

    def test_a_missing_addon_ports_is_a_corrupted_helper_exit_3(self):
        self.make_helper(None)
        p = self.cf()
        self.assertEqual(p.returncode, 3)
        self.assertEqual(p.stdout, "")
        self.assertIn("addon-ports", p.stderr)
        self.assertIn("swarmbox update", p.stderr)

# ============================================================================ ports and BROWSER_URL parity (v0.1.0 flags)

class PortsParityTest(Base):
    def test_port_forms(self):
        table = {
            "3000": "127.0.0.1:3000:3000",
            "3001:3001": "127.0.0.1:3001:3001",
            "8080:80": "127.0.0.1:8080:80",
            "127.0.0.1:3002:3002": "127.0.0.1:3002:3002",
            "192.168.1.5:3003:3003": "192.168.1.5:3003:3003",
        }
        out = self.flags(env={"SWARMBOX_PORTS": ",".join(table)})
        self.assertEqual([p for p in values(out, "-p") if not p.endswith(":7681")], list(table.values()))

    def test_invalid_ports_are_exit_2(self):
        specs = ("abc", "1.2.3:80:80", "999.1.1.1:80:80", "0", "70000", "1:2:3:4", "3000,", "0.0.0.0::80", "a.b.c.d:1:1")
        ps = self.many(*((["create-flags"], {"SWARMBOX_PORTS": s}) for s in specs))
        for spec, p in zip(specs, ps):
            self.assertEqual(p.returncode, 2, spec)
            self.assertEqual(p.stdout, "", spec)


class BrowserUrlParityTest(Base):
    def test_forms(self):
        table = {
            "1234": "http://host.containers.internal:1234",
            "192.168.1.100:9222": "http://192.168.1.100:9222",
            "chrome.lan:9222": "http://chrome.lan:9222",
            "http://chrome.lan:9222": "http://chrome.lan:9222",
            "https://chrome.lan/x": "https://chrome.lan/x",
        }
        for (given, want), out in zip(table.items(), self.many_flags(*({"SWARMBOX_BROWSER_URL": v} for v in table))):
            self.assertEqual([e for e in values(out, "-e") if e.startswith("SWARMBOX_BROWSER_URL=")], ["SWARMBOX_BROWSER_URL=" + want], given)

# ============================================================================ nothing unsafe, ever

class NeverUnsafeTest(Base):
    FORBIDDEN_PREFIXES = ("--network", "--net", "--privileged", "--pid=", "--ipc=", "--uts=", "--cap-add", "--userns=host",
                          "--security-opt=seccomp", "--device=/dev/mem")

    def check(self, p, env):
        self.assertEqual(p.returncode, 0, (env, p.stderr))
        lines = p.stdout.split("\n")[:-1]
        for l in lines:
            self.assertNotEqual(l, "--network=host", env)
            for pre in self.FORBIDDEN_PREFIXES:
                self.assertFalse(l.startswith(pre), (l, env))
            self.assertNotIn("host", [l] if l.startswith("--network") else [])
        explicit_all = "0.0.0.0" in env.get("SWARMBOX_PORTS", "")
        for pv in values(lines, "-p"):
            if pv.startswith("0.0.0.0:"):
                self.assertTrue(explicit_all, (pv, env))
                self.assertIn("all network interfaces", p.stderr)
            else:
                self.assertTrue(pv.startswith("127.0.0.1:") or explicit_all and pv.split(":")[0].count(".") == 3, (pv, env))

    def test_loop_over_key_combinations(self):
        self.make_helper("clasp\t43323\n")
        axes = [
            ("SWARMBOX_WEB", ["0", "1"]),
            ("SWARMBOX_HOST_ACCESS", ["0", "1"]),
            ("SWARMBOX_INIT", ["0", "1"]),
            ("SWARMBOX_TZ", ["local", "off", "Europe/Lisbon"]),
            ("SWARMBOX_PORTS", ["", "3000", "8080:80,3000", "0.0.0.0:80:80", "127.0.0.1:9:9"]),
            ("SWARMBOX_WITH", ["", "clasp", "claude,clasp"]),
            ("SWARMBOX_BROWSER_URL", ["", "9222", "h:1", "http://x:2"]),
            ("SWARMBOX_ENV_KEYS", ["", "A_ONE", "A_ONE,B_TWO"]),
            ("SWARMBOX_TEST_OS", ["Linux", "Darwin"]),
            ("SWARMBOX_NAME", [DEFAULT_NAME, "second"]),
        ]
        combos = list(itertools.product(*[[(k, v) for v in vs] for k, vs in axes]))
        random.Random(32).shuffle(combos)
        chosen = combos[:24]       # the product has 17280 combinations and one run costs a process: a seeded sample is enough
        os.makedirs(self.ws, exist_ok=True)
        envs = [dict(combo, A_ONE=CANARY, SWARMBOX_WORKSPACE=self.ws) for combo in chosen]
        for p, env in zip(self.many(*((["create-flags"], e) for e in envs)), envs):
            self.check(p, env)
        for k, vs in axes:      # the sample must have met every value of every axis (a changed seed or axis list could lose one)
            self.assertEqual({dict(c)[k] for c in chosen}, set(vs), k)

# ============================================================================ secrets

class SecretsTest(Base):
    # the labels of a box with other ports: without labels there is nothing to explain
    EXPLAIN = ["fingerprint", "--explain", "--label=swarmbox.fingerprint=old", "--label=swarmbox.ports=127.0.0.1:1:1"]

    def test_the_cloudflare_token_never_appears(self):
        os.makedirs(self.ws, exist_ok=True)
        h_cfg = os.path.join(self.tmp, "h-cfgtok")
        cf = os.path.join(h_cfg, ".config", "swarmbox", "config")
        os.makedirs(os.path.dirname(cf), exist_ok=True)
        with open(cf, "w") as fh:
            fh.write("CLOUDFLARE_TUNNEL_TOKEN=" + TOKEN + "\n")
        os.chmod(cf, 0o600)
        cmds = (["create-flags"], ["fingerprint"], self.EXPLAIN)
        calls = [(a, e) for a in cmds for e in ({"SWARMBOX_CLOUDFLARE_TUNNEL_TOKEN": TOKEN}, {"HOME": h_cfg})]
        for call, p in zip(calls, self.many(*calls)):
            self.assertTrue(p.stdout, call)
            self.assertNotIn(TOKEN, p.stdout + p.stderr, call)

    def test_env_keys_values_never_appear_but_the_hash_follows_them(self):
        os.makedirs(self.ws, exist_ok=True)
        env = {"SWARMBOX_ENV_KEYS": "MY_SECRET,OTHER", "MY_SECRET": CANARY}
        changed = dict(env, MY_SECRET=CANARY + "2")
        unrelated = dict(env, UNRELATED="x")
        calls = (
            (["create-flags"], env),
            (["fingerprint"], env),
            (self.EXPLAIN, env),
            (["fingerprint"], changed),
            (["fingerprint"], unrelated),
        )
        p_cf, p_fp, p_ex, p_chg, p_unr = self.many(*calls)
        self.assertIn("`PORTS` changed", p_ex.stdout)
        self.assertNotIn(CANARY, "\n".join(p.stdout + p.stderr for p in (p_cf, p_fp, p_ex)))
        self.assertEqual(p_cf.returncode, 0, p_cf.stderr)
        out = p_cf.stdout.split("\n")[:-1] if p_cf.stdout else []
        self.assertIn("MY_SECRET", values(out, "-e"))
        want = env_hash([("MY_SECRET", CANARY), ("OTHER", None)])
        self.assertIn(("--label", "swarmbox.env-hash=" + want), pairs_of(out))
        # a changed value changes the env-hash and the fingerprint; an unrelated variable changes neither
        for p in (p_fp, p_chg, p_unr):
            self.assertEqual(p.returncode, 0, p.stderr)
        self.assertNotEqual(p_fp.stdout.strip(), p_chg.stdout.strip())
        self.assertEqual(p_fp.stdout.strip(), p_unr.stdout.strip())

    def test_an_env_name_cannot_override_the_box_variables_we_set(self):
        # ENV_KEYS entries come before the SWARMBOX_* ones, so the last -e wins and it is ours
        out = self.flags(env={"SWARMBOX_ENV_KEYS": "SWARMBOX_WEB", "SWARMBOX_WEB": "0"})
        es = values(out, "-e")
        self.assertLess(es.index("SWARMBOX_WEB"), es.index("SWARMBOX_WEB=0"))


# ============================================================================ fingerprint

class FingerprintTest(Base):
    def test_matches_an_independent_computation(self):
        want = fingerprint(self.fp_lines(), env_hash([]))
        self.assertEqual(self.fp(), want)

    def test_unchanged_by_runtime_only_keys_and_secrets(self):
        os.makedirs(self.ws, exist_ok=True)
        env = {"SWARMBOX_STARSHIP": "0", "SWARMBOX_UPDATE_CHECK": "0", "SWARMBOX_ADDONS_DIR": "/x", "SWARMBOX_WEB_DOMAIN": "x.example",
               "SWARMBOX_WEB_HOSTNAME": "h", "SWARMBOX_CLOUDFLARED_IMAGE": "img", "SWARMBOX_CLOUDFLARE_TUNNEL_TOKEN": TOKEN, "SWARMBOX_UNKNOWN": "1"}
        self.assertEqual(self.fp(env=env), fingerprint(self.fp_lines(), env_hash([])))


class ExplainTest(Base):
    def labels_of(self, env=None, cfg=None):
        out = self.flags(env=env, cfg=cfg)
        return ["--label=" + v for v in values(out, "--label")]

    def explain(self, labels, env=None, cfg=None):
        p = self.run_h("fingerprint", "--explain", *labels, env=env, cfg=cfg)
        return p

    def test_same_configuration_prints_the_hash_only_and_exits_0(self):
        os.makedirs(self.ws, exist_ok=True)
        labels, want = self.labels_of(), fingerprint(self.fp_lines(), env_hash([]))
        p = self.explain(labels)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertEqual(p.stdout.strip(), want)

    def test_ports_difference_uses_the_d30_wording(self):
        os.makedirs(self.ws, exist_ok=True)
        labels = self.labels_of(env={"SWARMBOX_PORTS": "3000"})
        want = fingerprint(self.fp_lines({"PORTS": "127.0.0.1:3000:3000,127.0.0.1:8080:8080"}), env_hash([]))
        p = self.explain(labels, env={"SWARMBOX_PORTS": "3000,8080"})
        self.assertEqual(p.returncode, 1)
        lines = p.stdout.strip().split("\n")
        self.assertEqual(lines[0], want)
        self.assertIn("`PORTS` changed: box has 127.0.0.1:3000:3000, config has 127.0.0.1:3000:3000,127.0.0.1:8080:8080; "
                      "run `swarmbox reset` to apply", lines[1:])
        self.assertEqual(len(lines), 2)

# ============================================================================ workspace checks

class WorkspaceTest(Base):
    def test_a_missing_workspace_is_created_with_one_message(self):
        ws = os.path.join(self.tmp, "a", "b", "ws")     # a missing parent is created too
        p = self.cf(env={"SWARMBOX_WORKSPACE": ws})
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertTrue(os.path.isdir(ws))
        msgs = [l for l in p.stderr.split("\n") if "created" in l]
        self.assertEqual(msgs, ["swarmbox: created the workspace folder %s" % ws])
        p = self.cf(env={"SWARMBOX_WORKSPACE": ws})
        self.assertNotIn("created", p.stderr)

    # --- WSL, with a fake /proc/version; nothing under /mnt is ever created by these tests
    def set_wsl(self, on):
        self.procversion = os.path.join(self.tmp, "proc-version")
        with open(self.procversion, "w") as f:
            f.write((WSL_VERSION if on else PLAIN_VERSION) + "\n")

    def test_wsl_refuses_a_windows_drive_workspace_with_the_d34_text(self):
        self.set_wsl(True)
        wss = ("/mnt/c/Users/me/swarmbox", "/mnt/d/x", "/mnt/C/Users", "/mnt/c", "/mnt/z/deep/er/path")
        ps = self.many(*((["create-flags"], {"SWARMBOX_WORKSPACE": ws}) for ws in wss))
        for ws, p in zip(wss, ps):
            self.assertEqual(p.returncode, 4, ws)
            self.assertEqual(p.stdout, "", ws)
            self.assertEqual(p.stderr.strip(), WINDOWS_DRIVE_MSG % ws, ws)
        self.assertFalse(os.path.exists("/mnt/z"))

class SourceRulesTest(unittest.TestCase):
    def test_no_bashisms_in_the_new_code(self):
        with open(HELPER_SRC) as f:
            src = f.read()
        code = [l for l in src.split("\n") if not l.lstrip().startswith("#")]
        text = "\n".join(code)
        for bad in ("[[ ", " ]]", "echo -e", "read -s", "<<<", "$'", "declare ", "mapfile", "readarray", "${!", "=~"):
            self.assertNotIn(bad, text, bad)
        import re
        self.assertIsNone(re.search(r"(^|[;{(&|]\s*)local\s+[A-Za-z_]", text, re.M), "local")

if __name__ == "__main__":
    unittest.main()
