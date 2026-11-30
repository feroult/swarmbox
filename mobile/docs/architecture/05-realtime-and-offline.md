# 5. Real time and offline

## 5.1 The model: snapshot + journal + resume

```mermaid
flowchart LR
  subgraph Box
    SRC["sources<br/>herdr-core status · sysop events ·<br/>automations · notes · worktrees · health"]
    NORM["normalizer<br/>(diff → typed events)"]
    J[("journal<br/>&lt;state&gt;/mobile/journal/<br/>seq per epoch")]
    SNAP["snapshot builder<br/>(stable DTO)"]
    FAN["fan-out<br/>WS / SSE clients"]
    PD["push dispatcher"]
  end
  subgraph App
    SE["sync engine"]
    ST[("store")]
  end
  SRC --> NORM --> J --> FAN --> SE --> ST
  J --> PD
  SNAP -. "on reset" .-> SE
```

- **Journal.** Append-only segment files (`journal-<epoch>-<n>.jsonl`), one JSON envelope per line, `seq` dense within
  an epoch. Retention by age and size (proposal: 7 days or 32 MiB, like the sysop audit cap). Written by the gateway, the
  one process that already watches every source (it reads the sysop files with inotify and herdr-core over `hc connect`).
- **Normalizer.** Turns today's "full snapshot on change" into typed deltas by diffing the previous and the new state
  (the gateway already hashes the snapshot to skip identical broadcasts). Sysop events are mapped one to one.
- **Snapshot.** The stable DTO; carries `head_seq`, so "load snapshot, then stream from `head_seq`" never loses an
  event (the snapshot is built and its `head_seq` read under one lock of the journal writer).
- **Why a journal and not the bus.** The bus deliberately keeps no state and replays nothing ([design.md](../../../box/docs/design.md) §6);
  the journal is the durable, ordered, per-box history the phone needs. The bus can still *feed* the journal
  (`box.events`, [10](10-box-changes.md)).

## 5.2 The sync engine on the phone

```mermaid
flowchart TB
  START([connect]) --> H{hello: same epoch<br/>and last_seq within retention?}
  H -- yes --> REPLAY[apply missed events in order]
  H -- no --> RESET[GET /snapshot → replace store in one transaction]
  RESET --> STREAM
  REPLAY --> STREAM[apply live events]
  STREAM --> GAP{seq = last+1?}
  GAP -- yes --> APPLY[apply in a transaction<br/>update last_seq]
  APPLY --> STREAM
  GAP -- "no (hole)" --> FILL[GET /events?since=last]
  FILL --> STREAM
```

Rules:

- Events are applied **in one database transaction per batch**, and `last_seq` is written in the same transaction:
  a crash never leaves the store ahead of or behind its cursor.
- Applying is idempotent: a record whose `rev` is ≥ the event's `seq` ignores it.
- A reset replaces the box's tables but keeps the outbox and local-only records (drafts).

## 5.3 What works offline

| Capability | Offline | Why |
|---|---|---|
| Read the conversation, goals, steps, summaries | yes (cache) | from the store |
| See agents and their last state | yes, marked "last seen 14:02" | state can be stale; the UI says when |
| See an agent's last screen | yes, the redacted text | never the raw PTY |
| Write a goal | **queued** | outbox; on reconnect, if it is older than 10 minutes, the app asks "send anyway?" because the box moved on |
| Write / delete a note | queued | harmless and idempotent |
| Pause / resume / cancel an automation | queued, with `not_after` = 10 min | the box rejects stale ones |
| Approve / cancel an action | **never queued** | an approval lives 60 s on the box and is a decision about *now* |
| Answer a question | queued only until its `deadline` | the box rejects late answers with `409` |
| Stop the Sysop | not queued | stopping later would hit another goal |
| Terminal input | **never** | keystrokes out of time are dangerous |
| Voice | captured and transcribed on the device, then queued as a goal | box Whisper needs the box |

## 5.4 The outbox

```mermaid
stateDiagram-v2
  [*] --> Queued: user intent
  Queued --> Sending: connected
  Sending --> Accepted: 2xx (or same Idempotency-Key replayed)
  Sending --> Queued: network error / 5xx / 423 (backoff)
  Sending --> Rejected: 4xx (not 401)
  Sending --> Queued: 401 → refresh token
  Queued --> NeedsConfirm: older than its freshness limit
  NeedsConfirm --> Queued: user confirms
  NeedsConfirm --> Dropped: user discards
  Queued --> Expired: past not_after
  Accepted --> [*]
  Rejected --> [*]
  Expired --> [*]
  Dropped --> [*]
```

- **Order.** Commands of one box are sent in order, one at a time (goals must arrive in the order you said them).
- **Idempotency.** `Idempotency-Key = client_id`; the box keeps the results of the last 24 h of keys
  (`<state>/mobile/idempotency.jsonl`), so a command whose answer was lost is not run twice when retried.
- **Visibility.** Every queued command is visible in the UI (a clock on the message) and can be cancelled before it is sent.

## 5.5 App lifecycle

| App state | Event WS | What keeps it current |
|---|---|---|
| Foreground, box in front | open, heartbeats every 25 s | the stream |
| Foreground, other boxes | closed | `GET /meta` (head_seq) on focus; push |
| Background (iOS) | closed by the OS within seconds | push; a silent push may let the app fetch `/events` for a few seconds (best effort: iOS throttles them) |
| Background (Android) | closed by default | push (high priority for approvals/questions); optional "stay live" foreground service with a persistent notification for people who watch a long run |
| Killed | — | push only; on open: resume from `last_seq` |

Wake-ups are always "**resume from the journal**", never "trust the push payload as state". A push says *something
happened* (and, encrypted, what to show); the store is updated only from the journal, so a lost or reordered push never
corrupts it.

## 5.6 Latency and size budgets (targets, to measure)

| Path | Target |
|---|---|
| Agent status change → item colour on a live phone | < 500 ms over Cloudflare |
| Approval pending → push on a locked phone | < 5 s (APNs/FCM high priority) |
| Resume after 1 h asleep (typical box) | < 1 s, < 200 events |
| Snapshot | < 64 KiB compressed for 20 agents |
| Event WS idle cost | one ping every 25 s |
