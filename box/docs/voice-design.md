# Voice control (design)

Status: **implemented, as an input only.** `voice` hears and publishes; it does not plan, show, confirm or execute. The part that acts is the `sysop`. How to use it is in [voice.md](voice.md); the split and the bus are in [addons-design.md](addons-design.md).

An earlier design had `voice` hear, plan, show a plan in a panel and execute it, with pluggable planners. That design was dropped: its planning, risk rules, panel and executor moved to the sysop ([sysop.md](sysop.md)), and its tests moved with them. The reasons are in "Why an input only" of addons-design.md; an earlier copy of this file is in the git history (the commit `ca2faca` and before).

## Purpose

Let you give a goal to the box by voice, from a phone or a browser, without typing into a web terminal. The goal is a line of text; what to do with it is the business of whoever listens to it.

## What it is

```
browser (microphone) --audio--> web terminal port --> voice service (Whisper) --text--> bus topic (voice.topic) ...
```

- **The `voice` addon.** Installed on demand (`swarmbox addon install voice`), inside the box. It holds `whisper.cpp` (built at install for the CPU), one multilingual Whisper model and a small service; on a box with an NVIDIA GPU, also a CUDA build of whisper.cpp from Nix and its model ([voice.md](voice.md), "The GPU"). Nothing is in the image, no nested Podman and no login are needed.
- **The microphone.** Part of the Web Studio, not of the addon (until version 2.3 the addon added its own page files to the ttyd page): `getUserMedia`, tap Speak, then Send or discard, under the goal input of the sysop panel. `getUserMedia` works on `localhost` and through the Cloudflare tunnel, since both are secure contexts. The Studio records and sends
  the audio; it shows only a short note (sent, nothing heard, nobody is listening, busy, error). No transcript, no plan, no confirmation: nothing on the voice path can make the box do anything.
- **Without Whisper: the browser's own recognition.** Whisper is one of three ways to make the words, chosen per browser and kept in the browser (`public/app/speech.js`), never in the box: two browsers on one box differ in what they can do and in what their user agreed to. The others are the Web Speech API on the device (`processLocally`: no audio leaves it; Chrome and Edge 139+, with a language pack the browser downloads once) and the browser's service (the audio goes to the browser maker; only after a yes asked once in the conversation). Automatic order: Whisper on a GPU, the device, Whisper on the CPU, the service. A hosted box on a small shared CPU (2 vCPUs throttled to about 5% after a minute of load) should not run Whisper at all: the device way costs the box nothing. The words of the browser's recognition are its own, shown live to the person speaking, and go to the Sysop as a `voice` goal through `/api/sysop/goal`, as a typed goal does; `/voice/health` passes `runs_on`, `language` and `vocabulary` so the page chooses and listens like Whisper would.
- **The audio entry.** The box publishes one port, the web terminal's, so `swarmbox-voice front` listens on it and starts the Web Studio and the service behind it. Under `/voice/` it has a **fixed table of two routes**: `GET /voice/health` and `POST /voice/audio`. Any other path
  under `/voice/` is a 404 from the front and never reaches the service; anything else is piped to the Web Studio unchanged, websockets included. The answers are filtered, so only a few booleans and short fixed strings come back. Details and limits are in [voice.md](voice.md).
- **Whisper, or Parakeet.** The recognizer is Whisper, or Parakeet when `voice.stt.model` is `parakeet-v3` (CPU only, its own language detection, no vocabulary: [voice.md](voice.md), "Parakeet"), called through one function (`stt.transcribe`). Settings: `voice.stt.model` (`auto` by default: `large-v3-turbo-q5_0` on the GPU, `small` on the CPU; multilingual only, never `.en`; or `parakeet-v3`), `voice.stt.device` (`auto`, `gpu` or `cpu`: the GPU is used only when it has the memory free, else the CPU), `voice.language` (`auto` or a code such as `pt`; `auto` is passed as `-l auto`, because `whisper-cli` assumes English
  without `-l`) and `voice.stt.vocabulary` (optional words given as the prompt). A recording that is quiet (no speech) is not given to Whisper, and a transcript of notes only (`[BLANK_AUDIO]`) is dropped, because Whisper turns silence into words and each would become a goal.
- **The publication.** The service publishes `{"text": ...}` with `source` `voice` on the topic of `voice.topic` (default `goal`), speaking the socket of the bus directly. `pub` says how many received it: none is "nobody is listening" in the Studio, and a subscriber that is behind is "busy". `swarmbox-voice say TEXT`
  publishes the same goal without a microphone.

## What it does not do

- It does not plan, rate risk, show a plan, ask for a confirmation or type into a tab: it has no code that types into a tab and no call on the tabs. A goal is a request, not a command; the sysop reads it as text and decides.
- It does not know who listens. The only link with any other addon is the topic name in the settings: the sysop hears voice when `sysop.topic` equals `voice.topic`. Any other subscriber of the topic gets the goal too, and without one the Studio says so.
- It does not keep the audio (a private temporary folder while Whisper runs) or log the transcript, and it never sends the transcript back to the browser.
- It does not read screens, so it has no use for the secrets filter (that one belongs to `swarmbox-tabs`).

## Security

- Only audio crosses the tunnel, and what it can cause is a goal on a topic. The route table is fixed, the `Origin` of a `/voice/` request must name its `Host`, a POST needs the WAV content type, the body is limited, and the service behind the front listens on loopback and checks its own `Host` and `Origin`.
- The risk of what a goal leads to is rated by the sysop, from the action and not from the text of the goal, and a high risk waits for you in a session that is yours. Anyone who can already open the terminal can type any command, so the path adds no way to run things.
- `voice.web` at `0` removes the front: the web port then goes straight to the Web Studio.

## Configuration

`voice.language`, `voice.stt.model`, `voice.stt.device`, `voice.stt.vocabulary`, `voice.web` and `voice.topic`, with their defaults and variables, in [voice.md](voice.md) and in section 9 of [design.md](design.md). They reach the box as `SWARMBOX_VOICE_*` only when they differ from the default.

## Tests

Unit tests of the config, the service and the front, the front in front of the Web Studio with a fake `hc` (`tests/fast/test_voice_*.py`, `tests/fast/test_addon_voice.py`). In version 1 an end-to-end run in Podman played speech made with espeak-ng into the microphone of a headless Chromium and followed
the goal through the real bus and sysop to a real Claude Code in the active tab (see "Version 1" in addons-design.md for what it proved and found); that harness drove tmux and ttyd and was removed in version 2.3.

## Open questions

- How Whisper hears your own speech, with its English terms inside Portuguese: the benchmark of voice.md had people reading Portuguese (FLEURS) and synthetic commands, not real spoken commands. The latency was answered by the GPU (under a second) and 8 CPU threads (3.7 s with `small`).
- A host command that records the microphone of the host terminal (`swarmbox listen`): a terminal tab has no microphone in the box. Not built.
- Whether the Studio should show a preview of the text next to the button. Decided no: the transcript is not shown anywhere, and nothing of it crosses the tunnel.
