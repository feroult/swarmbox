# Pinned sessions and auto-naming (design)

Status: **built**. Pins are automatic: every agent session is pinned while its tab is open, so it survives a restart; closing the tab
discards it, and parking keeps it. The Web Studio has no manual pin control; a manual pin (`auto` absent) is made with `swarmbox pins add`,
`POST /api/pins`, or by parking a tab. Git worktrees ([worktrees-design.md](worktrees-design.md)) use the same labels and `pins.json`.

## 1. Goals

1. **Agent sessions survive restarts and resets:** every open agent tab is pinned in the workspace (`~/.config/swarmbox/pins.json`), which
   survives `swarmbox stop`, host reboots, `swarmbox reset` and image updates.
2. **Live auto-follow:** a pinned tab tracks its current folder (`cwd`) and agent as the user works.
3. **Boot mode:** one global setting (Settings > SwarmBox, "Restore Sessions on Restart"; `boot_mode` in
   `~/.config/swarmbox/session-prefs.json`) decides whether pinned sessions start on boot (`autostart`, the default) or wait as `PARKED`
   cards to wake in one click (`parked`). Changing it rewrites `autostart` on every pin.
4. **Resume where you left off (`continue` by default):** waking a pinned agent runs its resume form (`RESUME_ARGS` of its `agent.conf`:
   `--continue`, Codex `resume --last`) in its saved `cwd`, and starts fresh when that fails at once.
5. **Naming without forms:** no modal when a tab opens. A tab shows its folder name, can be renamed inline at any time
   (`title_source=user`), and with the `sysop` addon an event-driven namer gives unnamed tabs short titles (`title_source=auto`).

## 2. Data model

### 2.1 Live terminal labels (herdr-core)

herdr-core terminal names (`--name`) are immutable and limited to 1 to 32 characters of `[a-z0-9-_]`, so the mutable metadata of a session
lives in herdr-core labels (`hc run --label k=v`, OpenRPC `terminal.label`):

| Label | Example | Meaning |
| :--- | :--- | :--- |
| `swarmbox.title` | `Fix OAuth Login` | the title shown in the Web Studio, the cockpit and `swarmbox-tabs list` |
| `swarmbox.title_source` | `auto` \| `user` | `user` locks the title against automatic renames |
| `swarmbox.pin_id` | `p_8f3a1c` | links the live terminal to a record of `pins.json` |
| `swarmbox.agent` | an agent id of the registry \| `shell` | the agent of the session |
| `swarmbox.persist` | `off` | the terminal is never pinned automatically |
| `swarmbox.worktree`, `swarmbox.repo`, `swarmbox.branch` | | the worktree the tab runs in ([worktrees-design.md](worktrees-design.md)) |

### 2.2 The file `~/.config/swarmbox/pins.json`

In the workspace (`$SB_CONFIG_DIR/pins.json`), written atomically (a temporary file, then `rename`), mode `0600`:

```json
{
  "schema": 1,
  "pins": [
    {
      "id": "p_8f3a1c",
      "title": "Fix OAuth Login",
      "title_source": "auto",
      "agent": "claude",
      "cwd": "/home/agent/my-app",
      "resume": "continue",
      "autostart": true,
      "auto": true,
      "created_at": 1795400000,
      "updated_at": 1795401200
    }
  ]
}
```

Rules:
- The order of `pins` is the order in the sidebar.
- **Unknown fields of a pin are preserved** on read-modify-write, so a newer field (worktree metadata) survives an older writer.
- `auto: true` marks a pin the gateway made for an open agent tab; closing that tab removes it. A pin without `auto` survives the close of
  its tab as `PARKED`.
- With `pins.json` absent or empty, the box starts with one `shell` tab and restores nothing.

## 3. Lifecycle and invariants

### 3.1 Pinning and auto-follow

- **A pin** captures `cwd` (`foreground.cwd`, else `terminal.cwd`, else `HOME`), `agent` (the detected agent, else `shell`), `title` (the
  current `swarmbox.title`, else the folder's name, `shell` for `$HOME`), `title_source`, `resume: "continue"`, and `autostart` (from
  `boot_mode` for an automatic pin, `false` for a manual one unless asked).
- **Auto-pin of any agent session:** an agent tab from New agent is pinned when it opens (`auto: true`). Any other live terminal without a
  pin (a shell where an agent was typed, a cockpit or sysop tab, a worktree opened from its badge) is pinned the first time the gateway sees
  it running a known agent, from live signals only (`status.app` or the foreground process, never the tab name or labels).
  **`swarmbox.persist=off`** (`persist: false` when the tab opens) opts a terminal out.
- **Auto-follow:** while a pinned tab is alive, the gateway follows its `foreground.cwd` and agent. A `cwd` that changes to another existing
  folder is written (only on change); a known agent that starts in a pinned tab updates `pin.agent`.
- **Downgrade guard:** an agent that exits back to `bash` does **not** turn an agent pin into `shell`, so leaving an agent before the box
  stops never demotes the pin.
- Renaming a pinned tab updates both labels and `pins.json` at once.

### 3.2 Closing, parking and removing

- **Closing an agent tab** (`DELETE /api/tabs/:id`) removes its `auto` pin: the session is discarded, and the agent's own resume in that
  folder still reaches the conversation. A manual pin is kept and shows as `PARKED`; `?drop_pin=1` removes it too.
- **Parking a tab** (`DELETE /api/tabs/:id?park=1`; "Park" in the command palette) turns its `auto` pin into a manual one with
  `autostart: false`, so the session stays as a `PARKED` card, with its worktree. A tab without a pin is pinned first.
- **Stopping the box** (`swarmbox stop`, `reset`, a reboot) with agent tabs open keeps their pins: they start again on boot or wait as
  `PARKED`, by `boot_mode`.
- **Dismissing a `PARKED` card** (its `×`) or `DELETE /api/pins/:id` removes the record and clears `swarmbox.pin_id` on a linked live
  terminal. A live terminal still running an agent is pinned again (`auto`) on the next snapshot, so the only way to keep an open agent tab
  out of `pins.json` is `swarmbox.persist=off`.

### 3.3 Boot restoration and waking a parked pin

- **On container start** (`mux_serve_init` in `container/scripts/mux/herdr.sh`), `swarmbox-pins restore --boot` starts the pins with
  `autostart: true` and closes the bare recovery shells of the others, so they show as `PARKED`. A pin whose `cwd` is gone does not fail
  the boot: it stays `PARKED` with `missing_cwd`, shown in the UI. With no live terminal and no pin, `herdr.sh` opens the default `shell`
  tab in `$HOME`; with only parked pins it opens none, so waking one leaves no stray shell.
- **Waking a `PARKED` pin** (`POST /api/pins/:id/wake`, a click on its card, or the sysop's `tab` action `wake`): a live terminal with that `swarmbox.pin_id` is focused instead
  of duplicated; otherwise a herdr-core terminal (`keep: true`, `no_parent: true`) starts in `pin.cwd` with the pin's labels.
- **The resume wrapper** (`resume: "continue"`, `launch_script` in `swarmbox_agents.py` and its twin in `agents.mjs`): the agent runs with
  its `RESUME_ARGS`; when that exits non-zero within its `RESUME_FAST_FAIL_S` seconds (4 for every shipped agent: no conversation in that
  folder, or a failure such as an expired login), the tab prints `[swarmbox] <agent> <args> ended at once (exit N): starting a new
  conversation` and starts the agent fresh. A session that ends later falls through to `exec /bin/bash -l`, never relaunching the agent.
  `resume: "fresh"` skips the resume; `agent: "shell"` runs `/bin/bash -l`.

## 4. Naming and the sysop's auto-namer

### 4.1 Three layers

1. **Instant fallback (no model):** an unnamed tab shows its short folder name (`swarmbox`, `api-payments`).
2. **The sysop's auto-namer (`title_source=auto`):** a short task title (1 to 3 words, at most 18 characters) given when real activity
   happens, and revised while the goal becomes clearer, with a per-tab backoff.
3. **Manual rename (`title_source=user`):** inline in the Web Studio (double-click, `✎`, or `Alt+R`), the cockpit, or
   `swarmbox tabs rename <tab> <title>`. It locks the title: the namer never overwrites it.

### 4.2 `tab.events` on the bus

The Web Studio's server publishes lifecycle metadata on the topic `tab.events` with `--allow-none` (no error without a sysop), and
**never terminal screen text**:

```json
{"event": "turn", "tab": "t3", "cwd": "/home/agent/my-app", "agent": "claude", "state": "done", "title": "", "title_source": ""}
```

The events come from herdr-core's own events, for every terminal (a cockpit tab too), with no polling: `start` (a tab begins working: the
user just sent a request), `turn`, `status` (`working` to `done` or `idle`), `cwd` (a change of folder) and `blocked` (a dialog of its
own). The launcher of an agent adds `prepare` and `session` for the sysop's repository context.

### 4.3 The auto-namer

It runs inside `swarmbox-sysop` (`sysop.autoname`, default `1`; `autoname.py` and `usermsgs.py` of the addon) and listens on `tab.events`.

**Local gates, before any model call, in order:**

- Skip when `title_source` is `user` (on the event, and again on `swarmbox-tabs list` just before the call).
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

The gates and the call run on a worker thread, never on the one that reads the bus: the bus drops an event for a subscriber that is not
reading, and a lost `start` leaves a tab unnamed until its turn ends. After the call the tab is listed once more, and a name the user or
a goal gave it meanwhile stays.

**Input: the user's requests first, the screen as the fallback.** `usermsgs.recent(agent, cwd)` reads the last 4 requests the user typed in
that folder from the agent's own store (declared by its addon: `HISTORY*` in `agent.conf`, or `agent/history.py`; [addons.md](addons.md)),
each cut to 1200 characters (its start and its end, since what is asked often comes last); slash commands, `!` lines and short replies (fewer than 3 words, while longer ones exist) are left out. `claude`
and `agy` keep a JSONL prompt history, `opencode` an SQLite database read read-only; an agent with neither is named from its screen. An event
names the folder, not the session: when two sessions of the same agent were active in one folder in the last 10 minutes, the reader returns
nothing and the redacted screen is used (`swarmbox-tabs screen <tab> --lines 40`, its last 1500 characters).

A conversation of the Chat keeps its own messages, so they are read from it (`swarmbox-tabs requests <tab>`), never from the folder's history.
Until it has a name it shows the first words of its first message (or the agent's own title): the namer takes that as a tab without a name.

**The naming call** is the `NAMER` template an agent declares (`claude` and `agy` declare one): a one-shot call with its own short system
prompt and nothing it may run. The rules ask for 1 to 3 short words in the language of the requests, the concrete subject rather than the
activity, and `KEEP` when there is no clear goal yet or the current title still fits; the current auto title is sent so the model can keep
it.

- The answer is cut to 18 characters on a word boundary (a dangling "of", "de" is dropped). `KEEP`, an empty or generic answer changes
  nothing; so does an answer that explains instead of naming (a sentence that goes on after `.`, `:`, `!` or `?`, a quoted name, more than
  10 words, or one that starts by repeating a data label such as `Current title`).
- It applies with `swarmbox-tabs rename <tab> "<Title>" --source auto`; the audit says whether the title came from the requests or the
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
