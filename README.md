<div align="center">

<a href="https://swarmbox.dev">
  <img src="site/favicon.svg" alt="SwarmBox" width="64" height="64">
</a>

# SwarmBox

**The agentic box for coding swarms.**

*A meta-harness where your coding agents have everything they need to build, test and run freely —<br>with a built-in Sysop agent that helps you supervise the swarm, from your desk or your phone.*

<p>
  <a href="https://swarmbox.dev"><img src="https://img.shields.io/badge/site-swarmbox.dev-8839ef?labelColor=181825&style=flat-square" alt="swarmbox.dev"></a>
  <a href="https://github.com/feroult/swarmbox/releases/latest"><img src="https://img.shields.io/github/v/release/feroult/swarmbox?color=cba6f7&labelColor=181825&style=flat-square" alt="Latest release"></a>
  <a href="#security"><img src="https://img.shields.io/badge/Podman-4.3%2B%20rootless-7c3aed?labelColor=181825&style=flat-square" alt="Podman 4.3+ rootless"></a>
  <a href="#security"><img src="https://img.shields.io/badge/telemetry-zero-4ade80?labelColor=181825&style=flat-square" alt="Zero telemetry"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-94e2d5?labelColor=181825&style=flat-square" alt="Apache-2.0"></a>
</p>

<p>
  <a href="https://swarmbox.dev">Website</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#worktrees">Worktrees</a> ·
  <a href="#sysop--web-studio">Sysop</a> ·
  <a href="#mobile--remote-access">Mobile</a> ·
  <a href="#agents--addons">Addons</a> ·
  <a href="#everyday-commands">Commands</a> ·
  <a href="#security">Security</a> ·
  <a href="#documentation">Docs</a>
</p>

<br>

<img src="box/docs/img/swarmbox-demo.svg" alt="SwarmBox — pixel-art AI coding agents entering a persistent Podman box disorganized and syncing into organized multi-repo worktree slots" width="880">

</div>

<br>

**Claude Code** (`claude`), **Codex** (`codex`), **OpenCode** (`opencode`), **Antigravity** (`agy`), **Grok** (`grok`), and **GitHub Copilot** (`copilot`), ready in one persistent rootless container (`~/swarmbox`) with `sudo`. Your computer stays clean.

| Built in | What it gives your agents |
| :--- | :--- |
| **Nested Podman** | Agents spin up containers, databases, and test services inside the box ([docs/nested-podman.md](box/docs/nested-podman.md)). |
| **Nix stacks** | Each repo brings its own pinned toolchain — Go, Node, Python, Flutter ([docs/stacks.md](box/docs/stacks.md)). |
| **Headless Chromium** | Built-in browser so agents inspect and test real UIs. |
| **Previews** | Open any dev server from your desk or phone, with zero exposed ports ([docs/previews.md](box/docs/previews.md)). |

---

## Quick start

Linux, macOS, or Windows with WSL2 — requires **Podman 4.3+**.

```bash
curl -fsSL https://github.com/feroult/swarmbox/releases/latest/download/install.sh | sh -s -- --default claude
```

The installer verifies the checksum, pulls the image, and **starts the box automatically** (short URL: `swarmbox.dev/install.sh`).

- **Web Studio:** open `http://127.0.0.1:7681` right away (or run `swarmbox url` anytime).
- **Terminal Cockpit:** run `swarmbox` (shortcut `sx`) to attach in your terminal — both the Web Studio and the 24-bit Terminal Cockpit share the same live `herdr-core` sessions, with zero CDN dependencies.
- **Other agents & keys:** `--default` picks the agent the box starts first — pass `--default codex`, `--default opencode`, `--default antigravity`, `--default grok`, or `--default copilot` instead, add more any time from **Settings › Agents** or `swarmbox addon install NAME`, or forward a host key with `swarmbox env add ANTHROPIC_API_KEY && swarmbox reset`.

**Don't want to run it yourself?** [SwarmBox Cloud](https://swarmbox.cloud/?ref=github-readme), the hosted service, is in private beta — join the waitlist.

---

## Worktrees

**Many agents, one project.** Each agent gets its own copy of the code (`sb/wt-*`) automatically on branch collision, so you can put several on the same repo at once:

- **Side by side** — agents group by repository and run in parallel without stepping on each other.
- **Nothing overwritten** — every agent keeps its own worktree until you are ready, and idle sessions park at zero RAM.
- **One-click merge** — **Commit & merge into main** from the Studio, and when work clashes, let an agent sort it out.
- **Recap & cleanup** — `swarmbox worktree recap` tells what changed in each worktree since you last looked; `swarmbox worktree cleanup` lists the merged or idle ones and removes them only with `--yes` ([docs/worktrees-design.md](box/docs/worktrees-design.md)).

---

## Sysop & Web Studio

**An agent that operates the box with you.** Ask what is going on, or hand it a goal — the optional `sysop` operator tracks your tabs, routes tasks across agents, parks idle sessions, and asks before anything risky with one-tap **Allow / Cancel** approval cards.

The **Web Studio** around it ([docs/web-terminal.md](box/docs/web-terminal.md)):

- **Studio toolbar** at the bottom left — **Usage** (tokens and list-price cost per worktree, agent and model, [docs/usage.md](box/docs/usage.md)), **Previews** (the servers of the box, [docs/previews.md](box/docs/previews.md)) and **Settings** (themes, agents, Sysop, voice, stacks, packages, local models).
- **Command palette** (`Ctrl/Cmd+K` or `Alt+K`) for every action and tab, and a short **first-run tour** you can replay from it.
- **Stuck detector** — a `STUCK?` badge on an agent that says it is working but has shown no progress for 10 minutes; it only points, never acts ([docs/stuck-detector.md](box/docs/stuck-detector.md)).
- Eight themes (five dark, three light), shared with the Terminal Cockpit ([docs/theme.md](box/docs/theme.md)), in English and Brazilian Portuguese.

<br>

<p align="center">
  <img src="box/docs/img/swarmbox-web-desktop.webp" alt="SwarmBox Web Studio (Catppuccin Mocha) with multi-repo agent grouping, Git worktrees, live status cards, and docked Sysop" width="880">
</p>

---

## Mobile & remote access

**The swarm in your pocket.** Step away and stay in charge: dictate with local offline `whisper.cpp` voice (`voice`), check on your agents, and approve with a tap — reached over HTTPS using **Cloudflare Tunnel + Access** (free Zero Trust email code) with zero open ports.

```bash
swarmbox remote setup web.example.com --email you@example.com
swarmbox url
```

`cloudflared` runs in a separate container on your host, keeping tunnel secrets out of the box and exposing zero host ports ([docs/cloudflare.md](box/docs/cloudflare.md)). Servers inside the box are reached through the same web port at `<N>.<domain>` or a name like `app.<domain>` ([docs/previews.md](box/docs/previews.md)). Mobile web works in your phone's browser today; a native app built around the Sysop is next.

<br>

<p align="center">
  <img src="box/docs/img/swarmbox-mobile.webp" alt="SwarmBox Mobile Web Studio (Catppuccin Mocha) showing offline voice dictation, Sysop approval cards, and one-tap Allow" width="340">
</p>

---

## Agents & addons

Addons install on demand inside `~/swarmbox` (from **Settings** in the Web Studio or via CLI), persist across resets, and follow image updates automatically:

```bash
swarmbox addon list
swarmbox addon install sysop          # autonomous operator, auto tab naming, approval cards
swarmbox addon install voice          # local whisper.cpp speech-to-text (NVIDIA GPU or CPU)
swarmbox addon install local-models   # local GGUF models via llama.cpp (OpenAI-compatible API)
```

Available addons: **`claude`**, **`codex`**, **`opencode`**, **`antigravity`** (`agy`), **`grok`**, **`copilot`**, **`sysop`**, **`voice`**, **`local-models`**. A project's own toolchain comes from its [stack](box/docs/stacks.md); a program for the whole box (`gcloud`, `gh`, `kubectl`, any nixpkgs package) is a [package](box/docs/stacks.md#programs-for-the-whole-box), in **Settings › Packages** or with `swarmbox-stack global add`.

---

## Everyday commands

```bash
swarmbox                              # attach to the box in the Terminal Cockpit (shortcut: sx)
swarmbox --plain                      # plain bash shell without multiplexer
swarmbox url                          # show local and remote Web Studio URLs
swarmbox doctor                       # pass / warn / fail check of the host and the box, with fixes
swarmbox config list                  # show settings and their sources
swarmbox env add NAME                 # forward a host env var into the box
swarmbox addon list                   # list available and installed addons
swarmbox update                       # pull the latest image and refresh the CLI
swarmbox reset                        # recreate the box (keeps ~/swarmbox)
swarmbox stop                         # stop the box without deleting anything
```

---

## Security

Runs on your machine. Nothing phones home.

SwarmBox runs in a rootless Podman container, which **shares the kernel** with your host and is not a VM boundary. It confines agent mistakes to `~/swarmbox`, keeps host Podman sockets and Cloudflare credentials outside the box, binds the web gateway to `127.0.0.1`, and sends zero telemetry. For untrusted code, run SwarmBox inside a dedicated VM or on a dedicated machine; WSL2 distros share one kernel, so a second distro isolates nothing ([security model](box/docs/design.md#12-security-model)). See [SECURITY.md](SECURITY.md).

---

## Documentation

Full guides live in `box/docs/`:

- **Studio & workflows:** [Web Studio](box/docs/web-terminal.md) · [Worktrees](box/docs/worktrees-design.md) · [Pinned sessions](box/docs/pins-design.md) · [Stuck detector](box/docs/stuck-detector.md) · [Theme](box/docs/theme.md)
- **Operators & addons:** [Sysop](box/docs/sysop.md) · [Voice](box/docs/voice.md) · [Local models](box/docs/local-models.md) · [MCP servers](box/docs/mcp.md) · [Addons](box/docs/addons.md)
- **Infrastructure:** [Architecture](box/docs/design.md) · [Remote access](box/docs/cloudflare.md) · [Previews](box/docs/previews.md) · [Usage](box/docs/usage.md) · [Shared browser](box/docs/browser.md) · [Power](box/docs/power.md) · [Nested Podman](box/docs/nested-podman.md) · [GPU](box/docs/gpu.md) · [KVM](box/docs/kvm.md) · [Stacks](box/docs/stacks.md) · [Uninstall](box/docs/uninstall.md)

<div align="center">

<br>

[swarmbox.dev](https://swarmbox.dev) · [Changelog](box/CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Code of conduct](CODE_OF_CONDUCT.md) · [Third-party notices](box/THIRD_PARTY_NOTICES.md) · [Apache-2.0](LICENSE)

</div>
