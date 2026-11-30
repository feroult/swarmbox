# 9. Push notifications: the box wakes the Sysop, the Sysop wakes you

Two kinds of waking are involved, and they must not be confused:

1. **The box wakes the Sysop.** Something happens in the box (an agent blocks on a dialog, a build prints FAILED, a
   schedule is due, CI goes red) and the Sysop gets a goal to look at it. This exists today for tabs and time
   (`trigger`, `schedule`, [sysop-automations-design.md](../../../box/docs/sysop-automations-design.md)); the app proposes more sources.
2. **The Sysop (or the box) wakes you.** A `notify`, an `ask`, or an action waiting for approval reaches your phone even
   when the app is closed. This does not exist today: notifications reach only an open Web Studio.

## 9.1 The whole chain

```mermaid
flowchart LR
  subgraph Sources["Event sources (box)"]
    T["herdr-core<br/>agent state (OSC 7501)"]
    SCR["screen regex"]
    CLK["clock<br/>(schedule)"]
    GIT["git / worktrees"]
    EXT["addon watchers<br/>(CI, files)"]
    HOOK["inbound webhook<br/>/m/v1/hooks/{id}"]
    HEALTH["health<br/>(sysop crashloop, disk)"]
  end
  BEV(["bus topic box.events"])
  subgraph Sysop
    TRG["trigger engine<br/>(automations.json)"]
    Q["goal queue"]
    BR["brain"]
  end
  subgraph Gateway
    J[("journal")]
    POL["notification policy"]
    PD["push dispatcher"]
  end
  T & SCR & CLK & GIT & EXT & HOOK --> BEV
  HEALTH --> J
  BEV --> TRG --> Q --> BR
  BR -- "notify / ask / approval" --> J
  J --> POL --> PD
  PD -- "encrypted, content-free" --> RELAY["push relay"] --> PNS["APNs / FCM / UnifiedPush"] --> PHONE["phone"]
  PHONE -- "action: Allow / answer / open" --> GW2["/m/v1 (signed)"]
```

## 9.2 Box events that wake the Sysop

Today a trigger watches **tabs** (blocked, idle, working, done, a regex, gone). The proposal generalises the input
without changing the Sysop's rules (an automation ends by itself; a goal started by an automation cannot create another
one without approval; one goal of an automation at a time):

| Source | Event (topic `box.events`, `type`) | Example of an automation |
|---|---|---|
| herdr-core via gateway | `agent.status` (already published on `tab.events`) | "when claude in `api` blocks, tell me what it asks" |
| screen | `agent.screen_match` (the trigger engine's regex, as now) | "when the build prints FAILED, ask claude to look" |
| clock | `schedule.due` (as now) | "every 30 min, summarise what every agent did" |
| git / worktrees | `worktree.conflict`, `worktree.ready_to_merge`, `branch.pushed` | "when a worktree is ready, ask me whether to merge" |
| addon watchers | `ci.failed`, `ci.passed`, `file.changed` (published by an addon, e.g. a `gh` poller) | "when CI on main fails, open claude in that repo and investigate" |
| inbound webhook | `hook.<name>` with the posted JSON (size-capped, secret per hook) | "when the deploy pipeline calls, check the logs" |

The bus stays dumb ([design.md](../../../box/docs/design.md) §6): `box.events` is a topic like any other; the trigger engine of the
Sysop subscribes to it with its own group; the gateway subscribes without a group to journal the events.
Because the bus has no buffering, the trigger engine treats events as *edges* (as it does for tabs) and the journal is
the record of what happened.

## 9.3 When does the phone get a push?

Not every event is worth waking someone. The **notification policy** runs in the gateway on journaled events, with
inputs the box knows (presence of devices, quiet hours, what is already pending):

| Category | Produced by | Push | Brain needed |
|---|---|---|---|
| `approval` | an action waits for Allow | **always**, high priority, with actions *Allow* / *Cancel* (Allow of high risk opens the app for step-up) | no |
| `question` | `ask` | always, high priority; up to 3 options as actions + "Reply" text input | no |
| `notify.urgent` | `notify` level `urgent` | always | yes (the Sysop decided) |
| `notify.warn` / `info` | `notify` | normal priority; collapsed per goal; respects quiet hours | yes |
| `digest` | `goal.ended` of a goal you sent and left | one line "done: …", collapsed | no |
| `health` | `box.health` (sysop crashloop, bus down long, disk low) | normal; once per condition | no |
| `sync` | anything, when the device is behind | silent / data-only, no alert, rate-limited | no |

Rules:

- **Deterministic first.** Approvals and questions push without the brain: they must work when the brain is the thing
  that is stuck. The brain's `notify` is for *its* judgement ("the tests pass now").
- **Presence.** A device that reported `presence: foreground` on its live stream gets the event in-app and no push;
  another device of the same person still gets one, then a `resolved` push clears it everywhere once acted on.
- **Collapse and clear.** Each push has a `collapse_id` (`approval:<id>`, `goal:<id>`); when the approval is resolved
  (from any client, including the Studio) a silent push removes the notification from every phone.
- **Rate limits** per box and category, and quiet hours per device (urgent and approvals can be allowed through).

## 9.4 The push path and its privacy

The box sits behind NAT and has only outbound network; Apple and Google accept pushes only from holders of the app's
credentials (APNs key, Firebase project). Options:

```mermaid
flowchart TB
  PD["push dispatcher (box)"]
  PD -->|"A · default"| R["SwarmBox push relay<br/>stateless; holds APNs/FCM credentials<br/>receives {push_token, ciphertext, priority, collapse_id}"]
  PD -->|"B · self-host, Android"| N["ntfy / UnifiedPush server<br/>(the user's own)"]
  PD -->|"C · own build"| F["FCM HTTP v1 / APNs directly<br/>with the user's own Firebase / Apple keys"]
  R --> APNS["APNs / FCM"]
  N --> PH["phone"]
  F --> APNS
  APNS --> PH
```

- **Payloads**: encrypted on the box to the device's payload key (ECDH P-256 + AES-GCM, as Web Push does), so the relay,
  Apple and Google see only ciphertext, size and timing. The app decrypts in a notification service extension (iOS) or
  the messaging service (Android) and shows "claude (api) asks: allow `rm -rf build/`?". A **content-free** mode
  ("SwarmBox needs you") is available per device.
- **Relay**: tiny and stateless (it could be a Cloudflare Worker); it learns no content and no box URL. It is the one
  piece run by the app's publisher, because the publisher holds the store credentials. It is **opt-in**, which keeps the
  box's "no telemetry" rule: no call is made unless a device enabled push.
- **Self-hosters** who build the app themselves use C; de-Googled Android uses B.

## 9.5 Acting from a notification

```mermaid
sequenceDiagram
  autonumber
  participant SRC as agent t3 (claude)
  participant SYS as Sysop
  participant GW as Gateway
  participant RL as Relay / APNs
  participant PH as Phone (locked)
  SRC->>GW: OSC 7501 state = blocked
  GW->>SYS: box.events agent.status (blocked)
  SYS->>SYS: trigger "when t3 blocks" → goal (source trigger)
  SYS->>SYS: brain reads t3: a permission dialog, which it must not answer
  SYS->>GW: ask "claude in api wants to run npm publish. Allow it?" [Allow, Deny, Open]
  GW->>GW: journal question.pending, policy → push (question, high)
  GW->>RL: ciphertext, collapse_id question:q7
  RL->>PH: push
  PH->>PH: decrypt, show with actions
  PH->>PH: user taps "Deny" (no unlock needed for a non-risky answer)
  PH->>GW: POST /m/v1/questions/q7 {option: Deny} (token from background refresh, signed)
  GW->>SYS: answer
  SYS->>SRC: input {Esc} (rated high: dialog) → approval?
  Note over SYS,PH: at full-auto it goes at once, at stricter levels an approval push follows,<br/>and "Allow" of a high risk opens the app for biometric
  SYS->>GW: done "claude's publish was refused"
  GW->>RL: silent push: clear question:q7
```

Platform notes (to be confirmed by the technology track): iOS notification actions can run in the background for a few
seconds and can require device unlock (`authenticationRequired`); Android actions run a short background job. Both are
enough to get a token (signed challenge with the session key, no biometric) and send one command. Anything needing
step-up opens the app.

## 9.6 Device registration

`PUT /m/v1/devices/self/push`:

```json
{ "transport": "relay", "token": "<APNs or FCM token>", "payload_public_key": "<P-256, base64>",
  "categories": ["approval", "question", "notify.urgent", "notify.warn", "digest", "health"],
  "content": "full", "quiet_hours": { "tz": "America/Sao_Paulo", "from": "23:00", "to": "07:00", "allow": ["approval", "notify.urgent"] } }
```

The token is re-sent on every app start (tokens rotate); a push the relay reports as `unregistered` disables push for
that device and records a `device.push_disabled` event, visible in the Studio.
