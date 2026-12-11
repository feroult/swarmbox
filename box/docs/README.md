# SwarmBox documentation

How to install and start is in the [README](../../README.md); how to work on SwarmBox is in [CONTRIBUTING.md](../../CONTRIBUTING.md).
The pages below describe the box as it is. A page marked **design** also records why it was built that way, and a few are proposals,
as their status line says.

## Start here

- [design.md](design.md): the current architecture, written from the code: the box, paths, commands, startup and the open questions.
- [uninstall.md](uninstall.md): removing SwarmBox from a machine, step by step.

## Using the box

- [web-terminal.md](web-terminal.md): the Web Studio, the browser terminal of the box, and how it talks to the terminal daemon.
- [mux-architecture.md](mux-architecture.md): herdr-core, the one terminal multiplexer that the Studio, the Cockpit and the sysop share.
- [herdr-cockpit-design.md](herdr-cockpit-design.md): design of the Terminal Cockpit, the native terminal client of herdr-core.
- [cloudflare.md](cloudflare.md): remote access with `swarmbox remote` (Cloudflare Tunnel and Access, e-mail one-time code).
- [previews.md](previews.md): sharing a dev server of the box at its own address through the web port.
- [browser.md](browser.md): the shared headless Chromium (`swarmbox-browser`), started at its first use and stopped when idle.
- [stacks.md](stacks.md): each project brings its own programs with a Nix stack (`swarmbox-stack`).
- [usage.md](usage.md): what the agents spent, per worktree, agent, model or session (`swarmbox-usage`).
- [stuck-detector.md](stuck-detector.md): how the box points at an agent that says it works but does not move.
- [sidebar-order.md](sidebar-order.md): the agent list in the user's order: moving, folding, what waits on you, the last answer.
- [last-prompt.md](last-prompt.md): the bar above an agent's terminal with the last prompt sent to it, and the way back to it in the history.
- [theme.md](theme.md): the purple glow outside the Studio, the Studio's themes, and terminal themes in [theme/](theme/).

## Addons

- [sysop.md](sysop.md): the sysop, the agent that operates the box from a goal in plain words.
- [voice.md](voice.md): voice input with Whisper, published on the bus.
- [local-models.md](local-models.md): a language model served in the box, on its GPU when it has one.

## The machine under the box

- [nested-podman.md](nested-podman.md): containers inside the box, and what the box is created with for them.
- [gpu.md](gpu.md): the host's NVIDIA GPU in the box and in its containers.
- [kvm.md](kvm.md): the host's `/dev/kvm` in the box, for the Android emulator.
- [microvm.md](microvm.md): what is known about stronger isolation with a microVM.
- [security-review.md](security-review.md): the first written review of the host helper (not an audit).
- [debian-packages.tsv](debian-packages.tsv): every Debian package of the image, with its version, licenses and source.

## Releasing

- [release-checklist.md](release-checklist.md): what a release checks, by `dev/release.sh` and by hand.

## Design records

- [addons-design.md](addons-design.md): the addon model and the bus.
- [agents-design.md](agents-design.md): the agent registry, the one place that says what an agent is.
- [pins-design.md](pins-design.md): pinned sessions that survive a restart, and automatic tab names.
- [worktrees-design.md](worktrees-design.md): one git worktree per agent.
- [stacks-design.md](stacks-design.md): the design of stacks, a reproducible environment per project.
- [local-models-design.md](local-models-design.md): the design of the local-models addon.
- [voice-design.md](voice-design.md): voice as an input only.
- [sysop-brain-design.md](sysop-brain-design.md): the sysop's brain, its isolation and streaming.
- [sysop-resident-brain-design.md](sysop-resident-brain-design.md): one resident brain process across goals.
- [sysop-automations-design.md](sysop-automations-design.md): the sysop's time, triggers, memory and channel to you.
- [sysop-first-design.md](sysop-first-design.md): the app talks to the sysop, and the sysop sums up each tab.
- [sysop-framework-and-event-design.md](sysop-framework-and-event-design.md): a proposed framework and event model for the sysop (in Portuguese).
- [sysop-sessions-design.md](sysop-sessions-design.md): a proposal for multiple parallel sysop sessions with optional project scope (in Portuguese).
- [warden-design.md](warden-design.md): restart and rebuild from inside the box, through the warden.
- [ci-security-design.md](ci-security-design.md): a proposal for security in CI and around releases.
- [positioning.md](positioning.md): SwarmBox among similar projects, a dated snapshot.

## Records, not documentation

- [spikes/](spikes/README.md): the proofs of concept behind the addon design, as they ran then.
- [history/](history/README.md): how SwarmBox 2.0 was built: the decision log, the build plan and reports, the test suite review. They
  describe an earlier design and may contradict the code.
