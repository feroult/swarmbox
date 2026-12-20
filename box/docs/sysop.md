# The sysop

The `sysop` addon operates the box for you from a goal in plain words: "run the tests in the second tab", "ask Claude in the active tab to fix the failing test". It looks at the tabs of the box (herdr-core terminals), types into them, looks again and tells you what happened.
It uses a **brain** (by default the headless Claude Code CLI) to decide what to do, but the brain has no hands of its own: every action goes through a tab, where you see it, and the host rates and may hold each one before it is typed.
The design and its reasons are in [addons-design.md](addons-design.md). This page says what is there now and how to use it.

## The path

```
goal (typed, spoken, or from a program) -> bus topic (sysop.topic, default `goal`) -> swarmbox-sysop (resident) -> brain (one resident process, one turn per goal)
brain -> tool calls (MCP) -> host policy -> swarmbox-tabs -> herdr-core tab   the panel shows each step
```

1. A goal is a line of text published on the topic of `sysop.topic` (default `goal`) of the bus ([design.md](design.md), section 6, "The bus"). Today that is `swarmbox-sysop goal "text"` in the box, `Ctrl+A g` in the cockpit, the panel (`Alt+G` puts the cursor in it), or any program that runs `swarmbox bus pub goal` (with the topic of the setting). The `voice` addon publishes where `voice.topic` says (`source` `voice`): when that is the same name as `sysop.topic`, what you say into the microphone of the web terminal arrives as a goal. The two addons know nothing of each other; the shared name is the only connection. The sysop subscribes as a member of the group `sysop.group` (default `sysop`): two sysops in one group handle a goal once between them, one each in turn. Each goal carries a `source`, a label such as `panel`, `voice` or `cli`.
2. The resident `swarmbox-sysop serve` takes one goal at a time (up to five wait; the next is dropped and audited). It starts the brain, which gets the goal on its standard input and a list of tools.
3. The service pre-seeds a compact, nonce-framed `[box state (workspace)]` snapshot (folders with their agents and live states (a folder with `git: true` is a repo; only a repo has a branch and pending worktrees), shells, parked sessions, and installed agents) alongside `[conversation so far]` on the brain's stdin. The brain can inspect further (`box_state`, `read_tab`), act (`run`, `input`, `tab`, `worktree`), check the settled screen, and end with `done`. The tools are served over MCP by `swarmbox-sysop mcp`, backed by `swarmbox-state`, `swarmbox-tabs`, `swarmbox-worktree`, and `swarmbox-pins`. The bus is for goals only, and the brain never sees it.
4. Before an action is typed, the host rates it and decides what must happen (autonomy levels, below). The panel (the Sysop panel of the Web Studio and of the terminal cockpit, below) shows the goal, the log, the countdown and the approval prompt, and the conversation when there is no goal.

## The tools

| Tool | What it does |
|---|---|
| `box_state` | read-only world model (`swarmbox-state`): `section="workspace"` (default: active tab, `folders` with running agents, live OSC 7501 states, branch/worktree and pending worktrees for a repo, `was` (the older names of a renamed tab), shells, parked sessions, installed agents; schema 2, where `repos` became `folders`). A working agent also has `last_activity_s` (seconds since the newest of its status change, its transcript write, and what the sentinel saw move: status, transcript, screen or CPU, from `<SB_RUN_DIR>/sysop/activity.json`; left out when unknown) and `stalled` (true when the stuck detector of `docs/stuck-detector.md` or the sentinel flags it and nothing newer moved, unless its status says it waits on a command it started: "still running", "waiting for"). A shell has `state`: `working` while a program other than the shell runs in its foreground (`sleep 900`), else `idle`, `"system"` (disk, memory, health, addons, MCP, nested containers), or `"all"` |
| `read_tab` | the text on a tab's screen now, with secrets removed and the highlighted parts marked `[sel]`, `[bg]`, `[err]` |
| `run` | types text in a tab and presses Enter (a shell command, or a prompt for an agent such as Claude Code; auto-queues if working); returns the settled screen. In a shell tab, `cwd` (an absolute path of an existing folder) runs the command there whatever folder the shell was left in: the host types the one line `cd -- '<cwd>' && <command>`, safely quoted; it is refused for an agent tab and for a missing folder |
| `input` | types text or keys written in braces (`{Esc}`, `{C-c}`, `{Enter}`, `{Up}`) without Enter, to answer a program or interrupt it |
| `wait` | waits some seconds, or until a text shows on a tab |
| `tab` | unified tab & parked-session lifecycle (`action`: `open` with `agent`/`repo`/`cwd`/`name`/`worktree`, `focus`, `rename`, `close`, or `wake` a parked session); `open`/`wake` are low risk, `close` is high risk. Only the user moves their view: `open` and `wake` open the tab in the background (the active tab stays), and `focus` is refused (`focus_refused`) unless the user typed the goal (a `schedule`, `trigger`, `cli` or `agent` goal never moves the view) |
| `worktree` | `action`: `status` (read-only), `merge` (medium), or `remove` (high) — `target` accepts either a live tab or a `pending_worktrees` id/branch/path |
| `say` | one line before a step that keeps you waiting more than about 20 s; while the goal runs it is the turn's live line, then a row of its steps fold; it does not count as a step |
| `answer` | only in a schedule or trigger run: the reply to a message you wrote during the run (its goal id comes with the message), shown in your own turn; free, like `say` |
| `done` | ends the goal with the reply: one or two sentences for an action, a few `- ` lines for a question about the box (at most 1200 characters; a longer one is sent back once to be written again) |
| `schedule` | a goal of the sysop later, kept by the host: `cron` (five fields), `every` (`10m`, `2h`) or once `at` (`14:10`, `in 20m`); `list`, `cancel`, `pause`, `resume` (below) |
| `trigger` | a goal of the sysop when a tab becomes blocked, idle, working or done, shows a text (a regex), or goes away; at most once per `cooldown` |
| `notify` | a message for you that reaches you when you are not looking: a toast in every open Web Studio and the browser's notification (`info`, `warn`, `urgent`) |
| `ask` | a question with options (buttons) or a free answer; the goal waits for it, at most `seconds` (default 300) |
| `read_file` | a log or a file of the box without a tab, read-only: its last (or first) lines, the secrets removed; a folder lists its entries; refused for the logins and keys of the box |
| `note` | the sysop's own notes, kept across goals, sessions and restarts; each goal starts with their list |

The **active** tab is the one the goal means when it names none: the window of the client that was used last. The panel pane of the sysop is never listed or targeted.

## Time, triggers, notes, questions and notifications

The design: [sysop-automations-design.md](sysop-automations-design.md). Ask in your words: "check the agy tab every 10 minutes and tell it to
go on when its quota is back", "tell me when the build in `api` prints FAILED", "remind me at 18:00 to push". The sysop creates a
**schedule** or a **trigger** whose prompt says what to do then; the host keeps it (`<state>/sysop/automations.json`) and runs it as a goal of
the queue with the source `schedule` or `trigger`, one goal of each automation at a time (a run whose last goal still runs is skipped).
The prompt is the brain's own text, so an automation also keeps what you read instead: `about`, one plain line in the box's language saying
what it does (required on create: without it, or with a tool name or a `key=value` in it, nothing is created and the brain is told why),
and `asked`, your own words from the goal that created it.
Every automation ends by itself: at `expires` (default 7 days for a schedule, 1 day for a trigger, at most 30 days), after `max_runs` (a run the host or the
brain failed, lost in a restart or out of quota, is made again and does not count), after its one run (`at`), or when the tab of a trigger goes away. A trigger fires on a change, not on a state that goes on.

- **Policy.** Creating one is a medium-risk action of the goal (at `full-auto` it goes at once). A goal started by an automation cannot
  create another one without your approval, at every autonomy level.
- **Your tabs stay yours.** A run types (`run`, `input`) only into a tab its prompt names (by its name, title or id), the tab a trigger
  watches, or a tab the sysop opened for that automation. Any other tab is refused before anything is typed (`not_your_tab`), with what to do
  instead: compute with its own tools, or open a shell for the automation. That shell opens in the background, its id is kept in the
  automation's record (`tabs` in `automations.json`), and the next runs reuse it: a second `tab open` of the same kind is refused
  (`tab_exists`) and names the one to use. A goal you typed is not limited.
- **In the Web Studio.** The **Now** view of the Sysop panel (`Alt+M`) has a row per live automation: its name, when it runs in words,
  its last run ("run 37 · 09:24 · nothing new") and its next one. A run has one time everywhere, the minute it ended: the chat's row, Now and
  Events show the same clock time for it, and a run that notified you reads the sentence it sent in all three. A last run that failed has a small error mark and its reason, in the
  page's language when the run has an `error_code`. The row's one action, **Pause** (or **Resume**), is quiet text at the end of its
  name's line; **Cancel** is in its **⋯** menu. The row opens to its last runs (the last 30 of the history the Studio reads from
  `automations.json`), the quiet ones in a row and the ones that repeat a reply folded into ranges ("runs 1–5 · pulse ok"), five
  ranges then **Show all**. It leads with its `about` line (an older automation without one: what you asked), and its prompt waits behind
  a closed **Instructions** disclosure. An automation that ended stays a day in a dim **Ended** group, with its run count, when it
  ended and why. Above, the agents that need you (**Answer** opens their tab), are stuck (**Ask sysop** puts a question about them in the
  composer), failed, work or are done, with how long ago they last moved; where the sidebar already lists the agents, only the ones
  that need you, failed or are stuck have a row, and the others are a count ("2 agents working · in the sidebar"). With nothing of
  either it says "Nothing running". A run writes no line to
  the Events (the audit keeps it). The Events tab lists each skip and end, and each one the sysop asked for and did not get ("Schedule refused" with the reason, such as "every must be at least
  60 seconds"); the Automations filter shows only those and the notifications. In the chat, a step that failed opens by itself with its
  reason, any other step opens to the start of its result, and a `wait` whose text never came reads "waited 30 s, text not seen" (neither
  ✓ nor ✕). The brain is told too: a refused create says nothing was created, and `done` repeats it when no later create worked. A goal of an automation shows in the chat as a line of
  the sysop's own (a clock for a schedule, a bolt for a trigger), never as words of yours. Since your last message, each schedule (and
  trigger) has one row at the place of its first run, and the row takes its later runs: the run that goes is the row's state
  ("Quiet loop · run 33 · Thinking… 4s"), the quiet ones its range ("runs 19–32 · 01:08 – 01:21 · nothing new"). The row opens to its last
  10 runs, each once (a run with news already drawn under the line is not listed again), and "Show all N" after them. The rule: only a
  failure of the run's own work, a stop, an ask or an approval takes a run out of its row, and only a `notify` makes it news.
  A run with news is a line under its row with a bell, its time and its words, and the row counts it ("runs 1–5 · 1 change, 06:52 · last 06:55"; when the change was its last run, "1 change · last 06:55": a line says each time once). "last" is only on a line of several runs: a single run ends with its own time ("run 1 · pulse ok · 06:52"). Any
  other run that ended is a plain run of the row, also one that ended with words, such as a first run's "Baseline saved…" or a step that
  failed in a run that went on: the row reads what its last run with words said, its first line ("runs 1–5 · pulse ok"), "nothing new" only
  when its runs ended quiet, and the opened list shows all its words. On a narrow panel the reply gives way first, then the time, then the
  name; the range and the count stay whole. A run that failed for a host or brain reason (its `error_code`: cut short by a restart,
  the Sysop out of quota or not logged in, overloaded, out of time, did not finish, a full queue or disk) stays in its row as a dim line
  with an error dot, "run 5 · 11:30 · failed: out of quota until 00:20", and the runs of one cause share that line; when the row holds
  only those runs, its line names them ("Pulse · run 5") and the dim line under it says the reason alone. The reason is short and said
  once; the opened list gives each run its sentence ("The Sysop is out of quota until Dec 8 00:20.") and what the Sysop wrote. A run a
  restart cut short did not fail in its work: its dim line has a dim ring instead of the error dot and says only "run 4 · 11:29 · cut
  short by a restart", never a reply under the run; so does a run alone in its stretch, or one whose schedule is gone. A run that
  failed in its own work (no code), was stopped, asked you or waited for an approval has a turn of its own under the row, and it ends the row: the schedule's next runs start a new row under it, so every run is
  counted once, in time order, and a range names only the runs in its row ("runs 2–3, 5" when run 4 is missing). Scrolled up, the row you read stays where it is when the feed is drawn again.
  Schedules with nothing to say share one line: since your last message, those whose runs all ended quiet or said again what they said
  before (every schedule with no news) are one line at the place of the first row, each with its own words, "Watch: nothing new · Pulse:
  pulse ok · 9 runs · last 07:16" ("nothing new" only for a schedule whose runs there all ended quiet; "4 schedules · 23 runs · …" from
  four). It opens to one line per schedule, each its row as above. A schedule leaves the shared line for a row of its own, at the place of
  its first run, as soon as one of its runs notified you, goes or waits, failed, asked or waited for an approval; the shared line keeps
  its place, so the row appears under it. Runs that failed for a host or brain reason do not take a schedule out of the shared line:
  the line has one dim line per cause, with the names ("Watch, Pulse · run 5 · 11:30 · failed: out of quota until 00:20"), and when every
  schedule there only failed, the shared line names them and the dim line says the reason. So under quota the user's own goal says the
  sentence once, and the runs that failed beside it add one short line.
  The chat (and the phone) keeps your last turns and the runs with news for 12 hours however long a loop runs: a long range of quiet
  runs, or of the same reply, is sent as its first and last run, counted from their run numbers ("runs 61–240"), so a 1-minute loop
  never pushes your question out.
- **Questions.** A question of the sysop (`ask`) is a card above the conversation: one button per option and a field for an answer of your
  own; on a phone it opens the sheet. No answer in time: the brain is told and decides what is safe without you.
- **Notifications.** A `notify` is a toast in every open Web Studio (`urgent` stays until closed) and a line in Events (a schedule's names its run: "Watch · run 4 · 09:24"). Settings › Sysop ›
  Notifications › **Allow** lets the browser show it when the page is in the background (a page served over plain HTTP from another machine
  cannot have browser notifications).
- **Notes.** The sysop keeps what it will need later (`note`: what it watches, what you prefer) in `<state>/sysop/notes/`; every goal starts
  with their list, and **+ New** does not remove them. The Events tab shows them under its **Memory** filter (the **All** filter is the
  timeline only), each titled from its name ("watch-state" reads "Watch state", the name dim beside it) and with **Delete**: nothing the
  sysop remembers is hidden.
- **While a goal runs**, what you type or say in the Web Studio, the panel, the cockpit or the microphone reaches that goal with the brain's
  next tool result, so "no, the other tab" changes what it does now. A message the goal never took runs after it. Goals of `swarmbox-sysop
  goal` and of scripts wait in the queue as before.
- **While a schedule or trigger run goes on**, a message you type is given to the run the same way, and a running `wait` ends at once for
  it. The brain answers it with `answer`, briefly, and that answer is the reply of your own turn, not part of the run; then the run goes
  on where it was (a merge or a check is never cut short). A message the run did not answer by its end runs as its own goal, first in the
  queue. A message never waits behind a timer run: it goes ahead of the runs waiting in the queue, behind your own goals.
- **When the brain cannot work** (logged out, out of quota: the Studio says "the Sysop is out of quota", never "brain"), 3 failed goals in a row pause every active schedule and trigger with the reason,
  told once (a notification, one line in Events and the reply of the 3rd goal). The next goal that works resumes them, with one line in Events;
  what you paused yourself stays paused (`docs/sysop-automations-design.md` 2.4).
  In the chat, your goal that failed this way says how long it took ("Failed <1s"), when quota comes back ("The Sysop is out of quota
  until 00:20.") and has one **Try again** (its words, once); with no step run, it has no steps to open. Once a goal works again, the old
  failures read in the past: "The Sysop was out of quota", and a failed run's dim line ends "timers paused until 11:32" (when they came
  back). A goal sent again says so in its foot, "Failed 28s · sent again", and its buttons go.
- **From a shell:** `swarmbox-sysop automations [--all] [--json]`, `swarmbox-sysop automation pause|resume|cancel ID`,
  `swarmbox-sysop answer TEXT`, `swarmbox-sysop notes [show NAME | rm NAME]`.

## Autonomy

The host computes a risk for each `run` and `input` from the text and from what the target tab runs; the brain cannot change it. In a shell tab the whole line is analysed (`rm`, `sudo`, `dd`, redirects to system paths, `ssh`, `curl | sh` and the like raise it); a line typed in several parts is judged as one.
In a tab that runs an agent, a prompt is low; **any key while a dialog of the agent is on the screen is high**, Esc included: a permission dialog is the user's decision (Enter or a letter may grant it, Esc rejects the request), so it needs approval at every autonomy level but `full-auto`, never a countdown. The system prompt also tells the brain not to touch a dialog: it reports it with `say` and finishes, unless the goal itself asks it to answer. A text that starts with `/` or `!` is **blocked** (a slash command or a shell escape). A text in shell syntax is **blocked** too: it starts with `./`, `../`, `~/` or an assignment (`FOO=1 npm test`), or with a command word (as typed: a shell has no `Make`) followed, before any word of a sentence, by a flag, a path, a file name, a quote, `&&` `||` `;` `|`, a redirection or `$(` (`cd repo && pytest`, `git merge sb/x`, `git push -f`, `export FOO=1`, `cat README.md`); `cd`, `pushd` and `sudo` need nothing after them. The reason says what gave it away: "this looks like a shell command (it starts with "git" and has the flag -f); use a shell tab, or pass it as the user's words". A **borderline** text is **medium** instead (an approval under `confirm-risky`, a countdown under `auto`): a command word with no shell syntax after it (`git status`, `npm audit fix`, `pytest`), or a sentence that chains a command line ("fix it && git push -f"). A request in words stays a prompt (low), in English or Portuguese, also when it starts with a verb that is a command too ("make sure tests pass", "export CSV support", "rode os testes"), mentions git or tests, or holds a command in backticks ("run `cd x && pytest` and tell me what fails"); a question is always words. A tab that runs something else (an editor, `python`, `ssh`) is at least medium. Control characters are blocked, and long texts too.

`sysop.autonomy` chooses what each risk costs:

| Level | low | medium | high |
|---|---|---|---|
| `full-auto` (default) | at once | at once | at once |
| `auto` | at once | countdown | approval |
| `confirm-risky` | countdown | approval | approval |
| `confirm-all` | approval | approval | approval |

`full-auto` is the default: what you ask the sysop, it does, without asking for permission. The risk is still computed and written in
the log and the audit, but nothing waits for you; the system prompt tells the brain to act and to ask (in its reply, without acting)
only when it cannot tell what you want. Choose `auto` or a stricter level to have risky actions wait for you.

A **blocked** action is refused at once at every level, `full-auto` included: a block is not a question for you but something the host
cannot type as it reads (control characters, a Tab or a history reference in a shell, a text for an agent that starts with `/` or `!`),
and the error tells the brain how to write it. Below `full-auto`, no level lets a high risk go without your approval.

- **At once.** In `full-auto` every action, and in `auto` a harmless one (a prompt for an agent, `ls`, `git status`), is typed without waiting: that is the point of speaking a goal.
- **Countdown.** The panel shows the action in an amber bar ("sending in 4 s") and sends it after `sysop.countdown` seconds (default 4; `0` sends at once) unless you cancel it: the **Cancel** button of the panel or of the web strip, or `Ctrl+A v`.
- **Approval.** The action is shown in a red or amber bar ("allow? high risk") with two buttons, **Allow** and **Cancel**. It is not sent until you press Allow (in the panel, on the web strip, or `Ctrl+A a`): one tap, no word to type. If you do not answer within 60 seconds it is refused. A refusal, a veto or a block goes back to the brain as an error; it is told not to try another way round it.

## Stop and budgets

- **Stop.** Press **Stop** in the Sysop composer (or `Esc` in its empty field) while your own goal runs, the **Live Strip** above the mobile composer, the mobile terminal dock stop button, or run `swarmbox-sysop stop` (`Ctrl+A X`). Stop interrupts the brain's turn (Claude Code's own interrupt, on its input): the turn ends at once, the process and its session stay for the next goal, and the model's record of what ran is true. A brain that does not end its turn within 3 seconds is killed; the next goal starts a new one on the same session. Stop ends that goal and only it, with what was typed to it while it ran: the goals queued behind it, a schedule's next run included, keep their place and run after it. The Studio names the running goal (`POST /api/sysop/stop` with `{ "goal_id": "..." }`), so a stop that arrives once it has ended does not end the next one; `swarmbox-sysop stop --all` also drops the queue. The stopped turn ends with "Stopped by you" under what the Sysop said before it. A schedule or trigger run never changes the composer (its placeholder, Send, Stop and `Esc` stay as they are, and what you type is answered during the run): it is stopped by the quiet **Stop** beside its row in the chat, which ends that run only, and the schedule goes on. Stopping a loop is its own action: **Pause** or **Cancel** on the schedule's row in Events. Clicking `×` on a queued item cancels just that queued goal (the same request, with its id).
- **Steps.** Unlimited by default (`sysop.max_steps` = `0`); set `1` to `500` if you want a per-goal tool call cap (`say` and `done` do not count).
- **Time.** Unlimited by default (`sysop.max_seconds` = `0`); set `10` to `3600` if you want an automatic per-goal timeout.

## How the tools reach the tabs

Each tool call runs the command `swarmbox-tabs` as a child process with a timeout and reads its JSON (`lib/swarmbox_sysop/tabsclient.py`): `list`, `screen TAB [--lines N]` and `send TAB --run - | --input -` (the text goes on standard input, never in the command line; a `run` always passes `--queue`, so an agent that is working takes the message and queues it; `input` (keys) and `--slash` never). The library of `swarmbox-tabs` could be imported by path instead; the command is used, as its own documentation recommends, for these reasons:

- The command is the contract: its JSON, exit codes, lock per tab (two typers never interleave) and timeouts are the same for every caller, and the sysop imports nothing from a host file.
- A failure stays in a child: the MCP server of a goal holds the policy's memory of what was typed, and a hang or a bug in the code that talks to herdr-core is killed at the timeout (20 s for a read, 120 s for a send) and becomes an error the model can read.
- The price is one Python start (15 to 25 ms) per call. The settled-screen polling reads every 0.1 s until the screen has not changed for 0.5 s (at most 6 s); that polling stays in the sysop, because the command has no notion of "settled".

A failure of the command is `{"err", "msg"}`, and becomes an error result the model reads, with a hint: `dialog_open` (the user's decision: report it and stop), `busy_tab`, `slash_refused`, `no_such_tab`, `ambiguous_tab`, `not_submitted`, `lock_error`, `no_backend`, `no_session`, `backend_error`, and three of the sysop's own: `tabs_unavailable` (the command cannot be started; nothing was typed), `tabs_timeout` and `tabs_protocol`. The command is found as `swarmbox-tabs` on PATH, or as `SWARMBOX_SYSOP_TABS_CMD` says (tests). The MCP config passes on to the server what the command needs to find herdr-core (`PATH`, `HC_SESSION`, `SB_TABS_*`).

## The audit file

Everything is written to `<state>/sysop/events.jsonl` (in the workspace state folder of the box, so it survives a restart): append-only, one JSON object per line, mode 0600, in a private folder. It has every goal, each call of the brain with its arguments,
the result, each decision (sent, vetoed, refused, approved, blocked) with the risk and the reasons, the `say` texts and the way the goal ended. Next to it, `goals/<id>/` keeps what the brain printed (`stream.jsonl`) and its error output. `swarmbox-sysop status` shows the service and its goals.

**The limit.** The audit file does not grow for ever: past **8 MiB** it is renamed to `events.jsonl.1` (the older ones move up to `.2` and `.3`) and a new file starts; the oldest of the three old files is deleted. So the audit takes **at most 32 MiB** of the workspace and keeps the last 24 to 32 MiB of events (some 20 000 goals); copy the old files elsewhere if you need more. Folders of goals are pruned apart: your goals are kept 12 hours (at most 300; the newest 50 at any age), timer runs the newest 50, plus,
in those 12 hours, the first and last run of each range between two of your messages and every run with news (at most 300), and `serve.log` of the sysop is moved to `serve.log.1` past 1 MiB.
A line that cannot be written (the disk is full) does not stop the service: it goes on and says so once a minute in `serve.log`. An action that types (`run`, `input`) is the exception: it is refused with "nothing was typed: the audit file cannot be written", because nothing should be typed that the audit cannot show; reading, `say` and `done` go on.

## Staying up

`prepare.sh` starts the service under a small **watcher** (`swarmbox-sysop serve --log --dock --watch`). If the service dies (a kill, the kernel's out-of-memory killer, a crash) the watcher starts it again after 1, 2, 4 ... 30 seconds, and the new service keeps what it can. A goal that was still queued (it never started) runs again, in its order, with a `requeued` line in the audit; a schedule's run is the exception: it is a `lost` line in the schedule's history, and the schedule runs once after the start grace, said late, with its next run a full period later. A goal in flight is marked `failed` ("lost") and is not run again by itself: the chat gives its turn "Send again" (the same words, once, to its session) and "Edit" (the words back in the composer), as it does for a goal dropped by a full queue or a stopped service, and a turn sent again stays as a dim record whose foot ends "sent again" ("Failed 28s · sent again"). The next goal of its session starts with a note from the host, "the sysop restarted at 00:25 while … ran; these actions DID run: …" (from its `calls.jsonl`), so the brain does not repeat them or think they never ran. A timer run that was cut short gets a `lost` line in its automation's history, and the chat shows it as a dim line of its schedule's row, "run 4 · 11:29 · cut short by a restart" (its sentence in the opened list), with no "Send again". A stop on purpose (SIGTERM to the service) ends the watcher too, and so does a refused setting (the reason is in `serve.log`).

**Agents a restart stopped.** Every 30 seconds the service saves the agents of the box and their state (tab, name, pin, working or not, last activity) to `<state>/sysop/agents-last.json`, atomically. After a start it waits about 60 seconds for the tabs to settle (pinned tabs come back), compares the saved list with `swarmbox-tabs list` once, and saves the new one. An agent that was working (or waiting on a dialog) and is now gone, or idle in a new session, was stopped by the restart. If there are any, it says so once: one `interrupted` system event ("The box restarted at 00:25. g02, g03 and g14 were working and stopped."), shown as one line in the chat and as a row in Events, each with **Ask Sysop to resume**. That button puts a request in the composer and never sends it. The next goal also gets the list in its memory block. If no agent was working, nothing is shown. The run folder (tmpfs) holds `box.id`, which tells a restart of the whole box from a restart of the sysop alone. After a sysop-only restart, an agent whose tab is still there finished on its own and is not named. `SWARMBOX_SYSOP_AGENTS_SETTLE` changes the wait, and `SWARMBOX_SYSOP_NO_AGENTWATCH=1` turns the check off.

**Schedules after downtime.** No schedule fires in the first minute after a start, while the tabs come back. A schedule that was due while the sysop was down then runs once, and its run says it is late ("late: due 00:24, the sysop was down 2 min"). A one-time schedule (`at`) more than an hour past its time does not run: it ends as missed, with one row in Events. `SWARMBOX_SYSOP_START_GRACE` changes the wait (sysop-automations-design.md 2.4).
A crash (of the service, the box or the host) costs no record: every record file is synced before it replaces the old one, an append file (the audit, the system events, a goal's logs) left with NUL bytes at its end is repaired at its next write, and readers skip NULs before a line, so the record written after them is read. A record that is there but damaged (`automations.json`, `sessions.json`, `conversation.json`) is set aside as `<name>.damaged-<time>`, one `damaged_file` line goes to the Events, and the sysop starts a new one beside it; automation ids go on past the highest one the old record or the goals name, never reused. A damaged `conversation.json` means the brain's session is lost: the next goal starts a new one.
Five abnormal exits within a minute make the watcher give up: it writes `crashloop` in the run folder, `swarmbox-sysop status` and the panel say that the service keeps crashing, and `swarmbox-addon prepare` (what the box runs at its start; run it by hand to try again) wakes the watcher and starts the service now. The bus and the web terminal have their own supervisors in the entrypoint; the sysop is an addon, so its supervisor is its own and the entrypoint knows nothing of it.
While the bus is away (it is restarted within seconds; after five crashes in a minute it waits for `swarmbox-bus restart`) the service retries every 1 to 5 seconds, so it listens again within five seconds of the bus coming back. A goal published in that gap is not delivered: the publisher is told (`swarmbox-sysop goal` exits 4 or 3, the microphone shows "The bus of the box is not answering" or "Nobody is listening").

## The brain

`sysop.brain` is `auto` (the default), the name of an agent, or a **command template**. A brain is declared by an agent's addon (`BRAIN` in its
`agent/agent.conf`, with its default `MODEL`); `auto` takes the one of the box's default agent, else of the first agent that declares one. Only
Claude Code declares one today, `claude`: the headless Claude Code CLI (`claude -p`, logged in with `CLAUDE_CODE_OAUTH_TOKEN`) with every
built-in tool turned off (`--tools ""`; without it Bash stays on), only the tools of the sysop allowed, a system prompt of its own, no user or
project settings, no hooks, no slash commands, and a persistent session that **+ New** resets. It is **resident** ([sysop-resident-brain-design.md](sysop-resident-brain-design.md)): one process (`--input-format stream-json`) takes goal after goal, each one a message on its standard input, so a goal does not pay a start; it is started at the first goal, again (resuming its session) when it died, and a new one after **+ New**. A template without `--input-format stream-json` runs once per goal, as before. A box with no agent that declares a brain still runs the service, and a goal fails with that reason. The model is `sysop.model`
(default `auto`: the agent's `MODEL`, `sonnet` for Claude Code: about 11 to 15 seconds and a cent a goal in the tests; `haiku` is quicker,
about 7 seconds, and costs about a tenth as much, at the price of more mistakes on a spoken goal that is not clear). The tab namer is declared the
same way (`NAMER`, `NAMER_MODEL`: Claude Code's runs `haiku`); without an agent that declares one, tabs keep their names.

To use another brain, write a template. It is split into words like a shell would, but **no shell runs it**: a quote, `$(...)` or `;` in it is a character of an argument, never a command. Placeholders are replaced inside each word:

| Placeholder | Value |
|---|---|
| `{mcp_config}` | path of the MCP config file of the goal (required: the brain must reach the tools) |
| `{model}` | `sysop.model` (`auto`: the `MODEL` of the brain's agent; a template of no agent then needs `sysop.model` set) |
| `{system_prompt}`, `{system_prompt_file}` | the system prompt as a word, or in a file |
| `{max_turns}` | steps + 3 |
| `{goal_dir}` | the folder of the goal |
| `{agent_dir}` | the read-only folder of the brain's agent (`agent/` of its addon), for a file it ships (Claude Code: `brain-settings.json`) |

Words at the front written `NAME=value` are environment variables of the brain, as in `env(1)`. The goal arrives on standard input, never on the command line. The brain's output is read by the service (the audit stream, `stream.jsonl`, and the live events, `events.jsonl`). A `{name}` that does not exist is an error. An option whose value is an empty placeholder (`--max-turns {max_turns}` with `sysop.max_steps` 0) is left out whole. For example:

```bash
swarmbox config set sysop.brain 'OPENCODE_CONFIG={mcp_config} opencode run'
swarmbox reset
```

Some brains need more than a flag to find an MCP file (Gemini reads `mcpServers` from its own settings file), so such a template may need a small wrapper script of yours. The command you name must run without interaction, speak MCP over stdio, and exist in the box.

**How the brain runs** (the design and its measurements: [sysop-brain-design.md](sysop-brain-design.md)). The agent's `agent.conf` says the rest:
`BRAIN_FORMAT` (how its output is read: `claude-stream-json`, or `text`), `BRAIN_RESUME` (how a session is resumed: `--resume {session_id}`),
`BRAIN_STOP` (the polite stop signal: `INT` for Claude Code, which then writes its session), `BRAIN_HOME_ENV` (the variable that points the CLI at
its own home: `CLAUDE_CONFIG_DIR`) and `BRAIN_LOGIN_FAILURE` (the words that mean "not logged in"). A template whose program is an agent of the box
takes that agent's; any other program is read as text, with no session. Every goal's brain is hermetic:

- **its own home**, `<state>/sysop/brain/` (HOME, configuration folder, TMPDIR and working directory, mode 0700, kept across goals: it holds the
  session). Nothing of your `~/.claude` (settings, hooks, skills, memory, sessions) reaches it.
- **an environment that is built, not inherited**: `PATH`, the locale, the time zone, proxies and certificates, the agent's own login
  (`SECRET_ENV`: `CLAUDE_CODE_OAUTH_TOKEN`, `ANTHROPIC_API_KEY`), the variables of its template, its home. No other secret of the box.
- **a filesystem sandbox** (Landlock, when the kernel has it: `swarmbox-sysop status` says `sandbox: landlock`): the brain can write only under
  its home, the goal's folder and `/dev`. `SWARMBOX_SYSOP_SANDBOX=0` turns it off.
- **the MCP server outside it**: the service runs the goal's MCP server itself and the brain starts only a proxy (`swarmbox-sysop mcp-proxy`)
  that carries the protocol to its socket (private, one connection). The server's writes (its files, `swarmbox-tabs`, git) are not limited by
  the sandbox, and it never sees the brain's login.
- **one live log per goal**, `events.jsonl` (`events.py`): the brain's output through its adapter, the MCP server's events (each call carries
  the CLI's tool-use id), the states, with a growing `seq`. The Web Studio tails it (inotify) and shows the running goal as it happens: what the
  model chose and typed, what waits for you, the newest `say` or free text as the live line, and the reply while it is written.
- After a **Stop** the next goal of the session starts with the host's list of the calls that did run (a stopped CLI can record one that ran as
  refused).
- **A turn ends with `done`.** The system prompt lists every tool by the exact name the CLI gives it (`mcp__sysop__schedule`). When the
  brain calls one by its bare name (`schedule`), the CLI refuses it ("No such tool available") before any server sees it, so the call did
  nothing: a resident brain then gets the goal once more, in its session, with the host's note of the full names (`brain.retried` in the
  goal's state, the first attempt kept as `stream.1.jsonl`). A turn that still ends without an accepted `done` is **not finished**: the goal
  ends `failed` with `error_code: incomplete`, its last words kept as the reply, and the Studio and the phone show it as a failure, never as
  Done.
- The brain's command, when it is an addon's shim (install on first use), is resolved by the service to the real program first
  (`swarmbox-addon where`, installing the addon when needed): a shim cannot install from inside the sandbox.

**How the brain talks.** Every goal, typed or started by a schedule or a trigger, begins with the line `[language of this box: …]`
(`language.py`, from the Studio's language setting). That line is the default language of everything the sysop writes (`say`, `done`,
`notify`, `ask`, `answer`, the prompts of its schedules and triggers, its messages to agents). When you write to it in another language,
yours wins from that message on, until you write in yet another (a message too short to tell, like "ok", changes nothing). A goal you did not
type (a UI button, a schedule, a trigger) keeps the language of your latest message in the conversation, else the box's; a box with no
setting keeps the conversation's language. A schedule's prompt never names a language, so in a new conversation switching the box from pt-BR
to en-US changes the next run too. The words of its own machinery are said in that language as well: in pt-BR a run is an "execução", a schedule an
"agendamento", a trigger a "gatilho", and it never names its tools to you. A question like "how is it going?" gets a macro view of at most four short lines (done, doing, blocked, next) that names tabs
and automations by name and offers details; `say` is kept for a step that takes a while, never for a read-only question.

**Why a template and not an addon.** A brain is a command line, not code that needs to live inside SwarmBox: an addon would add an interface to maintain and a second place to decide what is allowed. With a template there is one rule: the brain gets tools, and the host policy sits in front of them whatever the brain is.
The `claude` preset is a piece of text, so the sysop does not depend on the `claude` addon being installed through SwarmBox; it only needs a `claude` command and a login.

## Security

- **Text from a tab is untrusted data.** A web page, a log or a file shown in a tab can contain instructions aimed at the brain. The system prompt says to treat them as data, and that held in the tests, but it is a model: the policy does not depend on it. Whatever the brain asks, the host rates the action itself.
- **`source` is a label.** The sender of a goal declares it; it is shown and audited and is never used to authorize anything. Any process in the box can publish a goal, the same trust it already has with `hc send`. Topic and group names are not protected either: any process of your user can also subscribe to the goal topic, read every goal, or join group `sysop` and take a round-robin share of them (the publisher is told it was received, and the sysop never hears it). `swarmbox bus topics` shows who listens on which topic. The bus socket is private to your user and the web tunnel does not reach it.
- **The risk is computed by the host** from the text and from what the tab runs (and, for keys, from the screen: a dialog is an agent's dialog whatever process shows it), never from what the brain says. The brain cannot lower it, choose the autonomy level or skip the countdown.
- **Nothing is hidden.** There is no side channel: the sysop reads tabs and types into tabs, through `swarmbox-tabs`, which drives herdr-core. Whatever it does is visible in a tab and written to the audit file. Screens it reads have the secrets removed first.
- **It is not a sandbox.** The risk analysis is best effort: an alias, a script or a Makefile can do anything, and a prompt typed into an agent tab is judged by that agent. The point is that the dangerous shapes cost a deliberate approval, and that you can stop it at any moment. Run it with `confirm-all` when in doubt.
- The brain gets its own login and nothing else of the service's environment, writes only under its home and the goal's folder (Landlock), and reads no configuration of yours (see "The brain"). It still reads the box's files: the boundary is the MCP server's policy, not the sandbox.

## Install and try

The default brain is Claude Code, so first have the `claude` addon (`--default claude` when you install SwarmBox, or `swarmbox addon install claude` later) and a login for the brain. The brain has a home of its own, so a login made in a tab with `claude` then `/login` serves the tabs and the tab names, not the brain: connect it once from the Web Studio (the Sysop panel says so and has a **Connect** button; also Settings › Sysop › Account). Open the link it shows, authorize, paste the code back: the box keeps the brain's own token (valid for a year) and the login of your tabs stays as it is. From a terminal, `swarmbox-sysop connect` does the same, and `swarmbox-sysop disconnect` forgets it. A token in the host's environment (`claude setup-token`, then `swarmbox env add CLAUDE_CODE_OAUTH_TOKEN` and `swarmbox reset`) still works, and wins over a connect.

```bash
swarmbox addon install sysop              # code of this repository, nothing is downloaded; the sysop starts at once and with every start of the box (the first `swarmbox-sysop` you type installs it too)
swarmbox                                 # a tab of the box; open a second one (Alt+N in the browser, or `swarmbox` in another terminal tab), then in the first:
swarmbox-sysop goal --wait "run echo hello in the second tab"
```

With the default autonomy the goal runs by itself: `echo hello` is typed at once (in `full-auto` nothing waits), it is typed in the second tab, and the command ends with `done: ...` (exit 0; `--wait` exits 1 when the goal failed or was stopped).
To be asked about every action: **Confirm all** in Settings › Sysop › Autonomy Policy (from the next goal; on the host, `swarmbox config set sysop.autonomy confirm-all` and `swarmbox reset`): the goal then waits for you, so press Allow (the strip button, a click on the panel, or `Ctrl+A a`). You can also type the goal with `Ctrl+A g`, or speak it ([voice.md](voice.md)).

Check the service with `swarmbox-sysop status` (it runs from `prepare.sh` at every start of the box); `swarmbox-sysop --self-test` checks the install without a model, and `swarmbox tabs list` shows the tabs the sysop sees (`swarmbox bus topics` shows who listens on which topic). `swarmbox-sysop goal` exits with 3 when nobody listens (the service is not running) and 4 when the bus is not.
The brain needs a login: a connect (above), or `CLAUDE_CODE_OAUTH_TOKEN` (or `ANTHROPIC_API_KEY`) in the box's environment.

| Key | Default | Meaning |
|---|---|---|
| `sysop.brain` | `auto` | `auto`, an agent's name (its preset) or a command template (no line break) |
| `sysop.model` | `auto` | the model of the brain, `{model}` (`auto`: the `MODEL` its agent declares) |
| `sysop.autonomy` | `full-auto` | `full-auto`, `auto`, `confirm-risky` or `confirm-all` |
| `sysop.autoname` | `1` | `1` names the tabs from what you ask in them (the namer an agent declares, `autoname.py`; never a tab you renamed); `0` leaves the names alone |
| `sysop.autocontext` | `1` | `1` writes a digest of each repository an agent works in and starts new sessions with it (below); `0` writes none and removes them |
| `sysop.summaries` | `auto` | the summary of each tab (below): `auto` only while a phone watches the box, `on` always, `off` never |
| `sysop.countdown` | `4` | seconds an action waits for your veto, 0 to 30 (`0` sends at once) |
| `sysop.max_steps` | `0` | tool calls of one goal, `0` (unlimited) or `1` to `500` |
| `sysop.max_seconds` | `0` | seconds of one goal, `0` (unlimited) or `10` to `3600` |
| `SWARMBOX_SYSOP_APPROVAL_TIMEOUT` | `60` | seconds a high-risk action waits for your Allow before it is refused, 1 to 3600 (an environment variable of the box, not a `swarmbox config` key) |
| `SWARMBOX_SYSOP_MAX_GOALS` | `5` | goals that may wait in the queue, 1 to 100 (an environment variable of the box, not a `swarmbox config` key) |
| `sysop.topic` | `goal` | the bus topic the sysop listens on (`[a-z0-9][a-z0-9._-]{0,62}`); it hears voice when `voice.topic` is the same name |
| `sysop.group` | `sysop` | the group the sysop subscribes with (same charset); members of a group share the goals, one each |

A setting that equals its default is not passed to the box. Inside the box the sysop reads `SWARMBOX_SYSOP_BRAIN`, `_MODEL`, `_AUTONOMY`, `_AUTONAME`, `_AUTOCONTEXT`, `_SUMMARIES`, `_COUNTDOWN`, `_MAX_STEPS`, `_MAX_SECONDS`, `_TOPIC`, `_GROUP`, `_APPROVAL_TIMEOUT` and `_MAX_GOALS` (`config.py`). A setting changed in Settings › Sysop applies at once and wins over the host's ([design.md](design.md), "Settings chosen in the box"); one changed on the host needs `swarmbox reset`. After `swarmbox update` the addon refreshes its code at the next start.

## Repository context

A new session in a repository, such as an agent in a fresh worktree beside one that works on `main`, starts knowing nothing of it and
spends its first minute reading files that another session of the box already read. With `sysop.autocontext 1` (the default) the sysop
writes a short orientation of the repository, a **digest**, and the agent starts with it in its system prompt:

```
sysop (starts)  -> makes <state>/sysop/digests/ (the launchers know that autocontext is on) and prepares the repositories you use
agent launcher  -> the file of HEAD exists, with no <commit>.wait beside it? no: publish `prepare` on tab.events
sysop           -> carries the repository's digest to HEAD at once (no model call); the first time in a repository: <commit>.wait and a
                   model call, then the file (or <commit>.none with why); a digest far behind HEAD: <commit>.wait, the carried file,
                   a model call, then the new file
agent launcher  -> waits for the file: instant for a carry; the first time, or far behind, it says so on the terminal (about 10 s,
                   Enter skips: without context the first time, with the carried file when far behind; 30 s at most); the agent
                   starts with CONTEXT_ARGS (file) or without; publish `session` (which file, or none, skipped,
                   off: started with SWARMBOX_CONTEXT=0, which publishes no `prepare`)
sysop           -> records the session (sessions/<tab>: the exact text) and a `session` line in the panel
```

- **What it is.** One call of the `DIGEST` an agent declares (Claude Code's: `claude -p` on haiku, no tools, no MCP, no settings) over the
  repository's file list, its top-level docs (README, CLAUDE.md, AGENTS.md, CONTRIBUTING), its manifests (`package.json`, `pyproject.toml`,
  `Makefile`, ...) and its last 15 commits: purpose, stack, layout, commands and conventions in at most 60 lines, under a header that says
  when and at which commit it was written and, when it was carried forward, at which commit the session starts and how many files changed
  since (listed at the end, at most 60). Nothing of the working tree that is not committed or listed is read.
- **When it is written.** When the service starts (a box start or reset), for the repositories you use: your agent pins, then the folders
  of the last 14 days (`recent-dirs.json`), 5 at most, the ones that need one (a few haiku calls). Else the first time a session starts in
  a repository: its launcher waits for the model, about 10 s, with one still line on the terminal (*sysop: preparing the context of REPO
  (first time) - Enter starts without it*, cut to the terminal's width) and, in the Web Studio, the SwarmBox loader over the terminal
  with the same words, a counter and **Start without it**; Enter starts the agent at once without it, a failed call starts it at once,
  and it never waits more than 30 s. Without a terminal (a script) it does not wait. **New agent** has a **Repository context** box
  (ticked for every new agent, `C` toggles it): unticked, the session starts without it (`SWARMBOX_CONTEXT=0`), its card shows a grey
  book (*context off*), and a restart of its pin starts without it too. The worktrees of a repository share it. A new
  commit gets the digest carried forward at once, with the list of files changed since; it is written again in the background when
  it is older than 6 hours, or when more than 40 files changed and it is older than 30 minutes. When it is far behind the commit a
  session starts on (more than 100 files, or a top-level doc or manifest, changed since, and it is older than 30 minutes) the session
  waits for the new one like the first time (*sysop: rewriting the context of REPO (...) - Enter starts with the last one*; the loader's
  button is **Start with the last one**), and the New agent box says so under **Repository context** (*120 files changed since:
  rewritten before the agent starts, ~10 s*, in amber, from `swarmbox-sysop context --check DIR`, which writes nothing). The number of commits does not
  count: thirty commits of typos change less than one that moves the folders. A failed call (no login) is tried again after 10 minutes,
  and a session far behind starts at once with the carried file. `swarmbox-sysop context [DIR] [--force]` writes it now.
- **What you see.** In the Web Studio, the state is where the thing is, and the Sysop panel keeps what the sysop did by itself apart
  from your conversation:
  - **the repository header** in the sidebar has a pill: its age (`5m`, green) when the context is ready, *writing* (pulsing) while the
    model writes it, *failed* or *no answer* (amber). When the repository's name does not fit beside it, the pill keeps only its book
    (same colors) and the name keeps the room. A click opens its card: when and at which commit it was written, why, how many open
    sessions have it, **View**, **Retry now** after a failure, **Events**, and ↻ in its corner: it rewrites the context there, the card
    stays open, the arrow turns while the model writes, then a check. The viewer of a repository's context has the same ↻ (it reloads
    with the new text); the viewer of what a session got has none (that text does not change), but **See current context**;
  - **the agent card** says what its session started with: *STARTING · preparing context · 6s* while its launcher waits for the first
    context of the repository, then a small book beside Alt+N (green: with it; amber: without). The active tab's title bar has the
    same mark with words (**context** / **no context** / *preparing context…*). A click opens the session's card: why, at which commit,
    when the context was written and the files changed since, **See what it got** (the exact text, Rendered / Raw), and the same ↻ as
    the repository's card in its corner (it opens the repository's card, where the rewrite shows);
  - **the Sysop panel** has three tabs: **Chat** (you and the sysop), **Now** (what runs: agents, schedules and triggers) and **Events** (what it did by itself: the context it writes, with
    why, how long it took, or why it failed and **Retry now**; the repositories it prepared when the box started, in one row; the tab
    names it gave). *Now* holds a call that runs and a failure the repository still has; the Events tab counts those failures. Filters:
    All, Context, Tab names, and one repository (from a card's **Events**). No row per session: the card shows it. New conversation
    clears the chat, not the events. Every outcome is also a line `autocontext ...` in `serve.log`.
- **How the agent gets it.** Each agent in the form it takes best, measured on the request each one sends to its model (a local server
  that recorded it) or, for Antigravity, on its answer:

  | Agent | How | Where it lands |
  |---|---|---|
  | Claude Code | `--append-system-prompt-file FILE` | the end of its system prompt |
  | Antigravity | `--add-dir DIR`, `DIR/AGENTS.md` a copy of the digest (`digests/dirs/<commit>/`, pruned with it): agy has no system prompt flag | its rules (directory rules of its workspace) |
  | Codex | `-c developer_instructions="TEXT"` (`model_instructions_file` would replace its own instructions) | a developer message, beside its instructions |
  | OpenCode | `OPENCODE_CONFIG_CONTENT={"instructions":[FILE]}` with `--standalone` (its shared background service reads its config once, from the session that started it, so another session would get that one's context); a user's own `OPENCODE_CONFIG_CONTENT` wins | its system prompt |

  The words are passed when a session (not a one-shot call: `-p`, `codex exec`, `opencode run`) starts on a commit that has a digest:
  `CONTEXT_ARGS` with `{context_file}`, `{context_dir}` or `{context_toml}` in the agent's `agent.conf`; OpenCode's own `shell.sh` calls
  `_sb_context`. What an agent got is fixed when it starts: a digest written later reaches the next session, not this one. It writes
  nothing on the terminal but the one waiting line (an agent's screen would cover it at once).
- **Off.** The toggle in **Settings › Sysop** (at once), or `swarmbox config set sysop.autocontext 0` and `swarmbox reset` on the host: the sysop writes none and
  removes the folder when it starts, so no agent gets an old one and the marks are gone. A digest is only used for its own commit, so after `swarmbox addon remove
  sysop` the next commit has none.
- **Agents.** Claude Code, Antigravity, Codex and OpenCode get the digest (above); only Claude Code declares `DIGEST`, the call that writes
  it. An agent that declares neither starts as before.

## Tab summaries

For the app ([sysop-first-design.md](sysop-first-design.md)) the sysop keeps a **summary** of each tab: two or three plain sentences on
what it did, where it is and whether it needs you, with an `attention` (`none`, `waiting`, `failed`, `review`). It is made by
`summary.py` with the namer the agents declare (Claude Code: print mode, `haiku`, no tools, no MCP, no settings), its own system prompt,
from the tab's state, its last three requests and its redacted screen (the last 60 lines, at most 3000 characters). A summary decides
nothing: it never feeds the brain, an approval or an automation.

- **When.** On `tab.events`: the end of a turn (`turn`, `status` working to done or idle), a `blocked` tab, a new folder (`cwd`) of a tab
  that is not working. A new request (`start`) makes the summary stale; the app shows it dimmed until the next one.
- **Cost gates**, cheapest first, each skip one `summary <tab>: skip on <trigger>, <why>` line in `serve.log`: (1) `sysop.summaries`:
  with `auto`, only while a phone watches the box, that is while `$SB_RUN_DIR/mobile/watching.json` (written by the gateway) says
  `{"until": E}` with `E` in the future; what changes while nobody watches is remembered, and when a phone comes the changed tabs are
  summed up once, the blocked and failed ones first (`catchup`); (2) never the sysop's own tab, nor a quiet shell; (3) not twice for the
  same input; (4) per tab, one summary every 20 s (a burst gives one, of the last) and 30 an hour; (5) per box, one call at a time and
  120 an hour.
- **On demand.** `swarmbox-sysop summarize TAB` asks the running service for one now (the bus topic `sysop.summary`; it answers
  `{"ok": true}` at once). It passes gates 1, 2 and 5 only.
- **The file.** `<state>/sysop/summaries.json` (mode 0600, written atomically, closed tabs pruned):
  `{"schema": 1, "tabs": {"t3": {"text", "attention", "at", "trigger", "state", "prompt"}}}`. The gateway reads it and sends it to the
  app with the agent. Each summary is also one `summary` line in the audit; nothing goes to the Studio's feed.
- **Off.** `swarmbox config set sysop.summaries off` and `swarmbox reset`: no summary is made, and the screen goes to no model.

## The panel

The panel is the Sysop panel of the Herdr Web Studio (the web terminal) and of the terminal cockpit (`swarmbox attach`), both drawn from the
same files of the service (`state.py`, `actions.py`). It shows the conversation of the last 12 hours, what the brain did and said under each
goal (`Sysop · ▸ N steps`, the steps fold: its actions, its `say` notes and the free text it wrote between them, in order; the reply is the
only paragraph, and a note the reply repeats is left out; the service keeps that free text in the goal's `state.json` as `texts`, so a
reload shows the same turn), and, when an action waits for you, a confirmation card in the conversation with the whole text
of the action and **Allow** and **Cancel**. **New** starts a new conversation (`POST /api/sysop/new`): the panel and the brain forget the goals
before it.

In the Web Studio the panel sits at the right of the desk: `Alt+S` (or the Sysop button of the top bar) shows or hides it, `Alt+Shift+S`
puts it in the middle of the screen, `Alt+G` puts the cursor in its composer, and the edge between it and the terminal drags (a
double-click resets the width). It has the three tabs **Chat**, **Now** (`Alt+M`; the arrows move between the tabs) and **Events** and the composer at the bottom: the field (`Enter` sends,
`Shift+Enter` a new line), **Speak** (the microphone, [voice.md](voice.md)), **Send**, and **Stop** while a goal runs. On a
phone it is a sheet that the Sysop capsule at the bottom of the screen opens; the capsule shows the running goal and its own stop button.

When the sysop cannot take a goal, the panel says which of these it is, instead of a conversation, and the composer says why in its field,
with **Send** and **Speak** turned off and the suggestions hidden:

| State | What the panel says | What to do |
|---|---|---|
| not installed | *The Sysop isn't installed*; **Open Sysop settings** | install it there (Settings › Sysop) or `swarmbox addon install sysop` |
| installed, not running | *The Sysop isn't running* | `swarmbox addon doctor` says why; `swarmbox-addon prepare` starts it again |
| reconnecting | *Reconnecting to the Sysop…*: the service runs but lost the bus and keeps trying | wait: it sends again once it is back |

The phone capsule names the state too (*Sysop · offline*, *Sysop · not installed*, *Sysop · reconnecting…*), and so does the label of the
dot in the panel's header; the Events tab says why it is empty.

In the cockpit `Ctrl+A s` shows or hides the panel, `Ctrl+A g` types a goal, `Ctrl+A a` allows and `Ctrl+A v` cancels what waits
(or stops the goal); see [herdr-cockpit-design.md](herdr-cockpit-design.md). From any shell of the box, `swarmbox-sysop goal | approve | veto | stop`
do the same. The panel never takes the focus from the tab you type in.

The service also runs one herdr-core terminal of its own, labelled `swarmbox.role=sysop`, which speaks OSC 7501 so a remote `herdr-app` sees the
sysop in its Agent Inbox; `swarmbox-tabs`, the Web Studio and the cockpit hide it.

**The conversation, and which agent.** The brain keeps its session, but a new session (the first goal, or the first after + New when goals of the last 12 hours remain) starts with no memory, so the service then puts what came before in front of it: the last 8 finished goals of the last 12 hours (`history.py`), each as the words of the user, the texts the sysop typed and into which tab, and the sentence it ended with. The block goes on the standard input of the brain, before `The goal now (source):` and the goal; the goal itself is stored and shown as the user said it. It holds no screens and nothing an agent answered. With it "and the other one?", "do it again" or "no, the second" mean what they meant. The system prompt (`brain.py`) tells the brain that, by default, what you say is a message for an agent that it passes on in your words, with no need to say "send it to Claude": the agent is inferred (the one in the active tab, else the tab the conversation was with, else the only agent), and only a clear operation on the box ("open a new tab", "run the tests in tab 2") is carried out by the sysop itself. A message for an agent that is working is typed anyway: the agents queue it.

## Troubleshooting

What you see, why, and what to do. Everything here was met in the soak and end-to-end runs; the messages are the exact ones.

| What you see | Why | What to do |
|---|---|---|
| `swarmbox-sysop: no_subscriber (is the sysop service running? swarmbox-sysop status)` (exit 3), or "Nobody is listening." on the microphone | nobody listens on the goal topic: the addon is not installed, the service is down (for a second or two after a crash), or the topics differ (`voice.topic` is not `sysop.topic`) | `swarmbox-sysop status`; `swarmbox bus topics` shows who listens on which topic; if it is not running, `swarmbox-addon prepare` starts it; if the command is missing, `swarmbox addon install sysop` |
| `sysop: not running (the box starts it at boot and again after a crash; by hand: swarmbox-addon prepare)` | the service is down | `swarmbox-addon prepare`. When the line says it keeps crashing (five abnormal exits in a minute), the cause is in `serve.log` of the sysop in the state folder; `swarmbox-sysop --self-test` checks the install |
| `swarmbox-sysop: ...` with exit 4, or "The bus of the box is not answering" on the microphone | the bus is away (it is restarted within seconds; after five crashes in a minute it waits) | `swarmbox-bus ping`; `swarmbox-bus restart` |
| `failed: no agent of this box declares a brain` | `sysop.brain` is `auto` and no agent addon of the box has a `BRAIN` | install an agent addon that declares one (`swarmbox addon install claude`), or set `sysop.brain` to a command |
| `failed: the brain program 'claude' was not found: install it (swarmbox addon install claude) or set SWARMBOX_SYSOP_BRAIN` | the brain command is not in the box | `swarmbox addon install claude`, or point `sysop.brain` to a command that exists |
| `failed: the brain is not logged in (claude). The sysop's brain runs with a configuration folder of its own and logs in only with ANTHROPIC_API_KEY or CLAUDE_CODE_OAUTH_TOKEN, not with a login made in a tab. Add a token: ...` | the brain has no token (a login made in a tab is in your `~/.claude`, which the hermetic brain does not read) | `claude setup-token` in a tab, then `swarmbox env add CLAUDE_CODE_OAUTH_TOKEN` and `swarmbox reset`; then send the goal again |
| `failed: the MCP server of the goal could not start: ...` | the service could not start the goal's MCP server or its socket (a run folder whose path is too long for a unix socket) | `serve.log` of the sysop says why; a shorter `SB_RUN_DIR` |
| a tool answers that herdr-core is not available (`no_backend`) | no `hc` on the PATH of the service | the image has it, so check what changed the PATH (`swarmbox-tabs list` in a tab shows the error) |
| a tool answers that there is no herdr-core session (`no_session`) | the herdr-core daemon is not answering | open a tab (`swarmbox attach`, or the web terminal): it starts the daemon again, and the sysop goes on with the next goal |
| the panel is not there | you hid it (`Ctrl+A s` in the cockpit, `Alt+S` or the Sysop button of the Web Studio) | show it again the same way |
| the panel says *The Sysop isn't running* and Send is off | the service is down | `swarmbox addon doctor`, `swarmbox-sysop status`; `swarmbox-addon prepare` starts it |
| `failed: the time budget of 300 s is spent: the brain was stopped` | the goal took longer than `sysop.max_seconds` (a slow model, a long `wait`, an approval nobody gave) | send a smaller goal, or raise Goal Time Budget in Settings › Sysop › Advanced (`sysop.max_seconds`); the model `haiku` (Settings › Sysop) is faster than the default (`sonnet` for Claude Code) |
| a tool answers `the budget of 20 tool calls is spent` and the goal ends | the goal needs more steps than `sysop.max_steps` allows | raise `sysop.max_steps`, or split the goal |
| the goal sits at "waiting for approval" and then ends refused | a high-risk action waits for you, and no answer came in 60 seconds | tap Allow (or `Ctrl+A a` in the cockpit); or Cancel (`Ctrl+A v`) to refuse it at once |
| the goal ends `failed` with "lost" after the service was killed or crashed | a goal in flight is not run again (queued ones are); the next goal hears what it did run | send the goal again if it is still wanted; a lost timer run waits for its next turn |

`swarmbox-sysop status` also lists the last goals with their state, and the audit file (`events.jsonl`, above) says what the brain did, step by step.

## Limits of version 1

- One goal at a time, up to five waiting. One resident brain process takes them in turn; its session carries what came before.
- Two ways to type: `run` and `input`. There is no tool that sees an image.
- Only text: a program that draws without text (a full-screen graphic) is not readable, and a full-screen program has no scrollback, so only what is visible counts.
- The risk analysis is conservative and best effort; it flags quoted separators too and can ask for approval of something harmless. It cannot read what a script does.
- A `run` into an agent that is working is queued by the agent (the sysop passes `--queue`), as a line you typed would be; a dialog open in the agent is still refused by `swarmbox-tabs` (`dialog_open`): it is your decision. `busy_tab` only happens for keys (`input`).
- Whether an agent is busy is read from the text of its screen: the footer of Claude Code says `· esc to interrupt` while it works. In a pane of about 40 to 70 columns (a phone held sideways) the end of that footer is cut and `swarmbox-tabs` reads the cut words, but in a pane of about 30 columns (a phone held upright, where every window is that narrow) the footer shows no sign at all, so a working Claude Code looks idle there and a prompt is typed into its input box, where Claude Code queues it as it would a line you typed (which is also what the sysop does on purpose now).
- One preset (`claude`). Other brains are templates you write and test.
- The panel lives in the Web Studio and the terminal cockpit (see "The panel"); `swarmbox-sysop stop` is the stop key from any shell of the box, and `swarmbox-sysop goal` gives a goal without it.
- An approval is not authenticated against code of your own user. It is a file in the state folder that the panel writes, and a process of yours, in a tab the brain types into for instance, can write it too. The host rates every command that mentions the sysop's files, herdr-core (`hc`, `herdr`; `tmux` too), the bus or the sysop commands (`swarmbox-tabs` included) as high risk, so the obvious ways to approve or to type into another tab cost an approval themselves, but a script or an alias can still do it. This is the same trust the box gives any of its processes, and one more reason to run with `confirm-all` when in doubt.
