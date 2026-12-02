# KVM: the host's /dev/kvm in the box

When the host has a `/dev/kvm` you can open, the box gets it, with no flag: the Android emulator of a [stack](stacks.md) then runs
in the box with hardware virtualization. Nothing is installed in the box. When the host has none, the box starts without it, as
before.

## What you do

| Host | What it needs | What you run |
|---|---|---|
| Linux, `/dev/kvm` `0666` (some distributions with systemd) | nothing | nothing |
| Linux, `/dev/kvm` `0660 root:kvm` (Debian, Ubuntu, Fedora) | your user in the `kvm` group | `sudo usermod -aG kvm $USER` once, log in again |
| Linux without `/dev/kvm` | virtualization on in the firmware, the module loaded | `sudo modprobe kvm_intel` (or `kvm_amd`) |
| WSL2 (Windows 11) | nested virtualization, on by default; the user in `kvm` as on Linux | if `/dev/kvm` is missing: `nestedVirtualization=true` under `[wsl2]` in `%UserProfile%\.wslconfig`, then `wsl --shutdown` |
| macOS | the box runs in the Podman machine's VM, and Google ships no emulator for Linux on ARM | run the emulator on the Mac (Android Studio) |

`ls -l /dev/kvm; id` on the host shows which line is yours. Then `swarmbox reset` (the workspace and the volumes are kept): a box
created before gets `/dev/kvm` only when it is created again, and `swarmbox` says at every entry that a setting changed.

## The setting

`KVM` (`swarmbox config set KVM <value>`), applied when the box is created: `auto` (default) passes `/dev/kvm` when you can open it,
`off` never does.

## Check it

```sh
swarmbox-stack doctor        # in the box: "kvm (Android emulator)  ok  present"
test -w /dev/kvm && echo ok  # in the box
```

## How it works

`swarmbox` looks when it creates the box (`detect_kvm` in the host script):

- `/dev/kvm` that anyone may read and write: the box gets `--device /dev/kvm`;
- `/dev/kvm` you may open through a group (`0660 root:kvm`, you in `kvm`): the box gets `--device /dev/kvm` and
  `--group-add keep-groups`. Rootless Podman maps only your user and group into the box, so the device is `nobody:nogroup`
  there and its group bits mean nothing; `keep-groups` keeps your host groups on the box's processes, and the kernel checks
  those. It works with `crun`, the default runtime of current Podman; `runc` ignores it, and `swarmbox-stack doctor` then says the
  box sees a `/dev/kvm` it cannot open;
- a `/dev/kvm` you cannot open: one line with the `usermod` command when the box is created, and the box starts without it;
- no `/dev/kvm`, `KVM=off` or macOS: nothing.

The box gets `SWARMBOX_KVM=dev|group`, and the fingerprint of the box records the KVM only when it gets one, so a box without it is
not reset by this change.

## Limits

- **The box only.** A nested container gets `/dev/kvm` when it asks: `podman run --device /dev/kvm --group-add keep-groups ...`.
- The kept groups are the box's main processes' (the Web Studio, its terminals and agents). A process that resets its groups
  (`sudo`, `su`) loses them, and with them `/dev/kvm`.
- SELinux hosts (Fedora, RHEL) may need `sudo setsebool -P container_use_devices on` for a container to open the device.
