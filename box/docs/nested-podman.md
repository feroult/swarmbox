# Containers inside SwarmBox (nested Podman)

Agents have `sudo` and a full rootless Podman **inside** the box, so they can provision databases, APIs, etc. without any path to
the host's Podman. There is no flag for it: it is always on, and the box is created with what it needs (`/dev/net/tun`, an unmasked `/proc`,
a volume for the storage). `swarmbox up` checks that the host has `/dev/net/tun` and stops with a message when it does not.

```bash
podman run -d --name mongo --network dev -p 27017:27017 mongo:7   # inside SwarmBox
```

- **Reach them from the host**: `swarmbox up` registers a Podman connection named after the box (default `swarmbox`; the
  name is `SWARMBOX_NAME`) and the box starts the Podman API service inside it. From your host shell:
  ```bash
  podman -c swarmbox ps
  podman -c swarmbox logs mongo
  ```
  Tested by the `host-connection` step of `tests/slow/smoke_image.py` (the registration itself: `tests/slow/test_host_socket_real.py`).
  Linux and WSL2 only: unix sockets do not cross the macOS VM, so no connection is registered on a Mac [unverified: not run on macOS].
  The service starts on demand: `swarmbox-sockact` holds the socket, the first connection starts `podman system service`, and it ends
  after 120 s without a request (the containers keep running; they belong to conmon), so it holds no memory while nobody uses it.
  To keep it always on (a program that cannot bear the second the first connection takes), choose **Always on** in Settings > Containers >
  Podman API, or run `swarmbox-podman api always` in the box (`swarmbox-podman api on-demand` goes back); it applies at once.
  The socket is `<workspace>/.local/state/swarmbox/podman.sock`. When the workspace is on a shared file system (virtiofs, 9p, nfs, smb), serve puts the socket on the box's own disk (`/tmp/swarmbox-podman-<uid>.sock`) instead: a socket left behind on such a share cannot be removed or re-bound, and no host can use it through the share. A unix socket path holds at most 107 characters; when the workspace
  path makes it longer than 100, the helper connects through a short symlink in `~/.local/state/swarmbox/` instead, and a path that is
  still too long makes `swarmbox up` stop with exit 4.
- **Publish ports to the host in two hops**: declare the port on the host and publish it inside. On the host,
  `swarmbox config set PORTS 27017` and then `swarmbox reset` (a published port is a creation setting, so it needs a new box;
  `swarmbox reset` keeps your workspace and the nested Podman volume). Inside, publish it with `-p 27017:27017`; do not bind it to
  `127.0.0.1` inside, or the outer forwarder cannot reach it. `PORTS` publishes on the host's `127.0.0.1` only; to expose a port on the
  network give the full form (`swarmbox config set PORTS 0.0.0.0:27017:27017`), which prints a warning. `PORTS` takes a comma list.
  Tested by the `two-hop-publish` step of `tests/slow/smoke_image.py`; the `nested-podman` step publishes a nested port and reaches it
  from inside the box.
- **Container-to-container**: create a network (`podman network create dev`) and use the container name as hostname. Tested by the
  `nested-network` step of `tests/slow/smoke_image.py`.
- **Storage** lives in a named volume (`<box-name>-containers`, `swarmbox-containers` for the default box), not in the workspace
  (its files are owned by sub-UIDs your user cannot delete). `swarmbox reset` keeps it. To wipe it, remove the box first:
  `podman rm -f swarmbox`, then `podman volume rm swarmbox-containers`. Tested by the `reset-keeps-nested` step of
  `tests/slow/smoke_image.py` (a nested image made before `swarmbox reset` is still there after).
- **Freeing space**: images, stopped containers and the layers of old builds pile up in that volume, and `swarmbox reset` keeps
  them. Settings > Containers in the Web Studio shows what it holds (the space of the images, containers and volumes, and what can be
  freed) and frees it: the stopped containers (a pod in which nothing runs goes whole, even one only created; a stopped container of a
  pod that runs stays with its pod), the images without a name, the images no container uses, the volumes no container uses,
  or Free all (the stopped containers, then the unused images; never the volumes), each after a second click; or one image, container or
  volume from its list. In a terminal the same is `swarmbox-podman`:
  ```bash
  swarmbox-podman status            # the space, and how many of each kind a prune would take (--json for the Web Studio)
  swarmbox-podman prune all         # or: stopped, dangling, unused, volumes
  swarmbox-podman rm image mongo:7  # or: container NAME, volume NAME
  ```
  Nothing that runs or is in use goes: a prune takes only what Podman calls unused, and `rm` never forces (it refuses a running
  container, and Podman refuses an image or a volume a container uses). A volume no container uses can still hold data (a database
  whose container was removed): `prune volumes` deletes it, which is why Free all leaves the volumes alone. Tested by
  `tests/fast/test_containers.py` (over a fake podman) and `tests/fast/test_containers_web.py` (the Web Studio's routes); checked end to
  end on 2026-12-08 in a throwaway box of the image, with a real nested Podman (each prune and refusal, the routes, Free all in the page).
- **User IDs**: SwarmBox has ~64k user IDs, so an image whose default user has a higher ID (distroless `nonroot` 65532, some `nobody` 65534
  images) can be pulled but not run as that user: run it with `--user root` (inside SwarmBox that is your own user, not host root).
- **No `/dev/fuse`, and why Podman uses the kernel's overlay**: the box is created without `/dev/fuse` (only `/dev/net/tun`), so the only
  storage driver that can work is the kernel's own rootless overlay (kernel 5.13 or newer, on the volume above). `/etc/containers/storage.conf`
  in the image asks for `overlay` and does not name `fuse-overlayfs`. The package is on the `PATH` anyway (Debian pulls it in with Podman), and
  Podman falls back to it when its probe of native overlay says "no". That answer is cached in `/tmp/storage-run-<uid>/containers/overlay/overlay-false`,
  a folder shared by **every** graph root of your user, and the fallback leaves `~/.local/share/containers/storage/overlay/.has-mount-program`
  containing `true`, which Podman never reads again as a question. A fresh box does not hit this (checked on the real image: native overlay,
  marker `false`), but one `podman --root /tmp/x ...`, or one run with another `HOME`, on a file system that cannot do native overlay (such as
  the box's own `/tmp`) can set it off, and from then on every run fails with `fuse: device not found` and `kernel does not support overlay fs`.
  `swarmbox` removes the marker for you at every start of the box when `/dev/fuse` is not usable (a log line says so in `serve.log`), next to
  the runtime folder it already clears. To repair a box that is running now, without a restart:
  ```bash
  rm -rf /tmp/storage-run-$(id -u) ~/.local/share/containers/storage/overlay/.has-mount-program
  ```
  Images and containers already in the storage keep working. If you add `--device /dev/fuse` to a box by hand, nothing is touched. A volume on
  a file system or a kernel that cannot do native overlay at all still fails; `podman info` shows `Native Overlay Diff: "true"` when it works.
  Tested by `tests/slow/test_nested_fuse_real.py` (poison, then the repair at the next start).
- **Limits**: nested containers share the box's hostname (`utsns=host`). Settings such as `PORTS` only apply when the box is created,
  so use `swarmbox reset` to change them. Running Podman inside a box that is itself inside another container (a third level) needs the
  same `/dev/net/tun` and unmasked `/proc`, which a plain test container does not have, and it needs the 64535 sub-IDs of `/etc/subuid` to exist in the
  level above: a box that was itself started with `--userns=keep-id` has only 63535 of them, so the nested start fails with `newuidmap: write to uid_map
  failed: Operation not permitted` until `/etc/subuid` and `/etc/subgid` inside it are lowered (a property of that development box, not of a box made by
  `swarmbox up`; `tests/slow/test_nested_fuse_real.py` does it with `SWARMBOX_TEST_SUBID_FIX=1`).

## Running these tests

They need a real Podman, so `sh dev/test-slow.sh` (a container without Podman) skips them, each with its reason. Run them from `box/` on
a machine with Podman, one at a time (each starts throwaway boxes named `swarmbox-test-*`, removed by exact name), on an image built
with `sh dev/dev-build.sh --tag swarmbox-test-img-<x>`:
```bash
SWARMBOX_SMOKE_FULL=1 SWARMBOX_IMAGE_TAG=swarmbox-test-img-x python3 tests/slow/smoke_image.py
SWARMBOX_IMAGE_BUILD=1 SWARMBOX_TEST_NESTED=1 SWARMBOX_TEST_NETWORK=1 SWARMBOX_IMAGE_TAG=swarmbox-test-img-x python3 tests/slow/test_nested_fuse_real.py
python3 tests/slow/test_host_socket_real.py
```
Inside a box (the development box), add `SWARMBOX_TEST_SUBID_FIX=1` to the first two: the throwaway box is then the third level (see
Limits), and the smoke file says in its header what it does differently there. `sh tests/run.sh slow` collects all of them too
(the smoke as `test_smoke_image.py`; give `--timeout 3600 -j 1` for a full run). The CI jobs `smoke` and `arm64` run the full smoke test
on every push. The full smoke test ran in the development box on 2026-12-04 (WSL2, Podman 5.4.2): `nested-network` failed there,
because netavark's nftables rules fail on that kernel (an iptables `firewall_driver` works); `up-lifecycle` and `up-busy-port` failed
there too, on and before this change; both pass since the tmpfs got an explicit `mode=1777` and the busy-port step stopped counting
what setup's `warden on` leaves in the state folder (reduced run, 2026-12-04).

[← Back to the README](../../README.md)
