"""Speak's engines in the Web Studio: which way the words are made for THIS browser (web/app/speech.js) and the browser's own recognition
(web/app/voice.js): on the device (processLocally) or through the browser's service, after a consent asked once per browser.

The client runs under node with the fake page, microphone and fetch of test_voice_web.py, plus a fake SpeechRecognition (its static
available() and install(), its runs driven by the test), a localStorage and a fake feed of the Sysop's conversation where the voice bubble
is read. Run with: python3 -W error tests/fast/test_voice_engines_web.py
"""
import json
import os
import shutil
import subprocess
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from test_voice_web import APP, CLIENT_SETUP, run_client  # noqa: E402
from _node_runner import run_node_script  # noqa: E402

ENGINES_SETUP = CLIENT_SETUP + r"""
// the wait for a language pack (voice.js INSTALL_WAIT_MS, 1.5 s) is triggered on demand here
const setTimeout0 = globalThis.setTimeout;
const installTimers = [];
globalThis.setTimeout = (fn, ms, ...a) => {
  if (ms === 1500) { const e = { fn: () => fn(...a), cleared: false }; installTimers.push(e); return e; }
  return setTimeout0(fn, ms, ...a);
};
const fireInstallWait = async () => { for (const h of installTimers.splice(0)) if (!h.cleared) h.fn(); await tick(); };
const store = new Map();
globalThis.localStorage = { getItem: (k) => (store.has(k) ? store.get(k) : null), setItem: (k, v) => store.set(k, String(v)),
  removeItem: (k) => store.delete(k) };
const gum = media.getUserMedia;
media.getUserMedia = (...a) => gum(...a).then((s) => ({ ...s, getAudioTracks: () => s.getTracks() }));
const recs = [];
const calls = { available: [], install: [] };
globalThis.device = 'available';            // what available() answers
globalThis.installAnswer = () => Promise.resolve(true);
class FakeRec {
  constructor() {   // the attributes of a current Chrome: the on-device switch and the contextual biasing
    recs.push(this); this.processLocally = false; this.phrases = []; this.results = []; this.started = null; this.stopped = false; this.aborted = false;
  }
  start(track) { this.started = { track: track || null }; }
  stop() { this.stopped = true; }
  abort() { this.aborted = true; }
  say(text, isFinal = false) {   // the browser hears more: an interim result is replaced, a final one stays
    const r = Object.assign([{ transcript: text }], { isFinal });
    const last = this.results[this.results.length - 1];
    if (last && !last.isFinal) this.results[this.results.length - 1] = r; else this.results.push(r);
    this.onresult({ results: this.results, resultIndex: 0 });
  }
  end() { this.onend(); }
  fail(code) { this.onerror({ error: code }); this.onend(); }
  static available(o) { calls.available.push(o); return Promise.resolve(globalThis.device); }
  static install(o) { calls.install.push(o); return globalThis.installAnswer(); }
}
globalThis.SpeechRecognitionPhrase = class { constructor(phrase, boost) { this.phrase = phrase; this.boost = boost; } };
const rec = () => recs[recs.length - 1];
// what /voice/v1 answers: null is no Whisper at all
globalThis.health = null;
const fetch0 = globalThis.fetch;
globalThis.fetch = async (url, opts) => {
  if (url === '/voice/v1') return globalThis.health ? { ok: true, json: async () => globalThis.health } : { ok: false, json: async () => ({}) };
  return fetch0(url, opts);
};
const sent = [];
actions.sendGoal = async (text, opts) => { sent.push([text, opts && opts.source]); return true; };
const speech = await import('./speech.js');
// the Sysop's conversation, where the voice bubble is drawn: its last item, its phase and words, and its choices
const conv = document.getElementById('conv');
conv.insertBefore = (c) => {
  conv.children.push(c);
  c.parentNode = conv;
  c.remove = () => { conv.children.splice(conv.children.indexOf(c), 1); c.parentNode = null; };
  return c;
};
dom.sysopFeedEl = conv;
const bubble = () => {
  const it = conv.children[conv.children.length - 1];
  if (!it) return null;
  return { phase: it.dataset.phase, text: it.children[0].children[0].children[0].textContent,
    choices: it.children[1] ? it.children[1].children.map((b) => b.textContent) : [] };
};
const choose = (i) => conv.children[conv.children.length - 1].children[1].children[i].click();
// a fresh start: the page asks the box and the browser again (as it does at load and when Settings › Voice opens)
const settle = async () => { await voice.probeVoiceHealth(); await tick(); };
globalThis.SpeechRecognition = FakeRec;
i18n.setLocale('pt-BR');
"""


def _run(test, body):
    script = ENGINES_SETUP + body + "\nprocess.exit(0);\n"
    r = run_node_script(script, cwd=APP, timeout=30)
    test.assertEqual(r.returncode, 0, r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])


PURE = r"""
const { planEngines, speechLang, speechPhrases } = await import('./speech.js');
"""


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class Choosing(unittest.TestCase):
    def test_the_plan_puts_a_fast_box_first_then_the_device_then_whisper_on_the_cpu_then_the_service(self):
        got = run_client(self, PURE + r"""
const p = (pref, known) => planEngines(pref, known).map((s) => s.engine + (s.install ? '+install' : '')).join(' ');
console.log(JSON.stringify({
  gpu: p('auto', { box: 'gpu', device: 'available', cloud: true }),
  parakeet: p('auto', { box: 'parakeet', device: 'available', cloud: true }),
  cpu: p('auto', { box: 'cpu', device: 'available', cloud: true }),
  pack: p('auto', { box: '', device: 'downloadable', cloud: true }),
  downloading: p('auto', { box: 'cpu', device: 'downloading', cloud: true }),
  failed: p('auto', { box: 'cpu', device: 'failed', cloud: true }),
  nothing: p('auto', {}),
  box: [p('box', { box: 'cpu', device: 'available', cloud: true }), p('box', { device: 'available', cloud: true })],
  device: [p('device', { box: 'gpu', device: 'downloadable' }), p('device', { device: 'downloading' }), p('device', { device: 'failed' }),
           p('device', { box: 'gpu', cloud: true })],
  cloud: [p('cloud', { box: 'gpu', device: 'available', cloud: true }), p('cloud', { box: 'gpu' })],
}));
""")
        self.assertEqual(got, {
            "gpu": "box device cloud", "parakeet": "box device cloud", "cpu": "device box cloud", "pack": "device+install cloud", "downloading": "box cloud",
            "failed": "box cloud", "nothing": "", "box": ["box", ""], "device": ["device+install", "device+install", "device+install", ""],
            "cloud": ["cloud", ""],
        })

    def test_the_language_is_the_box_s_when_it_names_one_with_the_studio_s_region_and_the_vocabulary_becomes_phrases(self):
        got = run_client(self, PURE + r"""
console.log(JSON.stringify({
  lang: [speechLang('pt', 'pt-BR'), speechLang('auto', 'pt-BR'), speechLang('', 'en-US'), speechLang('es', 'pt-BR'), speechLang('en-GB', 'en-US'),
         speechLang('x y', 'en-US')],
  phrases: speechPhrases('SwarmBox, herdr;  Sysop\n\nswarmbox, ' + 'x'.repeat(61) + ', Podman  Desktop'),
  many: speechPhrases(Array.from({ length: 80 }, (_, i) => 'w' + i).join(',')).length,
}));
""")
        self.assertEqual(got["lang"], ["pt-BR", "pt-BR", "en-US", "es", "en-GB", "en-US"])
        self.assertEqual(got["phrases"], ["SwarmBox", "herdr", "Sysop", "Podman Desktop"])
        self.assertEqual(got["many"], 50)

    def test_the_choice_and_the_consent_are_this_browser_s_and_revoking_the_consent_drops_a_service_choice(self):
        got = _run(self, r"""
const out = { start: [speech.storedEngine(), speech.cloudConsented()] };
speech.setStoredEngine('device'); out.device = [speech.storedEngine(), speech.cloudConsented(), store.get('swarmbox-voice-engine')];
speech.setStoredEngine('nonsense'); out.bad = speech.storedEngine();
speech.setStoredEngine('cloud'); out.cloud = [speech.storedEngine(), speech.cloudConsented()];
speech.setCloudConsent(false); out.revoked = [speech.storedEngine(), speech.cloudConsented()];
speech.setStoredEngine('auto'); out.auto = [speech.storedEngine(), store.has('swarmbox-voice-engine')];
console.log(JSON.stringify(out));
""")
        self.assertEqual(got, {"start": ["auto", False], "device": ["device", False, "device"], "bad": "device",
                               "cloud": ["cloud", True], "revoked": ["auto", False], "auto": ["auto", False]})

    def test_the_health_of_the_box_says_which_recognizer_runs_where_and_the_plan_follows_it(self):
        got = _run(self, r"""
const out = {};
const plan = () => [speech.boxWhere(), speech.currentEngine()];
globalThis.health = { ready: true, runs_on: 'gpu', language: 'pt', vocabulary: 'herdr' };
await settle(); out.gpu = [...plan(), state.voiceBox.vocabulary];
globalThis.health = { ready: true, runs_on: 'cpu', recognizer: 'parakeet' };   // the default, on any box
await settle(); out.parakeet = plan();
globalThis.health = { ready: true, runs_on: 'cpu', recognizer: 'whisper' };   // Whisper chosen on a box without a GPU, or Parakeet not there yet
await settle(); out.whisperCpu = plan();
globalThis.health = { ready: false, runs_on: null };   // device gpu without its part: Whisper cannot run
await settle(); out.cannot = plan();
globalThis.health = null; globalThis.device = 'unavailable';
await settle(); out.cloud = speech.currentEngine();
delete globalThis.SpeechRecognition;
await settle(); out.none = speech.currentEngine();
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["gpu"], ["gpu", "box", "herdr"])
        self.assertEqual(got["parakeet"], ["parakeet", "box"], "Parakeet is fast: before the device")
        self.assertEqual(got["whisperCpu"], ["cpu", "device"], "Whisper on the CPU is slow: after the device")
        self.assertEqual(got["cannot"], ["", "device"])
        self.assertEqual(got["cloud"], "cloud")
        self.assertEqual(got["none"], "")

    def test_the_hint_beside_speak_names_the_keys_in_the_words_that_fit_and_is_gone_on_a_touch_screen(self):
        got = _run(self, r"""
const coarse = { on: false };
globalThis.window = globalThis;
globalThis.matchMedia = (q) => ({ matches: q === '(pointer: coarse)' && coarse.on });
const h = dom.voiceHintEl;
Object.defineProperty(h, 'scrollWidth', { get: () => Math.ceil(h.textContent.length * 6.3), configurable: true });
const at = (w) => { h.clientWidth = w; speech.syncVoiceHint(); return h.textContent; };
const out = { pt: [at(300), at(131)] };
i18n.setLocale('en-US');
out.en = [at(300), at(131), at(40)];
coarse.on = true; out.touch = at(300);
const words = await import('./i18n/voice.js');
out.tap = Object.values(words.default).flatMap((l) => Object.values(l)).filter((w) => /\b(tap|toque) ·/.test(String(w)));
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["pt"], ["Enter envia · Shift+Enter nova linha", "⇧↵ nova linha"])
        self.assertEqual(got["en"], ["Enter to send · Shift+Enter new line", "Shift+Enter new line", "⇧↵ new line"])
        self.assertEqual(got["touch"], "")
        self.assertEqual(got["tap"], [])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class OnTheDevice(unittest.TestCase):
    def test_it_listens_on_the_device_in_the_box_language_with_its_vocabulary_shows_the_words_live_and_sends_them_as_voice(self):
        got = _run(self, r"""
globalThis.health = { ready: true, runs_on: 'cpu', language: 'pt', vocabulary: 'herdr, Sysop' };
await settle();
// the phone's recording bar: its level bars and the words that take their place
const meter = document.getElementById('mobile-meter');
meter.insertBefore = (c) => { meter.children.push(c); return c; };
meter.querySelector = (sel) => meter.children.find((c) => sel === '.' + c.className) || null;
document.getElementById('mobile-voice-bars').parentNode = meter;
dom.btnMic.click(); await grant();
const r = rec();
const cfg = { lang: r.lang, local: r.processLocally, continuous: r.continuous, interim: r.interimResults, phrases: (r.phrases || []).map((p) => [p.phrase, p.boost]),
  track: r.started.track === mic.tracks[0], asked: calls.available[calls.available.length - 1] };
r.say('abre o'); const live1 = bubble();
r.say('abre o herdr'); const live2 = bubble();
const bar = [meter.dataset.live, meter.children[0].children[0].textContent];
r.say('abre o herdr', true);
r.say('e roda');
voice.stopVoiceCapture(true);
const stopped = r.stopped;
r.say('e roda os testes', true); r.end();
await tick();
console.log(JSON.stringify({ cfg, live1, live2, bar, barAfter: [meter.dataset.live || '', meter.children[0].children[0].textContent], stopped, sent, after: bubble(), tracks: mic.tracks.map((t) => t.stopped), state: dom.appEl.dataset.voiceState,
  whisperPosts: mic.contexts.filter((c) => c.proc).length }));
""")
        self.assertEqual(got["cfg"], {"lang": "pt-BR", "local": True, "continuous": True, "interim": True,
                                      "phrases": [["herdr", 3], ["Sysop", 3]], "track": True,
                                      "asked": {"langs": ["pt-BR"], "processLocally": True}})
        self.assertEqual(got["live1"]["phase"], "listening")
        self.assertEqual((got["live1"]["text"], got["live2"]["text"]), ("abre o", "abre o herdr"))
        self.assertEqual(got["bar"], ["1", "abre o herdr"], "on a phone the words show in the recording bar")
        self.assertEqual(got["barAfter"], ["", ""])
        self.assertTrue(got["stopped"])
        self.assertEqual(got["sent"], [["abre o herdr e roda os testes", "voice"]])
        self.assertEqual(got["after"], {"phase": "sent", "text": "abre o herdr e roda os testes", "choices": []})
        self.assertEqual((got["tracks"], got["state"], got["whisperPosts"]), ([True], "idle", 0))

    def test_a_run_the_browser_ends_on_its_own_is_followed_by_another_and_the_words_of_both_are_sent(self):
        got = _run(self, r"""
await settle();
dom.btnMic.click(); await grant();
const first = rec();
first.say('primeira parte', true); first.end();
const second = rec();
second.say('segunda parte', true);
voice.stopVoiceCapture(true); second.end();
await tick();
console.log(JSON.stringify({ runs: recs.length, sent, live: dom.appEl.dataset.voiceState }));
""")
        self.assertEqual(got, {"runs": 2, "sent": [["primeira parte segunda parte", "voice"]], "live": "idle"})

    def test_a_browser_that_keeps_ending_at_once_sends_what_it_heard_instead_of_looping(self):
        got = _run(self, r"""
await settle();
dom.btnMic.click(); await grant();
rec().say('só isso', true);
for (let i = 0; i < 5 && dom.appEl.dataset.voiceState === 'recording'; i++) rec().end();
await tick();
console.log(JSON.stringify({ runs: recs.length, sent }));
""")
        self.assertEqual(got, {"runs": 3, "sent": [["só isso", "voice"]]})

    def test_a_vocabulary_the_model_cannot_take_is_dropped_and_listening_goes_on(self):
        got = _run(self, r"""
globalThis.health = { ready: true, runs_on: 'cpu', vocabulary: 'herdr' };
await settle();
dom.btnMic.click(); await grant();
const first = rec();
first.fail('phrases-not-supported');
const second = rec();
console.log(JSON.stringify({ first: first.phrases.length, second: second.phrases.length,
  state: dom.appEl.dataset.voiceState, said: await said() }));
""")
        self.assertEqual(got["first"], 1)
        self.assertEqual(got["second"], 0)
        self.assertEqual(got["state"], "recording")
        self.assertNotIn("phrases", got["said"])

    def test_discard_and_silence_send_nothing(self):
        got = _run(self, r"""
await settle();
const out = {};
dom.btnMic.click(); await grant();
rec().say('não manda isso');
voice.stopVoiceCapture(false);
out.discard = { aborted: rec().aborted, bubble: bubble(), state: dom.appEl.dataset.voiceState };
const realNow = Date.now;
let nowOffset = 0;
Date.now = () => realNow() + nowOffset;
dom.btnMic.click(); await grant();
nowOffset += 300;
voice.stopVoiceCapture(true); rec().end();
await tick();
out.silence = await said();
console.log(JSON.stringify({ out, sent, tracks: mic.tracks.map((t) => t.stopped), want: i18n.t('voice.nothing_heard') }));
""")
        self.assertEqual(got["out"]["discard"], {"aborted": True, "bubble": None, "state": "idle"})
        self.assertTrue(got["out"]["silence"].endswith(got["want"]), got["out"]["silence"])
        self.assertEqual((got["sent"], got["tracks"]), ([], [True, True]))

    def test_a_language_the_device_cannot_do_after_all_is_dropped_and_the_next_tap_goes_another_way(self):
        got = _run(self, r"""
globalThis.health = { ready: true, runs_on: 'cpu' };
await settle();
dom.btnMic.click(); await grant();
rec().fail('language-not-supported');
const out = { said: await said(), device: state.voiceDevice.status, state: dom.appEl.dataset.voiceState };
dom.btnMic.click(); await grant();
out.next = { recs: recs.length, whisper: mic.contexts.filter((c) => c.proc).length };
console.log(JSON.stringify({ out, want: i18n.t('voice.device_failed_retry') }));
""")
        out = got["out"]
        self.assertTrue(out["said"].endswith(got["want"]), out["said"])
        self.assertEqual((out["device"], out["state"]), ("failed", "idle"))
        self.assertEqual(out["next"], {"recs": 1, "whisper": 1}, "the next tap records for Whisper")

    def test_a_pack_to_download_is_asked_for_inside_the_tap_and_used_at_once_when_it_was_already_there(self):
        got = _run(self, r"""
globalThis.device = 'downloadable';
await settle();
dom.btnMic.click();
const inTap = calls.install.length;
await tick(); await grant();
console.log(JSON.stringify({ inTap, asked: calls.install[0], local: rec() && rec().processLocally, status: state.voiceDevice.status,
  state: dom.appEl.dataset.voiceState }));
""")
        self.assertEqual(got, {"inTap": 1, "asked": {"langs": ["pt-BR"], "processLocally": True}, "local": True, "status": "available",
                               "state": "recording"})

    def test_a_pack_the_browser_refuses_stays_refused_for_the_page_though_the_browser_still_says_downloadable(self):
        got = _run(self, r"""
globalThis.device = 'downloadable';
globalThis.installAnswer = () => Promise.resolve(false);
await settle();
dom.btnMic.click(); await tick(); await tick();
const out = { ask: bubble().phase, recs: recs.length };
await settle();
out.after = [state.voiceDevice.status, speech.currentEngine()];
dom.btnMic.click(); await tick();
out.installs = calls.install.length;
console.log(JSON.stringify({ out }));
""")
        out = got["out"]
        self.assertEqual((out["ask"], out["recs"]), ("ask", 0), "refused in the tap: the next way (the service) is asked for")
        self.assertEqual(out["after"], ["failed", "cloud"])
        self.assertEqual(out["installs"], 1, "Automatic does not ask the browser again in this page")

    def test_a_download_that_takes_long_goes_on_while_whisper_hears_this_time_and_says_when_it_is_ready(self):
        got = _run(self, r"""
globalThis.device = 'downloadable';
globalThis.health = { ready: true, runs_on: 'cpu' };
let finish;
globalThis.installAnswer = () => new Promise((r) => { finish = r; });
await settle();
dom.btnMic.click();
await fireInstallWait();
const meanwhile = await said();
await grant();
const whisper = mic.contexts.filter((c) => c.proc).length;
voice.stopVoiceCapture(false);
finish(true); await tick();
console.log(JSON.stringify({ meanwhile, whisper, recs: recs.length, ready: await said(), status: state.voiceDevice.status,
  want: [i18n.t('voice.device_downloading_meanwhile', { lang: 'pt-BR' }), i18n.t('voice.device_ready', { lang: 'pt-BR' })] }));
""")
        self.assertTrue(got["meanwhile"].endswith(got["want"][0]), got["meanwhile"])
        self.assertEqual((got["whisper"], got["recs"], got["status"]), (1, 0, "available"))
        self.assertTrue(got["ready"].endswith(got["want"][1]), got["ready"])


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class TheMicrophoneOfTheBrowsersRecognition(unittest.TestCase):
    """A browser without the new API (SpeechRecognition.available: Safari, and every browser on an iPhone, Chrome included) opens the
    microphone by itself. Holding a second stream and a level meter on it made the second Speak of a page hear nothing."""

    def test_where_the_recognizer_opens_the_microphone_itself_the_page_does_not_open_one_beside_it(self):
        got = _run(self, r"""
delete FakeRec.available; delete FakeRec.install;   // what WebKit has: webkitSpeechRecognition, no available() or install()
globalThis.SpeechRecognition = FakeRec;
speech.setCloudConsent(true);   // the service was agreed to once
await settle();
const out = [];
for (let round = 0; round < 3; round++) {   // Speak again and again: every run listens, with no microphone of the page beside it
  dom.btnMic.click(); await grant();
  out.push({ mic: mic.calls, track: rec().started.track, state: dom.appEl.dataset.voiceState });
  rec().say('hello', true);
  voice.stopVoiceCapture(true); rec().end(); await tick();
}
console.log(JSON.stringify(out));
""")
        self.assertEqual([r["mic"] for r in got], [0, 0, 0], "the page opened a microphone beside the recognizer's own")
        self.assertEqual([r["track"] for r in got], [None, None, None])
        self.assertEqual([r["state"] for r in got], ["recording"] * 3)

    def test_where_the_recognizer_takes_a_track_the_page_gives_it_its_microphone_and_closes_it_after_each_talk(self):
        got = _run(self, r"""
await settle();
const out = [];
for (let round = 0; round < 2; round++) {
  dom.btnMic.click(); await grant();
  const track = rec().started.track;
  out.push({ mic: mic.calls, hasTrack: Boolean(track) });
  rec().say('hello', true);
  voice.stopVoiceCapture(true); rec().end(); await tick();
  out[round].stopped = track.stopped;
}
console.log(JSON.stringify(out));
""")
        self.assertEqual([r["mic"] for r in got], [1, 2])
        self.assertEqual([(r["hasTrack"], r["stopped"]) for r in got], [(True, True)] * 2)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class TheBrowsersService(unittest.TestCase):
    def test_it_is_used_only_after_a_yes_asked_in_the_conversation_once_per_browser(self):
        got = _run(self, r"""
globalThis.device = 'unavailable';
await settle();
const out = {};
dom.btnMic.click(); await tick();
out.ask = { bubble: bubble(), mic: mic.calls, recs: recs.length };
choose(1);
out.no = { said: await said(), mic: mic.calls, consent: speech.cloudConsented() };
dom.btnMic.click(); await tick();
out.again = bubble().phase;
choose(0); await grant();
out.yes = { local: rec().processLocally, state: dom.appEl.dataset.voiceState, consent: speech.cloudConsented() };
voice.stopVoiceCapture(false);
dom.btnMic.click(); await grant();
out.later = { recs: recs.length, state: dom.appEl.dataset.voiceState };
console.log(JSON.stringify({ out, want: ['cloud_ask', 'cloud_yes', 'cloud_no', 'cloud_declined'].map((k) => i18n.t('voice.' + k)) }));
""")
        out, (ask, yes, no, declined) = got["out"], got["want"]
        self.assertEqual(out["ask"], {"bubble": {"phase": "ask", "text": ask, "choices": [yes, no]}, "mic": 0, "recs": 0})
        self.assertTrue(out["no"]["said"].endswith(declined))
        self.assertEqual((out["no"]["mic"], out["no"]["consent"]), (0, False))
        self.assertEqual(out["again"], "ask")
        self.assertEqual(out["yes"], {"local": False, "state": "recording", "consent": True})
        self.assertEqual(out["later"], {"recs": 2, "state": "recording"}, "asked once: the next tap listens at once")

    def test_with_nothing_to_make_words_speak_says_why_in_the_words_of_the_choice(self):
        got = _run(self, r"""
delete globalThis.SpeechRecognition;
await settle();
const out = {};
for (const pref of ['auto', 'box', 'device', 'cloud']) {
  speech.setStoredEngine(pref);
  dom.btnMic.click();
  out[pref] = await said();
}
console.log(JSON.stringify({ out, mic: mic.calls, want: { auto: i18n.t('voice.engine_none'), box: i18n.t('voice.engine_box_missing'),
  device: i18n.t('voice.engine_device_missing'), cloud: i18n.t('voice.engine_cloud_missing') } }));
""")
        for pref, words in got["want"].items():
            self.assertTrue(got["out"][pref].endswith(words), (pref, got["out"][pref]))
        self.assertEqual(got["mic"], 0)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class TheHomeScreenApp(unittest.TestCase):
    # an iPhone's Home Screen app: its browser recognition starts and then hears nothing (WebKit 321436), so Speak never takes it there
    def test_the_box_is_the_only_way_and_without_it_speak_says_so_and_listens_to_nothing(self):
        got = _run(self, r"""
navigator.standalone = true;
const out = {};
globalThis.health = { ready: true, runs_on: 'cpu', recognizer: 'whisper' };   // slow Whisper: a tab would take the device first
await settle(); out.whisper = speech.currentPlan().map((s) => s.engine);
globalThis.health = null;
await settle(); out.none = speech.currentPlan().map((s) => s.engine);
for (const pref of ['auto', 'cloud']) {
  speech.setStoredEngine(pref);
  dom.btnMic.click();
  out[pref] = await said();
}
console.log(JSON.stringify({ out, recs: recs.length, mic: mic.calls, want: i18n.t('voice.engine_app_needs_box') }));
""")
        self.assertEqual(got["out"]["whisper"], ["box"])
        self.assertEqual(got["out"]["none"], [])
        self.assertTrue(got["out"]["auto"].endswith(got["want"]), got["out"]["auto"])
        self.assertTrue(got["out"]["cloud"].endswith(got["want"]), got["out"]["cloud"])
        self.assertEqual((got["recs"], got["mic"]), (0, 0))


if __name__ == "__main__":
    unittest.main()
