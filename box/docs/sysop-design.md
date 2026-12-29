# The sysop: design record

Status: implemented; this page keeps the decisions that hold in the code today and why. How to use the sysop: [sysop.md](sysop.md).

The code is `container/addons/sysop/lib/swarmbox_sysop/` (the service, the MCP server, the model, automations, sessions, the
feed of the sessions, summaries), the agents' `agent/chat.mjs` (how each one is closed and read) and `agent/agent.conf`, and the Web Studio's
`container/web/herdr/` (`bots-link.mjs`, `bots-view.mjs`, `public/app/sysop-chat.js`), which knows it only by the bots service ([bots.md](bots.md)).

## Why a CLI brain behind MCP

The brain is a coding-agent CLI (Claude Code, Antigravity) run headless, not a call to a model API. The CLI is what lets the brain use the
user's subscription login, and it lets any agent that speaks MCP be the brain.

Its only way to act is the sysop's MCP server. The brain must *ask* for every action so the host can check the arguments, rate the risk, ask
for approval, count the budget and audit it (`policy.py`, `risk.py`, `audit.py`). A ready-made agent CLI accepts custom tools only through
MCP; letting it use its own shell would skip all of that, and parsing actions out of its text would be a fragile protocol of our own. So
the server does not trust the brain: policy, risk, approval and budget live in the server and the service, never in the prompt. A tool the
agent tried by itself and was refused is a security event in the goal's log (`denied`).

## The model

The brain is a **session of the core with a closed agent** ([chat-mode.md](chat-mode.md), "A closed agent"; `contracts/box-v1`, `profile`). The Sysop
asks for it as any client asks (`model.py`), so it holds no process, reads no agent's output and knows no agent from another: which ones can be
closed, how each is started, resumed, stopped and read is its adapter's, one for the Chat and for the Sysop.

- **One session per conversation**, not listed, owned by `bots`/`sysop-<id>`. Its name and what it was opened with are in `model.json` in the folder of
  the conversation. New instructions, a new login or another model are told to the same session, which goes on; another agent, or a conversation begun
  again, is another session, and the one before is closed with all it kept.
- **What closes it** (`model.profile`): the instructions, one MCP server (the proxy, below), the login a connect saved. The rest is the engine's and the
  adapter's: a home of its own, an environment built from an allowlist, no call of its own, writes shut in by Landlock.
- **It fails closed.** Any part of the profile that cannot be had is a session that does not start, and the goal says why. A kernel without Landlock
  starts none, unless a person says so (`SWARMBOX_SYSOP_SANDBOX=0`). Landlock is defence in depth, not the boundary: the boundary is that the agent has no
  shell and no file calls, and that the policy is in the server.
- **A goal is one message.** `Model.run_goal` follows the changes of the conversation (`GET /v1/sessions/ID/changes`, held), sends the message once it
  knows what was there before, and tells what comes to the goal's `EventLog`. The message has a name of its own, so it is asked again while the core is
  away and goes to the agent once.
- **Stop is the session's stop.** The turn ends in about 0.01 s and the process stays. A turn that does not end within `STOP_WAIT` (3.5 s) is stopped
  again, which ends its process; the next goal goes on in the same conversation.
- **After a restart of the service** the session is still there: a turn cut short is stopped (`Model.settled`) before the next goal. Sessions of
  conversations that ended while nobody looked are closed when the service tidies (`model.ours`).
- **One MCP server per goal behind a reconnecting proxy** (`mcphost.py`, `mcpproxy.py`). The agent starts its MCP server once and keeps the connection,
  but the sysop's server must stay per goal: it holds the goal's context (folder, audit binding, time budget) and the policy's memory of what was typed.
  So the profile names only the proxy, which connects to the conversation's socket when a request arrives and it has none; when the server closes (the
  goal ended) the proxy stays; a request with no server behind it gets a JSON-RPC error from the proxy.
- **The MCP server is outside the walls.** Landlock is inherited by children, and the server legitimately writes far outside the brain's home (the
  audit, `swarmbox-tabs` and herdr-core's locks, `git` for a merge). So the service runs it, with its own environment, and it never sees the brain's
  login. Connecting to a unix socket that exists is not a filesystem write, so the proxy works inside. The socket is in the private run folder, mode
  0600, and takes one connection.
- **`sysop.max_steps` is the policy's** and `sysop.max_seconds` the service's: no limit is asked of the agent, whose own would count across goals.
- **Connect: a token of its own, never a copied `.credentials.json`.** A refresh rotates Claude's refresh token, so a copy of its login file would log
  the other side out. A user who logged in only in a tab gets a token of the brain's own from the agent's `BRAIN_CONNECT` (Claude Code: `claude
  setup-token`, a one-year token). `connect.py` runs it in a pseudo-terminal with a home of its own under the run folder (removed at the end; the
  user's `~/.claude` is never touched), reads the link and the token from the screen, and passes the pasted code through a 0600 file, never an
  argument. The token goes to `<state>/sysop/login.json` (0600). A token in the box's environment always wins.
- **A copied sign-in where it does no harm** (`BRAIN_SIGN_IN`, Antigravity): Google's refresh token does not rotate, so the brain's home gets a copy of
  that one file when there is no key. The Studio is told `via: agent`: there is nothing to connect.

**The one-shot calls** (`oneshot.py`): the tab namer (`autoname.py`), the tab summaries (`summary.py`) and the digests (`digest.py`) ask one question
and get one answer, with no conversation and nothing to call, so they are no session: the agent's `NAMER` or `DIGEST` command, in a home of its own, with
the same built environment and shut in by the same `swarmbox_enclose.py`. With no token they do not read the user's login, unless
`SWARMBOX_SYSOP_FAST_USE_TAB_LOGIN=1`.

## Streaming

What the model is doing (its text, the action it chose, the arguments it is typing, the approval it waits for) reaches every client as it
happens, in order and resumable, with no polling hop between the model and the screen.

```
 agent --stdio-- mcp-proxy --unix socket--> MCP server (hosted by the service)
     | adapter, Chat engine, core                    | events on its stdout
 service: changes of the conversation --> EventLog <-+  (one writer, one seq)  --> goals/<id>/events.jsonl
                                             bots service: inotify tail + compacted replay --> WebSocket --> page: reducer, paced reveal
```

- **Neutral events.** `model.py` turns the items of the conversation, the same for every agent, into the events of a goal (`thinking`,
  `text.delta`/`text`, `action.start`, `action.args`, `say.delta`, `reply.delta`, `usage`, `denied`); the MCP server adds `call`, `approval`, `typing`,
  `call.end`, `say`, `done`; the service adds `state`.
- **One writer.** The service is the only writer of a goal's `events.jsonl` (`events.EventLog`, one lock across the thread that follows the
  conversation, the server's reader and the main thread), so the log has one order. Deltas past 32 MB are dropped; blocks, actions and states are
  still written.
- **Correlation by tool-use id.** Claude Code passes the model's tool-use id with every `tools/call` (`_meta.claudecode/toolUseId`); the
  server puts it in its `call` and `call.end` events, so they join the adapter's `action.start`/`action.args` of the same block exactly, also
  for parallel calls. The item of the call has the same id. Antigravity passes no id.
- **inotify and replay.** `events.jsonl` is the broker: the bots service watches it with inotify (a slow poll is the fallback) and tells whoever listens, and a page that
  connects gets the goal's events so far, compacted (consecutive deltas of one block merged, which loses nothing), then the live ones. A
  reloaded page, a phone, a restarted service lose nothing. The bus is not the transport: one connection per publish, no replay.
  Under backpressure a block's deltas are joined for that client; nobody blocks or buffers without bound.
- **Pacing** (`paceLive` in `public/app/sysop-chat.js`). The deltas come unevenly: free text in a steady ~30 chunks a second, a call's
  arguments smoothly with one model and in bursts with another (a whole reply in 0.1 s), thinking as a hidden block that can last seconds. So
  the page reveals a burst at a steady rate that catches up within a few hundred milliseconds, and shows "thinking" from a thinking block's
  start.
- **Following a run** (`public/app/sysop-follow.js`). A `run` that is allowed sends `typing` (the tab, an agent or a shell) just before it
  types: the send's check and the settled screen that `call.end` waits for take up to several seconds. On a phone, a page that gets it live
  with the Sysop's sheet up closes the sheet and shows that tab, its newest lines. A desktop never moves (its panel sits beside the
  terminal), nor does a replay, a schedule's or trigger's run, or a hidden page.
- **`done` is final.** The CLI writes one more message after `done`, which costs time and tokens. The prompt says `done` is the last thing of
  a turn and its result says to write nothing more; after it every call is refused and `done.json` keeps the first reply. The model is
  stopped `AFTER_DONE` (0.25 s, time for the answer to reach it) after the first `done` unless its turn ended by itself.
  What the brain writes after `done` is dropped from the goal's events (`brain.after_done` counts it).
- **The stop note.** A call the server had run when a stop arrived can be recorded in the CLI's transcript as rejected, and the resumed
  model then says it never ran. So the next goal of the session starts with the host's short list of the calls that did run (from the goal's
  `call.end` events, `history.save_stop_note`). A restart of the service leaves the same kind of note for the goal it cut short.

## The agents in the tabs

**`observer_adapter.py`** reads the agents in the tabs, most structured first:
- L0, native signals: the OSC 7501 status herdr-core reports ;
- L1, the agent's own transcript, bound to the tab by `<SB_RUN_DIR>/tabs/<tab>.session.json`, by the `.jsonl` the process holds open
  (`/proc/<pid>/fd`, Codex), or by an SQLite query filtered by folder and start time (OpenCode); ambiguous bindings fall through;
- L3, the redacted screen.

**The `read_agent_activity` boundary.** The agents' folders (`.claude`, `.gemini`, `.codex`, OpenCode's) also hold their logins, so
`read_file` keeps refusing them (`SECRET_DIRS`) and transcripts get a tool of their own: the path is resolved with `realpath` and must be
under that agent's allowlisted transcript root (no symlink out, no name in `SECRET_FILES`); only structured turns are extracted, never the
raw file; all of it passes `swarmbox-tabs redact` fail-closed (a filter that fails returns nothing); and it is capped and framed as untrusted
data with a nonce.

## Events and stalls

The Sysop does not watch the tabs: the core of the box does ([core.md](core.md)). `feed.py`, a thread of the service, asks the core for its events
one held page after another (`GET /v1/events?after=…&wait_s=50`), finds the tab of each session (`swarmbox session list`, by the session it names) and
gives each part what concerns a tab: `start`, `status`, `blocked`, `resumed`, `stalled`, `cwd`, `gone`. The triggers and the follow-ups, the names, the
summaries and the digests follow it in the same process; a shell is told only to the triggers. No model, no Web Studio and no bus are in the way.

- **Nothing is missed over a restart of the service**: the cursor and what was known of each session are in `<SB_RUN_DIR>/sysop/feed.json`.
- **When the core cannot go on from there** (another journal) the sessions of now are compared with the known ones, and what changed is told once.
- **While the core does not answer**, the triggers look at the tabs every 3 s themselves.
- An agent is `stalled` when the core says so (`stuck_since`, [stuck-detector.md](stuck-detector.md)). There is one detector in the box.

**The brain never sees the raw stream.** The deterministic parts follow the feed; the brain gets `box_state`, the goal or trigger that
woke it, and facts on demand (`read_agent_activity`, `read_tab`).

## Fire and forget

A goal that waits holds the conversation: what the user asks meanwhile only reaches the goal that waits. So a goal starts work, ends, and a
later goal takes the result.

- **`run` has `then`**: one line saying what to do when the tab comes to rest. It is one call, so there is no moment between the typing and the
  promise, and the brain need not choose names, states and limits. The record is a trigger (`follow`, `max_runs` 1) in `automations.json`,
  listed, paused and cancelled like any other. A one-shot `done` trigger on a tab that works becomes one too.
- **A state, not a change** (`FollowWatch`). A trigger that fires on a change misses a turn that ended before it was kept, and takes the end of
  the turn that went on for the answer to a message queued behind it. A follow-up asks whether the tab is at rest, and stayed so for
  `FOLLOW_QUIET` (4 s). The feed says it at once; a look at the tab list every `FOLLOW_CHECK` (15 s), only while a follow-up is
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
- **Triggers follow the feed.** `blocked`, `idle`, `working`, `done`, `stalled` and `gone` fire on what the core tells
  (`service.handle_event`, `TriggerWatch.on_event`), with no polling; only `text` triggers (a regex on the screen) read the screen, every
  3 s, and only their tabs. `done` and `idle` are one thing for who waits: the turn is over.
- **A shell has a state too**: it works while a command runs in it, and the end of the command is the end of a turn. The namer, the
  summaries and the digests do not spend on a shell, and a quiet build is never stuck.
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
queue). A message never delivered (the goal ended without another call) runs as its own goal, first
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
folder. It is shown as the tooltip of the Studio's tab card.

- **It decides nothing**: it never feeds an approval, the autonomy level, the brain or an automation, and the raw screen is a tap away.
- **No tools**: the call is the agent's `NAMER` with the summary's own system prompt, no MCP and no settings (`oneshot.py`). The screen is
  untrusted (it can carry words aimed at a model), so a call with nothing to call is the safe shape; the answer is capped and shown as plain
  text.
- **The JSON answer**: one object `{"text", "attention"}`; anything else becomes plain text (its first 300 characters, `attention: none`). A
  failure keeps the previous summary; there is no retry of its own.
- **Event-driven**, following the feed, with no polling.
- **Cost gates**, cheapest first: `sysop.summaries` (`auto` only while someone watches: a connected Web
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
| conversation (`conversation.json`), the session of its model (`model.json`), stop and restart notes | notes (`notes/`): every goal of every session lists them |
| the model's process and home, MCP socket | automations (`automations.json`); a trigger's run goes to the session that made it, a schedule's to `default` |
| queue (`max_goals` each), current goal, stop | audit file, system events |
| optional scope and autonomy override (`sessions.json`) | tab names, tab summaries, digests |

- **The scope is a hint**: a non-`all` scope adds one line to the goal's text (`service.execute`); the MCP server keeps it in its context but
  enforces nothing.
- **The autonomy override** wins over the level of Settings › Sysop and `sysop.autonomy` for that session's goals.
- **Two sessions, one tab:** `run` and `input` hold a non-blocking per-tab lock (`mcpserver._tab_write_lock`, files under
  `<state>/sysop/tab-locks/`); the other session's call is refused at once and names the holder. There is no ceiling on how many sessions
  run goals at once beyond `MAX_SESSIONS` (24 active).
- **Automations:** `enqueue_auto` sends a run to the session its record names when that session exists and is not archived, else to
  `default`. A trigger and a follow-up name the session that made them; a schedule names none, so its runs go to `default`.
- **Many sessions are cheap**: the engine of the Chat ends an agent with nothing to do for 30 minutes (an idle Claude Code holds about 150 MB) and
  starts it again, in the same conversation, with the next message.
- **The default session is in `<state>/sysop/` itself**, so clients that know nothing of sessions (the cockpit, the CLI without `--session`) work; others
  live
  under `<state>/sysop/sessions/<id>/` (0700, files 0600).
