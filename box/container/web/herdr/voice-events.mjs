// The trace of Speak (public/app/voice.js reportVoice): the page posts one event per start and per failure of its microphone or
// recognition, and each becomes a line of voice-client.log in the box's state folder, beside where it came from:
//   2026-12-21T16:40:02.120-03:00 mic_error engine=box error=NotAllowedError permission=prompt app=yes health=answered via=tunnel ip=… ua="Safari 26 iOS"
// So a Speak that failed on a phone can be read afterwards (docs/voice.md). Only known events and short plain values are kept; never
// words or audio. It grows to 256 KB and then moves to voice-client.log.1.

import path from 'node:path';
import { clientOrigin, createSizeLog } from './size-log.mjs';

export const VOICE_EVENTS = new Set(['start', 'mic_error', 'mic_silent', 'mic_ask', 'mic_check', 'speech_error', 'no_engine', 'upload_error']);
const FIELDS = ['engine', 'error', 'permission', 'health'];
const TIMES = ['mic_ms', 'audio_ms'];   // whole milliseconds a start took, a minute at most
const VALUE = /^[A-Za-z0-9_.:-]{1,48}$/;

// { event, fields } of a posted body, or null when it is not an event of Speak
export function voiceEventLine(body) {
  if (!body || typeof body !== 'object' || !VOICE_EVENTS.has(body.event)) return null;
  const fields = {};
  for (const k of FIELDS) {
    const v = body[k];
    if (typeof v === 'string' && VALUE.test(v)) fields[k] = v;
  }
  for (const k of TIMES) if (Number.isInteger(body[k]) && body[k] >= 0 && body[k] <= 60000) fields[k] = String(body[k]);
  if (typeof body.app === 'boolean') fields.app = body.app ? 'yes' : 'no';
  return { event: body.event, fields };
}

let log = null;
// log(req, line): the line, with the request's origin, in <stateDir>/voice-client.log
export function voiceEventLog(stateDir) {
  if (!log) log = createSizeLog(path.join(stateDir, 'voice-client.log'), { maxBytes: 256 * 1024 });
  return (req, line) => log(line.event, { ...line.fields, ...clientOrigin(req) });
}
