# Usage: what the agents spent, per worktree

`swarmbox-usage` adds up the tokens every agent of the box spent and what they would cost at the vendors' list prices: per worktree
and agent, per agent, per model or per session, for any period. From the host: `swarmbox usage`. Nothing is sent anywhere.

## The Usage panel

The panel of the Web Studio (the Usage button of the Studio's toolbar at the bottom left, `Alt+U` or the command palette; `/usage` in
a tab of its own) shows a period of whole days of your own calendar: 7 days are today and the six before it, compared with the same days of the week before (30 days: the 30 before; 24
hours: the hours). It reads in dollars or in tokens:

- **$**: the spend, its pace (per day, and 30 days at that pace), the cache hit and what the cache saved, the sessions; each day
  stacked per agent with the same day before as an outline (a column's tooltip says its change and the worktrees that spent most);
  per agent (models and sessions) and per model (with its list price); where it went (the worktrees, with a filter); the hours of
  the day; what the cost is made of.
- **Tokens**, in the vendors' words: **input** is everything the model read (cache read + cache write + uncached input), **output**
  what it wrote (thinking included), **cache hit** the share of the input read from the cache. Input per day by kind, with each day's
  cache hit over its column; output per day per agent, on an axis of its own (it is a fraction of the input); per agent, each kind;
  the worktrees with their cache hit.

A press on an agent shows it alone everywhere. A worktree opens its own page: its agents, its days, and its sessions, the most first,
each with its model, requests, tokens, cache hit and cost (a press on the id copies it).

The panel takes the Studio's theme. The period and the $ / Tokens switches are radio groups (arrow keys move, one tab stop), and a screen
reader hears each chart's total and busiest day. A period with no usage says which agents were read, offers a wider period in one click,
and shows the `swarmbox-usage` command of the same report.

```sh
swarmbox-usage                       # per worktree and agent, all time
swarmbox-usage --since 7d            # the last 7 days (also 24h, 2w, or a date: 2026-12-01)
swarmbox-usage --by model            # per model (also: agent, worktree, session)
swarmbox-usage --json                # the same report as JSON, with the period before (`previous`) when there is a --since
swarmbox-usage --json --timeline     # with each hour's tokens and cost per group (--timeline-by agent: per agent; GET /api/usage)
swarmbox-usage --since 2026-11-28T00:00:00-03:00 --compare-days 7   # from a moment, against the same days of the week before
swarmbox-usage --by session --worktree ~/swarmbox                   # the sessions of one folder (as the report names it)
swarmbox-usage --ingest              # only copy what is new into the ledger
swarmbox-usage --no-ingest           # report from the ledger as it is, without reading the transcripts (faster)
swarmbox-usage --check               # whether each agent's adapter still reads its transcripts
swarmbox-usage --prices prices.json  # more prices, or other ones (also $SWARMBOX_USAGE_PRICES)
```

```
WORKTREE             AGENT   BRANCH      SESS  INPUT  OUTPUT  CACHE RD  CACHE WR  HIT     COST
swarmbox/sb-wt-6d9c  claude  sb/wt-6d9c  1       828  399.2k     71.0M      1.2M  98%   $31.75
swarmbox/sb-wt-6cce  agy     sb/wt-6cce  4     20.1M    3.1M    285.9M         0  93%  $149.51
TOTAL                                    5     20.1M    3.5M    356.9M      1.2M  95%  $181.26
```

## Where the numbers come from, and where they are kept

Each agent writes what it spent in its own transcripts, in its own format, and forgets it on its own schedule: Claude Code deletes
transcripts older than 30 days, Antigravity on `agy conversations clean`. So the transcripts are where the numbers come from, not where
they are kept. **The ledger** is SwarmBox's own: a SQLite file at `$SB_DATA_DIR/usage.db` (default `~/.local/share/swarmbox/usage.db`;
`$SWARMBOX_USAGE_LEDGER` names another), one row per request with the folder and git branch it ran in. A request is copied there once
and stays: an agent's cleanup, a removed worktree or an uninstalled addon change nothing in the report. The Usage panel says since
when the ledger keeps history.

What is new is copied (`ingest`) before every report, every hour by the Web Studio (so a cleanup does not get there first when nobody
opens the panel), and by `swarmbox-worktree remove` and `cleanup` before a worktree goes (a request whose agent did not record its
branch takes the one checked out in its folder, which is gone after). A transcript that did not change since it was last read is not
read again. A ledger that cannot be written (a read-only disk) is kept in memory for that run, with a word on stderr.

How to read an agent's transcripts is that agent's own knowledge: the **usage adapter** `usage.py` of its addon, whose contract is
part of what an agent is ([addons.md](addons.md)). Every agent addon ships one:

| Agent | Transcripts | Counted |
|-------|-------------|---------|
| Claude Code | `$CLAUDE_CONFIG_DIR/projects/**/*.jsonl` (default `~/.claude/projects`) | the `usage` of each assistant message, once per message id (a message split into several lines, or copied into a resumed session, repeats it) |
| Codex | `$CODEX_HOME/sessions/**/rollout-*.jsonl` (default `~/.codex/sessions`) | the growth of the session's `total_token_usage` between its `token_count` events |
| Antigravity | `~/.gemini/antigravity-cli/conversations/*.db` | the usage of each model response, from agy's own undocumented format (measured against `agy -p --output-format json`); thinking counts as output |
| OpenCode | `$XDG_DATA_HOME/opencode/opencode.db` (default `~/.local/share/opencode`) | the `tokens` of each assistant message; reasoning counts as output |
| Grok | `$GROK_HOME/sessions/*/*/usage.json` (default `~/.grok/sessions`) | each model's part of each turn (grok keeps no record per request); reasoning counts as output. Priced at the short-context rates (below) |
| GitHub Copilot | `$COPILOT_HOME/session-state/*/events.jsonl` (default `~/.copilot`), the folder and branch from `workspace.yaml` | each `session.usage_record` event (one per model call); reasoning counts as output. A model is priced at its vendor's list price (`claude-sonnet-5.5` as `claude-sonnet-5-5`, `-fast` as fast mode), not at what Copilot bills (AI credits, premium requests); the models of Copilot's own `auto` (MAI) have no list price and show none |

A session counts for the folder it started in, and a folder inside a SwarmBox worktree (`…/worktrees/<repo>/<name>/…`) counts for that
worktree, shown as `<repo>/<name>`. A newer agent that changes its format makes its adapter read nothing: `swarmbox-usage --check`
and `swarmbox-doctor` (check `usage`) flag an agent whose transcripts changed this week but gave no request.

## The cost is an estimate

The cost uses each vendor's list prices on the date in `PRICES_AS_OF` of `container/scripts/swarmbox-usage.py` (the report's
`prices_as_of`, shown under the Usage panel):
Claude's [pricing page](https://platform.claude.com/docs/en/about-claude/pricing), OpenAI's
([Standard tier](https://developers.openai.com/api/docs/pricing), short context) and Google's
([Standard paid tier](https://aistudio.google.com/docs/pricing)) and xAI's ([API pricing](https://docs.grok.com/developers/pricing)). Each request is priced on its own, per kind of token:

| Kind | Price |
|------|-------|
| Input | the model's input price |
| Output | the model's output price (thinking and reasoning included) |
| Cache read | the model's cache-hit price: 0.025x the input price on Fable / Mythos 5.1 and 5.2, 0.05x on Opus 5.6 and 5.5, Sonnet 5.6 and 5.5 and Gemini 4 Neon, 0.25x on Grok 4.7 and 4.6, 0.15x on Grok 4.5, 0.16x on Grok 4.3 and 4.20, 0.1x on the others |
| Cache write | 1.25x the input price for a 5-minute write, 2x for a 1-hour one (the transcript says which) |
| Web search | $10 per 1,000 searches |

Then the modifiers of the request: fast mode (`speed: fast`) at 2x and US-only inference (`inference_geo: us`) at 1.1x, on every kind
of token; Claude Haiku 5.5's higher prices for a prompt (input + cache reads + cache writes) over 100,000 tokens. The report splits the
cost by kind (`cost_kinds`), gives the cache hit rate (`cache_hit`: cache reads / input) and what the cache saved
(`cache_saved`: the reads at the input price less what they cost, less the premium of the writes). The JSON report also has each
model's list price (`models`), the period before per kind (`previous`) and, with `--timeline`, the hours of the period before
(`previous_timeline`), each hour's tokens per group and kind (`group_kinds`) and per worktree (`worktrees`: tokens and dollars).

A built-in price matches the model's id exactly, or with a date or a context tag after it (`claude-sonnet-4-5-20250929`,
`claude-opus-4-6[1m]`), never a newer model that only starts like an older one. A model that has none there is priced by the first of:

1. **The catalog**: the vendors' own prices from [models.dev](https://models.dev), a public list. `swarmbox-usage --ingest` (the Web
   Studio runs it every hour) downloads it only when a model of the last 30 days has no price of its own, at most once a day, and again
   after a week while one of its prices is in use. The request is a plain GET that says nothing of the box or its models; the prices are
   kept in `usage-prices.json` beside the ledger. A report never waits for the network. `$SWARMBOX_USAGE_CATALOG` names another address
   with the same format, or `off`.
2. **The nearest version of its family** (`claude-opus-5-9` at the price of `claude-opus-5-6`): an estimate, marked `≈` in the panel,
   named under the report, and in the JSON as the model's `price_like`. It gives way to the real price when the catalog has it.

Prices are applied when the report is made, so a price that arrives later also corrects the days before it.

Not counted: Batch API and Priority Tier prices (the agents run neither), long-context surcharges other than Haiku 5.5's (Grok's, for a prompt of 200,000 tokens or more, cannot be seen: grok records each turn, not each request), code execution
container time, and a partner cloud's own prices.

A subscription (Claude Max, ChatGPT Pro, Google AI Ultra) is billed differently, so read the cost as what the work would cost on the
API, not as a bill. A model without any of these prices (a local one) shows its tokens and `—`, and a total that leaves such tokens out ends with `+` (the panel
says how many tokens have no price). A prices file adds or replaces prices; its ids are prefixes (the longest one that starts the
model's id wins):

```json
{"gemini-4-hydrogen": {"input": 1.25, "output": 10, "cache_read": 0.125}}
```
