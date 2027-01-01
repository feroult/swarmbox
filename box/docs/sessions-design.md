# Sessions over a restart, and their names (design)

Status: **built**. A session belongs to the core ([core.md](core.md)), which keeps it over a restart, a reset and an image update of the box:
the terminals of herdr-core are in memory, the list of the core (`$XDG_STATE_HOME/swarmbox/core/sessions.json`) is not.

## 1. What a person gets

1. **An agent at work when the box stops goes on when it starts**, in its folder, with its name and its worktree, under the same id. The setting
   `sessions.at_start` ("Restore sessions on restart") says whether it starts by itself (`autostart`) or waits parked (`parked`).
2. **Parking** is for work that is done for now. It ends the terminal and keeps the session: its card waits under the tabs until somebody writes in it, resumes it or
   dismisses it. Parked by hand, it stays parked over any number of restarts.
   The API says `parked`, and why (`parked_for`); a person reads **Settled** (`settled`) or **Interrupted** (`interrupted`) in the Studio and in the app.
3. **Naming without forms:** a tab shows its folder's name, can be renamed inline at any time, and the Sysop's namer gives an unnamed one a short title.

## 2. The states and who may change them

A session has `kept` (true unless its opener said `keep: false`) and, among its states, `parked`: in no tab, no program, nothing to send to.

| What happens | What becomes of the session |
| :--- | :--- |
| `close` | closed; its worktree goes too when it is empty |
| `park` | parked, `settled`; its worktree stays, and is held. An agent at work, or that waits for an answer, refuses (`busy`) |
| a message to a parked one | a chat is at work again and takes it; an agent in a terminal starts, and the message is refused (`busy`, retryable) until it listens |
| its person ends the terminal (exit) | closed |
| the box stops | an agent: at work again or parked (`interrupted`), as `sessions.at_start` says; a shell: its terminal comes back empty, in its folder; one with `keep: false`: over |
| `resume` | at work again, in another terminal; a closed chat is open again, the same session with its conversation, while `chat.keep_days` keeps it |
| the folder is gone | stays parked, and `resume` says `folder_gone`; when the folder was a worktree the session is over at the next start |

A chat is kept by its engine, so `keep: false` is refused for it (`unsupported`). Parked, it has the label `swarmbox.parked` and is out of the list of tabs; an answer or a change of view of a
parked session is refused with `parked`.

- **The core says "parked" first and ends the terminal after.** A fall between the two leaves a session at work, which can be parked again; never a lost one.
- **After a stop of the box** herdr-core gives each terminal back empty, with its labels. The core knows that the box itself started again (another run,
  not only another core), takes the place of each session, closes the empty terminals and opens the agents again, one after the other. A fall in
  between goes on where it was: a session is never opened twice.
- **Resuming goes on with the last conversation** (`RESUME_ARGS` of the agent, such as `--continue`). When that ends at once with an error (4 seconds
  for every shipped agent) the tab says so and starts a new conversation; an agent that ends later leaves a shell in its place.
- **An empty box gets one shell**, once in its life. One that has a parked session opens none.

## 3. The labels of a terminal

The name of a herdr-core terminal cannot change and holds only `[a-z0-9-_]`, so what changes is in its labels:

| Label | Meaning |
| :--- | :--- |
| `swarmbox.session` | the id of its session in the core, which labels every terminal and chat it finds |
| `swarmbox.title`, `swarmbox.title_source`, `swarmbox.past_titles` | the name shown; `user` locks it against automatic names; the names before |
| `swarmbox.agent` | the agent of the session, or `shell` |
| `swarmbox.keep`, `swarmbox.context` | `off`: ends with the box; opened without the repository's context |
| `swarmbox.worktree`, `swarmbox.repo`, `swarmbox.branch`, `swarmbox.base` | the worktree the tab runs in ([worktrees-design.md](worktrees-design.md)) |

An agent typed into a shell makes that shell the agent's session from then on. An agent that ends and leaves a shell keeps its session an agent's.

## 4. Naming and the sysop's auto-namer

### 4.1 Three layers

1. **Instant fallback (no model):** an unnamed tab shows its short folder name (`swarmbox`, `api-payments`).
2. **The sysop's auto-namer (`title_source=auto`):** a short task title (1 to 3 words, at most 18 characters) given when real activity
   happens, and revised while the goal becomes clearer, with a per-tab backoff.
3. **Manual rename (`title_source=user`):** inline in the Web Studio (double-click, `✎`, or `Alt+R`), the cockpit, or
   `swarmbox tabs rename <tab> <title>`. It locks the title: the namer never overwrites it.

### 4.2 What the sysop hears

The sysop follows the events of the core of the box ([sysop-design.md](sysop-design.md), "Events and stalls"): a tab began a turn, ended it, waits,
is in another folder, is gone. They carry **never terminal screen text**. What an agent should read as it begins is asked by its
launcher ([bots.md](bots.md), "What an agent reads first").

### 4.3 The auto-namer

It runs inside `swarmbox-sysop` (`sysop.autoname`, default `1`; `autoname.py` and `usermsgs.py` of the addon) and follows them.

**Local gates, before any model call, in order:**

- Skip when `title_source` is `user` (on the event, and again on `swarmbox session list` just before the call).
- Skip a tab that has a name while an interactive goal of the user runs in the sysop. A tab without one is named even then: the goal is
  often the one that typed the request (a prompt sent by voice), and still runs when the 3 seconds pass.
- **When:** 3 seconds after the user sends a request (`start`, `SUBMIT_GRACE`), if the tab is still working then; a tab that stopped inside
  that window (an Esc) is not named from it. The end of a turn and a `cwd` change are evaluated too, for a missed `start` or a tab that only
  has a screen to read.
- **A tab without a name** (its folder or worktree slug, a generic title) has no backoff: every new request is tried, and a `KEEP` costs no
  wait.
- **Per-tab backoff of a named tab:** after its 1st, 2nd, 3rd and every later automatic rename a tab keeps its title for 3, 10, 30 and then
  60 minutes (`COOLDOWNS`). A `cwd` change to another folder resets the backoff and names the tab at once.
- After a call on a named tab that answered `KEEP`, no new call for 2 minutes (`RECHECK`).
- No call when the input is the same as on the last call.

**A wrong name is fixed, not waited for.** The gates above are for a new subject. When the current title names something the user never
asked for (the example a request began with, a misreading) or the user says it is wrong, the model answers `FIX: <title>`, which applies
at once: no backoff, no confirmation, also while a goal of the sysop runs. A named tab is therefore looked at on each new request (one call
per request, only when the requests can be read), and once at the end of the turn after an automatic name, with the screen beside the
requests. In that review, when no request came since the name, any title other than `KEEP` counts as a fix, marked or not. In the other calls the
gates would have skipped, only a `FIX` changes the name.

The gates and the call run on a worker thread, never on the one that follows the events, so a slow model holds back no other part
of the Sysop. After the call the tab is listed once more, and a name the user or
a goal gave it meanwhile stays.

**Input: the user's requests first, the screen as the fallback.** `usermsgs.recent(agent, cwd)` reads the last 4 requests the user typed in
that folder from the agent's own store (declared by its addon: `HISTORY*` in `agent.conf`, or `agent/history.py`; [addons.md](addons.md)),
each cut to 1200 characters (its start and its end, since what is asked often comes last); slash commands, `!` lines and short replies (fewer than 3 words, while longer ones exist) are left out. `claude`
and `agy` keep a JSONL prompt history, `opencode` an SQLite database read read-only; an agent with neither is named from its screen. An event
names the folder, not the session: when two sessions of the same agent were active in one folder in the last 10 minutes, the reader returns
nothing and the redacted screen is used (`swarmbox session screen <tab> --lines 40`, its last 1500 characters).

A conversation of the Chat keeps its own messages, so they are read from it (`swarmbox-tabs requests <tab>`), never from the folder's history.
Until it has a name it shows the first words of its first message (or the agent's own title): the namer takes that as a tab without a name.

**The naming call** is the `NAMER` template an agent declares (`claude` and `agy` declare one): a one-shot call with its own short system
prompt and nothing it may run. The rules ask for 1 to 3 short words in the language of the requests, the concrete subject rather than the
activity, and `KEEP` when there is no clear goal yet or the current title still fits; the current auto title is sent so the model can keep
it.

- The answer is cut to 18 characters on a word boundary (a dangling "of", "de" is dropped). `KEEP`, an empty or generic answer changes
  nothing; so does an answer that explains instead of naming (a sentence that goes on after `.`, `:`, `!` or `?`, a quoted name, more than
  10 words, or one that starts by repeating a data label such as `Current title`).
- It applies with `swarmbox session rename <tab> "<Title>" --source auto`; the audit says whether the title came from the requests or the
  screen.
- Every decision is one `autoname <tab>: ...` line in the sysop's `serve.log`: the gate that skipped, a `KEEP` with the time it took, the
  rename, or why the call failed (a failed call is not an answer: the same input is tried again).
- An interactive goal can also name a tab with the sysop's `tab` action `rename` (`{"action": "rename", "tab": ..., "title": ...}`), at no
  extra call.

Not measured: the tokens of one real call, and the store formats of agent versions other than the ones the readers were written for (a
changed format gives no requests, so the screen is used).

### 4.4 In the sysop's history, without filling its memory

An automatic rename is written to the sysop's audit (`events.jsonl`) and to `system_events.jsonl`, which the bots service
tells its clients ([bots.md](bots.md)); the Web Studio draws it in the feed: a compact row "Renamed <old> → <title>", with a Rename button on the latest row of a live tab. It is left out of the brain's window of
recent goals (`HISTORY_GOALS = 8` in `history.py`), so automatic renames never push out the user's own instructions.
