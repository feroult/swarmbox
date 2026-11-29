# 04 · The three hard subsystems

## 1. The terminal on a phone

### What the server does (and why it matters)

`/ws/pty/<address>` streams binary terminal output and takes binary input plus JSON `resize`, `focus` and `input` messages
(`container/web/herdr/pty-bridge.mjs`). The terminal is **shared**: one PTY size for every client. A `resize` from a client that is not the
owner is answered with `resized` and `owner: false` unless it sends `claim: true`; typing also claims ownership and makes the tab active.

Consequence for the app: if the phone resized the PTY to its 45 columns, Claude Code on the user's desktop would reflow to 45 columns.
So:

- **Viewer mode (default).** The app never sends `resize` with `claim` and never types. It renders at the server's size and fits it to the
  screen: scale to width (down to a readable minimum, about 7 pt), pinch to zoom, pan horizontally, follow the cursor. Opening an agent with
  a double tap opens it in viewer mode.
- **Owner mode (explicit).** A "Take control" action (step-up unlock, 03) sends `resize` with `claim: true` at the phone's size and
  enables input. Leaving the screen, or the desktop typing again, returns it to viewer mode. The UX track decides how this is shown; the
  terminal package exposes both modes.

### Renderer choice and spike

| Option | For | Against |
|---|---|---|
| `xterm` (Dart, CustomPainter) | native scrolling, gestures, theming from our tokens, no WebView memory, testable with goldens | smaller project than xterm.js; gaps possible in rarer escape sequences, wide characters, ligatures |
| xterm.js in a WebView | the same emulator the Web Studio uses: identical rendering | WebView memory and startup, gesture conflicts, harder accessibility and goldens, a JS bridge to maintain |

**Spike (phase 0, 3–4 days)** with recorded sessions of the real agents (Claude Code, Codex, OpenCode, a `git log`, `htop`, a Nerd Font
prompt). Pass criteria for `xterm`: correct 24-bit colour, alternate screen, box drawing, wide CJK and emoji cells, OSC 8 links, OSC 52
write; 60 fps scroll on a mid-range Android (e.g. a 2022 mid-tier device) with 10 000 lines of scrollback; a 1 MB burst parsed without a
frame over 32 ms. If it fails on correctness, patch upstream or fork inside `swarmbox_terminal`; if it fails on performance, use the
WebView fallback behind the same `TerminalSurface` interface.

### Implementation notes

- Parsing off the UI thread when a burst is large: batch chunks per frame (`SchedulerBinding.scheduleFrameCallback`), and move the VT
  parse to a long-lived isolate only if profiling shows it (isolate messaging of big buffers costs too).
- Backpressure: if the socket delivers faster than frames, coalesce and drop intermediate frames, never the bytes.
- Scrollback cap per terminal (configurable, default 5 000 lines on a phone), released when the screen closes.
- Input (owner mode): a key bar above the keyboard with `Esc`, `Tab`, `Ctrl`, arrows, `|`, `~`, `/`, and the sysop-style key names
  (`{Esc}`, `{C-c}`) the brain also uses; hardware keyboards mapped through `HardwareKeyboard`.
- Selection and copy with native handles; paste goes through a confirmation when it contains a newline.
- Read-only alternative for low bandwidth: the sysop's `read_tab`-style plain text snapshot if the architecture track exposes it over
  REST (secrets already removed there). Useful for agent cards and previews.

## 2. Voice

The box already owns speech: the `voice` addon takes a 16 kHz mono 16-bit WAV on `POST /voice/audio` and publishes the text as a goal. The
app only records and posts. No transcript comes back, by design.

- `GET /voice/health` decides whether the microphone button is shown (the same rule as the Web Studio).
- `record` with `RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1)`; a 60 s cap (8 MiB is about 4 min at that
  rate, so the cap is UX, not the limit).
- Hold-to-talk with a haptic tick on start and stop, slide away to cancel, the amplitude stream drives the level ring. Tap-to-toggle as
  an accessibility alternative (06).
- The result maps one to one to the fixed states of the service: `sent`, `nothing_heard`, `no_listener`, `busy`, `bus_down`, and the
  error codes; each has a localized note.
- `audio_session`: duck other audio while recording, route from a Bluetooth headset when one is connected.
- The file lives in the app's temporary folder and is deleted after the upload, success or not.
- iOS `NSMicrophoneUsageDescription` and Android `RECORD_AUDIO` asked at the first use, not at launch.
- On-device speech recognition (`speech_to_text`) is **not** used: it would send audio to Apple or Google on many devices and would differ
  from what the box recognizes.

## 3. Notifications without our own cloud

The sysop's `notify` (info, warn, urgent), its `ask` questions and its held actions are the events worth a notification. The box has no
push service and promises no telemetry. Plan in steps:

| Step | Mechanism | Covers |
|---|---|---|
| Phase 1 | events socket while the app is in the foreground or just backgrounded → `flutter_local_notifications` | the app open or recently open |
| Phase 1 | Android: optional foreground service ("Keep watching this box") with a persistent notification, user-enabled | Android, app in background, at a battery cost |
| Phase 3 | **Self-hosted push**: the box publishes `notify`/`ask`/held-action ids to a user-owned **ntfy** topic (architecture track adds the hook); Android receives through **UnifiedPush** (ntfy app as distributor) | Android, app closed, no Google |
| Phase 3 | iOS: APNs is mandatory for push. Options for the architecture track: (a) ntfy's iOS path, which relays a poll request through the upstream ntfy server (only a message id leaves the box), (b) a tiny relay the user runs with their own APNs key, (c) no push on iOS | iOS, app closed |
| Phase 4 | iOS Live Activity / Android ongoing notification for a running goal (step count, waiting for you) | glanceable progress |

Rules: payloads carry **ids only** (`box`, `kind`, `id`), never the text of a goal, a pane or a question; the app fetches the content after
unlock. Channels: `urgent` may break through Do Not Disturb only if the user allows (Android channel importance, iOS Time Sensitive with
the entitlement). Notification actions "Allow" / "Cancel" open the app with step-up unlock; they never act silently.
