# Voice

The `voice` addon turns speech into text, inside the box, with Parakeet or Whisper. That is all it does: it takes a recording and gives back its words
([voice-v1](../../contracts/voice-v1/README.md)). Who asked has the text and decides what it is for. The microphone of the Web Studio sends it to the bot of
the panel, as anything typed there; another client puts it in the message to an agent. The recognizer knows no bot, no session and no tab.

So a misheard sentence is a wrong request, never a typed command: the [Sysop](sysop.md) is told that the words were spoken, rates each action it takes, and
waits for you on a risky one. The words can be made in the browser as well as on the box because a hosted box on a small shared CPU (2 vCPUs, throttled after
a minute of load) should not run a recognizer at all: the device way costs the box nothing.

## How it works for you

1. In the Web Studio ([web-terminal.md](web-terminal.md)), tap **Speak** beside the input of the Sysop panel (on a phone, in the composer
   at the bottom), speak while the timer and the level bars run, then tap the send arrow (or ✕ to discard). A recording ends and is sent
   by itself at 60 seconds. What happens shows in the conversation of the panel, where the request will appear (a toast when the panel is
   hidden): *Transcribing*, then *Sent* until its turn is in the conversation, or a short note:

   | Note | Meaning |
   |---|---|
   | Nothing heard. | the recognizer found no speech (or only noise) |
      | Too short — tap Speak, talk, then tap Send. | the recording was under a quarter of a second; nothing was sent |
   | another short sentence | the recording did not reach the box, or the recognizer could not take it (below) |

   **Speak** and Send are off while the Sysop cannot take a request (not installed, not running, reconnecting): the composer says why
   ([sysop.md](sysop.md#the-panel)).

2. What happens next is the Sysop's: its panel shows the request, it works it and asks you when an action is risky ([sysop.md](sysop.md)).

### Which way the words are made, per browser

Speak does not need the addon. The words can be made in three places, and the choice is **this browser's** (Settings › Voice › This browser),
kept in the browser and not in the box: two browsers on the same box are two different places (one has the language pack, another has no
recognition at all), and saying yes to a service in one says nothing for the others. Settings › Voice says which way Speak takes now
(**Active now** on Automatic: *On the box (Parakeet)*, *On the box (Whisper, GPU)*, *On the box (Whisper, CPU)*, *On this device*…).

| Way | Where the audio goes | What it needs |
|---|---|---|
| **On the box** | to the box, through `/voice/v1/transcriptions` (this addon), where Parakeet or Whisper makes the words (`voice.stt.model`) | the addon |
| **On this device** | nowhere: the browser recognizes the speech itself (Web Speech API with `processLocally`) | Chrome or Edge 139 or later, and its language pack (downloaded once, by the browser) |
| **The browser's service** | to the browser maker (Google for Chrome, Apple for Safari…) | a browser with speech recognition, and your yes, asked once in the conversation |

**Automatic** (the default) takes the best there is: the box when its recognizer is fast, that is Parakeet (the default, on the CPU) or
Whisper on a GPU (`/voice/v1` says which recognizer takes a recording now and where), then this device, then Whisper on the box's CPU
(good words, but slow on a small box: on a 2-vCPU cloud machine a recording takes tens of seconds and eats the CPU the agents need), then
the browser's service, which is never used before you say yes. Settings › Voice says the same of the box: *answers: Parakeet (fast)*,
*answers: Whisper on the GPU (fast)* or *answers: Whisper on the CPU (slower)*. A box whose Parakeet is not downloaded yet, or has too
little memory free for it right now, answers with Whisper on the CPU, and is placed and shown as such. When nothing is left, Speak says so and
the input takes the focus.

With the browser's own recognition, your words show live in your bubble while you speak, and Send sends them to the Sysop as a **spoken**
request, as those of the box are: the Sysop knows they may be misheard. It listens in the
language of `voice.language` (the Studio's language when it is `auto` or the addon is absent) and is told the names of `voice.stt.vocabulary`
when the browser can take them (contextual biasing). The language pack: the first tap asks the browser for it (at once when it is there
already); a download that takes longer goes on while Speak goes another way this time, and the conversation says when it is ready. Settings ›
Voice shows each way's state here (ready, needs its pack with a Download button, not in this browser) and can revoke the yes to the service.

## What exists

- The addon: `swarmbox addon install voice` builds `whisper.cpp` inside the box (a few minutes, needs the network and the compiler of the image), downloads one multilingual Whisper model (`small`, about 490 MB, the fallback) and then Parakeet, the default recognizer (about 530 MB, see "Parakeet"). Nothing is in the image. It needs no login and no other addon.
- On a box with an NVIDIA GPU ([gpu.md](gpu.md)), the GPU part of Whisper too, once Whisper is the recognizer: see "The GPU" below.
- The microphone is part of the Web Studio (`container/web/herdr/public/app/voice.js`, the choice of the way in `speech.js`), not of the addon.
- The service, `swarmbox-speech`: a block of the box like the others, with no port, on `<run>/voice/voice.sock`. It starts when the addon is installed, ends when
  it is removed, and nothing else starts again with it. `swarmbox-speech restart` starts it again; its log is `speech.log`. Pages reach it at `/voice/v1/...`
  through the [gateway](gateway.md), and so does a paired device that may `talk`.
- In a terminal of the box: `swarmbox voice model list|fetch NAME|remove NAME` and `swarmbox voice gpu status|install|remove`.

## Try it without a microphone

In a terminal of the box, with a WAV of 16 kHz, mono, 16 bits:

```bash
curl -s --unix-socket /tmp/swarmbox/voice/voice.sock http://box/v1 | jq        # is it ready, with which recognizer, where
curl -s --unix-socket /tmp/swarmbox/voice/voice.sock -H 'Content-Type: audio/wav' --data-binary @request.wav http://box/v1/transcriptions
```

After `swarmbox update` the addon follows the image: `install.sh` copies `lib/` into the install and is not run again for the same whisper.cpp version, so the addon ships a `prepare.sh`, which `swarmbox-addon prepare` runs at every box start and which makes the copies in the install equal to the ones in the image. Whisper, the models and the launcher are not touched.

## Settings

Settings › Voice sets them in the box at once: the speech service starts again with them,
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

Short phrases are where Whisper's `auto` language guesses wrong: Whisper `small` can write a short Portuguese phrase as Italian-looking text or a row of symbols. Set `voice.language` when you speak one language, and expect the sysop to be told that a spoken goal can contain errors (it is, see [sysop.md](sysop.md)).

A setting that equals its default is not passed to the box. Inside the box the service reads `SWARMBOX_VOICE_LANGUAGE`, `SWARMBOX_VOICE_STT_MODEL`, `SWARMBOX_VOICE_STT_DEVICE` and `SWARMBOX_VOICE_STT_VOCABULARY`. A model other than the one fetched at install is fetched with `swarmbox voice model fetch medium` (the file is checked against a pinned SHA-256); Parakeet is fetched at install, or by the service when it starts with `parakeet-v3` and does not find it (see "Parakeet").

## The GPU

On a box with an NVIDIA GPU ([gpu.md](gpu.md)), the default recognizer is still Parakeet, on the CPU: the GPU is used only when Whisper is chosen explicitly (Settings › Voice › Recognizer › Whisper, which sets `voice.stt.model auto`, or a Whisper model name). Whisper then transcribes on the GPU unless `voice.stt.device` is `cpu`, and on the CPU of a box without one. Measured on an RTX 5070 Ti and a Ryzen 9 9950X (people reading Portuguese from FLEURS), one recording took 0.81 s with `large-v3-turbo-q5_0` on the GPU (3.1% wrong words, 1.2 GB of GPU memory while it runs), against 3.7 s with `small` on 8 CPU threads (5.1%) and 17 s with `large-v3-turbo` on the CPU. That is why `auto` is `large-v3-turbo-q5_0` on the GPU and `small` on the CPU, with at most 8 threads.

- **What it installs.** The whisper-cpp of nixpkgs built with CUDA: one pinned store path (`gpu.STORE_PATH`) from the CUDA binary cache of NixOS (`cache.nixos-cuda.org`, its signing key pinned), about 2.2 GB into the box's Nix store, once. Nothing is compiled in the box. It is downloaded only for Whisper: by `swarmbox addon install voice` when the box has the GPU and the setting is already Whisper, by the service when it starts with Whisper and finds the GPU part missing (Whisper just chosen in Settings, a box that got its GPU later, `voice.stt.device` changed from `cpu`, an install of an older version: recordings use the CPU meanwhile, and a failure is tried again only after six hours), or by `swarmbox voice gpu install`. Nix is installed first when the box has none (`swarmbox stack setup`). CUDA is not free software. It is downloaded only here.
- **The GPU stays yours.** Nothing runs between recordings: whisper-cli starts for a recording and exits with it, and the GPU memory goes back to what it was (within a few MB). Before a recording, the service reads how much GPU memory is free (a read through NVML, it takes nothing). With too little free (a game holds it), the recording goes to the CPU. While it runs, about a second, the GPU is at most half busy.
- **When the GPU fails** (driver, memory taken in the meantime, more than 60 s), `auto` runs the recording again on the CPU. `gpu` reports the error.
- **Check and remove.** `swarmbox voice gpu status` shows the GPU, its free memory, the GPU build, the model and where a recording would run now. `swarmbox voice gpu remove` deletes the link that keeps the download (`<install>/gpu/whisper-cpp`, the garbage-collector root): the next `swarmbox stack gc` frees the disk.

## Parakeet

Parakeet TDT 0.6B v3 (NVIDIA, CC-BY-4.0) is the default recognizer (`voice.stt.model parakeet-v3`, Settings › Voice › Recognizer), on a box with a GPU as on one without. Whisper is the other choice (Settings › Voice › Recognizer › Whisper, or `voice.stt.model auto` or a Whisper model name), and a box that chose it keeps it. Parakeet is the faster one on the CPU: measured on 4 CPU threads (FLEURS, Portuguese and English, recordings of about 12 s), it took 2.1 s per recording with 6.1% wrong words in Portuguese and 6.5% in English, where Whisper `small` took 4 to 5.5 s with 7.8% and 6.5%. It needs more memory while it runs (1.3 GB against 0.75 GB).

- **What it is.** The int8 export of [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) and its prebuilt `sherpa-onnx-offline` (version 2.0.4, the shared build: the program, ONNX Runtime and two sherpa libraries). Nothing is compiled. Both archives are pinned by size and SHA-256 (`parakeet.py`) and checked before they are opened; only the program, its libraries and the four model files are kept, in `<install>/models/parakeet-v3/` (about 700 MB on disk, 530 MB to download), which an update of the addon keeps.
- **When it is downloaded.** By the service when it starts with `parakeet-v3` and does not find it (a voice addon installed before Parakeet was the default, or a choice made in Settings, which applies at the next start of the box): recordings use Whisper `small` meanwhile, and a failure is tried again only after six hours. By `swarmbox addon install voice` when the setting is `parakeet-v3`, the default (it installs Whisper `small` too, the fallback). Or by `swarmbox voice model fetch parakeet-v3` at once. `swarmbox voice model remove parakeet-v3` deletes it.
- **Memory.** Nothing of it stays in memory between recordings, and a recording is given to it only when 1.6 GB are free right now (the room under the box's own memory limit, its cgroup, or the machine's available memory, whichever is less). With less, the recording goes to Whisper (`small`, or the lightest Whisper model downloaded), and so does a recording whose Parakeet run fails (killed for memory, say); the log says which and why. One Parakeet runs at a time, so two recordings at once never double its peak. So a box short of memory gets a slower transcript, never swap or a killed process.
- **What changes.** It runs on the CPU whatever `voice.stt.device` says, and never makes the service fetch the GPU build of Whisper. It detects the language itself (`voice.language` is not used) and takes no vocabulary (`voice.stt.vocabulary` is Whisper's prompt; Parakeet has no equivalent). Like whisper-cli it is one process per recording, which loads the model and exits with it. The confidence is the mean probability of its tokens.
- **Not in the browser.** The same model also runs in a page (WebAssembly), but it is a 640 MB download per device, it crashed the tab on an iPhone while loading, and it made more mistakes in English than on the box. Transcribing on the box costs the device nothing.

## The service

Two calls, in [voice-v1](../../contracts/voice-v1/README.md): `GET /v1` says whether it is ready, which recognizer would take a recording now and where, and the
language and vocabulary for a client that recognizes by itself; `POST /v1/transcriptions` takes the WAV and gives `{ text, confidence }`. An empty text is what
nobody said. A failure has a code and fixed words, never those of the recording.

What it guarantees:

- **Silence is not speech.** Whisper does not answer "nothing" to a silent recording: with the real model (small) a second of silence came back as the word
  `you`, a little noise as `[MÚSICA DE FUNDO]`, `(water running)` or a row of letters. A recording whose loudest 100 ms has an RMS below 120 (of 32768; speech is
  some 500 to 3000) never reaches a recognizer, and a transcript that is only a note about a sound is no words.
- **One line of text.** Invisible characters are removed, whitespace collapsed, and it is cut at 4000 characters.
- **Nothing is kept.** The audio lives in a private temporary folder while the recognizer runs. The log says that a recording failed and why, never its words.
- **Few at a time.** Two recordings at once; the next waits a moment and is then told that the recognizer is busy.

Whisper is called through one function (`stt.transcribe`), with `-l` from `voice.language` (`-l auto` for detection: the default of `whisper-cli` is English), the multilingual model, `-t` (half the CPUs, at most 8, on the CPU), and `--prompt` only when a vocabulary is set.

A tap on Speak answers at once: the recording bar opens with *Opening the microphone…* (Discard works already) and turns into the
recording, red dot and clock, when the microphone is really heard. An iPhone can take up to a second to open it.

## Troubleshooting

Each start of Speak and each failure of the microphone or the recognition is also one line of `<workspace>/.local/state/swarmbox/voice-client.log`
(`voice.js` posts it to `/api/voice/event`): the event (`start`, `mic_ask`, `mic_error`, `mic_silent`, `mic_check`, `speech_error`, `no_engine`,
`upload_error`), the engine, the error's name, what the browser's Permissions API said (`permission=`), whether it was an iPhone's Home
Screen app (`app=yes`), how long a start of the box's way took (`mic_ms=` until the system gave the microphone, `audio_ms=` for the
page's audio after it), whether the box had answered `/voice/v1` yet (`health=`), and the device (`ua=`). Never the words or the audio.
When Speak failed on a phone, read the last lines there. It moves to `voice-client.log.1` at 256 KB.

What you see in the Web Studio, why, and what to do. The Studio says each of these in its own language (Settings › Box › Language), and a screen reader hears them, with *Listening*, *Transcribing* and *Sent*.

| What you see | Why | What to do |
|---|---|---|
| Settings › Voice says *Active now: On this device* (or the browser's service) where you expected the box | the browser's choice is not the box (Settings › Voice › This browser), or Automatic prefers this device because the box answers with Whisper on the CPU (Whisper chosen without a GPU, or Parakeet not downloaded yet or short of memory), or the box does not answer: the addon is not installed, the page is cached from an older box, or the voice service is down | choose **On the box** in Settings › Voice › This browser; otherwise `swarmbox addon install voice`; `swarmbox config get voice.web`; reload the page after `swarmbox reset`; `swarmbox-voice --self-test` in a tab; `curl -s http://127.0.0.1:7681/voice/health` should answer `{"ok": true, ...}` |
| "The microphone needs a secure page: open the Studio with https:// or on localhost." | the page was opened over plain `http` on an address that is not `localhost` (for example the IP of the box on your network, or a tunnel without https): such a page has no microphone at all | open `http://localhost:7681` (`swarmbox url`), or reach the box through the https address of `swarmbox remote setup` |
| "Microphone access is blocked: allow it for this site…" | the browser was told no, or the permission is blocked for this site (also what the browser's own speech recognition says when it is refused) | allow the microphone for this address in the site settings of the browser (the lock icon), reload, tap Speak again |
| "Microphone access is blocked…" in an iPhone's Home Screen app ("The iPhone refused the microphone to this app…") | the app was told no; iOS keeps that refusal until the app is opened again, and keeps no Allow of its own for long | close the app (swipe it up), open it, tap Speak and **Allow**; if it does not ask, set Microphone to Ask or Allow in Settings › Apps › Safari |
| "To speak, this app needs the microphone. The iPhone will ask now…" with two buttons | the first Speak of an iPhone's Home Screen app (or the first after a refusal): the question says what the system's prompt is before it comes | **Allow the microphone**, then Allow in the system's prompt; recording starts at once. Asked once per app; a microphone already granted is not asked |
| "The microphone sent no sound at all…" | the stream came but every sample was silence: another app holds the microphone, or the iPhone's Home Screen app gave a dead stream (it does at times until it is opened again). Nothing was sent | close the other app, or close the Home Screen app and open it again; Settings › Voice › Microphone › Test shows the level |
| "The box has not answered about the voice yet…" | Speak was tapped right after the page opened and the box had not answered `/voice/v1` within 4 s (a slow tunnel) | tap Speak again in a few seconds |
| "In the iPhone's Home Screen app the browser's speech recognition does not work…" | the app's browser recognition starts and hears nothing (WebKit bugs 321436, 225298), so there Speak only uses the box's recognizer, and it does not answer | install the voice addon, or open the Studio in Safari |
| "No microphone found…" / "The microphone is in use by another app…" | no input device, or another program holds it | plug one in, or close the program that uses it, then tap Speak again |
| "This browser cannot record audio…" | no `getUserMedia` or Web Audio in this browser | use a current Chrome, Edge, Safari or Firefox |
| "Speech recognition needs the internet…" | the way is the browser's service, which sends the audio to the browser maker and failed to reach it | check the connection; or choose **On this device** (Chrome, Edge 139+) or install the voice addon |
| "This browser recognizes speech only through its own service… Use it?" with two buttons | Automatic found no recognizer on the box and nothing on this device: the only way left sends the audio out | **Use the browser's service** (asked once in this browser; revoke it in Settings › Voice) or **Not now** and type |
| "Downloading speech recognition for pt-BR to this device…" | the browser is fetching its language pack (once) | wait for "…is ready on this device"; meanwhile Speak goes another way |
| "Speech recognition on this device is not working right now…" | the browser has no working on-device model for the language after all | tap Speak again (Automatic goes another way), or choose another way in Settings › Voice |
| "This browser cannot turn speech into text and the box has no speech recognizer…" | no voice addon on the box, no recognition in this browser (Firefox) | type the request, use Chrome, Edge or Safari, or install the addon |
| "Still sending the last recording: wait a moment." | Speak was tapped while the previous recording was on its way | wait for *Sent* (or its error), then tap Speak |
| "Stopped at 60 s, sending." | a recording stops by itself at one minute and is sent as it is | say the rest in a second recording |
| "The recording could not reach the box…" / "The box took too long to answer…" | the connection dropped while the audio was being sent, or no answer came within about three minutes | check the connection (the tunnel) and say it again |
| "Nothing heard." | Whisper found no speech: silence, noise, or you tapped Send too soon | speak a little longer and closer; nothing was sent |
| "The speech recognizer is not installed…" / "The speech model is missing…" | `whisper-cli` or the model file is not in the install | `swarmbox addon repair`; `swarmbox voice model list` shows which models are there, `swarmbox voice model fetch small` gets one |
| "The GPU speech recognizer is not installed…" | `voice.stt.device` is `gpu` and the GPU part is missing | `swarmbox voice gpu install` (or `swarmbox voice gpu status` to see why); `voice.stt.device` `auto` uses the CPU meanwhile |
| "The speech recognizer is busy…" / "…took too long…" / "…failed…" / "The recording is too long…" | a burst of recordings, a big model on a slow machine, or more than 8 MiB of audio | wait and try again; a smaller `voice.stt.model` (`parakeet-v3`, or Whisper `base`, `small`); say less in one go |
| the text came out in the wrong language, or as symbols | `voice.language` is `auto` and the phrase is short | Settings › Voice › Spoken language `pt` (a code, not `pt-br`) |
| *Sent*, but nothing happens | the words went to the Sysop, which decides what to do with them | open its panel (`Alt+S`), and see [sysop.md](sysop.md) |

The audio is not kept and the words are not logged. What the Sysop heard is in its conversation, as you would have typed it.

## Security notes

- **Audio goes in, text comes out**, to who asked. The service has no other call, runs no command that was said and reads no session.
- It has no port: from outside it is reached through the [gateway](gateway.md), which refuses a page of another origin and asks a device for `talk`.
- A recording is at most 8 MiB and must come whole within five minutes; a client that holds a request open takes no place at the recognizer.

