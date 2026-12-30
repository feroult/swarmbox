#!/bin/sh
# run.sh: the one runner of the test suite. A thin front end of tests/support/runner.py (python3 only).
#
#   sh tests/run.sh                  the fast tests (tests/fast), in parallel
#   sh tests/run.sh loop             inner loop: the tests that read what you changed + guards (--fail-fast by default)
#   sh tests/run.sh commit           fast without what waits for the push (support/push.list): for each commit
#   sh tests/run.sh smoke            alias for slow (the image smoke test is slow/test_smoke_image.py, skipped without its opt-in)
#   sh tests/run.sh slow             the integration tests (tests/slow): pty, Chromium (dev/test-slow.sh); Podman and the image run
#                                    on a host with Podman only, with the variables of docs/nested-podman.md
#   sh tests/run.sh all              fast, then slow
#   sh tests/run.sh e2e              the harnesses with the real agents, each in a box of its own (manual)
#   sh tests/run.sh macos            the fast files of tests/support/macos.list (the macOS job)
#   options: -j N  --area NAME  --only a.py,b.py  --since REF  --fail-fast  --no-fail-fast  --list  --repeat N  --werror  --timeout S  --timing N  --durations N  --github  --help
# See tests/README.md. Exit status: 0 all passed, 1 a file failed, 2 usage.
here=$(cd "$(dirname "$0")" && pwd) || exit 2
# Every test inherits SWARMBOX_TEST_SUITE=1: the Web Studio's previews gallery leaves the stub servers of the tests alone
SWARMBOX_TEST_SUITE=1 exec python3 "$here/support/runner.py" "$@"
