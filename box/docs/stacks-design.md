# Stacks: a reproducible environment per project (design)

Status: **design, with phase 1 implemented** (2026-11-30). It replaces the idea of one addon per language toolchain with
one mechanism that any project uses to declare what it needs. The spike that decided it is in section 14.

## 1. The problem

The box runs agents in auto-approve mode inside one persistent container. They can install anything with `sudo`, but
what they install that way is lost at the next `reset`, is the same version for every project, and differs from CI.

The addon model ([addons-design.md](addons-design.md)) works well for what only SwarmBox can do: agents, the sysop, voice.
For language toolchains it does not scale:

- every stack becomes SwarmBox's work (checksums, version bumps, an `install.sh` each);
- the version belongs to the project, not to SwarmBox. `go` gets this right only because Go's `GOTOOLCHAIN=auto` follows
  `go.mod`; `poetry` follows the lock for dependencies but not the Python version; Flutter has no such mechanism;
- some needs are not a binary at all: the Android SDK, an emulator image, GTK headers for a Linux desktop build.

## 2. Goals

1. **The project declares, the box provides.** A project says "Flutter 3.50, Java 21, Android 36, an emulator". SwarmBox
   knows no stack.
2. **Same declaration, same bits**: in the box, in a hermetic test container, in CI, on macOS.
3. **Any stack**, including system libraries and SDKs, not only language toolchains.
4. **Agents just work**: an agent started in a project, or a command it runs there, sees that project's programs, without
   knowing Nix.
5. **Many projects and versions side by side** in one box, shared on disk.
6. **Safe by default**: a cloned repository cannot run code when an agent enters it until it is trusted.

Not goals: replacing addons for agents and box services; managing secrets; building release artifacts (CI does).

## 3. The solution in one picture

```
project/                      devenv.nix · devenv.yaml · devenv.lock · .envrc        ← the project declares (in git)
   │
swarmbox-stack                init · add · remove · trust · build · info · doctor · gc ← thin CLI (this design)
   │
activation                    interactive: direnv prompt hook                        ← per folder, automatic
                              agents: BASH_ENV hook (cached, guarded)
   │
devenv · direnv · nix-direnv  pinned, in a SwarmBox profile under /nix
   │
Nix (single user)             /nix on the volume <box>-nix, binary cache cache.nixos.org ← persistent, shared by all projects
```

| Layer | Choice | Why |
|---|---|---|
| Substrate | **Nix** | Content-addressed and hermetic: pins SDKs, emulators and system libraries by hash, which no version manager does. One declaration can also build the test image and run in CI. |
| Project format | **devenv** | A readable Nix front-end with language and Android modules, tasks and processes; its lock pins every input. |
| Per-folder activation | **direnv + nix-direnv** | The de facto standard; cached shells and garbage-collector roots per project. |
| Glue | **`swarmbox-stack`** + a shell hook | What only SwarmBox knows: the volume, the trust policy, agents' non-interactive shells, the Studio. |

## 4. Why Nix and devenv, not mise

Both were tried in the box (section 14).

| | mise | Nix + devenv |
|---|---|---|
| Toolchain pinned with checksums | yes (lockfile, verified) | yes (by hash) |
| Flutter, Java | yes | yes (nixpkgs `flutterPackages.v3_50`, `jdk21`) |
| Android SDK | cmdline-tools by a generic `http` entry; platforms and build-tools downloaded by Gradle at build time (SHA1 only) | **the whole SDK** (platforms, build-tools, NDK, CMake, emulator, system image) composed and pinned; read-only, Gradle downloads nothing |
| System libraries (GTK, clang) for a Linux desktop build | no | **yes** (`flutter doctor`: Linux toolchain ✓) |
| Same declaration for a test image and CI | the lock only | the same closure (devenv can build an OCI image) |
| Cost | small, fast | bigger store, first evaluation slower; learning curve, hidden by `swarmbox-stack` |

mise remains a fine program a project may use on its own. It is not the platform mechanism.

## 5. Where Nix lives

- **Single-user Nix**, owned by the box user. There is no daemon: the box is one user and already an isolation boundary.
- **`/nix` is a volume**, `<box>-nix`, like `<box>-containers`: it survives `reset` and image updates, and one copy of
  each package serves every project and worktree. The image creates `/nix` owned by `agent`, so a new volume is
  initialised with that owner; the entrypoint repairs the owner of the top folder if a volume comes back unwritable.
- **Installed on first use, not in the image.** `swarmbox-stack setup` (run by any subcommand when needed) downloads
  the pinned Nix release, checks its SHA-256 before unpacking, and installs it into `/nix`. The image stays the same
  size for people who never use stacks. Pins: `container/stack/pins.conf`.
- **Configuration** in `/etc/nix/nix.conf` of the image: `sandbox = false`, `experimental-features = nix-command flakes`,
  the default binary cache. **The build sandbox cannot work in the box**: Podman's default seccomp profile refuses
  `sethostname` without `CAP_SYS_ADMIN`, even inside a new user namespace (checked at the box level, not only nested).
  Almost everything is substituted from the binary cache; the few local builds (devenv's shell) run unsandboxed, inside
  the box. Granting `CAP_SYS_ADMIN` or a custom seccomp profile to the box would weaken it for every user: refused.
- **The stack programs** (devenv, direnv, nix-direnv) are installed into a SwarmBox profile, `/nix/var/swarmbox/profile`, from a
  pinned nixpkgs revision. Its `bin` goes on `PATH` in every shell. Keeping it beside the store means a deleted volume
  never leaves a dangling profile in the workspace.

## 6. The project format

A project has, in git:

| File | Written by | Role |
|---|---|---|
| `devenv.nix` | `swarmbox-stack init`, then you or an agent | what the environment contains |
| `devenv.yaml` | `init` | inputs (nixpkgs revision), unfree packages allowed |
| `devenv.lock` | devenv | exact revisions of the inputs: the reproducibility |
| `.envrc` | `init` | `use devenv` for direnv |

`init` writes a **managed block** in `devenv.nix`, which `add` and `remove` edit and nothing else:

```nix
{ pkgs, ... }: {
  # swarmbox-stack: packages (managed by `swarmbox-stack add/remove`; edit freely outside this block)
  packages = [
    pkgs.jq
  ];
  # swarmbox-stack: end
}
```

The default, `empty`, is not really a recipe: it is the base format (the managed block, the inputs, `.envrc`). Any stack
starts there: `add <package>` takes any of the nixpkgs packages, and one line of `devenv.nix` turns on a language
(`languages.go.enable = true;`, `languages.javascript.package = pkgs.nodejs_22;`), which an agent writes when asked.

A **recipe** exists only when it carries knowledge that is not obvious: versions that must match each other, parts that
do not fit in `packages`, integration with the box. Today that is `flutter`: Flutter from a second nixpkgs input (the
default one lags behind Flutter releases); the platform, build-tools, NDK and CMake versions Flutter's Gradle build asks
for, so Gradle never tries to download into the read-only SDK; the emulator off by default (5 GB, needs KVM); the box's
Chromium for web. A recipe that would be one `languages.x.enable` line does not get in: it adds upkeep and no knowledge.
A recipe is a folder with a `devenv.nix`, a `devenv.yaml` and an optional `AGENTS.md` fragment; no code.

`init` adds an `## Environment (SwarmBox stack)` section to the project's `AGENTS.md` (created if missing) so an agent
learns what is there and how to change it.

## 7. Activation

### 7.1 Interactive shells

`bashrc.sh` runs `direnv hook bash` when the SwarmBox profile has direnv. `cd` into a project loads it; leaving unloads.

A load is silent. devenv's `--quiet` silences its logs but not the progress lines of its tasks (`• Running devenv:enterShell`),
so the `.envrc` that `init` writes also drops those lines, and only those: an error (a broken `devenv.nix`) still shows.
`swarmbox-stack build` sets `SWARMBOX_STACK_VERBOSE`, which shows everything. A load that takes longer (a rebuild after
`devenv.lock` changed) is announced by direnv after 20 s (`warn_timeout` in the `direnv.toml` that `setup` writes, and
rewrites while it is SwarmBox's own).

The first load of a shell that starts in a project (a Studio tab, an agent) runs before anything else shows, and in a folder devenv
has never evaluated it costs seconds (measured: 5.5 to 7 s for `mobile/` in a new worktree, then about 0.2 s). devenv's cache cannot
be carried from the main checkout: it is keyed by the project's absolute path (copying `.devenv` saves nothing). So `bashrc.sh`, on
a terminal and inside a project, shows a line after 1 s, `Loading the environment of mobile/ (devenv)... 3s`, and erases it when the
load ends, before the agent writes anything. In a tab of the box (`HC_TERMINAL_ID`) it also leaves `$SB_RUN_DIR/stack-loading/<tab>`
(`<project>\t<start>`) meanwhile; the Web Studio's snapshot carries the live tabs that have one (`stack_loading`, `stack-loading.mjs`)
and covers that terminal with its own loader (the SwarmBox emblem, `Loading the environment of mobile/`, the seconds), while the tab's
card says `STARTING · loading stack · 3s`. In such a tab the line starts 2 s after the mark (`SWARMBOX_STACK_LINE_DELAY`): the
Studio reads the marks at its 0.6 s poll, so it goes straight to its loader and the line, under it, never flashes first; a view of the
tab without that loader (an attach) still gets the line. A mark older than 10 minutes, or of a tab that is gone, is ignored.

### 7.2 Agents and other commands without a terminal

Agents run their tool calls as `bash -c ...` (non-interactive), where no prompt hook runs. `bashrc.sh` exports
`BASH_ENV=/usr/local/lib/swarmbox/stack-env.sh` once the stack programs exist, so every such bash loads the environment of
the folder it starts in. The hook (`container/config/stack-env.sh`) follows these rules, each with a test:

1. **No re-entry.** direnv evaluates `.envrc` with bash, which reads `BASH_ENV`, which would run direnv again. In the
   spike this recursion became a fork bomb that froze the whole WSL2 VM. A guard variable stops it, and direnv itself
   is run with `BASH_ENV` empty.
2. Interactive shells are left to the prompt hook.
3. **No `.envrc` up the tree: no process at all**, only shell tests. An environment inherited from a project is
   unloaded there.
4. **direnv decides what loads**: an `.envrc` that was not allowed loads nothing.
5. **Cache.** A full direnv evaluation costs about 130 ms, paid on every agent command. The hook caches the result of a
   fresh load, keyed by the project folder, `PATH`, and the size and time of `.envrc`, `devenv.nix`, `devenv.yaml`,
   `devenv.lock`, `devenv.local.nix`, `.env` and the direnv allow list. Measured: **3.1 ms per command** in a project,
   0.8 ms outside one (the bare `bash -c` costs 0.8 ms), 139 ms once after a change. An inherited environment
   (`DIRENV_DIR` set) skips the cache and asks direnv, whose answer depends on what was inherited (3.3 ms when nothing
   changed).

One bash rule matters: a top-level bash (`SHLVL` below 2) whose standard input is a socket believes it was started by
rshd or sshd, reads `~/.bashrc` and **skips `BASH_ENV`**. Agents started from a box shell inherit `SHLVL` of 1 or more, so their
commands are not top-level; a program that starts agents from a clean environment must keep `SHLVL` (or give them a
non-socket standard input). The hook also runs direnv with standard input from `/dev/null`, so a prompt inside an
`.envrc` can never hang an agent's command.

A command that `cd`s into another project inside one `bash -c` keeps the first environment: the hook runs once per
bash. Agents start a bash per tool call, so this is the rare case; `direnv exec <dir> <cmd>` covers it.

### 7.3 Starting an agent

An agent started in a folder (Studio tab, cockpit, `yolo`, the sysop) inherits `BASH_ENV` from the shell that starts it
and finds its programs on the first command. A first activation of a never-built environment can take minutes (downloads);
section 9 removes that wait from the agent's path.

## 8. Trust

`.envrc` and `devenv.nix` run code when the environment loads. The policy:

- `swarmbox-stack init` marks the project it creates as trusted (`direnv allow`).
- A cloned project loads nothing until `swarmbox-stack trust` (after `swarmbox-stack info` shows what it declares).
  Agents in auto-approve mode can run that command, as they can run anything; the protection is against *entering* a
  folder silently, which is what a hostile repository relies on.
- `swarmbox-stack untrust` revokes and clears the hook's cache for that project.
- **A new worktree** is a new folder, which direnv has never seen. `swarmbox-worktree create` calls `swarmbox-stack adopt
  SRC DST`: each project of the worktree whose counterpart in the source checkout is trusted, with the same `.envrc`,
  `devenv.nix`, `devenv.yaml`, `devenv.lock` and `devenv.local.nix`, is trusted too, since it is the code already allowed.
  A project whose files differ in the branch, or that is new in it, stays untrusted; the result says why.
- **A part of a repository** (`mobile/` with its own stack) is offered under its repository in the Web Studio's New agent
  picker; a worktree made from it starts its agent in the same part (`start_path` of `swarmbox-worktree create`).
- **Settings > Stacks lists what the worktree list lists.** Its candidate folders under the worktree root come from
  `swarmbox-worktree scan`, which sorts each `<root>/<repo>/<folder>` (older than a minute, so one being made is left alone):
  a worktree git knows that lost its record in `.meta` gets it back (so the Studio's worktree list shows it again, with merge
  and remove), and a folder git does not know as a worktree is an *orphan* (what a removal left). A project in an orphan is
  marked `orphan` and cannot be trusted; *Remove folder* (`POST /api/stacks/orphan`, `swarmbox-worktree remove-orphan`)
  deletes that folder, an orphan one only, and its pins.
- Phase 2: the sysop rates `swarmbox-stack trust` and `direnv allow` as a risky action (it already rates `BASH_ENV` as
  a hook variable).

## 9. Ready before the agent needs it

`swarmbox-stack build [dir]` realises the environment and prints progress. `init` and `trust` run it. Phase 2 adds:
publishing `stack.*` events on the bus (`stack.building`, `stack.ready`, `stack.failed`, with the project and the
progress), a background build when `devenv.lock` changes, and the Studio showing the state on the project.

## 10. Disk

The Flutter + Android environment of the spike took 23 GB of store (4.3 GB system image, 0.9 GB emulator, two SDK
compositions), plus 3.4 GB of Gradle cache in the workspace. So:

- the Flutter recipe leaves the emulator and its system image off (`android.emulator.enable` and
  `android.systemImages.enable` in `devenv.nix` turn them on);
- nix-direnv keeps a garbage-collector root per project (`.devenv/gc`), so `swarmbox-stack gc` (`nix store gc`, then
  `nix store optimise`) removes only what no project uses;
- `doctor` reports the store size and free space.

## 11. The Flutter recipe

Spike result (devenv Android module, nested container): `flutter create`, `flutter test` and `flutter build apk --debug`
(114 s) work with an SDK that is read-only in the store; the Linux desktop toolchain is complete. The recipe:

- Flutter from `flutterPackages.v3_50` of a nixpkgs-unstable input (the default devenv nixpkgs had 3.47), pinned by the lock;
- Android: platform 36, build-tools 36.0.0, NDK 28.2.13676358, CMake 3.22.1 (what Flutter 3.50's Gradle build asks
  for, so Gradle downloads nothing), x86_64 ABI;
- `CHROME_EXECUTABLE=/usr/bin/chromium` for `flutter run -d chrome` and web tests;
- **no telemetry**: `FLUTTER_SUPPRESS_ANALYTICS=true` (Flutter reports even on a bot when it detects an AI agent), and Dart's
  opt-out written once on the first load (`dart --disable-analytics`: `flutter --disable-analytics` leaves the shared file
  `~/.dart-tool/dart-flutter-telemetry.config` reporting);
- the emulator and a system image only when `android.emulator.enable` and `android.systemImages.enable` are set, and
  useful only when the box has `/dev/kvm` ([kvm.md](kvm.md)).

iOS stays outside the box: a macOS CI job with the same `devenv.lock`, then a remote Mac (phase 4).

## 12. `swarmbox-stack`

A stdlib Python script, like the other `swarmbox-*`. Every subcommand works on the current folder unless given one.

| Command | Does |
|---|---|
| `setup` | install Nix (pinned, checked) and the stack programs; idempotent; run by the others when needed |
| `init [RECIPE] [DIR]` | write the files of section 6, trust, build; refuses to overwrite an existing `devenv.nix` |
| `recipes` | list the recipes |
| `add PKG...` / `remove PKG...` | edit the managed block; checks each name exists in nixpkgs before writing |
| `trust` / `untrust` | allow or deny the project for direnv; `untrust` clears the hook cache |
| `build [DIR]` | realise the environment, with progress |
| `info [DIR]` | trusted or not, the declared packages and languages, and whether it is built |
| `doctor` | Nix, volume, programs, hook, cache, disk, KVM, with one fix per problem; `--json` for agents |
| `gc` | collect and deduplicate the store |
| `global search\|list\|add\|remove\|update\|refresh` | the packages of the whole box (below) |

Exit codes: 0 done, 1 failed, 2 usage, 3 not available here (no `/nix` volume, unsupported architecture).

### Updates

What `swarmbox-stack` writes carries a version, so an update of SwarmBox needs nobody to remember a command:

- **The box's own files** (`direnv.toml`, the nix-direnv link) have `CONFIG_VERSION`, stamped in `<state>/config-version`. The
  first command of a newer `swarmbox-stack` (any command, `doctor` and Settings › Stacks included) rewrites them when the stamp
  is older: no reinstall, no question. A change to those files bumps the constant.
- **A project's `.envrc`** is in git, so it is never rewritten behind anyone's back. It carries `# swarmbox-stack envrc vN`.
  `doctor` (warn), `info` and Settings › Stacks say when it is an older template; `swarmbox-stack upgrade` replaces it only
  when it is exactly one of the older templates (kept word for word in the CLI), keeps the project trusted when it was, and
  leaves the commit to you. An `.envrc` edited by hand is shown, never touched.

### Packages of the whole box

A third-party CLI that SwarmBox only puts on `PATH` (gcloud, gh, kubectl) was an addon with a pinned tarball, checksums
recorded by hand and a version that fell behind. It is now a nixpkgs package of the whole box (Settings › Packages,
`swarmbox-stack global`), which keeps one rule: SwarmBox ships what it integrates (addons), nixpkgs gives the rest.

- **Where.** A Nix profile of its own, `/nix/var/swarmbox/global`, beside the stack programs' profile and apart from it (an upgrade
  of one never touches the other). It is in the `/nix` volume, so it outlives a reset; the profile is the record of what is
  installed. `bashrc.sh` always puts its `bin` on `PATH`, below the addons and `~/.local/bin`; a project's environment still
  comes first in its folder.
- **The index.** The nixpkgs-unstable channel publishes `packages.json.br` with each release (about 10 MB; 420 MB of JSON once
  unpacked). Python has no brotli, so Node unpacks it, and the JSON is read as a stream (a whole parse took 2.7 GB of memory; the
  stream, 120 MB and 4.5 s) into a compact index in the cache: attribute, version, main program, description, only what
  installs here (not unfree, broken or insecure; built for this system). About 134,000 packages, 9 MB; a search reads it in
  0.1 s. Searching by the main program first is what finds `gcloud` in `google-cloud-sdk`.
- **Versions.** A package is installed from the exact nixpkgs revision of the index (`github:NixOS/nixpkgs/<rev>#<attr>`), so
  the version shown is the one installed. A package is outdated when the index has another version from another revision;
  `update` downloads a newer index (when the one it has is over an hour old) and installs those again. Every change builds
  first and only then touches the profile; a failure goes back to the generation it started from, and old generations are
  dropped so `gc` frees them.
- **Components.** Nixpkgs turns gcloud's own updater off. A component is added by name
  (`google-cloud-sdk.components.gke-gcloud-auth-plugin`): the profile element becomes an expression with `withExtraComponents`,
  built at the revision the gcloud already has, and `global-extras.json` beside the profile keeps its revision and components
  (an expression has no attribute path in the profile). `update` and `remove` keep them.

## 13. Changes, by part

| Part | Change |
|---|---|
| Host (`swarmbox-host`) | `-v <name>-nix:/nix` at creation, beside `<name>-containers`; `uninstall.md` names the volume |
| Image (`Dockerfile`) | `/nix` owned by `agent`; `/etc/nix/nix.conf`; `swarmbox-stack`, `stack-env.sh`, pins and recipes copied |
| Entrypoint | repair the owner of `/nix` when it is not writable (the same rule as the run folder) |
| `bashrc.sh` | the profile's `bin` on `PATH`; `direnv hook bash` in interactive shells; `BASH_ENV` exported for the others |
| Tests | fast: the CLI with fake `nix`, `devenv` and `direnv`; the hook's rules; the host flag. Slow: real Nix in a nested container |
| Docs | this design; [stacks.md](stacks.md), the user guide; `design.md` volumes |

## 14. The spike (2026-11-29/30)

All in nested Podman containers (`swarmbox-test-nix-*`) on a `swarmbox-test-slow` image (Debian trixie), WSL2 host,
32 cores. Nix 2.35.6, devenv 2.4.0, direnv 2.38.2, nix-direnv 3.2.0.

| # | Question | Result |
|---|---|---|
| S1 | Nix single-user in rootless nested Podman | installs in 3 s; **sandbox impossible** (seccomp, see 5); `sandbox = false` builds and substitutes fine |
| S2 | `/nix` on a volume survives a new container | yes, no reinstall; devenv + direnv into a profile in 5 s from the cache |
| S3 | per-folder activation for agents | works; untrusted `.envrc` refused; GC keeps project roots; **recursion trap found** (section 7.2); 130 ms per command uncached → 3.1 ms cached |
| S4 | devenv + Flutter + Android | SDK 36 + NDK + CMake + emulator + system image in 224 s; `flutter test` ✓; `flutter build apk --debug` ✓ in 114 s; Linux toolchain ✓; 23 GB store |
| S5 | Flutter version | nixpkgs-unstable has 3.50.1 (`flutterPackages.v3_50`) |
| E2E | the implemented code, real Nix, nested container | `setup` 16 s; `init flutter` 151 s (Flutter **3.50.1**, the SDK read-only in the store, Chromium set); agent commands: 3 ms each in the project, nothing outside it; `flutter test`, `build web` (25 s), `build apk --debug` (117 s), `build linux` (13 s) ✓; `add jq` ✓; an untrusted clone loads nothing, `trust` loads it, `untrust` stops it; one-line recipes for `node`, `python` (with uv), `go`, `java` (Gradle, Maven), `rust` ✓ (then dropped: section 6) |
| Slow test | `tests/slow/test_stack_real.py` on a box from the built image | setup, init, `add hello`, an agent's command finds `hello` only inside the project; `gc` after a `remove` deletes the package no project uses and keeps both projects working; doctor passes (69 s) |
| mise (earlier) | the alternative | Flutter 3.50.0 + Java + cmdline-tools by checksum; APK in 182 s with Gradle fetching the SDK; no system libraries |

The WSL2 VM froze twice during this work. The first time was the hook's recursion (section 7.2). The second came while
the E2E run collected garbage (`nix store gc`) at the same moment as an image build and a slow test, after about 60 GB written
in a few hours; the store volume and the box were intact afterwards. The likely cause is WSL2 itself: its VM may take up to
56 GB here, and page cache and disk growth under heavy I/O starve the Windows host. So heavy stack work (first builds,
`gc`) runs one at a time, and `docs/stacks.md` tells WSL2 users to cap the VM's memory.

Lesson for every nested test: `--pids-limit` and `--memory` are **ignored** in the nested Podman (no delegated cgroup
controllers), so a runaway reaches the host. Spike and slow-test containers run with `--ulimit nproc=...`, which holds
without cgroups, and under `timeout`.

## 15. Roadmap to the gold standard

| Phase | Content | State |
|---|---|---|
| 1 · Substrate | volume, Nix pinned and checked, programs profile, `swarmbox-stack` (setup, init, recipes, add, remove, trust, untrust, build, info, doctor, gc), the hooks, recipes, tests, docs | **implemented** |
| 2 · Visible | **done:** Settings › Stacks (state, store, projects with Review & trust, Build, Upgrade and Untrust; Set up and Free space) and the parts of a repository in New agent. **Next:** `stack.*` bus events; background build on lock change; Studio: environment state on the project, "New project" with a free-text "what will you build?" handed to an agent; sysop: trust as a rated action, "run it and show me" | next |
| 3 · Platform primitives | **done:** `/dev/kvm` from the host when you can open it ([kvm.md](kvm.md)). **Next:** `DEVICES=` on the host for other devices; `swarmbox-expose` + gateway routing of `<service>.<session>.localhost` (host browser and phone through `remote`); `swarmbox-lease` for scarce resources (emulator slots, a phone over adb Wi-Fi, host browser contexts); sessions = worktree + environment + ports + leases + artifacts | design |
| 4 · Parity and reach | test images from the same declaration (devenv containers / nix2container) run with nested Podman; CI templates (Linux and macOS) on the same lock; a remote Mac registered as a device host for iOS (`xcodebuild`, simulator); an optional binary cache (attic) on the host shared with CI | design |

## 16. Open questions

1. zsh: the box's default shell is bash; a zsh user needs `direnv hook zsh` (phase 2, with the zsh fragment).
2. Garbage collection on a schedule (a `prepare` step) or only on demand?
3. arm64 boxes: Nix and the stack programs are pinned for `aarch64-linux`; the Android emulator is x86_64-only in nixpkgs.
4. ~~Retire the `go` and `poetry` addons?~~ Done (2026-11-30): one line of `devenv.nix` gives a project its own Go or
   Python, pinned by its lock.

[Back to the README](../../README.md)
