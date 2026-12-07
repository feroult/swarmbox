# The stuck detector

An agent can say `working` (OSC 7501) and then make no progress at all: a hung tool call, a network call that never returns, a
prompt it drew but never reported. The stuck detector points at such tabs. It never acts on them: no keys, no interrupt, no restart.

## The rule

A tab is **possibly stuck** when all of these hold:

- its status, as the box reads it (`effective_status`: a `working` whose message is the agent's `IDLE_MSG` is idle), is `working`;
- the newest of these times is at least the threshold old:
  - when the tab's status last moved: its state, progress or message (the status fingerprint). herdr-core passes on every OSC 7501
    report, a repeat too, but its own `status_ms` moves only with the state, so the box keeps the fingerprint and the time it was first
    seen in `<SB_RUN_DIR>/tabs/<tab>.status-seen.json` (the Studio and `swarmbox-tabs` write it, atomically, only when it changes; the
    first fingerprint seen takes herdr-core's `status_ms`). The same report sent again is not activity; a new progress or message is;
  - the modification time of the agent's transcript: the file named by `transcript_path` in `<SB_RUN_DIR>/tabs/<tab>.session.json`,
    the session binding the statusline writes (Claude Code and Antigravity; agents without it go by their status alone). agy 1.5.25
    reports its transcript under `~/.gemini/antigravity/brain/` while it writes it under `~/.gemini/antigravity-cli/brain/`: the
    statusline binds the second when the first is not there;
  - `status_ms`: when herdr-core last saw the tab's state change;

  So an agent with a transcript (Claude Code, Antigravity) moves its activity time with every write to it and every new status, and one
  without (Codex, OpenCode, any program that only speaks OSC 7501) with every new state, progress or message;
- at least one of these times is known: a tab with no time to go by is never stuck.

The threshold is `SWARMBOX_STUCK_MINUTES` (default 10; a decimal such as `2.5` works; `0` or less turns the detector off). Pass it into
the box with `swarmbox env add SWARMBOX_STUCK_MINUTES` on the host, then `swarmbox reset`.

A long command an agent waits on (a 20-minute test run) is reported too: the pill's explanation says "possibly", and a look at the tab
settles it.

## Where it shows

- **Web Studio:** the agent card in the sidebar and the row in the phone's Sessions sheet say `STUCK` (`TRAVADO`) in place of
  `WORKING`: a solid state pill, the same size as the other state pills, tinted from the theme's `--warn` (no border, no dashes, no
  question mark). The top bar tab shows `◷` (on the desk when the sidebar is collapsed with `Alt+B`). The pill is a button that says
  since when the tab has been silent and what the threshold is:
  - with a mouse, as its tooltip;
  - pressed (a tap, a click, or `Enter`/`Space` from the keyboard), as a note under the card or row, pressed again to hide it; the
    `◷` of a top bar tab shows it as a toast instead. Pressing it never switches to the tab;
  - to a screen reader, as the description of both the pill and its card, row or tab (`aria-describedby`).

  A stuck card has one action, **Ask sysop** (in the card's footer on the desk, under the step in the Sessions sheet, 32 px tall
  there): it opens the sysop's chat with a question naming the tab ("The agent in tab "api" has shown no progress for 12 min…", in
  the box's language) in the composer. Nothing is sent: the user reads, changes and sends it. A draft already in the composer is
  kept, with the question under it. The other action, **Open tab**, is in the card's `⋯` menu (and a tap or `Enter` on the card does
  the same). Neither runs by itself: the stuck state never moves the user's view. In the Sessions sheet the pill and the place
  (folder or summary) are on lines of their own, so the place is never cut to "…" by the pill; a long path is shortened in the
  middle (`~/swarmbox/…/web`, `midElidePath` in `public/app/icons.js`).

  The server sends only `stuck: {<tab>: {since_ms}}` and `stuck_minutes` in the snapshot (`session-hub.mjs` `stuckTerminals`), so a
  quiet tab does not change the snapshot every tick; it is computed only while a page or a phone is watching.
- **CLI:** `swarmbox-tabs list` adds `"stuck": {"since_ms", "idle_s"}` to such a tab; `swarmbox-tabs stuck [--minutes N]` (from the host:
  `swarmbox tabs stuck`) lists only them, as JSON.

## The sysop's `agent.stalled`

The sysop addon has its own, richer probe (`sentinel.py`: transcript, screen hash and CPU time) that turns a tab's state into
`stalled`. The stuck detector needs no addon and no daemon, and only marks a tab that is still `working`. The Studio gives both one
name, `STUCK` (`agentAxis` in `public/app/card-status.js`): with the sentinel's `stalled` the pill is a plain label, with the
detector's flag it is the button above; both get the Ask sysop action.

Under the pill, the card's next step says how long nothing has moved ("No progress for 12 min", dim, counted on each minute
in place), from the detector's `since_ms` or the sentinel's `since`. The sysop's `box_state` combines both into `last_activity_s`
and `stalled` for each working agent (`docs/sysop.md`).

## Code

`stuckBadge` in `container/web/herdr/public/app/icons.js` and `wireStuckBadge` in `public/app/tabs.js` draw the pill;
`stuckAskButton` in `public/app/tabs.js` and `askSysop` in `public/app.js` the action (tests: `tests/fast/test_tabs.py` `TestStudioRows`;
the colours are guarded by `tests/fast/test_theme_tokens.py`).
`stuck_threshold_ms`, `transcript_mtime_ms`, `next_seen`, `status_seen` and `stuck_of` in `container/scripts/swarmbox_agents.py`, with
their twins `stuckThresholdMs`, `transcriptMtimeMs`, `nextSeen`, `statusSeen` and `stuckOf` in `container/web/herdr/agents.mjs`; both meet
`tests/support/fixtures/stuck/cases.json` (`tests/fast/test_stuck_detector.py`), whose `activity` table replays reports over time
(progress that moves, one report then silence, a message-only change, a repeat, a state change).
