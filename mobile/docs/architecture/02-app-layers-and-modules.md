# 2. The app: layers and modules

## 2.1 Layers

Five layers with one dependency rule: **a layer depends only on the layers below it, and on the domain through
interfaces.** The domain has no Flutter import and no I/O, so it is testable with plain Dart tests.

```mermaid
flowchart TB
  P["Presentation<br/>screens, widgets, view models (controllers)<br/>Sysop console · agent items · agent detail · terminal view · voice sheet · settings"]
  A["Application<br/>use cases and coordinators<br/>SendGoal · Approve · Answer · Stop · OpenAgent · ExplainAgent · AttachTerminal · Speak · PairBox · SyncEngine"]
  D["Domain<br/>entities, value objects, policies, repository interfaces<br/>Agent · Goal · Step · Approval · Question · Notification · Automation · Note · BoxEvent · Command"]
  DA["Data<br/>repositories implementations<br/>remote: RestClient · EventStream · PtyChannel · VoiceUploader<br/>local: Store (SQLite) · Outbox · SecureStore"]
  PL["Platform<br/>push receiver · audio capture / STT / TTS · secure key · biometrics · background tasks · connectivity · deep links"]
  P --> A --> D
  DA -. implements .-> D
  A --> DA
  DA --> PL
  A --> PL
```

| Layer | Owns | Must not |
|---|---|---|
| Presentation | layout, gestures (double tap on an agent), animation, view state | call HTTP, read the database directly, know the wire format |
| Application | the order of operations of a user intent; mapping errors to user-level outcomes; the sync engine | know widgets; know JSON |
| Domain | the rules that are true whatever the screen: an approval past its deadline is dead, an outbox goal older than N minutes needs confirmation, the state of an agent is derived from its last status event | depend on anything outside Dart core |
| Data | DTOs, (de)serialization, the version of the contract, retries, the local schema | contain business rules beyond mapping |
| Platform | wrappers over OS capabilities behind small interfaces | leak platform-channel types upwards |

## 2.2 Feature modules

Modules are vertical slices; each has its own presentation, application and data parts on top of a shared `core`.
A feature never imports another feature; they meet through the domain and the event bus of the app.

```mermaid
flowchart LR
  subgraph core
    CONN["connection<br/>(state machine, heartbeat)"]
    SYNC["sync<br/>(journal, snapshot, resume)"]
    OUT["outbox"]
    AUTH["auth<br/>(pairing, tokens, signing)"]
    STORE["store"]
    APPBUS["in-app event bus"]
  end
  SYS["feature: sysop<br/>conversation, goals, steps,<br/>approvals, questions"]
  AGT["feature: agents<br/>items, detail, explain"]
  TER["feature: terminal"]
  VOI["feature: voice"]
  NOT["feature: notifications<br/>(push, inbox)"]
  AUTO["feature: automations & notes"]
  BOX["feature: boxes<br/>(pair, switch, settings)"]
  SYS & AGT & TER & VOI & NOT & AUTO & BOX --> core
  VOI -. "emits SendGoal intent" .-> APPBUS
  NOT -. "deep link → open approval / agent" .-> APPBUS
```

| Module | Responsibility | Talks to the box through |
|---|---|---|
| `core/connection` | one connection per box; the state machine below; heartbeat; network change | event WebSocket |
| `core/sync` | apply events in `seq` order to the store; detect gaps; reset from a snapshot | `GET /m/v1/snapshot`, `WS /m/v1/events?since=` |
| `core/outbox` | persist commands, send them in order, retry with backoff, expire them | REST commands with `Idempotency-Key` |
| `core/auth` | pairing, device key, access tokens, request signing, step-up | `/m/v1/pair`, `/m/v1/auth/*` |
| `core/store` | the local database, per box; migrations | — |
| `sysop` | the console: conversation, live goal with steps, approval cards, question cards, stop, new conversation | `/m/v1/sysop/*` |
| `agents` | the items (one per agent tab), detail on double tap, "explain this agent" | `/m/v1/agents/*` |
| `terminal` | the embedded terminal, peek / take over, key bar, screen-text mode | `WS /m/v1/agents/{id}/pty`, `GET .../screen` |
| `voice` | capture, speech to text (device or box), speech of replies, hands-free loop | `/m/v1/voice/audio` or a text goal |
| `notifications` | registration of the push token, decrypting payloads, actions on a notification, the in-app inbox | `/m/v1/devices/self/push`, then the normal commands |
| `automations` | list, pause, resume, cancel; notes list and delete | `/m/v1/automations/*`, `/m/v1/notes/*` |
| `boxes` | pair, list, switch, revoke, per-box settings (autonomy shown, push policy) | `/m/v1/meta`, `/m/v1/devices/*` |

## 2.3 Per-box scope (multi-box)

A person may have more than one box (`SWARMBOX_NAME`, `docs/design.md` §2). Each paired box is a **BoxScope**: its own
connection, store file, outbox, keys and push subscription. Nothing is shared between scopes except the app's settings.
The UI shows one box at a time and a badge with what waits in the others (pending approvals, questions).

```mermaid
flowchart TB
  APP["App shell"] --> REG["BoxRegistry"]
  REG --> S1["BoxScope: work<br/>connection · store(work.db) · outbox · keys"]
  REG --> S2["BoxScope: home<br/>connection · store(home.db) · outbox · keys"]
  PUSHR["Push receiver"] -- "box_id in payload" --> REG
```

Only the scope in front keeps its event WebSocket open in the foreground; the others are woken by push or polled
cheaply (`GET /m/v1/meta` with the last `seq`) when the app comes to the foreground.

## 2.4 The connection state machine

```mermaid
stateDiagram-v2
  [*] --> Unpaired
  Unpaired --> Pairing: scan QR
  Pairing --> Connecting: device registered
  Pairing --> Unpaired: code expired / refused
  Connecting --> Authenticating: transport up
  Authenticating --> Syncing: token ok
  Authenticating --> Reauth: device revoked / key lost
  Syncing --> Live: caught up (seq = head)
  Live --> Syncing: gap detected
  Live --> Degraded: heartbeat late / WS refused by a proxy
  Degraded --> Live: WS back
  Degraded --> Offline: no answer
  Live --> Offline: network lost
  Offline --> Connecting: network back / app foreground / push received
  Live --> Suspended: app in background (iOS / Android)
  Suspended --> Connecting: foreground or push
  Reauth --> Unpaired: user removes the box
```

- **Live**: event WebSocket open, heartbeats on time; commands go at once.
- **Degraded**: the WebSocket cannot stay open (a proxy, a captive network); the app polls
  `GET /m/v1/events?since=` (the same envelope as a page of events) every few seconds.
- **Offline**: reads from the store; the outbox accepts what may queue (see [05](05-realtime-and-offline.md)).
- **Suspended**: the OS took the socket; push is the only way in.

## 2.5 How a user intent flows

```mermaid
sequenceDiagram
  autonumber
  participant V as View (Sysop console)
  participant UC as SendGoal (application)
  participant O as Outbox
  participant R as RestClient
  participant B as Box /m/v1
  participant S as Sync (events)
  participant DB as Store
  V->>UC: send("ask claude in api to fix the failing test")
  UC->>DB: insert Message(local, state=pending, client_id=c1)
  UC->>O: enqueue SendGoal(c1)
  V-->>V: shows the message at once (optimistic)
  O->>R: POST /m/v1/sysop/goals  Idempotency-Key: c1
  R->>B: request
  B-->>R: 202 {goal_id: g42, seq: 1031}
  R-->>O: ok
  O->>DB: Message c1 → goal g42, state=queued
  B-->>S: event goal.created (seq 1031, client_id c1)
  S->>DB: upsert Goal g42 (no duplicate: same client_id)
  B-->>S: goal.step / approval.pending / goal.ended ...
  S->>DB: apply in seq order
  DB-->>V: streams update the view
```

The view never waits on the network: it renders from the store, and the store is changed by the sync engine (events)
and by the optimistic insert (which the events later confirm or correct).

## 2.6 The Sysop at the centre, agents around it

The architecture supports the concept, whatever the final screens are:

- The **console** is a projection of `Conversation`, `Goal`, `Step`, `Approval`, `Question` and `Notification` of the
  store (the same records the Studio panel shows). It is the home route.
- An **agent item** is a projection of `Agent` (status, progress, folder, branch, last activity, what waits on it).
  Its badge comes from domain rules (`blocked` → needs you; a pending approval targets it; a question names it).
- **Double tap** opens `AgentDetail`, composed from: the `Agent` record, the last `ScreenText` (redacted, cached), the
  `Step`s of recent goals whose `tab` is this agent, the worktree status, and, on demand, the live terminal.
- **"Explain"** on an agent is a goal with source `app.explain` and the agent's id: the Sysop reads the tab and answers in
  the conversation. It costs a brain turn, so it is a button, not automatic.
- **Direct controls** (approve, cancel, stop, interrupt an agent with `{Esc}`, take over its terminal) never wait for the
  brain.
