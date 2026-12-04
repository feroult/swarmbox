# Usage: the agents' tokens and estimated cost, per worktree

`swarmbox-usage` adds up the tokens the agents of the box spent, from their own session transcripts, and what they would cost at the
Claude API's list prices: per worktree and agent, per agent, per model or per session, for any period. Settings > Usage in the Web Studio
shows the same report, the tokens first and the dollars smaller, as what they would cost at API prices. From the host: `swarmbox usage`.
It only reads; nothing is sent anywhere.

```sh
swarmbox-usage                       # per worktree and agent, all time
swarmbox-usage --since 7d            # the last 7 days (also 24h, 2w, or a date: 2026-12-01)
swarmbox-usage --by model            # per model (also: agent, worktree, session)
swarmbox-usage --json                # the same report as JSON (what Settings > Usage reads, GET /api/usage)
swarmbox-usage --prices prices.json  # more prices, or other ones (also $SWARMBOX_USAGE_PRICES)
```

```
WORKTREE             AGENT   BRANCH      SESS  INPUT  OUTPUT  CACHE RD  CACHE WR    COST
swarmbox/sb-wt-6d9c  claude  sb/wt-6d9c  1       828  399.2k     71.0M      1.2M  $31.75
swarmbox/sb-wt-0b9e  codex   -           1     28.2k    4.1k    484.4k         0       —
TOTAL                                    2     29.0k  403.3k     71.5M      1.2M  $31.75+
```

## Where the numbers come from

Each agent knows how to read its own transcripts: the `usage.py` hook of its addon ([agents-design.md](agents-design.md), 3.2), found
through the agent registry. An agent without the hook is not in the report.

| Agent | Transcripts | Counted |
|-------|-------------|---------|
| Claude Code | `$CLAUDE_CONFIG_DIR/projects/**/*.jsonl` (default `~/.claude/projects`) | the `usage` of each assistant message, once per message id (a message split into several lines, or copied into a resumed session, repeats it) |
| Codex | `$CODEX_HOME/sessions/**/rollout-*.jsonl` (default `~/.codex/sessions`) | the growth of the session's `total_token_usage` between its `token_count` events |

A session counts for the folder it started in, and a folder inside a SwarmBox worktree (`…/worktrees/<repo>/<name>/…`) counts for that
worktree, shown as `<repo>/<name>`.

## The cost is an estimate

The cost uses the Claude API's list prices per million tokens (input, output, cache read), cache writes at 1.25x the input price for
5 minutes and 2x for 1 hour, and fast mode at 2x. A Claude subscription is billed differently, so read it as what the work would cost on
the API, not as a bill. A model without a price (Codex's models today) shows its tokens and `—`, and a total that leaves such tokens out
ends with `+`. A prices file adds or replaces prices, by the longest prefix of the model's id:

```json
{"gpt-6": {"input": 1.25, "output": 10, "cache_read": 0.125}}
```
