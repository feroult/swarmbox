# The sysop

The `sysop` addon operates the box for you from a goal in plain words: "run the tests in the second tab", "ask Claude in the active tab to fix
the failing test". It looks at the tabs of the box (herdr-core terminals), types into them, looks again and tells you what happened.
It uses a **brain** (a coding-agent CLI run headless, Claude Code or Antigravity) to decide what to do, but the brain has no hands of its own:
every action goes through a tab, where you see it, and the host rates and may hold each one before it is typed.
This page says what is there and how to use it. The decisions behind it and their reasons are in [sysop-design.md](sysop-design.md).

## The path

```
goal (typed, spoken, or from a program) -> bus topic (sysop.topic, default `goal`) -> swarmbox-sysop serve -> the session's brain (resident)
brain -> tool calls (MCP) -> host policy -> swarmbox-tabs -> herdr-core tab        the panel shows each step
```

1. A goal is a line of text published on the topic of `sysop.topic` (default `goal`) of the bus ([design.md](design.md), section 6, "The
   bus"). It comes from `swarmbox-sysop goal "text"` in the box, `Ctrl+A g` in the cockpit, the Sysop panel of the Web Studio (`Alt+G` puts
   the cursor in its composer), the phone app, or any program that runs `swarmbox bus pub goal`. The `voice` addon publishes where
   `voice.topic` says: when that is the same name as `sysop.topic`, what you say into the microphone arrives as a goal. The two addons know
   nothing of each other; the shared name is the only connection. The sysop subscribes as a member of the group `sysop.group` (default
   `sysop`): two sysops in one group handle a goal once between them. Each goal carries a `source`, a label such as `panel`, `voice` or `cli`,
   and a `session` (default `default`, see "Sessions").
2. The resident `swarmbox-sysop serve` queues the goal in its session (at most `SWARMBOX_SYSOP_MAX_GOALS` wait, default 5; the next is
   dropped and audited). Each session runs one goal at a time, and different sessions run in parallel.
3. The goal reaches the brain with a compact, nonce-framed `[box state (workspace)]` snapshot (folders with their agents and live states,
   shells, parked sessions, installed agents) and, when the brain starts a new session, `[conversation so far]`. The brain can inspect
   further, act, check the settled screen, and end with `done`. The tools are served over MCP by `swarmbox-sysop mcp`, backed by
   `swarmbox-state`, `swarmbox-tabs`, `swarmbox-worktree` and `swarmbox-pins`. The bus carries goals only; the brain never sees it.
4. Before an action is typed, the host rates it and decides what must happen ("Autonomy", below). The panel shows the goal, its steps, the
   countdown and the approval prompt.

## The tools

| Tool | What it does |
|---|---|
| `box_state` | read-only world model (`swarmbox-state`): `section="workspace"` (default: active tab, `folders` with running agents, live OSC 7501 states, branch and pending worktrees for a repo, `was` (older names of a renamed tab), shells, parked sessions, installed agents), `"system"` (disk, memory, health, addons, MCP, nested containers), or `"all"`. A working agent also has `last_activity_s` (seconds since the newest of its status change, its transcript write and what the sentinel saw move, from `<SB_RUN_DIR>/sysop/activity.json`; left out when unknown) and `stalled` (true when the [stuck detector](stuck-detector.md) or the sentinel flags it and nothing newer moved, unless its status says it waits on a command it started). A shell has `state`: `working` while a program other than the shell runs in its foreground, else `idle` |
| `read_tab` | the text on a tab's screen now, with secrets removed and the highlighted parts marked `[sel]`, `[bg]`, `[err]` |
| `read_agent_activity` | the last turns of a coding agent's tab (1 to 10, default 3) from its own session transcript: the requests, a summary of its calls, the files it changed; the redacted screen when no transcript can be bound to the tab. Read-only, secrets removed (refused when the filter fails), framed as untrusted data |
| `run` | types text in a tab and presses Enter (a shell command, or a prompt for an agent; an agent that is working queues it); returns the settled screen. In a shell tab, `cwd` (an absolute path of an existing folder) runs the command there: the host types `cd -- '<cwd>' && <command>`, safely quoted; refused for an agent tab and for a missing folder. `then` (one line) is what the sysop does when the answer or the end comes, in a goal of its own ("It does not wait, it comes back", below) |
| `input` | types text or keys written in braces (`{Esc}`, `{C-c}`, `{Enter}`, `{Up}`) without Enter, to answer a program or interrupt it |
| `wait` | a short pause (at most 10 s, 20 s in one goal), or until a text or a regex shows on a tab: for a program that is opening, never for an answer |
| `tab` | tab and parked-session lifecycle (`action`: `open` with `agent`/`repo`/`cwd`/`name`/`worktree`, `focus`, `rename`, `close`, or `wake` a parked session); `open`/`wake` are low risk, `close` is high risk. Only the user moves their view: `open` and `wake` open the tab in the background, and `focus` is refused (`focus_refused`) unless a person typed the goal (a `schedule`, `trigger`, `cli` or `agent` goal never moves the view) |
| `worktree` | `action`: `status` (read-only), `merge` (medium) or `remove` (high); `target` is a live tab or a `pending_worktrees` id, branch or path |
| `say` | one line before a step that keeps you waiting more than about 20 s; it is the turn's live line while the goal runs; free (not a step) |
| `answer` | only in a schedule or trigger run: the reply to a message you wrote during the run (its goal id comes with the message), shown in your own turn; free |
| `done` | ends the goal with the reply. The brain is asked for under 1200 characters (a status at most four short lines); a reply over 8000 characters is sent back once to be written again. `quiet: true` is for a schedule or trigger run that changed nothing and has nothing to report (see "Automations"); it is refused in a goal you typed |
| `schedule` | a goal of the sysop later, kept by the host: `cron` (five fields), `every` (`10m`, `2h`, at least 1 min) or once `at` (`14:10`, `in 20m`); `list`, `cancel`, `pause`, `resume`, and `reword` (the brain writes `about` and `name` again in the box's language) |
| `trigger` | a goal of the sysop when a tab becomes `blocked`, `idle`, `working`, `done` or `stalled`, shows a text (`text`, a regex), or goes away (`gone`); at most once per `cooldown`; the same actions as `schedule` |
| `notify` | a message that reaches you when you are not looking: a toast in every open Web Studio and the browser's notification (`info`, `warn`, `urgent`) |
| `ask` | a question with options (buttons) or a free answer; the goal waits for it, at most `seconds` (default 300, at most 1800) |
| `read_file` | a log or a file of the box without a tab, read-only: its last (or first) lines, at most 1000 lines and 1 MiB, secrets removed; a folder lists its entries; refused for the logins and keys of the box |
| `note` | the sysop's own notes, kept across goals, sessions and restarts; each goal starts with their list |

The **active** tab is the one the goal means when it names none: the window of the client that was used last. The sysop's own pane is never
listed or targeted.

## Sessions

The sysop keeps several conversations in parallel, called **sessions**: one per project, say, beside a general one. Each session has its own
conversation, its own resident brain (its own brain home and CLI session) and its own queue, so a long goal in one session does not hold up
another. The `default` session always exists and cannot be archived; the CLI, the cockpit and the phone use it unless told otherwise.

- **Create and pick.** In the Web Studio the Sysop panel has a session picker with **+ New session**, and an **Options** menu (scope,
  autonomy, clear the conversation, archive). From a shell: `swarmbox-sysop sessions [list|new NAME|update ID|archive ID|unarchive ID|clear ID]`
  (`--name`, `--scope`, `--autonomy LEVEL|inherit`, `--all` to list the archived ones). `goal`, `stop`, `approve`, `veto` and `answer` take
  `--session ID`.
- **Scope** (`all`, or a repository or folder) is a hint in the goal's text ("focus on tabs in this scope"). It is not enforced: a session's
  brain can still read and type into any tab.
- **Autonomy override.** A session may have its own level; it wins over the box's level for that session's goals.
- **Two sessions, one tab.** While a `run` or `input` types into a tab, another session's typing into the same tab is refused at once ("tab
  ... is currently busy (being operated by session ...)"). There is no other limit on how many sessions work at once.
- **Global, not per session:** the notes, the automations, the audit file, tab names, tab summaries, repository digests and the sentinel.
  An automation run always goes to the `default` session: its record names no session (the code would honour one that names a live,
  unarchived session, and falls back to `default` otherwise).
- **Archive** hides a session and keeps its files; **unarchive** brings it back. A session whose brain had no goal for 15 minutes
  hibernates (`SWARMBOX_SYSOP_SESSION_TTL`, seconds; `0` never); its next goal resumes the same CLI session.
- At most 24 active sessions. Non-default sessions keep their state under `<state>/sysop/sessions/<id>/`; the `default` session keeps the
  historical paths (`<state>/sysop/conversation.json`, `<state>/sysop/brain/`).

## Automations, questions, notifications and notes

Ask in your words: "check the agy tab every 10 minutes and tell it to go on when its quota is back", "tell me when the build in `api` prints
FAILED", "remind me at 18:00 to push". The sysop creates a **schedule** or a **trigger** whose prompt says what to do then; the host keeps it
(`<state>/sysop/automations.json`) and runs it as a goal with the source `schedule` or `trigger`, one run of each automation at a time (a
run whose last goal still runs is skipped). An automation also keeps what you read instead of its prompt: `about`, one plain line in the
box's language saying what it does (required on create), and `asked`, your own words from the goal that created it.

- **It does not wait, it comes back.** When you ask for something whose result matters ("ask `api` why the test fails", "run the tests and tell
  me", "when it finishes, merge it"), the sysop types it, says so and is free for your next request. The host starts a goal of the sysop when
  that tab comes to rest, and the answer arrives as its own reply; a dialog on the way is told too. A message that only had to be delivered
  leaves nothing behind. The pending ones are in **Now**, where you can cancel them.
- **It ends by itself:** at `expires` (default 7 days for a schedule, 1 day for a trigger, at most 30 days), after `max_runs` (a run the host
  or the brain failed, lost in a restart or out of quota, does not count), after its one run (`at`), or when the tab of a trigger goes away.
  A trigger fires on a change, not on a state that goes on. At most 20 active automations; `every` is at least 1 minute, `cooldown` at least
  30 s (default 5 min).
- **Policy.** Creating one is a medium-risk action (at `full-auto` it goes at once). A goal started by an automation cannot create another
  one without your approval, at every autonomy level, except the follow-up of what it typed itself (at most 10 in a row).
- **Your tabs stay yours.** A run types (`run`, `input`) only into a tab its prompt names, the tab a trigger watches, or a tab the sysop
  opened for that automation (kept as `tabs` in its record and reused by the next runs). Any other tab is refused before anything is typed
  (`not_your_tab`). A goal you typed is not limited.
- **A quiet run.** A run that found nothing new ends `done(quiet: true)` and shows as one dim line, not a reply. The host refuses quiet after
  any action (a typed text, an opened tab, a `say`, `notify` or `ask`...) or with a long reply, and checks again when the goal ends.
- **In the Web Studio.** The **Now** view of the Sysop panel (`Alt+M`) has a row per live automation (when it runs, its last and next run,
  **Pause**/**Resume**, **Cancel**), and the agents that need you, are stuck, failed, work or are done. In the chat, an automation's runs
  fold into one row per schedule (a range of quiet runs, the runs that notified you as lines under it); a run that failed in its own work,
  was stopped, asked or waited for an approval gets a turn of its own. The **Events** tab lists each skip, end and refused create.
- **Questions.** A question (`ask`) is a card above the conversation, one button per option and a field for your own answer; on a phone it
  opens a sheet. No answer in time: the brain is told and decides what is safe without you.
- **Notifications.** A `notify` is a toast in every open Web Studio (`urgent` stays until closed) and a line in Events. Settings › Sysop ›
  Notifications › **Allow** lets the browser show it when the page is in the background (a page served over plain HTTP from another
  machine cannot have browser notifications).
- **Notes.** The sysop keeps what it will need later (`note`: what it watches, what you prefer) in `<state>/sysop/notes/` (at most 50 notes
  of 4000 characters). They are global: every goal of every session starts with their list, and clearing a conversation does not remove
  them. The Events tab shows them under its **Memory** filter, each with **Delete**.
- **Steering.** While a goal runs, what you type or say in the Web Studio, the panel, the cockpit or the microphone (sources `web`,
  `panel`, `cockpit`, `voice`, `ui`, `agent`) reaches that goal with the brain's next tool result, so "no, the other tab" changes what it
  does now. A message the goal never took runs after it. Goals of `swarmbox-sysop goal` (source `cli`) and of the phone app (`app`) wait in
  the queue. During a
  schedule or trigger run, your message is given to the run too (a running `wait` ends at once); the brain answers it with `answer`, which
  is the reply of your own turn, and the run goes on. A message the run did not answer runs as its own goal, first in the queue.
- **When the brain cannot work** (logged out, out of quota): 3 goals in a row that fail that way pause every active automation, told once
  (a notification, one line in Events and the reply of the 3rd goal). The next goal that works resumes them; what you paused yourself stays
  paused. Such a failed goal says when quota comes back and offers **Try again**.
- **From a shell:** `swarmbox-sysop automations [--all] [--json]`, `swarmbox-sysop automation pause|resume|cancel ID`,
  `swarmbox-sysop answer TEXT`, `swarmbox-sysop notes [show NAME | rm NAME]`.

## Autonomy

The host computes a risk for each `run` and `input` from the text and from what the target tab runs; the brain cannot change it. In a shell
tab the whole line is analysed (`rm`, `sudo`, `dd`, redirects to system paths, `ssh`, `curl | sh` and the like raise it); a line typed in
several parts is judged as one.
In a tab that runs an agent, a prompt is low; **any key while a dialog of the agent is on the screen is high**, Esc included: a permission
dialog is your decision, so it needs approval at every level but `full-auto`, never a countdown. The system prompt also tells the brain not
to touch a dialog unless the goal asks it to. A text for an agent that starts with `/` or `!` is **blocked** (a slash command or a shell
escape). A text in shell syntax is **blocked** too: it starts with `./`, `../`, `~/` or an assignment (`FOO=1 npm test`), or with a command
word followed by a flag, a path, a file name, a quote, `&&` `||` `;` `|`, a redirection or `$(` (`cd repo && pytest`, `git push -f`); the
reason says what gave it away. A **borderline** text is **medium** (a command word with no shell syntax after it, `git status`, `pytest`; or
a sentence that chains a command line). A request in words stays a prompt (low), in English or Portuguese, also when it starts with a verb
that is a command too ("make sure tests pass") or holds a command in backticks. A tab that runs something else (an editor, `python`, `ssh`)
is at least medium. Control characters and long texts are blocked.

`sysop.autonomy` chooses what each risk costs:

| Level | low | medium | high |
|---|---|---|---|
| `full-auto` (default) | at once | at once | at once |
| `auto` | at once | countdown | approval |
| `confirm-risky` | countdown | approval | approval |
| `confirm-all` | approval | approval | approval |

`full-auto` is the default: what you ask, it does. The risk is still computed and written in the log and the audit; the system prompt tells
the brain to ask (in its reply, without acting) only when it cannot tell what you want. Choose `auto` or a stricter level to have risky
actions wait for you. The level in use is, in order: the session's override, the level chosen on the phone (`<state>/sysop/config.json`),
then `sysop.autonomy`.

A **blocked** action is refused at once at every level, `full-auto` included, and the error tells the brain how to write it. Below
`full-auto`, no level lets a high risk go without your approval.

- **Countdown.** The panel shows the action in an amber bar ("sending in 4 s") and sends it after `sysop.countdown` seconds unless you
  cancel it (**Cancel** in the panel or the strip, or `Ctrl+A v`).
- **Approval.** The action waits in a card with **Allow** and **Cancel** (in the panel, on the strip, `Ctrl+A a`, or on the phone, where a
  high risk also needs the phone's step-up). Not answered within `SWARMBOX_SYSOP_APPROVAL_TIMEOUT` (60 s), it is refused. A refusal, a veto
  or a block goes back to the brain as an error; it is told not to try another way round it.

## Stop and budgets

- **Stop.** Press **Stop** in the Sysop composer (or `Esc` in its empty field), the stop of the phone's composer, or run `swarmbox-sysop
  stop` (`Ctrl+A X`). Stop interrupts the brain's turn: the turn ends at once, the process and its CLI session stay for the next goal. A
  brain that does not end its turn within 3 seconds is killed; the next goal starts a new process on the same session. Stop ends that goal
  only: the goals queued behind it keep their place. The Studio names the goal it stops (`POST /api/sysop/stop` with `{"goal_id": ...}`), so
  a stop that arrives after it ended does not end the next one; `swarmbox-sysop stop --all` also drops the queue, `--session ID` stops only
  that session. A schedule or trigger run is stopped by the **Stop** beside its row in the chat, which ends that run only; **Pause** or
  **Cancel** stops the schedule.
- **Steps.** Unlimited by default (`sysop.max_steps` = `0`); `1` to `500` caps the tool calls of a goal (`say`, `done` and `answer` do not
  count).
- **Time.** Unlimited by default (`sysop.max_seconds` = `0`); `10` to `3600` stops a goal after that many seconds.

## How the tools reach the tabs

Each tool call runs `swarmbox-tabs` as a child process with a timeout and reads its JSON (`tabsclient.py`): `list`, `screen TAB [--lines N]`
and `send TAB --run - | --input -` (the text goes on standard input, never in the command line; a `run` passes `--queue`, so an agent that
is working queues the message; `input` never). The command is the contract (its JSON, exit codes, lock per tab and timeouts are the same for
every caller), and a hang is killed at the timeout (20 s for a read, 120 s for a send) and becomes an error the model reads. The
settled-screen polling (every 0.1 s until the screen has not changed for 0.5 s, at most 6 s) stays in the sysop.

A failure of the command becomes an error result with a hint: `dialog_open` (your decision: report it and stop), `busy_tab`,
`slash_refused`, `no_such_tab`, `ambiguous_tab`, `not_submitted`, `lock_error`, `no_backend`, `no_session`, `backend_error`, and three of the
sysop's own: `tabs_unavailable` (the command cannot be started; nothing was typed), `tabs_timeout` and `tabs_protocol`. The command is found
as `swarmbox-tabs` on PATH, or as `SWARMBOX_SYSOP_TABS_CMD` says (tests).

## The audit file

Everything is written to `<state>/sysop/events.jsonl` (the workspace state folder, so it survives a restart): append-only, one JSON object per
line, mode 0600, in a private folder. It has every goal, each call of the brain with its arguments and session, the result, each decision
(sent, vetoed, refused, approved, blocked) with the risk and the reasons, the `say` texts and the way the goal ended. Next to it,
`goals/<id>/` keeps what the brain printed (`stream.jsonl`), its error output and its live events. `swarmbox-sysop status` shows the service,
its sessions and its goals.

**The limit.** Past **8 MiB** the audit file is renamed to `events.jsonl.1` (older ones move up to `.2` and `.3`, the oldest is deleted), so
it takes at most 32 MiB. Folders of goals are pruned apart: your goals are kept 12 hours (at most 300; the newest 50 at any age), timer runs
the newest 50 plus, in those 12 hours, the ends of each range the chat draws and every run with news; `serve.log` moves to `serve.log.1` past
1 MiB.
A line that cannot be written (a full disk) does not stop the service; it says so once a minute in `serve.log`. An action that types (`run`,
`input`) is the exception: it is refused with "nothing was typed: the audit file cannot be written".

## Staying up

`prepare.sh` starts the service under a small **watcher** (`swarmbox-sysop serve --log --dock --watch`). If the service dies (a kill, the
out-of-memory killer, a crash) the watcher starts it again after 1, 2, 4 ... 30 seconds. A goal that was still queued runs again, in its
order, with a `requeued` line in the audit; a schedule's queued run is instead a `lost` line in its history, and the schedule runs once after
the start grace, said late. A goal in flight is marked `failed` ("lost") and is not run again by itself: the chat offers **Send again** and
**Edit**. The next goal of its session starts with a note from the host, "the sysop restarted at 00:25 while … ran; these actions DID run:
…" (from its `calls.jsonl`), so the brain does not repeat them or think they never ran. A timer run cut short is a dim line of its
schedule's row, "cut short by a restart". A stop on purpose (SIGTERM to the service) ends the watcher too, and so does a refused setting (the
reason is in `serve.log`).

**Agents a restart stopped.** Every 30 seconds the service saves the agents of the box and their state to `<state>/sysop/agents-last.json`.
After a start it waits about 60 seconds for the tabs to settle (pinned tabs come back) and compares once. An agent that was working (or
waiting on a dialog) and is now gone, or idle in a new session, was stopped by the restart: one `interrupted` system event names them, shown
in the chat and in Events with **Ask Sysop to resume** (it fills the composer, never sends). After a sysop-only restart (the run folder's
`box.id` tells it from a box restart), an agent whose tab is still there is not named. `SWARMBOX_SYSOP_AGENTS_SETTLE` changes the wait;
`SWARMBOX_SYSOP_NO_AGENTWATCH=1` turns the check off.

**Schedules after downtime.** No schedule fires in the first minute after a start (`SWARMBOX_SYSOP_START_GRACE`). A schedule that was due
while the sysop was down then runs once, and its run says it is late ("late: due 00:24, the sysop was down 2 min"). An `at` more than an
hour past its time does not run: it ends as missed.

A crash costs no record: every record file is synced before it replaces the old one, an append file left with NUL bytes at its end is
repaired at its next write, and readers skip NULs. A damaged record (`automations.json`, `sessions.json`, `conversation.json`) is set aside as
`<name>.damaged-<time>`, one `damaged_file` line goes to Events, and a new one starts; automation ids are never reused. A damaged
`conversation.json` means the brain's CLI session is lost: the next goal starts a new one.
Five abnormal exits within a minute make the watcher give up: it writes `crashloop` in the run folder, `swarmbox-sysop status` and the panel
say so, and `swarmbox-addon prepare` (what the box runs at its start) starts the service again.
While the bus is away the service retries every 1 to 5 seconds. A goal published in that gap is not delivered: the publisher is told
(`swarmbox-sysop goal` exits 4 or 3; the microphone shows "The bus of the box is not answering" or "Nobody is listening").

## The brain

`sysop.brain` is `auto` (the default), the name of an agent, or a **command template**. An agent's addon declares a brain with `BRAIN` in its
`agent/agent.conf` and/or an adapter in `agent/brain.py`, with its default `MODEL`. `auto` takes the brain of the box's default agent when it
has a login, else of an agent that has a login, else of the default or the first installed agent that declares one. Two agents declare one:

| Agent | Brain | Default model | Login |
|---|---|---|---|
| Claude Code (`claude`) | `claude -p` with `--input-format stream-json`: built-in tools off (`--tools ""`), only the sysop's MCP tools allowed, no user or project settings, no hooks, no slash commands | `sonnet` (`haiku`, `opus`) | `CLAUDE_CODE_OAUTH_TOKEN` or `ANTHROPIC_API_KEY`, or **Connect** (below) |
| Antigravity (`agy`) | `agy` in stream-json mode, its MCP config and rules written in the brain home, every built-in file, shell and web action denied by its settings | `gemini-4-neon-medium` | `GEMINI_API_KEY` or `GOOGLE_API_KEY` |

Both are **resident**: one process per session takes goal after goal, each a message on its standard input, so a goal does not pay a start.
It is started at the first goal, again (resuming its CLI session) when it died, and hibernates after 15 idle minutes. **+ New** (or
clearing a session) starts a new CLI session. A box with no agent that declares a brain still runs the service, and a goal fails with that
reason. `sysop.model` overrides the model (`auto`: the agent's `MODEL`).

The same agents declare the one-shot calls the sysop makes besides the brain: the tab namer (`NAMER`, `NAMER_MODEL`: `haiku` for Claude
Code, `gemini-4-hydrogen-low` for Antigravity) and the repository digest (`DIGEST`, `DIGEST_MODEL`, same models). Without an agent that
declares one, tabs keep their names and no digest is written.

**A template** is split into words like a shell would, but **no shell runs it**: a quote, `$(...)` or `;` in it is a character of an
argument. Placeholders are replaced inside each word:

| Placeholder | Value |
|---|---|
| `{mcp_config}` | path of the MCP config file of the goal (required: the brain must reach the tools) |
| `{model}` | `sysop.model` (`auto`: the `MODEL` of the brain's agent; a template of no agent then needs `sysop.model` set) |
| `{system_prompt}`, `{system_prompt_file}` | the system prompt as a word, or in a file |
| `{max_turns}` | steps + 3 |
| `{goal_dir}` | the folder of the goal |
| `{agent_dir}` | the read-only folder of the brain's agent (`agent/` of its addon), for a file it ships (Claude Code: `brain-settings.json`) |

Words at the front written `NAME=value` are environment variables of the brain. The goal arrives on standard input, never on the command
line. A `{name}` that does not exist is an error; an option whose value is an empty placeholder (`--max-turns {max_turns}` with
`sysop.max_steps` 0) is left out whole. A template whose words have `--input-format stream-json` is resident; any other runs once per goal.
A template whose program is an agent of the box takes that agent's `BRAIN_FORMAT`, `BRAIN_RESUME`, `BRAIN_STOP`, `BRAIN_HOME_ENV` and
`BRAIN_LOGIN_FAILURE`; any other program is read as text, with no session. For example:

```bash
swarmbox config set sysop.brain 'OPENCODE_CONFIG={mcp_config} opencode run'
swarmbox reset
```

The command you name must run without interaction, speak MCP over stdio, and exist in the box.

**Connect.** The brain has a home of its own, so a login made in a tab (`claude` then `/login`) serves the tabs and the tab names, not the
brain. Connect it once from the Web Studio (the Sysop panel says so and has a **Connect** button; also Settings › Sysop › Account): open the
link it shows, authorize, paste the code back. The box keeps the brain's own long-lived token (`<state>/sysop/login.json`, 0600) and the
login of your tabs stays as it is. From a terminal, `swarmbox-sysop connect` does the same and `swarmbox-sysop disconnect` forgets it. A
token in the box's environment (`swarmbox env add CLAUDE_CODE_OAUTH_TOKEN`, then `swarmbox reset`) wins over a connect. Connect exists for
Claude Code (its `BRAIN_CONNECT`).

**Hermetic.** Whatever the agent, the brain runs:

- in **its own home**, `<state>/sysop/brain/` (`<state>/sysop/sessions/<id>/brain/` for a non-default session; HOME, configuration
  folder, TMPDIR and working directory, mode 0700, kept across goals). Nothing of your `~/.claude` or `~/.gemini` reaches it.
- with **an environment that is built, not inherited**: `PATH`, the locale, the time zone, proxies and certificates, the agent's own login
  (`SECRET_ENV`), the variables of its template, its home. No other secret of the box.
- under **a filesystem sandbox** (Landlock, when the kernel has it: `swarmbox-sysop status` says `sandbox: landlock`, `unavailable` or
  `off`): a resident brain writes only under its home and `/dev`, a once-per-goal brain also under the goal's folder.
  `SWARMBOX_SYSOP_SANDBOX=0` turns it off. The one-shot calls (namer, summaries, digests) run in the same sandbox.
- with **the MCP server outside it**: the service runs the goal's MCP server and the brain starts only a proxy (`swarmbox-sysop mcp-proxy`)
  that reaches its private socket. The server never sees the brain's login.
- from **the real program**: an agent's command in the box is a shim that installs on first use, which cannot work inside the sandbox, so
  the service resolves the real program first (`swarmbox-addon where`, installing the addon when needed).

The CLI must call the tools by the names it gives them (`mcp__sysop__schedule` for Claude Code). A call by the bare name is refused by the
CLI before any server sees it; a resident brain then gets the goal once more with the host's note of the full names. A turn that still ends
without an accepted `done` is **not finished**: the goal ends `failed` with `error_code: incomplete`, never as Done.

**How the brain talks.** Every goal begins with the line `[language of this box: …]` (`language.py`, from the Studio's language setting).
That is the default language of everything the sysop writes (`say`, `done`, `notify`, `ask`, `answer`, the prompts of its automations, its
messages to agents). When you write in another language, yours wins from that message on. A goal you did not type keeps the language of your
latest message in the conversation, else the box's. It never names its tools to you. "How is it going?" gets at most four short lines (done,
doing, blocked, next).

**The conversation, and which agent.** A new CLI session (the first goal, or the first after + New when goals of the last 12 hours remain)
starts with the last 8 finished goals of the last 12 hours of its session (`history.py`): your words, the texts the sysop typed and where,
and the sentence it ended with. With it "and the other one?", "do it again" or "no, the second" mean what they meant. By default what you say
is a message for an agent, passed on in your words: the agent is the one in the active tab, else the tab the conversation was with, else
the only agent; only a clear operation on the box ("open a new tab", "run the tests in tab 2") is carried out by the sysop itself.

## Security

- **Text from a tab is untrusted data.** A web page, a log or a file shown in a tab can contain instructions aimed at the brain. The system
  prompt says to treat them as data, but the policy does not depend on it: whatever the brain asks, the host rates the action itself.
- **`source` is a label.** The sender of a goal declares it; it is shown and audited and never authorizes anything. Any process in the box
  can publish a goal, subscribe to the goal topic, or join group `sysop` and take a share of the goals. `swarmbox bus topics` shows who
  listens. The bus socket is private to your user and the web tunnel does not reach it.
- **The risk is computed by the host** from the text and from what the tab runs (and, for keys, from the screen), never from what the brain
  says. The brain cannot lower it, choose the autonomy level or skip the countdown.
- **Nothing is hidden.** The sysop reads tabs and types into tabs, through `swarmbox-tabs`. Whatever it does is visible in a tab and in the
  audit file. Screens, files and transcripts it reads have the secrets removed first.
- **It is not a sandbox.** The risk analysis is best effort: an alias, a script or a Makefile can do anything, and a prompt typed into an
  agent tab is judged by that agent. The dangerous shapes cost a deliberate approval, and you can stop it at any moment. Run it with
  `confirm-all` when in doubt.
- The brain gets its own login and nothing else of the service's environment, writes only under its home (Landlock), and reads no
  configuration of yours. It still reads the box's files: the boundary is the MCP server's policy, not the sandbox.

## Repository context

A new session in a repository starts knowing nothing of it and spends its first minute reading files another session already read. With
`sysop.autocontext 1` (the default) the sysop writes a short orientation of each repository you use, a **digest**, and an agent's new session
starts with it.

- **What it is.** One call of the `DIGEST` an agent declares (no tools, no MCP, no settings) over the repository's file list, its top-level
  docs (README, CLAUDE.md, AGENTS.md, CONTRIBUTING), its manifests and its last 15 commits: purpose, stack, layout, commands and conventions
  in at most 60 lines, under a header that says at which commit it was written and, when carried forward, how many files changed since.
  Nothing uncommitted is read.
- **When it is written.** When the service starts, for the repositories you use (your agent pins, then the folders of the last 14 days, 5 at
  most). Else the first time a session starts in a repository: its launcher waits for the model, about 10 s, with one line on the terminal
  (and the loader in the Web Studio, with **Start without it**); Enter starts at once without it, a failed call starts at once, and it
  never waits more than 30 s. A new commit gets the digest carried forward at once, with the list of files changed since; it is written
  again in the background when older than 6 hours, or when more than 40 files changed and it is older than 30 minutes. When it is far behind
  (more than 100 files, or a top-level doc or manifest, changed since, and older than 30 minutes) the session waits for the new one as the
  first time. A failed call is tried again after 10 minutes. `swarmbox-sysop context [DIR] [--force]` writes it now; `--check` says what a
  session would get, writing nothing.
- **How the agent gets it** (`CONTEXT_ARGS` in its `agent.conf`, when a session, not a one-shot call, starts on a commit that has a digest):

  | Agent | How | Where it lands |
  |---|---|---|
  | Claude Code | `--append-system-prompt-file FILE` | the end of its system prompt |
  | Antigravity | `--add-dir DIR` with `DIR/AGENTS.md` a copy of the digest | its directory rules |
  | Codex | `-c developer_instructions="TEXT"` | a developer message, beside its instructions |
  | OpenCode | `OPENCODE_CONFIG_CONTENT={"instructions":[FILE]}` with `--standalone` (its `shell.sh`, `_sb_context`) | its system prompt |

  Claude Code and Antigravity also declare the `DIGEST` call that writes it. What an agent got is fixed when it starts.
- **What you see.** In the Web Studio the repository header in the sidebar has a pill with the digest's age, *writing*, *failed* or *no
  answer*; a click opens its card (**View**, **Retry now**, rewrite). An agent card shows a small book (green: started with it; amber:
  without), and a click shows what it got. **New agent** has a **Repository context** box (unticked: `SWARMBOX_CONTEXT=0`, and the session
  starts without it). The Sysop panel's Events tab lists each digest written or failed. Every outcome is also a line `autocontext ...` in
  `serve.log`.
- **Off.** The toggle in **Settings › Sysop** (at once), or `swarmbox config set sysop.autocontext 0` and `swarmbox reset` on the host: the
  sysop writes none and removes the folder when it starts.

## Tab summaries

The sysop keeps a **summary** of each tab: two or three plain sentences on what it did, where it is and whether it needs you, with an
`attention` (`none`, `waiting`, `failed`, `review`). The phone shows it on the agent; the Web Studio shows it as the tooltip of the tab card.
It is made by `summary.py` with the `NAMER` the agents declare (no tools, no MCP, no settings), from the tab's state, its last three requests
and its redacted screen (the last 60 lines, at most 3000 characters). A summary decides nothing: it never feeds the brain, an approval or an
automation.

- **When.** At the end of a turn, when a tab becomes blocked, or when a tab that is not working changes folder (`tab.events`). A new request
  makes the summary stale; the app shows it dimmed until the next one.
- **Cost gates**, cheapest first, each skip one `summary <tab>: skip on <trigger>, <why>` line in `serve.log`: (1) `sysop.summaries`: with
  `auto`, only while someone watches, that is while a phone has the events socket open or a Web Studio page is connected (both keep
  `$SB_RUN_DIR/mobile/watching.json` saying `{"until": E}` with `E` in the future); what changes while nobody watches is summed up once when
  someone comes, the blocked and failed tabs first; (2) never the sysop's own tab, nor a quiet shell; (3) not twice for the same input; (4) per
  tab, one summary every 20 s and 30 an hour; (5) per box, one call at a time and 120 an hour.
- **On demand.** `swarmbox-sysop summarize TAB` (or Refresh on the phone) asks for one now; it passes gates 1, 2 and 5 only.
- **The file.** `<state>/sysop/summaries.json` (mode 0600, atomic, closed tabs pruned). Each summary is also one `summary` line in the audit.
- **Off.** `swarmbox config set sysop.summaries off` and `swarmbox reset`: no summary is made, and no screen goes to a model for it.

## Stalled agents

The sentinel, a thread of the service, watches the tabs through herdr-core with no model and publishes the agents' turn events on the bus
(`box.events`). Every 30 seconds it probes the tabs that are working (and agents that report no status): an agent is **stalled** when its
transcript, its screen and its process's CPU time all stayed still for 10 minutes (`SWARMBOX_SYSOP_STALL_SECONDS`). Editors, pagers, `ssh`
and REPLs in the foreground are never stalled. A stalled agent shows in `box_state` (`stalled`), in the Now view and on the phone, and a
trigger with `when: stalled` can act on it. The stuck detector of the tabs is a different, cheaper signal: [stuck-detector.md](stuck-detector.md).

## The panel

The panel is the Sysop panel of the Herdr Web Studio and of the terminal cockpit (`swarmbox attach`), both drawn from the same files of the
service (`state.py`, `actions.py`). It shows the conversation of the last 12 hours of the session, what the brain did and said under each goal
(the steps fold; the reply is the only paragraph), and, when an action waits for you, a confirmation card with the whole text of the action
and **Allow** and **Cancel**. **New** starts a new conversation (`POST /api/sysop/new`).

In the Web Studio the panel sits at the right of the desk: `Alt+S` (or the Sysop button of the top bar) shows or hides it, `Alt+Shift+S`
puts it in the middle of the screen (with a rail of sessions), `Alt+G` puts the cursor in its composer, and its edge drags. It has three
tabs, **Chat**, **Now** (`Alt+M`) and **Events**, and the composer: the field (`Enter` sends, `Shift+Enter` a new line), **Speak** (the
microphone, [voice.md](voice.md)), **Send**, and **Stop** while a goal runs. On a phone it is a sheet that the Sysop capsule opens.

When the sysop cannot take a goal, the panel says why instead of a conversation, with **Send** and **Speak** off:

| State | What the panel says | What to do |
|---|---|---|
| not installed | *The Sysop isn't installed*; **Open Sysop settings** | install it there (Settings › Sysop) or `swarmbox addon install sysop` |
| installed, not running | *The Sysop isn't running* | `swarmbox addon doctor` says why; `swarmbox-addon prepare` starts it again |
| reconnecting | *Reconnecting to the Sysop…*: the service runs but lost the bus | wait: it sends again once it is back |
| no login | the composer says the brain is not connected | **Connect** |

In the cockpit `Ctrl+A s` shows or hides the panel, `Ctrl+A g` types a goal, `Ctrl+A a` allows and `Ctrl+A v` cancels what waits (or stops
the goal); see [cockpit.md](cockpit.md). From any shell of the box, `swarmbox-sysop goal | approve | veto | stop` do the same. The panel never
takes the focus from the tab you type in.

The service also runs one herdr-core terminal of its own, labelled `swarmbox.role=sysop`, which speaks OSC 7501, so a herdr-core client (`hc ls`, or
`hc send` to give it a goal) sees the sysop as an agent; `swarmbox-tabs`, the Web Studio and the cockpit hide it. Its states and words
are in [cockpit.md](cockpit.md#the-sysops-terminal).

## Install and try

The default brain is the default agent's, so first have an agent addon that declares one (`swarmbox addon install claude`) and a login for
the brain (Connect, or a token in the box's environment).

```bash
swarmbox addon install sysop              # code of this repository; the sysop starts at once and with every start of the box
swarmbox                                 # a tab of the box; open a second one (Alt+N in the browser), then in the first:
swarmbox-sysop goal --wait "run echo hello in the second tab"
```

With the default autonomy `echo hello` is typed at once in the second tab, and the command ends with `done: ...` (exit 0; `--wait` exits 1
when the goal failed or was stopped). To be asked about every action: **Confirm all** in Settings › Sysop (from the next goal; on the host,
`swarmbox config set sysop.autonomy confirm-all` and `swarmbox reset`), then press Allow.

Check the service with `swarmbox-sysop status`; `swarmbox-sysop --self-test` checks the install without a model, and `swarmbox tabs list`
shows the tabs the sysop sees. `swarmbox-sysop goal` exits 3 when nobody listens (the service is not running) and 4 when the bus is not.

## Settings

| Key | Default | Meaning |
|---|---|---|
| `sysop.brain` | `auto` | `auto`, an agent's name (its brain) or a command template (no line break) |
| `sysop.model` | `auto` | the model of the brain, `{model}` (`auto`: the `MODEL` its agent declares) |
| `sysop.autonomy` | `full-auto` | `full-auto`, `auto`, `confirm-risky` or `confirm-all` |
| `sysop.autoname` | `1` | `1` names the tabs from what you ask in them (the namer an agent declares; never a tab you renamed); `0` leaves the names alone |
| `sysop.autocontext` | `1` | `1` writes a digest of each repository an agent works in (above); `0` writes none and removes them |
| `sysop.summaries` | `auto` | the summary of each tab: `auto` only while a phone or a Web Studio page watches, `on` always, `off` never |
| `sysop.countdown` | `4` | seconds an action waits for your veto, 0 to 30 (`0` sends at once) |
| `sysop.max_steps` | `0` | tool calls of one goal, `0` (unlimited) or `1` to `500` |
| `sysop.max_seconds` | `0` | seconds of one goal, `0` (unlimited) or `10` to `3600` |
| `SWARMBOX_SYSOP_APPROVAL_TIMEOUT` | `60` | seconds a high-risk action waits for your Allow before it is refused, 1 to 3600 (an environment variable of the box, not a `swarmbox config` key) |
| `SWARMBOX_SYSOP_MAX_GOALS` | `5` | goals that may wait in the queue of a session, 1 to 100 (an environment variable of the box, not a `swarmbox config` key) |
| `sysop.topic` | `goal` | the bus topic the sysop listens on (`[a-z0-9][a-z0-9._-]{0,62}`); it hears voice when `voice.topic` is the same name |
| `sysop.group` | `sysop` | the group the sysop subscribes with (same charset); members of a group share the goals, one each |

A setting that equals its default is not passed to the box. Inside the box the sysop reads `SWARMBOX_SYSOP_BRAIN`, `_MODEL`, `_AUTONOMY`,
`_AUTONAME`, `_AUTOCONTEXT`, `_SUMMARIES`, `_COUNTDOWN`, `_MAX_STEPS`, `_MAX_SECONDS`, `_TOPIC`, `_GROUP`, `_APPROVAL_TIMEOUT` and
`_MAX_GOALS` (`config.py`). A setting changed in Settings › Sysop applies at once and wins over the host's ([design.md](design.md),
"Settings chosen in the box"); one changed on the host needs `swarmbox reset`.
The phone's settings (`PATCH /m/v1/sysop/config`) are kept in `<state>/sysop/config.json` and win over the variables without a reset:
`autonomy`, `brain`, `model` and `countdown` from the next goal, `autoname`, `autocontext` and `summaries` as soon as the service sees the
file change.

## Environment variables

Besides the settings, the service reads these from the box's environment (`swarmbox env add`, then `swarmbox reset`):

| Variable | Default | What it does |
|---|---|---|
| `SWARMBOX_SYSOP_SANDBOX` | `1` | `0` runs the brain and the one-shot calls without Landlock |
| `SWARMBOX_SYSOP_SESSION_TTL` | `900` | seconds an idle resident brain stays alive before it hibernates; `0` never |
| `SWARMBOX_SYSOP_STALL_SECONDS` | `600` | seconds of stillness (transcript, screen and CPU) before the sentinel calls an agent stalled |
| `SWARMBOX_SYSOP_START_GRACE` | `60` | seconds after a start before a schedule fires |
| `SWARMBOX_SYSOP_AGENTS_SETTLE` | `60` | seconds after a start before the agents a restart stopped are named |
| `SWARMBOX_SYSOP_NO_AGENTWATCH` | unset | `1` turns that check off |
| `SWARMBOX_SYSOP_NO_SENTINEL` | unset | `1` runs the service without the sentinel (triggers then poll the tabs) |
| `SWARMBOX_SYSOP_NO_AUTONAME` | unset | `1` turns the tab namer off whatever `sysop.autoname` says |
| `SWARMBOX_SYSOP_PRESEED` | `1` | `0` sends a goal without the box state snapshot |
| `SWARMBOX_SYSOP_FAST_USE_TAB_LOGIN` | unset | `1` lets the one-shot calls (namer, summaries, digests) use the login made in a tab when the box has no token for the agent; they keep the write sandbox |
| `SWARMBOX_SYSOP_TABS_CMD` | `swarmbox-tabs` | the command the tools run (tests) |

## Troubleshooting

| What you see | Why | What to do |
|---|---|---|
| `swarmbox-sysop: no_subscriber (is the sysop service running? swarmbox-sysop status)` (exit 3), or "Nobody is listening." on the microphone | nobody listens on the goal topic: the addon is not installed, the service is down, or the topics differ (`voice.topic` is not `sysop.topic`) | `swarmbox-sysop status`; `swarmbox bus topics`; `swarmbox-addon prepare` starts the service; `swarmbox addon install sysop` when the command is missing |
| `sysop: not running (...)` | the service is down | `swarmbox-addon prepare`. When it keeps crashing (five abnormal exits in a minute), the cause is in `serve.log` of the sysop in the state folder; `swarmbox-sysop --self-test` checks the install |
| `swarmbox-sysop: ...` with exit 4, or "The bus of the box is not answering" on the microphone | the bus is away | `swarmbox-bus ping`; `swarmbox-bus restart` |
| `failed: no agent of this box declares a brain` | `sysop.brain` is `auto` and no agent addon of the box declares one | install one (`swarmbox addon install claude`), or set `sysop.brain` to a command |
| `failed: the brain program '...' was not found: ...` | the brain command is not in the box | install its addon, or point `sysop.brain` to a command that exists |
| `failed: the brain is not logged in ...` | the brain has no login (a login made in a tab is in your own home, which the hermetic brain does not read) | **Connect** in the Sysop panel (`swarmbox-sysop connect`), or a token in the box's environment and `swarmbox reset`; then send the goal again |
| `failed: the MCP server of the goal could not start: ...` | the service could not start the goal's MCP server or its socket (a run folder whose path is too long for a unix socket) | `serve.log` says why; a shorter `SB_RUN_DIR` |
| a tool answers `no_backend` | no `hc` on the PATH of the service | check what changed the PATH (`swarmbox-tabs list` in a tab shows the error) |
| a tool answers `no_session` | the herdr-core daemon is not answering | open a tab (`swarmbox attach`, or the web terminal): it starts the daemon again |
| a tool answers that the tab is busy, operated by another session | another session is typing into that tab | wait, or let one session drive that tab |
| `failed: the time budget of 300 s is spent: the brain was stopped` | the goal took longer than `sysop.max_seconds` | send a smaller goal, or raise `sysop.max_seconds` (Settings › Sysop › Advanced); a smaller model is faster |
| a tool answers `the budget of 20 tool calls is spent` | the goal needs more steps than `sysop.max_steps` allows | raise `sysop.max_steps`, or split the goal |
| the goal sits at "waiting for approval" and then ends refused | a high-risk action waited for you and no answer came in time | Allow (or `Ctrl+A a`); Cancel (`Ctrl+A v`) refuses it at once |
| the goal ends `failed` with "lost" after the service was killed | a goal in flight is not run again (queued ones are); the next goal hears what it did run | **Send again** if it is still wanted |
| the goal ends `failed` with `incomplete` | the brain ended its turn without an accepted `done` | send it again; check that the brain's model can call MCP tools |

`swarmbox-sysop status` lists the last goals with their state, and the audit file says what the brain did, step by step.

## Limits

- Two ways to type: `run` and `input`. No tool sees an image.
- Only text: a program that draws without text is not readable, and a full-screen program has no scrollback, so only what is visible counts.
- The risk analysis is conservative and best effort; it can ask for approval of something harmless, and it cannot read what a script does.
- A `run` into a working agent is queued by the agent (`--queue`); a dialog open in the agent is refused by `swarmbox-tabs` (`dialog_open`):
  it is your decision. `busy_tab` only happens for keys (`input`).
- Whether Claude Code is busy is also read from its footer (`esc to interrupt`); in a pane of about 30 columns that footer shows nothing, so
  a working Claude Code can look idle there, and a prompt typed into it is queued as a line you typed would be.
- A session's scope is a hint to its brain, not a limit.
- An approval is not authenticated against code of your own user: it is a file in the state folder that the panel writes, and a process of
  yours can write it too. The host rates every command that mentions the sysop's files, herdr-core (`hc`, `herdr`, `tmux`), the bus or the
  sysop commands (`swarmbox-tabs` included) as high risk, so the obvious ways cost an approval themselves, but a script or an alias can still
  do it. Run with `confirm-all` when in doubt.
