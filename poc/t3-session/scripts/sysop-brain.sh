#!/bin/sh
# Runs INSIDE the test box: which brain its Sysop has. Test only: in a real box the Sysop is already connected and nothing here is needed.
#   sysop-brain.sh scripted   the Claude Code preset, talking to fake-model.mjs: no login
#   sysop-brain.sh real       the box's own (then Sysop > Connect in the Studio)
set -eu
R=/tmp/swarmbox/sysop
if [ -f $R/watch.pid ]; then kill "$(cat $R/watch.pid)" 2>/dev/null || true; fi
sleep 0.5
if [ -f $R/serve.pid ]; then kill "$(cat $R/serve.pid)" 2>/dev/null || true; fi
sleep 1.5
if [ "$1" = scripted ]; then
  B=$(sed -n 's/^BRAIN="\(.*\)"$/\1/p' /usr/local/lib/swarmbox/addons/claude/agent/agent.conf 2>/dev/null || true)
  [ -n "$B" ] || B=$(sed -n 's/^BRAIN="\(.*\)"$/\1/p' "$(find /usr/local -path '*addons/claude/agent/agent.conf' | head -1)")
  # a dummy key, so the Studio does not lock the Sysop's composer; the jobs that would take it to the real API are off
  export ANTHROPIC_API_KEY=not-a-real-key SWARMBOX_SYSOP_AUTOCONTEXT=0 SWARMBOX_SYSOP_AUTONAME=0 SWARMBOX_SYSOP_SUMMARIES=off
  export SWARMBOX_SYSOP_MODEL=sonnet SWARMBOX_SYSOP_BRAIN="ANTHROPIC_BASE_URL=http://127.0.0.1:8199 ANTHROPIC_AUTH_TOKEN=not-a-real-token CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 $B"
fi
swarmbox-addon prepare
"$(swarmbox-addon where sysop swarmbox-sysop)" status
