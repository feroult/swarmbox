# Addons

An **addon** is anything installed on demand in the box that SwarmBox does something with besides putting it on `PATH`: the six
coding agents (`claude`, `antigravity` with the command `agy`, `codex`, `opencode`, `grok`, `copilot`) and SwarmBox's own parts
(`sysop`, `voice`, `local-models`, `t3`). A project's language toolchain is not an addon (it comes from the project's stack), nor is a
third-party program for the whole box such as `gcloud` or `gh` (a package of nixpkgs: [stacks.md](stacks.md), "Programs for the whole
box").

The command is `swarmbox addon list | install | remove | update | ...` in the box, and `swarmbox addon ...` on the host, which forwards
it into the box. This page is the contract an addon author writes to. How the box loads addons at start (shims, step 12) is in
[design.md](design.md), section 8.

One rule decides what the manifest holds: **an attribute is in the manifest only if the host acts on it for the addon.**

## The addon: a folder

```
addons/<name>/
  addon.conf     the manifest (KEY=VALUE, read by bash)
  install.sh     how to put it in the workspace
  prepare.sh     optional: runs at every start of the box
  page.json      optional, addons of the image: a page of its own (below)
  shell.sh       optional: sourced by every interactive shell (bash and zsh)
  newest.sh      optional, VERSION=latest and managed only: says whether its vendor has a newer release
  agent/         optional: the addon is a coding agent (below, "Agent addons")
  ...            whatever else the addon ships
```

The host only runs these files at the right moments (install, start of the box, interactive shell). Addons live at two levels: the
image's (`container/addons/`, in the image `/usr/local/lib/swarmbox/addons`) and the user's (`~/.config/swarmbox/addons/`); a user addon
of the same name replaces the image one. `swarmbox addon new NAME` writes a skeleton that passes `validate`.

| Mandatory attribute | What the host does with it |
|---|---|
| `SCHEMA` | knows how to read the manifest |
| `NAME` | install folder, name in the listing and in the commands (equal to the folder name) |
| `DESCRIPTION` | one line in the listing |
| `VERSION` | `latest` or a pinned version: decides when to reinstall and how to update |
| `COMMANDS` | creates the links on `PATH` that install on first call; the install is complete only when these commands exist |

| Optional attribute | What the host does with it |
|---|---|
| `UPDATE` (`managed`, the default, or `self`) and `UPDATE_CMD` | `self` runs the addon's own update command |
| `PORTS` | publishes the ports when the box is created (no shipped addon uses it) |
| `SHA256_amd64`, `SHA256_arm64` | passes `ADDON_SHA256` to `install.sh`, which checks the download |
| `KEEP` | folders of a pinned managed install that hold data, not program (`models`): an update moves them into the new version |
| `PREFETCH` (`verified` or `unverified`) | the installer can fill and read the host's addon cache (below); `verified`: it checks what it takes from the cache against a checksum its vendor publishes, `unverified`: it has none |

`VERSION` is `latest` (the newest release when the addon is installed) or a pinned version. `UPDATE=managed` (the default) means
SwarmBox installs it again; `UPDATE=self` means the program updates itself with `UPDATE_CMD` and needs `VERSION=latest` (`claude update`).

**Not in the manifest, on purpose:**

- **How a command starts.** An addon that needs a shell function ships a `shell.sh`, which the box loads for every installed addon
  (OpenCode's adds `--auto` only for `opencode` and `opencode run`). An agent declares how it starts in its `agent/agent.conf` instead,
  and the box generates its function (below).
- **A page of its own:** `page.json` names its `port` (and the variable that changes it), the `name` of its address, and the `program` of the box that starts it again
  (`restart`) and gives a link for one device (`link URL TTL`, JSON with `link`). `door` says where the page tells whether a browser is let in: the gateway then lets
  in who comes through the login of the box. `connects`: true when `program connect start|status|off` turns on the way of its maker from another machine. It has its address as a preview has,
  and is in no list of previews: nobody stops it but the removal of the addon. The group `pages` of the core shows it to every client. `t3` has one.
- **Services, and MCP servers an addon offers:** the addon starts or installs them in `prepare.sh`.
- **Which other addon it needs:** an addon asks the APIs of the box ([core.md](core.md), [bots.md](bots.md)), never another addon.

**In the Web Studio** an addon is installed where it is used: a coding agent in Settings > Agents; `local-models`, `sysop` and `voice` on
their own page (a card at the top: state, version and policy, Install / Update now / Remove); any other addon under Settings > System.
`swarmbox addon list` lists them all.

## Who brings a new version

Three policies, one per kind of addon; the Web Studio shows each addon's (`updatePolicy`):

| Policy | Manifest | A new version comes | Shipped |
|---|---|---|---|
| `self` | `UPDATE=self`, `VERSION=latest` | from the program's own updater, whenever its vendor releases | `claude`, `antigravity` |
| `latest` | managed, `VERSION=latest` | from the box: at start and once a day `refresh` installs the newest release when its `newest.sh` sees one (`addons.auto_update`); `swarmbox addon install NAME --force` (Update in Settings) does it now | `codex`, `opencode`, `grok`, `copilot` |
| `image` | managed, pinned `VERSION` | with the image: after `swarmbox update`, the box start brings it by itself | `voice`, `sysop`, `local-models`, `t3` |

**A `latest` addon** is installed where SwarmBox puts it (its prefix in the workspace), so its program's own updater cannot work there
(Codex's ran `npm install -g` into `/usr/local`, root's: EACCES) and is turned off (Codex: `check_for_update_on_startup=false` in its
`MCP_ARGS`). The box brings the new release instead: `swarmbox addon update` runs each one's `newest.sh` with `ADDON_PREFIX` (the install
in use), which prints `INSTALLED NEWEST`; when the two differ it installs again with `--force`. `serve` runs it in the background after
step 12 and then once a day by the wall clock (`addons.auto_update=0`: never); a failure is a health line until a later refresh works, and
a box that cannot reach the registry skips it quietly. A forced install over a complete one is built in `.<version>.new.<pid>` beside it
and swapped in with two renames, so a running session keeps its files and a failed install leaves the old one in use.

**A pinned addon** is part of the box, installed on demand: its version and checksums are in the image, so "update" means "follow the
image". `swarmbox addon update` does it: for every installed pinned addon whose `current` is another version than the image names, it
installs that version, first moving the `KEEP` folders of the old one into it (gigabytes of models are not downloaded again; the
installers skip a model that is already there), then deletes the old version folder and prepares the addon. `serve` runs it in the
background at step 12, before the installs of `WITH`; at step 7 `prepare` leaves a behind addon alone (no service of it starts on files
that are about to be replaced), and `sync` prepares it when it is done, with the new version or, when the update failed, with the old one
(a health line says so). `swarmbox addon install NAME` of a behind addon is the same update (Update now in Settings), and `doctor` lists
it as `update pending` (`--fix` runs `sync`). The code of an addon (`lib/`) follows the image at every start anyway: its `prepare.sh`
copies it again when it differs, so a fix to it needs no new `VERSION`; a change to what the installer builds or downloads does.

### The addon cache: prefetch on the host, install without downloading

A box downloads its addons when it installs them (step 12 for `WITH`, or the first call): over a GiB for the six agents. Whoever makes
many boxes on one host, or a VM image that boots into a new box, can fetch that once, with no box and no workspace:

```
swarmbox addon prefetch --with              # the addons of WITH (or names: swarmbox addon prefetch claude codex)
```

**Where.** `host:$XDG_CACHE_HOME/swarmbox/addons/` (default `~/.cache/swarmbox/addons/`), one folder per addon, shared by every box of the
user. The command runs `swarmbox addon prefetch` in a throwaway container of `IMAGE` (`--image REF` for another), with that folder mounted
read-write and the box's user mapping (`keep-id`), so the files are the user's. When the folder exists and belongs to the user, a box created
afterwards gets it read-only at `box:/run/swarmbox-addon-cache` (`create-flags`); without it nothing changes. The mount is not in the
fingerprint: a box created before the prefetch does not see the cache until `swarmbox reset`.

**What.** `<name>/files/` is what the installer wrote in fetch mode, `<name>/SHA256SUMS` the checksum of each of those files, `<name>/meta`
(`KEY=VALUE`, read, never sourced) the addon, the version fetched (`files/version`), the version asked (`latest` or the pin), the
architecture, the libc, the time, the SwarmBox version that fetched it, the `PREFETCH` value and the manifest's `SHA256_<arch>`. Nothing in
it belongs to one box: the installer runs with a scratch `HOME` and a scratch `ADDON_PREFIX`, both thrown away, so no key, login, setting
or workspace file can reach it. An entry is written beside the old one and renamed into place when complete; a failed prefetch keeps the
old one. Only the image's manifests are prefetched; an addon without `PREFETCH` (`sysop`, `voice`, `local-models`, `t3`) has nothing to prefetch.

**The installer's side.** Two variables, beside `ADDON_PREFIX`, `ADDON_VERSION` and `ADDON_ARCH`:

| Variable | The installer |
|---|---|
| `ADDON_FETCH=DIR` (prefetch) | downloads and verifies what an install needs into `DIR`, writes `DIR/version` (the version it resolved, for `latest` too), installs nothing |
| `ADDON_CACHE=DIR` (install, read-only) | takes those files from `DIR` instead of the network, checks them as it checks a download, then installs as always |

`claude` keeps the program and the vendor's manifest; at install it checks the program against the manifest's SHA-256 and runs
`<program> install <cached version>`, the last step of the vendor's installer (the cached version as the target, also for `latest`: the
program then copies itself and asks the vendor a few KiB; any other target downloads that version). `antigravity` keeps the manifest and
the release and checks the SHA-512 again. `codex`, `opencode`, `grok` and `copilot` keep an npm cache (`npm/`): the install copies it into
its scratch cache, so the box's own cache stays as it was and the read-only one is never written, and runs `npm install --offline` of the
version fetched; npm checks every package against the registry's integrity. Each installer still writes only below `ADDON_PREFIX` (and
its own paths of an `UPDATE=self` addon).

**When the cache is used.** `swarmbox addon install` (and so step 12 and the first call) takes an entry only when all of these hold, and
otherwise says why in one line and downloads as before:

- the addon's manifest is the image's (a user-level manifest with the same name never reads the cache) and says `PREFETCH`;
- the entry is complete (`meta`, `SHA256SUMS`, `files/version`) and was fetched for this addon, architecture and libc;
- a pinned version: the entry holds that version, fetched with the same `SHA256_<arch>`; age does not matter;
- `latest`: the entry is no older than `addons.cache_max_age` days (default 30, `0` never uses it). The cache speeds up an install, it pins
  nothing: an older entry is downloaded again, `install --force` (Update in the Web Studio) never takes it and gets the newest release,
  and `claude` and `agy` update themselves afterwards as they always do;
- `PREFETCH=unverified` (no checksum from the vendor): the entry was fetched by this SwarmBox version;
- every file matches `SHA256SUMS` (a partial or corrupt entry is not used).

Then the installer checks the vendor's checksum again. When the install from the cache fails all the same, `swarmbox-addon` runs the
installer once more without it: a cache never fails an install that a download would not.

**Trust.** The cache belongs to the box's user, as the workspace does; the box only reads it. The checksums of `SHA256SUMS`, and the vendor's
checksum kept in the entry, catch a partial or damaged file, not a hostile one: whoever can write the cache can write both. That is the same
trust as the user's own files, and why the folder must belong to that user. An addon whose vendor publishes no checksum has nothing to check
beyond `SHA256SUMS`, so it is used only when the same SwarmBox version fetched it (its installer and manifest are then the ones that run);
the cost is a new download after every `swarmbox update`. No shipped addon is `unverified`.

**For image builders: prefetch, then image the disk.** On the builder VM, as the box's user, after the image is pulled:
`swarmbox addon prefetch --with` (or the names), then stop and image the disk. Each VM made from it creates its box with the cache, and step 12
installs those addons with no download for the ones fetched (a few KiB for Claude Code). An image older than `addons.cache_max_age` days still
works: its `latest` addons are downloaded as before.

### Locks, and the order of the start's installs

An install writes `<addons>/<name>/` (its version folder, the `current` link, `self/`), and a self-updating installer also writes its own
files in the workspace (`~/.local/bin/<command>`, `~/.local/share/<name>`); npm runs on a scratch cache of its own (`codex`, `opencode`,
`grok`, `copilot`). The shims and the index are written by `link`, which takes no lock. So two different addons never touch the same file,
and the locks are one per addon, in `/tmp/swarmbox/addons.locks/`:

| Lock | Held around | Keeps apart |
|---|---|---|
| `addon.<name>` | install, update (`sync`), `use`, `remove`, `doctor --fix` of `<name>` | two changes of the same addon (a first call from a shim and step 12, two shells) |
| `download.<n>` | the installer of an install that downloads (not one from the addon cache) | more than `addons.downloads` downloads at once (default 2: bandwidth, memory and disk of a small VM) |
| `prepare` | `prepare.sh` and the agent registry after an install | two installs that end together rewriting `agents.json` or a prepared file at once |

Step 12 (`swarmbox-addon startup`) runs `sync`, then every addon of `WITH` at once in its own subshell, each with its output kept apart and
written to `serve.log` whole when it ends, and its progress in the record `addons.json` ([design.md](design.md), "Step 12 and its record").
A first call from a shim while step 12 installs that addon waits for its lock only, not for the whole queue.

## Agent addons

An addon is a coding agent **if and only if it has `agent/agent.conf`**. Only installed agent addons exist for SwarmBox: there is no list
of agents without an addon, and a CLI installed by hand is a plain program until it gets one. Every part of SwarmBox (shell, Web Studio,
cockpit, `swarmbox-tabs`, pins, worktrees, state, usage, power, the sysop) reads the declaration through the agent registry; **generic code
never names an agent**, and `tests/fast/test_guard_agents.py` fails on an agent id or alias written outside `container/addons/<id>/agent/`.
Adding an agent is one folder: see "Adding an agent" in [CONTRIBUTING.md](../../CONTRIBUTING.md#adding-an-agent).

The principles:

1. **Terminal signals first, identity second.** Whether a tab is a full-screen program, busy, blocked or in a dialog comes from the
   terminal: the alternate screen and mouse modes the program sets (`container/core/terminals/output.mjs`), and the state it reports
   with OSC 7501. The declaration only tunes (timings) and fills gaps (a screen adapter when there is no OSC 7501).
2. **Declared once, read everywhere.** `agent.conf` is the only source.
3. **One resolver per language** (`swarmbox_agents.py`, `container/api/agents.mjs`), fed by the same files and checked against the same vectors
   (`tests/support/fixtures/agents/cases.json`).
4. **Unknown degrades safely:** a generic icon and colour, state `unknown`, and a conservative sysop policy (a prompt to an agent whose
   state cannot be read may answer a dialog, so it is a medium risk).
5. **Escape hatches are files in the addon** (the hooks below), never `if agent == ...` in generic code.

What stays in the core, never per agent: the PTY gateway and its resize masking, DEC 2026, OSC 7501 parsing, typing and the send lock,
pins, worktrees, the sysop's policy and risk rules (fed by the declarations), the status line renderer (`swarmbox-statusline`), the
settings seeding, and the box's MCP list (`swarmbox-mcp`).

### The registry

- `swarmbox_agents.py` (`/usr/local/lib/swarmbox`) and its command `swarmbox-agents` (`list`, `get ID`, `resolve NAME`, `default`,
  `generate`, `sh`, `check DIR`, `seed DIR`). `generate` writes `/tmp/swarmbox/agents.json` at the `serve` addon step and after an install
  or a remove; the readers compute the registry from the manifests on every read (cached while no manifest changes, at most 5 s for
  `installed`), so `agents.json` is a convenience for people and shells, never a cache that can be stale.
- `container/api/agents.mjs`, its twin in Node, for the core, the Chat and the bots. A client never runs addon code: it gets the agents, what each
  one can do and its icon from the core's group `agents`.
- `swarmbox-agents sh` prints one shell function per installed agent, which `bashrc.sh` evaluates; each goes through `_sb_agent_run`
  (passthrough subcommands get no words, a one-shot call gets no worktree guard, then the guard, the auto-approve words and variables,
  the MCP words, the repository context). An addon `shell.sh` that defines the function wins (OpenCode's).

### agent.conf

The file is read, never run: `KEY=value` lines, the value optionally in double quotes, no `"`, `$`, backslash or backtick inside; lists
are words separated by spaces; blank lines and `#` comments are skipped. An unknown key is ignored at run time and reported by the check.
Every key but `ID` is optional. The keys (`KEYS` in `swarmbox_agents.py`):

| Key | What it is | Default |
|---|---|---|
| `SCHEMA` | the format's version; a newer one than the box reads is an error | 1 |
| `ID` | the agent's id: what pins, labels and the UI store (`agy` for the addon `antigravity`); not `shell`, `yolo` or `sysop` | required |
| `CMD` | its command, one of the addon's `COMMANDS` | the id |
| `LABEL`, `COLOR` | its name in the UI, its card colour (`#rrggbb`) | the id, the theme's |
| `ALIASES` | other names: the `app` it reports with OSC 7501 (`claude-code`), process names (the addon name and the command are aliases already) | none |
| `YOLO_ARGS` | the auto-approve words | none |
| `YOLO_ENV` | `NAME=value` variables it starts with in auto-approve mode; a variable the environment already has keeps its value | none |
| `MCP_ARGS` | the words that give it the box's MCP servers, always passed (`{mcp_file}`, `{home}`) | none |
| `CONTEXT_ARGS` | the words that hand it the sysop's repository digest of the commit it starts on, only when that file exists: `{context_file}` the file, `{context_dir}` a folder holding it as `AGENTS.md`, `{context_toml}` its text as a TOML string | none: no context |
| `PASSTHROUGH` | subcommands that get none of the words above | none |
| `PRINT_FLAGS` | flags or subcommands of a one-shot call: no worktree guard | none |
| `RESUME_ARGS`, `RESUME_FAST_FAIL_S`, `RESUME_SCOPE` | how a pin resumes the last conversation; a resume that fails within that many seconds says so in the tab and starts fresh; `cwd` or `global` (shown, changes no behaviour) | no resume, 4, `cwd` |
| `IDLE_MSG` | a regular expression (whole `msg`, any case): a `working` it reports with that `msg` is read as `idle`; the numbers in the `msg`, added up, are `background` (Claude Code: a turn over that left a shell or monitor running) | none |
| `RESERVED_PREFIXES` | first characters of a text that are commands for it, never a prompt | `/ !` |
| `ANSWER_ALLOW`, `ANSWER_DENY` | the keys (hc key names) that answer its permission dialog from the Allow / Cancel card | none: answer in its terminal |
| `TERM_*` | its terminal profile over the core's `tui` one: `TERM_RESIZE_QUIET_MS`, `TERM_RESIZE_CAP_MS`, `TERM_RESIZE_CLIENT_FALLBACK_MS`, `TERM_HYDRATE_GAP_MS`, `TERM_HYDRATE_MIN_BYTES`, `TERM_HYDRATE_FLUSH_MS`, `TERM_HYDRATE_CAP_MS`, `TERM_LATE_REDRAW_MS`, `TERM_SETTLE_MS`, the smart-copy glyphs `TERM_COPY_PROMPT_GLYPHS`, `TERM_COPY_GUTTER_GLYPHS`, and `TERM_IMAGE_PASTE` (`path` or `none`) | `TERM_DEFAULTS` |
| `HISTORY`, `HISTORY_FILE`, `HISTORY_FILE_ENV`, `HISTORY_FIELDS` | its prompt history as JSONL (`jsonl`), the file under the home, the variable that names its folder instead, and the four keys of folder, session, text and time: what the sysop names a tab after | none |
| `REPLY`, `REPLY_DIR`, `REPLY_DIR_ENV` | the format of its transcript (`claude-jsonl` or `codex-rollout`), its folder under the home, and the variable that stands for that folder: the last answer on the Studio's agent card ([sidebar-order.md](sidebar-order.md)) | none: the card shows the status line |
| `NAMER`, `NAMER_MODEL` | the sysop's tab namer, a one-shot call (`{prompt}`, `{system_prompt}`, `{model}`), and its model | not a namer |
| `DIGEST`, `DIGEST_MODEL` | the one-shot call that writes the repository digest (same placeholders), and its model | not a digest writer |
| `BRAIN_MODELS`, `MODEL` | the models offered when the sysop thinks with it, and the default one. Declared only by an agent whose `chat.mjs` has `closed` ([chat-mode.md](chat-mode.md), "A closed agent") | cannot be the sysop's brain |
| `BRAIN_LOGIN_FAILURE` | a regular expression of what it says that means "not logged in" | Claude's words |
| `BRAIN_SIGN_IN` | the file of its own sign-in (under the home) that a closed one gets a copy of when it has no key. Only for a login that a second copy does not break (no refresh token that rotates) | none is copied |
| `BRAIN_CONNECT`, `BRAIN_CONNECT_TOKEN`, `BRAIN_CONNECT_ENV` | the browser login of Sysop > Connect: a command that prints a long-lived token once the user authorized it, the regular expression of that token, and the variable it goes in | none |
| `LOGIN_HINT` | what to tell the user when it is not logged in | none |
| `AUTH_DEVICE_CMD` | a device-code login command (prints a URL and a code, waits for the browser) | none |
| `AUTH_OAUTH_CMD`, `AUTH_OAUTH_ENTER` | a login command that opens a browser login and writes its own login file; `1`: press Enter once before the link shows | none, 0 |
| `AUTH_CUSTOM_CONFIG` | its config file (under the home) where an OpenAI-compatible server's URL, model and key are saved | none |
| `AUTH_ORDER` | its place in the list of agents to log in | 999 |
| `SECRET_ENV`, `SECRET_FILES` | its login: variables and files (under the home) the sysop rates as secrets. A file shared with other state is `PATH:KEY,KEY` (copilot's `.copilot/config.json:authTokens,loggedInUsers,lastLoggedInUser`): the login is there while the first key holds something, and Disconnect removes those keys and keeps the rest | none |
| `SETTINGS_FILE` | its settings file (under the home), where `agent/settings.json` is seeded | none |

The logins of the `AUTH_*` and `BRAIN_CONNECT*` keys are one store per agent (`swarmbox_agent_auth.py`), which serves the agent's tabs
and, when that agent is the sysop's brain, the brain.

Who declares what among the six: every agent declares `RESUME_ARGS` (`--continue`, Codex `resume --last`). `claude` and `agy` are the
sysop's namers, digest writers and brains. All six report their state
(OSC 7501), which `swarmbox-tabs` passes on. Only `claude` declares `ANSWER_*` keys. Every agent gets the box's MCP servers from its `agent/mcp.sh` ([mcp.md](mcp.md)).

### Hooks

Files in `agent/` (`HOOKS` in `swarmbox_agents.py`). A Python hook is loaded by path with `importlib` (`swarmbox_agents.hook(id, name)`);
one that fails to import is treated as absent and logged.

| File | Signature | Used by | Default when absent |
|---|---|---|---|
| `icon.svg` | its 16x16 icon, one `<svg>`, at most 16 KiB, no script | Web Studio | a generic icon |
| `settings.json` | default settings, seeded once into `SETTINGS_FILE` (`{home}`, `{addon_dir}`); a key the user has wins, a default the user removed stays removed | `swarmbox-agents seed` | none |
| `mcp.sh` | run with `SWARMBOX_MCP_FILE` (the box's list, or the agent's own `mcp-agents/<id>.json`); writes it in the agent's format | `swarmbox-addon prepare` | no box MCP servers |
| `trust.sh` | `trust.sh DIR`: trusts the folder a session starts in, in the agent's own list, in auto-approve mode only (after the worktree guard) | the generated function | the agent asks, if it does |
| `screen.py` | `state(rows)` -> `dialog`, `busy`, `idle` or `unknown`; optional `detect(rows)` (is this its screen), `input_box(rows, lenient=False)` -> the text in its input box or `None`, `submitted(rows, tail)` -> `True`, `False` or `None`, `ready(rows)` -> `False` while a message would be lost | `swarmbox-tabs`, the sysop, when no OSC 7501 state | state `unknown`, submit unverified |
| `history.py` | `messages(cwd, home, now)` -> the texts of the user's prompts of the latest session in `cwd`, oldest first | the sysop's tab namer | `HISTORY*`, else the redacted screen |
| `usage.py` | `sources(home, env)`, `records(source, home, env)` (below) | `swarmbox usage` | the agent is not counted |
| `chat.mjs` | the agent in the Chat: a function that takes the kit and returns its adapter ([chat-mode.md](chat-mode.md)) | the chat engine | terminal only |
| `power.py` | `event(payload)` -> `{"session", ...what changed: "end", "monitor", "cron", "uncron", "wakeup", "monitors", "crons"}` or `None`, from one event of the agent's own hooks; ids, kinds, cron expressions and times only | `swarmbox power hook ID` | only the inferred wait of `background` |

`statusline.sh`, `terminal.mjs` and an `agent/shell.sh` are recognised names in the registry's `hooks` flags; no shipped agent has
them, and nothing runs them (the status line is `swarmbox-statusline` for every agent; an addon's root `shell.sh` is the shell function).

`swarmbox-addon prepare` runs, for each installed agent, `agent/mcp.sh`, then the seeding of `agent/settings.json`, then the addon's
`prepare.sh`.

### Usage adapters

Every agent keeps the tokens it spent in its own transcripts, in its own format, and forgets them on its own schedule. The core owns the
ledger (`swarmbox usage`, [usage.md](usage.md)): a SQLite file where every request is copied once, with the folder and branch it ran in,
so the history outlives the agent's cleanup, the worktree and the addon. How to read an agent is the adapter's job, and only its job.

`sources(home, env)` names the transcripts: each is read whole, and only when it changed (its size and time, and those of a SQLite `-wal`
beside it), so a source must change when a request is added to it. `records(source, home, env)` gives the requests of that source, each
a dict:

| Key | Required | What |
|---|---|---|
| `id` | yes | unique among the agent's records and the same every time the source is read (a message id; the session and the line) |
| `session`, `cwd` | yes | the session, and the folder it started in (a worktree's subfolder counts for the worktree) |
| `ts` | yes | when the request was made: ISO 8601, or seconds since the epoch |
| `model` | yes | the model's id as the vendor's prices name it (drop an effort level) |
| `input`, `output`, `cache_read` | yes | the tokens: input **not** counting the cache reads; output counting thinking (billed as output) |
| `cache_write_5m`, `cache_write_1h` | no | tokens written to the prompt cache, by how long they live |
| `branch` | no | the git branch; when absent, the core reads the one checked out in the folder |
| `speed`, `geo`, `web_search` | no | `fast` mode, the inference region (`us`), the server-side web searches: they change the price |

A record read again from the same source replaces itself; one with the id of a record from another source changes nothing. **The
adapter only reads:** it never writes to the agent's files, opens a database read-only, and skips what it cannot parse instead of failing.
A newer agent that changes the format makes the adapter give no records: `swarmbox doctor` flags an agent
whose transcripts changed this week but gave none. Its tests are fixtures in the agent's own format (`tests/fast/test_usage.py`).

| Agent | Sources | Measured |
|---|---|---|
| Claude Code | `$CLAUDE_CONFIG_DIR/projects/**/*.jsonl` | the `usage` of each assistant message |
| Codex | `$CODEX_HOME/sessions/**/rollout-*.jsonl` | the growth of `total_token_usage` between `token_count` events |
| Antigravity (agy) | `~/.gemini/antigravity-cli/conversations/*.db` | the protobuf metadata of each model response |
| OpenCode | `~/.local/share/opencode/opencode.db` | the `tokens` of each assistant `session_message` |
| Grok | `$GROK_HOME/sessions/*/*/usage.json` | each model's part of each turn: grok writes no record per request |
| GitHub Copilot | `$COPILOT_HOME/session-state/*/events.jsonl` | each `session.usage_record` event, one per model call |

### Which agent runs

**Detection order** (`detect`, one function in each language): the OSC 7501 `app` the terminal reports, then its foreground process name,
then the `swarmbox.agent` label, trusted only when the terminal is not a bare login shell and its agent did
not end (the shell that takes its place is then in front); never the tab name. "Live" detection (auto-pins)
stops after the first two.

**The default agent** (`default_agent`): the setting `AGENT` of the box, or the host's, when it names an installed agent, else the first agent of `WITH`, else the first installed agent, else none. The host
passes `AGENT` and `WITH` raw; the box resolves them. `yolo`, New agent, worktree open and the sysop all take this answer.

**Pseudo-agents** are built into the resolver, not declared: `shell` (a login shell), `yolo` (the default agent, resolved at launch; what
is persisted is the real id) and the role `sysop`.

**Claude Code's dialogs are menus** (measured with 2.1, its folder-trust dialog in a pty): a typed letter does nothing, Enter confirms the
highlighted option, a number key picks its option and Esc cancels. So its `ANSWER_ALLOW` is `1` and `ANSWER_DENY` is `esc`; a card that
typed `y`/`n` and Enter would allow a request on Cancel. In its dialogs the selected option is the one with `❯` in the text, with no marker.

## Checks

- `swarmbox addon check [DIR]` reads the manifests of both levels (or only `DIR`), checks the manifest rules and lints `install.sh`;
  for an addon with `agent/` it runs the agent check.
- `swarmbox addon check DIR` checks `agent/`: the format, every key known and well-formed, `ID` not a built-in name, `CMD` one of the
  addon's `COMMANDS`, templates with known placeholders only, `HISTORY=jsonl` with its file and four fields, `icon.svg` small and
  script-free, each Python hook defining its functions, `settings.json` a JSON object with a `SETTINGS_FILE`.

## What an addon asks of the box

An addon that acts on the box is a client of it, as the pages are: it asks the core by its socket (`swarmbox_core.py` for Python) for the
sessions and their events, and the command `swarmbox-tabs` types and reads a terminal ([design.md](design.md#the-tabs)). A bot is asked for
something by the [bots service](bots.md), never by its addon's name. What is risky and what to refuse belongs to the addon that acts (the
Sysop: [sysop.md](sysop.md)).

## Typing into a tab

Text and its Enter are sent as **separate steps with a 150 ms pause**: a terminal program such as Claude Code takes a fast burst for a
paste, and an Enter in the same burst becomes a line break. Measured with Claude Code: text and Enter in one burst submitted 0 of 4
prompts of 600 characters (short prompts hide it); 50 ms was the smallest pause that passed, and 150 ms is three times that.
An agent may still take in the text after those 150 ms: Codex 0.180 left every message of more than about a hundred characters in its box, with a
line break at its end. So the Enter to an agent also waits until its screen has stood still for 0.3 s (2 s at most), and a text of more than 400
characters goes to it as one paste (mode 2004), when its program asked for pastes and the text is not a command of it. Measured with Claude Code,
Codex, grok, Copilot and Antigravity, texts of 6 to 6000 characters, one line and thirteen: 100 of 100 sent, each in less than 4 s.

An agent whose `screen.py` reads its input box is also looked at before the Enter: when the text is not in the box, a notice is over it (OpenCode's
"What's new" was one) and took the keys, so Enter is not pressed and the send is refused as `dialog_open`.

There is one place that types, `swarmbox-tabs` (`PAUSE`, `DRAWN_S`, `PASTE_OVER`), and everything goes through it: `swarmbox session send`, a button of a page, the Sysop.

A tab is **read as filtered text**: the text of the terminal with the secrets removed, then markers for what it shows highlighted
(`[sel]` reverse video, `[bg]` a coloured background, `[err]` red), each line cut at 1000 characters. Text comes first because it is exact
(a hash, a path or a number must be copied right), cheap and testable, and the secrets filter works on text.

## Why voice is an input only

`voice` only hears: it turns audio into text and gives it back to who sent the audio. It never acts on a tab and does not know where the text goes:
the page or the phone does, and the person sees the text before it is sent. One place decides what a bot may do with it (the bot and its policy).

**No image of a tab.** A model that sees an image can read layout and colour, but the text stays the interface: an image read can get a
character wrong, the secrets filter cannot work on pixels, an image costs more tokens and time per step, returning one over MCP depends on
the brain accepting it, and text is easy to test. If a sysop ever needs one (full-screen programs it cannot read), it must be drawn by
SwarmBox from the filtered text and its markers, never captured from the real screen, so the secrets stay removed.
