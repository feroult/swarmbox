// Where the words of Speak are made, for THIS browser: the box's recognizer (Parakeet or Whisper), the browser's recognition on this device (no audio leaves it), or
// the browser's recognition service (the audio goes to the browser maker). Two browsers on the same box are two different places (one has
// the language pack, the other has no recognition at all), so the choice and the consent to the service live here (localStorage), never in
// the box's configuration. What the box says (its recognizer answers, which one and where it runs, the language and the vocabulary) comes
// from /voice/health.
//
// Pure where it can be: planEngines() decides from what is known, voice.js runs the plan.

import { state, dom } from './state.js';
import { locale, t } from './i18n.js';
import { fitWhole } from './sysop-layout.js';

export const ENGINES = ['auto', 'box', 'device', 'cloud'];
const ENGINE_KEY = 'swarmbox-voice-engine';
const CLOUD_KEY = 'swarmbox-voice-cloud-ok';
// what the box's vocabulary gives the recognizer: at most this many names, each this long (a boost of contextual biasing, spec 0..10)
const MAX_PHRASES = 50;
const MAX_PHRASE_LEN = 60;
export const PHRASE_BOOST = 3;
// what install() answered in this page, per language: the browser keeps saying downloadable (it hides what is installed until a page asks),
// so a pack seen there stays available and one refused stays failed until a new try
const installed = new Map();

function storage() {
  try { return typeof localStorage !== 'undefined' ? localStorage : null; } catch (_) { return null; }
}

// the choice of this browser: auto (default), box, device or cloud
export function storedEngine() {
  const s = storage();
  let v = '';
  try { v = s ? s.getItem(ENGINE_KEY) || '' : ''; } catch (_) {}
  return ENGINES.includes(v) ? v : 'auto';
}

export function setStoredEngine(engine) {
  const s = storage();
  if (!s || !ENGINES.includes(engine)) return;
  try {
    if (engine === 'auto') s.removeItem(ENGINE_KEY);
    else s.setItem(ENGINE_KEY, engine);
    // choosing the service by name, with its warning beside it, is the consent
    if (engine === 'cloud') s.setItem(CLOUD_KEY, '1');
  } catch (_) {}
}

// whether this browser was told yes, once, to send the audio to the browser's recognition service
export function cloudConsented() {
  const s = storage();
  try { return Boolean(s && s.getItem(CLOUD_KEY) === '1'); } catch (_) { return false; }
}

export function setCloudConsent(ok) {
  const s = storage();
  if (!s) return;
  try {
    if (ok) s.setItem(CLOUD_KEY, '1');
    else {
      s.removeItem(CLOUD_KEY);
      if (storedEngine() === 'cloud') s.removeItem(ENGINE_KEY);
    }
  } catch (_) {}
}

export function recognizerClass() {
  if (typeof window === 'undefined') return null;
  return window.SpeechRecognition || window.webkitSpeechRecognition || null;
}

// An iPhone's Home Screen app (navigator.standalone, which only iOS has). Its browser recognition starts, lights the microphone and then
// hears nothing until the app is closed and opened again (WebKit bugs 321436 and 225298), so there Speak never takes it: the box's
// recognizer is the only way in the app.
export function iosHomeScreenApp(nav = typeof navigator !== 'undefined' ? navigator : null) {
  return Boolean(nav && nav.standalone === true);
}

// the browser recognition Speak may use here: none in an iPhone's Home Screen app (iosHomeScreenApp)
export function usableRecognizer() {
  return iosHomeScreenApp() ? null : recognizerClass();
}

// the language tag the browser's recognition listens for: the box's voice.language when it names one (its region from the Studio's
// language when they share the base: `pt` and a pt-BR Studio is pt-BR), else the Studio's language. The recognizer needs a real tag:
// `auto` is not one.
export function speechLang(boxLanguage = state.voiceBox.language, studio = locale()) {
  const box = String(boxLanguage || '').trim();
  if (!box || box === 'auto' || !/^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$/.test(box)) return studio;
  const base = box.split('-')[0].toLowerCase();
  if (!box.includes('-') && studio.split('-')[0].toLowerCase() === base) return studio;
  return box;
}

// the names of the box's vocabulary (voice.stt.vocabulary, "SwarmBox, herdr, Sysop"), as phrases: split on commas, semicolons and
// line ends, trimmed, without repeats (case ignored) or empties, capped
export function speechPhrases(vocabulary = state.voiceBox.vocabulary) {
  const out = [];
  const seen = new Set();
  for (const raw of String(vocabulary || '').split(/[,;\n]/)) {
    const p = raw.trim().replace(/\s+/g, ' ');
    if (!p || p.length > MAX_PHRASE_LEN || seen.has(p.toLowerCase())) continue;
    seen.add(p.toLowerCase());
    out.push(p);
    if (out.length >= MAX_PHRASES) break;
  }
  return out;
}

// What Speak will try, in order, for a choice and what is known now:
//   box:    '' (no recognizer answers), 'parakeet' (Parakeet, on the CPU), 'gpu' (Whisper on the GPU) or 'cpu' (Whisper on the CPU)
//   device: the on-device status for the language: available | downloadable | downloading | failed (refused or broken in this page) |
//           unavailable
//   cloud:  whether the browser has a recognizer at all (the service)
// auto: the box when it is fast (Parakeet, a few times faster than Whisper on the CPU; Whisper on a GPU, under a second), then this
// device, then Whisper on the CPU (good words, slow on a small box), then the service. A device that needs its language pack is tried with an install (it may be there already: the browser hides that until
// the page asks once); one downloading is skipped. Each step is { engine, install? }.
export function planEngines(pref, { box = '', device = 'unavailable', cloud = false } = {}) {
  const deviceStep = device === 'available' ? { engine: 'device' }
    : device === 'downloadable' ? { engine: 'device', install: true }
      : null;
  if (pref === 'box') return box ? [{ engine: 'box' }] : [];
  if (pref === 'device') {   // chosen by name: a pack on its way or refused before is asked for again
    if (device === 'downloading' || device === 'failed') return [{ engine: 'device', install: true }];
    return deviceStep ? [deviceStep] : [];
  }
  if (pref === 'cloud') return cloud ? [{ engine: 'cloud' }] : [];
  const fast = box === 'parakeet' || box === 'gpu';
  const plan = [];
  if (fast) plan.push({ engine: 'box' });
  if (deviceStep) plan.push(deviceStep);
  if (box && !fast) plan.push({ engine: 'box' });
  if (cloud) plan.push({ engine: 'cloud' });
  return plan;
}

// what the on-device recognition is for the language Speak listens in now: what was asked, or, for a language not asked yet (the Studio's
// language changed), worth an install in the tap when the browser has one (it answers at once when the pack is there)
function deviceStatus(lang = speechLang()) {
  const R = usableRecognizer();
  if (!R) return 'unavailable';
  if (state.voiceDevice.lang === lang) return state.voiceDevice.status;
  return R && typeof R.install === 'function' && typeof R.available === 'function' ? 'downloadable' : 'unavailable';
}

// what the box's recognizer is right now: parakeet, gpu (Whisper on the GPU), cpu (Whisper on the CPU, also when the box did not say: an
// older box), or '' (no recognizer answers, or it cannot run: runsOn none)
export function boxWhere() {
  if (!state.voiceAddonAvailable || state.voiceBox.runsOn === 'none') return '';
  if (state.voiceBox.recognizer === 'parakeet') return 'parakeet';
  return state.voiceBox.runsOn === 'gpu' ? 'gpu' : 'cpu';
}

// the plan for this browser now
export function currentPlan() {
  return planEngines(storedEngine(), {
    box: boxWhere(),
    device: deviceStatus(),
    cloud: Boolean(usableRecognizer()),
  });
}

// the engine Speak uses first now ('' when none)
export function currentEngine() {
  const step = currentPlan()[0];
  return step ? step.engine : '';
}

// the hint beside Speak (G55): the composer's keys on a desktop, "Enter to send · Shift+Enter new line"; nothing on a touch screen,
// where the keyboard has no Shift+Enter to learn
export function touchScreen(win = typeof window !== 'undefined' ? window : null) {
  try { return Boolean(win && win.matchMedia && win.matchMedia('(pointer: coarse)').matches); } catch (_) { return false; }
}
export function syncVoiceHint() {
  if (!dom.voiceHintEl) return;
  // the panel is narrow beside a terminal: the shorter words, then the keys' signs, before nothing
  const choices = touchScreen() ? [] : [t('voice.hint_keys'), t('voice.hint_keys_short'), t('voice.hint_keys_signs')];
  dom.voiceHintEl.fitChoices = choices;
  dom.voiceHintEl.textContent = choices[0] || '';
  fitWhole(dom.voiceHintEl);
}

// a screen that gains or loses its touch pointer (a tablet's keyboard, a devtools emulation) gets the hint of what it is now
try { if (typeof window !== 'undefined' && window.matchMedia) window.matchMedia('(pointer: coarse)').addEventListener('change', () => syncVoiceHint()); } catch (_) {}

// What this browser can do on the device for a language: the status of SpeechRecognition.available() (Chrome and Edge 139+), or
// unavailable (no recognizer, an older one, Safari, Firefox). Kept in state.voiceDevice.
export async function probeDevice(lang = speechLang()) {
  const R = recognizerClass();
  let status = 'unavailable';
  if (R && typeof R.available === 'function') {
    try {
      const got = await R.available({ langs: [lang], processLocally: true });
      if (['available', 'downloadable', 'downloading', 'unavailable'].includes(got)) status = got;
    } catch (_) {}
  }
  if (status === 'downloadable' && installed.has(lang)) status = installed.get(lang) ? 'available' : 'failed';
  // the device failed in this page (a language its model cannot do after all): it stays failed until a new install
  if (status !== 'unavailable' && state.voiceDevice.lang === lang && state.voiceDevice.status === 'failed' && installed.get(lang) !== true) status = 'failed';
  state.voiceDevice = { lang, status };
  return status;
}

// a device that broke in this page (voice.js: language-not-supported after all): failed until a new install
export function markDeviceFailed(lang = speechLang()) {
  installed.delete(lang);
  state.voiceDevice = { lang, status: 'failed' };
}

// Ask the browser for the language pack: it must run inside a tap (the browser refuses a download without one). Resolves true when the
// pack is there (at once when it already was). Never rejects.
export function installDevice(lang = speechLang()) {
  const R = recognizerClass();
  if (!R || typeof R.install !== 'function') return Promise.resolve(false);
  if (!(state.voiceDevice.lang === lang && state.voiceDevice.status === 'available')) state.voiceDevice = { lang, status: 'downloading' };
  let p;
  try {
    p = Promise.resolve(R.install({ langs: [lang], processLocally: true }));
  } catch (_) {
    p = Promise.resolve(false);
  }
  return p.then((ok) => Boolean(ok), () => false).then((ok) => {
    installed.set(lang, ok);
    state.voiceDevice = { lang, status: ok ? 'available' : 'failed' };
    return ok;
  });
}
