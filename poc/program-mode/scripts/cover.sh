#!/bin/sh
# From the host side: run the whole list for both agents at once and print it.
podman exec -u agent swarmbox-test-t3poc bash -lic 'cd ~/poc/pm; (node test/cover.mjs claude > c1.txt 2>&1 & node test/cover.mjs agy > c2.txt 2>&1 & wait); cat c1.txt c2.txt' 2>&1 | grep -v 'job control\|ioctl' | cut -c1-600
