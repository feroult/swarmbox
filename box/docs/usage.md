# Usage: the agents' tokens and estimated cost, per worktree

`swarmbox-usage` adds up the tokens the agents of the box spent, from their own session transcripts, and what they would cost at the
Claude API's list prices: per worktree and agent, per agent, per model or per session, for any period. The Usage panel of the Web Studio
(the chart button in the top bar, or `/usage` in a tab of its own) shows the same report with charts: the tokens over time, each
worktree's, agent's or model's share, and what the tokens are (most are cache reads); the tokens first, the dollars as what they would
cost at API prices. From the host: `swarmbox usage`.
It only reads; nothing is sent anywhere.

```sh
swarmbox-usage                       # per worktree and agent, all time
swarmbox-usage --since 7d            # the last 7 days (also 24h, 2w, or a date: 2026-12-01)
swarmbox-usage --by model            # per model (also: agent, worktree, session)
swarmbox-usage --json                # the same report as JSON
swarmbox-usage --json --timeline     # with each hour's tokens and cost per group (what the Usage panel reads, GET /api/usage)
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

The cost uses the Claude API's list prices from its [pricing page](https://platform.claude.com/docs/en/about-claude/pricing), as of the
date in `PRICES_AS_OF` (the report's `prices_as_of`, shown under the Usage panel). Each request (one assistant message) is priced on its
own, per kind of token:

| Kind | Price |
|------|-------|
| Input | the model's input price |
| Output | the model's output price |
| Cache read | the model's cache-hit price: 0.025x the input price on Fable / Mythos 5.1 and 5.2, 0.05x on Opus 5.5 and Sonnet 5.5, 0.1x on the others |
| Cache write | 1.25x the input price for a 5-minute write, 2x for a 1-hour one (the transcript says which) |
| Web search | $10 per 1,000 searches |

Then the modifiers of the request: fast mode (`speed: fast`) at 2x and US-only inference (`inference_geo: us`) at 1.1x, on every kind
of token; Claude Haiku 5.5's higher prices for a prompt (input + cache reads + cache writes) over 100,000 tokens. The report splits the
cost by kind (`cost_kinds`), gives the cache hit rate (`cache_hit`: cache reads / prompt tokens) and what the cache saved
(`cache_saved`: the reads at the input price less what they cost, less the premium of the writes). Most of the tokens are cache reads,
but much of the cost is not: the Usage panel shows both side by side, and its "Kind of token" grouping charts them over time.

A built-in price matches the model's id exactly, or with a date or a context tag after it (`claude-sonnet-4-5-20250929`,
`claude-opus-4-6[1m]`): a newer model that only starts like an older one (`claude-opus-5-6`) shows no price rather than the older one's.
Not counted: Batch API and Priority Tier prices (the agents run neither), code execution container time, and a partner cloud's own prices.

A Claude subscription is billed differently, so read the cost as what the work would cost on the API, not as a bill. A model without a
price (Codex's models today) shows its tokens and `—`, and a total that leaves such tokens out ends with `+`. A prices file adds or
replaces prices; its ids are prefixes (the longest one that starts the model's id wins):

```json
{"gpt-6": {"input": 1.25, "output": 10, "cache_read": 0.125}}
```
