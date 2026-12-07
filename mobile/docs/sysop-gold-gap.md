# The sysop gold-standard work and the app: the gap (2026-12-07)

What the Web Studio's sysop gained in `sb/sysop-gold` (merged in `4fa112bf`; `box/changelog.d/20261207-*.md`), set against the app
at that commit. G19 (timer runs as dim lines, quiet runs folded) and G38 (how a turn ended, a failed goal's sheet with Send again,
`late`) were already done in the app during that work, on m-v1 1.15 and 1.16. ✅ marks what this round built.

## Impact on the app

| # | Web change (fragments) | Gap in the app | Done here |
|---|---|---|---|
| 1 | One row per schedule between two of your messages; runs that say the same fold into it with the reply inline; a run with words but no notify stays in the row; only a failure, a stop, a question or an approval leaves it (`one-row-per-schedule`, `repeat-runs-fold`, `row-words`, `run-stays-in-row`) | Only quiet runs one after another folded; a "pulse ok" every minute drew a run line and a whole sysop turn each time | ✅ a schedule row (name · runs 1–9 · its words · last 11:27) that opens a native sheet of its runs as ranges, each run opening its own sheet |
| 2 | A run that notified you is news under its row, with a bell (`row-notify`, `news-whole`) | No news line: a notify run was a whole turn | ✅ news lines under the row (bell, the notify's sentence, its time), a tap opens the run |
| 3 | Quiet schedules share one line ("Watch, Pulse · 9 runs · nothing new") (`quiet-schedules-share`) | Each automation folded on its own | ✅ one shared line, opening a sheet with each schedule's row |
| 4 | A running run is its row's state; Stop on the row; the composer never changes for a timer run (`run-stop-on-row`, `schedule-rows`) | A timer run made the dock say "Steer…", show Stop and point at its tab | ✅ the dock reacts only to your goals; a running row says "run 4 · working…" with a quiet Stop beside it, and its sheet has Stop this run |
| 5 | One failure sentence per cause, in the box language, with when quota comes back; no "brain" word (`one-failure-sentence`, `brain-failures`, `plain-failures`) | m-v1 1.16 carries 7 codes; the sysop has 5 more (overloaded, out of time, exited, other brain error, did not finish) and `error_until` | ✅ m-v1 1.17 (`error_code` + `brain_overloaded`, `brain_timeout`, `brain_exit`, `brain_error`, `incomplete`; `error_until`), the gateway, the model, and the app's words ("out of quota until 14:00") |
| 6 | A turn that did not finish reads "Didn't finish" with Try again, never Done (`didnt-finish`, `bare-names`) | Read as a plain failure with the brain's last words | ✅ "Didn't finish" in the warning colour, Try again in its sheet |
| 7 | Old failures read in the past once the sysop works again: "quota back 13:21" (`quota-turn`, `shown-prose-kept`) | None | ✅ a dim line under a quota or login failure once a later goal ended done |
| 8 | Prose already shown is never rewritten: a final reply is frozen by goal id (`shown-prose-kept`, `reply-streams-once`, `done-is-final`) | The reply was whatever the last snapshot said | ✅ the app keeps the words of a final turn by goal id, for the session |
| 9 | Sysop down: the chat stays, a line says "Sysop stopped · restarting…" (`down-panel`) | `sysop.up` and `bus` were not read | ✅ a line at the foot of the conversation |
| 10 | Schedules and triggers by name, a plain line of what they do, who paused, run limits and failed runs; Cancel undoable for 10 minutes (`automation-names`, `no-internals`, `brain-paused-once`, `run-limit-counts`, `cancel-undo`, `words`) | Activity showed the cadence description and the raw prompt; no Undo | ✅ m-v1 1.17 automation `name`, `about`, `paused_by`, `max_runs`, `failed_runs` and the action `restore`; Activity rows by name, the about line, "paused by the sysop", "run 4 of 6 · 2 failed", the prompt behind Instructions in the sheet, and Undo in the snack bar after End |
| 11 | "Stopped by you" (`stop-this-goal`) | "Stopped" | ✅ "Stopped by you" (a stop the service made fails as `service_stopped`) |

## Still open

- `stopped-agents`: after a restart the Studio shows "g02 and g03 were working and stopped" with "Ask Sysop to resume". It is a
  system event of kind `interrupted`, which `/m/v1` sends as an `other` event: the app shows its text in Activity's Events,
  but not as a line in the conversation with the action. It needs the kind in the contract (`interrupted`, with its agents).
- A schedule's row in the Studio shows "+N earlier" for older news and keeps the last 15 rows; the app keeps the gateway's 15
  goals (the oldest quiet or repeated runs dropped first), so a long loop can still show fewer runs than the Studio.
- The words of a final turn are kept for the app's session only (the Studio keeps them in the browser across reloads).

## Not for the app (or nothing to do)

- Desktop and browser only: keys and focus (`answer-focus`, `scroll-within`), the composer's key hint (`composer-fits`, `one-toast`),
  the 300 px panel grid and scrollbar room (`panel-grid-300`, `feed-holds-width`), CSS restraint (`visual-restraint`, `visual-debt`),
  Now/Events grids (`now-events-grid`, `now-rows`, `now-view` as a web view: the app's Activity is its native counterpart).
- The sysop's own behaviour, which the app gets through the data it already reads: language and short status, human dates,
  no internals, prose is not shell, run `cwd`, own tabs, never moves the view, quiet earned, catch-up once, late schedules,
  run limit counts, done is final, restart keeps the queue, crash-safe files, snapshot diet (the gateway's 15-goal window already
  drops quiet runs first), stalled agents (the app reads `stalled` since M-waves), answer during a run, brain breaker.
- Not the sysop: `models-vision`, `opencode-engine-name`, `stuck-progress-moves` (box data), `busy-pill-one-line`,
  `stuck-pill-ask-sysop`, `counts-words` (the Studio's sessions sheet; the app's head has its own count).
- `failed-send` (a goal the Studio could not send stays in the composer): the app's dock already keeps the text and says why.
