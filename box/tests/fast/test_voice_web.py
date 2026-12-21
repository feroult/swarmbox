"""How the web server decides on the voice front, how the addon follows `swarmbox update`, and the Studio's voice client.

Real programs: container/scripts/swarmbox-web.sh with the real herdr backend (container/scripts/mux/herdr.sh) over a fake hc, a fake web
server and a fake `swarmbox-voice` that record their arguments, the real
swarmbox-addon.sh (its `where` command and `prepare`) over the real manifests of container/addons, and the real voice prepare.sh. Everything
lives in a mktemp tree; nothing is served. The client (public/app/voice.js) runs under node with a fake page, microphone and fetch. Run with: python3 -W error tests/fast/test_voice_web.py
"""
import ast
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import voice_support  # noqa: E402
from helpers import ROOT  # noqa: E402

ADDON_SH = os.path.join(ROOT, "container", "scripts", "swarmbox-addon.sh")
WEB = os.path.join(ROOT, "container", "scripts", "swarmbox-web.sh")
DIRS_SH = os.path.join(ROOT, "container", "scripts", "dirs.sh")
MUX_DIR = os.path.join(ROOT, "container", "scripts", "mux")
ADDONS = os.path.join(ROOT, "container", "addons")
VOICE = voice_support.VOICE
APP = os.path.join(ROOT, "container", "web", "herdr", "public", "app")
FAKE_VOICE = '#!/bin/sh\nprintf "%s\\n" "$@" > "$FAKE_DIR/voice.argv"\n'


def read(path):
    with open(path) as f:
        return f.read()


def write_exec(path, text):
    with open(path, "w") as f:
        f.write(text)
    os.chmod(path, 0o755)


# a herdr-core that is up with one live terminal, and a web server that records its arguments
FAKE_HC = '#!/bin/sh\ncase "$1" in server) exit 0 ;; ls) echo \'[{"address":"t1","state":"live"}]\' ;; *) echo \'{"address":"t1"}\' ;; esac\n'
FAKE_SERVER = '#!/bin/sh\nprintf "%s\\n" "$@" > "$FAKE_DIR/server.argv"\n'


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="voice-web-")
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        j = lambda *p: os.path.join(self.tmp, *p)  # noqa: E731
        self.home, self.fake, self.lib, self.run_dir = j("home"), j("fake"), j("lib"), j("run")
        for d in (self.home, self.fake, self.lib, self.run_dir):
            os.makedirs(d)
        os.symlink(DIRS_SH, os.path.join(self.lib, "dirs.sh"))
        os.symlink(MUX_DIR, os.path.join(self.lib, "mux"))
        write_exec(os.path.join(self.fake, "hc"), FAKE_HC)
        self.server = os.path.join(self.fake, "server.mjs")
        write_exec(self.server, FAKE_SERVER)
        write_exec(os.path.join(self.fake, "swarmbox-addon"), '#!/bin/sh\nexec bash "%s" "$@"\n' % ADDON_SH)
        self.addons = os.path.join(self.home, ".local", "share", "swarmbox", "addons")
        self.prefix = os.path.join(self.addons, "voice", "1.9.5")

    def env(self, **extra):
        e = {"PATH": self.fake + ":/usr/bin:/bin", "HOME": self.home, "FAKE_DIR": self.tmp, "SWARMBOX_TEST_LIB": self.lib,
             "SWARMBOX_TEST_RUN_DIR": self.run_dir, "SWARMBOX_TEST_WEB_PORT": "29541",
             "SWARMBOX_TEST_WEB_IFACE": "lo", "LANG": "C.UTF-8", "SWARMBOX_TEST_IMAGE_ADDONS": ADDONS,
             "SWARMBOX_TEST_HC_BIN": os.path.join(self.fake, "hc"), "SWARMBOX_TEST_HERDR_WEB": self.server,
             "SWARMBOX_TEST_IMAGE_STATE": os.path.join(self.tmp, "image-state"), "SWARMBOX_TEST_HOST_DIR": os.path.join(self.tmp, "host"),
             "SWARMBOX_TEST_USER_ADDONS": os.path.join(self.tmp, "user-addons"), "SWARMBOX_TEST_LOCK": os.path.join(self.tmp, "addons.lock"),
             "SWARMBOX_TEST_ARCH": "amd64", "TMPDIR": self.tmp, **voice_support.NO_DOWNLOADS}
        e.update(extra)
        return e

    def web(self, mode, **extra):
        return subprocess.run(["bash", WEB, mode], env=self.env(**extra), capture_output=True, text=True, timeout=60, cwd=self.tmp)

    def addon(self, *args, **extra):
        return subprocess.run(["bash", ADDON_SH, *args], env=self.env(**extra), capture_output=True, text=True, timeout=60, cwd=self.tmp)

    def install_fake(self, root=None, with_front=True):
        """A complete install of voice (.swarmbox-env, current link, launcher) with, unless with_front is False, the front."""
        prefix = self.prefix if root is None else os.path.join(root, "voice", "1.9.5")
        shutil.copytree(VOICE, prefix, ignore=shutil.ignore_patterns("__pycache__", "install.sh", "prepare.sh", "addon.conf"))
        os.makedirs(os.path.join(prefix, "bin"))
        write_exec(os.path.join(prefix, "bin", "swarmbox-voice"), FAKE_VOICE)
        with open(os.path.join(prefix, ".swarmbox-env"), "w") as f:
            f.write("ARCH=amd64\nVERSION=1.9.5\n")
        if not with_front:
            os.remove(os.path.join(prefix, "lib", "swarmbox_voice", "front.py"))
        os.symlink("1.9.5", os.path.join(os.path.dirname(prefix), "current"))
        return prefix

    def server_argv(self):
        return read(os.path.join(self.tmp, "server.argv")).splitlines()

    def voice_argv(self):
        return read(os.path.join(self.tmp, "voice.argv")).splitlines()


class WhereTests(Base):
    def test_not_installed_is_exit_1_and_prints_nothing(self):
        r = self.addon("where", "voice", "swarmbox-voice")
        self.assertEqual((r.returncode, r.stdout), (1, ""))

    def test_installed_prints_the_real_program(self):
        self.install_fake()
        r = self.addon("where", "voice", "swarmbox-voice")
        self.assertEqual((r.returncode, r.stdout), (0, os.path.join(self.addons, "voice", "current", "bin", "swarmbox-voice") + "\n"), r.stderr)

    def test_the_image_level_install_counts_too(self):
        self.install_fake(root=os.path.join(self.tmp, "image-state"))
        self.assertEqual(self.addon("where", "voice", "swarmbox-voice").returncode, 0)

    def test_an_incomplete_install_and_bad_arguments_are_exit_1_or_64(self):
        os.makedirs(os.path.join(self.prefix, "bin"))
        os.symlink("1.9.5", os.path.join(self.addons, "voice", "current"))   # no .swarmbox-env: not complete
        self.assertEqual(self.addon("where", "voice", "swarmbox-voice").returncode, 1)
        self.assertEqual(self.addon("where", "voice", "other").returncode, 1)
        self.assertEqual(self.addon("where", "nosuch", "x").returncode, 1)
        self.assertEqual(self.addon("where", "voice").returncode, 64)
        self.assertEqual(self.addon("where", "../x", "y").returncode, 64)

    def test_where_never_installs_anything(self):
        self.addon("where", "voice", "swarmbox-voice")
        self.assertFalse(os.path.exists(self.addons))


class Disabled(Base):
    """No front: the web server itself is on the web port."""

    def check_plain(self, **extra):
        r = self.web("run", **extra)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.server_argv(), ["-p", "29541", "-i", "lo"])
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "voice.argv")))

    def test_not_installed(self):
        self.check_plain()

    def test_installed_but_the_setting_is_off(self):
        self.install_fake()
        self.check_plain(SWARMBOX_VOICE_WEB="0")

    def test_installed_without_the_front_in_it_yet(self):
        self.install_fake(with_front=False)
        self.check_plain()

    def test_no_swarmbox_addon_at_all(self):
        self.install_fake()
        os.remove(os.path.join(self.fake, "swarmbox-addon"))
        self.check_plain()

    def test_render_is_gone(self):
        self.assertEqual(self.web("render").returncode, 2)


class Enabled(Base):
    def setUp(self):
        super().setUp()
        self.install_fake()

    def test_run_execs_the_front_with_the_web_server_command_after_the_dashes(self):
        r = self.web("run")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "server.argv")), "the server is started by the front, not exec'd")
        argv = self.voice_argv()
        self.assertEqual(argv, ["front", "--listen", "lo:29541", "--server-port", "7680", "--", self.server, "-p", "29541", "-i", "lo"])

    def test_the_default_front_address_is_every_interface_on_7681(self):
        r = subprocess.run(["bash", WEB, "run"], env={k: v for k, v in self.env().items() if k not in ("SWARMBOX_TEST_WEB_PORT", "SWARMBOX_TEST_WEB_IFACE")},
                           capture_output=True, text=True, timeout=60)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.voice_argv()[:3], ["front", "--listen", "0.0.0.0:7681"])

    def test_test_ports_are_passed(self):
        self.web("run", SWARMBOX_TEST_WEB_SERVER_PORT="29542", SWARMBOX_TEST_VOICE_PORT="29543")
        argv = self.voice_argv()
        self.assertEqual(argv[argv.index("--server-port") + 1], "29542")
        self.assertEqual(argv[argv.index("--service-listen") + 1], "127.0.0.1:29543")

    def test_explicit_on_is_enabled_too(self):
        self.assertEqual(self.web("run", SWARMBOX_VOICE_WEB="1").returncode, 0)
        self.assertEqual(self.voice_argv()[0], "front")


class PrepareCase(Base):
    """`swarmbox update` brings a new image with the same whisper.cpp version: the install keeps its files, prepare refreshes them."""

    def setUp(self):
        super().setUp()
        self.install_fake()
        self.old_lib = os.path.join(self.prefix, "lib", "swarmbox_voice")

    def staleness(self):
        # an old service: no front, an old server, the page parts of the old ttyd web terminal, the planners folder of an install from
        # before voice became an input
        os.remove(os.path.join(self.old_lib, "front.py"))
        with open(os.path.join(self.old_lib, "server.py"), "a") as f:
            f.write("# old\n")
        os.makedirs(os.path.join(self.prefix, "web"))
        with open(os.path.join(self.prefix, "web", "page.js"), "w") as f:
            f.write("old page")
        os.makedirs(os.path.join(self.prefix, "planners"))
        with open(os.path.join(self.prefix, "planners", "planner-gone"), "w") as f:
            f.write("x")


class PrepareTests(PrepareCase):
    """The refresh of the files of the install."""

    def test_prepare_refreshes_lib_from_the_image_copy_and_drops_the_old_planners_and_page(self):
        self.staleness()
        r = self.addon("prepare")
        self.assertEqual(r.returncode, 0, r.stderr)
        same = subprocess.run(["diff", "-rq", "-x", "__pycache__", os.path.join(VOICE, "lib"), os.path.join(self.prefix, "lib")], capture_output=True, text=True)
        self.assertEqual(same.stdout, "")
        self.assertFalse(os.path.exists(os.path.join(self.prefix, "web")), "the page parts of an old install are removed")
        self.assertFalse(os.path.exists(os.path.join(VOICE, "web")), "and the image has none")
        self.assertFalse(os.path.exists(os.path.join(self.prefix, "planners")), "the planners of an old install are removed")
        self.assertFalse(os.path.exists(os.path.join(VOICE, "planners")), "and the image has none")
        self.assertEqual(sorted(f for f in os.listdir(self.prefix) if f.startswith(".")), [".swarmbox-env"], "no scratch folder is left")

    def test_it_leaves_whisper_the_models_and_the_launcher_alone(self):
        for rel in ("libexec/whisper-cli", "models/ggml-tiny.bin"):
            os.makedirs(os.path.dirname(os.path.join(self.prefix, rel)), exist_ok=True)
            with open(os.path.join(self.prefix, rel), "w") as f:
                f.write("keep " + rel)
        launcher = read(os.path.join(self.prefix, "bin", "swarmbox-voice"))
        self.staleness()
        self.assertEqual(self.addon("prepare").returncode, 0)
        self.assertEqual(read(os.path.join(self.prefix, "libexec/whisper-cli")), "keep libexec/whisper-cli")
        self.assertEqual(read(os.path.join(self.prefix, "models/ggml-tiny.bin")), "keep models/ggml-tiny.bin")
        self.assertEqual(read(os.path.join(self.prefix, "bin", "swarmbox-voice")), launcher)

    def test_it_is_idempotent_and_writes_nothing_when_the_install_is_current(self):
        self.staleness()
        self.assertEqual(self.addon("prepare").returncode, 0)
        marker = os.path.join(self.old_lib, "front.py")
        before = os.stat(marker).st_ino
        r = self.addon("prepare")
        self.assertEqual((r.returncode, "refreshed" in r.stderr), (0, False), r.stderr)
        self.assertEqual(os.stat(marker).st_ino, before)

    def test_a_pycache_in_the_image_copy_or_the_install_is_no_difference(self):
        os.makedirs(os.path.join(self.old_lib, "__pycache__"))
        with open(os.path.join(self.old_lib, "__pycache__", "x.pyc"), "w") as f:
            f.write("x")
        r = self.addon("prepare")
        self.assertEqual((r.returncode, "refreshed" in r.stderr), (0, False), r.stderr)

    def test_not_installed_means_nothing_happens(self):
        os.remove(os.path.join(self.addons, "voice", "current"))
        r = self.addon("prepare")
        self.assertEqual((r.returncode, r.stderr), (0, ""))
        self.assertFalse(os.path.exists(os.path.join(self.prefix, "lib", "swarmbox_voice", "front.py.new")))


class PrepareAndTheWebServer(PrepareCase):
    """The restart of the web server that prepare asks for, a refresh that fails, and the front after the refresh."""

    def web_restart_world(self, server=True, front=False):
        """Fake pgrep (which processes 'run') and a fake swarmbox-web that records its arguments."""
        write_exec(os.path.join(self.fake, "pgrep"), '#!/bin/sh\nfor a in "$@"; do case "$a" in herdr-web/server.mjs) [ "$FAKE_SERVER" = 1 ] && exit 0 ;; '
                   '"swarmbox_voice front") [ "$FAKE_FRONT" = 1 ] && exit 0 ;; esac; done\nexit 1\n')
        write_exec(os.path.join(self.fake, "swarmbox-web"), '#!/bin/sh\nprintf "%s\\n" "$@" >> "$FAKE_DIR/web.calls"\n')
        return dict(FAKE_SERVER="1" if server else "0", FAKE_FRONT="1" if front else "0")

    def web_calls(self):
        p = os.path.join(self.tmp, "web.calls")
        return read(p).split() if os.path.exists(p) else []

    def test_installed_while_the_web_server_runs_without_the_front_it_asks_for_a_restart_once(self):
        extra = self.web_restart_world(server=True, front=False)
        r = self.addon("prepare", **extra)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.web_calls(), ["restart"])
        self.assertIn("microphone", r.stderr)

    def test_no_restart_when_the_front_runs_when_there_is_no_web_terminal_or_voice_web_is_off(self):
        for what, extra in (("the front runs", dict(server=True, front=True)), ("no web server", dict(server=False, front=False))):
            with self.subTest(what):
                env = self.web_restart_world(**extra)
                self.assertEqual(self.addon("prepare", **env).returncode, 0)
                self.assertEqual(self.web_calls(), [], what)
        env = self.web_restart_world(server=True, front=False)
        self.assertEqual(self.addon("prepare", SWARMBOX_VOICE_WEB="0", **env).returncode, 0)
        self.assertEqual(self.web_calls(), [], "voice.web is 0")

    def test_an_unwritable_install_is_one_prepare_failed_line_and_the_old_files_stay(self):
        if os.geteuid() == 0:
            self.skipTest("root ignores permissions")
        self.staleness()
        os.chmod(self.prefix, 0o555)
        self.addCleanup(os.chmod, self.prefix, 0o755)
        r = self.addon("prepare")
        self.assertEqual(r.returncode, 1)
        self.assertEqual([l for l in r.stderr.splitlines() if l.startswith("prepare-failed: ")], ["prepare-failed: voice: prepare.sh failed (exit 1)"])
        self.assertIn("# old", read(os.path.join(self.old_lib, "server.py")))

    def test_after_the_refresh_the_web_server_takes_the_front(self):
        self.staleness()
        self.assertEqual(self.web("run").returncode, 0)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "voice.argv")), "an install from before the front is not used")
        self.assertEqual(self.addon("prepare").returncode, 0)
        self.assertEqual(self.web("run").returncode, 0)
        self.assertEqual(self.voice_argv()[0], "front")

    def test_the_prepare_script_is_where_swarmbox_addon_looks_for_it(self):
        self.assertTrue(os.path.isfile(os.path.join(VOICE, "prepare.sh")))
        entry = read(os.path.join(ROOT, "container", "entrypoint.sh"))
        self.assertIn("swarmbox-addon prepare", entry)
        self.assertLess(entry.index("step 7"), entry.index("step 10"), "prepare runs before the web server starts")


# a page of fake elements (by id, focusable), a microphone whose streams and tracks are counted, an AudioContext that can be fed
# samples, and a fetch that answers from globalThis.answer (a function, an object, or 'fail' / 'hang')
CLIENT_SETUP = r"""
const els = new Map();
const el = (id = '') => {
  const attrs = {};
  const e = {
    id, children: [], style: { setProperty() {} }, dataset: {}, textContent: '', className: '',
    classList: { add() {}, remove() {}, toggle() {}, contains: () => false },
    setAttribute(k, v) { attrs[k] = String(v); }, getAttribute: (k) => (k in attrs ? attrs[k] : null), removeAttribute(k) { delete attrs[k]; },
    on: {}, addEventListener(type, fn) { (e.on[type] ||= []).push(fn); }, removeEventListener() {},
    click() { for (const fn of e.on.click || []) fn({}); },
    focus() { document.activeElement = e; }, blur() {},
    append(...c) { e.children.push(...c); }, appendChild(c) { e.children.push(c); return c; }, prepend() {}, remove() {},
    insertAdjacentHTML() {}, replaceChildren() {},
    querySelector: () => null, querySelectorAll: () => [], closest: () => null, contains: () => false,
    getBoundingClientRect: () => ({ top: 0, left: 0, width: 0, height: 0 }),
  };
  return e;
};
const byId = (id) => { if (!els.has(id)) els.set(id, el(id)); return els.get(id); };
const docOn = {};
globalThis.document = { body: el('body'), documentElement: el('html'), activeElement: null, getElementById: byId,
  createElement: () => el(), querySelector: () => null, querySelectorAll: () => [],
  addEventListener(type, fn) { (docOn[type] ||= []).push(fn); } };
document.activeElement = document.body;
globalThis.window = globalThis;
globalThis.innerWidth = 1200;
globalThis.requestAnimationFrame = (fn) => setTimeout(fn, 0);
const realTimeout = globalThis.setTimeout;
globalThis.setTimeout = (fn, ms, ...a) => realTimeout(fn, ms >= 100000 && globalThis.fastUpload ? 150 : ms, ...a);
const mic = { calls: 0, tracks: [], contexts: [], fail: null, pending: [] };
const media = { getUserMedia() {
  mic.calls += 1;
  return new Promise((resolve, reject) => mic.pending.push(() => {
    if (mic.fail) { reject(Object.assign(new Error('raw'), { name: mic.fail })); return; }
    const tracks = [{ stopped: false, readyState: 'live', muted: false, stop() { this.stopped = true; this.readyState = 'ended'; } }];
    mic.tracks.push(...tracks);
    resolve({ getTracks: () => tracks });
  }));
} };
Object.defineProperty(globalThis, 'navigator', { value: { mediaDevices: media, language: 'en-US', languages: ['en-US'] }, configurable: true });
globalThis.AudioContext = class {
  constructor() { this.sampleRate = 48000; this.state = 'running'; this.closed = false; this.destination = {}; mic.contexts.push(this); }
  createMediaStreamSource() { return { connect() {}, disconnect() {} }; }
  createScriptProcessor() { this.proc = { connect() {}, disconnect() {}, onaudioprocess: null }; return this.proc; }
  close() { this.closed = true; }
};
const feed = (seconds) => {
  const ctx = mic.contexts[mic.contexts.length - 1];
  for (let i = 0; i < seconds && ctx.proc.onaudioprocess; i++) ctx.proc.onaudioprocess({ inputBuffer: { getChannelData: () => new Float32Array(48000).fill(globalThis.level) } });
};
const grant = async () => { for (const go of mic.pending.splice(0)) go(); await tick(); };
const tick = (ms = 0) => new Promise((r) => realTimeout(r, ms));
globalThis.level = 0.05;   // what the microphone hears: 0 is a microphone that gives no sound at all
globalThis.answer = { ok: true, state: 'sent' };
globalThis.voiceUp = true;   // what /voice/health answers: the voice front runs (a failed probe clears voiceAddonAvailable)
globalThis.events = [];   // what the trace of Speak posted (voice.js reportVoice)
globalThis.fetch = async (url, opts = {}) => {
  if (url === '/voice/health') {
    if (globalThis.healthGate) await globalThis.healthGate;   // a box that has not answered yet (a test sets it before the page loads)
    return { ok: globalThis.voiceUp, json: async () => ({}) };
  }
  if (url === '/api/voice/event') { globalThis.events.push(JSON.parse(opts.body)); return { ok: true, json: async () => ({ ok: true }) }; }
  if (url !== '/voice/audio') return { ok: false, json: async () => ({}) };
  const a = globalThis.answer;
  if (typeof a === 'function') return a();
  if (a === 'fail') throw new TypeError('Failed to fetch');
  if (a === 'hang') return new Promise((_, reject) => opts.signal.addEventListener('abort', () => reject(new DOMException('aborted', 'AbortError'))));
  return { ok: !!a.ok, json: async () => a };
};
const i18n = await import('./i18n.js');
const { state, dom } = await import('./state.js');
const voice = await import('./voice.js');
const region = () => document.body.children.find((c) => c.getAttribute('role') === 'status');
const said = async () => { await tick(80); return region() ? region().textContent : ''; };
dom.sysopFeedEl = null;   // the Sysop's conversation is not drawn: the words are read from the status region
state.voiceAddonAvailable = true;
voice.initVoice();
await tick(5);   // a page that has loaded: the box answered /voice/health
"""


def run_client(test, body, before=""):
    script = before + CLIENT_SETUP + body + "\nprocess.exit(0);\n"
    r = subprocess.run(["node", "--input-type=module", "-e", script], cwd=APP, capture_output=True, text=True, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


def service_codes():
    """The codes /voice/audio answers with as `error` or `state`: the service's (server.py) and the front's (front.py) own."""
    lib = os.path.join(VOICE, "lib", "swarmbox_voice")
    codes = set()
    tree = ast.parse(read(os.path.join(lib, "server.py")))
    for node in tree.body:
        if isinstance(node, ast.Assign) and node.targets[0].id in ("AUDIO_MESSAGES", "STATES"):
            codes |= {k.value for k in node.value.keys}
    # nothing_heard and no_listener are states with words of their own (voice.nothing_heard, voice.no_listener)
    codes -= {"nothing_heard", "no_listener"}
    for node in ast.walk(ast.parse(read(os.path.join(lib, "front.py")))):
        if isinstance(node, ast.FunctionDef) and node.name in ("_voice", "_forward"):
            for call in ast.walk(node):
                if isinstance(call, ast.Call) and getattr(call.func, "id", "") in ("BadRequest", "send_error"):
                    codes |= {a.value for a in call.args if isinstance(a, ast.Constant) and isinstance(a.value, str) and a.value.isidentifier()}
    return codes


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class VoiceClient(unittest.TestCase):
    def test_every_code_of_the_service_and_the_front_has_words_in_both_locales(self):
        codes = service_codes()
        self.assertTrue({"stt_busy", "stt_timeout", "bus_down", "busy", "voice_timeout", "voice_unavailable"} <= codes, codes)
        r = subprocess.run(["node", "--input-type=module", "-e",
                            "const c = (await import('./i18n/voice.js')).default; console.log(JSON.stringify(Object.fromEntries("
                            "Object.entries(c).map(([l, k]) => [l, Object.keys(k)]))));"], cwd=APP, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        for loc, keys in json.loads(r.stdout).items():
            self.assertEqual(sorted(c for c in codes if "code_" + c not in keys), [], loc)

    def test_a_second_tap_during_the_permission_prompt_opens_no_second_stream_and_stopping_stops_everything(self):
        got = run_client(self, r"""
dom.btnMic.click(); dom.btnMic.click();
await grant();
dom.btnMic.click();
const calls = mic.calls;
feed(1);
voice.stopVoiceCapture(true);
await tick(20);
console.log(JSON.stringify({ calls, tracks: mic.tracks.map((t) => t.stopped), closed: mic.contexts.map((c) => c.closed) }));
""")
        self.assertEqual(got, {"calls": 1, "tracks": [True], "closed": [True]})

    def test_a_tap_shows_the_bar_before_the_microphone_opens_and_a_discard_meanwhile_leaves_the_next_tap_alone(self):
        # an iPhone takes up to a second to open the microphone: the page said nothing until then
        got = run_client(self, r"""
const at = () => dom.appEl.dataset.voiceState;
dom.btnMic.click();
const tapped = at();
voice.stopVoiceCapture(false);
const discarded = at();
dom.btnMic.click();   // again, while the first microphone still opens
mic.pending.shift()(); await tick();
const second = at();   // the first one came: it is let go, and the second's bar stays
await grant();
await tick(5);
const start = events.filter((e) => e.event === 'start');
console.log(JSON.stringify({ states: [tapped, discarded, second, at()], first: mic.tracks[0].stopped, starts: start.length,
  timed: Number.isInteger(start[0].mic_ms) && Number.isInteger(start[0].audio_ms) }));
""")
        self.assertEqual(got, {"states": ["starting", "idle", "starting", "recording"], "first": True, "starts": 1, "timed": True})

    def test_the_home_screen_app_takes_its_last_stream_again_until_it_ends_or_the_app_leaves_the_screen(self):
        # iOS asks again on each getUserMedia of a Home Screen app: there one stream serves the next recordings; a browser tab stops it
        got = run_client(self, r"""
const record = async () => { dom.btnMic.click(); await grant(); feed(1); voice.stopVoiceCapture(false); await tick(5); };
const out = {};
await record(); await record();
out.tab = { calls: mic.calls, stopped: mic.tracks.map((t) => t.stopped) };
navigator.standalone = true;
await record(); await record();
out.app = { calls: mic.calls, stopped: mic.tracks.map((t) => t.stopped) };
mic.tracks[2].muted = true;   // a call took the microphone: the stream is not taken again
await record();
out.muted = { calls: mic.calls, stopped: mic.tracks.map((t) => t.stopped) };
document.visibilityState = 'hidden';
for (const fn of docOn.visibilitychange || []) fn();
out.hidden = mic.tracks.map((t) => t.stopped);
document.visibilityState = 'visible';
dom.btnMic.click(); await grant(); feed(1);
document.visibilityState = 'hidden';
voice.stopVoiceCapture(false); await tick(5);   // a recording that ends with the app in the background lets its stream go
out.endHidden = mic.tracks.map((t) => t.stopped);
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["tab"], {"calls": 2, "stopped": [True, True]})
        self.assertEqual(got["app"], {"calls": 3, "stopped": [True, True, False]})
        self.assertEqual(got["muted"], {"calls": 4, "stopped": [True, True, True, False]})
        self.assertEqual(got["hidden"], [True, True, True, True])
        self.assertEqual(got["endHidden"], [True] * 5)

    def test_the_home_screen_app_keeps_no_stream_where_the_microphone_is_granted_for_good(self):
        # where the app takes Safari's Allow (the Permissions API says 'granted') a new stream asks nothing: the stream ends with the
        # recording, so the system's microphone light and the sound of it stopping stay away; 'prompt' keeps it as before
        got = run_client(self, r"""
const record = async () => { dom.btnMic.click(); await grant(); feed(1); voice.stopVoiceCapture(false); await tick(5); };
const out = {};
navigator.standalone = true;
const asked = [];
navigator.permissions = { query: async (d) => { asked.push(d.name); return { state: globalThis.micState }; } };
globalThis.micState = 'granted';
await record(); await record();
out.granted = { calls: mic.calls, stopped: mic.tracks.map((t) => t.stopped) };
globalThis.micState = 'prompt';
await record(); await record();
out.prompt = { calls: mic.calls, stopped: mic.tracks.map((t) => t.stopped) };
out.asked = [...new Set(asked)];
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["granted"], {"calls": 2, "stopped": [True, True]})
        self.assertEqual(got["prompt"], {"calls": 3, "stopped": [True, True, False]})
        self.assertEqual(got["asked"], ["microphone"])

    def test_microphone_errors_say_what_to_do_in_the_studio_language_and_never_the_exception_name(self):
        got = run_client(self, r"""
i18n.setLocale('pt-BR');
const out = {};
for (const name of ['NotAllowedError', 'SecurityError', 'NotFoundError', 'NotReadableError']) {
  mic.fail = name;
  dom.btnMic.click();
  await grant();
  out[name] = await said();
}
mic.fail = null;
for (const code of ['not-allowed', 'network', 'no-speech']) out['speech ' + code] = voice.speechErrorText(code);
Object.defineProperty(globalThis, 'navigator', { value: { language: 'en-US' }, configurable: true });
dom.btnMic.click();
out.insecure = await said();
console.log(JSON.stringify({ out, tracks: mic.tracks.length, state: dom.appEl.dataset.voiceState, pt: i18n.t('voice.mic_denied') }));
""")
        out = got["out"]
        self.assertEqual(out["NotAllowedError"], got["pt"])
        self.assertEqual(out["SecurityError"], out["NotAllowedError"])
        self.assertEqual(out["speech not-allowed"], out["NotAllowedError"])
        distinct = [out[k] for k in ("NotAllowedError", "NotFoundError", "NotReadableError", "insecure", "speech network", "speech no-speech")]
        self.assertEqual(len(set(distinct)), len(distinct), out)
        for text in out.values():
            self.assertNotRegex(text, r"Error\b|not-allowed|no-speech")
            self.assertIn(" ", text)
        self.assertIn("https", out["insecure"])
        self.assertEqual((got["tracks"], got["state"]), (0, "idle"))

    def test_an_upload_that_fails_times_out_or_is_refused_gets_studio_words_and_a_tap_meanwhile_says_still_sending(self):
        got = run_client(self, r"""
i18n.setLocale('pt-BR');
const record = async () => { dom.btnMic.click(); await grant(); feed(1); voice.stopVoiceCapture(true); };
const out = {};
globalThis.answer = 'fail';
await record(); out.fail = await said();
globalThis.answer = 'hang'; globalThis.fastUpload = true;
await record(); await tick(5);
dom.btnMic.click(); out.tap = await said();
await tick(100); out.timeout = await said();
for (const a of [{ error: 'stt_busy', message: 'The speech recognizer is busy: try again in a moment.' }, { ok: false, state: 'bus_down', message: 'x' }]) {
  globalThis.answer = a;
  await record(); out[a.error || a.state] = await said();
}
console.log(JSON.stringify({ out, calls: mic.calls, want: Object.fromEntries(['request_failed', 'still_sending', 'upload_timeout', 'code_stt_busy', 'code_bus_down'].map((k) => [k, i18n.t('voice.' + k)])) }));
""")
        out, want = got["out"], got["want"]
        # what was read last (a quick fake upload reads "Listening Transcribing" in the same breath)
        for case, key in (("fail", "request_failed"), ("tap", "still_sending"), ("timeout", "upload_timeout"), ("stt_busy", "code_stt_busy"),
                          ("bus_down", "code_bus_down")):
            self.assertTrue(out[case].endswith(want[key]), (case, out[case]))
        self.assertEqual(got["calls"], 4, "the tap during the upload opened no microphone")

    def test_the_mic_is_pressed_while_recording_focus_follows_it_and_a_status_region_announces(self):
        got = run_client(self, r"""
const send = document.getElementById('btn-desktop-rec-send');
const out = { idle: dom.btnMic.getAttribute('aria-pressed') };
dom.btnMic.focus();
dom.btnMic.click(); await grant();
out.rec = { pressed: dom.btnMic.getAttribute('aria-pressed'), focus: document.activeElement === send, said: await said() };
let answer;
globalThis.answer = () => new Promise((r) => { answer = () => r({ ok: true, json: async () => ({ ok: true, state: 'sent' }) }); });
feed(61);
out.auto = await said();
answer();
await tick(20);
out.end = { pressed: dom.btnMic.getAttribute('aria-pressed'), focus: document.activeElement === dom.btnMic, said: await said() };
console.log(JSON.stringify({ out, regions: document.body.children.filter((c) => c.getAttribute('role') === 'status').map((c) => c.className),
  want: [i18n.t('voice.mic_listening'), i18n.t('voice.auto_stopped') + ' ' + i18n.t('sysop.voice_transcribing'), i18n.t('sysop.voice_sent')] }));
""")
        out, want = got["out"], got["want"]
        self.assertEqual(out["idle"], "false")
        self.assertEqual(out["rec"], {"pressed": "true", "focus": True, "said": want[0]})
        self.assertEqual(out["auto"], want[1])
        self.assertEqual(out["end"], {"pressed": "false", "focus": True, "said": want[2]})
        self.assertEqual(got["regions"], ["sr-only"], "one visually hidden region, made by voice.js")



# a page that remembers (localStorage) and an iPhone's Home Screen app whose Permissions API says globalThis.micState
APP_PAGE = r"""
const store = new Map();
globalThis.localStorage = { getItem: (k) => (store.has(k) ? store.get(k) : null), setItem: (k, v) => store.set(k, String(v)),
  removeItem: (k) => store.delete(k) };
navigator.standalone = true;
globalThis.micState = 'prompt';
navigator.permissions = { query: async () => ({ state: globalThis.micState }) };
"""
HEALTH_PENDING = "globalThis.healthGate = new Promise((r) => { globalThis.openHealth = r; });\n"


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class FirstUse(unittest.TestCase):
    """The first Speak of a page or of an iPhone's Home Screen app: the box's answer waited for, the system's prompt explained first,
    a microphone that gives nothing caught, and a trace of each start and failure for the box's voice-client.log."""

    def test_a_tap_before_the_box_answered_waits_for_it_and_then_records_the_box_s_way(self):
        # an app just opened through a slow tunnel: the plan would leave the box out and take the browser's service
        got = run_client(self, r"""
state.voiceAddonAvailable = false;
globalThis.webkitSpeechRecognition = class { start() {} };
dom.btnMic.click();
await tick(20);
const waiting = { state: dom.appEl.dataset.voiceState, calls: mic.calls };
dom.btnMic.click();   // a second tap while it waits starts nothing more
globalThis.openHealth();
await tick(20);
await grant();
console.log(JSON.stringify({ waiting, calls: mic.calls, state: dom.appEl.dataset.voiceState }));
""", before=HEALTH_PENDING)
        self.assertEqual(got["waiting"], {"state": "starting", "calls": 0})
        self.assertEqual((got["calls"], got["state"]), (1, "recording"))

    def test_a_box_that_never_answers_is_said_after_the_wait_and_discard_ends_the_wait(self):
        got = run_client(self, r"""
globalThis.setTimeout = ((st) => (fn, ms, ...a) => st(fn, ms === voice.HEALTH_WAIT_MS ? 20 : ms, ...a))(globalThis.setTimeout);
state.voiceAddonAvailable = false;
dom.btnMic.click();
voice.stopVoiceCapture(false);   // Discard while it waits: nothing follows the wait
const discarded = dom.appEl.dataset.voiceState;
await tick(60);
const quiet = events.length;
dom.btnMic.click();
await tick(40);   // the wait, then the words
const words = await said();
console.log(JSON.stringify({ discarded, quiet, words, calls: mic.calls, events: events.map((e) => [e.event, e.error, e.health]) }));
""", before=HEALTH_PENDING)
        self.assertEqual((got["discarded"], got["quiet"]), ("idle", 0))
        self.assertIn("has not answered about the voice yet", got["words"])
        self.assertEqual(got["calls"], 0)
        self.assertEqual(got["events"], [["no_engine", "box_not_answering", "pending"]])

    def test_the_home_screen_app_explains_the_prompt_once_and_again_after_a_refusal(self):
        got = run_client(self, APP_PAGE_BODY_ASK)
        self.assertIn("this app needs the microphone", got["ask"]["words"])
        self.assertEqual((got["ask"]["calls"], got["ask"]["state"]), (0, "idle"))
        self.assertEqual(got["second"], 2)
        self.assertIn("refused the microphone to this app", got["refused"])
        self.assertIn("this app needs the microphone", got["again"]["words"])
        self.assertEqual(got["again"]["calls"], 2)
        self.assertEqual(got["events"], [["mic_ask", True, "prompt", ""], ["start", True, "prompt", ""],
                                         ["mic_error", True, "prompt", "NotAllowedError"], ["mic_ask", True, "prompt", ""]])

    def test_a_granted_microphone_or_a_browser_tab_is_never_asked_first(self):
        got = run_client(self, APP_PAGE + r"""
globalThis.micState = 'granted';
dom.btnMic.click(); await tick(5);
const app = mic.calls;
console.log(JSON.stringify({ app }));
""")
        self.assertEqual(got["app"], 1)
        got = run_client(self, r"""
dom.btnMic.click(); await tick(5);
console.log(JSON.stringify({ tab: mic.calls }));
""")
        self.assertEqual(got["tab"], 1)

    def test_a_recording_with_no_sound_at_all_is_not_sent_says_so_and_is_traced(self):
        got = run_client(self, r"""
const uploads = [];
const f0 = globalThis.fetch;
globalThis.fetch = (url, opts) => { if (url === '/voice/audio') uploads.push(url); return f0(url, opts); };
globalThis.level = 0;
dom.btnMic.click(); await grant(); feed(2);
voice.stopVoiceCapture(true);
const words = await said();
globalThis.level = 0.05;
dom.btnMic.click(); await grant(); feed(2);
voice.stopVoiceCapture(true); await tick(20);
console.log(JSON.stringify({ words, uploads, events: events.map((e) => [e.event, e.engine]) }));
""")
        self.assertIn("sent no sound at all", got["words"])
        self.assertEqual(got["uploads"], ["/voice/audio"])   # only the second one, which had sound
        self.assertEqual(got["events"], [["start", "box"], ["mic_silent", "box"], ["start", "box"]])

    def test_the_microphone_test_shows_the_level_and_says_whether_sound_came(self):
        got = run_client(self, r"""
const levels = [];
const run = voice.testMicrophone((l) => levels.push(l), 30);
await grant(); feed(1);
const ok = await run;
globalThis.level = 0;
const run2 = voice.testMicrophone(() => {}, 30);
await grant(); feed(1);
const silent = await run2;
mic.fail = 'NotAllowedError';
const run3 = voice.testMicrophone(() => {}, 30);
await grant();
const refused = await run3;
console.log(JSON.stringify({ ok, silent, refused, moved: levels.some((l) => l > 0), last: levels[levels.length - 1],
  stopped: mic.tracks.map((t) => t.stopped), closed: mic.contexts.map((c) => c.closed),
  events: events.map((e) => [e.event, e.error || '']) }));
""")
        self.assertEqual((got["ok"]["ok"], got["ok"]["tone"]), (True, "ok"))
        self.assertTrue(got["moved"])
        self.assertEqual(got["last"], 0)
        self.assertIn("sent no sound at all", got["silent"]["text"])
        self.assertIn("Microphone access is blocked", got["refused"]["text"])
        self.assertEqual(got["stopped"], [True, True])
        self.assertTrue(all(got["closed"]))
        self.assertEqual(got["events"], [["mic_check", ""], ["mic_check", "silent"], ["mic_check", "NotAllowedError"]])


APP_PAGE_BODY_ASK = APP_PAGE + r"""
const out = {};
dom.btnMic.click();
out.ask = { words: await said(), calls: mic.calls, state: dom.appEl.dataset.voiceState };
voice.acceptMicAsk();   // its button: the microphone opens inside that tap
await grant(); feed(1); voice.stopVoiceCapture(false); await tick(5);
voice.dropKeptMic();    // the app left the screen: the next Speak opens a new stream
mic.fail = 'NotAllowedError';
dom.btnMic.click(); await tick(5);
out.second = mic.calls;  // answered once: no question, straight to the system's prompt (refused this time)
await grant();
out.refused = await said();
mic.fail = null;
dom.btnMic.click();
out.again = { words: await said(), calls: mic.calls };
console.log(JSON.stringify({ ...out, events: events.map((e) => [e.event, e.app, e.permission, e.error || '']) }));
"""


if __name__ == "__main__":
    unittest.main()
