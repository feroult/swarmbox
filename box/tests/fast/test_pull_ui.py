"""The progress line of a pull (ui_pull in container/host/swarmbox-host): drawn only for a person at a terminal, from the bytes Podman
has downloaded and the total the registry reports, with fallbacks that never leave a pull without feedback.

The functions are cut out of the real script and run by `sh` under a pseudo-terminal, with a fake `podman` (a pull that grows a file in a
fake temporary folder over a second) and a fake `curl` (a token, an index and an image manifest). Nothing touches the network or a real
Podman. A pull is a second of real time (the line is redrawn every quarter of a second), so the tests that are about how the line
looks call the drawing functions directly and only five of them run a whole pull; the pulls of one class run side by side, each in
its own folder (a pull is mostly sleeps). Run with: python3 tests/fast/test_pull_ui.py
"""
import atexit
import concurrent.futures
import os
import re
import select
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
from helpers import ROOT, DEFAULT_IMAGE_REPO  # noqa: E402

REF = DEFAULT_IMAGE_REPO + ":2.0"

HOST = os.path.join(ROOT, "container", "host", "swarmbox-host")

FAKE_PODMAN = """#!/bin/sh
case $1 in
    info) echo "$FAKE_TMP" ;;
    pull)
        [ -z "${FAKE_PULL_FAIL:-}" ] || { echo "Trying to pull $2..." >&2; echo "Error: initializing source: connection refused" >&2; exit 125; }
        [ -z "${FAKE_SKIP_BLOB:-}" ] || echo "Copying blob sha256:$FAKE_SKIP_BLOB skipped: already exists" >&2
        mkdir -p "$FAKE_TMP/container_images_storage1"
        # the download waits (10 s at most) for the test to have seen the first line drawn: on a loaded machine the first tick can come after it
        if [ -n "${FAKE_HEAD_UNTIL:-}" ]; then
            i=0
            while [ ! -e "$FAKE_HEAD_UNTIL" ] && [ "$i" -lt 1000 ]; do sleep 0.01; i=$((i + 1)); done
        fi
        i=0
        while [ "$i" -lt "${FAKE_STEPS:-4}" ]; do
            dd if=/dev/zero bs=1024 count="${FAKE_KIB:-192}" >> "$FAKE_TMP/container_images_storage1/blob" 2> /dev/null
            sleep "${FAKE_STEP_SLEEP:-0.03}"
            i=$((i + 1))
        done
        [ -z "${FAKE_WRITE_MANIFEST:-}" ] || echo "Writing manifest to image destination" >&2
        sleep "${FAKE_TAIL:-0}"
        # the end of the pull waits (10 s at most) for the test to have seen what it looks for on the line: a loaded machine draws late
        if [ -n "${FAKE_TAIL_UNTIL:-}" ]; then
            i=0
            while [ ! -e "$FAKE_TAIL_UNTIL" ] && [ "$i" -lt 1000 ]; do sleep 0.01; i=$((i + 1)); done
        fi
        rm -rf "$FAKE_TMP/container_images_storage1"
        ;;
esac
"""

# The layers add up to 768 KiB, and the fake pull grows exactly that much (4 steps of 192 KiB): the line caps at 99% until the pull ends.
FAKE_CURL = """#!/bin/sh
case "$*" in
    *ghcr.io/token*) echo '{"token":"abc"}' ;;
    *manifests/sha256:*) echo '{"schemaVersion":2,"config":{"size":1500},"layers":[{"digest":"sha256:1111222233334444","size":196608},{"digest":"sha256:5555666677778888","size":589824}]}' ;;
    *manifests/*) echo '{"manifests":[{"mediaType":"x","digest":"sha256:aaa111","size":1,"platform":{"architecture":"amd64","os":"linux"}},{"mediaType":"x","digest":"sha256:bbb222","size":1,"platform":{"architecture":"arm64","os":"linux"}}]}' ;;
esac
"""


def functions():
    """The part of the script from ui_setup to the end of pull_image, plus show_err."""
    with open(HOST) as f:
        text = f.read()
    a = text.index("# ---------------------------------------------------------------- the pull, for a person at a terminal")
    b = text.index("# A missing image is pulled, never built.")
    m = re.search(r"^show_err\(\) .*$", text, re.M)
    return m.group(0) + "\n" + text[a:b]


# The programs the functions and the fakes run, and nothing else: the PATH of a pull is its fake bin and a folder of links to these, so a real
# podman or curl can never be reached (with /usr/bin on the PATH, a fake that could not be exec'd - "text file busy" while another thread forked -
# made sh go on to the real podman, which asked the real registry).
PROGRAMS = ("awk", "basename", "bash", "cat", "chmod", "cp", "cut", "dash", "date", "dd", "dirname", "du", "env", "expr", "false", "grep", "head", "id",
         "kill", "ln", "ls", "mkdir", "mktemp", "mv", "printf", "rm", "sed", "sh", "sleep", "sort", "stat", "tail", "tee", "tput", "tr", "true", "uname", "wc")
_progs = []


def progs_dir():
    """The folder of links to PROGRAMS, made once per process (in the main thread: a Scenario is never made in a thread)."""
    if not _progs:
        d = tempfile.mkdtemp(prefix="swarmbox-test-pullui-progs.")
        atexit.register(shutil.rmtree, d, True)
        for name in PROGRAMS:
            real = shutil.which(name, path="/usr/bin" + os.pathsep + "/bin")
            if real:
                os.symlink(real, os.path.join(d, name))
        _progs.append(d)
    return _progs[0]


class Scenario:
    """The fakes and the runners, in a folder of their own (removed by close()). Made in the main thread, before any pull starts: a fake
    that is being written while another thread forks cannot be exec'd."""

    def __init__(self):
        self.path = None
        self.tmp = tempfile.mkdtemp(prefix="swarmbox-test-pullui.")
        self.bin = os.path.join(self.tmp, "bin")
        os.mkdir(self.bin)
        for name, body in (("podman", FAKE_PODMAN), ("curl", FAKE_CURL)):
            p = os.path.join(self.bin, name)
            with open(p, "w") as f:
                f.write(body)
            os.chmod(p, os.stat(p).st_mode | stat.S_IXUSR)
        self.funcs = os.path.join(self.tmp, "funcs.sh")
        with open(self.funcs, "w") as f:
            f.write(functions())
        self.faketmp = os.path.join(self.tmp, "vartmp")
        os.mkdir(self.faketmp)
        self.path = self.bin + os.pathsep + progs_dir()
        for prog in ("podman", "curl"):   # fail loudly rather than ever reach a real Podman or registry
            found = [d for d in self.path.split(os.pathsep) if os.path.exists(os.path.join(d, prog))]
            assert found == [self.bin], "%s would not be the fake: %r" % (prog, found)

    def close(self):
        shutil.rmtree(self.tmp, True)

    def fail_curl(self):
        """A registry that cannot be reached."""
        with open(os.path.join(self.bin, "curl"), "w") as f:
            f.write("#!/bin/sh\nexit 22\n")
        os.chmod(os.path.join(self.bin, "curl"), 0o755)

    def sh(self, script, tty=True, until=None, head=None, **env):
        """Run a script of sh that has the functions of the host script loaded, under a pseudo-terminal (or with a pipe):
        returns (exit status, output bytes). until: a regex of bytes; the fake pull does not end before the output matched it.
        head: a regex of bytes; the fake pull does not start its download before the output matched it."""
        go, started = os.path.join(self.tmp, "seen"), os.path.join(self.tmp, "started")
        if until is not None:
            env["FAKE_TAIL_UNTIL"] = go
        if head is not None:
            env["FAKE_HEAD_UNTIL"] = started
        base = {"PATH": self.path, "FAKE_TMP": self.faketmp, "TERM": "xterm-256color",
                "LANG": "C.UTF-8", "TMPDIR": self.tmp, "HOME": self.tmp}
        base.update(env)
        script = '. "%s"; UP_BG=; UP_ERRF=; %s' % (self.funcs, script)
        if not tty:
            r = subprocess.run(["sh", "-c", script], env=base, capture_output=True)
            return r.returncode, r.stdout + r.stderr
        # a pseudo-terminal on all three (no fork of this process: pulls of one class run from threads side by side)
        fd, slave = os.openpty()
        try:
            p = subprocess.Popen(["sh", "-c", script], env=base, stdin=slave, stdout=slave, stderr=slave, start_new_session=True)
        finally:
            os.close(slave)
        out = b""
        try:
            while True:
                r, _, _ = select.select([fd], [], [], 30)
                if not r:
                    break
                try:
                    chunk = os.read(fd, 65536)
                except OSError:
                    break
                if not chunk:
                    break
                out += chunk
                if until is not None and not os.path.exists(go) and re.search(until, out):
                    open(go, "w").close()
                if head is not None and not os.path.exists(started) and re.search(head, out):
                    open(started, "w").close()
        finally:
            os.close(fd)
        return p.wait(), out

    def run_pull(self, tty=True, until=None, head=None, **env):
        """pull_image of the whole flow, then the status and the message it set."""
        env.setdefault("SWARMBOX_TEST_PULL_TICK", "0.02")
        return self.sh('pull_image %s; rc=$?; echo "[rc=$rc msg=$PULL_MSG]"; exit $rc' % REF, tty=tty, until=until, head=head, **env)

    def draw(self, script, **env):
        """Output of the drawing functions with the setup of a UTF-8 terminal, colors on and 80 columns, `script` run after it."""
        setup = 'UI_ESC=$(printf "\\033"); UI_COLOR=1; UI_COLS=${UI_COLS:-80}; UI_ON=#; UI_OFF=-; UI_OK=ok; UI_DOT=.; ui_tick=3; '
        return self.sh(setup + script, tty=False, **env)[1].decode()



def plain(out):
    """The text of the line without escape sequences."""
    return re.sub(rb"\x1b\[[0-9;?]*[A-Za-z]", b"", out).decode("utf-8", "replace")


def run_side_by_side(cls, pulls, prepare=None):
    """Run each pull of `pulls` ({name: fn(Scenario)}) in a fresh Scenario, side by side; cls.res[name] is what fn returned. The Scenarios
    are made, and prepare[name](Scenario) is run, in this thread before any pull starts: the threads only run pulls, with their own env."""
    scs = {}
    try:
        for k in pulls:
            scs[k] = Scenario()
            if prepare and k in prepare:
                prepare[k](scs[k])
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(pulls)) as ex:
            futs = {k: ex.submit(fn, scs[k]) for k, fn in pulls.items()}
            cls.res = {k: f.result() for k, f in futs.items()}
    finally:
        for sc in scs.values():
            sc.close()


class PullUiCase(unittest.TestCase):
    """A Scenario per test; the whole pulls are in three classes that the runner runs side by side."""

    def setUp(self):
        self.sc = Scenario()
        self.addCleanup(self.sc.close)
        self.sh, self.draw = self.sc.sh, self.sc.draw

    plain = staticmethod(plain)


class WholePull(unittest.TestCase):
    """The whole flow on a terminal: a real pull of a fraction of a second."""

    @classmethod
    def setUpClass(cls):
        run_side_by_side(cls, {
            # the environment is the hostile one: a Starship shell and the icons switch must not bring a Nerd Font glyph in
            "hostile": lambda sc: sc.run_pull(until=rb"\d%", STARSHIP_SHELL="bash", SWARMBOX_ICONS="1"),
            "no_total": lambda sc: sc.run_pull(FAKE_STEPS="2"),
        }, prepare={"no_total": Scenario.fail_curl})

    def test_a_terminal_gets_the_line_with_a_percent_that_only_grows_and_ends_on_a_done_line(self):
        rc, out = self.res["hostile"]
        text = plain(out)
        self.assertEqual(rc, 0, text)
        self.assertRegex(text, r"\d+/\d+ MB")
        self.assertIn("pulled %s \u00b7 " % REF, text)
        self.assertIn("\u2713", text)
        self.assertIn("\u25b0", text)
        self.assertNotIn("Trying to pull", text, "Podman's own output stays out of the line")
        pcts = [int(x) for x in re.findall(r"(\d+)%", text.replace("\r", "\n"))]
        self.assertTrue(pcts, "no percent was drawn")
        self.assertEqual(pcts, sorted(pcts))
        self.assertLessEqual(max(pcts), 99, "the line caps at 99% until the pull ends")
        # private-use characters are where the powerline arrows and the icons live
        icons = sorted({hex(ord(c)) for c in out.decode("utf-8", "replace") if 0xE000 <= ord(c) <= 0xF8FF or ord(c) >= 0xF0000})
        self.assertEqual(icons, [])
        self.assertIn(b"\x1b[38;5;141m", out, "a 256-color terminal gets the 256-color violet")
        self.assertNotIn(b";2;167;139;250", out)

    def test_without_a_total_the_bar_sweeps_and_shows_no_percent(self):
        rc, out = self.res["no_total"]   # a registry that cannot be reached
        text = plain(out)
        self.assertEqual(rc, 0, text)
        self.assertNotRegex(text.split("pulled")[0], r"\d+%")
        self.assertIn("pull", text)


class WholePullUnpack(unittest.TestCase):
    """The whole flow on a terminal: the unpack after the download."""

    @classmethod
    def setUpClass(cls):
        run_side_by_side(cls, {
            # the whole download is one step: it starts once the line was drawn as pull (a loaded machine could draw its first tick after it)
            "unpack": lambda sc: sc.run_pull(until=b"unpack", head=b"pull  ", FAKE_STEPS="1", FAKE_KIB="768"),
            # 196608 B (192 KiB, 25%) is already cached and skipped; Podman only downloads the remaining 576 KiB (75%).
            "skipped": lambda sc: sc.run_pull(until=b"unpack", FAKE_SKIP_BLOB="1111222233334444", FAKE_STEPS="3", FAKE_KIB="192"),
        })

    def test_when_the_download_is_over_and_the_pull_is_still_writing_the_label_says_unpack(self):
        _, out = self.res["unpack"]
        text = plain(out)
        self.assertIn("unpack", text)
        self.assertLess(text.index("pull "), text.index("unpack"), "the line starts as pull")

    def test_skipped_cached_layers_still_reach_99_percent_and_unpack(self):
        rc, out = self.res["skipped"]
        text = plain(out)
        self.assertEqual(rc, 0, text)
        pcts = [int(x) for x in re.findall(r"(\d+)%", text.replace("\r", "\n"))]
        self.assertTrue(pcts, "no percent was drawn")
        self.assertEqual(pcts, sorted(pcts))
        self.assertEqual(max(pcts), 99, "skipped layers must count toward the total so the pull reaches 99%%: %r" % pcts)
        self.assertIn("unpack", text)


class PullFallbacks(unittest.TestCase):
    """The whole flow: a failed pull, and the cases that leave Podman's own output or draw nothing."""

    ENVS = ({"SWARMBOX_PROGRESS": "plain"}, {"TERM": "dumb"})

    @classmethod
    def setUpClass(cls):
        pulls = {
            "failed": lambda sc: sc.run_pull(FAKE_PULL_FAIL="1"),
            "no_tty": lambda sc: sc.run_pull(tty=False, FAKE_STEPS="1"),
        }
        for i, env in enumerate(cls.ENVS):
            pulls["own_%d" % i] = lambda sc, env=env: sc.run_pull(FAKE_STEPS="1", **env)
        run_side_by_side(cls, pulls)

    def test_a_failed_pull_shows_the_last_lines_of_podmans_error_and_returns_them(self):
        rc, out = self.res["failed"]
        text = plain(out)
        self.assertNotEqual(rc, 0)
        self.assertIn("Error: initializing source: connection refused", text)
        self.assertIn("msg=Error: initializing source: connection refused", text)
        self.assertNotIn("pulled ghcr.io", text)

    def test_swarmbox_progress_plain_and_a_dumb_terminal_leave_podmans_own_output(self):
        for i, env in enumerate(self.ENVS):
            rc, out = self.res["own_%d" % i]
            text = plain(out)
            self.assertEqual(rc, 0, text)
            self.assertNotIn("pulled ghcr.io", text, env)

    def test_without_a_terminal_it_is_quiet_and_draws_nothing(self):
        rc, out = self.res["no_tty"]
        self.assertEqual(rc, 0, out)
        self.assertEqual(out.decode().strip(), "[rc=0 msg=]")



class LineLooks(PullUiCase):
    """How the line looks: the functions called directly."""

    def test_no_color_has_no_color_escapes_and_no_utf8_locale_gives_ascii(self):
        show = 'ui_setup; echo "UI=$UI COLOR=$UI_COLOR ON=$UI_ON OK=$UI_OK"; ui_bar 50; echo; ui_done_line %s 5 ""' % REF
        _, out = self.sh(show, NO_COLOR="1")
        self.assertIn(b"UI=1 COLOR=0", out)
        self.assertNotRegex(out, rb"\x1b\[[0-9;]*m")
        _, out = self.sh(show, LANG="C", LC_ALL="C")
        text = self.plain(out)
        self.assertIn("ON=# OK=ok", text)
        self.assertIn("ok pulled", text)
        self.assertNotIn("\u25b0", text)

    def test_truecolor_gets_its_sequences_the_filled_part_is_violet_and_the_rest_dark_gray(self):
        out = self.draw("ui_bar 50", COLORTERM="truecolor")
        self.assertIn("\x1b[38;2;167;139;250m", out, "the violet of the filled bar")
        self.assertIn("\x1b[38;2;63;63;70m", out, "the part of the bar still to come")
        self.assertNotRegex(out, r"\x1b\[48;", "no background anywhere: the line is words and a bar")

    def test_a_narrow_terminal_drops_the_right_hand_blocks(self):
        for cols, mb, speed in (("50", False, False), ("60", True, False), ("80", True, True)):
            line = self.plain(self.draw("ui_draw_pull 40 3 10000000 2 7 pull", UI_COLS=cols).encode())
            self.assertEqual(bool(re.search(r"3/10 MB", line)), mb, cols)
            self.assertEqual("MB/s" in line, speed, cols)

    def test_indeterminate_bar_is_always_four_cells_and_label_keeps_bar_aligned(self):
        bars = self.plain(self.draw("for ui_tick in %s; do ui_bar -1; echo; done" % " ".join(map(str, range(1, 26)))).encode()).splitlines()
        self.assertEqual(len(bars), 25)
        for tick, bar in enumerate(bars, 1):
            self.assertEqual(len(bar), 16, tick)
            self.assertEqual(bar.count("#"), 4, "tick %d: %r" % (tick, bar))
        pull_line = self.plain(self.draw("ui_draw_pull 40 3 10000000 2 7 pull").encode())
        unpack_line = self.plain(self.draw("ui_draw_pull 99 10 10000000 0 9 unpack").encode())
        self.assertEqual(pull_line.index("#"), unpack_line.index("#"), "bar column must not jump between pull and unpack")
        indet_line = self.plain(self.draw("ui_draw_pull -1 0 '' 0 0 pull").encode())
        self.assertNotIn("   0 MB", indet_line, "indeterminate line should not have a 3-space gap before MB")


if __name__ == "__main__":
    unittest.main()
