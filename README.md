<div align="center">

<a href="https://swarmbox.dev"><img src="box/docs/img/swarmbox-banner.webp" alt="SwarmBox. Build faster. Babysit none. Claude Code, Codex, GitHub Copilot, OpenCode, Grok, Antigravity and more, in one box" width="100%"></a>

# SwarmBox

**Run all your coding agents at once, on a machine of their own.<br>From your desk or your phone.**

<p>
  <a href="https://github.com/feroult/swarmbox/releases/latest"><img src="https://img.shields.io/github/v/release/feroult/swarmbox?color=cba6f7&labelColor=181825&style=flat-square" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-8839ef?labelColor=181825&style=flat-square" alt="Apache-2.0"></a>
  <a href="#security"><img src="https://img.shields.io/badge/Podman-rootless-7c3aed?labelColor=181825&style=flat-square" alt="Rootless Podman"></a>
  <a href="#security"><img src="https://img.shields.io/badge/telemetry-none-4ade80?labelColor=181825&style=flat-square" alt="No telemetry"></a>
</p>

<p>
  <a href="#quick-start">Quick start</a> ·
  <a href="#all-an-agent-needs-to-work">The box</a> ·
  <a href="#many-agents-one-project">Worktrees</a> ·
  <a href="#one-agent-to-run-the-rest">Sysop</a> ·
  <a href="#the-swarm-in-your-pocket">Mobile</a> ·
  <a href="#security">Security</a> ·
  <a href="#documentation">Docs</a>
</p>

</div>

Coding agents need freedom to work, but every permission prompt makes you the bottleneck. SwarmBox gives them a whole Linux machine in a
rootless container, apart from yours, so you can let them run. And it gives you one place to see them all: drive any of them yourself, or
let one agent run the rest.

<p align="center">
  <a href="https://swarmbox.dev/#tour"><img src="box/docs/img/swarmbox-tour.webp" alt="Watch the 55-second tour on swarmbox.dev: six coding agents at work at the same time" width="880"></a>
</p>

## Quick start

You need Linux, macOS, or Windows with WSL2, and **Podman 4.3+**.

```bash
curl -fsSL https://github.com/feroult/swarmbox/releases/latest/download/install.sh | sh -s -- --default claude
```

The installer checks the download, pulls the image and starts the box. Then open it either way; both show the same live sessions:

- **In the browser:** the Web Studio, at `http://127.0.0.1:7681` (`swarmbox url` prints the address).
- **In your terminal:** run `swarmbox`, or `sx` for short.

Sign in to your agent with your own account, or pass a key from your machine: `swarmbox env add ANTHROPIC_API_KEY && swarmbox reset`.

Rather not run it yourself? [SwarmBox Cloud](https://swarmbox.cloud/?ref=github-readme) hosts it for you. It is in private beta.

## All an agent needs to work

Bring the agents you already use, and run as many of each as you need. Your computer stays clean.

| Agent | `--default` | Command in the box |
| :--- | :--- | :--- |
| Claude Code | `claude` | `claude` |
| Codex | `codex` | `codex` |
| GitHub Copilot | `copilot` | `copilot` |
| OpenCode | `opencode` | `opencode` |
| Grok | `grok` | `grok` |
| Antigravity | `antigravity` | `agy` |

`--default` picks the first one. Add the others in **Settings › Agents**, or with `swarmbox addon install NAME`.

They start in auto-approve mode, with `sudo`, and share one box that keeps its files between restarts. In it they have:

- **Containers of their own.** They start databases and test services with [nested Podman](box/docs/nested-podman.md), and never touch yours.
- **The right versions for each repo.** A [Nix stack](box/docs/stacks.md) pins Go, Node, Python, Flutter or anything else in nixpkgs, and is committed with the code.
- **A real browser.** Agents test their work in [Chromium](box/docs/browser.md), and you can watch it live or take over to sign in.
- **Previews.** Open the app they are building [from your desk or your phone](box/docs/previews.md), with no port to publish.

## Many agents, one project

Put several agents on the same repository. When a second one starts there, SwarmBox offers it a Git worktree of its own, so they do not
overwrite each other.

- **Merge in one click.** SwarmBox tries the merge in memory first. If it conflicts, `main` is left alone and the agent that wrote the code resolves it.
- **Know what changed.** `swarmbox worktree recap` tells what happened in each worktree since you last looked.
- **Clean up without fear.** `swarmbox worktree cleanup` lists the merged and idle ones, and removes nothing until you add `--yes`.

[How worktrees work →](box/docs/worktrees-design.md)

## One agent to run the rest

Give the **Sysop** a goal in plain words. It opens agents, gives them work, reads their screens and tells you how it went. You can also ask
it what is going on, or have it check on something every 10 minutes.

<p align="center">
  <img src="box/docs/img/swarmbox-web-desktop.webp" alt="The Web Studio: six agents in two repositories on the left, Claude Code's terminal in the middle, and the Sysop working on one goal on the right" width="880">
</p>

```bash
swarmbox addon install sysop
```

It thinks with Claude Code or Antigravity, on your own account. By default it does what you ask without stopping; [choose a stricter
level](box/docs/sysop.md#autonomy) and it waits for your **Allow** before risky actions.

Prefer to drive? Every agent is a real terminal in the [Web Studio](box/docs/web-terminal.md), one click away. The Studio also shows:

- **Who needs you.** The [Inbox](box/docs/sidebar-order.md) gathers the agents that wait for you, and quiet ones shrink out of the way.
- **Who is stuck.** An agent that says it is working but has not moved for 10 minutes [gets a flag](box/docs/stuck-detector.md).
- **What you asked.** Your [last prompt](box/docs/last-prompt.md) stays above each agent's terminal.
- **What it costs.** [Tokens and list prices](box/docs/usage.md) by worktree, agent and model.

## The swarm in your pocket

The same sessions open in your phone's browser. Ask how everyone is doing, by text or by voice, and answer the agent that needs you.

<p align="center">
  <img src="box/docs/img/swarmbox-mobile.webp" alt="The Sysop on a phone, asked by voice how everyone is doing: five of six are done, and nothing needs you" width="300">
</p>

```bash
swarmbox remote setup web.example.com --email you@example.com
```

You reach the box over HTTPS, through Cloudflare Tunnel, with a code sent to your e-mail. No port is opened, and the tunnel's keys stay out
of the box. You need a domain on Cloudflare; the free plan is enough. [Set up remote access →](box/docs/cloudflare.md)

To turn speech into text on your own machine, add the [voice addon](box/docs/voice.md): `swarmbox addon install voice`.

A native app, built around the Sysop, is next.

## Everyday commands

```bash
swarmbox                      # open the box in your terminal (or: sx)
swarmbox url                  # the Web Studio's addresses, local and remote
swarmbox doctor               # check the host and the box, with a fix for each problem
swarmbox addon list           # agents, sysop, voice and local models
swarmbox config list          # the settings, and where each one comes from
swarmbox env add NAME         # pass a variable of yours into the box
swarmbox update               # get the latest version, then run: swarmbox reset
swarmbox reset                # recreate the box; ~/swarmbox is kept
swarmbox stop                 # stop the box
```

## Security

The box limits what a mistake can reach. Agents see one folder of your computer, `~/swarmbox`, and not your other files or your Podman
socket. The Web Studio listens only on `127.0.0.1`, and SwarmBox sends no telemetry.

Know its limits too:

- It is a container, not a virtual machine: it **shares the kernel** with your computer. For code you do not trust, use a dedicated VM or machine. A second WSL2 distro does not help, since they all share one kernel.
- Agents can change or delete anything in `~/swarmbox`, and read any key you put there. Push your work, and give them keys you can revoke.

Read the [security model](box/docs/design.md#12-security-model), or [report a vulnerability](SECURITY.md).

## Documentation

- **Everyday work:** [Web Studio](box/docs/web-terminal.md) · [Worktrees](box/docs/worktrees-design.md) · [Agent list](box/docs/sidebar-order.md) · [Usage](box/docs/usage.md) · [Themes](box/docs/theme.md) · [Terminal Cockpit](box/docs/cockpit.md)
- **Reach and extend:** [Remote access](box/docs/cloudflare.md) · [Previews](box/docs/previews.md) · [Browser](box/docs/browser.md) · [Stacks and packages](box/docs/stacks.md) · [MCP servers](box/docs/mcp.md) · [Addons](box/docs/addons.md)
- **Addons:** [Sysop](box/docs/sysop.md) · [Voice](box/docs/voice.md) · [Local models](box/docs/local-models.md)
- **Under the hood:** [Architecture](box/docs/design.md) · [Nested Podman](box/docs/nested-podman.md) · [GPU](box/docs/gpu.md) · [KVM](box/docs/kvm.md) · [Power](box/docs/power.md) · [Uninstall](box/docs/uninstall.md)

The [full index](box/docs/README.md) has every page. To work on SwarmBox, start with [CONTRIBUTING.md](CONTRIBUTING.md).

<div align="center">

<br>

[swarmbox.dev](https://swarmbox.dev) · [Changelog](box/CHANGELOG.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Code of conduct](CODE_OF_CONDUCT.md) · [Third-party notices](box/THIRD_PARTY_NOTICES.md) · [Apache-2.0](LICENSE)

</div>
