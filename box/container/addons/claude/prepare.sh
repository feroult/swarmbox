#!/bin/bash
# Claude Code prepare.sh: run by `swarmbox-addon prepare` at every box start (serve step 7) and after an install.
#
# Claude Code's self-updater keeps older binaries under ~/.local/share/claude/versions (~250-300 MB each). This keeps the active
# version (the target of ~/.local/bin/claude) plus the 1 most recently modified other version for rollback, and deletes older
# regular files inside that folder. Best-effort, never touches directories or files outside versions/, silent unless something is
# removed. Always exits 0.
set -u

versions_dir="$HOME/.local/share/claude/versions"
[ -d "$versions_dir" ] && [ ! -L "$versions_dir" ] || exit 0
command -v python3 > /dev/null 2>&1 || exit 0

python3 -S - "$HOME" <<'PY' || true
import os
import stat
import sys


def human(n):
    v = float(n or 0)
    for unit in ("B", "kB", "MB", "GB", "TB"):
        if v < 1000 or unit == "TB":
            return ("%d %s" % (v, unit)) if unit == "B" else ("%.1f %s" % (v, unit))
        v /= 1000
    return "%d B" % n


home = sys.argv[1]
versions_dir = os.path.join(home, ".local", "share", "claude", "versions")
if not os.path.isdir(versions_dir) or os.path.islink(versions_dir):
    sys.exit(0)

real_versions = os.path.realpath(versions_dir)
entries = []
try:
    with os.scandir(versions_dir) as it:
        for e in it:
            try:
                if e.is_symlink():
                    continue
                st = e.stat(follow_symlinks=False)
                if not stat.S_ISREG(st.st_mode):
                    continue
                entries.append((st.st_mtime_ns, e.name, st.st_size, e.path))
            except OSError:
                continue
except OSError:
    sys.exit(0)

if len(entries) <= 2:
    sys.exit(0)

active_name = None
launcher = os.path.join(home, ".local", "bin", "claude")
if os.path.lexists(launcher):
    try:
        target = os.path.realpath(launcher)
        if os.path.dirname(target) == real_versions:
            base = os.path.basename(target)
            if any(name == base for _, name, _, _ in entries):
                active_name = base
    except OSError:
        active_name = None

if active_name is not None:
    others = sorted((e for e in entries if e[1] != active_name), key=lambda x: (x[0], x[1]), reverse=True)
    prunable = others[1:]
else:
    ordered = sorted(entries, key=lambda x: (x[0], x[1]), reverse=True)
    prunable = ordered[2:]

removed = 0
freed = 0
for _, _, size, path in prunable:
    try:
        os.unlink(path)
        removed += 1
        freed += size
    except OSError:
        pass

if removed > 0:
    noun = "version" if removed == 1 else "versions"
    sys.stderr.write("claude prepare: removed %d old %s (freed %s)\n" % (removed, noun, human(freed)))
PY
exit 0
