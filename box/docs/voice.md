# Voice control

The `voice` addon is an **input**: you speak, it turns the speech into text with Whisper or Parakeet and publishes the text on a **topic** of the bus of the box (the setting `voice.topic`, default `goal`; source `voice`, body `{"text": ...}`). That is all it does. It does not plan, show a plan, ask for a confirmation or type into a terminal, and it does not know who listens. Addons, the bus and the capabilities of the host are separate things, and two addons connect only by sharing a topic name in their settings: the [sysop](sysop.md) hears the goals when its `sysop.topic` is the same name (both default to `goal`), and then it works them with its own panel, risk rules and confirmations. Any other subscriber of the topic gets them too.
The design of the split between addons is in [addons.md](addons.md); why voice is an input only is below.

## Why an input only

Voice hears and publishes; it does not plan, rate risk, show a plan, confirm or type into a tab, and it has no code that could. The part that acts is the sysop, which reads a goal as text, rates each action it takes (not the words of the goal) and waits for you on a risky one. So a misheard sentence is a wrong request, never a typed command, and the voice path adds no second way to run things: anyone who can open the terminal can already type anything. The words can be made in the browser as well as on the box because a hosted box on a small shared CPU (2 vCPUs, throttled after a minute of load) should not run a recognizer at all: the device way costs the box nothing. The Studio shows no preview of the transcript, by decision: the transcript is shown nowhere and nothing of it crosses the tunnel.

## How it works for you

1. In the Web Studio ([web-terminal.md](web-terminal.md)), tap **Speak** beside the goal input of the Sysop panel (on a phone, in the composer
   at the bottom), speak while the timer and the level bars run, then tap the send arrow (or ✕ to discard). A recording ends and is sent
   by itself at 60 seconds. What happens shows in the conversation of the panel, where the goal will appear (a toast when the panel is
   hidden): *Transcribing*, then *Sent* until the goal's turn is in the conversation, or a short note:

   | Note | Meaning |
   |---|---|
   | Nothing heard. | the recognizer found no speech (or only noise) |
   | Nobody is listening (is Sysop running?). | the bus has no subscriber on the topic (the page does not say which) |
   | Too short — tap Speak, talk, then tap Send. | the recording was under a quarter of a second; nothing was sent |
   | another short sentence | the recognizer, the audio or the bus failed, or a subscriber is busy (the sentence of the service, below) |

   **Speak** and Send are off while the Sysop cannot take a goal (not installed, not running, reconnecting): the composer says why
   ([sysop.md](sysop.md#the-panel)).

2. What happens next is the business of whoever listens. With the sysop: its panel shows the goal, it works it and asks you when an action is risky ([sysop.md](sysop.md)). The voice path shows nothing else: no transcript, no plan.

### Which way the words are made, per browser

Speak does not need the addon. The words can be made in three places, and the choice is **this browser's** (Settings › Voice › This browser),
kept in the browser and not in the box: two browsers on the same box are two different places (one has the language pack, another has no
recognition at all), and saying yes to a service in one says nothing for the others. Settings › Voice says which way Speak takes now
(**Active now** on Automatic: *On the box (Parakeet)*, *On the box (Whisper, GPU)*, *On the box (Whisper, CPU)*, *On this device*…).

| Way | Where the audio goes | What it needs |
|---|---|---|
| **On the box** | to the box, through `/voice/audio` (this addon), where Parakeet or Whisper makes the words (`voice.stt.model`) | the addon |
| **On this device** | nowhere: the browser recognizes the speech itself (Web Speech API with `processLocally`) | Chrome or Edge 139 or later, and its language pack (downloaded once, by the browser) |
| **The browser's service** | to the browser maker (Google for Chrome, Apple for Safari…) | a browser with speech recognition, and your yes, asked once in the conversation |

**Automatic** (the default) takes the best there is: the box when its recognizer is fast, that is Parakeet (the default, on the CPU) or
Whisper on a GPU (`/voice/health` says which recognizer takes a recording now and where), then this device, then Whisper on the box's CPU
(good words, but slow on a small box: on a 2-vCPU cloud machine a recording takes tens of seconds and eats the CPU the agents need), then
the browser's service, which is never used before you say yes. Settings › Voice says the same of the box: *answers: Parakeet (fast)*,
*answers: Whisper on the GPU (fast)* or *answers: Whisper on the CPU (slower)*. A box whose Parakeet is not downloaded yet, or has too
little memory free for it right now, answers with Whisper on the CPU, and is placed and shown as such. When nothing is left, Speak says so and
the goal input takes the focus.

With the browser's own recognition, your words show live in your bubble while you speak, and Send sends them to the Sysop as a **spoken**
goal (source `voice`, as Whisper's are: the Sysop knows they may be misheard), from the page, not through `voice.topic`. It listens in the
language of `voice.language` (the Studio's language when it is `auto` or the addon is absent) and is told the names of `voice.stt.vocabulary`
when the browser can take them (contextual biasing). The language pack: the first tap asks the browser for it (at once when it is there
already); a download that takes longer goes on while Speak goes another way this time, and the conversation says when it is ready. Settings ›
Voice shows each way's state here (ready, needs its pack with a Download button, not in this browser) and can revoke the yes to the service.

Without a subscriber on the topic (for instance the `sysop` addon is not installed) the note says "Nobody is listening". The voice path never shows the topic, the transcript or any detail.

## What exists

- The addon: `swarmbox addon install voice` builds `whisper.cpp` inside the box (a few minutes, needs the network and the compiler of the image), downloads one multilingual Whisper model (`small`, about 490 MB, the fallback) and then Parakeet, the default recognizer (about 530 MB, see "Parakeet"). Nothing is in the image. It needs no login and no other addon.
- On a box with an NVIDIA GPU ([gpu.md](gpu.md)), the GPU part of Whisper too, once Whisper is the recognizer: see "The GPU" below.
- `swarmbox-voice`, in the box: `serve` (the service), `front` (the web port, below), `model list|fetch NAME|remove parakeet-v3`, `gpu status|install|remove`, `say "text"` and `--self-test`.
- The microphone is part of the Web Studio (`container/web/herdr/public/app/voice.js`, the choice of the way in `speech.js`), not of the addon: when the way is the box it records 16 kHz WAV and posts it to `/voice/audio`; `/voice/health` tells it whether the box's recognizer answers, which one and where it would run.
- The service, on the loopback address of the box, `127.0.0.1:17682`. It is not published: the front starts it.
- `swarmbox-voice front`: the web terminal port of the box, with the two voice routes in front of the Web Studio.

## Try it without a microphone

```bash
swarmbox addon install sysop                 # something has to listen
swarmbox attach                             # then, in a tab of the box:
swarmbox-voice say "list the tabs and tell me what each one runs"
# or, with no sysop at all, watch what voice publishes:
swarmbox-bus sub goal &
swarmbox-voice say "hello"
```

`swarmbox-voice say TEXT...` (in the box) publishes the goal exactly as a spoken request does: same topic (`voice.topic`, read from `SWARMBOX_VOICE_TOPIC`), same source and body. It prints one line and exits 0 when the goal was handed to a subscriber, 2 when the text is empty, 3 when nobody listens, 7 when the subscriber is busy, 4 when the bus does not answer. To see what voice published, run `swarmbox bus watch` in another tab.

To try Whisper on a file without the browser, `curl` the service from inside the box (the WAV must be 16 kHz mono 16-bit):

```bash
curl -s -H 'Content-Type: audio/wav' --data-binary @request.wav http://127.0.0.1:17682/voice/audio
```

## The front

Addons have no hook to start a service and the box publishes one port, the one of the web terminal, so the voice parts share it. When the `voice` addon is installed and `voice.web` is not `0`, `swarmbox-web run` (what the box starts and restarts for the web terminal) runs `swarmbox-voice front` in front of the Web Studio: the front listens on the web port (`0.0.0.0:7681` in the box; the published host port is what keeps it on `127.0.0.1` of the host) and starts two children: the voice service on `127.0.0.1:17682` and the Web Studio on `127.0.0.1:7680`.

Every connection is routed by its first request. Under `/voice/` the front has a **fixed table of two routes** and nothing else:

| Route | What the front does |
|---|---|
| `GET /voice/health` | forwards it; only `ok`, `runs_on`, `language` and `vocabulary` are passed back (what the page needs to choose the way and to listen; no model, no device) |
| `POST /voice/audio` | forwards the WAV (up to 8 MiB); only `ok`, `state`, `error` and `message` are passed back, and only booleans and short strings of them |

Every other path under `/voice/` is answered 404 (405 for a listed path with the wrong method, or OPTIONS) by the front itself, before the `Host` or `Origin` are looked at, and never reaches the service. Anything that is not `/voice/` is piped to the Web Studio byte for byte, websockets included (the request head is not changed, except that a request that is not a websocket gets `Connection: close`; the answer comes back untouched too: the Web Studio sets the frame headers of every answer it gives, see [previews.md](previews.md); the front's own answers, of `/voice/` or its errors, get `Content-Security-Policy: frame-ancestors 'self'` and `X-Frame-Options: SAMEORIGIN`, so no other origin can frame them). For the two routes the front checks what the Web Studio checks for its own routes and a bit more, before the service sees the request: an `Origin` must name the `Host` (else 403), a POST needs the WAV content type (a cross-site form cannot send it) and a `Content-Length`, the body is limited, and at most 8 voice requests run at once. What it forwards is rebuilt: the path alone, `Host` and `Origin` rewritten to the loopback address of the service, which keeps its own loopback-only guard.

When the Web Studio exits the front stops the service and exits with its status, so the restart policy of the box applies unchanged; SIGTERM stops both children. If the service dies the front restarts it with a back-off, and meanwhile `/voice/` answers 502 while the terminal is not affected. If the addon is not installed, is an old install without the front, or `voice.web` is `0`, `swarmbox-web` runs the Web Studio on the web port and the page has no microphone hint.

After `swarmbox update` the addon follows the image: `install.sh` copies `lib/` into the install and is not run again for the same whisper.cpp version, so the addon ships a `prepare.sh`, which `swarmbox-addon prepare` runs at every box start (before the web terminal starts) and which makes the copies in the install equal to the ones in the image. Whisper, the models and the launcher are not touched.

## Settings

Settings › Voice sets them in the box at once: the Web Studio and the voice front start again with them (the page reconnects by itself),
after downloading a Whisper model the box does not have yet. A value set there wins over the host's ([design.md](design.md), "Settings
chosen in the box"). On the host they are the defaults of a new box, applied by recreating it:

```bash
swarmbox addon install voice
swarmbox config set voice.language pt
swarmbox config set voice.stt.model medium
swarmbox reset
```

| Key | Default | Meaning |
|---|---|---|
| `voice.language` | `auto` | `auto` lets Whisper detect the language. A code such as `pt` fixes it, which avoids wrong guesses on short phrases. There is no `pt-br`. |
| `voice.stt.model` | `parakeet-v3` | `parakeet-v3` is Parakeet, on the CPU, whether or not the box has a GPU (see "Parakeet"). Any other value is Whisper: `auto` is `large-v3-turbo-q5_0` on the GPU and `small` on the CPU; or a multilingual model for both: `tiny`, `base`, `small`, `medium`, `large-v3`, `large-v3-turbo`, `large-v3-turbo-q5_0`. Never an `.en` model: those only know English. |
| `voice.stt.device` | `auto` | where a recording is transcribed: `auto` (the GPU when the box has one with enough memory free, else the CPU), `gpu` (the GPU only: a recording fails when it cannot run there) or `cpu` (the CPU only; the GPU part is never downloaded). See "The GPU". |
| `voice.stt.vocabulary` | empty | words handed to Whisper as its prompt, so it prefers them (`kubectl, Podman`), and to the browser's own recognition as phrases to expect; Parakeet takes none. At most 500 characters. Not an instruction to the agent. One setting: Settings › Voice changes it for the box and every browser, and an emptied field stays empty (the host's value only starts a new box with it). |
| `voice.web` | `1` | `0` turns the front off (see "The front"): the web terminal port goes straight to the Web Studio and its microphone stays inactive. |
| `voice.topic` | `goal` | the bus topic voice publishes its goals to (`[a-z0-9][a-z0-9._-]{0,62}`); the sysop hears it when its `sysop.topic` is the same name. Inside the box: `SWARMBOX_VOICE_TOPIC`. |

Short phrases are where Whisper's `auto` language guesses wrong: Whisper `small` can write a short Portuguese phrase as Italian-looking text or a row of symbols. Set `voice.language` when you speak one language, and expect the sysop to be told that a spoken goal can contain errors (it is, see [sysop.md](sysop.md)).

A setting that equals its default is not passed to the box. Inside the box the service reads `SWARMBOX_VOICE_LANGUAGE`, `SWARMBOX_VOICE_STT_MODEL`, `SWARMBOX_VOICE_STT_DEVICE`, `SWARMBOX_VOICE_STT_VOCABULARY` and `SWARMBOX_VOICE_TOPIC`; `swarmbox-web` reads `SWARMBOX_VOICE_WEB` (`voice.web`; passed only when it is `0`). A model other than the one fetched at install is fetched with `swarmbox-voice model fetch medium` (the file is checked against a pinned SHA-256); Parakeet is fetched at install, or by the service when it starts with `parakeet-v3` and does not find it (see "Parakeet"). What to do with a goal is a setting of the sysop (`sysop.*`).

## The GPU

On a box with an NVIDIA GPU ([gpu.md](gpu.md)), the default recognizer is still Parakeet, on the CPU: the GPU is used only when Whisper is chosen explicitly (Settings › Voice › Recognizer › Whisper, which sets `voice.stt.model auto`, or a Whisper model name). Whisper then transcribes on the GPU unless `voice.stt.device` is `cpu`, and on the CPU of a box without one. Measured on an RTX 5070 Ti and a Ryzen 9 9950X (people reading Portuguese from FLEURS), one recording took 0.81 s with `large-v3-turbo-q5_0` on the GPU (3.1% wrong words, 1.2 GB of GPU memory while it runs), against 3.7 s with `small` on 8 CPU threads (5.1%) and 17 s with `large-v3-turbo` on the CPU. That is why `auto` is `large-v3-turbo-q5_0` on the GPU and `small` on the CPU, with at most 8 threads.

- **What it installs.** The whisper-cpp of nixpkgs built with CUDA: one pinned store path (`gpu.STORE_PATH`) from the CUDA binary cache of NixOS (`cache.nixos-cuda.org`, its signing key pinned), about 2.2 GB into the box's Nix store, once. Nothing is compiled in the box. It is downloaded only for Whisper: by `swarmbox addon install voice` when the box has the GPU and the setting is already Whisper, by the service when it starts with Whisper and finds the GPU part missing (Whisper just chosen in Settings, a box that got its GPU later, `voice.stt.device` changed from `cpu`, an install of an older version: recordings use the CPU meanwhile, and a failure is tried again only after six hours), or by `swarmbox-voice gpu install`. Nix is installed first when the box has none (`swarmbox-stack setup`). CUDA is not free software. It is downloaded only here.
- **The GPU stays yours.** Nothing runs between recordings: whisper-cli starts for a recording and exits with it, and the GPU memory goes back to what it was (within a few MB). Before a recording, the service reads how much GPU memory is free (a read through NVML, it takes nothing). With too little free (a game holds it), the recording goes to the CPU. While it runs, about a second, the GPU is at most half busy.
- **When the GPU fails** (driver, memory taken in the meantime, more than 60 s), `auto` runs the recording again on the CPU. `gpu` reports the error.
- **Check and remove.** `swarmbox-voice gpu status` shows the GPU, its free memory, the GPU build, the model and where a recording would run now. `swarmbox-voice gpu remove` deletes the link that keeps the download (`<install>/gpu/whisper-cpp`, the garbage-collector root): the next `swarmbox-stack gc` frees the disk.

## Parakeet

Parakeet TDT 0.6B v3 (NVIDIA, CC-BY-4.0) is the default recognizer (`voice.stt.model parakeet-v3`, Settings › Voice › Recognizer), on a box with a GPU as on one without. Whisper is the other choice (Settings › Voice › Recognizer › Whisper, or `voice.stt.model auto` or a Whisper model name), and a box that chose it keeps it. Parakeet is the faster one on the CPU: measured on 4 CPU threads (FLEURS, Portuguese and English, recordings of about 12 s), it took 2.1 s per recording with 6.1% wrong words in Portuguese and 6.5% in English, where Whisper `small` took 4 to 5.5 s with 7.8% and 6.5%. It needs more memory while it runs (1.3 GB against 0.75 GB).

- **What it is.** The int8 export of [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) and its prebuilt `sherpa-onnx-offline` (version 2.0.4, the shared build: the program, ONNX Runtime and two sherpa libraries). Nothing is compiled. Both archives are pinned by size and SHA-256 (`parakeet.py`) and checked before they are opened; only the program, its libraries and the four model files are kept, in `<install>/models/parakeet-v3/` (about 700 MB on disk, 530 MB to download), which an update of the addon keeps.
- **When it is downloaded.** By the service when it starts with `parakeet-v3` and does not find it (a voice addon installed before Parakeet was the default, or a choice made in Settings, which applies at the next start of the box): recordings use Whisper `small` meanwhile, and a failure is tried again only after six hours. By `swarmbox addon install voice` when the setting is `parakeet-v3`, the default (it installs Whisper `small` too, the fallback). Or by `swarmbox-voice model fetch parakeet-v3` at once. `swarmbox-voice model remove parakeet-v3` deletes it.
- **Memory.** Nothing of it stays in memory between recordings, and a recording is given to it only when 1.6 GB are free right now (the room under the box's own memory limit, its cgroup, or the machine's available memory, whichever is less). With less, the recording goes to Whisper (`small`, or the lightest Whisper model downloaded), and so does a recording whose Parakeet run fails (killed for memory, say); the log says which and why. One Parakeet runs at a time, so two recordings at once never double its peak. So a box short of memory gets a slower transcript, never swap or a killed process.
- **What changes.** It runs on the CPU whatever `voice.stt.device` says, and never makes the service fetch the GPU build of Whisper. It detects the language itself (`voice.language` is not used) and takes no vocabulary (`voice.stt.vocabulary` is Whisper's prompt; Parakeet has no equivalent). Like whisper-cli it is one process per recording, which loads the model and exits with it. The confidence is the mean probability of its tokens.
- **Not in the browser.** The same model also runs in a page (WebAssembly), but it is a 640 MB download per device, it crashed the tab on an iPhone while loading, and it made more mistakes in English than on the box. Transcribing on the box costs the device nothing.

## The service

All paths are under `/voice/`, answers are JSON. The service listens on `127.0.0.1:17682` inside the box and has two calls; both are reachable from the web through the front.

| Call | Does |
|---|---|
| `GET /voice/health` | `{"ok": true, "language": ..., "model": ..., "device": ..., "vocabulary": ..., "runs_on": ..., "recognizer": ...}`: `runs_on` is where a recording would run right now, `gpu` or `cpu`, and `recognizer` which one takes it, `parakeet` or `whisper` (Whisper also while Parakeet is not downloaded or lacks memory); both `""` when it cannot run (`voice.stt.device` is `gpu` without the GPU part). Through the front, `model` and `device` stay behind |
| `POST /voice/audio` | body: a 16 kHz mono 16-bit WAV (`Content-Type: audio/wav`). Transcribes and publishes the text on the topic. Answers one of the states below, and never the transcript, the goal or text from a pane |

The answers of `POST /voice/audio`, with fixed texts:

| HTTP | Body | When |
|---|---|---|
| 200 | `{"ok": true, "state": "sent"}` | the bus handed the text to at least one subscriber |
| 200 | `{"ok": false, "state": "nothing_heard", "message": ...}` | no speech, or a transcript of nothing but invisible characters; nothing is published |
| 503 | `{"ok": false, "state": "no_listener", "message": ...}` | the bus has no subscriber on the topic (`pub` exit 3: zero receivers) |
| 503 | `{"ok": false, "state": "busy", "message": ...}` | a subscriber is behind with an earlier message (`pub` exit 7) |
| 503 | `{"ok": false, "state": "bus_down", "message": ...}` | the bus does not answer, or refused the goal for another reason |
| 400, 413, 422, 502 | `{"error": CODE, "message": ...}` | the audio could not be read or is too large, the recognizer failed, or whisper or the model is not installed |

What the service guarantees:

- **Only a goal is made.** The service publishes `{"text": ...}` on the topic of `voice.topic` with `source` `voice` and nothing else: it has no other call on the bus, no access to a tab and no code that types into one. The text has invisible format characters removed, whitespace collapsed and is cut at 4000 characters.
- **Silence is not a goal.** Whisper does not answer "nothing" to a silent recording: with the real model (small) a second of silence came back as the word `you`, a little noise as `[MÚSICA DE FUNDO]`, `(water running)` or a row of letters, and each would have become a goal. A recording whose loudest 100 ms has an RMS below 120 (of 32768; speech is some 500 to 3000, the noise-suppressed silence of a microphone under 30) is not given to Whisper and answers `nothing_heard`, and a short bracketed or parenthesized note in a transcript (`[BLANK_AUDIO]`, `[Som de fio]`) is removed, so a text made of notes only is `nothing_heard` too. A constant loud hum is not detected.
- **The bus is spoken directly.** `busclient.py` repeats the few lines of the socket protocol (one JSON line out, one back; the specification is the docstring of `swarmbox-bus.py`), so no command is run and no PATH is used; `tests/fast/test_voice_service.py` runs it against the real broker. The socket is the one of the box (`SB_BUS_SOCKET`, else `$SB_RUN_DIR/bus.sock`), private to your user.
- **`source` is a label.** The envelope's `source` is for display; the bus never uses it to authorize, and voice has no secret to add. Any process of the box can publish, which is the trust it already has with `hc keys`.
- **Local only.** The service refuses to listen on anything but loopback, checks the `Host` and `Origin` headers for direct access (through the front they are rewritten to loopback, so that check protects only a direct connection, not a rebound host name: see the security notes), accepts only WAV bodies, and limits their size.
- **The audio is not kept.** It lives in a private temporary folder while Whisper runs. The transcript is not logged.

Whisper is called through one function (`stt.transcribe`), with `-l` from `voice.language` (`-l auto` for detection: the default of `whisper-cli` is English), the multilingual model, `-t` (half the CPUs, at most 8, on the CPU), and `--prompt` only when a vocabulary is set.

A tap on Speak answers at once: the recording bar opens with *Opening the microphone…* (Discard works already) and turns into the
recording, red dot and clock, when the microphone is really heard. An iPhone can take up to a second to open it.

## Troubleshooting

Each start of Speak and each failure of the microphone or the recognition is also one line of `<workspace>/.local/state/swarmbox/voice-client.log`
(`voice.js` posts it to `/api/voice/event`): the event (`start`, `mic_ask`, `mic_error`, `mic_silent`, `mic_check`, `speech_error`, `no_engine`,
`upload_error`), the engine, the error's name, what the browser's Permissions API said (`permission=`), whether it was an iPhone's Home
Screen app (`app=yes`), how long a start of the box's way took (`mic_ms=` until the system gave the microphone, `audio_ms=` for the
page's audio after it), whether the box had answered `/voice/health` yet (`health=`), and the device (`ua=`). Never the words or the audio.
When Speak failed on a phone, read the last lines there. It moves to `voice-client.log.1` at 256 KB.

What you see in the Web Studio (or from `swarmbox-voice say`, which prints the sentences of the service with a full stop), why, and what to do. The Studio says each of these in its own language (Settings › Box › Language), and a screen reader hears them, with *Listening*, *Transcribing* and *Sent*.

| What you see | Why | What to do |
|---|---|---|
| Settings › Voice says *Active now: On this device* (or the browser's service) where you expected the box | the browser's choice is not the box (Settings › Voice › This browser), or Automatic prefers this device because the box answers with Whisper on the CPU (Whisper chosen without a GPU, or Parakeet not downloaded yet or short of memory), or the box does not answer: the addon is not installed, `voice.web` is `0`, the page is cached from an older box, or the voice service is down | choose **On the box** in Settings › Voice › This browser; otherwise `swarmbox addon install voice`; `swarmbox config get voice.web`; reload the page after `swarmbox reset`; `swarmbox-voice --self-test` in a tab; `curl -s http://127.0.0.1:7681/voice/health` should answer `{"ok": true, ...}` |
| "The microphone needs a secure page: open the Studio with https:// or on localhost." | the page was opened over plain `http` on an address that is not `localhost` (for example the IP of the box on your network, or a tunnel without https): such a page has no microphone at all | open `http://localhost:7681` (`swarmbox url`), or reach the box through the https address of `swarmbox remote setup` |
| "Microphone access is blocked: allow it for this site…" | the browser was told no, or the permission is blocked for this site (also what the browser's own speech recognition says when it is refused) | allow the microphone for this address in the site settings of the browser (the lock icon), reload, tap Speak again |
| "Microphone access is blocked…" in an iPhone's Home Screen app ("The iPhone refused the microphone to this app…") | the app was told no; iOS keeps that refusal until the app is opened again, and keeps no Allow of its own for long | close the app (swipe it up), open it, tap Speak and **Allow**; if it does not ask, set Microphone to Ask or Allow in Settings › Apps › Safari |
| "To speak, this app needs the microphone. The iPhone will ask now…" with two buttons | the first Speak of an iPhone's Home Screen app (or the first after a refusal): the question says what the system's prompt is before it comes | **Allow the microphone**, then Allow in the system's prompt; recording starts at once. Asked once per app; a microphone already granted is not asked |
| "The microphone sent no sound at all…" | the stream came but every sample was silence: another app holds the microphone, or the iPhone's Home Screen app gave a dead stream (it does at times until it is opened again). Nothing was sent | close the other app, or close the Home Screen app and open it again; Settings › Voice › Microphone › Test shows the level |
| "The box has not answered about the voice yet…" | Speak was tapped right after the page opened and the box had not answered `/voice/health` within 4 s (a slow tunnel) | tap Speak again in a few seconds |
| "In the iPhone's Home Screen app the browser's speech recognition does not work…" | the app's browser recognition starts and hears nothing (WebKit bugs 321436, 225298), so there Speak only uses the box's recognizer, and it does not answer | install the voice addon, or open the Studio in Safari |
| "No microphone found…" / "The microphone is in use by another app…" | no input device, or another program holds it | plug one in, or close the program that uses it, then tap Speak again |
| "This browser cannot record audio…" | no `getUserMedia` or Web Audio in this browser | use a current Chrome, Edge, Safari or Firefox |
| "Speech recognition needs the internet…" | the way is the browser's service, which sends the audio to the browser maker and failed to reach it | check the connection; or choose **On this device** (Chrome, Edge 139+) or install the voice addon |
| "This browser recognizes speech only through its own service… Use it?" with two buttons | Automatic found no recognizer on the box and nothing on this device: the only way left sends the audio out | **Use the browser's service** (asked once in this browser; revoke it in Settings › Voice) or **Not now** and type |
| "Downloading speech recognition for pt-BR to this device…" | the browser is fetching its language pack (once) | wait for "…is ready on this device"; meanwhile Speak goes another way |
| "Speech recognition on this device is not working right now…" | the browser has no working on-device model for the language after all | tap Speak again (Automatic goes another way), or choose another way in Settings › Voice |
| "This browser cannot turn speech into text and the box has no speech recognizer…" | no voice addon on the box, no recognition in this browser (Firefox) | type the goal, use Chrome, Edge or Safari, or install the addon |
| "Still sending the last recording: wait a moment." | Speak was tapped while the previous recording was on its way | wait for *Sent* (or its error), then tap Speak |
| "Stopped at 60 s, sending." | a recording stops by itself at one minute and is sent as it is | say the rest in a second recording |
| "The recording could not reach the box…" / "The box took too long to answer…" | the connection dropped while the audio was being sent, or no answer came within about three minutes | check the connection (the tunnel) and say it again |
| "Nothing heard." | Whisper found no speech: silence, noise, or you tapped Send too soon | speak a little longer and closer; nothing was published |
| "Nobody is listening (is Sysop running?)."; `swarmbox-voice: Nobody is listening.` and exit 3 | no subscriber on the topic: the `sysop` addon is not installed or not running, or its `sysop.topic` is not the name of `voice.topic` | `swarmbox bus topics` shows who listens on which topic; `swarmbox addon install sysop`; `swarmbox-sysop status` ([sysop.md](sysop.md)); make the two topic settings the same name (Settings › Voice and Settings › Sysop, under Advanced) |
| "Voice is busy with other recordings…"; `swarmbox-voice: The listener is busy.` and exit 7 | a subscriber is behind with an earlier message | wait a moment and say it again |
| "The bus of the box is not answering…"; exit 4 | the bus is away (it is restarted within seconds) | `swarmbox-bus ping`; `swarmbox-bus restart` |
| "The speech recognizer is not installed…" / "The speech model is missing…" | `whisper-cli` or the model file is not in the install | `swarmbox addon install voice --force`; `swarmbox-voice model list` shows which models are there, `swarmbox-voice model fetch small` gets one |
| "The GPU speech recognizer is not installed…" | `voice.stt.device` is `gpu` and the GPU part is missing | `swarmbox-voice gpu install` (or `swarmbox-voice gpu status` to see why); `voice.stt.device` `auto` uses the CPU meanwhile |
| "The speech recognizer is busy…" / "…took too long…" / "…failed…" / "The recording is too long…" | a burst of recordings, a big model on a slow machine, or more than 8 MiB of audio | wait and try again; a smaller `voice.stt.model` (`parakeet-v3`, or Whisper `base`, `small`); say less in one go |
| the text came out in the wrong language, or as symbols | `voice.language` is `auto` and the phrase is short | Settings › Voice › Spoken language `pt` (a code, not `pt-br`) |
| *Sent*, but nothing happens | voice only publishes; what to do with a goal is for the listener | open its panel (`Alt+S` in the Web Studio), look at `swarmbox bus watch` in a tab, and see [sysop.md](sysop.md) |

The audio is not kept and the transcript is not logged, so a wrong sentence cannot be looked up afterwards: `swarmbox bus watch` in a tab shows what was published, as it passes.

## Security notes

- **Only audio crosses the tunnel; the box side publishes goals.** Whoever reaches the web port can ask for the health check and send audio. That makes at most a goal on the bus (and uses your Whisper). They cannot read the transcript or the goal, cannot reach the bus or any other route of the service (the front answers 404 and what it forwards is filtered), and cannot say what a listener does with the goal: the sysop rates the risk of every action it takes and waits for you on a high one, in a session that is yours ([sysop.md](sysop.md)). Anyone who can open the terminal itself can already type any command, so this does not add a way to run things; it keeps the voice path from being a second one. If you do not want that path at all, `voice.web` at `0` removes the front.
- **A goal is a request, not a command.** A misheard sentence becomes a wrong goal, not a typed command: the sysop reads it as text, and its panel shows what it is about to do, with a countdown to veto it and a confirmation for the risky ones. The `source` tells the sysop how much to trust the goal.
- The front is the only place that sees the public `Host` (the tunnel's hostname or `localhost:7681`). It requires the `Origin` of a `/voice/` request, when there is one, to name that same host, as the Web Studio does for its own routes; it does not know which hosts are legitimate, so it is not a defense against a browser the user controls or against DNS rebinding to a host name that reaches the box. The service behind it checks only loopback names, after the front rewrites them.
- The service has no authentication beyond being on loopback inside the box. Do not publish its port (17682) or the Web Studio's behind the front (7680): the front is the way in.
- The secrets filter of the box lives in `swarmbox-tabs` (it removes keys, tokens and similar from every screen it reads), not here: voice reads no pane and holds no text from one.
- **Topics and groups are not protected.** Any process of your user can publish on the goal topic, and also subscribe to it: a plain `swarmbox bus sub goal` reads every transcript, and a process that joins the sysop's group on that topic silently takes a round-robin share of the goals (the publisher is told `sent` because one subscriber received it, and the sysop never hears it). The trust is the one the box already gives any process of the user. `swarmbox bus topics` shows who listens on which topic and in which group.
- **Limits on the audio path.** A body must arrive in 30 s (and not stall for 15 s), at most 8 requests are served at once and a recording is at most 8 MiB, so a client that holds sockets open cannot pin the path for long; the loudness check keeps no list of samples.
