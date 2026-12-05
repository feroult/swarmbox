// Real Voice Addon — WhatsApp-style Tap-to-Record -> Live Waveform -> Send / Discard, plus browser SpeechRecognition fallback.

import { state, dom, actions } from './state.js';
import { showTermToast } from './ui-chrome.js';
import { showVoiceNote, showVoiceTranscribing, voiceGoalSent } from './sysop-chat.js';
import { t, errorText, has, locale } from './i18n.js';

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
let speechRec = null;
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
export function micErrorText(err) {
  const name = (err && err.name) || '';
  if (name === 'NotAllowedError' || name === 'SecurityError' || name === 'PermissionDeniedError') return t('voice.mic_denied');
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

export function releaseWavHandle(rec) {
  if (!rec) return;
  try { rec.src.disconnect(); rec.proc.disconnect(); } catch (_) {}
  rec.proc.onaudioprocess = null;
  try { rec.stream.getTracks().forEach((t) => t.stop()); } catch (_) {}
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
    showVoiceFeedback(t('voice.needs_https'), 'error', 6000);
    return;
  }
  if (!md.getUserMedia || !AC) {
    showVoiceFeedback(t('voice.cannot_record'), 'error', 6000);
    return;
  }
  const starting = { cancelled: false };
  wavStarting = starting;
  let stream = null;
  let ctx = null;
  try {
    stream = await md.getUserMedia({ audio: { channelCount: 1, echoCancellation: true, noiseSuppression: true } });
    if (starting.cancelled) throw Object.assign(new Error('cancelled'), { cancelled: true });
    ctx = new AC();
    if (ctx.state === 'suspended') await ctx.resume();
    if (starting.cancelled) throw Object.assign(new Error('cancelled'), { cancelled: true });
    const src = ctx.createMediaStreamSource(stream);
    const proc = ctx.createScriptProcessor(4096, 1, 1);
    const rec = { stream, ctx, src, proc, chunks: [], samples: 0, lastPaint: 0 };
    proc.onaudioprocess = (e) => {
      const ch = e.inputBuffer.getChannelData(0);
      rec.chunks.push(new Float32Array(ch));
      rec.samples += ch.length;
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
  } catch (err) {
    if (wavStarting === starting) wavStarting = null;
    try { if (stream) stream.getTracks().forEach((tr) => tr.stop()); } catch (_) {}
    try { if (ctx) ctx.close(); } catch (_) {}
    setVoiceState('idle');
    if (!(err && err.cancelled)) showVoiceFeedback(micErrorText(err), 'error', 6000);
  }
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
  setVoiceState('sending');
  if (typeof actions.showSysopReplyOnMobile === 'function') actions.showSysopReplyOnMobile();
  showVoiceTranscribing();
  announce(t('sysop.voice_transcribing'));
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
    else showVoiceFeedback(answerText(d), 'error', 6000);
  } catch (e) {
    setVoiceState('idle');
    // the browser's own words ("Failed to fetch", "Load failed") never reach the user
    const timedOut = abort && abort.signal.aborted;
    showVoiceFeedback(t(timedOut ? 'voice.upload_timeout' : 'voice.request_failed'), 'error', 6000);
  } finally {
    clearTimeout(timer);
  }
}

export function startBrowserSpeech() {
  const SpeechRec = window.SpeechRecognition || window.webkitSpeechRecognition;
  if (!SpeechRec) {
    showVoiceFeedback(t('voice.install_addon'), 'warn', 5500);
    if (window.innerWidth > 860 && dom.goalInputEl) dom.goalInputEl.focus();
    return;
  }
  if (speechRec) return;
  speechRec = new SpeechRec();
  speechRec.lang = locale();   // the Studio's language, not the browser's
  speechRec.interimResults = false;
  speechRec._discard = false;
  speechRec.onresult = (ev) => {
    if (speechRec && speechRec._discard) return;
    const txt = ev.results && ev.results[0] && ev.results[0][0] ? ev.results[0][0].transcript : '';
    if (txt) {
      if (typeof actions.sendGoal === 'function') actions.sendGoal(txt);
    }
  };
  speechRec.onend = () => { setVoiceState('idle'); speechRec = null; };
  speechRec.onerror = (ev) => {
    setVoiceState('idle');
    speechRec = null;
    const msg = speechErrorText(ev && ev.error);
    if (msg) showVoiceFeedback(msg, ev && ev.error === 'no-speech' ? 'warn' : 'error', 5000);
  };
  // a start the browser refuses (one already running elsewhere, a policy) goes back to idle and says so: it never shows as recording,
  // and no timer runs
  try {
    speechRec.start();
  } catch (_) {
    speechRec = null;
    setVoiceState('idle');
    showVoiceFeedback(t('voice.speech_start_failed'), 'error', 5000);
    return;
  }
  recStartMs = Date.now();
  updateVoiceTimers('0:00');
  setVoiceState('recording');
  recTimerHandle = setInterval(() => {
    updateVoiceTimers(formatRecTime(Date.now() - recStartMs));
    updateVoiceBars(0.35 + Math.random() * 0.35);
  }, 180);
}

export function finishBrowserSpeech(shouldSend = true) {
  if (!speechRec) return;
  speechRec._discard = !shouldSend;
  try {
    if (shouldSend) speechRec.stop();
    else speechRec.abort();
  } catch (_) {}
  if (!shouldSend) {
    speechRec = null;
    setVoiceState('idle');
  }
}

export function startVoiceCapture(mic = null) {
  if (mic && !wavRec && !wavStarting && !speechRec && dom.appEl.dataset.voiceState !== 'sending') originMic = mic;
  if (state.voiceAddonAvailable) startWavRecording();
  else startBrowserSpeech();
}

export function stopVoiceCapture(shouldSend) {
  if (wavRec) finishWavRecording(shouldSend);
  else if (wavStarting) { wavStarting.cancelled = true; wavStarting = null; setVoiceState('idle'); }
  else if (speechRec) finishBrowserSpeech(shouldSend);
  else setVoiceState('idle');
}

const voicePageShown = () => state.settingsOpen && state.settingsSection === 'voice';

// whether the local swarmbox-voice front answers, asked quietly (no "off" label when it is absent); a failed probe clears it, so the
// mic falls back to the browser's recognition. Asked at start, when Settings › Voice opens and after an addon job ends; the Voice page,
// when it shows, is drawn again with the answer
export function probeVoiceHealth() {
  const was = state.voiceAddonAvailable;
  const settle = (ok) => {
    state.voiceAddonAvailable = ok;
    if (dom.voiceHintEl) dom.voiceHintEl.textContent = ok ? t('voice.hint_whisper') : '';
    // through actions, never import('./settings.js'): esbuild makes a dynamically imported module and all it reaches lazy async
    // inits, and the settings.js <-> settings-*.js cycle then waits on itself, so the bundled /app.js never runs (tests/fast/test_web_module_graph.py)
    if (ok !== was && voicePageShown() && typeof actions.renderSettingsBody === 'function') actions.renderSettingsBody();
  };
  return fetch('/voice/health', { credentials: 'same-origin', cache: 'no-store' })
    .then((r) => settle(Boolean(r.ok)))
    .catch(() => settle(false));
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
  if (typeof window.addEventListener === 'function') window.addEventListener('swarmbox:addon-job-end', () => probeVoiceHealth());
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
}
