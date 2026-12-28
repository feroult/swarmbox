#!/bin/sh
# Close every chat of the test engine and the tabs they opened, so a test starts clean.
podman exec -u agent swarmbox-test-t3poc bash -lc 'cd ~/poc/pm/state; for d in [0-9a-f]*; do case $d in closed*) ;; *) curl -s -X POST -H content-type:application/json -d "{}" http://127.0.0.1:4500/api/close/$d >/dev/null ;; esac; done; ls | grep -vc closed || true'
