// Speak: tap, talk with a live level, then Send or Discard. The words are made where this browser's choice says (speech.js): Whisper on the
// box (a 16 kHz WAV posted to /voice/audio), or the browser's own recognition, on this device or through the browser's service.

import { state, dom, actions } from './state.js';
import { showTermToast } from './ui-chrome.js';
import {
  showVoiceNote, showVoiceTranscribing, voiceGoalSent, showVoiceListening, voiceWordsSent, showVoiceChoice, clearVoiceItem,
} from './sysop-chat.js';
import { t, errorText, has } from './i18n.js';
import { boxReady } from './box-call.js';
import {
  currentPlan, storedEngine, cloudConsented, setCloudConsent, recognizerClass, usableRecognizer, speechLang, speechPhrases, PHRASE_BOOST,
  probeDevice, installDevice, markDeviceFailed, syncVoiceHint,
} from './speech.js';

const VOICE_RATE = 16000;
const MAX_SECONDS = 60;
// a little above the front's own wait for the service (UPSTREAM_TIMEOUT, 180 s), so its answer comes first when there is one
export const UPLOAD_TIMEOUT_MS = 190000;
let wavRec = null;
// set before the permission prompt opens: a second tap while it is open is ignored (one stream), a discard cancels the start
let wavStarting = null;
// the mic button that started a recording: focus goes back to it when the recording ends
let originMic = null;
let liveRegion = null;
const pendingWords = [];
let recTimerHandle = null;
let recStartMs = 0;
let voiceInitialized = false;

const byId = (id) => (typeof document !== 'undefined' ? document.getElementById(id) : null);
const qAll = (sel) => (typeof document !== 'undefined' ? Array.from(document.querySelectorAll(sel)) : []);

const mobileVoiceTimerEl = byId('mobile-voice-timer');
const sheetVoiceTimerEl = byId('sheet-voice-timer');
const desktopVoiceTimerEl = byId('desktop-voice-timer');
const mobileVoiceBars = qAll('#mobile-voice-bars > i');
const sheetVoiceBars = qAll('#sheet-voice-bars > i');
const desktopVoiceBars = qAll('#desktop-voice-bars > i');
const btnMobileRecCancel = byId('btn-mobile-rec-cancel');
const btnMobileRecSend = byId('btn-mobile-rec-send');
const btnSheetRecCancel = byId('btn-sheet-rec-cancel');
const btnSheetRecSend = byId('btn-sheet-rec-send');
const btnDesktopRecCancel = byId('btn-desktop-rec-cancel');
const btnDesktopRecSend = byId('btn-desktop-rec-send');

// the Send button that shows in place of each mic button while it records
function sendFor(mic) {
  if (mic && mic === dom.btnMic) return btnDesktopRecSend;
  if (mic && mic === dom.btnSheetMic) return btnSheetRecSend;
  if (mic && mic === dom.btnMobileMic) return btnMobileRecSend;
  return null;
}

function focusIfLost(el, from) {
  if (!el || typeof el.focus !== 'function' || typeof document === 'undefined') return;
  const active = document.activeElement;
  if (!active || active === document.body || from.includes(active)) el.focus({ preventScroll: true });
}

// a visually hidden status region (created here, so the page markup has none): Listening, Transcribing, Sent and errors are read out
export function announce(msg) {
  if (typeof document === 'undefined' || !document.body) return;
  if (!liveRegion) {
    liveRegion = document.createElement('div');
    liveRegion.className = 'sr-only';
    liveRegion.setAttribute('role', 'status');
    liveRegion.setAttribute('aria-live', 'polite');
    liveRegion.id = 'voice-status';
    document.body.appendChild(liveRegion);
  }
  if (!msg) return;
  // the words of one moment are read together ("Stopped at 60 s, sending. Transcribing"), the region emptied first so a repeat is read
  if (!pendingWords.length) {
    liveRegion.textContent = '';
    setTimeout(() => { liveRegion.textContent = pendingWords.splice(0).join(' '); }, 60);
  }
  pendingWords.push(msg);
}

// a getUserMedia failure in words that say what to do; the DOMException's name is never shown
const micRefused = (err) => ['NotAllowedError', 'SecurityError', 'PermissionDeniedError'].includes((err && err.name) || '');
export function micErrorText(err, app = keepsMic()) {
  const name = (err && err.name) || '';
  if (micRefused(err)) return t(app ? 'voice.mic_denied_app' : 'voice.mic_denied');
  if (name === 'NotFoundError' || name === 'DevicesNotFoundError' || name === 'OverconstrainedError') return t('voice.mic_not_found');
  if (name === 'NotReadableError' || name === 'TrackStartError' || name === 'AbortError') return t('voice.mic_in_use');
  return t('voice.mic_error');
}

// a speech-recognition error (SpeechRecognitionErrorEvent.error) in the same words; '' for one that needs no message
export function speechErrorText(code) {
  if (code === 'not-allowed' || code === 'service-not-allowed') return t('voice.mic_denied');
  if (code === 'audio-capture') return t('voice.mic_not_found');
  if (code === 'network') return t('voice.speech_network');
  if (code === 'no-speech') return t('voice.nothing_heard');
  if (code === 'aborted') return '';
  return t('voice.speech_unavailable');
}

// the words of an answer of /voice/audio that is not "sent": its state or error code (code_<code>), else the server's message
export function answerText(d) {
  const code = d && (typeof d.error === 'string' ? d.error : typeof d.state === 'string' ? d.state : '');
  if (code && has(`voice.code_${code}`)) return t(`voice.code_${code}`);
  return errorText(d, t('voice.service_failed'));
}

export function formatRecTime(ms) {
  const totalSec = Math.max(0, Math.floor(ms / 1000));
  const m = Math.floor(totalSec / 60);
  const s = totalSec % 60;
  return `${m}:${s < 10 ? '0' : ''}${s}`;
}

export function updateVoiceTimers(text) {
  if (mobileVoiceTimerEl) mobileVoiceTimerEl.textContent = text;
  if (sheetVoiceTimerEl) sheetVoiceTimerEl.textContent = text;
  if (desktopVoiceTimerEl) desktopVoiceTimerEl.textContent = text;
}

export function updateVoiceBars(level) {
  const norm = Math.max(0, Math.min(1, level));
  const now = Date.now() / 135;
  const paint = (bars, maxH) => {
    const mid = (bars.length - 1) / 2;
    bars.forEach((bar, i) => {
      const u = (i - mid) / (mid + 0.6);
      const bell = Math.exp(-u * u * 1.6);
      const wave = 0.5 + 0.35 * Math.sin(now + i * 0.65) + 0.15 * Math.sin(now * 1.7 - i * 0.4);
      const h = Math.round(4 + (maxH - 4) * bell * Math.max(0.22, norm * 0.88 + 0.16) * wave);
      bar.style.height = `${h}px`;
    });
  };
  paint(mobileVoiceBars, 24);
  paint(sheetVoiceBars, 24);
  paint(desktopVoiceBars, 18);
}

export function resetVoiceBars() {
  for (const b of mobileVoiceBars) b.style.height = '5px';
  for (const b of sheetVoiceBars) b.style.height = '5px';
  for (const b of desktopVoiceBars) b.style.height = '5px';
}

// a problem with the voice: a note in the Sysop's conversation; a toast only when the conversation is not on screen
export function showVoiceFeedback(msg, tone = '', ms = 3500) {
  showVoiceNote(msg, tone, ms);
  announce(msg);
  const sysopVisible = window.innerWidth <= 860
    ? dom.appEl.dataset.mobileSysop === '1'
    : dom.appEl.dataset.sysopOpen === '1';
  if (!sysopVisible && msg) {
    showTermToast(msg, tone === 'error' ? 'error' : '', ms || 3500);
  }
}

// idle, starting (the tap is taken, the microphone is not open yet: an iPhone takes up to a second), recording, sending. The recording bar
// shows from starting on, so a tap answers at once; it says the microphone opens, and counts only once it is heard.
export function setVoiceState(nextState) {
  dom.appEl.dataset.voiceState = nextState;
  const isRec = nextState === 'recording';
  dom.btnMic.classList.toggle('recording', isRec);
  dom.btnMobileMic.classList.toggle('recording', isRec);
  for (const mic of [dom.btnMic, dom.btnMobileMic, dom.btnSheetMic]) {
    if (mic) mic.setAttribute('aria-pressed', isRec ? 'true' : 'false');
  }
  if (dom.micLabelEl) dom.micLabelEl.textContent = isRec ? t('voice.mic_listening') : t('voice.mic_speak');
  if (!isRec) {
    clearInterval(recTimerHandle);
    recTimerHandle = null;
    resetVoiceBars();
  }
  if (isRec) {
    announce(t('voice.mic_listening'));
    focusIfLost(sendFor(originMic), originMic ? [originMic] : []);
  } else if (nextState === 'idle' && originMic) {
    const mic = originMic;
    originMic = null;
    focusIfLost(mic, [btnMobileRecCancel, btnMobileRecSend, btnSheetRecCancel, btnSheetRecSend, btnDesktopRecCancel, btnDesktopRecSend]);
  }
  requestAnimationFrame(() => {
    if (typeof actions.fitAndResize === 'function') actions.fitAndResize();
  });
}

export function downsample(chunks, total, from, to) {
  const all = new Float32Array(total);
  let off = 0;
  for (const c of chunks) { all.set(c, off); off += c.length; }
  if (from <= to) return all;
  const ratio = from / to;
  const n = Math.floor(total / ratio);
  const out = new Float32Array(n);
  for (let j = 0; j < n; j++) {
    const a = Math.floor(j * ratio);
    const b = Math.min(total, Math.floor((j + 1) * ratio));
    let s = 0;
    for (let k = a; k < b; k++) s += all[k];
    out[j] = b > a ? s / (b - a) : 0;
  }
  return out;
}

export function encodeWav(samples, rate) {
  const buf = new ArrayBuffer(44 + samples.length * 2);
  const v = new DataView(buf);
  const tag = (o, s) => { for (let i = 0; i < s.length; i++) v.setUint8(o + i, s.charCodeAt(i)); };
  tag(0, 'RIFF'); v.setUint32(4, 36 + samples.length * 2, true); tag(8, 'WAVE');
  tag(12, 'fmt '); v.setUint32(16, 16, true); v.setUint16(20, 1, true); v.setUint16(22, 1, true);
  v.setUint32(24, rate, true); v.setUint32(28, rate * 2, true); v.setUint16(32, 2, true); v.setUint16(34, 16, true);
  tag(36, 'data'); v.setUint32(40, samples.length * 2, true);
  for (let i = 0; i < samples.length; i++) {
    const x = Math.max(-1, Math.min(1, samples[i]));
    v.setInt16(44 + i * 2, x < 0 ? x * 0x8000 : x * 0x7fff, true);
  }
  return new Blob([buf], { type: 'audio/wav' });
}

// The app added to an iPhone's Home Screen (navigator.standalone, which only iOS has) keeps no microphone permission: each getUserMedia
// after a while, or after a stream ended, asks again (WebKit bug 327237; Safari's own per-site Allow does not reach it). There the box's
// way keeps the stream of the last recording while the app is in front, and the next Speak takes it again without a prompt; it is let go
// when the app goes to the background or after KEEP_MIC_MS without a recording. Everywhere else a recording's stream ends with it.
// The bug is not on every iOS: where the app does take Safari's Allow, the Permissions API answers 'granted' and the stream ends with
// the recording there too, so the system's microphone light and the sound of the microphone stopping stay away (micGranted).
export const KEEP_MIC_MS = 10 * 60 * 1000;
const MIC_AUDIO = { audio: { channelCount: 1, echoCancellation: true, noiseSuppression: true } };
let keptMic = null;   // { stream, timer }

export function keepsMic(nav = typeof navigator !== 'undefined' ? navigator : null) {
  return Boolean(nav && nav.standalone === true);
}

function stopStream(stream) {
  try { if (stream) stream.getTracks().forEach((tr) => tr.stop()); } catch (_) {}
}

// a stream still worth taking again: every track live and not muted (iOS mutes one a call or Siri took over)
function liveStream(stream) {
  try {
    const tracks = stream.getTracks();
    return tracks.length > 0 && tracks.every((tr) => tr.readyState === 'live' && !tr.muted);
  } catch (_) {
    return false;
  }
}

export function dropKeptMic() {
  if (!keptMic) return;
  clearTimeout(keptMic.timer);
  stopStream(keptMic.stream);
  keptMic = null;
}

// the microphone for a recording of the box's way: the kept stream when it is still live, else a new one (the permission prompt)
function openMic(md) {
  if (keptMic) {
    const { stream } = keptMic;
    clearTimeout(keptMic.timer);
    keptMic = null;
    if (liveStream(stream)) return Promise.resolve(stream);
    stopStream(stream);
  }
  return md.getUserMedia(MIC_AUDIO);
}

// whether the microphone is granted for good (the Permissions API says 'granted'): then a new stream asks nothing and none is kept.
// A browser without the API, or without the 'microphone' name, answers false and the stream is kept as before.
export async function micGranted(nav = typeof navigator !== 'undefined' ? navigator : null) {
  return (await micPermission(nav)) === 'granted';
}

// what the Permissions API says of the microphone: granted, denied or prompt; '' when the browser cannot tell
export async function micPermission(nav = typeof navigator !== 'undefined' ? navigator : null) {
  try {
    if (!nav || !nav.permissions || typeof nav.permissions.query !== 'function') return '';
    const status = await nav.permissions.query({ name: 'microphone' });
    const v = status && status.state;
    return v === 'granted' || v === 'denied' || v === 'prompt' ? v : '';
  } catch (_) {
    return '';
  }
}

// The trace of Speak: one line per start and per failure in the box's voice-client.log (POST /api/voice/event, routes-system.mjs), so a
// Speak that failed on a phone says afterwards which way it went and why: the event, the engine, the error's name, what the Permissions
// API said, whether it was an iPhone's Home Screen app and whether the box had answered /voice/health yet. Never the words or the audio.
export function reportVoice(event, fields = {}) {
  if (typeof fetch !== 'function') return;
  const app = keepsMic();
  const health = healthAnswered ? 'answered' : 'pending';
  micPermission().then((permission) => fetch('/api/voice/event', {
    method: 'POST',
    credentials: 'same-origin',
    cache: 'no-store',
    keepalive: true,
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ event, ...fields, permission, app, health }),
  })).catch(() => {});
}

// the end of a recording's stream: kept for the next one in the Home Screen app while it is in front and the microphone is not
// granted for good, stopped otherwise
function closeMic(stream) {
  if (!stream) return;
  const hidden = () => typeof document !== 'undefined' && document.visibilityState === 'hidden';
  if (!keepsMic() || hidden() || !liveStream(stream)) { stopStream(stream); return; }
  micGranted().then((granted) => {
    if (granted || hidden() || !liveStream(stream)) { stopStream(stream); return; }
    dropKeptMic();
    keptMic = { stream, timer: setTimeout(dropKeptMic, KEEP_MIC_MS) };
  });
}

// The first Speak of an iPhone's Home Screen app, or the first after a refusal: one question in the conversation says what comes (the
// system's prompt for the microphone) before it comes, and its button opens the microphone inside that tap. Once answered yes it is not
// asked again in this app (localStorage); a browser tab, a granted microphone or a page that cannot remember goes straight on.
const MIC_ASKED_KEY = 'swarmbox-voice-mic-asked';
function micAsked() {
  try { return typeof localStorage === 'undefined' || localStorage.getItem(MIC_ASKED_KEY) === '1'; } catch (_) { return true; }
}
function setMicAsked(yes) {
  try { if (yes) localStorage.setItem(MIC_ASKED_KEY, '1'); else localStorage.removeItem(MIC_ASKED_KEY); } catch (_) {}
}

export function acceptMicAsk() {
  setMicAsked(true);
  startWavRecording();
}

export function declineMicAsk() {
  showVoiceFeedback(t('voice.mic_ask_later'), '', 6000);
  focusGoalInput();
}

function startBoxWay() {
  if (!keepsMic() || keptMic || micAsked()) { startWavRecording(); return; }
  setVoiceState('starting');
  const wait = { cancelled: false };
  planWait = wait;
  micGranted().then((granted) => {
    if (planWait !== wait) return;   // discarded meanwhile
    planWait = null;
    if (granted) { setMicAsked(true); startWavRecording(); return; }
    setVoiceState('idle');
    revealSysop();
    showVoiceChoice(t('voice.mic_ask_app'), [
      { label: t('voice.mic_ask_yes'), primary: true, onPick: acceptMicAsk },
      { label: t('voice.mic_ask_no'), onPick: declineMicAsk },
    ]);
    announce(t('voice.mic_ask_app'));
    reportVoice('mic_ask', { engine: 'box' });
  });
}

// Settings › Voice › Test the microphone (mic-check.js): the microphone for MIC_TEST_MS, its level to onLevel(0..1) as it comes, then
// { ok, tone, text }. Opened as Speak opens it (the kept stream of the Home Screen app, closed the same way), so a test that works says
// Speak will; nothing is recorded or sent. Its outcome goes to the trace too.
export const MIC_TEST_MS = 4000;
export async function testMicrophone(onLevel = () => {}, ms = MIC_TEST_MS) {
  const md = typeof navigator !== 'undefined' ? navigator.mediaDevices : null;
  const AC = typeof window !== 'undefined' ? (window.AudioContext || window.webkitAudioContext) : null;
  if (!md) return { ok: false, tone: 'error', text: t('voice.needs_https') };
  if (!md.getUserMedia || !AC) return { ok: false, tone: 'error', text: t('voice.cannot_record') };
  if (wavRec || wavStarting || talk || talkStarting) return { ok: false, tone: 'warn', text: t('voice.mic_check_busy') };
  let stream = null;
  let ctx = null;
  try {
    stream = await openMic(md);
    ctx = new AC();
    if (ctx.state === 'suspended') await ctx.resume();
    const src = ctx.createMediaStreamSource(stream);
    const proc = ctx.createScriptProcessor(4096, 1, 1);
    let heard = false;
    proc.onaudioprocess = (e) => {
      const ch = e.inputBuffer.getChannelData(0);
      if (!heard) heard = hasSound(ch);
      let sumSq = 0;
      for (let i = 0; i < ch.length; i += 4) sumSq += ch[i] * ch[i];
      onLevel(Math.min(1, Math.sqrt(sumSq / Math.max(1, ch.length / 4)) * 5.2));
    };
    src.connect(proc);
    proc.connect(ctx.destination);
    await new Promise((resolve) => setTimeout(resolve, ms));
    proc.onaudioprocess = null;
    try { src.disconnect(); proc.disconnect(); } catch (_) {}
    if (!heard) {
      stopStream(stream);
      stream = null;
      reportVoice('mic_check', { engine: 'box', error: 'silent' });
      return { ok: false, tone: 'error', text: t(keepsMic() ? 'voice.mic_silent_app' : 'voice.mic_silent') };
    }
    reportVoice('mic_check', { engine: 'box' });
    if (keepsMic()) setMicAsked(true);
    return { ok: true, tone: 'ok', text: t('voice.mic_check_ok') };
  } catch (err) {
    stopStream(stream);
    stream = null;
    if (keepsMic() && micRefused(err)) setMicAsked(false);
    reportVoice('mic_check', { engine: 'box', error: (err && err.name) || 'Error' });
    return { ok: false, tone: 'error', text: micErrorText(err) };
  } finally {
    onLevel(0);
    if (stream) closeMic(stream);
    try { if (ctx) ctx.close(); } catch (_) {}
  }
}

export function releaseWavHandle(rec) {
  if (!rec) return;
  try { rec.src.disconnect(); rec.proc.disconnect(); } catch (_) {}
  rec.proc.onaudioprocess = null;
  closeMic(rec.stream);
  try { rec.ctx.close(); } catch (_) {}
}

export async function startWavRecording() {
  if (dom.appEl.dataset.voiceState === 'sending') {
    showVoiceFeedback(t('voice.still_sending'), 'warn', 3000);
    return;
  }
  if (wavRec || wavStarting) return;
  const md = navigator.mediaDevices;
  const AC = window.AudioContext || window.webkitAudioContext;
  if (!md) {   // an insecure context (plain http through a tunnel) has no mediaDevices at all
    setVoiceState('idle');
    showVoiceFeedback(t('voice.needs_https'), 'error', 6000);
    return;
  }
  if (!md.getUserMedia || !AC) {
    setVoiceState('idle');
    showVoiceFeedback(t('voice.cannot_record'), 'error', 6000);
    return;
  }
  const starting = { cancelled: false };
  wavStarting = starting;
  setVoiceState('starting');
  const askedAt = performance.now();
  let stream = null;
  let ctx = null;
  try {
    stream = await openMic(md);
    const openAt = performance.now();
    if (starting.cancelled) throw Object.assign(new Error('cancelled'), { cancelled: true });
    ctx = new AC();
    if (ctx.state === 'suspended') await ctx.resume();
    if (starting.cancelled) throw Object.assign(new Error('cancelled'), { cancelled: true });
    const src = ctx.createMediaStreamSource(stream);
    const proc = ctx.createScriptProcessor(4096, 1, 1);
    const rec = { stream, ctx, src, proc, chunks: [], samples: 0, lastPaint: 0, heard: false };
    proc.onaudioprocess = (e) => {
      const ch = e.inputBuffer.getChannelData(0);
      rec.chunks.push(new Float32Array(ch));
      rec.samples += ch.length;
      if (!rec.heard) rec.heard = hasSound(ch);
      const now = performance.now();
      if (now - rec.lastPaint >= 55) {
        rec.lastPaint = now;
        let sumSq = 0;
        for (let i = 0; i < ch.length; i += 4) sumSq += ch[i] * ch[i];
        const rms = Math.sqrt(sumSq / Math.max(1, ch.length / 4));
        updateVoiceBars(Math.min(1, rms * 5.2));
      }
      if (wavRec === rec && rec.samples / ctx.sampleRate >= MAX_SECONDS) {
        announce(t('voice.auto_stopped'));
        finishWavRecording(true);
      }
    };
    src.connect(proc);
    proc.connect(ctx.destination);
    wavRec = rec;
    wavStarting = null;
    recStartMs = Date.now();
    updateVoiceTimers('0:00');
    setVoiceState('recording');
    recTimerHandle = setInterval(() => {
      updateVoiceTimers(formatRecTime(Date.now() - recStartMs));
    }, 250);
    // where a slow start went: the microphone (the system's), then the audio context
    reportVoice('start', { engine: 'box', mic_ms: Math.round(openAt - askedAt), audio_ms: Math.round(performance.now() - openAt) });
  } catch (err) {
    const mine = wavStarting === starting;
    if (mine) wavStarting = null;
    if (err && err.cancelled) closeMic(stream);   // a discard while the prompt was open: the stream is fine, only not wanted now
    else stopStream(stream);
    try { if (ctx) ctx.close(); } catch (_) {}
    if (!mine) return;   // discarded while it opened (the page is idle since), and maybe tapped again: that one has the bar
    setVoiceState('idle');
    if (!(err && err.cancelled)) {
      if (keepsMic() && micRefused(err)) setMicAsked(false);   // refused: the next Speak explains again
      showVoiceFeedback(micErrorText(err), 'error', 6000);
      reportVoice('mic_error', { engine: 'box', error: (err && err.name) || 'Error' });
    }
  }
}

// A recording with no sound at all (every sample about zero, under -80 dBFS) is a microphone that gave nothing: the iPhone's Home Screen
// app does it at times until it is opened again. It is never sent, and says so.
const SILENT_LEVEL = 1e-4;
function hasSound(ch) {
  for (let i = 0; i < ch.length; i += 8) if (ch[i] > SILENT_LEVEL || ch[i] < -SILENT_LEVEL) return true;
  return false;
}

export async function finishWavRecording(shouldSend = true) {
  const rec = wavRec;
  if (!rec) return;
  wavRec = null;
  const rate = rec.ctx.sampleRate;
  releaseWavHandle(rec);
  if (!shouldSend) {
    setVoiceState('idle');
    return;
  }
  if (rec.samples / rate < 0.25) {
    setVoiceState('idle');
    showVoiceFeedback(t('voice.too_short'), 'warn', 3200);
    return;
  }
  if (!rec.heard) {
    dropKeptMic();   // a stream that gave nothing is not taken again
    setVoiceState('idle');
    showVoiceFeedback(t(keepsMic() ? 'voice.mic_silent_app' : 'voice.mic_silent'), 'error', 8000);
    reportVoice('mic_silent', { engine: 'box' });
    return;
  }
  setVoiceState('sending');
  if (typeof actions.showSysopReplyOnMobile === 'function') actions.showSysopReplyOnMobile();
  showVoiceTranscribing();
  announce(t('sysop.voice_transcribing'));
  // the recording is not lost to a box that is away: it waits, then goes once
  if (!(await boxReady(t('chrome.call_voice')))) {
    setVoiceState('idle');
    showVoiceFeedback(t('errors.action_cancelled'), 'warn', 6000);
    return;
  }
  const wav = encodeWav(downsample(rec.chunks, rec.samples, rate, VOICE_RATE), VOICE_RATE);
  const abort = typeof AbortController === 'function' ? new AbortController() : null;
  const timer = setTimeout(() => { if (abort) abort.abort(); }, UPLOAD_TIMEOUT_MS);
  try {
    const r = await fetch('/voice/audio', {
      method: 'POST',
      credentials: 'same-origin',
      cache: 'no-store',
      headers: { 'Content-Type': 'audio/wav' },
      body: wav,
      signal: abort ? abort.signal : undefined,
    });
    const d = await r.json().catch(() => ({}));
    setVoiceState('idle');
    if (d.ok === true && d.state === 'sent') {
      voiceGoalSent();
      announce(t('sysop.voice_sent'));
    } else if (d.state === 'nothing_heard') showVoiceFeedback(t('voice.nothing_heard'), 'warn', 3500);
    else if (d.state === 'no_listener') showVoiceFeedback(t('voice.no_listener'), 'warn', 6000);
    else {
      showVoiceFeedback(answerText(d), 'error', 6000);
      reportVoice('upload_error', { engine: 'box', error: String(d.error || d.state || r.status || 'error') });
    }
  } catch (e) {
    setVoiceState('idle');
    // the browser's own words ("Failed to fetch", "Load failed") never reach the user
    const timedOut = abort && abort.signal.aborted;
    showVoiceFeedback(t(timedOut ? 'voice.upload_timeout' : 'voice.request_failed'), 'error', 6000);
    reportVoice('upload_error', { engine: 'box', error: timedOut ? 'timeout' : 'request_failed' });
  } finally {
    clearTimeout(timer);
  }
}

// ---- The browser's own recognition (speech.js chooses it): on this device (processLocally, no audio leaves it) or the browser's service.
// It listens continuously with the words shown live in your bubble, until Send, Discard or 60 s, like a recording; the browser ending a
// run on its own (a pause) starts the next run, and what each run heard is kept. Send waits for the last words, then sends them as a
// spoken goal (source voice: the Sysop knows they may be misheard).
const INSTALL_WAIT_MS = 1500;        // a language pack that is already there answers at once; a download goes on beside another way
const SPEECH_STOP_WAIT_MS = 4000;    // how long Send waits for the browser's last words after stop()
const MAX_QUICK_RESTARTS = 3;        // runs in a row that end at once: the browser will not listen, Send what was heard
let talk = null;
let talkStarting = null;

const talkWords = (s) => [...s.finals, s.interim].filter(Boolean).join(' ').replace(/\s+/g, ' ').trim();
const LIVE_TAIL = 60;   // the words shown in a recording bar: the end of what was heard (a phone's bar has room for a few words)

// the words heard so far, in place of the level bars of each recording bar (on a phone the conversation is not on screen while you
// speak); '' gives the bars back
function showLiveWords(words) {
  const tail = words.length > LIVE_TAIL ? `…${words.slice(-LIVE_TAIL).replace(/^\S*\s/, '')}` : words;
  for (const id of ['mobile-voice-bars', 'sheet-voice-bars', 'desktop-voice-bars']) {
    const bars = byId(id);
    const meter = bars && bars.parentNode;
    if (!meter || typeof meter.insertBefore !== 'function') continue;
    let live = meter.querySelector('.voice-live-words');
    if (!live) {
      live = document.createElement('span');
      live.className = 'voice-live-words';
      live.setAttribute('aria-hidden', 'true');   // the status region reads the outcome; the words are in your bubble too
      live.appendChild(document.createElement('span'));   // one line, held to the right: what overflows is the oldest words
      meter.insertBefore(live, bars.nextSibling);
    }
    live.children[0].textContent = tail;
    if (tail) meter.dataset.live = '1';
    else delete meter.dataset.live;
  }
}

function makeMeter(stream) {
  const AC = window.AudioContext || window.webkitAudioContext;
  if (!AC || !stream) return null;
  let ctx = null;
  try {
    ctx = new AC();
    if (ctx.state === 'suspended' && typeof ctx.resume === 'function') ctx.resume().catch(() => {});
    const analyser = ctx.createAnalyser();
    analyser.fftSize = 512;
    const src = ctx.createMediaStreamSource(stream);
    src.connect(analyser);
    const buf = new Float32Array(analyser.fftSize);
    return {
      level() {
        analyser.getFloatTimeDomainData(buf);
        let sumSq = 0;
        for (let i = 0; i < buf.length; i += 2) sumSq += buf[i] * buf[i];
        return Math.min(1, Math.sqrt(sumSq / (buf.length / 2)) * 5.2);
      },
      close() { try { src.disconnect(); } catch (_) {} try { ctx.close(); } catch (_) {} },
    };
  } catch (_) {
    try { if (ctx) ctx.close(); } catch (_) {}
    return null;
  }
}

function releaseTalkStream(s) {
  if (s.meter) { s.meter.close(); s.meter = null; }
  try { if (s.stream) s.stream.getTracks().forEach((tr) => tr.stop()); } catch (_) {}
  s.stream = null;
}

function endTalk(s) {
  if (talk === s) talk = null;
  showLiveWords('');
  clearInterval(recTimerHandle);
  recTimerHandle = null;
  if (s.rec && !s.ended) { s.ended = true; try { s.rec.abort(); } catch (_) {} }
  releaseTalkStream(s);
}

// one run of the recognizer; false when the browser refused to start it (the talk is over then)
function listen(s) {
  const R = recognizerClass();
  let rec;
  try {
    rec = new R();
  } catch (_) {
    rec = null;
  }
  if (!rec) {
    endTalk(s);
    setVoiceState('idle');
    clearVoiceItem();
    showVoiceFeedback(t('voice.speech_start_failed'), 'error', 5000);
    return false;
  }
  rec.lang = s.lang;
  rec.continuous = true;
  rec.interimResults = true;
  rec.maxAlternatives = 1;
  if (s.kind === 'device') rec.processLocally = true;
  else if ('processLocally' in rec) rec.processLocally = false;
  if (s.phrases.length && !s.noPhrases && typeof window.SpeechRecognitionPhrase === 'function' && 'phrases' in rec) {
    try { rec.phrases = s.phrases.map((p) => new window.SpeechRecognitionPhrase(p, PHRASE_BOOST)); } catch (_) {}
  }
  s.rec = rec;
  s.ended = false;
  s.base = s.finals.length;
  s.runAt = Date.now();
  rec.onresult = (ev) => onTalkResult(s, rec, ev);
  rec.onerror = (ev) => onTalkError(s, rec, ev);
  rec.onend = () => onTalkEnd(s, rec);
  const track = s.useTrack && s.stream && typeof s.stream.getAudioTracks === 'function' ? s.stream.getAudioTracks()[0] : null;
  try {
    if (track) rec.start(track);
    else rec.start();
    return true;
  } catch (_) {
    if (track) {   // a browser that takes no track: it opens the microphone itself
      s.useTrack = false;
      try { rec.start(); return true; } catch (_) {}
    }
    s.ended = true;
    endTalk(s);
    setVoiceState('idle');
    clearVoiceItem();
    showVoiceFeedback(t('voice.speech_start_failed'), 'error', 5000);
    return false;
  }
}

function onTalkResult(s, rec, ev) {
  if (talk !== s || s.rec !== rec || s.discarded) return;
  const finals = [];
  let interim = '';
  const results = (ev && ev.results) || [];
  for (let i = 0; i < results.length; i++) {
    const r = results[i];
    const text = r && r[0] && typeof r[0].transcript === 'string' ? r[0].transcript.trim() : '';
    if (!text) continue;
    if (r.isFinal) finals.push(text);
    else interim = interim ? `${interim} ${text}` : text;
  }
  s.finals.length = s.base;
  s.finals.push(...finals);
  s.interim = interim;
  s.quick = 0;
  const words = talkWords(s);
  showVoiceListening(words);
  showLiveWords(words);
}

function onTalkError(s, rec, ev) {
  if (talk !== s || s.rec !== rec) return;
  const code = (ev && ev.error) || '';
  if (code === 'aborted' || code === 'no-speech') return;   // ours, or a pause: onend starts the next run while Speak is open
  if (code === 'phrases-not-supported' && !s.noPhrases) { s.noPhrases = true; s.quick = 0; return; }   // again, without the vocabulary
  if (code === 'audio-capture' && s.useTrack) {   // the microphone could not be shared with the level meter: let the browser have it
    releaseTalkStream(s);
    s.useTrack = false;
    s.quick = 0;
    return;
  }
  s.error = code;
  s.fatal = true;
}

function onTalkEnd(s, rec) {
  if (talk !== s || s.rec !== rec) return;
  s.ended = true;
  if (s.discarded) return;
  if (s.stopping) { s.done(); return; }
  if (s.fatal) {
    const words = talkWords(s);
    if (words) { finishTalk(true); return; }   // what was heard before the failure still goes
    endTalk(s);
    setVoiceState('idle');
    clearVoiceItem();
    reportVoice('speech_error', { engine: s.kind, error: s.error || 'error' });
    if (s.kind === 'device' && (s.error === 'language-not-supported' || s.error === 'service-not-allowed')) {
      // the device cannot do it after all: the next tap goes another way (auto), or the choice must change (device)
      markDeviceFailed(s.lang);
      syncVoiceHint();
      showVoiceFeedback(t(storedEngine() === 'device' ? 'voice.device_failed' : 'voice.device_failed_retry'), 'error', 7000);
      return;
    }
    const msg = speechErrorText(s.error);
    if (msg) showVoiceFeedback(msg, 'error', 6000);
    return;
  }
  // the browser ended the run on its own: listen again while Speak is open, unless it keeps ending at once
  s.quick = Date.now() - s.runAt < 1000 ? (s.quick || 0) + 1 : 0;
  if (s.quick >= MAX_QUICK_RESTARTS) { finishTalk(true); return; }
  listen(s);
}

async function startTalk(kind) {
  const md = navigator.mediaDevices;
  // The recognizer takes our microphone track only in the browsers with the new API (SpeechRecognition.available: Chrome and Edge 139+ on
  // a computer or Android). Elsewhere (Safari, and every browser on an iPhone, Chrome included: they all run WebKit) it opens the
  // microphone by itself, and a second stream with a level meter held on it made the second Speak of a page hear nothing (audio started,
  // no sound came). There the recognizer has the microphone alone and the bars move without a level.
  const R = recognizerClass();
  const ownMic = !(R && typeof R.available === 'function');
  if (ownMic) dropKeptMic();   // the recognizer opens the microphone itself: a stream of ours held beside it would leave it deaf
  if (!ownMic && (!md || !md.getUserMedia)) {
    setVoiceState('idle');
    showVoiceFeedback(t(md ? 'voice.cannot_record' : 'voice.needs_https'), 'error', 6000);
    return;
  }
  const starting = { cancelled: false };
  talkStarting = starting;
  setVoiceState('starting');
  let stream = null;
  if (!ownMic) {
    try {
      stream = await md.getUserMedia(MIC_AUDIO);
    } catch (err) {
      if (talkStarting === starting) talkStarting = null;
      if (!starting.cancelled) {
        setVoiceState('idle');
        showVoiceFeedback(micErrorText(err), 'error', 6000);
        reportVoice('mic_error', { engine: kind, error: (err && err.name) || 'Error' });
      }
      return;
    }
  }
  if (talkStarting === starting) talkStarting = null;
  if (starting.cancelled) {
    try { if (stream) stream.getTracks().forEach((tr) => tr.stop()); } catch (_) {}
    return;
  }
  const s = {
    kind, stream, meter: stream ? makeMeter(stream) : null, useTrack: Boolean(stream), lang: speechLang(), phrases: speechPhrases(), noPhrases: false,
    finals: [], interim: '', base: 0, rec: null, ended: false, stopping: false, discarded: false, fatal: false, error: '', quick: 0,
    startedAt: Date.now(), runAt: 0, done: () => {},
  };
  talk = s;
  if (!listen(s)) return;
  reportVoice('start', { engine: kind });
  recStartMs = Date.now();
  updateVoiceTimers('0:00');
  setVoiceState('recording');
  showVoiceListening('');
  recTimerHandle = setInterval(() => {
    if (talk !== s || s.stopping) return;
    const ms = Date.now() - recStartMs;
    updateVoiceTimers(formatRecTime(ms));
    updateVoiceBars(s.meter ? s.meter.level() : 0.35 + Math.random() * 0.35);
    if (ms >= MAX_SECONDS * 1000) {
      announce(t('voice.auto_stopped'));
      finishTalk(true);
    }
  }, 120);
}

async function finishTalk(send) {
  const s = talk;
  if (!s || s.stopping) return;
  if (!send) {
    s.discarded = true;
    endTalk(s);
    setVoiceState('idle');
    clearVoiceItem();
    return;
  }
  s.stopping = true;
  const short = Date.now() - s.startedAt < 250;
  setVoiceState('sending');
  if (!s.ended) {
    const ended = new Promise((resolve) => { s.done = resolve; });
    try { s.rec.stop(); } catch (_) { s.done(); }
    let timer = null;
    await Promise.race([ended, new Promise((resolve) => { timer = setTimeout(resolve, SPEECH_STOP_WAIT_MS); })]);
    clearTimeout(timer);
  }
  const words = talkWords(s);
  endTalk(s);
  if (!words) {
    setVoiceState('idle');
    clearVoiceItem();
    const failed = s.fatal ? speechErrorText(s.error) : '';
    if (failed) showVoiceFeedback(failed, 'error', 6000);
    else showVoiceFeedback(t(short ? 'voice.too_short' : 'voice.nothing_heard'), 'warn', 3500);
    return;
  }
  const ok = typeof actions.sendGoal === 'function' ? await actions.sendGoal(words, { source: 'voice' }) : false;
  setVoiceState('idle');
  if (ok) {
    voiceWordsSent(words);
    announce(t('sysop.voice_sent'));
  }
}

// ---- Which way Speak goes (speech.js plans it from this browser's choice and what is known), and the questions on the way
function revealSysop() {
  if (window.innerWidth <= 860) {
    if (typeof actions.showSysopReplyOnMobile === 'function') actions.showSysopReplyOnMobile();
  } else if (dom.appEl.dataset.sysopOpen !== '1' && typeof actions.setDesktopSysop === 'function') {
    actions.setDesktopSysop(true);
  }
}

function focusGoalInput() {
  if (window.innerWidth > 860 && dom.goalInputEl && typeof dom.goalInputEl.focus === 'function') dom.goalInputEl.focus();
}

// nothing can turn speech into words here: say why, in the words of this browser's choice
// (the box not answered yet after the wait: say that, not that it has no recognizer; an iPhone's Home Screen app, whose browser
// recognition is not used: say that the box's is the only way there)
function noEngine(pref) {
  const appWithout = !usableRecognizer() && Boolean(recognizerClass()) && pref !== 'box';
  const key = !healthAnswered ? 'voice.box_not_answering'
    : appWithout ? 'voice.engine_app_needs_box'
      : { box: 'voice.engine_box_missing', device: 'voice.engine_device_missing', cloud: 'voice.engine_cloud_missing' }[pref]
        || 'voice.engine_none';
  setVoiceState('idle');
  showVoiceFeedback(t(key), 'warn', 7000);
  reportVoice('no_engine', { engine: pref, error: key.replace(/^voice\./, '') });
  focusGoalInput();
}

// the only way left sends the audio out of the box and the browser: ask, once per browser, in the conversation
export function acceptCloudSpeech() {
  setCloudConsent(true);
  syncVoiceHint();
  startTalk('cloud');
}

export function declineCloudSpeech() {
  showVoiceFeedback(t('voice.cloud_declined'), '', 6000);
  focusGoalInput();
}

function askCloud() {
  setVoiceState('idle');
  revealSysop();
  showVoiceChoice(t('voice.cloud_ask'), [
    { label: t('voice.cloud_yes'), primary: true, onPick: acceptCloudSpeech },
    { label: t('voice.cloud_no'), onPick: declineCloudSpeech },
  ]);
  announce(t('voice.cloud_ask'));
}

function runPlan(plan, pref) {
  const step = plan[0];
  if (!step) { noEngine(pref); return; }
  if (step.engine === 'box') { startBoxWay(); return; }
  if (step.engine === 'cloud') {
    if (pref === 'cloud' || cloudConsented()) startTalk('cloud');
    else askCloud();
    return;
  }
  if (step.install) { installThenTalk(plan.slice(1), pref); return; }
  startTalk('device');
}

// the language pack, asked for inside the tap: there at once (it was already), or a download that goes on while another way is used
// (auto) or that is announced when done (device)
function installThenTalk(rest, pref) {
  const lang = speechLang();
  let settled = false;
  setVoiceState('starting');
  const wait = { cancelled: false };
  planWait = wait;
  // the bar's discard ends the wait; the language pack goes on installing for the next Speak
  const discarded = () => { if (planWait === wait) { planWait = null; return false; } return true; };
  const timer = setTimeout(() => {
    if (settled) return;
    settled = true;
    syncVoiceHint();
    if (discarded()) return;
    if (rest.length) {
      showVoiceFeedback(t('voice.device_downloading_meanwhile', { lang }), '', 6000);
      runPlan(rest, pref);
    } else {
      setVoiceState('idle');
      showVoiceFeedback(t('voice.device_downloading', { lang }), '', 8000);
    }
  }, INSTALL_WAIT_MS);
  installDevice(lang).then((ok) => {
    syncVoiceHint();
    if (voicePageShown() && typeof actions.renderSettingsBody === 'function') actions.renderSettingsBody();
    if (!settled) {
      settled = true;
      clearTimeout(timer);
      if (discarded()) return;
      if (ok) startTalk('device');
      else if (rest.length) runPlan(rest, pref);
      else {
        setVoiceState('idle');
        showVoiceFeedback(t('voice.device_install_failed', { lang }), 'error', 7000);
      }
      return;
    }
    // a download that finished after this tap went another way
    if (talk || wavRec) return;
    showVoiceFeedback(t(ok ? 'voice.device_ready' : 'voice.device_install_failed', { lang }), ok ? '' : 'error', 6000);
  });
}

export function startVoiceCapture(mic = null) {
  const state0 = dom.appEl.dataset.voiceState;
  if (state0 === 'sending') {
    showVoiceFeedback(t('voice.still_sending'), 'warn', 3000);
    return;
  }
  if (wavRec || wavStarting || talk || talkStarting || planWait || state0 === 'starting') return;
  if (mic) originMic = mic;
  // a tap before the box answered /voice/health (an app just opened, through a slow tunnel): the plan would leave the box out and take
  // another way (in an iPhone's Home Screen app, none that works). Wait for that answer, HEALTH_WAIT_MS at most, then plan.
  if (!healthAnswered && firstHealth) {
    const wait = { cancelled: false };
    planWait = wait;
    setVoiceState('starting');
    let timer = null;
    Promise.race([firstHealth, new Promise((resolve) => { timer = setTimeout(resolve, HEALTH_WAIT_MS); })]).then(() => {
      clearTimeout(timer);
      if (planWait !== wait) return;
      planWait = null;
      runPlan(currentPlan(), storedEngine());
    });
    return;
  }
  runPlan(currentPlan(), storedEngine());
}

export function stopVoiceCapture(shouldSend) {
  if (planWait) { planWait.cancelled = true; planWait = null; setVoiceState('idle'); return; }
  if (wavRec) finishWavRecording(shouldSend);
  else if (wavStarting) { wavStarting.cancelled = true; wavStarting = null; setVoiceState('idle'); }
  else if (talkStarting) { talkStarting.cancelled = true; talkStarting = null; setVoiceState('idle'); }
  else if (talk) finishTalk(shouldSend);
  else setVoiceState('idle');
}

const voicePageShown = () => state.settingsOpen && state.settingsSection === 'voice';

// What the box's recognizer can do (/voice/health, asked quietly: no "off" label when it is absent) and what this browser can do on the
// device for the language: asked at start, when Settings › Voice opens and after an addon job ends. A failed health probe clears the
// box, so Speak goes another way. The Voice page, when it shows, is drawn again with the answer.
export const HEALTH_WAIT_MS = 4000;   // under the 5 s a tap lets a page act for it (Chrome's install() of a language pack)
let healthAnswered = false;   // the box answered /voice/health once (ok or not) in this page
let firstHealth = null;       // the first probe, while it has not answered: a Speak waits for it (startVoiceCapture)
let planWait = null;          // { cancelled }: a Speak waiting for it, or for what comes before its microphone (a discard takes it away)
export function probeVoiceHealth() {
  const before = JSON.stringify([state.voiceAddonAvailable, state.voiceBox, state.voiceDevice]);
  const health = fetch('/voice/health', { credentials: 'same-origin', cache: 'no-store' })
    .then(async (r) => {
      const d = r.ok ? await r.json().catch(() => ({})) : {};
      const str = (v) => (typeof v === 'string' ? v : '');
      state.voiceAddonAvailable = Boolean(r.ok);
      // runs_on '' is a recognizer that cannot run (device gpu without its part); an older box passes only ok through its front (the CPU
      // is the careful guess there), or no recognizer (Whisper then)
      const where = 'runs_on' in d ? str(d.runs_on) || 'none' : 'cpu';
      state.voiceBox = { runsOn: where, recognizer: str(d.recognizer), language: str(d.language), vocabulary: str(d.vocabulary) };
    })
    .catch(() => {
      state.voiceAddonAvailable = false;
      state.voiceBox = { runsOn: '', recognizer: '', language: '', vocabulary: '' };
    })
    .then(() => { healthAnswered = true; });
  if (!healthAnswered && !firstHealth) firstHealth = health;
  return health.then(() => probeDevice()).then(() => {
    syncVoiceHint();
    // through actions, never import('./settings.js'): esbuild makes a dynamically imported module and all it reaches lazy async
    // inits, and the settings.js <-> settings-*.js cycle then waits on itself, so the bundled /app.js never runs (tests/fast/test_web_module_graph.py)
    const after = JSON.stringify([state.voiceAddonAvailable, state.voiceBox, state.voiceDevice]);
    if (after !== before && voicePageShown() && typeof actions.renderSettingsBody === 'function') actions.renderSettingsBody();
  });
}

// Settings › Voice opened (from the nav, or Settings opened on it): ask again
function watchVoicePage() {
  if (dom.settingsNavEl) {
    dom.settingsNavEl.addEventListener('click', (e) => {
      const btn = e.target && typeof e.target.closest === 'function' ? e.target.closest('.snav-item[data-section="voice"]') : null;
      if (btn) probeVoiceHealth();
    });
  }
  if (dom.settingsOverlayEl && typeof MutationObserver === 'function') {
    let open = dom.settingsOverlayEl.classList.contains('open');
    new MutationObserver(() => {
      const now = dom.settingsOverlayEl.classList.contains('open');
      if (now && !open && state.settingsSection === 'voice') probeVoiceHealth();
      open = now;
    }).observe(dom.settingsOverlayEl, { attributes: true, attributeFilter: ['class'] });
  }
  if (typeof window.addEventListener === 'function') {
    window.addEventListener('swarmbox:addon-job-end', () => probeVoiceHealth());
    window.addEventListener('swarmbox:voice-applied', () => followVoiceRestart());
  }
}

// A voice setting was applied in the box (settings.js): the front and the service start again with it, so what the box said (which
// recognizer, where) is old. Asked again as they come back, a few seconds apart; each answer redraws the Voice page only when it changed.
export const VOICE_RESTART_PROBES_MS = [1500, 4000, 8000, 15000];
let restartProbes = [];
export function followVoiceRestart() {
  for (const id of restartProbes) clearTimeout(id);
  restartProbes = VOICE_RESTART_PROBES_MS.map((ms) => setTimeout(() => probeVoiceHealth(), ms));
}

export function initVoice() {
  if (voiceInitialized || typeof document === 'undefined') return;
  voiceInitialized = true;
  for (const mic of [dom.btnMic, dom.btnMobileMic, dom.btnSheetMic]) {
    if (!mic) continue;
    mic.setAttribute('aria-pressed', 'false');
    mic.addEventListener('click', () => startVoiceCapture(mic));
  }
  if (btnMobileRecCancel) btnMobileRecCancel.addEventListener('click', () => stopVoiceCapture(false));
  if (btnMobileRecSend) btnMobileRecSend.addEventListener('click', () => stopVoiceCapture(true));
  if (btnSheetRecCancel) btnSheetRecCancel.addEventListener('click', () => stopVoiceCapture(false));
  if (btnSheetRecSend) btnSheetRecSend.addEventListener('click', () => stopVoiceCapture(true));
  if (btnDesktopRecCancel) btnDesktopRecCancel.addEventListener('click', () => stopVoiceCapture(false));
  if (btnDesktopRecSend) btnDesktopRecSend.addEventListener('click', () => stopVoiceCapture(true));
  watchVoicePage();
  probeVoiceHealth();
  // the Home Screen app's kept microphone (keepsMic) goes with the app: the system's mic light is off while it is in the background
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') dropKeptMic(); });
  if (typeof window !== 'undefined' && window.addEventListener) window.addEventListener('pagehide', dropKeptMic);
}
