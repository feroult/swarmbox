#!/bin/sh
# test-slow.sh: run the integration tests (tests/slow) in Podman, in the test image, with Chromium, node and a pty.
#
# Usage: sh dev/test-slow.sh [slow|fast|all] [--image IMAGE] [--build] [--online] [--shell] [-- RUNNER OPTIONS]
#   slow (default)   tests/slow, with SWARMBOX_TEST_REAL=1: the gate that lets the browser and real-process tests run, which only a
#                    container may set (never on a machine you work on)
#   fast | all       the same container for tests/fast (or both): the offline, read-only-root world of a CI runner
#   --image IMAGE    use this image as it is (it must be built from dev/test-image/Containerfile or have the same programs)
#   --build          build the image again even when it exists
#   --online         give the container a network (the tests that need one say so; the default is none)
#   --shell          open a shell in the container instead of running tests (the repository is copied to /work/repo)
#   after --         options for tests/run.sh (-j N, --only a.py, --list, --repeat N, --werror, ...)
# The image is swarmbox-test-slow:latest, built from dev/test-image/Containerfile when it is missing (needs a network once).
# The container is named swarmbox-test-slow-<pid>, runs with --read-only, a tmpfs /work and /tmp, the checkout mounted read-only (it is
# copied to /work/repo) and is removed when it ends. Nothing is written to the checkout and no port is published. herdr-core and
# what the pages of the Studio use are mounted read-only when this machine has them (a box does), so the browser tests run; the tests that need
# Podman (the image, real stacks, nested FUSE) cannot run in the container, and one line says which variable runs them on a host.
# It runs as the owner of the checkout, whose files nobody else may be able to read (a box has umask 077).
# Exit status: the runner's (0 passed, 1 a file failed, 2 usage); 3 when podman or the image is not there.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd) || exit 3
SEL=slow
IMAGE=
BUILD=0
ONLINE=0
SHELL_ONLY=0
while [ $# -gt 0 ]; do
    case $1 in
        slow|fast|all) SEL=$1; shift ;;
        --image) [ $# -ge 2 ] || { echo "test-slow: --image needs a name" >&2; exit 2; }; IMAGE=$2; shift 2 ;;
        --build) BUILD=1; shift ;;
        --online) ONLINE=1; shift ;;
        --shell) SHELL_ONLY=1; shift ;;
        --) shift; break ;;
        *) echo "test-slow: unknown option $1" >&2; exit 2 ;;
    esac
done
command -v podman > /dev/null 2>&1 || { echo "test-slow: podman is not installed" >&2; exit 3; }
[ -n "$IMAGE" ] || IMAGE=swarmbox-test-slow:latest

if [ "$BUILD" = 1 ] || ! podman image exists "$IMAGE" > /dev/null 2>&1; then
    case $IMAGE in swarmbox-test-slow:*) ;; *) echo "test-slow: image $IMAGE does not exist" >&2; exit 3 ;; esac
    echo "test-slow: building $IMAGE from dev/test-image/Containerfile ..." >&2
    podman build -f "$ROOT/dev/test-image/Containerfile" -t "$IMAGE" "$ROOT/dev/test-image" || exit 3
fi

NAME=swarmbox-test-slow-$$
cleanup() { podman rm -f "$NAME" > /dev/null 2>&1; }
trap 'cleanup; exit 130' INT TERM HUP
NET=none
[ "$ONLINE" = 0 ] || NET=slirp4netns
TTY=
[ "$SHELL_ONLY" = 0 ] || TTY=-it
if [ "$SHELL_ONLY" = 1 ]; then
    CMD='cp -r /src /work/repo && cd /work/repo/box && exec bash'
else
    CMD='cp -r /src /work/repo && cd /work/repo/box && HOME=/work/home TMPDIR=/tmp exec sh tests/run.sh "$@"'
fi
# SWARMBOX_TEST_SHOTS=<host folder>: the browser tests save their screenshots there (mounted at /shots)
SHOTS_ARGS=
if [ -n "${SWARMBOX_TEST_SHOTS:-}" ] && [ -d "$SWARMBOX_TEST_SHOTS" ]; then SHOTS_ARGS="-v $SWARMBOX_TEST_SHOTS:/shots:rw -e SWARMBOX_TEST_SHOTS=/shots"; fi
# The browser tests need herdr-core (hc is the same program) and what the pages use that is not ours (xterm, Mermaid, the fonts), which the
# test image does not carry: a box has them, so they are mounted read-only at the same paths when this machine has them.
# SWARMBOX_TEST_STUDIO_VENDOR=<folder>: the second from there, for instance from an image just built; SWARMBOX_TEST_COCKPIT_MODULES=<folder>: the
# same for the node_modules of the cockpit.
STUDIO_ARGS=
CORE=$(command -v herdr-core 2> /dev/null) && CORE=$(readlink -f "$CORE")
SHARE=/usr/local/share/swarmbox
VENDOR=${SWARMBOX_TEST_STUDIO_VENDOR:-$SHARE/studio/vendor}
if [ -n "$CORE" ] && [ -f "$CORE" ] && [ -f "$VENDOR/xterm.js" ]; then
    STUDIO_ARGS="-v $CORE:/usr/local/bin/herdr-core:ro -v $CORE:/usr/local/bin/hc:ro -v $VENDOR:$SHARE/studio/vendor:ro"
    COCKPIT=${SWARMBOX_TEST_COCKPIT_MODULES:-$SHARE/cockpit/node_modules}
    [ ! -d "$COCKPIT" ] || STUDIO_ARGS="$STUDIO_ARGS -v $COCKPIT:$SHARE/cockpit/node_modules:ro"
    STUDIO_NOTE="the browser tests run (herdr-core and $VENDOR mounted from this machine)"
else
    STUDIO_NOTE="the browser tests skip: this machine has no herdr-core or no $VENDOR (run it in a box)"
fi
if [ "$SHELL_ONLY" = 0 ] && [ "$SEL" != fast ]; then
    echo "test-slow: $STUDIO_NOTE" >&2
    echo "test-slow: not here (they need Podman, which this container lacks; on a host with it: sh tests/run.sh slow): the image tests" \
        "with SWARMBOX_IMAGE_BUILD=1, real stacks with SWARMBOX_STACK_REAL=1 too, nested FUSE with SWARMBOX_TEST_NESTED=1" \
        "SWARMBOX_TEST_NETWORK=1 (and SWARMBOX_TEST_SUBID_FIX=1 inside a box)" >&2
fi
# shellcheck disable=SC2086  # TTY, SHOTS_ARGS and STUDIO_ARGS are empty or options
podman run --rm $TTY $SHOTS_ARGS $STUDIO_ARGS --name "$NAME" --network "$NET" --read-only --userns=keep-id:uid=1000,gid=1000 --user 1000:1000 \
    -e SWARMBOX_TEST_REAL=1 -e PYTHONDONTWRITEBYTECODE=1 -e LANG=C.UTF-8 \
    -v "$ROOT/..":/src:ro --tmpfs /work:rw,exec,mode=1777,size=4g --tmpfs /tmp:rw,exec,mode=1777,size=2g \
    "$IMAGE" sh -c "$CMD" test-slow "$SEL" "$@"
rc=$?
cleanup
exit $rc
