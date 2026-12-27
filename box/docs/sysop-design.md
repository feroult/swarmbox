# The sysop: design record

Status: implemented; this page keeps the decisions that hold in the code today and why. How to use the sysop: [sysop.md](sysop.md).

The code is `container/addons/sysop/lib/swarmbox_sysop/` (the service, the MCP server, the brain runtime, automations, sessions, the
sentinel, summaries), the agents' `agent/brain.py` and `agent/agent.conf` (what each CLI needs), and the Web Studio's
`container/web/herdr/` (`sysop-store.mjs`, `session-hub.mjs`, `public/app/sysop-chat.js`, the mobile routes). The routes, schemas and
signatures the phone app uses are not described here: they are the contract, [../../contracts/README.md](../../contracts/README.md), and
its architecture page, [../../mobile/docs/architecture/04-contracts.md](../../mobile/docs/architecture/04-contracts.md).

## Why a CLI brain behind MCP

The brain is a coding-agent CLI (Claude Code, Antigravity) run headless, not a call to a model API. The CLI is what lets the brain use the
user's subscription login, and it lets any agent that speaks MCP be the brain.

Its only way to act is the sysop's MCP server. The brain must *ask* for every action so the host can check the arguments, rate the risk, ask
for approval, count the budget and audit it (`policy.py`, `risk.py`, `audit.py`). A ready-made agent CLI accepts custom tools only through
MCP; letting it use its own shell would skip all of that, and parsing actions out of its text would be a fragile protocol of our own. So
the server does not trust the brain: policy, risk, approval and budget live in the server and the service, never in the prompt. A tool the
CLI tried and refused (`permission_denials` in its result) is a security event in the goal's log.

Everything specific to one CLI (its output format, how it resumes a session, how it is stopped, how it says it is not logged in, where its
configuration lives) is declared by its addon (`agent.conf` keys `BRAIN`, `BRAIN_FORMAT`, `BRAIN_RESUME`, `BRAIN_STOP`, `BRAIN_HOME_ENV`,
`BRAIN_LOGIN_FAILURE`, `BRAIN_CONNECT*`, and its `agent/brain.py` adapter), never written in the sysop. A brain is a command line, not code
inside SwarmBox: with a template there is one rule, the brain gets tools and the host policy sits in front of them whatever the brain is.

## The hermetic brain

The brain is a least-privilege worker: it sees exactly the sysop's tools, no configuration of the user, no secret but its own login, and
nothing it does reaches the box outside the MCP server.

- **Claude Code's three switches**, each needed for its own reason (measured with hooks on five events and a CLAUDE.md canary in a fake user
  home and a project):
  - `--setting-sources ''` stops the hooks of the user's **and the project's** settings (a `.claude/settings.json` in the working folder).
    Without it every hook ran, a door around `--tools ''` and the MCP policy.
  - `CLAUDE_CONFIG_DIR` (`BRAIN_HOME_ENV`) set to the brain home moves the session, the user's skills and memory out of `~/.claude`.
    `--setting-sources ''` alone kept the user's skills and session folder.
  - `--settings {agent_dir}/brain-settings.json` (`{"disableAllHooks": true}`, a read-only file of the addon) stops hooks on its own: belt
    and braces. `agent.conf` takes no double quotes in a value, hence a file and the `{agent_dir}` placeholder.
  - `--disable-slash-commands` takes the CLI's built-in skills and slash commands out (19 and 53 without it). The token count was the same
    in every variant: the isolation is about what runs and where the session lives, not about tokens. With `--system-prompt` in print mode
    no CLAUDE.md is loaded.
- **Antigravity** gets the same result its own way (`agent/brain.py`): HOME is the brain home, its MCP config and its rules (`AGENTS.md`,
  the system prompt) are written there, and its `--settings` file allows `mcp(sysop/*)` and denies every built-in file, shell and web action.
- **A fixed working folder**, the brain home's `work/`, so the CLI session is one folder of the sysop and `--resume` does not depend on a path
  that changes every goal.
- **The environment by allowlist** (`brain.environment`, `BASE_ENV`): `PATH`, `HOME` (the brain home), the locale, time zone, proxies and
  certificates, the agent's `SECRET_ENV`, the variables of its template, its home variable and a private `TMPDIR`. The CLI works with nothing
  else. Claude Code passes its environment to its MCP servers except its own `CLAUDE_CODE_OAUTH_TOKEN`: what the brain does not get, the MCP
  server does not get either, and the server never sees the login.
- **Limits:** its own process group, a death signal tied to the service, `RLIMIT_FSIZE` (a brain writing in a loop cannot fill the disk).
  Not `RLIMIT_NPROC`: it counts every process of the user, and the whole box runs as one user, so a cap low enough to matter (the brain peaks
  at 3 processes) would refuse its first fork. Not `RLIMIT_AS`: the CLI maps 5.6 to 7 GB of address space for 240 to 250 MB resident.
- **Landlock** (`landlock.py`, ctypes, applied in the child before `exec`): writes only under the brain home and `/dev` (a once-per-goal brain
  also the goal folder); reads stay open. A kernel that has Landlock but refuses a step fails the start (fail closed); a kernel without it
  runs the brain unsandboxed and the service says so (`sandbox: landlock | unavailable | off`). `/tmp` is never allowed: it holds the box's
  run folder. It is defence in depth, not the boundary.
- **The MCP server outside the sandbox.** Landlock is inherited by children, and the server legitimately writes far outside the brain's
  folders (the audit, `swarmbox-tabs` and herdr-core's locks, `git` for a merge). So the service runs it (`brain.McpHost`: `swarmbox-sysop mcp
  --socket PATH`, its own environment) and the brain's MCP config names only a proxy (`swarmbox-sysop mcp-proxy`) that carries bytes between
  the CLI's stdio and the socket. Connecting to an existing unix socket is not a filesystem write, so the proxy works inside the domain. The
  socket is in the private run folder, mode 0600, and takes one connection.
- **The real program, not the shim.** An agent's command in the box is a shim (install on first use, then exec through `swarmbox-addon run`).
  Inside the sandbox and with HOME the brain home it can neither take the addon lock nor find the user's install. So the service resolves
  the program first, outside both (`brain.real_program`: `swarmbox-addon where`, after `swarmbox-addon install` when needed), and puts its
  folder first in the brain's PATH.
- **Connect: a token of its own, never a copied `.credentials.json`.** An OAuth refresh rotates the refresh token, so a copy of a login file
  would log the other side out. A user who logged in only in a tab gets a token of the brain's own from the agent's `BRAIN_CONNECT` (Claude
  Code: `claude setup-token`, a one-year token). `connect.py` runs it in a pseudo-terminal with a home of its own under the run folder (removed
  at the end; the user's `~/.claude` is never touched), reads the link and the token from the screen, and passes the pasted code through a
  0600 file, never an argument. The token goes to `<state>/sysop/login.json` (0600, outside every brain home: the brain may read it, never
  write it). A token in the service's environment always wins; the resident brain is restarted when its login changes (`brain.login_key`, a
  fingerprint, never the token).

## Streaming

What the model is doing (its text, the action it chose, the arguments it is typing, the approval it waits for) reaches every client as it
happens, in order and resumable, with no polling hop between the model and the screen.

```
 brain CLI --stdio-- mcp-proxy --unix socket--> MCP server (hosted by the service)
     | stdout pipe                                   | events on its stdout
 service: reader --> stream.jsonl (raw)              |
                 --> adapter --> EventLog <----------+  (one writer, one seq)  --> goals/<id>/events.jsonl
                                    gateway: inotify tail + compacted replay --> WebSocket --> page: reducer, paced reveal
```

- **Neutral events.** An adapter turns one CLI's output into events (`session`, `thinking`, `text.delta`/`text`, `action.start`,
  `action.args`, `say.delta`, `reply.delta`, `usage`, `denied`); the MCP server adds `call`, `approval`, `typing`, `call.end`, `say`, `done`; the
  service adds `state`. The adapters live in `events.py` (the plain `text` one), `brain_adapter.py` (the protocol and the shared runner) and
  each agent's `agent/brain.py` (`ClaudeStreamAdapter`, `AgyStreamAdapter`). An adapter tolerates unknown events; `stream.jsonl` keeps the raw
  bytes for the audit.
- **One writer.** The service is the only writer of a goal's `events.jsonl` (`events.EventLog`, one lock across the brain's reader, the
  server's reader and the main thread), so the log has one order. The reader thread only reads, writes and queues: a stalled reader would
  block the brain on its standard output. Deltas past 32 MB are dropped; blocks, actions and states are still written.
- **Correlation by tool-use id.** Claude Code passes the model's tool-use id with every `tools/call` (`_meta.claudecode/toolUseId`); the
  server puts it in its `call` and `call.end` events, so they join the adapter's `action.start`/`action.args` of the same block exactly, also
  for parallel calls. The extraction is the adapter's (`supports_tool_use_id`); Antigravity passes no id.
- **inotify and replay.** `events.jsonl` is the broker: the gateway watches it with inotify (a slow poll is the fallback), and a page that
  connects gets the goal's events so far, compacted (consecutive deltas of one block merged, which loses nothing), then the live ones. A
  reloaded page, a phone, a restarted gateway or service lose nothing. The bus is not the transport: one connection per publish, no replay.
  Under backpressure the gateway coalesces a block's deltas for that client; it never blocks or buffers without bound.
- **Pacing** (`paceLive` in `public/app/sysop-chat.js`). The deltas come unevenly: free text in a steady ~30 chunks a second, a call's
  arguments smoothly with one model and in bursts with another (a whole reply in 0.1 s), thinking as a hidden block that can last seconds. So
  the page reveals a burst at a steady rate that catches up within a few hundred milliseconds, and shows "thinking" from a thinking block's
  start.
- **Following a run** (`public/app/sysop-follow.js`). A `run` that is allowed sends `typing` (the tab, an agent or a shell) just before it
  types: the send's check and the settled screen that `call.end` waits for take up to several seconds. On a phone, a page that gets it live
  with the Sysop's sheet up closes the sheet and shows that tab, its newest lines. A desktop never moves (its panel sits beside the
  terminal), nor does a replay, a schedule's or trigger's run, or a hidden page.
- **`done` is final.** The CLI writes one more message after `done`, which costs time and tokens. The prompt says `done` is the last thing of
  a turn and its result says to write nothing more; after it every call is refused and `done.json` keeps the first reply. The runtime stops
  the brain `GRACE_AFTER_DONE` (0.25 s, time for the tool result to reach the CLI) after the first `done` unless its turn ended by itself.
  What the brain writes after `done` is dropped from the goal's events (`brain.after_done` counts it).
- **The stop note.** A call the server had run when a stop arrived can be recorded in the CLI's transcript as rejected, and the resumed
  model then says it never ran. So the next goal of the session starts with the host's short list of the calls that did run (from the goal's
  `call.end` events, `history.save_stop_note`). A restart of the service leaves the same kind of note for the goal it cut short.

## The resident process

One brain process per session lives across goals (`brain.Runtime`), so a goal does not pay a start.

- **A goal is one user message** on its standard input; its end is that turn's result. The system prompt is fixed for the life of the
  process, so the source note of each goal travels with the message.
- **Stop is an interrupt, not a signal**: the CLI's own interrupt on its input ends the turn in about 0.01 s, the process and its session
  stay, and the model's record of what ran is true. A turn that does not end within `INTERRUPT_WAIT` (3 s) gets its process group killed;
  the next goal starts a new process on the same session.
- **One MCP server per goal behind a reconnecting proxy.** The CLI starts its MCP server once and keeps the connection, but the sysop's server
  must stay per goal: it holds the goal's context (folder, audit binding, time budget) and the policy's memory of what was typed. So the proxy
  (`mcp-proxy --reconnect`) connects to the session's stable socket when a request arrives and it has none; when the server closes (the goal
  ended) the proxy keeps its stdout open; a request with no server behind it gets a JSON-RPC error from the proxy. Each McpHost takes one
  connection and is stopped before the session's next goal starts.
- **Hibernation.** A resident brain with no goal for `SESSION_IDLE_TTL` (900 s, `SWARMBOX_SYSOP_SESSION_TTL`) is ended: an idle Claude Code
  holds about 150 MB. The next goal starts it with `--resume`, so the conversation goes on.
- **Session-id rules.** The id the service keeps is the one of a turn's init line (when a session really runs), tagged with the home that
  wrote it (`session_home`) and the brain (`session_brain`): an id is only resumed by the same brain in the same home. A `--resume` the CLI
  refuses fails that goal with the CLI's words, the id is cleared and the next goal starts a new session. **+ New** clears the id.
- **Which brains are resident** is the adapter's (`adapter.is_resident(words)`, else `supports_resident`, else a template with
  `--input-format stream-json`; `brain.is_resident`). Claude Code and Antigravity are resident; any other template runs once per goal.
- `--max-turns` is not in the resident preset (it would count across goals): `sysop.max_steps` is enforced by the server's policy and
  `sysop.max_seconds` by the service. Lines the CLI writes between goals go to the brain home's `idle.log` (at most 1 MiB).

## Adapters

**`BrainAdapter`** (`brain_adapter.py`, implemented by each agent's `agent/brain.py` and loaded through the agent registry) holds what differs
between CLIs: `supports_resident`, `supports_tool_use_id`, `is_resident`, how the goal and the interrupt are encoded, `is_turn_end`,
`extract_session_id`, `extract_result`, the stream adapter, `prepare_home` and `prepare_mcp_config` (Antigravity writes its MCP config and
rules into the brain home), and how its tools are named to it. `supports_live_steer` is declared but unused: steering always goes through the
next tool result (see "Steering"). The plain `BrainAdapter` is the fallback for a template whose program is not an agent.

**`run_fast`** is the one runner of the one-shot calls: the tab namer (`autoname.py`), the tab summaries (`summary.py`) and the digests
(`digest.py`). It gives them the brain's isolation: the real program, the environment by allowlist in the brain home, Landlock on the brain
home and `/dev`, `RLIMIT_FSIZE` and the death signal. With no token in the environment it does not read the user's login, unless
`SWARMBOX_SYSOP_FAST_USE_TAB_LOGIN=1`.

**`ObserverAdapter`** (`observer_adapter.py`) reads the agents in the tabs, most structured first:
- L0, native signals: the OSC 7501 status herdr-core reports (the sentinel's input);
- L1, the agent's own transcript, bound to the tab by `<SB_RUN_DIR>/tabs/<tab>.session.json`, by the `.jsonl` the process holds open
  (`/proc/<pid>/fd`, Codex), or by an SQLite query filtered by folder and start time (OpenCode); ambiguous bindings fall through;
- L2, `parse_dialog`: a structured description of an open dialog, with `fallback: "raw_lens"` and no options when they cannot be read with
  confidence (clients then invent no buttons). It lives in `observer_adapter.py`, not in each agent's `screen.py`;
- L3, the redacted screen.

**The `read_agent_activity` boundary.** The agents' folders (`.claude`, `.gemini`, `.codex`, OpenCode's) also hold their logins, so
`read_file` keeps refusing them (`SECRET_DIRS`) and transcripts get a tool of their own: the path is resolved with `realpath` and must be
under that agent's allowlisted transcript root (no symlink out, no name in `SECRET_FILES`); only structured turns are extracted, never the
raw file; all of it passes `swarmbox-tabs redact` fail-closed (a filter that fails returns nothing); and it is capped and framed as untrusted
data with a nonce.

## Events and stalls

The sentinel (`sentinel.py`, a thread of `swarmbox-sysop serve`) observes herdr-core directly, with no model and no Web Studio, and
publishes on the bus over one persistent connection (`busclient.Bus`, no process per event):
- `box.events`: six turn events, `agent.turn.started`, `agent.activity`, `agent.dialog.opened`, `agent.dialog.resolved`, `agent.stalled`,
  `agent.turn.ended`, plus `tab.gone` (`box_events.py`). `agent.activity` is ephemeral (at most one a second): never journalled, audited or
  pushed. Tokens, single reads and test output stay in the transcript, read on demand.
- `tab.events` (`start`, `turn`, `status`, `blocked`, `cwd`), which the namer, the summaries and the digests follow, so they work headless.
  The gateway also still emits `tab.events` (`emitBusTabEvents` in `session-hub.mjs`).
- `<SB_RUN_DIR>/sysop/sentinel.json` (dialogs, stalled tabs, pulses) and `activity.json`, which the Studio and `box_state` read.

**The stall rule.** herdr-core's event stream carries no output bytes, and a terminal's `status_ms` alone fails: a 12-minute build stays
`working` while it prints. Attaching to every terminal would duplicate every PTY. So every 30 s, and only for tabs that are working or whose
agent reports no status, the sentinel compares three independent signals: the bound transcript's size and mtime, a hash of the screen, and
the foreground process's CPU time (`/proc/<pid>/stat`). `agent.stalled` is emitted only when all three stood still for the threshold (600 s,
`SWARMBOX_SYSOP_STALL_SECONDS`; there is no config key), never for an editor, pager, `ssh` or REPL in the foreground.

**The brain never sees the raw stream.** The deterministic parts consume `box.events`; the brain gets `box_state`, the goal or trigger that
woke it, and facts on demand (`read_agent_activity`, `read_tab`).

## Attention

The phone's notifications are routed by severity (`attention-engine.mjs`), so a person is interrupted for what needs them and not for
noise:
- **P0** (a high-risk approval, an urgent `notify`): pushed at once, with a short-lived, single-use, cancel-only token bound to that
  approval: a lock screen can cancel, never allow.
- **P1** (a dialog, a stalled agent, a question, a turn that failed, a warn `notify`): a grace window (20 s): nothing is sent when it resolves
  within it, or when a client in the foreground is looking at that agent.
- **P2** (a long task, over 2 minutes, that finished): coalesced over 15 s, so several agents finishing together are one push.
- **P3** (short tasks, ambient changes, pulses): never pushed.
- **Revocation:** resolving an approval, dialog or question anywhere sends a silent revocation that clears it on the other devices.
- **The step-up lease** (`mobile-auth.mjs`): 30 s, scoped to one device and one agent, for typing into a terminal or answering a dialog. It is
  never accepted for `approve.high`: a high-risk approval always needs a fresh step-up.

## Fire and forget

A goal that waits holds the conversation: what the user asks meanwhile only reaches the goal that waits. So a goal starts work, ends, and a
later goal takes the result.

- **`run` has `then`**: one line saying what to do when the tab comes to rest. It is one call, so there is no moment between the typing and the
  promise, and the brain need not choose names, states and limits. The record is a trigger (`follow`, `max_runs` 1) in `automations.json`,
  listed, paused and cancelled like any other. A one-shot `done` trigger on a tab that works becomes one too.
- **A state, not a change** (`FollowWatch`). A trigger that fires on a change misses a turn that ended before it was kept, and takes the end of
  the turn that went on for the answer to a message queued behind it. A follow-up asks whether the tab is at rest, and stayed so for
  `FOLLOW_QUIET` (4 s). Events of `box.events` say it at once; a look at the tab list every `FOLLOW_CHECK` (15 s), only while a follow-up is
  pending, covers a missed event and a restart. An agent that reports no state is at rest when two looks show the same screen.
- **A dialog on the way** starts a run that says what the agent asks, once per dialog, and the follow-up stays for the end.
- **Delivered, not dropped**: a follow-up whose turn comes while its last run still goes, or the queue is full, runs later; one whose run was
  lost or failed for the brain's reasons is made again (`FOLLOW_TRIES`). Two on one tab, in one conversation, join into one run.
- **It may be chained without approval**, unlike any automation made by an automation: it runs once and only answers for what its run typed.
  `FOLLOW_CHAIN` (10 in a row) ends two agents talking through the sysop for ever.
- **The host limits the waiting**, because a prompt alone did not: `wait` gives at most 10 s a call and 20 s a goal, and is refused on a tab
  with a follow-up of that goal. `run` stops reading an agent's tab after 1.5 s (its screen moves for as long as it works), and at once when the
  user writes.
- **Its reply is a turn of the chat**, not a line folded in its trigger's row, in the session that asked.

## Automations

- **Host-owned, not the CLI's scheduler.** An agent's own timer (Claude Code's `CronCreate`) lives in that process and acts through no
  policy, audit or panel; Antigravity's holds the turn open. So `schedule` and `trigger` are the sysop's tools and the service keeps them
  (`automations.json`, under an flock, written by the server, the CLI, the Studio and the service). The names and shape follow `CronCreate`
  (a cron line, a prompt), so a model knows how to use them.
- **Triggers are fed by `box.events`.** `blocked`, `idle`, `working`, `done`, `stalled` and `gone` fire from the sentinel's events
  (`service.watch_box_events`, `TriggerWatch.on_event`), with no polling; only `text` triggers (a regex on the screen) read the screen, every
  3 s, and only their tabs. Without the sentinel the thread polls `swarmbox-tabs list` as a fallback.
- **A shell has a state too.** It reports none, so the sentinel reads it from the foreground program (`policy.shell_state`): working
  while a command runs, and the command's end is a turn end (`done`). Those go on `box.events` only, never `tab.events` (the namer, the
  summaries and the digests do not spend on a shell), with no stall probe (a quiet build is not stuck). A trigger `idle` on a shell is
  made `done`.
- **A promise needs a trigger.** A goal ends at `done`, so "I will tell you when it ends" holds only with an automation behind it. The
  prompt says so, and `done` is refused once (`left_running`) while a command the goal typed in a shell still runs with no trigger on
  that tab and no schedule of the goal; a second `done` is taken, for a command meant to keep running (a server).
- **Fire on change**, never on a state that goes on; `cooldown` (default 5 min, at least 30 s) is the least time between runs.
- **One run at a time** per automation: when its last goal still waits or runs, the run is skipped and the Events tab says so.
- **An automation cannot grow automations**: a goal it started needs your approval to create one, at every autonomy level (a follow-up is the
  exception, see "Fire and forget").
- **Its tabs:** a run types only into a tab its prompt names, the tab it watches, or one it opened (kept in its record and reused), so a
  timer never types into the user's work.
- **Quiet is earned, checked twice.** A run that found nothing new may end `done(quiet: true)`, drawn as a line instead of a reply. Quiet is
  the exception: the first line of a run carries the previous run's outcome as the reference point, and the server records every effect
  (`mcpserver.effect`: typing, a tab action, a merge or remove, an automation change, `say`, `notify`, `ask`). `done(quiet)` after an effect,
  or with a long or multi-line summary, is refused once; `service.finish` checks `calls.jsonl` again and clears `quiet` when it finds one.
- **`max_runs` counts what the user got** (`counted`): a run the host or the brain failed (lost in a restart, the service stopping, a full
  disk or queue, any `brain_*` code, `incomplete`) does not count, so "stop after 6 runs" gives six real runs. Every automation still ends at
  `expires`, so one whose runs always fail does not run for ever.
- **The brain breaker** (`service.brain_breaker`): a logged-out or out-of-quota brain fails every run the same way. Three goals in a row with
  one such error class pause every active automation (`paused_by: "brain"`), told once; the next goal that works resumes them. A pause by
  hand is never undone by it, and the mark survives a restart.
- **Downtime runs once, late.** No schedule fires in the first 60 s after a start (the tabs come back first). A schedule due while the sysop
  was down fires once, never once per missed time, and says it is late; its next time is then counted from that run so it is not seconds
  after it. An `at` more than an hour late ends as missed. A run lost in a restart is not queued again (two runs of one schedule).
- **Limits:** `MAX_ACTIVE` 20 active automations, `MIN_EVERY` 60 s, `MIN_COOLDOWN` 30 s, `expires` at most 30 days.
- **What the user reads:** `about` (one plain line, required, refused with a tool name or a `key=value` in it) and `asked` (the user's own
  words), never the prompt, which is the brain's. `reword` lets a run write `about` and `name` again after the box's language changed.

## Steering

A message a person sends while a goal runs reaches that goal: the server adds it to the result of the brain's next tool call. The sources
that steer are `mcpserver.INTERACTIVE`: `web`, `panel`, `cockpit`, `voice`, `ui` and `agent`. Not `cli` (a script that sends goals expects a
queue) and not `app` (the phone's goals queue). A message never delivered (the goal ended without another call) runs as its own goal, first
in the queue. During a schedule or trigger run the message comes with its goal id, ends a running `wait`, and only the brain's `answer` ends
that goal, with the answer as its reply; one the run did not answer runs after it. A message never waits behind a queued timer run. Only a
goal of a person may move the user's view (`MAY_FOCUS`: `INTERACTIVE` without `agent`).

**`ask` is not an approval.** A question decides nothing by itself; the policy still rates what the brain does with the answer.

**`read_file` refusals** are judged on the real path, whatever the path or a link says: the logins and keys of the box and its agents
(`SECRET_DIRS`: `~/.ssh`, `~/.claude`, `~/.gemini`, `~/.codex`, `~/.config/gh`, `~/.aws`, ...), files named like credentials (`.env`,
`*.pem`, `*.key`, `auth.json`, `.netrc`, ...), a process's environment and memory, `/etc/shadow`. The text passes the box's one secrets filter
(`swarmbox-tabs redact`) and comes framed as untrusted data.

## Tab summaries

A summary (`summary.py`) is two or three sentences per tab, with an `attention`, made when a turn ends, a tab blocks, or an idle tab changes
folder. It is shown on the phone and as the tooltip of the Studio's tab card.

- **It decides nothing**: it never feeds an approval, the autonomy level, the brain or an automation, and the raw screen is a tap away.
- **No tools**: the call is the agent's `NAMER` with the summary's own system prompt, no MCP and no settings, through `run_fast`. The screen is
  untrusted (it can carry words aimed at a model), so a call with nothing to call is the safe shape; the answer is capped and shown as plain
  text.
- **The JSON answer**: one object `{"text", "attention"}`; anything else becomes plain text (its first 300 characters, `attention: none`). A
  failure keeps the previous summary; there is no retry of its own.
- **Event-driven**, following `tab.events`, with no polling.
- **Cost gates**, cheapest first: `sysop.summaries` (`auto` only while someone watches: a phone with its events socket open or a connected Web
  Studio page, both through `watching.json`, so a box nobody looks at spends nothing, and a crashed gateway stops the spending within 30 s);
  never the sysop's own tab or a quiet shell; not twice for the same input; per tab one every 20 s and 30 an hour; per box one call at a time
  and 120 an hour, pending work coalesced to the latest per tab. When someone starts watching, the tabs that changed are summed up once, the
  blocked and failed first. It does not wait for a running goal: it does not touch the tab, and waiting would hide the tabs a goal drives.
- **Kept** in `summaries.json`, not in the Studio's event feed.

Alternatives not taken: an "explain" goal of the brain (it queues behind a running goal, costs a full turn of the big model, gives a model
with tools untrusted text, and answers only when asked); a summary on every screen change (no cost bound, and they flicker); the summary in
the gateway (the sysop already owns the model calls, the login, the redaction and the audit); each agent's own summary (it needs every
agent's cooperation and can say anything about itself).

## Sessions

The sysop holds several conversations in parallel (`sessions.py`). The one mechanism serves all of them (one service, one policy, one
audit); what is split is what mixes contexts or serialises work.

| Per session | Global |
|---|---|
| conversation (`conversation.json`), CLI session id, stop and restart notes | notes (`notes/`): every goal of every session lists them |
| resident brain, brain home, MCP socket | automations (`automations.json`); a trigger's run goes to the session that made it, a schedule's to `default` |
| queue (`max_goals` each), current goal, stop | audit file, system events |
| optional scope and autonomy override (`sessions.json`) | tab names, tab summaries, digests, the sentinel |

- **The scope is a hint**: a non-`all` scope adds one line to the goal's text (`service.execute`); the MCP server keeps it in its context but
  enforces nothing.
- **The autonomy override** wins over the phone's level and `sysop.autonomy` for that session's goals.
- **Two sessions, one tab:** `run` and `input` hold a non-blocking per-tab lock (`mcpserver._tab_write_lock`, files under
  `<state>/sysop/tab-locks/`); the other session's call is refused at once and names the holder. There is no ceiling on how many sessions
  run goals at once beyond `MAX_SESSIONS` (24 active).
- **Automations:** `enqueue_auto` sends a run to the session its record names when that session exists and is not archived, else to
  `default`. A trigger and a follow-up name the session that made them; a schedule names none, so its runs go to `default`.
- **Hibernation** keeps many sessions cheap (see "The resident process").
- **The default session keeps the historical paths** (`<state>/sysop/conversation.json`, `<state>/sysop/brain/`, the socket key `brain`), so
  clients and scripts that know nothing of sessions (the cockpit, the CLI without `--session`, the phone) keep working; other sessions live
  under `<state>/sysop/sessions/<id>/` (0700, files 0600).
