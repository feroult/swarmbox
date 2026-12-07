# Screenshot steps

`sh scripts/shots.sh [--build] <steps.json|walk> [outDir]` builds the web app (with `--build`, or when
`app/build/web` is missing), serves it on a random `127.0.0.1` port, plays the steps in the box's headless Chromium
over CDP and writes one PNG per `shot`. It exits 1 at the first step that fails, and names the step and the screen it
was heading to. Run it from `mobile/`, where the stack loads Flutter.

- `walk`: the built-in tour (`walk.json`), on a 390×844 phone and a 1024×768 tablet, each size in Mocha and Latte, one
  as iOS and the other as Android. Shots are named `<phone|tablet>-<theme>-<platform>-<name>.png`.
  `SB_SHOTS_SIZES=844x390,1366x1024` walks those sizes instead.
- `states.json`: home, the Lens, Previews and Usage in `?demo=empty|offline|loading|states`, as iOS Mocha and Android
  Latte.
- `store.json`: the store's screenshot sets (iPhone 6.9" and 6.5", iPad 13", an Android phone and 10" tablet; five
  screens each, in en and pt-BR, Mocha and Latte), at the stores' exact pixel sizes, with `?store` so no demo capsule
  shows. 100 PNGs named `<device>-<lang>-<theme>-<n>-<screen>.png`.
- The other files here are what one task used for its screenshots. Copy one to start a new file.

`SB_SHOTS=1 sh scripts/check.sh` plays `walk` and `states.json` after the usual checks, on a fresh build. **Run it
before you merge a change to the app.** Nothing else runs the walks, and they have broken twice when they were left
alone.

## Anchors, not words

A walk that checks words breaks when someone edits a label, moves a button into a menu or gets a new item in the
Inbox. Check what does not move:

| What to check | Step | Where it comes from |
|---|---|---|
| The screen that is open | `["screen","lens"]` | `ScreenAnchor(ScreenIds.lens, …)` around the screen (most are wrapped in `router.dart`; the names are in `ScreenIds`, `screen_anchor.dart`). Its semantics identifier is `screen.lens`. |
| Where the router is | `["route","/agents/t1"]` | `window.swarmboxRoute`, which the web build keeps up to date (`lib/router/route_probe.dart`). It includes a screen opened by a push, which leaves the URL alone. The query is compared only when the expected route has one. |
| A control to tap | `["click","#home.inbox"]` | `Semantics(identifier: 'home.inbox')` on the control. |
| Something on screen | `["expect","#agent-action.copyPath"]` | The same: an identifier. |

Use a label (`["click","By agent"]`) only for a row whose words are its identity, and never check a count
(`Inbox, 2`) or a status word. When you add a screen, wrap it in a `ScreenAnchor` and add it to `walk.json` with a
`screen` and a `route` step.

The identifiers in use:

- Screens: `home`, `lens`, `terminal`, `sysop-chat`, `settings`, `settings-theme`, `language`, `autonomy`, `connection`,
  `box-hub`, `box-setting`, `previews`, `usage`, `usage-breakdown`, `browse`, `file-viewer`, `diagram`, `worktree`,
  `worktree-diff`, `search`, `welcome`, `connect`, `not-found` and the `admin-*` screens.
- Sheets: `inbox-sheet`, `new-session-sheet`, `agent-actions-sheet`, `demo-story-end-sheet` (its button
  `demo-story.connect`). On a tablet the agent actions are a menu: check an item instead (`#agent-action.<action>`),
  which both show.
- Controls: `home.inbox`, `home.new-session`, `home.sysop-card`, `home.sysop-card.expand` (the chevron of the card
  folded to one line on a phone on its side), `search.field` (home's search; on iOS above the list, pulled down into
  view), `worktree-row.<worktreeId>`, `lens.actions`,
  `lens.stuck-strip`, `agent-action.<action>`, `sysop-chat.more`, `sysop-chat.run-line` (a timer run with a turn of its own; `nth`
  for another), `sysop-chat.schedule-row` (a schedule's row), `sysop-chat.shared-runs` (quiet schedules' shared line),
  `sysop-chat.run-news` (what a run told you, under its row), `sysop-chat.goal-failed`, `worktree.merge` (or `worktree.resolve`),
  `merge-sheet.merge`, `worktree.merge-confirm`, `step-up.confirm`, `welcome.skip`, `connect.try-demo`,
  `connect.with-code`, `connect.pair`.

An identifier is also what UI automation finds on a device (an accessibility identifier on iOS, a resource id on
Android). It is never read aloud.

## The lint: no coordinates without a reason

A tap at coordinates hits whatever is drawn there today. `m84.json` once tapped `[741,77]` for the folded sysop card's
chevron, hit the head and shot the Box hub as "home-card-open", and nothing failed. So before anything plays,
`shots.sh` (and `scripts/check.sh`, over every file here) runs `node scripts/shots.mjs --lint <files>`, which refuses:

- a `tap`, `doubletap`, `press` or `down` at coordinates that does not say why as its last item:
  `["tap",195,100,"scrim: closes the copy sheet"]`, `["down",40,350,"scrub: the chart has no node per day"]`;
- a step it does not know, and a `series` that is not `["series","name",n,ms]` with n of 2 or more.

Use an anchor when the target has one, and add one (`Semantics(identifier: …)`) when it is a control:
`["click","#home.sysop-card.expand"]`. A coordinate is for what has no node: a scrim, a drag or a scrub, a span inside
text, a finger on a picture. Say which in the reason. "(M21's layout)" in a reason marks a tap an old task aimed at a
control by position; replace it with an anchor when you next use that file.

After a tap, check where it led, so a miss fails instead of shooting the wrong screen: `["expect","#home.sysop-card"]`
(the card opened in place), `["screen","home"]` and `["route","/"]` (nothing was pushed).

## Series: what one still cannot prove

`["series","working-card",6,2400]` shoots the screen six times over 12 s. Open each frame: a line that must not fade
back and forth (`m94.json`, the working card's pulse) shows the same kind of line in every frame, never half faded.

## The steps

When the first step is not a `nav`, the page opens at `?demo` first.

| Step | What it does |
|---|---|
| `["nav","?demo#/agents/t1"]` | Opens a URL relative to the app. The theme, family, text scale and platform set below are added. |
| `["back"]` | `history.back()`. |
| `["clear"]` | Forgets what the app stored in the browser. The next `nav` starts fresh. |
| `["theme","latte"]` | `latte`, `mocha`, `light` or `dark` from now on. Reloads the page. |
| `["family","nord"]` | A theme family (`catppuccin`, `purple-glow`, `tokyo-night`, `nord`, `rose-pine`; `null` for the box's). Reloads. |
| `["textScale",2]` | Text at 2× from now on (`1` for the platform's). Reloads. |
| `["platform","ios"]` | `ios`, `android` or `null` from now on, so dialogs, sheets and transitions take that look. Reloads. |
| `["size",390,844]` | The viewport in CSS pixels (at 2×; `["size",440,956,3]` at 3×). |
| `["shot","name"]` | Writes `<outDir>/<name>.png`. |
| `["series","name",6,2400]` | Six shots 2.4 s apart, `<name>-01.png` to `<name>-06.png`, on a clock from the first. For what one still cannot prove: an animation, a pulse, a line that must not flicker. |
| `["screen","lens"]` | Fails unless `ScreenAnchor('lens')` is on screen within 4 s. |
| `["dismiss","inbox-sheet"]` | Closes the sheet with a tap on its scrim, again until its anchor is gone. Fails after three tries. |
| `["route","/sysop"]` | Fails unless the router's location is `/sysop` within 4 s. |
| `["expect","label"]` | Fails unless the label (or `#identifier`) is on screen within 4 s. |
| `["click","label",nth?]` | Taps the element whose label contains `label` (case ignored, shortest match first, `nth` for another). `=label` matches the whole label, `#id` an identifier. |
| `["hold","label",nth?]` | A 900 ms long press on it. |
| `["tap",x,y,"why"]` | A tap at CSS pixels. The reason is required: see "The lint". |
| `["doubletap",x,y,"why"]` | Two quick finger taps (zoom a picture). |
| `["press",x,y,ms?,"why"]` | A finger held still (a touch long press). |
| `["swipe",x1,y1,x2,y2,"hold"?]` | A drag over 400 ms. With `"hold"`, the finger stays down until `["release"]`. |
| `["down",x,y,"why"]`, `["move",x,y]`, `["release"]` | A finger down, sliding, and lifted. |
| `["type","text"]` | Types into the focused field. |
| `["key","Escape"]` | A key or a chord (`Meta+n`, `Shift+Tab`): a hardware keyboard, so the app shows its focus highlight from then on. Close a sheet with `dismiss` instead. |
| `["labels"]` | Prints the semantics labels, to find what to click. |
| `["wait",ms]` | A pause. |
| `["eval","js"]` | Prints the value of a JavaScript expression (`window.swarmboxRoute`). |

The same list, with the fine print, is at the top of `scripts/shots.mjs`.
