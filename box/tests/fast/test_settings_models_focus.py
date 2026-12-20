"""Settings › Local models and Voice keep the form while a job runs (public/app/settings-models.js, settings.js, voice.js): a download,
tuning or engine update changes only its own text and bar, a redraw gives the focus back by id, an addon install on the Voice page does
not take the field typed in; every failure is worded (never "Failed to fetch" or "HTTP 500"); Unload and Basalt Remove ask twice; the
engine update's Cancel says it waits and words a failure; sizes and speeds are in the page's language; the voice probe follows the
truth and a refused speech start goes back to idle.

Real programs: the page modules under node, on the stub page of test_settings_jobs.py (elements with attributes, children, listeners
and a value with a selection; a fake fetch per case; each read of a job waits for step(), so a job "ticks" as fast as the case wants)
and the fake page of test_voice_web.py for voice.js. Run with: python3 -W error tests/fast/test_settings_models_focus.py
"""
import os
import shutil
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import test_settings_jobs as sj  # noqa: E402  (only its stub page and runner: its test classes are not imported by name)
import test_voice_web as vw  # noqa: E402  (only its fake page and runner)

MODELS = r"""
const MODELS = {
  available: true, device: 'gpu', plan_device: 'gpu', gpu: { free_mb: 12000, total_mb: 16303 },
  service: { running: true, loaded: true, loaded_model: 'm1', loaded_device: 'gpu', url: 'http://127.0.0.1:1/v1' },
  model: 'm1', auto: 'm1', settings: { model: 'm1' }, box_settings: {}, host_settings: {}, headroom_mb: 2048,
  engine_info: { gpu: { installed: true, source: 'pinned', version: 'b1' } }, basalt: { supported: true, installed: true, version: '0.1' },
  models: [
    { name: 'm1', size: 1.5e9, need_mb: 4000, context: 8192, downloaded: true,
      plan: { fits: true, device: 'gpu', context: 8192, ubatch: 512, kv: 'q8_0', gpu_mb: 3000 } },
    { name: 'm2', size: 2e9, need_mb: 5000, context: 8192, downloaded: false },
  ],
};
state.settingsOpen = true; state.settingsSection = 'models'; state.models = MODELS;
const M = await import('./settings-models.js');
const i18n = await import('./i18n.js');
const posts = () => calls.filter((c) => c.method === 'POST').map((c) => c.url);
"""


def run(test, body):
    return sj.run_node(test, MODELS + body)


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class ModelsJobs(unittest.TestCase):
    def test_typing_in_the_search_during_a_download_keeps_the_field(self):
        got = run(self, r"""
let reads = 0;
globalThis.answer = (m, url) => {
  if (url === '/api/models/m2/fetch') return { status: 202, body: { job: { id: 'd1', state: 'running', action: 'fetch', target: 'm2', progress: '' } } };
  if (url.startsWith('/api/jobs/')) { reads += 1; return { status: 200, body: { id: 'd1', state: reads > 6 ? 'ok' : 'running', action: 'fetch', target: 'm2', progress: `swarmbox-models: ${reads}0%` } }; }
  return { status: 200, body: MODELS };
};
settings.renderSettingsBody();
const job = byId('models-download-m2').click();
await tick(5);
await step();   // the first line turns the row into its progress: one redraw
const box = byId('models-search');
box.focus();
const before = redraws;
const progress = [];
for (const ch of 'qwen3') {
  box.value += ch; box.selectionStart = box.selectionEnd = box.value.length;
  await box.fire('input');
  await step();
  progress.push(byId('models-row-progress').textContent);
}
const mid = { same: byId('models-search') === box, redraws: redraws - before, focused: document.activeElement === box };
await step(); await job; await tick(10);
const after = byId('models-search');
console.log(JSON.stringify({ mid, progress, value: after.value, focused: document.activeElement === after, caret: [after.selectionStart, after.selectionEnd] }));
""")
        self.assertEqual(got["mid"], {"same": True, "redraws": 0, "focused": True})
        self.assertEqual(got["progress"], ["20%", "30%", "40%", "50%", "60%"])
        self.assertEqual(got["value"], "qwen3")
        self.assertTrue(got["focused"])                    # the redraws at the end gave the focus and the caret back
        self.assertEqual(got["caret"], [5, 5])

    def test_a_focused_cancel_keeps_the_focus_through_a_tuning(self):
        got = run(self, r"""
const PH = ['loading', 'prompt', 'generating', 'measuring'];
const detail = (k, second = false) => ({ configs: [{ state: second ? 'ok' : 'running', ubatch: 512, gen_tps: 40, prefill_tps: 900, gpu_mb: 3000 },
  { state: second ? 'running' : 'waiting', ubatch: 1024 }], current: second ? 1 : 0, phase: PH[k % 4], phase_s: k, rate: k, tokens: k,
  elapsed_s: k, eta_s: 120, free_mb: 8000 });
let reads = 0;
globalThis.answer = (m, url) => {
  if (url.startsWith('/api/jobs/')) {
    reads += 1;
    return { status: 200, body: { id: 't1', state: reads > 8 ? 'ok' : 'running', action: 'tune', target: 'm1', cancellable: true, detail: detail(reads, reads > 6) } };
  }
  return { status: 200, body: MODELS };
};
state.modelsOpen = 'm1';
settings.renderSettingsBody();
const job = M.followModelJob({ id: 't1', state: 'running', action: 'tune', target: 'm1', cancellable: true, detail: detail(0) });
await tick(2);
const cancel = byId('models-tune-cancel');
cancel.focus();
const before = redraws;
const heads = [];
for (let i = 0; i < 6; i += 1) { await step(); heads.push(byId('models-tune-head').textContent); }
const ticks = { same: byId('models-tune-cancel') === cancel, focused: document.activeElement === cancel, redraws: redraws - before,
  bar: byId('models-tune-bar').getAttribute('aria-valuenow'), label: byId('models-tune-bar').getAttribute('aria-label') };
await step();   // the first configuration ended: the list changes, so the body is drawn again
const shape = { redrawn: byId('models-tune-cancel') !== cancel, focused: document.activeElement === byId('models-tune-cancel') };
await step(); await step(); await job; await tick(10);
console.log(JSON.stringify({ ticks, heads, shape }));
""")
        self.assertEqual(got["ticks"]["redraws"], 0, got)
        self.assertTrue(got["ticks"]["same"] and got["ticks"]["focused"], got)
        self.assertEqual(got["ticks"]["label"], "Tuning progress of m1")
        self.assertEqual(got["heads"][-1], "Configuration 1 of 2 · 0:06 · about 2 min left", got)
        self.assertEqual(got["shape"], {"redrawn": True, "focused": True})

    def test_failures_are_worded_never_the_browsers_or_a_status(self):
        got = run(self, r"""
globalThis.answer = (m, url) => {
  if (url.startsWith('/api/models/search')) return null;                       // the network: fetch throws "Failed to fetch"
  if (url === '/api/models/m1/params') return { status: 500, body: {} };       // a status with no words
  return { status: 200, body: MODELS };
};
state.modelsSearchQ = 'qwen'; state.modelsOpen = 'm1';
settings.renderSettingsBody();
await byId('models-search').fire('keydown', { key: 'Enter' }); await tick(5);
const search = document.querySelector('[role="status"]').textContent;
await byId('models-params-save').click(); await tick(10);
const params = document.querySelectorAll('[role="status"]').map((n) => n.textContent);
console.log(JSON.stringify({ search, params }));
""")
        self.assertEqual(got["search"], "The search failed: the Web Studio did not answer. Try again.")
        self.assertIn("The parameters could not be saved: no reason given. They did not change; try again.", got["params"])

    def test_unload_and_basalt_remove_ask_before_they_run(self):
        got = run(self, r"""
globalThis.answer = () => ({ status: 200, body: MODELS });
settings.renderSettingsBody();
byId('models-unload').focus();
await byId('models-unload').click();
const armed = { text: byId('models-unload').textContent, focused: document.activeElement === byId('models-unload'), posts: posts() };
await document.activeElement.click(); await tick(10);
const unloaded = posts();
await byId('models-engine-basalt-reset').click();
const remove = { text: byId('models-engine-basalt-reset').textContent, posts: posts().length };
console.log(JSON.stringify({ armed, unloaded, remove }));
""")
        self.assertEqual(got["armed"], {"text": "Confirm: stops what uses the model", "focused": True, "posts": []})
        self.assertEqual(got["unloaded"], ["/api/models/unload"])
        self.assertEqual(got["remove"], {"text": "Confirm", "posts": 1})

    def test_the_engine_update_reads_in_the_page_language_and_its_cancel_says_it_waits(self):
        got = run(self, r"""
i18n.setLocale('pt-BR');
const EJ = { id: 'e1', state: 'running', action: 'engine_update', target: 'llamacpp', cancellable: true,
  detail: { phase: 'downloading', asset: 'llama.tar.gz', got_mb: 1536.4, total_mb: 2048, mbps: 12.34, pct: 40, tag: 'b2' } };
globalThis.answer = (m, url) => {
  if (url === '/api/jobs/e1/cancel') return null;
  if (url.startsWith('/api/jobs/')) return { status: 200, body: EJ };
  return { status: 200, body: MODELS };
};
settings.renderSettingsBody();
const job = M.followModelJob(EJ);
await tick(2);
const line = byId('models-engine-now').textContent;
byId('models-engine-cancel').click();
const waiting = { text: byId('models-engine-cancel').textContent, disabled: byId('models-engine-cancel').disabled };
await step(); await step(); await tick(5);   // the poll that was waiting, then the cancel, which cannot reach the Studio
const failed = { msg: document.querySelector('[role="status"]').textContent, disabled: byId('models-engine-cancel').disabled };
console.log(JSON.stringify({ line, waiting, failed }));
process.exit(0);
""")
        self.assertEqual(got["line"], "Baixando: llama.tar.gz · 1.536,4 / 2.048 MB · 12,3 MB/s")
        self.assertEqual(got["waiting"], {"text": "Cancelando…", "disabled": True})
        self.assertEqual(got["failed"], {"msg": "Não deu para cancelar: o Web Studio não respondeu. Continua rodando; tente de novo.", "disabled": False})


@unittest.skipUnless(shutil.which("node"), "node not on PATH")
class VoicePage(unittest.TestCase):
    def test_the_on_the_box_way_names_the_real_recognizer_and_says_fast_or_slower(self):
        got = sj.run_node(self, r"""
state.settingsOpen = true; state.settingsSection = 'voice';
state.boxConfig = { addons: [{ name: 'voice', installed: true, updatePolicy: 'image' }], voice: { settings: {} } };
globalThis.answer = () => ({ status: 200, body: {} });
state.voiceAddonAvailable = true;
const read = (runsOn, recognizer) => {
  state.voiceBox = { runsOn, recognizer, language: '', vocabulary: '' };
  settings.renderSettingsBody();
  const badge = (id) => { const b = document.getElementById(id).querySelector('.s-badge'); return b ? [b.textContent, b.className] : null; };
  return { box: badge('voice-engine-box'), auto: badge('voice-engine-auto') };
};
console.log(JSON.stringify({ parakeet: read('cpu', 'parakeet'), gpu: read('gpu', 'whisper'), cpu: read('cpu', 'whisper'), old: read('cpu', '') }));
""")
        self.assertEqual(got["parakeet"]["box"], ["answers: Parakeet (fast)", "s-badge ok"], "never 'on the CPU (slower)' for Parakeet")
        self.assertEqual(got["gpu"]["box"], ["answers: Whisper on the GPU (fast)", "s-badge ok"])
        self.assertEqual(got["cpu"]["box"], ["answers: Whisper on the CPU (slower)", "s-badge warn"])
        self.assertEqual(got["old"]["box"], got["cpu"]["box"], "an older box that does not name its recognizer: Whisper")
        self.assertEqual(got["parakeet"]["auto"][0], "Active now: On the box (Parakeet)", "Automatic takes the box first")
        self.assertEqual(got["gpu"]["auto"][0], "Active now: On the box (Whisper, GPU)")

    def test_parakeet_is_the_recognizer_until_whisper_is_chosen_which_is_then_kept_as_auto(self):
        got = sj.run_node(self, r"""
state.settingsOpen = true; state.settingsSection = 'voice';
const field = (value) => ({ value, default: 'parakeet-v3', custom: value !== 'parakeet-v3', box: value !== 'parakeet-v3' });
state.boxConfig = { addons: [{ name: 'voice', installed: true, updatePolicy: 'image' }],
  voice: { settings: { 'voice.stt.model': field('parakeet-v3') } } };
globalThis.answer = () => ({ status: 200, body: {} });
const seen = () => ({ chosen: document.querySelectorAll('[role="radio"][aria-checked="true"]').map((b) => b.textContent),
  whisperModel: Boolean(document.getElementById('host-voice-voice-stt-model')) });
settings.renderSettingsBody();
const before = seen();
await document.querySelectorAll('[role="radio"]').find((b) => b.textContent === 'Whisper').click();
await tick(5);
const posted = calls.filter((c) => c.method === 'POST').map((c) => [c.url, c.body]);
state.pendingBoxSettings.clear();
state.boxConfig.voice.settings['voice.stt.model'] = field('auto');   // the box keeps the choice
settings.renderSettingsBody();
console.log(JSON.stringify({ before, posted, after: seen() }));
""")
        self.assertIn("Parakeet", got["before"]["chosen"], "the default, on a box with a GPU as without")
        self.assertFalse(got["before"]["whisperModel"])
        self.assertEqual(got["posted"], [["/api/box-settings", {"settings": {"voice.stt.model": "auto"}}]], "Whisper chosen: auto, its GPU or CPU model")
        self.assertIn("Whisper", got["after"]["chosen"])
        self.assertTrue(got["after"]["whisperModel"])

    def test_an_addon_install_does_not_take_the_field_typed_in(self):
        got = sj.run_node(self, r"""
state.settingsOpen = true; state.settingsSection = 'voice';
state.boxConfig = { addons: [{ name: 'voice', installed: true, updatePolicy: 'image' }], voice: { settings: {} } };
let reads = 0;
globalThis.answer = (m, url) => {
  if (url === '/api/addons/voice/update') return { status: 202, body: { job: { id: 'a1', state: 'running', action: 'update', progress: '' } } };
  if (url.startsWith('/api/jobs/')) { reads += 1; return { status: 200, body: { id: 'a1', state: reads > 5 ? 'failed' : 'running', action: 'update', progress: `step ${reads}`, error: 'x', message: 'pip could not reach the index of the Python packages, check the network' } }; }
  return { status: 200, body: {} };
};
settings.renderSettingsBody();
const job = settings.addonActionLive('voice', 'update');
await tick(5);
await step();   // the first line shows: one redraw
const field = document.querySelectorAll('[type="text"]').find((n) => n.id.startsWith('host-voice-'));
field.focus();
const before = redraws;
for (const ch of 'abc') { field.value += ch; await field.fire('input'); await step(); }
const mid = { same: document.getElementById(field.id) === field, redraws: redraws - before,
  progress: document.querySelector('[data-addon-progress="voice"]').textContent };
await step(); await step(); await job; await tick(5);
const badge = document.querySelector('.addon-badge');
console.log(JSON.stringify({ mid, focused: document.activeElement && document.activeElement.id === field.id,
  badge: [badge.textContent, badge.getAttribute('title'), badge.getAttribute('role')] }));
""")
        self.assertEqual(got["mid"], {"same": True, "redraws": 0, "progress": "step 4"})
        self.assertTrue(got["focused"])
        self.assertEqual(got["badge"][1:], ["pip could not reach the index of the Python packages, check the network", "status"])
        self.assertEqual(got["badge"][0], "Update failed")   # on the page the whole word, cut by CSS only

    def test_the_vocabulary_is_one_field_with_no_box_mark_or_host_value_and_emptying_it_saves_empty(self):
        got = sj.run_node(self, r"""
state.settingsOpen = true; state.settingsSection = 'voice';
state.boxConfig = { addons: [{ name: 'voice', installed: true, updatePolicy: 'image' }], voice: { settings: {
  'voice.stt.vocabulary': { value: 'herdr, Sysop', default: '', custom: true, box: true },
  'voice.language': { value: 'pt', default: 'auto', custom: true, box: true } } } };
globalThis.answer = () => ({ status: 200, body: {} });
settings.renderSettingsBody();
const row = (id) => { const f = document.getElementById(id); let r = f; while (r && !(r.className || '').split(' ').includes('s-row')) r = r.parent; return r; };
const look = (id) => { const r = row(id); return { badge: Boolean(r.querySelector('.s-badge')), useHost: Boolean(r.querySelector('.s-use-host')) }; };
const out = { vocabulary: look('host-voice-voice-stt-vocabulary'), language: look('host-voice-voice-language') };
const field = document.getElementById('host-voice-voice-stt-vocabulary');
field.value = '';
await field.fire('change');
await tick(5);
out.posted = calls.filter((c) => c.method === 'POST').map((c) => c.body);
console.log(JSON.stringify(out));
""")
        self.assertEqual(got["vocabulary"], {"badge": False, "useHost": False}, "one setting: no 'set in the box', no 'Use the host's'")
        self.assertEqual(got["language"], {"badge": True, "useHost": True}, "the other voice settings keep both layers")
        self.assertEqual(got["posted"], [{"settings": {"voice.stt.vocabulary": ""}}])

    def test_a_voice_setting_applied_in_the_box_is_announced_and_others_are_not(self):
        got = sj.run_node(self, r"""
state.settingsOpen = true; state.settingsSection = 'voice';
state.boxConfig = { addons: [{ name: 'voice', installed: true, updatePolicy: 'image' }], voice: { settings: {} } };
const events = [];
globalThis.CustomEvent = class { constructor(type) { this.type = type; } };
window.dispatchEvent = (e) => { events.push(e.type); return true; };
globalThis.answer = (m, url) => (url === '/api/box-settings' ? { status: 200, body: { restart_web: true, applied: [], jobs: [] } } : { status: 200, body: {} });
await settings.applyBoxSettings({ 'voice.stt.model': 'auto' });
const voice = events.slice();
await settings.applyBoxSettings({ 'sysop.max_steps': '9' });
console.log(JSON.stringify({ voice, after: events }));
""")
        self.assertEqual(got["voice"], ["swarmbox:voice-applied"])
        self.assertEqual(got["after"], ["swarmbox:voice-applied"], "a sysop setting does not make the page ask the voice front again")

    def test_after_a_voice_setting_the_page_asks_the_box_again_and_names_the_new_recognizer(self):
        got = vw.run_client(self, r"""
await tick(5);
let probes = 0;
globalThis.fetch = async (url) => {
  if (url !== '/voice/health') return { ok: false, json: async () => ({}) };
  probes += 1;   // the front is back, now with Whisper
  return { ok: true, json: async () => ({ ok: true, runs_on: 'cpu', recognizer: probes > 1 ? 'whisper' : '' }) };
};
state.voiceBox = { runsOn: 'cpu', recognizer: 'parakeet', language: '', vocabulary: '' };
voice.VOICE_RESTART_PROBES_MS.splice(0, voice.VOICE_RESTART_PROBES_MS.length, 0, 30);
voice.followVoiceRestart();
await tick(120);
console.log(JSON.stringify({ probes, recognizer: state.voiceBox.recognizer }));
""")
        self.assertEqual(got, {"probes": 2, "recognizer": "whisper"})

    def test_the_probe_follows_the_front_and_a_refused_start_goes_back_to_idle(self):
        got = vw.run_client(self, r"""
await tick(5);
let probes = 0;
const fetch0 = globalThis.fetch;
globalThis.fetch = (url, opts) => { if (url === '/voice/health') probes += 1; return fetch0(url, opts); };
globalThis.voiceUp = false;
dom.settingsNavEl.on.click.forEach((fn) => fn({ target: { closest: (sel) => (sel.includes('"voice"') ? {} : null) } }));
await tick(5);
const cleared = { probes, available: state.voiceAddonAvailable };
const live = new Set();
const si = globalThis.setInterval, ci = globalThis.clearInterval;
globalThis.setInterval = (fn, ms) => { const h = si(fn, ms); live.add(h); return h; };
globalThis.clearInterval = (h) => { live.delete(h); ci(h); };
// the new API (available()): the page opens the microphone for the recognizer, and must close it when the start is refused
globalThis.SpeechRecognition = class { static available() { return Promise.resolve('unavailable'); } start() { throw Object.assign(new Error('raw'), { name: 'InvalidStateError' }); } stop() {} abort() {} };
globalThis.localStorage = { getItem: (k) => (k === 'swarmbox-voice-cloud-ok' ? '1' : null), setItem() {}, removeItem() {} };   // the service was allowed
voice.startVoiceCapture();
await grant();
const msg = await said();
console.log(JSON.stringify({ cleared, state: dom.appEl.dataset.voiceState, timers: live.size, msg, mic: mic.tracks.map((t) => t.stopped) }));
""")
        self.assertEqual(got["cleared"], {"probes": 1, "available": False})
        self.assertEqual(got["state"], "idle")
        self.assertEqual(got["timers"], 0)
        self.assertEqual(got["msg"], "Speech recognition could not start: tap Speak to try again.")
        self.assertEqual(got["mic"], [True], "the microphone opened for it is closed")


if __name__ == "__main__":
    unittest.main()
