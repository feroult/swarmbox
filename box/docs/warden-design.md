# Restart and rebuild from inside the box: the warden (Design)

Status: **built** for Linux and WSL with systemd (steps 1 to 4 of section 11, 2026-12-03): `swarmbox restart`,
`swarmbox warden on|off|status|serve`, `swarmbox update --local` (`container/host/swarmbox-host`), `swarmbox-box`
(`container/scripts/swarmbox-box.py`), `GET/POST /api/box` and the Box card of Settings › System; the check for a newer release
and the `update` verb (2.1, 2026-12-10). Not yet: the app's contract
(step 5) and macOS. `swarmbox setup` turns the warden on where it can run, and `load` (the rebuild) is a dev option, off until
`swarmbox warden on --dev` (4.4). The spikes behind it are in section 9. It replaced
`dev/local-watch.sh` and `dev/local-up.sh`, which were removed (section 8).

From inside the box, the user (in the Web Studio, the app or a shell) can restart the box, apply pending settings (a reset), update
to the newest release, build the box's image from a checkout and switch to it, and go back to the published image. A small host program, the **warden**, does
the host's part. The box cannot do it alone: its PID 1 dies with it, and it has no access to the host's Podman, by design (the
nested Podman is the box's own). Handing it the host's Podman socket would give every agent the host, so it is not an option.

**The split**: the box builds, with its own nested Podman, and the host only *loads* the result, laundered (5.3). The host never
builds, never runs anything from the workspace, and never learns a path in it.

## 1. Goals and non-goals

Goals:

1. **One button that fits the moment**: *Update and restart* (a newer release is out, 2.1), *Restart*, *Recreate the box* (when
   the fingerprint of the running box differs from the config) or *Rebuild from `main@abc1234`* (a box built from a checkout). The page reconnects by itself and the agent tabs come
   back (pins, [pins-design.md](pins-design.md)).
2. **No sudo, nothing to babysit**: on Linux and WSL with systemd, `swarmbox setup` enables the warden for the user, and nothing
   runs while it is idle.
3. **No new power for the box**: the box can only ask for what it could already do to itself (end itself, be recreated from the
   host's config) or for what gives it nothing more (run an image it built, with the same creation flags). Section 5.
4. **Dev mode is one switch on the host, `warden on --dev`** (4.4): *Rebuild* is offered when the running image says it was built
   from a checkout in the box (4.5), and not otherwise. The first build from a checkout is an explicit action
   (`swarmbox-box rebuild`, or *Build from a checkout…* in the `⋯` menu). Without `--from` it builds the checkout the image was
   built from, else the checkout around the current folder, else `~/swarmbox`.
5. **A bad image does not strand the user**: when the box does not come up on the new image, or comes up without a Web Studio that
   answers (a remote user has no other way back), the warden goes back to the previous one by itself (4.4).

Non-goals:

- **No fallback.** Without systemd user services (later: launchd), restart and rebuild from the box are not offered. The Web
  Studio shows the host command to run (`swarmbox restart`, `swarmbox reset`) and how to enable the warden. `swarmbox` never spawns
  a background watcher of its own. Such a watcher ends with the terminal (on WSL in particular), can run twice, keeps old code
  after an update, has no log and no obvious off switch, and would be one more long-lived listener for requests from the box. The
  host script is POSIX sh and cannot listen on a socket itself: socket activation is what makes a listener possible without one.
- Changing settings from inside the box. The config stays in the host's `~/.config/swarmbox`, and the box only asks for a reset
  that applies what the host already has.
- Installing the host script from a box-built image. That stays a host command the user runs knowingly (`swarmbox update --local`,
  7).
- Running the box itself as a systemd unit (Quadlet). That is a later, separate step (section 10).

## 2. Experience

**Settings › System › Box** card:

- Version and origin: `SwarmBox 2.3.1` with a `release` or `built in the box` badge (and, for a build, `from ~/swarmbox at
  main@7ca07fb (dirty)`), whether it is up to date (`Up to date · checked 2 hours ago`, *Check now*), and the image reference
  shortened (`sha256:0bf90cc6a5a9`, a click copies it whole).
- A newer release (2.1): its changelog since the running version, *Update and restart*, *Release notes*, *Skip this release*.
- What is pending: the fingerprint differs (settings changed: *Recreate the box*), a newer image was pulled (`swarmbox update` ran),
  or the checkout's `HEAD` is ahead of the image (the box reads its own checkout with `git`. That is the box's business, never the
  host's).
- One primary button (*Restart*, *Recreate the box* or *Rebuild*; it steps back to a plain one while an update is on offer), and
  the others in the `⋯` menu (`role=menu`, arrows, Esc), each with a line that says what it does: *Restart*, *Recreate the box*,
  *Rebuild*, *Back to the release*, *Build from a checkout…*, and the checkbox *Check for new releases by itself*.
- A rebuild shows the build log live while the box keeps running and working. Then a *Switching…* overlay: the image goes to
  the host (about 40 s for 2 GB, section 9), and the box is down only for the reset, 10 to 30 s. A failed build changes nothing and
  leaves its log. A box that does not come up on the new image is put back on the previous one, and the card says so.
- During any switch: the WebSocket reconnects with a backoff (through the tunnel too), and the tabs come back where they were.
- Without the warden: the button reads *Restart from the host* and shows the command to copy. A link, *Enable restart from the
  box*, says what this platform needs (`swarmbox warden on` on the host, or why it is unsupported).
- When the host script in the new image differs from the installed one: a notice, *The host script changed: run
  `swarmbox update --local` on the host*. Nothing else waits for it.

In the box: `swarmbox-box status|check|restart|reset|update|rebuild [--from PATH]|release` (exit codes in 4.4). The sysop may *propose* one as
a pending action (Allow / Cancel), for example after a creation setting changed. It never runs one without Allow.

The app gets the same card through `contracts/` (a status document and the verbs), as its own step.

### 2.1 Knowing there is a newer release, and updating

- **The check** is the box's, never the host's: `swarmbox-box check` lists the tags of the official repository (`REGISTRY_REPO` of
  `DEFAULTS`, the image's helper folder) with the registry's anonymous token (the Docker registry auth: a 401 names where to get
  one), and the newest `X.Y.Z` is the newest release (a prerelease, `X.Y`, `latest` or a signature tag is not). For a `ghcr.io`
  repository it reads what changed from that release's `box/CHANGELOG.md` on GitHub. It keeps the result in
  `$XDG_STATE_HOME/swarmbox/update-check.json` and asks again after 6 hours (1 after a failure, which keeps the last good result
  with its error). What it reports is measured against the version the box runs at that moment, so after an update the release
  is no longer news and the changelog keeps only the versions after the running one. Nothing about the user is sent.
- **The gateway** runs `swarmbox-box check` a minute after it starts and every hour (the 6 hours are swarmbox-box's), unless
  *Check for new releases by itself* is off. The prefs (`auto`, and `skip`: the release the user skipped, the same on every device)
  are `$XDG_CONFIG_HOME/swarmbox/update-prefs.json`. `GET /api/box/update`, `POST /api/box/check` (Check now) and
  `POST /api/box/update-prefs` (routes-box.mjs).
- **Outside Settings**, quiet first: a dot on every Settings button and on Settings › System, a pill at the foot of the sidebar, and
  a toast once per release (this browser remembers it), never over an open dialog. All lead to the Box card. A skipped release
  shows none of them; the next one does.
- **Update** is the warden's verb `update` (4.4): `swarmbox update --latest` on the host, which pulls the `latest` tag of the
  official repository whatever `IMAGE` names (a digest, another series), checks that the image holds the version its local tag
  will say, refreshes the host script and its support files, and writes `IMAGE=<repo>:X.Y.Z`; then the switch with the rollback.
  The box chooses nothing: not the repository, not the tag. When the newest release is the image the box already runs, `IMAGE`
  goes back to what it was and nothing is reset. Before it runs `swarmbox update`, the warden copies the host script and the support
  folder aside (host only: `<state>/warden-<box>.hostprev`). A rollback puts `IMAGE` back and those files too, each by a rename as
  the update put the new one there, so the host is exactly as before and no note asks for `swarmbox update --local`. Without the
  warden the card gives the host's commands to copy:
  `swarmbox update --latest && swarmbox reset`.
- **The page during an update**: the steps Download (the box keeps running), Switch, Check, from the warden's progress lines; then
  the *Switching…* overlay. Back on the new version, a row says *Updated to SwarmBox X.Y.Z (it was on A.B.C)* with *What changed*,
  until dismissed (for a day). A job that ends while the same Web Studio still answers switched nothing: `swarmbox-box` then ends
  with `swarmbox-box: unchanged: <the warden's words>`, the job carries `result.unchanged`, and the page says so instead of
  waiting for the box to come back (this applies to `release` on the release too).
- **A release that did not come up here**: the warden records the release an update went for (`job.target`), and
  `swarmbox-box check` reports it as `failed` after a rollback. The card then shows that release in amber, as *did not come up*,
  says the box went back by itself and nothing was lost, and puts *Skip this release* first with *Try again* beside it. The dot,
  the pill and the toast stay quiet for it; the next release is news again.

## 3. Platforms

| Host | How the warden runs | Sudo | From inside the box |
|---|---|---|---|
| Linux with systemd | systemd **user** units, socket-activated (3.1) | no | yes |
| WSL2 with systemd (`[boot] systemd=true` in `/etc/wsl.conf`, the default on recent installs) | same | no | yes |
| WSL2 without systemd | none. `swarmbox setup` says how to turn systemd on: one `sudo` edit of `/etc/wsl.conf` and `wsl --shutdown`. SwarmBox never does that itself. | once, by the user | no: host commands only |
| Linux without systemd | none | n/a | no: host commands only |
| macOS | later: a LaunchAgent (launchd also activates on a socket), but a unix socket does not cross the Podman VM (section 9) | no | not yet |

### 3.1 The units (Linux and WSL)

`swarmbox warden on` writes one socket and one service template **per box** (the box's name is a valid unit-name part:
`valid_box_name` allows only letters, digits, `.`, `_` and `-`):

```ini
# ~/.config/systemd/user/swarmbox-warden-<box>.socket
[Socket]
ListenStream=<state>/warden/<box>/warden.sock
SocketMode=0600
Accept=yes
MaxConnections=4

[Install]
WantedBy=sockets.target
```

```ini
# ~/.config/systemd/user/swarmbox-warden-<box>@.service
[Service]
ExecStart=<the installed swarmbox> warden serve <box>
KillMode=process
Environment=SWARMBOX_NAME=<box> XDG_CONFIG_HOME=… XDG_STATE_HOME=… XDG_DATA_HOME=… PATH=…
StandardInput=socket
StandardOutput=socket
StandardError=journal
```

- `Accept=yes`: systemd accepts each connection and starts one instance with the connection as stdin and stdout. This fits a sh
  script (tested with `systemd-socket-activate --inetd`, section 9). Nothing runs while idle.
- `ExecStart` is the **installed** script (the one that ran `warden on`, refused when a `VERSION` file sits next to it: a checkout),
  with its support folder, never the workspace. `swarmbox update` replaces both, and the next connection runs the new code. `warden
  on` rewrites the units only when their text differs, then reloads systemd. A path with a space, a quote, `%`, `$` or a backslash
  is refused rather than escaped for systemd.
- The service gets the XDG folders and the `PATH` of the shell that ran `warden on`: a user manager's environment has neither.
- `KillMode=process`: a box the job starts is born in the instance's cgroup (its `conmon`, and with the cgroupfs manager the box
  itself). With the default `control-group`, systemd ended the new box when the warden exited, right after `wait_ready` had passed
  (found on WSL, 2026-12-04; `systemd-socket-activate` has no cgroup, so the socket tests could not see it).
- `<state>` is `STATE_DIR` (`XDG_STATE_HOME`). A socket path longer than `SOCK_LIMIT` is refused (set a shorter
  `XDG_STATE_HOME`).
- Logs: `journalctl --user -u 'swarmbox-warden-<box>@*'`. Off switch: `swarmbox warden off` disables the socket and removes the
  units.
- **Linger** (`loginctl enable-linger`) is not turned on by SwarmBox. The warden needs to live as long as the rootless box, which
  has the same constraint today. `swarmbox warden status` says when linger is off.

`swarmbox warden status` reports `on`, `off` or `unsupported (<reason>)`, and the status file (4.3) carries the same answer, so the
Web Studio never guesses.

## 4. The channel

### 4.1 The mount

`<state>/warden/<box>/` is a host folder **outside the workspace**, mode 700, created by the host script before the box is created
or started. It is
always mounted read-only in the box at `/run/swarmbox-host`, whether or not the warden is on, so turning the warden on or off
needs no reset. The mount is a creation flag: the first version that adds it asks for one reset.

It holds, written by the host only:

- `warden.sock`: the socket systemd listens on.
- `status.json`: the warden's state and the last job (4.3).

Tested (section 9): through the read-only mount the box connects to the socket. It cannot create, remove or replace a file
there, and it sees each atomic rename of `status.json`. Neither the box's root nor the root of a nested user namespace can remount
it read-write (the kernel locks inherited mounts). **This holds only while the box never has `CAP_SYS_ADMIN` in its own user
namespace**: with it, a remount read-write works and writes reach the host (shown in the spike). `guard_flags` already refuses
`--privileged` and added capabilities, and a test keeps it so.

### 4.2 The protocol

One request per connection. The box sends one line with a verb from a fixed list, with no arguments. The warden reads it with
`timeout 5 head -n 1 | head -c 17`: one line, at most 16 bytes, within 5 s. A silent client, a long line or an unknown verb is
refused and logged without its content. **The box is known by the socket it connected to (the unit's box name), never by what it
sends.**

The only verb with a body is `load`. The warden answers `accepted` (or a refusal) **before** it reads anything more, and the box
streams the image as an OCI archive only after that answer, so a refusal is never lost behind unread input. The archive is read with
a byte cap (16 GiB) and a time cap (30 min). For `status` the warden rewrites `status.json` before it closes the connection, and the
box reads the file then. The reply streams progress lines (`{"phase":"load","pct":40}`) until the connection drops. A reset drops it, and the job goes
on: the warden ignores `SIGPIPE` and its writes to a closed socket (tested).

### 4.3 The status file

`status.json`, written atomically (temporary file in the same folder, then rename) in the host-only folder:
`{"warden":"on","job":{"verb":"load","phase":"load|switch|done|failed|rolled-back","started":"...","finished":"...","exit":0,
"target":"X.Y.Z|null","log_tail":[...]},"image":{"current":"...","previous":"...","host_script":"same|differs"},"pending":{"reset":true}}`. The full
log stays in the journal. The box gets the last lines only, never env values or tokens (the reset passes them by name; a test
keeps it so).

### 4.4 Verbs

| Verb | The warden runs | Gives the box | Remaining risk |
|---|---|---|---|
| `status` | nothing | a fresh `status.json` | none |
| `restart` | `swarmbox restart` (new: stop and start the same container) | nothing (it can end itself) | denial of service |
| `reset` | `swarmbox reset`, with the installed script and the host's config | nothing (the config is the host's) | denial of service |
| `load` | 5.3, then `swarmbox reset` on that image, with a rollback | an image it built, with the **same** creation flags | disk and CPU on the host |
| `release` | `IMAGE` back to the published image of the installed version's series (`REGISTRY_REPO` of `DEFAULTS`, tag X.Y), pull, reset | nothing (the user's own release) | denial of service |
| `update` | `swarmbox update --latest` (the official repository's `latest`, version checked, host script refreshed), then the switch with the rollback; nothing when the newest release is the running image | nothing (the official release) | denial of service, a download |

- **`load` is a dev option**, off by default: `swarmbox warden on --dev` turns it on, `--no-dev` and `warden off` take it back
  (a host-only file, `<state>/warden-<box>.dev`; `status.json` says `"dev"`). Without it the warden answers `load` with
  `dev-off` before reading the archive, and `swarmbox-box rebuild` and the card say what to run on the host. The other verbs leave
  the box no new power, but a loaded image survives `reset`, which then stops being the way back to a clean box (only `release`
  is); a user who does not build the box from a checkout has no use for that.
- One job at a time per box, at most one job a minute (`busy`, `rate-limited`): an agent cannot reset the box in a loop. A job left
  in `accepted`, `load` or `switch` whose lock has no live holder (a reboot, a kill) shows as `interrupted`.
- **The values of `ENV_KEYS`**: a systemd service has none of the variables the user exports in a shell, so a reset by the warden
  would create the box without them. Each listed name the warden does not have is taken from the box's own configuration, where
  Podman already keeps it, and passed by name as always. The box keeps its keys and its env-hash.
- **Rollback**: before a `load`, `release` or `update` switch, the warden records the current `IMAGE`. When `wait_ready` fails on the new
  one, or the Web Studio does not pass the check below, it sets the old one back and resets again (`phase: rolled-back`).
- **The Web Studio check** (WEB=1): the readiness marker is written once the web server is started, not once it answers, so after
  the switch the warden GETs `http://127.0.0.1:<WEB_PORT>/api/health` on the host (the published port the tunnel's connector
  reaches too), with curl or else python3: it must answer `"ok":true` within 90 s, and again after 15 s (a crash loop fails the
  second look). A host with neither program logs that the check was skipped. A box that is up and answers but is broken in a way
  `/api/health` cannot see is not rolled back: `swarmbox-box release`, or the host.
- `swarmbox-box` exits 0 ok, 1 job failed (or rolled back), 2 usage, 3 no warden (with the host command to run), 4 busy or
  rate-limited.

### 4.5 Origin

- The image built in the box carries `/usr/local/share/swarmbox/ORIGIN`: the checkout's path **in the box** and the commit. The
  build writes it (`swarmbox-box rebuild`), next to the existing `COMMIT`. It is data for the box's own UI. The host never reads it.
- The host sets the label `swarmbox.origin`: `release` when `IMAGE` is a registry image, `box-build` when it is the tag the warden
  made (5.3). It is set on every creation, like the six labels the host reads today (5.1, invariant 7).
- *Rebuild* is offered when the label is `box-build` and `ORIGIN` names a checkout that still exists in the box.

## 5. Threat model

**Attacker**: any process in the box. In practice that means an agent running with auto-approve that read a prompt injection (a
README, an issue, a web page). It can also be someone who reached the Web Studio through the tunnel, but that person already has a
shell in the box and gains nothing new. A hostile process of the same host user is out of scope, as in
[security-review.md](security-review.md).

**Assets**: the host user's account: its files, `~/.ssh`, shell start files, `~/.local/bin`, the tunnel token, the other images in
the host's store (other projects may keep secrets in theirs), other boxes, the host's loopback services.

**The fact that shapes everything**: the workspace is mounted with `keep-id`, so everything the box writes there belongs to the
host user and stays editable by the agent. That includes any checkout the box is developed from.

### 5.1 Invariants

1. The host **never executes, sources or interprets as code** anything under the workspace: no script of a checkout, no `git`, no
   Makefile, no hook. It never reads a path in the workspace at all.
2. The host **never writes** to a path the box can reach. Status lives in `<state>/warden/<box>/` (read-only in the box), the job log in `<state>/` (host only)
   and the journal.
3. The box chooses **only a verb**, and for `load` the image's content. Names, tags, flags and paths come from the host.
4. A request gives the box no power it lacked: creation flags come from the installed script and the host's config. An image
   cannot ask for capabilities, devices, mounts or a network. Its `VOLUME` lines give anonymous volumes (disk only), and its
   labels cannot override the host's.
5. The installed host script and support folder are **never replaced** because of a request from the box.
6. The warden refuses to run (`unsupported: workspace contains host files`) when the workspace is `$HOME`, or is or contains
   `~/.config/swarmbox`, `~/.local/share/swarmbox`, `~/.local/state/swarmbox` or `~/.local/bin`. There the box already writes the
   host's config and programs, and an unattended reset would apply them. (`swarmbox up` should warn about the same case. That is
   a separate change.)
7. The host **sets every `swarmbox.*` label it reads**, on every creation. An image's labels merge into the container's, and only a
   label the host sets itself wins over them (tested, section 9).
8. The box never has `CAP_SYS_ADMIN` in its own user namespace (4.1).
9. A box-built image runs on the host **only as the box**, with the creation flags. The host never `podman run`s it for anything
   else, and never executes a file taken out of it (5.3 step 7).

### 5.2 Why the host does not build

A `podman build` on the host, of a Containerfile the agent wrote, reaches more than the box can (section 9):

- `RUN --network=host` runs in the host's network namespace, with the host's loopback services. It **wins over**
  `podman build --network=none`, so no flag of the warden can forbid it.
- `RUN --mount=type=bind,from=<image>` and `COPY --from=<image>` read **any image in the host's store**, and the result goes back
  to the box.
- `RUN --mount=type=cache` uses `/var/tmp/buildah-cache-<uid>`, shared with every other build of the user, so the agent could
  poison other projects' caches. `TMPDIR` would move it, but the two above remain.

Built in the box, the same lines reach the box's network, the box's store and the box's cache: nothing new. Paths outside the
context are refused by Podman in both places (`../`, absolute paths, symlinks out: tested).

`git` stays out of the host for the same reason: `git status` runs `core.fsmonitor` from the repository's `.git/config` (tested,
WD-02), and `safe.directory` does not help, because the owner is the same user.

### 5.3 The load: laundering the box's image

The box sends an OCI archive. **`podman load` and `podman pull oci-archive:` apply the names written inside it** (tested): an
archive naming `docker.io/cloudflare/cloudflared:2026.10.7` would retag the connector's image, which runs with `--network=host`.
So the archive never reaches the main store directly:

1. Stream it (byte cap, 4.2) into a **throwaway store**: `podman --root <tmp>/root --runroot <tmp>/run load`, with `<tmp>` a private
   folder (mode 700) under `$XDG_DATA_HOME/swarmbox/warden/` (a real file system: overlay does not work over overlayfs or tmpfs).
   Names in the archive land in the throwaway store only.
2. Exactly one image there, or refuse.
3. `podman --root … save --format oci-archive <ID> | podman load`: saved by ID, the archive carries the ID as its only name, so the
   main store gets `localhost/sha256:<ID>` (or nothing new, when that ID is already there).
4. `podman tag <ID> localhost/swarmbox:box-<box>`, then `podman untag <ID> localhost/sha256:<ID>`, **always with both arguments**:
   `podman untag <ID>` alone removes every name of that ID, including names of images that happen to share it (this hit two
   images in the spike).
5. Remove the throwaway store: its folder, with `podman unshare rm -rf <tmp>`. No image command runs against it: a `rmi -a` there
   would be one missing `--root` away from the user's own images.
6. Record the previous `IMAGE`, `swarmbox config set IMAGE localhost/swarmbox:box-<box>`, `swarmbox reset`, rollback on failure
   (4.4). After a good switch, the image the tag held before is tagged `localhost/swarmbox:box-<box>-previous`. The host script
   removes no image (a static test forbids `rmi` in it), so the one that held `-previous` before stays untagged for the user to
   remove.
7. Compare the image's host script with the installed one and set `host_script` in the status, **without running anything from
   the image**: `podman create` (a container that never starts) and `podman cp` of the helper's files into a private folder, then
   `cmp` against the installed ones, and the version read as text from `VERSION`. `fetch_helper` cannot be reused here. It runs the
   image (`podman run … host-helper`) and then executes the extracted script (`swarmbox-host version`). For a registry image the
   user chose, that is the accepted trust of [security-review.md](security-review.md). For a box-built image, it would be the
   agent's code on the host.

Cost (2 GB image, section 9): about 32 s into the throwaway store plus 9 s into the main one, and 2.1 GB of temporary disk.

### 5.4 The build in the box

`swarmbox-box rebuild [--from PATH]` builds like `dev/dev-build.sh` today, with the nested Podman. The scratch Containerfile adds
`APT::Sandbox::User "root"` after the first `FROM` (needed for apt in a nested rootless build), **and removes it in a last step**, so
the image matches a host build (today's `dev-build.sh` leaves `99swarmbox-dev-sandbox` in the image). It writes `ORIGIN`, then
`podman save --format oci-archive` straight into the socket after the `load` line, with no file in between. The build's layer
cache stays in the box's own store (the `<name>-containers` volume), so the next rebuild is incremental.

### 5.5 Accepted risks

- An agent can restart, reset or roll back the box. That is a denial of service, limited by 4.4, and the tabs come back. It is no
  more than `kill 1`.
- An agent can make the box run an image it built. That is what the box already is: the agent controls its contents. The flags are
  the host's.
- A `load` uses host disk and CPU for about a minute. The byte cap and the rate limit bound it.
- The user running `swarmbox update --local` installs a script from an image that agents may have built. The command shows the
  diff of the script and the support files and asks first (7).

### 5.6 A review by the sysop is help, not a gate

The sysop runs in the box, and it would read a diff the attacker wrote, comments and commit messages included, so a prompt
injection aims at it as easily as at any agent. Its "looks fine" cannot be a security check. It is also not needed where the
design puts the boundary: a box-built image gains nothing on the host (5.1), so there is nothing for a review to stop at
`rebuild`. Two places do carry code past the box, and there the sysop may *help*:

- `swarmbox update --local` (7): the host script moves to the host. The user decides on the host's diff. A sysop summary is
  optional context.
- A commit that leaves the box (a push, a release): users run that code. That is code review (the GitHub checks, a human),
  outside this design.

## 6. Web Studio

- `GET /api/box` (the status file, the box's own `ORIGIN` and the checkout's `HEAD`) and `POST /api/box/{restart,reset,rebuild,
  release}`, behind the same login, with an `Origin` check (they change state and are reachable through the tunnel).
- The card, the overlay and the reconnect with a backoff. The pending state comes from `status.json`, never from a guess in the
  browser.

## 7. Host CLI

- `swarmbox restart`: new. Stop and start under the lock, then `wait_ready`, the connector and the host connection, like `up`.
- `swarmbox warden on [--dev|--no-dev]|off|status`, and `swarmbox warden serve <box>` (internal: what the unit runs).
  `status` prints `on (dev)` with the dev option.
- `swarmbox update --local`: installs the script and support files of the image the box runs, after showing what differs from the
  installed ones and asking on a terminal (no terminal: refuse). It is the only way a box-built script reaches the host. The diff
  is computed **on the host**, from files copied out of the image as in 5.3 step 7, and nothing from the image runs before the
  user says yes. A summary from the box (the sysop, 5.6) may be shown next to it. The host's diff is what the user decides on.
- `swarmbox setup` runs `warden on` (without `--dev`) and prints one line either way: on, or that the box restarts from the
  host only, with `swarmbox warden status` for the reason. `SWARMBOX_NO_WARDEN=1` skips it.

## 8. Findings in the current dev scripts, and their retirement

`dev/local-watch.sh` was the first version of this idea: a host loop that watches a trigger file the box can write. All four
findings were confirmed on 2026-12-03 (WD-01 by reading, the others by running them). Each applies whenever these scripts run
against a checkout that agents can write.

| ID | Severity | Where | Problem |
|---|---|---|---|
| WD-01 | high | `dev/local-watch.sh` (`LOCAL_UP=$ROOT/dev/local-up.sh`) | The host loop runs the **checkout's** `local-up.sh`, which the agent can edit. The allowlist of flags in the trigger does not help, because the code that runs is the agent's. |
| WD-02 | high | `dev/local-up.sh` (`git -C "$ROOT" status --porcelain`) | On the host it runs `core.fsmonitor` from the checkout's `.git/config`. Shown: the command ran. `rev-parse` alone does not run it. |
| WD-03 | high | `dev/local-watch.sh` (`.status`, and `.log` through `tee`, under `<checkout>/.work/`) | The host writes through links in a folder the agent controls. Shown: a link from `.work/local-reload.log` to a "bashrc" got the build's output, which the agent controls. |
| WD-04 | medium | `dev/local-up.sh` (`install_from`) | Installs into `~/.local/bin` the `swarmbox` script of an image built from the checkout, without showing it. |

**Retirement**: both scripts, and their tests, were removed with the warden. What they did maps as follows:

| Before | After |
|---|---|
| `local-up.sh` (build from this checkout, switch) | `swarmbox-box rebuild --from PATH` in the box |
| `local-up.sh --release` | `swarmbox-box release` |
| `local-up.sh`'s script install | `swarmbox update --local` on the host, with the diff and a question |
| `local-watch.sh` / `--trigger` | the warden |

The interim fixes this section once proposed were not needed: the scripts went at once.

## 9. Spikes (2026-12-03)

They ran in the development box with its nested rootless Podman 5.4.2 (kernel 6.6, WSL2), so "host" in them is the box's level.
The scripts are not kept: each claim below names what was done.

| # | Question | Result |
|---|---|---|
| 1 | Connect to a unix socket on a read-only bind mount, `--userns=keep-id:uid=1000,gid=1000`, and as root | Works both ways. Writes, removal and replacement in that folder are refused (`Read-only file system`). Atomic renames of `status.json` are seen. |
| 1b | Remount read-write | Refused for the box's flags and capabilities (uid 1000, and root with no `CAP_SYS_ADMIN`), and in a nested `unshare -Urm` with full capabilities (locked mounts). **Allowed** with `--cap-add SYS_ADMIN`: the write reached the host folder. Hence invariant 8. |
| 2 | What a hostile Containerfile reaches in `podman build` | `../`, absolute paths and symlinks out of the context: refused (bind, `COPY`, `ADD`, `cache,src=`). `--mount=type=secret` and `type=ssh` without the flags: empty. `RUN --security` and `RUN --device`: refused. `RUN --network=host`: allowed, **and it wins over `--network=none` and `--network=private`**. `bind,from=<local image>`: reads it. `type=cache`: persists in `/var/tmp/buildah-cache-<uid>`; `TMPDIR` moves it. Hence 5.2. |
| 3 | Does `podman load` / `pull oci-archive:` / `pull docker-archive:` apply names from the archive? | Yes, all three: a victim tag was moved to the attacker's image, and a docker-archive can carry several names. |
| 4 | Laundering through a throwaway store | Works. The victim stays. The main store gets only `localhost/sha256:<ID>`. It needs overlay on a real file system (or vfs, slow). |
| 5 | `Accept=yes` with a sh handler (`systemd-socket-activate --inetd`) | Verb read with a size and time cap. A client that hangs up mid-job does not stop the job. Injection, long lines, a 13 GB stream and a silent client are all refused or cut. |
| 6 | WD-02 and WD-03 | Both reproduced (8). |
| 7 | Cost of the load with a 2.1 GB image | `podman save` 15 s. Stream into the throwaway store 32 s. Into the main store by ID 9 s (optimistic: the layers were already there). Temporary disk 2.1 GB. |
| 8 | Image labels | They merge into the container's. Labels the host sets win. Others (`swarmbox.origin=release:9.9.9`) pass through. Hence invariant 7. `STOPSIGNAL` and `VOLUME` from the image apply. |

Open:

1. macOS: a unix socket does not cross the Podman VM. A host-initiated channel (the warden under launchd keeps a `podman exec`
   into the box open, and the box writes the verb and the archive on it) would work, but is not tried.
2. A shorter downtime: the new container cannot start beside the old one (the same ports), so the switch stays remove, then
   create, with the rollback.
3. The real host level (rootless Podman on a WSL or Linux host, not nested) for spikes 1 and 4, in the first slow test of step 2.

## 10. Later: the box as a user unit (Quadlet)

Running the box itself as a systemd user unit (a Quadlet `.container` written from the creation flags, Podman 4.4 or later) would
make the restart native (`systemctl --user restart`). It would also close the known gap that the box does not start again after a
host reboot ([design.md](design.md), section 16). The warden stays the box's way to *ask*. That step is separate and larger.

## 11. Steps

Steps 1 to 4 are done (`tests/fast/test_host_warden.py`, `test_box_cli.py`, `test_box_web.py`; the socket tests run the real
`swarmbox-box` against `warden serve` under `systemd-socket-activate`). Not run yet: a real systemd user manager and the real
Podman of a host (section 9, open item 3).

1. Retire `local-watch.sh` and `local-up.sh` (8).
2. Host: `swarmbox restart`, the warden mount and the `swarmbox.origin` label, `swarmbox warden on|off|status|serve` with the
   units, the verbs `status`, `restart`, `reset` and `release`, and the rollback. Fast tests with a fake `systemctl` and Podman, as
   the existing host tests do; a slow test with `systemd-socket-activate` and real Podman.
3. Box: `swarmbox-box`, `GET/POST /api/box`, the card and the reconnect overlay.
4. Rebuild: `swarmbox-box rebuild`, the `load` verb with the laundering (5.3), and `swarmbox update --local`. Then delete
   `local-up.sh`.
5. `contracts/`: the status document and the verbs for the app.
