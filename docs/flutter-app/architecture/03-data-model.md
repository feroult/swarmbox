# 3. Data model

The same model is used on the wire (`/m/v1` DTOs) and in the local store, with the store adding sync columns. Names on
the wire are `snake_case`; ids are strings.

## 3.1 Entities

```mermaid
erDiagram
  BOX ||--o{ DEVICE : "paired with"
  BOX ||--o{ AGENT : runs
  BOX ||--o{ FOLDER : has
  FOLDER ||--o{ AGENT : "cwd of"
  FOLDER ||--o{ WORKTREE : "has (repo)"
  AGENT |o--o| WORKTREE : "runs in"
  BOX ||--o{ CONVERSATION : keeps
  CONVERSATION ||--o{ GOAL : contains
  GOAL ||--o{ STEP : "made of"
  STEP |o--o| APPROVAL : "may wait on"
  GOAL ||--o{ QUESTION : asks
  GOAL ||--o{ NOTIFICATION : emits
  STEP }o--o| AGENT : targets
  AUTOMATION ||--o{ GOAL : fires
  AUTOMATION }o--o| AGENT : "watches (trigger)"
  BOX ||--o{ NOTE : remembers
  BOX ||--o{ BOX_EVENT : journals
  DEVICE ||--o{ COMMAND : sends
  AGENT ||--o| SCREEN_TEXT : "last seen"

  BOX { string box_id PK "random, set at first enable"
        string name "SWARMBOX_NAME"
        string version
        string epoch "journal epoch"
        int head_seq }
  DEVICE { string device_id PK
           string name
           string public_key "P-256"
           string push_transport
           string push_token "encrypted at rest"
           string scopes
           datetime paired_at
           datetime last_seen
           bool revoked }
  AGENT { string agent_id PK "terminal address t3, never reused"
          string label "index:name"
          string kind "claude|codex|opencode|antigravity|shell|other"
          string state "idle|working|blocked|error|done|unknown"
          int progress
          string status_message
          string cwd
          string folder_id FK
          string branch
          bool is_active "active tab"
          datetime state_since }
  FOLDER { string folder_id PK "hash of path"
           string path
           bool git
           string branch }
  WORKTREE { string worktree_id PK
             string branch
             string path
             string status "clean|dirty|ahead|conflict|merged"
             bool pending }
  CONVERSATION { string conversation_id PK
                 datetime started_at }
  GOAL { string goal_id PK
         string client_id "idempotency"
         string text
         string source "app|app.voice|app.explain|panel|voice|cli|schedule|trigger"
         string device_id
         string state "queued|running|waiting|done|failed|stopped"
         string summary "done text"
         datetime created_at
         datetime ended_at }
  STEP { string step_id PK
         string goal_id FK
         string fn "run|input|read_tab|tab|worktree|wait|say|..."
         json args "small, redacted"
         string agent_id FK
         string risk "low|medium|high|blocked"
         string outcome "sent|vetoed|refused|approved|blocked|ok|error"
         string summary }
  APPROVAL { string approval_id PK
             string goal_id FK
             string step_id FK
             string mode "countdown|approval"
             string risk
             json reasons
             string text "the whole action"
             string agent_id
             datetime deadline
             string state "pending|allowed|cancelled|expired"
             string decided_by "device_id or panel" }
  QUESTION { string question_id PK
             string goal_id FK
             string text
             json options
             datetime deadline
             string state "pending|answered|expired"
             string answer }
  NOTIFICATION { string notification_id PK
                 string goal_id FK
                 string level "info|warn|urgent"
                 string text
                 string category "approval|question|notify|digest|health"
                 bool read }
  AUTOMATION { string automation_id PK
               string kind "schedule|trigger"
               string spec "cron, every, at, or condition"
               string prompt
               string state "active|paused|ended"
               datetime expires
               int runs }
  NOTE { string name PK
         string text
         datetime updated_at }
  BOX_EVENT { string seq PK "epoch:n"
              string type
              json data
              datetime ts }
  COMMAND { string client_id PK
            string kind
            json payload
            string state "queued|sending|accepted|rejected|expired"
            datetime created_at
            datetime not_after }
  SCREEN_TEXT { string agent_id PK
                text text "redacted, marked"
                int cols
                datetime captured_at }
```

## 3.2 Where each entity comes from on the box

| Entity | Source today | New on the box |
|---|---|---|
| Box | `VERSION`, `SWARMBOX_NAME` | `box_id` and journal `epoch` in `<state>/mobile/box.json` |
| Device | — | `<state>/mobile/devices.json`, mode 0600 |
| Agent | herdr-core terminals (`hc.listSnapshot`), OSC 7501 status, `detectTerminalAgent`, `readActiveTab` | stable DTO mapping; `state_since` kept by the journal |
| Folder, Worktree | `enrichTerminalsWithRepo`, worktree hub (`pendingWorktreesFor`, `buildRepoStatusesSnapshot`) | DTO mapping |
| Conversation, Goal, Step | sysop goal folders, `events.jsonl` (per goal and audit), `history.py` | `client_id` and `device_id` carried in the goal envelope |
| Approval | sysop `approval` events + the approval file | `approval_id` stable, `decided_by` recorded |
| Question | sysop `question` events | — |
| Notification | sysop `notify` events | `category`, and system notifications (approval, question, health) |
| Automation, Note | `<state>/sysop/automations.json`, `<state>/sysop/notes/` | events when they change |
| BoxEvent | — | the journal ([05](05-realtime-and-offline.md)) |
| ScreenText | `swarmbox-tabs screen` (secrets filter) | served by `/m/v1/agents/{id}/screen` |

## 3.3 Identity and versioning rules

- **Agent id = herdr-core terminal address** (`t3`). It is never reused while the daemon lives; after a box restart a new
  daemon numbers again, so the app keys agents by `(box_id, epoch, agent_id)` and drops agents of an old epoch on reset.
- **Every record carries `rev`** = the `seq` of the last event that changed it. Applying an event older than `rev` is a
  no-op, which makes replay idempotent.
- **Client ids** (`client_id`, UUIDv7 so they sort by time) are created on the phone for every command and kept by the
  box on the resulting record, so the optimistic local record and the server one merge.
- **Unknown enum values** are kept as `unknown` with the raw string, never a crash: the box may add a state (say a new
  OSC 7501 state) before the app knows it.

## 3.4 The local store

One SQLite database per box (candidate: a typed SQLite layer; the choice is the technology track's). Tables mirror the
entities, plus:

| Table | Purpose |
|---|---|
| `sync_state` | `epoch`, `last_seq`, `last_snapshot_at`, `api_version` |
| `outbox` | the `COMMAND` rows |
| `event_log` | the last N events (debug and "what happened while I was away" view), pruned by count |
| `screen_text` | last redacted screen per agent (never raw PTY bytes) |

Retention on the phone: conversations of the last 7 days, events 2 000 rows, screens for live agents only. The store is
encrypted at rest with a key from the platform keystore (it holds goal texts and screen text, which can be sensitive).

## 3.5 Derived state (domain rules, not stored)

- `Agent.needs_you` = `state == blocked` or a pending `Approval`/`Question` names it.
- `Goal.is_live` = state in `queued|running|waiting`.
- `Approval.is_actionable` = `state == pending` and `now < deadline - clock_skew_margin` (the box's clock is the reference:
  every response carries `server_time`, the app keeps the offset).
- `Box.attention` = count of `needs_you` agents + pending approvals + pending questions; drives badges and the app icon count.
