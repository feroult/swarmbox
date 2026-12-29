# SwarmBox architecture

This is the current design of SwarmBox, written from the code. The first public version is `0.1.0`; the releases since are in
[CHANGELOG.md](../CHANGELOG.md). Each part's user guide or design record is linked from its section.

Contents: 1 Purpose, 2 The box model, 3 Directories and paths, 4 Commands, 5 The shared session, 6 Startup of the box,
7 Web terminal and remote access, 8 Addons and shims, 9 Configuration, 10 Environment variables, 11 Nested Podman,
12 Security model, 13 Image, distribution and updates, 14 Repository layout, 15 Decisions, 16 Open items.

## 1. Purpose

SwarmBox is a persistent sandbox for running AI coding agents (Claude Code, Codex, OpenCode, Antigravity, Grok Build, GitHub Copilot)
in auto-approve mode on your own machine. It is one long-lived, rootless Podman container, the **box**, with one folder of your machine,
the **workspace**, mounted as its home. Every entry, from a terminal or a browser, sees the same terminals, those of one herdr-core
daemon. The aim is that a mistake of the agent is limited to one folder, not that untrusted code becomes safe (section 12).

Goals: one command to start (`swarmbox`); one shared session for every client; a small neutral image with addons installed when first
used; everything that must survive in one folder; no telemetry; remote access without putting credentials in the box.
Non-goals: a virtual machine boundary; Docker or rootful Podman; Windows without WSL2; a throwaway-container mode; addons per project.
Hosts: Linux, WSL2 with the workspace on the Linux filesystem, macOS through a Podman machine (not verified). Podman 4.3 or newer.

## 2. The box model

```
 HOST (your machine)                                             IMAGE  ghcr.io/feroult/swarmbox:X.Y.Z
 +-------------------------------------------+                   neutral: shell environment, herdr-core,
 | script `swarmbox`  (a file on your PATH)  |   podman run/     Podman, Node, swarmbox-addon, addon manifests
 | support files host:~/.local/share/        |   exec            (no agent inside)
 |              swarmbox/host/               | ------------------------+
 | config       host:~/.config/swarmbox/     |                         | the box is created from it
 | Cloudflare connector (a container, host)  |                         v
 +----------+--------------------------------+          BOX  one container named `swarmbox`
            |  127.0.0.1:7681                           +----------------------------------------------+
            +------------------------------------------>| serve  (the box's main process, PID 1)       |
                                                        |  +- herdr-core daemon (`hc`)     <- every tab |
 WORKSPACE  host:~/swarmbox   ===== mounted as =======> |  +- Herdr Web Studio (the web terminal)      |
 (projects, .ssh, .claude, addons, in-box config)        |  +- nested Podman service                     |
                  /home/agent  (the home)               |  +- addons, reached through shims, installed   |
                                                        |     into the workspace on first use           |
                                                        +----------------------------------------------+
 browser ---> https://swarmbox.example.com ---> Cloudflare Access ---> connector ---> 127.0.0.1:7681
```

- **One persistent box per workspace.** A second box is a different name (`SWARMBOX_NAME`) with its own workspace and web port.
- **Neutral image, addons on demand** (section 8). **The workspace is the only thing that must survive:** `swarmbox reset` deletes and
  recreates the box; projects, logins, the SSH key and installed addons are in the workspace.
- **A thin host half:** one POSIX `sh` script on your `PATH` drives Podman; no shell function, no startup file. Cloudflare credentials
  and the connector stay on the host.
- **One configuration surface**, applied when the box is created and compared on every entry (section 9).

Glossary: the **script** is `swarmbox` (`container/host/swarmbox-host`); the **support files** are `VERSION`, `DEFAULTS`,
`cloudflare-setup.py` and `addon-ports`, carried by the image; an **addon** is a program installed on demand; an **agent** is an AI CLI,
itself an addon; a **shim** is a link on `PATH` named after a command of an addon; a **creation setting** changes with `swarmbox reset`.

## 3. Directories and paths

`host:~/...` is a path on your machine; `<workspace>/...` is inside the workspace (`/home/agent` in the box); `box:/...` is the
container's own filesystem, which a `reset` discards.

```
host:~/swarmbox/                       # the workspace = /home/agent in the box (`swarmbox config set WORKSPACE DIR`)
├── .ssh/, .claude/, my-project/ ...   # the box's SSH key, Claude Code's login, your projects
├── .config/swarmbox/                  # you edit: user-level addon manifests, mcp/<name>/config.json, herdr-web-theme, pins.json
├── .local/share/swarmbox/             # installed: addons/<name>/..., shims/, index, worktrees/
├── .local/state/swarmbox/             # logs (serve.log, bus.log, podman-service.log, web-terminal.log, chat.log, core.log, bots.log, t3.log), health, core/ (core.md), bots/ (bots.md), t3/ (t3.md), podman.sock
└── .local/share/containers/           # empty here: the nested Podman storage is a volume
host:~/.config/swarmbox/config                 # host configuration (second box: <name>/config); cloudflare.json
host:~/.local/bin/swarmbox                     # the script ($SWARMBOX_BIN_DIR to change the folder)
host:~/.local/share/swarmbox/host/             # the support files, extracted from the image
host:~/.local/state/swarmbox/                  # lock folders, `notices`, <name>.sock-dir, warden/<name>
host:~/.cache/swarmbox/addons/                 # optional: the addon cache of `swarmbox addon prefetch` (section 8)
box:/tmp/swarmbox/                             # tmpfs, empty at every start: ready, addons.json, agents.json, locks, bus.sock
volume <name>-containers                       # nested Podman storage, at <workspace>/.local/share/containers
volume <name>-nix                              # the stack store, at /nix (stacks-design.md)
```

Every script reads the layout from `container/scripts/dirs.sh` (honours `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_STATE_HOME`). What you
edit is in `.config`, what was installed in `.local/share`, logs and the one socket the host needs in `.local/state`, what is regenerated
at every start in `box:/tmp/swarmbox`. A reset or an image update keeps the workspace and both volumes and drops the rest (`apt` installs,
running processes, the terminals of herdr-core).

Workspace rules: created on first start; not writable, or under `/mnt/<letter>/` on WSL (`keep-id` does not behave on a Windows drive):
exit 4; already used by another box (label `swarmbox.workspace`): exit 5. Changing `WORKSPACE` moves nothing: every entry warns until
`reset`. The host reaches the nested Podman with `podman -c <name>` (Linux and WSL); when the socket path is longer than 100 bytes the
connection goes through the short link `host:~/.local/state/swarmbox/<name>.sock-dir`, and if that is still too long `up` exits 4.

## 4. Commands

The script's own words win and are reserved: `version`, `config`, `env`, `fingerprint`, `up`, `reset`, `stop`, `restart`, `warden`,
`url`, `doctor`, `update`, `remote`, `power`, `help`, `--help`, `-h` (and the internal `create-flags`, `connection`, `setup`); `addon
prefetch` and `addon status` also run on the host. `pubkey`, `addon`, `bus`, `tabs`, `pins`, `worktree`, `state`, `usage` and
`mcp` go to `swarmbox-entrypoint` in the box as they are; `attach` and any other first word run `up` and then `podman exec` into the box
(`-t` only when stdin and stdout are terminals). A program of the box with a reserved name runs as `swarmbox attach <name>`.

| Command | What it does |
|---|---|
| `swarmbox` | create and start the box if needed, then open the terminal cockpit in it |
| `swarmbox [--plain] <command>` | run a command in a new herdr-core terminal and return its exit status; `--plain` without the multiplexer |
| `up`, `stop`, `reset`, `restart` | start without a shell; stop; remove and recreate the box (workspace and volumes kept); stop and start the same box |
| `warden on\|off\|status` | let the box restart, reset or update itself from inside, and rebuild with `on --dev` (systemd user units, Linux and WSL; [warden-design.md](warden-design.md)) |
| `url`, `doctor` | the web terminal address (and the public one); check the host and the box, with a fix for each problem |
| `update [--to TAG \| --latest \| --local]` | refresh the image, the script and the support files, then tell you to `reset` (section 13) |
| `config get\|set\|unset\|list\|path`, `env add\|rm\|list` | the host configuration (section 9); variables passed into the box (section 10) |
| `addon ...` | the addons (section 8); `prefetch` and `status` on the host |
| `bus`, `tabs` | the message bus and the tabs (section 6) |
| `pubkey`, `pins`, `worktree`, `state` | the git SSH key; pinned sessions ([pins-design.md](pins-design.md)); worktrees ([worktrees-design.md](worktrees-design.md)); a JSON model of the box |
| `usage`, `mcp`, `power` | tokens and cost ([usage.md](usage.md)); MCP servers ([mcp.md](mcp.md)); may the box sleep ([power.md](power.md)) |
| `remote setup\|status\|off\|token` | remote access through Cloudflare ([cloudflare.md](cloudflare.md)) |

Inside the box: the agent shims (`claude`, `agy`, ...), `yolo` (the default agent), `swarmbox-web restart`, `swarmbox-addon`,
`swarmbox-bus`, `swarmbox-tabs`, `swarmbox-box status|restart|reset|release|rebuild` (through the host's warden). There is no
`swarmbox uninstall`: [uninstall.md](uninstall.md).

**Exit codes of the script.** 0 ok; 1 a Podman or file failure; 2 usage or an invalid value; 3 a prerequisite (Podman missing or older
than 4.3, no `/dev/net/tun`, no image, no support files or `python3` for `remote`); 4 workspace problem; 5 conflict (another box on the
workspace, or a container of that name SwarmBox did not make: never adopted or removed); 6 not ready after 60 s; 7 the box could not be
created. Standard output carries data, messages go to standard error.

**Install.** `podman run --rm <image> install [--default AGENT] [--with ADDONS] | sh` (it only prints an installer) or `sh install.sh`
from a release (checks `swarmbox.sha256`). Both write `~/.local/bin/swarmbox` (mode 755, temporary file and rename) and run `swarmbox
setup`: check Podman, extract the support files (`podman run --rm <image> host-helper` writes a tar archive, member names checked), record
`IMAGE` and `WITH` when unset, turn the warden on, start the box (not with `--no-start`) and print the welcome. It also writes `sx`, a
two-line script that runs `swarmbox`, when nothing else answers to that name (`SWARMBOX_NO_SX=1` skips it). It never edits a startup
file; an old `# >>> swarmbox` block from an earlier release only gets a warning. `pull_image` draws one progress line on a terminal
(`SWARMBOX_PROGRESS=plain` leaves Podman's own bars).

**What `up` does**, under a lock (`host:~/.local/state/swarmbox/up-<name>.lock`, an atomic `mkdir`): check Podman, the configuration,
the workspace and `/dev/net/tun`; find the box by exact name; running: warn about differences and finish; stopped: `podman start`;
missing: pull the image if absent, `podman run -d --cidfile` with the flags of `create-flags` (a failed run removes only that container,
exit 7). Then wait for `box:/tmp/swarmbox/ready` (60 s; an exited container stops the wait with `podman logs` lines, exit 6), register
the host connection, and start the Cloudflare connector when a tunnel token resolves. `reset` checks first, then `podman rm -f`, then `up`.

**Labels and the fingerprint.** The labels `swarmbox.managed=2`, `swarmbox.image`, `swarmbox.workspace`, `swarmbox.ports`,
`swarmbox.env-hash` and `swarmbox.fingerprint` are the only state the host keeps. The fingerprint is a SHA-256 over the creation settings
(the keys of section 9 that shape the container, `GPU` and `KVM` with how the box gets them, the dotted keys that differ from their
default) plus the hash of the passed variables. When it differs on an entry, `up` names each difference and goes on: `reset` ends sessions
and must be your choice.

## 5. The shared session

The multiplexer is herdr-core (`hc`, pinned in the `Dockerfile`). Its one backend, `container/scripts/mux/herdr.sh`, is loaded by
`container/scripts/mux/mux.sh`, so `serve`, `swarmbox-attach` and `swarmbox-web` call `hc` in one place. `SWARMBOX_MUX` (with
`SWARMBOX_TEST_MUX_DIR`, a folder of synthetic backends) and `SB_TABS_BACKEND` (for `swarmbox-tabs`, whose one driver is `HerdrBackend`)
are test seams, not settings. `tests/fast/test_guard_mux.py` keeps tmux and ttyd out of `container/` and the `Dockerfile`;
`tests/fast/test_mux_isolation.py` runs `serve`, `swarmbox-attach`, `swarmbox-web`, `swarmbox-tabs` and the sysop's UI host against
synthetic backends; `tests/fast/test_herdr_backend.py` covers `herdr.sh`, `HerdrBackend`, the Studio and the cockpit against a fake `hc`.

- `serve` starts the daemon and, when it has no terminal, opens a login shell named `shell`, so there is always a tab.
- Entering opens the terminal cockpit ([cockpit.md](cockpit.md)) in your host terminal; `SWARMBOX_HERDR_RAW=1` gives `hc attach`
  instead. Detaching (`Ctrl+A d`), closing the host tab or the browser stops nothing; `swarmbox stop` does.
- `swarmbox <command>` with a terminal runs the command through `bash -ic` in a new terminal under a wrapper that writes its status to
  `box:/tmp/swarmbox/herdr-exit.<id>`, attaches, returns that status (128+signal for a signal, 1 when lost) and removes the terminal.
  Arguments are quoted with `printf %q`. Without a terminal, or with `--plain`, it runs through `bash -c`, so standard error stays clean.
- `~/.config/herdr-core/config.toml` is written once; a line in it is never changed, and a file SwarmBox seeded only gets a default it lacks (`history_mb`). The theme of the Studio and the cockpit is in
  `~/.config/swarmbox/herdr-web-theme`.

## 6. Startup of the box

`serve` is the container's main process (`container/entrypoint.sh`). **F** = fatal (exit 1, the reason in `podman logs`), **W** = warn
and continue (a line in `serve.log` and `health`, counted in the ready marker). The steps run in this order:

| # | Step | On failure |
|---|---|---|
| 0 | delete `ready`, `addons.json` and `exit.*` in `box:/tmp/swarmbox`; make the run folder and `/nix` writable by the agent when they are not | |
| 1 | the workspace is a directory the agent user can write in | F |
| 2 | `/dev/net/tun` exists | F |
| 3 | create the XDG folders and `box:/tmp/swarmbox`; clear `health` | F |
| 5 | ensure the SSH key (`swarmbox-pubkey --ensure`) | W |
| 6 | `swarmbox-addon link --user` (shims and index of the user level) | W |
| 6c | the agent registry, `/tmp/swarmbox/agents.json` (`swarmbox-agents generate`); an `AGENT` that names no agent is a W line | W |
| 6b | start and supervise the bus broker, wait up to 2 s for it | W |
| 6d | the host's GPU (`swarmbox-gpu setup`, [gpu.md](gpu.md)) | W per part |
| 7 | `swarmbox-mcp generate`, then `swarmbox-addon prepare` (each agent's `agent/mcp.sh` and `settings.json`, each addon's `prepare.sh`) | W per addon |
| 8 | clear the previous nested Podman's runtime state and a stale `fuse-overlayfs` marker; start and supervise the nested Podman service on `<state>/podman.sock`, socket-activated by `swarmbox-sockact` (ends after 120 s idle) or always on when `<config>/podman.json` says `"api": "always"`; check that it answers | W |
| 9 | start the herdr-core daemon and its first terminal | W |
| 10 | start and supervise the web server when `WEB=1` | W |
| 10b | start and supervise the Chat engine ([chat-mode.md](chat-mode.md)) | W |
| 10c | start and supervise the core, which every client can talk to ([core.md](core.md)) | W |
| 10d | start and supervise the bots service, which answers for the Sysop ([bots.md](bots.md)) | W |
| 10e | start and supervise T3 Code and its bridge, which wait for the addon `t3` ([t3.md](t3.md)) | W |
| 11 | write the record of step 12 with every addon of `WITH` queued; then the ready marker: `ok` or `warnings=<n>` | W |
| 12 | in the background: `sync`, then install the addons of `WITH` side by side, then update the addons that follow the newest release (`addons.auto_update`) | W per addon |

A log trimmer looks every 5 minutes at the logs of `serve`, the bus, the web server, the Chat, the core, the bots, T3's bridge, the Podman service and the local models, and cuts one
past 4 MiB to its last quarter. `supervise_one` supervises the bus broker, the nested Podman service and the web server: it restarts the
child after 1, 2, 4 ... 30 s, and after 5 exits within 60 s records a health line and waits for `swarmbox-bus restart`, `swarmbox-podman
api` or `swarmbox-web restart`. The box does not stop when a child does. The box has no `--restart`: after a host reboot the next
`swarmbox` starts it. `SWARMBOX_TEST_*` variables are test switches, not settings.

### Step 12 and its record

`ready` means the door is open: the shell, the Web Studio and the agents already installed work. The addons of `WITH` install after it,
and their marker is `box:/tmp/swarmbox/addons.json`, kept by `swarmbox-addon startup` (`--plan` in step 11, before `ready`, so a program
that saw `ready` always finds it). It is rewritten whole with a rename at every change and holds no secret:

```
{"schema": 1, "state": "installing",      // "done" when sync and every addon have ended (the only change a waiter needs)
 "ok": null,                              // when done: true if all succeeded
 "started": 1796844420, "finished": null, "sync": "ok", "downloads": 2,
 "log": "/home/agent/.local/state/swarmbox/serve.log",
 "addons": [{"name": "claude", "state": "installed", "source": "cache", "started": 1796844420, "finished": 1796844424,
             "seconds": 4, "reason": null}, ...]}
```

An addon is `queued`, `installing`, `installed` or `failed`; `source` is `cache` (the host's addon cache), `download` or `present`;
`reason` is the last line of a failed install. `swarmbox addon status [--json] [--wait SECS]` reads it from the host. Exit codes: 0 done
and all installed, 1 done with a failure, 2 no record, 3 the box is not running (never started by this), 4 still installing. A VM image or
a CI job waits for its agents with `swarmbox addon status --wait 180 --json`. The Studio shows an agent on its way as "Queued" or
"Installing…".

`sync` runs first, alone. Then installs from the cache run side by side, and downloads take one of `addons.downloads` slots (default 2);
the lock of each addon makes this safe ([addons.md](addons.md)). Measured on one host with five addons, from `ready` to `done`: 16 s serial
against 6 s side by side with a full cache, 32 s against 25 s (2 slots) or 21 s (4) with none. No setting delays `ready` until the addons
are in: a host that needs them waits for the record.

### The bus

`swarmbox-bus` (`container/scripts/swarmbox-bus.py`, standard library only; the full contract is its docstring) is a plain publish and
subscribe broker on `box:/tmp/swarmbox/bus.sock` (mode 0600; other uids than its own and root refused with `SO_PEERCRED`; one broker per
socket by `flock`). It knows nothing about tabs or what a message means, keeps no state, and nothing of the box depends on it.

- Commands: `pub [--source S] [--allow-none] TOPIC [MESSAGE|-]`, `sub [--group NAME] [--raw] TOPIC`, `topics`, `watch`, `ping`,
  `restart`, `serve`. Exit codes: 0 ok, 1 error, 2 usage, 3 nobody received the message, 4 broker not running, 5 too large, 6 bad topic,
  group or request, 7 busy, 8 already running.
- Topics are free names (1 to 64 of `A-Za-z0-9_.:-`); the addons take theirs from `voice.topic` and `sysop.topic`, both `goal`.
- Delivery: to every subscriber listening at that moment; members of one `--group` share the messages round robin. Nothing is buffered,
  acknowledged or replayed; a subscriber that does not read is skipped (`busy` when a whole group is).
- Protocol: one JSON line per request, at most 1 MiB; replies `{"ok":true,...}` or `{"ok":false,"err":CODE,"msg":TEXT}`. The envelope
  `{v,id,topic,source,peer,time,body}` has `id`, `time` and `peer` set by the broker; `source` is for display, never for authorization.

### The tabs

`swarmbox-tabs` (`container/scripts/swarmbox-tabs.py`; the full contract is its docstring) is a **capability of the host**, never a bus
topic, with no daemon. Commands: `list`, `active`, `stuck` ([stuck-detector.md](stuck-detector.md)), `screen TAB [--lines N]`,
`send TAB (--run TEXT | --input TEXT) [--queue] [--slash]`, `open`, `focus`, `close`, `rename`, `redact`. JSON on stdout, a failure too
(`{"err":CODE,"msg":TEXT}`). Exit codes: 0 ok; 1 refused or failed (`no_such_tab`, `ambiguous_tab`, `dialog_open`, `busy_tab`,
`slash_refused`, `not_submitted`, `backend_error`, `lock_error`, `unsupported`); 2 usage or a text that cannot be typed; 4 herdr-core is
not there; 5 `timeout`.

A tab's address (`t3`) is never reused; terminals labelled `swarmbox.role=sysop` are never listed or targeted. A screen has its secrets
removed on whole lines before its `[sel]`, `[bg]` and `[err]` markers are written (`tests/fast/test_tabs.py`). Text is typed as literal
UTF-8 and each key as a separate `hc keys` call, never one burst (a program takes a burst for a paste). Text submitted to an agent is
refused on a dialog, on a busy agent without `--queue`, or with a reserved prefix such as `/` without `--slash`, and checked to have left
the input box. A send holds an `flock` per tab. An addon runs the command rather than importing the file.

### The sysop and the voice addon

The `sysop` addon ([sysop.md](sysop.md), [sysop-design.md](sysop-design.md)) takes goals from the bus topic `sysop.topic` and runs a
**brain** (an agent's CLI that speaks MCP) with a few tools served by `swarmbox-sysop mcp`. The tools call `swarmbox-tabs` as a child process, so everything it does is typed in a tab you can see; each action is
routed by `sysop.autonomy` (default `full-auto`). Its panel is in the Studio and the cockpit; its own terminal is hidden from the tab
lists ([cockpit.md](cockpit.md)). Its `prepare.sh` starts it under a watcher; the entrypoint knows nothing of it.

The `voice` addon ([voice.md](voice.md)) is an input only: speech becomes text with Parakeet (the default, on the CPU) or Whisper (whisper.cpp,
on the GPU when there is one), published on `voice.topic`. Its front owns the web port and passes all but `/voice/health` and `/voice/audio` to the Studio.

## 7. Web terminal and remote access

```
browser -> https://swarmbox.example.com -> Cloudflare Access (e-mail code) -> cloudflared (host) -> 127.0.0.1:7681 -> Web Studio -> herdr-core (box)
```

The Herdr Web Studio (`container/web/herdr/server.mjs`) is a client of herdr-core over one `hc connect`. It listens only on
`127.0.0.1:<WEB_PORT>` of the host, has no login of its own, refuses cross-origin websockets and mutating calls, and forbids framing by
another origin ([web-terminal.md](web-terminal.md)). `swarmbox remote` runs `cloudflare-setup.py` on the host: the Access application with
the one-time-code login, a tunnel, the DNS record, and the connector, a Podman container **on the host** (`<default name>-cloudflared`,
`--restart=always`). The tunnel token is read on the host only (`SWARMBOX_CLOUDFLARE_TUNNEL_TOKEN`, or the config key when the file has
mode 600) and never enters the box ([cloudflare.md](cloudflare.md), [previews.md](previews.md)).

## 8. Addons and shims

An addon is a directory `container/addons/<name>/` with `addon.conf` (the manifest), `install.sh`, and optionally `shell.sh`,
`prepare.sh`, `agent/` and data files. Shipped: the agents `claude`, `codex`, `opencode`, `antigravity` (command `agy`), `grok` and
`copilot`, and the addons `voice`, `sysop`, `local-models` ([local-models.md](local-models.md)) and `t3` ([t3.md](t3.md)). A program SwarmBox only puts on
`PATH` is a nixpkgs package of a stack, not an addon ([stacks.md](stacks.md)). Manifest keys, update policies, locks, the agent registry
and the addon cache: [addons.md](addons.md).

- **Shims.** A link named after a command, pointing to `swarmbox-shim`: if the addon is not installed it takes the addon's lock, prints
  `Installing <name> (first use)...`, runs `install.sh`, then `exec`s the program. The user level
  `<workspace>/.config/swarmbox/addons/<name>/` wins over the image level `/usr/local/lib/swarmbox/addons/<name>/`. No project-level
  addons: a repository's `install.sh` would run with network and your keys.
- **The addon cache.** `swarmbox addon prefetch` keeps downloads in `host:~/.cache/swarmbox/addons/`; a box sees it read-only at
  `box:/run/swarmbox-addon-cache` and installs from it when version, architecture and checksums match. It accelerates, it pins nothing.
- **Agents.** An addon is an agent if and only if it has `agent/agent.conf`, read without running it by `swarmbox_agents.py` and
  `container/web/herdr/agents.mjs`; nothing else names an agent (`tests/fast/test_guard_agents.py`). `yolo` runs `AGENT`, else the first
  agent of `WITH`, else the first installed one.
- **MCP.** `swarmbox-mcp generate` writes the box's list, `<workspace>/.local/share/swarmbox/mcp-servers.json`; the shipped server is
  `chrome-devtools-mcp`, pinned in the image and started lazily. Each agent's `agent/mcp.sh` gives the list to it ([mcp.md](mcp.md)):
  Claude Code gets `<workspace>/.claude/mcp-servers.json`,
agy gets them as an Antigravity plugin of SwarmBox's own, `~/.gemini/config/plugins/swarmbox/` (`agy plugin disable swarmbox` turns it off),
Codex gets a managed block of its `config.toml`, grok gets them as a grok plugin of SwarmBox's own, `~/.grok/plugins/swarmbox/` (enabled once in its `config.toml`), GitHub Copilot gets them as a copilot plugin of SwarmBox's own, `~/.copilot/swarmbox-plugin/` (given by its function), and OpenCode's `prepare.sh` mirrors them into its configuration.

## 9. Configuration

One file: `host:~/.config/swarmbox/config` (second box: `<name>/config`). One `KEY=VALUE` per line, literal values, `#` comments; an
empty value means the default; unknown keys warn (and `config set` refuses them). Precedence: environment `SWARMBOX_<KEY>`, the file, the
default. The file is never sourced. `NAME` comes only from `SWARMBOX_NAME`. The default box name and image repository are only in
`container/host/DEFAULTS`.

| Key | Default | Meaning |
|---|---|---|
| `WORKSPACE` | `~/swarmbox` | the folder mounted as the home |
| `HOSTNAME` | the box name | container hostname |
| `TZ` | `local` | `local`, `off` or `Area/City` |
| `INIT` | `auto` | `--init`; `auto` tests support |
| `PORTS` | empty | extra published ports, on `127.0.0.1` unless an address is given; the addons' `PORTS` are added |
| `HOST_ACCESS` | `0` | adds `host.containers.internal:host-gateway` |
| `GPU` | `auto` | the host's NVIDIA GPU: `auto` (box and nested containers), `box` or `off` ([gpu.md](gpu.md)) |
| `KVM` | `auto` | the host's `/dev/kvm`: `auto` or `off` ([kvm.md](kvm.md)) |
| `BROWSER_URL` | empty | remote Chrome for chrome-devtools; a port or `HOST:PORT` |
| `WEB`, `WEB_PORT` | `1`, `7681` | the web terminal and its host port |
| `WITH` | empty | addons to install at start |
| `AGENT`, `YOLO` | first agent of `WITH`, `1` | the agent `yolo` starts; `0` turns off auto-approve |
| `ENV_KEYS` | empty | names of host variables passed at creation (section 10) |
| `IMAGE` | `<repo>:<version>` | image reference; written by `update` |
| `CLOUDFLARE_TUNNEL_TOKEN` | unset | optional, mode 600 only, host only |
| `voice.language` | `auto` | Whisper language: `auto` or a code such as `pt` (no `pt-br`); `SWARMBOX_VOICE_LANGUAGE` |
| `voice.stt.model` | `parakeet-v3` | `parakeet-v3` (Parakeet, on the CPU with or without a GPU), or Whisper: `auto` (`large-v3-turbo-q5_0` on the GPU, `small` on the CPU) or a multilingual Whisper model (never `.en`) ([voice.md](voice.md)); `SWARMBOX_VOICE_STT_MODEL` |
| `voice.stt.device` | `auto` | `auto` (the GPU when there is one with memory free), `gpu` or `cpu`; `SWARMBOX_VOICE_STT_DEVICE` |
| `voice.stt.vocabulary` | empty | words given to Whisper as its initial prompt (at most 500 characters); `SWARMBOX_VOICE_STT_VOCABULARY` |
| `voice.web` | `1` | `0` keeps the voice front off (no microphone); `SWARMBOX_VOICE_WEB` |
| `voice.topic` | `goal` | the bus topic the voice addon publishes to; `SWARMBOX_VOICE_TOPIC` |
| `previews.flat` | empty | the Studio's own hosts whose previews are flat (`3030-mybox.example.com`, [previews.md](previews.md)); `SWARMBOX_PREVIEWS_FLAT` |
| `chat.enabled` | `0` | `1` shows the Chat in the Web Studio ([chat-mode.md](chat-mode.md)); its engine runs always; `SWARMBOX_CHAT_ENABLED` |
| `chat.keep_days` | `30` | days the box keeps its log of a closed chat, 0 (deleted when closed) to 3650; the agent's own history is not touched; `SWARMBOX_CHAT_KEEP_DAYS` |
| `sysop.brain` | `auto` | the sysop's brain: `auto`, an agent's name or a command template ([sysop.md](sysop.md)); `SWARMBOX_SYSOP_BRAIN` |
| `sysop.model` | `auto` | the brain's model (`auto`: its agent's `MODEL`); `SWARMBOX_SYSOP_MODEL` |
| `sysop.autonomy` | `full-auto` | `full-auto`, `auto`, `confirm-risky` or `confirm-all`; `SWARMBOX_SYSOP_AUTONOMY` |
| `sysop.autoname` | `1` | name the tabs from the user's requests, never over a manual rename; `SWARMBOX_SYSOP_AUTONAME` |
| `sysop.autocontext` | `1` | a digest of each repository per commit for the agents that declare `CONTEXT_ARGS`; `SWARMBOX_SYSOP_AUTOCONTEXT` |
| `sysop.summaries` | `auto` | tab summaries: `auto` (while somebody watches), `on`, `off`; `SWARMBOX_SYSOP_SUMMARIES` |
| `sysop.countdown` | `4` | seconds an action waits for a veto, 0 to 30; `SWARMBOX_SYSOP_COUNTDOWN` |
| `sysop.max_steps` | `0` | tool calls of one goal: `0` (unlimited) or 1 to 500; `SWARMBOX_SYSOP_MAX_STEPS` |
| `sysop.max_seconds` | `0` | seconds of one goal: `0` (unlimited) or 10 to 3600; `SWARMBOX_SYSOP_MAX_SECONDS` |
| `sysop.topic` | `goal` | the bus topic the sysop listens on; `SWARMBOX_SYSOP_TOPIC` |
| `sysop.group` | `sysop` | the group it subscribes with, so several sysops share the goals; `SWARMBOX_SYSOP_GROUP` |
| `models.model` | `auto` | the `local-models` model: `auto` or a name of `swarmbox-models list` ([local-models.md](local-models.md)); `SWARMBOX_MODELS_MODEL` |
| `models.device` | `auto` | `auto`, `gpu` or `cpu`; `SWARMBOX_MODELS_DEVICE` |
| `models.context` | `auto` | `auto` or 2048 to 131072 tokens; `SWARMBOX_MODELS_CONTEXT` |
| `models.idle` | `600` | seconds idle before the model is unloaded, 0 (never) to 86400; `SWARMBOX_MODELS_IDLE` |
| `models.vision` | `on` | `on` loads a model's vision projector; `off`; `SWARMBOX_MODELS_VISION` |
| `addons.cache_max_age` | `30` | days a `latest` addon of the host's cache stays usable, 0 (never) to 3650; `SWARMBOX_ADDONS_CACHE_MAX_AGE` |
| `addons.downloads` | `2` | addon installs that may download at once at box start, 1 to 16; `SWARMBOX_ADDONS_DOWNLOADS` |
| `addons.auto_update` | `1` | `1`: the addons that follow the newest release (`codex`, `opencode`) update at start and daily ([addons.md](addons.md)); `SWARMBOX_ADDONS_AUTO_UPDATE` |

The environment variable of a dotted key is `SWARMBOX_` plus the key in upper case, `.` turned into `_`. Dotted keys are passed to the box,
and enter the fingerprint, only when they differ from the default. Environment only: `SWARMBOX_WEB_DOMAIN`, `SWARMBOX_WEB_HOSTNAME`,
`SWARMBOX_CLOUDFLARED_IMAGE`; in the box `SWARMBOX_STARSHIP=0`, `SWARMBOX_UPDATE_CHECK=0`. `config set` and `unset` write under
`umask 077` with a rename and refuse to write if `chmod 600` fails; `config list` shows the token only as `set` or `unset`.

Always applied: `--userns=keep-id:uid=1000,gid=1000`, `--pids-limit=16384`, `--tmpfs /tmp/swarmbox:mode=1777`, the nested-Podman options
(section 11), `127.0.0.1:<WEB_PORT>:7681`, on Linux and WSL the warden's folder read-only at `/run/swarmbox-host`, the host's addon cache
read-only at `/run/swarmbox-addon-cache` when it exists and is yours, and `SWARMBOX_NAME`, `SWARMBOX_WEB`, `SWARMBOX_YOLO`,
`SWARMBOX_WITH`, `SWARMBOX_AGENT`, `SWARMBOX_BROWSER_URL` when set. There is no host-network mode.

### Settings chosen in the box

The keys whose effect stays inside the box are also set from the Web Studio's Settings, with no host command: `AGENT`, `YOLO`, `TZ`, `WITH`,
`BROWSER_URL`, `sysop.*` and `voice.*` (and `models.*`, which Settings › Local models keeps in the models' own `params.json`). A value set there wins
over the host's, which stays the default of a new box; **Use the host's** forgets it. `voice.stt.vocabulary` is the exception: one
setting, the field Settings shows and changes, with no "set in the box" mark and no way back to the host's (an emptied field stays empty; the
host's value only starts a new box with it). Each change is checked as `config set` would check it and applied at once, restarting only
what reads it (a change of what the programs read, the box's value over the host's):

| Keys | Where the box keeps them | Applied by |
|---|---|---|
| `sysop.autonomy`, `brain`, `model`, `countdown`, `autoname`, `autocontext` | `<state>/sysop/config.json` (chosen in Settings › Sysop) | the sysop itself, from its next goal |
| `sysop.max_steps`, `max_seconds`, `topic`, `group` | `$XDG_CONFIG_HOME/swarmbox/box-settings.json` | the sysop starting again (its watcher ends, `prepare.sh` starts both) |
| `voice.*` | the same | `swarmbox-web restart` (the Studio and the voice front; the page reconnects); a Whisper model the box lacks is downloaded first |
| `AGENT`, `YOLO`, `TZ`, `BROWSER_URL` | the same | the Studio's own environment at once, the shells and agents opened after it |
| `WITH` | the same | the missing addons installed now; every start installs them |

`box-settings.json` is written with `box-settings.env` beside it (`export NAME='value'` lines), which the entrypoint, `swarmbox-web run` and the
shell fragment source, so every process started after a change gets the box's values (container/web/herdr/box-settings.mjs). The host's own
values are read from the environment the box was created with (PID 1's). `swarmbox config list` on the host does not know the box's values.

The creation settings (`WEB`, `WEB_PORT`, `HOSTNAME`, `HOST_ACCESS` and the others) stay the host's alone: only the host creates the container,
and the box never writes the host's config ([warden-design.md](warden-design.md), non-goals). Settings shows their value, marked "Set on the host",
with nothing to edit or copy.

## 10. Environment variables

Keys the agents need (`ANTHROPIC_API_KEY`, ...) are passed **only when the box is created**. Their names are in `ENV_KEYS` (`swarmbox
env add NAME`); the script emits `-e NAME` without a value, so Podman reads it from your terminal and it is on no command line. The label
`swarmbox.env-hash` lets a later entry say that the variables changed and `reset` is needed. Names starting with `SWARMBOX_CLOUDFLARE_`
are refused. SwarmBox stores no values. They are in `podman inspect` and in every process of the box, so the agent can read them: scoped
tokens are the protection. A credential proxy is not built.

## 11. Nested Podman

Agents get a rootless Podman **inside** the box with no path to your Podman; it is always on ([nested-podman.md](nested-podman.md)). The
box gets `--device /dev/net/tun`, `--security-opt unmask=/proc/*` and the volume `<name>-containers`; the image gives `newuidmap` and
`newgidmap` file capabilities, `/etc/subuid` `agent:1001:64535`, native `overlay` with `ignore_chown_errors`, `utsns = "host"` and
`cgroup_manager = "cgroupfs"`. **The cost:** `/dev/net/tun` and an unmasked `/proc` make the box less isolated than a plain container, on
purpose. A third nesting level cannot run nested Podman, and a host user namespace narrower than the subuid range makes `newuidmap` fail.

## 12. Security model

SwarmBox reduces the damage of a mistake. It is not a virtual machine and does not make untrusted code safe to run. A container shares
the kernel with your machine; a kernel or runtime vulnerability, or a misconfiguration, can let code in the box escape.
For untrusted work, run the box in a dedicated virtual machine or on a dedicated machine; on WSL2 every distro shares one VM kernel, so a
second distro isolates nothing. A microVM runtime around the box is not supported: nothing in the code uses one.

**Protected:** your files and processes outside the workspace, and your Podman socket. Root in the box is an unprivileged user of your
machine; the web terminal listens only on `127.0.0.1`; the Cloudflare credentials and connector stay on the host.

**Not protected (assume all of it):**
- The agent can change or delete everything in the workspace (projects, logins, the SSH key), uses `sudo`, and has open outbound network.
- Passed variables are visible to every process in the box and to `podman inspect`. Use a deploy key per repository: anything in the box
  can use the SSH key.
- The box is persistent: an agent keeps running, with its keys, while you are away.
- With remote access on, whoever passes the Cloudflare login has a shell with `sudo`; `--session` bounds a stolen session.
- Addons come from vendors, pinned and checksummed where the vendor publishes one; agents install `latest`. Whoever can write the host's
  addon cache chooses what a box installs from it.
- The script runs on the host with your privileges, trusted as part of the signed image; [security-review.md](security-review.md) was
  written by the same AI that built it, with no human review yet.

**No telemetry.** No network call of its own except pulling the image, installing an addon you asked for, checking for an addon or
SwarmBox release, and reaching Cloudflare for `remote`. Logs stay local. Third-party software is listed in `THIRD_PARTY_NOTICES.md`.

## 13. Image, distribution and updates

The image is `box/Dockerfile` (no agent inside): `node:24-trixie-slim` (Debian 13), user `agent` UID/GID 1000 (passwordless `sudo` on
purpose), Podman, Chromium, `chrome-devtools-mcp`, `uv`, herdr-core (linked as `hc`), Starship, the Web Studio, the `container/` scripts
and the addon manifests. `ENTRYPOINT swarmbox-entrypoint`, `CMD serve`; its other words are `host-helper` (the support files as a tar
archive) and the forwarded words of section 4. Every version is an `ARG`; a program not in Debian is fetched with its checksum verified.

**Distribution.** `ghcr.io/feroult/swarmbox`, amd64 and arm64, tags `X.Y.Z`, `X.Y` and `latest`. `.github/workflows/release.yml` runs
the tests, a native build per architecture, a version check, grype, keyless cosign signing and a syft SBOM; it publishes from the GitHub
environment `release`, which has the owner as required reviewer. A missing image is pulled by `up`, never built.

### Update flow

`swarmbox update` pulls the moving `X.Y` tag of the series in `IMAGE` (`--to TAG`: that tag; `--latest`: the `latest` tag of
`REGISTRY_REPO`, needed when `IMAGE` has no series). It extracts the image's support files into a temporary folder (member names checked),
tags the image `<repo>:X.Y.Z` locally, renames the folder over the old support files, replaces the script only by a newer one, writes
`IMAGE=<repo>:X.Y.Z` and tells you to `reset`. A failure before the rename changes nothing; it never recreates the box; the local tag makes
`reset` work offline. `--local` installs the script of the image the box runs, after showing the diff.
**Rollback:** `swarmbox update --to <older tag>` (the newer script stays), or the older tag's `install`.

`swarmbox-box check` looks for a newer release at most every 6 hours, and the Studio says so. *Update* in Settings › System › Box asks the
host's warden for `swarmbox update --latest` and a reset with rollback ([warden-design.md](warden-design.md)).

## 14. Repository layout

`box/` holds `Dockerfile`, `container/` (`entrypoint.sh`, `scripts/`, `host/`, `addons/`, `mcp/`, `config/`, `web/herdr/`, `stack/`),
`install.sh`, `cloudflare-setup.py`, `dev/`, `tests/` (`sh tests/run.sh`), `changelog.d/` and `docs/`. The workflows are in
`.github/workflows/` at the repository root.

## 15. Decisions

The decisions that still hold. An id is never reused, so the gaps are decisions that were dropped or superseded.

| Id | Decision | Reason |
|---|---|---|
| D1 | One persistent box; every client shares one herdr-core daemon | one environment, nothing to reconcile |
| D2 | Neutral image, addons installed on demand through shims | small image, independent versions |
| D3 | Claude Code updates itself (`UPDATE=self`) | npm under a prefix cannot self-update |
| D5 | Nested Podman is always on | agents need containers; the cost is in section 11 |
| D7 | No host-network mode | small network surface |
| D10 | XDG layout in the workspace; regenerated files in `box:/tmp/swarmbox` | one rule per file |
| D12 | Variables passed only at creation; names in config, values from the host environment | no value on disk or on a command line |
| D14 | Cloudflare credentials and connector stay on the host | the agent never sees the tunnel |
| D15 | One POSIX `sh` script on the `PATH`; only `remote` is Python | any shell, a bare host, no startup file |
| D18 | No project-level addons | an `install.sh` from a clone would run with your keys |
| D19 | No throwaway mode; a second box uses `SWARMBOX_NAME` | one concept of "box" |
| D20 | `install` only prints an installer | nothing is written until you run it |
| D21 | Agents install `latest`; other addons are pinned | agents change fast; the rest must be reproducible |
| D26 | The script is trusted as part of the signed image | no separate signature |
| D27 | `update` only pulls and tells you to `reset`; a fingerprint mismatch only warns | recreating ends sessions |
| D28 | The tunnel token may be in the host config only with mode 600 | the one unavoidable secret, guarded |
| D33 | `update` replaces the script only by a newer one, and tags `X.Y.Z` locally | not undone by the next call; `reset` works offline |
| D34 | WSL2 only with the workspace on the Linux filesystem | `/mnt/<letter>` breaks `keep-id` |
| D36 | No `swarmbox uninstall` | no rc file was edited, so there is none to undo |
| D40 | Default names live only in `container/host/DEFAULTS` | one file to change |

## 16. Open items

- Not verified: macOS (CI runs the script under macOS `/bin/sh` with a fake Podman only), a host UID other than 1000, Podman older than
  4.3.
- The OpenCode package (`@opencode/cli` 2.x or `opencode-ai` 1.x) is one variable, `PACKAGE`, in
  `container/addons/opencode/install.sh`; the choice is pending.
- A human review of the host script and of the security review; the licence checks of `THIRD_PARTY_NOTICES.md`.
- Not built: a credential proxy, a separately signed script, a restart of the box after a host reboot, the warden on macOS.
- No code, secret or workflow scanner (Semgrep, CodeQL, gitleaks, actionlint, zizmor, Scorecard) runs in `.github/workflows/`.
- After `remote setup` for a second box, `cloudflare.json` keeps one name, so the first box prints no public address until its setup is
  run again.
