# 8. Voice

Voice is the natural way to talk to the Sysop from a phone. In the box, voice is "an input and nothing more"
([voice.md](../../../box/docs/voice.md)): audio becomes text, the text becomes a goal on the bus. The app keeps that shape and adds
speech **out** (the Sysop's replies read aloud), which the box never had.

## 8.1 Two paths in

```mermaid
flowchart LR
  MIC["Microphone<br/>(push-to-talk or hands-free)"] --> VAD["voice activity detection<br/>on the phone"]
  VAD --> CHOICE{STT where?}
  CHOICE -- "device (default)" --> DSTT["on-device speech-to-text<br/>(OS recognizer or on-device Whisper)"]
  DSTT --> TXT["text + confidence"]
  TXT --> CONFIRM{"edit window<br/>(optional, 1.5 s)"}
  CONFIRM --> GOAL["POST /m/v1/sysop/goals<br/>source = app.voice"]
  CHOICE -- "box" --> WAV["16 kHz mono 16-bit WAV"]
  WAV --> UP["POST /m/v1/voice/audio"]
  UP --> FRONT["voice service (whisper.cpp,<br/>box vocabulary)"]
  FRONT --> BUS(["bus: goal, source voice"])
  GOAL --> BUS
  BUS --> SYSOP["Sysop"]
```

| | On-device STT | Box Whisper |
|---|---|---|
| Latency | lowest (streaming partial text on screen) | upload + transcription in the box |
| Offline | yes: the text is queued as a goal | no |
| Vocabulary | the OS's; can be primed with agent names, folder names, branch names from the store | `voice.stt.vocabulary` of the box, the same model as the Studio |
| Privacy | depends on the OS recognizer (some send audio to the vendor); on-device Whisper keeps it local | audio goes only to your box |
| Cost on the phone | CPU/battery for on-device models | network |

Default: **device**, with the OS recognizer forced to on-device mode where the platform allows it; a setting switches to
the box per box. The app shows the text before it is sent, with a short edit window that a tap can cancel; in hands-free
mode the window is the end-of-speech pause.

## 8.2 Speech out

- `goal.say`, `goal.ended` (the `done` summary), `question.pending` and `approval.pending` can be spoken with the phone's
  text-to-speech. The `done` rule of the Sysop (one or two sentences; a few `- ` lines for a question about the box)
  already fits speech.
- Approvals are **read but not granted by voice**: "allow" by voice is too easy to trigger by accident or by someone near
  you. The spoken prompt says "approve on the screen". (A per-box setting could allow voice approval for low/medium risk.)
- Speech never reads screen text or code blocks; it reads summaries.

## 8.3 Hands-free loop

```mermaid
stateDiagram-v2
  [*] --> Listening
  Listening --> Sending: end of speech
  Sending --> Waiting: goal accepted
  Waiting --> Speaking: goal.say / goal.ended / question
  Speaking --> Listening: done speaking
  Waiting --> Listening: user speaks (barge-in) → steer
  Speaking --> Listening: user speaks (barge-in) → stop speech
  Listening --> [*]: "stop listening" / timeout / screen off policy
```

- **Steering**: speaking while a goal runs sends the text as a steer, exactly like typing in the Studio while a goal runs
  (`docs/sysop.md`: it reaches that goal at the brain's next step).
- **Stop**: a dedicated phrase is *not* used (false triggers); stop is a button, a hardware key option, or the
  notification action.
- Audio focus and Bluetooth headsets are handled by the platform layer; when the app goes to the background the loop ends
  unless the OS grants a background audio session (a later decision of the technology track).

## 8.4 Box side

`/m/v1/voice/audio` is authenticated like any other `/m/v1` route and forwards to the voice service; today the voice front
owns the web port and passes everything that is not `/voice/*` to the gateway, so `/m/v1/*` reaches the gateway unchanged
and the gateway forwards voice uploads to the service's own address. See [10](10-box-changes.md).
