#!/bin/bash
# The folder trust of Codex, given before a session starts: since 0.180 it asks "Trust this folder?" in every Git repository that config.toml
# does not name, also with --dangerously-bypass-approvals-and-sandbox, and a `-c projects...` on its command line does not count (measured). The
# entry of a repository is good for its subfolders and its worktrees, so there is one for each repository; outside Git it does not ask. The box is
# the sandbox, so in auto-approve mode the launcher (_sb_agent_run) runs this hook with the folder the session starts in. SWARMBOX_YOLO=0 does not
# run it: Codex asks as it always did.
# What config.toml says of the repository already stays as it is, also "untrusted". Silent and best-effort: a file that is not TOML, or would not be
# after it, is left alone (Codex asks). Atomic, mode 0600. Exit 0 always.
set -u
dir=${1:-}
case "$dir" in /*) ;; *) exit 0 ;; esac
top=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2> /dev/null) || exit 0
case "$top" in
*/.git) top=${top%/.git} ;;
*) top=$(git -C "$dir" rev-parse --show-toplevel 2> /dev/null) && [ -n "$top" ] || exit 0 ;; # a bare repository, or a submodule
esac
f="${CODEX_HOME:-$HOME/.codex}/config.toml"
grep -qsxF "[projects.\"$top\"]" "$f" && exit 0
python3 -IS - "$f" "$top" 2> /dev/null << 'PY'
import json, os, sys, tempfile, tomllib
f, top = os.path.realpath(sys.argv[1]), sys.argv[2]
try:
    with open(f, encoding="utf-8") as h:
        text = h.read()
except FileNotFoundError:
    text = ""
if top in tomllib.loads(text).get("projects", {}):
    sys.exit()
text += "%s\n[projects.%s]\ntrust_level = \"trusted\"\n" % ("" if not text or text.endswith("\n") else "\n", json.dumps(top, ensure_ascii=False))
if tomllib.loads(text)["projects"][top] != {"trust_level": "trusted"}:
    sys.exit()
os.makedirs(os.path.dirname(f), exist_ok=True)
fd, t = tempfile.mkstemp(prefix=".config.toml.", dir=os.path.dirname(f))
with os.fdopen(fd, "w", encoding="utf-8") as h:
    h.write(text)
os.replace(t, f)
PY
exit 0
