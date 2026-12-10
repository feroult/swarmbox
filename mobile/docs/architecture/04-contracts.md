# 4. Contracts: the Mobile API `/m/v1`

The app speaks to one prefix, `/m/v1`, served by the box's web gateway. It is a **façade**: each endpoint maps onto what
the gateway, `swarmbox-tabs`, `swarmbox-sysop` and the worktree code already do; the façade fixes names, shapes, errors
and versioning so the Studio can keep changing its own internal JSON.

## 4.1 Conventions

| Topic | Rule |
|---|---|
| Base | `https://<host>/m/v1` (through Cloudflare Access or a private network); the app stores the base URL per box |
| Auth | `Authorization: Bearer <access token>` on every call and on the WebSocket upgrade (or `Sec-WebSocket-Protocol: swarmbox.v1, bearer.<token>` where a header cannot be set); see [06](06-auth-and-security.md) |
| Transport gate | behind Cloudflare Access: `cf-access-token: <Access OAuth token>` on every call and on the WebSocket upgrade (plan D-m; [06 §6.1a](06-auth-and-security.md)), never in `Authorization`, which is the box's |
| Content | JSON, UTF-8; times RFC 3339 UTC; every response carries `server_time` and `seq` (the journal head when answered) |
| Mutations | `POST`/`PATCH`/`DELETE` with `Idempotency-Key: <client_id>` (UUIDv7); a replay with the same key returns the first result |
| Signed requests | risky commands carry `X-SB-Signature` over method, path, body hash, key and time (see [06](06-auth-and-security.md)) |
| Versioning | the path carries the major (`v1`); additions are minor and never break; `GET /m/v1/meta` lists `capabilities` |
| Unknown fields | the app ignores them; the box ignores unknown request fields only where it says so |

### Errors

```json
{ "error": { "code": "approval_expired", "message": "the approval ended at 14:02:10", "retryable": false,
             "details": { "approval_id": "ap_9", "state": "expired" } },
  "server_time": "2026-11-28T14:02:11Z", "seq": "e7:10452" }
```

| HTTP | Codes (examples) | App behaviour |
|---|---|---|
| 400 | `bad_request`, `bad_body`, `confirm_required` (1.10), `folder_failed` (1.18) | do not retry; show |
| 401 | `token_expired`, `bad_token` | refresh token, retry once |
| 403 | `device_revoked`, `step_up_required`, `scope_denied`, `bad_signature` | revoked → Reauth state; step-up → ask biometric and sign (`bad_code` and `code_needed` were the pairing code's, gone in 1.8) |
| 404 | `no_such_agent`, `no_such_goal` | drop the local record after the next sync |
| 409 | `dialog_open`, `busy_tab`, `approval_expired`, `already_decided`, `idempotency_conflict`, `folder_exists` (1.18) | show the reason; never auto-retry |
| 422 | `slash_refused`, `blocked_action`, `too_large` | show |
| 423 | `sysop_busy_queue_full` | keep in outbox, retry later |
| 429 | `rate_limited` (`Retry-After`) | back off |
| 503 | `sysop_down`, `bus_down`, `no_session` (herdr-core), `voice_unavailable` | degrade (direct controls still work), retry with backoff |

The `swarmbox-tabs` and `swarmbox-sysop` error codes (`docs/design.md` §6, `docs/sysop.md`) pass through unchanged as
`code`, so the app and the docs share one vocabulary.

## 4.2 REST resources

| Method & path | Maps to (today) | Notes |
|---|---|---|
| `GET /meta` | `VERSION`, installed addons, sysop status | `api_version`, `box_version`, `box_id`, `epoch`, `head_seq`, `capabilities: [sysop, voice.box_stt, terminal, push.relay, automations, worktrees, summaries, terminal.size, dialogs, agents.manage, briefing, files, previews, usage, worktrees.detail, worktrees.push, previews.manage, agents.park, worktrees.commit, repos.main, box.settings, terminal.stream, sysop.activity, repos.context, uploads, box.admin]`, `min_app_version`, `sysop` (autonomy; 1.14 adds brain, model, countdown, autoname, autocontext, summaries, brains, models), `ui_language` (1.9) |
| `POST /pair` | new | device public key, no code (1.8: through Access, or from the box's own host) → device record ([06](06-auth-and-security.md)) |
| `POST /auth/challenge`, `POST /auth/token` | new | challenge–response with the device key → short-lived access token |
| `GET /snapshot` | `buildSnapshot` | the stable DTO: `agents`, `folders`, `worktrees`, `sysop` (state, live goal, queue), `pending` (approvals, questions), `automations`, `notes` (names), `head_seq` |
| `GET /events?since=e7:10400&limit=500` | new (journal) | a page of events; same envelope as the stream; `410 gone` with `reset: true` when `since` is older than retention or of another epoch |
| `GET /agents` / `GET /agents/{id}` | snapshot terminals | `GET /agents/{id}` adds `recent_steps`, `worktree`, `pending` |
| `GET /agents/{id}/screen?lines=80` | `swarmbox-tabs screen` | redacted text with `[sel]`, `[bg]`, `[err]` marks; `alt_screen: bool`. While this device holds the tab's size (1.5): the box's own stream of the tab, the text without marks and `styles`, its colours as runs per line (through `swarmbox-tabs redact-styled`, the same secrets filter) |
| `POST /agents` | `POST /api/tabs` | open an agent or shell: `{kind, cwd?, title?, worktree_choice?, resume?}` (`agent-create-request`); 1.18 adds `new_folder: {git_init}`, a folder the box makes first (§4.15) |
| `POST /agents/{id}/send` | `swarmbox-tabs send` | `{mode: run|input, text, queue?}`: the **safe** direct path (lock, dialog and busy checks, slash refused); signed when `mode=input` while `blocked` |
| `PUT /agents/{id}/size`, `DELETE` | the Studio's PTY sizing (`pty-bridge.mjs`) | `{cols, rows}` (1.4, capability `terminal.size`): the app shows the terminal full screen and becomes the PTY's active device; held 60 s, renewed by the next `PUT`, given back by `DELETE`; signed, never step-up |
| `POST /agents/{id}/focus` | `swarmbox-tabs focus` | makes it the active tab (what "the active tab" means for the Sysop) |
| `DELETE /agents/{id}` | `swarmbox-tabs close` | signed + step-up |
| `POST /agents/{id}/explain` | new goal, source `app.explain` | the Sysop reads the tab and answers in the conversation |
| `GET /sysop` | `readSysopSnapshot` | state, live goal, queue, autonomy, health (`ok`, `crashloop`, `no_brain`, `not_logged_in`) |
| `GET /sysop/conversation?before=&limit=` | goal folders + `history.py` | paged goals with steps and summaries |
| `POST /sysop/goals` | `POST /api/sysop/goal` → bus `goal` | `{text, source: app|app.voice, agent_hint?}`; while a goal runs the text **steers** it (as the Studio does) unless `queue: true` |
| `DELETE /sysop/goals/{id}` | `POST /api/sysop/stop {goal_id}` | cancel a queued goal |
| `POST /sysop/stop` | `POST /api/sysop/stop` | interrupt the running turn |
| `POST /sysop/new` | `POST /api/sysop/new` | new conversation |
| `POST /approvals/{id}` | `POST /api/sysop/approve` / `veto` | `{decision: allow|cancel}`; **signed**; `allow` of a `high` risk needs step-up; `409 approval_expired` past the deadline |
| `POST /questions/{id}` | `POST /api/sysop/answer` | `{answer}` or `{option}` |
| `GET /automations`, `PATCH /automations/{id}` | `automations.json`, `POST /api/sysop/automation` | `{state: paused|active}`; `DELETE` cancels |
| `GET /notes`, `DELETE /notes/{name}` | `POST /api/sysop/note` | |
| `GET /worktrees/{id}` / `.../diff` | `/api/worktrees/status`, `/diff` | 1.9 (`worktrees.detail`): the detail and the unified diff, §4.7 |
| `POST /worktrees/{id}/merge` | `/api/worktrees/merge` | 1.7: signed; `{squash?, clean?}`; a conflict is a 200 with `ok: false` and its files |
| `POST /worktrees/{id}/push`, `/sync`, `/remove` | `/api/worktrees/main/action` `push`, `/sync`, `/remove` | 1.9, signed, §4.7; `remove` needs `confirm: true` |
| `POST /voice/audio` | `/voice/audio` of the voice front | WAV 16 kHz mono; `{ok, state, text?}` |
| `GET /devices`, `DELETE /devices/{id}` | new | list and revoke paired devices (revoking another device needs step-up) |
| `PUT /devices/self/push` | new | `{transport, token, public_key_for_payloads, categories, quiet_hours}` |
| `GET /files/stat`, `/files/list`, `/files/read`, `/files/raw` | `/api/files/*` | 1.9 (`files`): read-only, under the home and `/tmp`, with the box's refusals (logins, keys); scope `files.read`, §4.7 |
| `GET /previews` | `/api/previews` | 1.9 (`previews`): the dev servers, shared and detected, §4.7 |
| `GET /usage?period=` | `/api/usage` | 1.9 (`usage`): spend and tokens of a period, §4.7 |
| `POST /previews/{port}/share`, `DELETE /previews/{port}`, `POST /previews/prune` | `/api/previews/<port>`, `/prune` | 1.10 (`previews.manage`), signed, §4.8; `DELETE` of a live port needs `confirm: true` |
| `POST /agents/{id}/close` `{park: true}` | `DELETE /api/tabs/<id>?park=1` | 1.10 (`agents.park`), signed, §4.8; `park` with `drop_pin` is a 400 |
| `PATCH /parked/{pin_id}`, `DELETE /parked/{pin_id}` | `/api/pins/<id>` | 1.10 (`agents.park`), signed, §4.8; rename `{title}`; forget needs `confirm: true` |
| `POST /worktrees/{id}/commit`, `/resolve`, `DELETE /worktrees/{id}/queued-merge` | `/api/worktrees/commit`, `/resolve-conflict`, `/queued-merge` | 1.10 (`worktrees.commit`), signed, §4.8 |
| `POST /repos/{repo}/main`, `/merge-all` | `/api/worktrees/main/action`, `/merge-all` | 1.10 (`repos.main`), signed, §4.8; `undo_merge` and merge all need `confirm: true` |
| `GET /box/settings`, `PATCH /box/settings` | `/api/language`, `/api/worktrees/prefs`, `/api/config` | 1.12 (`box.settings`): the languages, the default agent, the worktree mode, read-only facts; `PATCH` signed, §4.9 |
| `PATCH /sysop/config` | `sysop/config.json` | 1.7 `autonomy`; 1.14 adds `brain`, `model`, `countdown`, `autoname`, `autocontext`, `summaries`, §4.11 |
| `GET /sysop/events`, `/automations`, `POST /sysop/automations/{id}`, `GET /sysop/notes`, `DELETE /sysop/notes/{name}` | `sysop-store.mjs`, `/api/sysop/automation`, `/note` | 1.14 (`sysop.activity`), §4.11; cancel automation and delete note need `confirm: true` |
| `GET /repos/{repo}/context`, `POST /repos/{repo}/context/rewrite` | `/api/sysop/context`, `/rewrite` | 1.14 (`repos.context`), §4.11 |
| `POST /uploads` | `/api/paste-image` | 1.14 (`uploads`), signed, §4.11; returns box path for `POST /agents/{id}/send` `attachments` |
| `GET /jobs`, `GET /jobs/{id}`, `POST /jobs/{id}/cancel`, `POST /box/restart`, `GET /stacks`, `POST /stacks/project`, `/gc`, `GET /packages`, `/search`, `POST /packages/{name}`, `GET /addons`, `POST /addons/{name}`, `GET /models`, `/search`, `POST /models/{id}`, `/add`, `/engine` | `routes-system.mjs`, `routes-box.mjs`, `jobs.mjs` | 1.14 (`box.admin`), scope `box.admin`, step-up always, §4.11; long writes answer 202 `job` |

## 4.3 The event stream

`GET /m/v1/events/ws?since=<seq>` upgrades to a WebSocket (`/m/v1/events/sse?since=` gives the same frames as
Server-Sent Events, with `id: <seq>`, so `Last-Event-ID` resumes). The first frames are either the missed events or a
`reset` telling the app to load `/snapshot`.

### Envelope

```json
{ "v": 1,
  "seq": "e7:10453",
  "ts": "2026-11-28T14:02:11.412Z",
  "type": "approval.pending",
  "subject": { "goal_id": "g42", "agent_id": "t3" },
  "data": { "approval_id": "ap_9", "mode": "approval", "risk": "high", "reasons": ["rm in a shell"],
            "text": "rm -rf build/", "deadline": "2026-11-28T14:03:11Z" },
  "origin": { "source": "sysop", "device_id": null, "client_id": null } }
```

- `seq` = `<epoch>:<n>`; `n` grows by one per event, with no gaps inside an epoch. A gap seen by the app means a lost frame:
  it asks `GET /events?since=` for the hole.
- `epoch` changes when the journal is reset (box recreated, journal deleted); a new epoch means "reset from snapshot".
- `origin.client_id` lets the app match its own optimistic records.

### Control frames (not journaled, no `seq`)

| Frame | Direction | Purpose |
|---|---|---|
| `{"type":"hello","head_seq":..,"epoch":..,"server_time":..,"heartbeat_s":25}` | box → app | first frame |
| `{"type":"reset","reason":"too_old|new_epoch"}` | box → app | load `/snapshot`, then resume from its `head_seq` |
| `{"type":"ping"}` / `{"type":"pong"}` | both | every 25 s (Cloudflare closes idle WebSockets after about 100 s) |
| `{"type":"presence","state":"foreground|background"}` | app → box | the push dispatcher skips devices that are looking ([09](09-push-and-wake.md)) |
| `{"type":"ack","seq":".."}` | app → box | optional: lets the box know what a device has seen (for "unread" across devices and push collapse) |
| `{"type":"agent.pulse","agent_id":..,"kind":..,"label":..}` | box → app | live activity of a tab (1.6; `kind` edit, shell, test, search, think, other; `progress` 0–100, present only when known), throttled, never journalled: the card's live label |

### Event types (v1)

| Type | `data` | Produced from |
|---|---|---|
| `agent.added`, `agent.removed` | Agent DTO / `{agent_id}` | herdr-core terminal list diff |
| `agent.updated` | changed fields of Agent | label, cwd, branch, active tab changes |
| `agent.status` | `{state, progress, message, since}` | OSC 7501 status change (the same moments as `tab.events`) |
| `sysop.state` | `{state, health, queue_len, autonomy}` | sysop snapshot change |
| `goal.created` | Goal DTO (with `client_id`; a timer run's `automation_name`, `automation_run`, `quiet`, 1.15, and `late`, 1.16) | goal accepted on the bus |
| `goal.started`, `goal.ended` | `{goal_id}` / `{goal_id, state, reply, quiet?, error_code?, error_until?}` (`quiet` only on a timer run, 1.15; `error_code` only on a failure with a code, 1.16; `error_until` beside `brain_quota`, 1.17) | sysop goal state |
| `goal.step` | Step DTO | `call` / `call.end` |
| `goal.say` | `{goal_id, text}` | `say` |
| `goal.steer` | `{goal_id, text}` | `steer` |
| `goal.delta` | `{goal_id, block_id, text}` | streamed text of the brain (only while a client is live; **not journaled**, see below) |
| `approval.pending`, `approval.resolved` | Approval DTO / `{approval_id, state, decided_by}` | `approval` events |
| `question.pending`, `question.resolved` | Question DTO / `{question_id, state, answer}` | `question` events |
| `notification` | Notification DTO | `notify`, plus system notifications |
| `automation.changed`, `automation.fired`, `automation.ended` | Automation DTO / run | automations file and runs |
| `note.changed`, `note.deleted` | `{name}` | notes folder |
| `worktree.updated`, `worktree.removed` | Worktree DTO / `{worktree_id}` | worktree hub (1.1) |
| `folder.updated`, `folder.removed` | Folder DTO / `{folder_id}` | the repositories' status and context (1.1) |
| `parked.updated`, `parked.removed` | Parked DTO / `{pin_id}` | the pins (1.1) |
| `box.theme` | `{theme}` | the Studio's or the cockpit's theme family changed (`herdr-web-theme`, 1.12) |
| `box.health` | `{bus, sysop, herdr, voice, disk_low}` | `health` file and supervisors |
| `device.revoked` | `{device_id}` | the device registry |

`goal.delta` (token streaming) is live-only: it is fanned out to connected clients and dropped from the journal, so the
journal stays small; the final text arrives in `goal.say` / `goal.ended`.

## 4.4 Typical exchanges

### Connect and resume

```mermaid
sequenceDiagram
  autonumber
  participant App
  participant GW as Gateway /m/v1
  participant J as Journal
  App->>GW: POST /auth/token (signed challenge)
  GW-->>App: access token (15 min)
  App->>GW: WS /events/ws?since=e7:10400
  GW->>J: read from 10401
  alt within retention, same epoch
    GW-->>App: hello, then events 10401..10452
    GW-->>App: live events 10453...
  else too old or new epoch
    GW-->>App: hello, reset(too_old)
    App->>GW: GET /snapshot
    GW-->>App: snapshot (head_seq e8:12)
    App->>GW: WS /events/ws?since=e8:12
  end
```

### Approve from the console

```mermaid
sequenceDiagram
  autonumber
  participant App
  participant GW as Gateway
  participant SYS as Sysop (MCP server of the goal)
  SYS-->>GW: approval event (risk high, deadline +60 s)
  GW-->>App: approval.pending (seq 10460)
  App->>App: biometric (step-up), sign request
  App->>GW: POST /approvals/ap_9 {allow}  Idempotency-Key, X-SB-Signature
  GW->>GW: verify token, signature, scope, deadline
  GW->>SYS: write the approval (decided_by = device d_2)
  SYS-->>GW: approval resolved, call.end
  GW-->>App: approval.resolved, goal.step
```

## 4.5 Compatibility rules

- The box serves `v1` as long as any paired device reports an app that needs it (`min_app_version` in `/meta` lets the box
  ask for an update rather than break).
- New event types may appear at any time; the app stores them in `event_log` and ignores them in the UI.
- A field is never repurposed; a removed field is first deprecated in `/meta` (`deprecations`).
- The Studio may move to `/m/v1` too over time; until then the two surfaces coexist and are tested against the same
  sysop and herdr fixtures.

## 4.6 What the contract files settled (2026-11-30)

The schemas in [contracts/m-v1](../../../contracts/README.md) are the contract; this chapter is its explanation. Writing them
against what the gateway and the sysop really hold (`buildSnapshot()`, the sysop's state files and events) changed these
points of the prose above and of [03](03-data-model.md):

| Topic | The prose said | The contract says, and why |
|---|---|---|
| Agent kinds | `claude, codex, opencode, antigravity, shell, other` | the box's agent ids: `agy`, not `antigravity` (its `agent.conf`); `other` for one the contract does not name |
| Agent state | includes `unknown` | `idle, working, blocked, done, error` only: a terminal that reported nothing is `idle`. `unknown` is the **app's** word for a value it does not know (03 §3.3), never sent |
| Agent ids | `t3` | `t` and a **base-36** number: herdr-core's addresses are `t3`, `t1k` (seen on a real box, 2026-11-30) |
| Agent fields | `label` (`index:name`), `status_message` | `index` (the tab's position, which the box does not store but computes) and `title` (the `swarmbox.title` label, else the terminal title); `message` is OSC 7501 `msg`; added `program`, `blocked_kind`, `worktree`, `context`, `pin_id` for screens 04 and 05 |
| Paths | absolute | `cwd` and `path` with the box user's home as `~`: what the screens show, and the home path does not leave the box |
| Agent updates | `agent.updated` carries the changed fields | the whole Agent: small, and applying it needs no merge rules |
| Folder | `path`, `git`, `branch` | plus the repository's facts of screen 05: `uncommitted`, `ahead`, `behind`, `upstream` and the sysop's `context` (`ready` with `written_at`, `writing`, `stuck`, `failed`). No colour: the Studio's accent is the group's position, so the order of `folders` carries it |
| Parked sessions | not in the snapshot | `parked`: the session records (pins) with no live tab, for screen 05's PARKED and wake |
| Sysop state | `state, health, queue_len, autonomy` | the sysop's own states, with the Studio's `allow?` named `approval` and `sending` named `countdown`; `up`, `bus` and `sentence` added; no `health` (box health is its own event, `box.health`, in a later minor). The snapshot carries the last 15 goals |
| Goal states and sources | `waiting`; sources `app, app.voice, app.explain, panel, voice, cli, schedule, trigger` | `waiting` covers the sysop's `waiting_approval`; sources as the sysop records them (`web, panel, cockpit, voice, cli, agent, schedule, trigger`) plus the app's, and `other` |
| Steps | `risk` and an `outcome` of seven values | `label` (the action in words, as the Studio shows it) and `state` `running, ok, failed`: what the sysop records per action today. Risk belongs to the approval |
| Approval | `mode: countdown|approval`, states `pending, allowed, cancelled, expired` | the same, mapped from the sysop's `approve`/`veto` and `waiting, approved, allowed, vetoed, denied, timed_out, stopped`; plus `action`, the kind of action held (`run`, `input`, `close_tab`, …) |
| Question | `options` | none (answer in words) or two to four, as the sysop allows |
| Meta | no box name | `name` (SWARMBOX_NAME), which every screen shows; `capabilities` is a closed list |
| Event types | the whole v1 list of 4.3 | the first wave's: `agent.*`, `sysop.state`, `goal.created, started, step, say, ended`, `approval.*`, `question.*`. The others of 4.3 (`notification`, `automation.*`, `note.*`, `worktree.updated`, `box.health`, `device.revoked`, `goal.steer`, `goal.delta`) and the snapshot's `automations` and `notes` arrive as minor additions with the waves that use them |

## 4.7 1.9: files, previews, usage, worktree detail, the box's language (2026-12-05)

Reads for the app's file viewer, previews, usage and worktree screens, modelled on what the Studio already serves
(`file-preview.mjs`, `previews-gallery.mjs`, `/api/usage`, `routes-worktrees.mjs`), but phone-shaped: every list is capped,
every long text says when it was cut, and nothing carries a secret or the home's absolute path. Each part has its own
capability in `/meta`, so the app hides what a box does not serve. The schemas are the contract; this is what they mean.

| Endpoint | Schema | Capability, scope | What it gives |
|---|---|---|---|
| `GET /files/stat?path=&cwd=` | `file-stat` | `files`, `files.read` | what a path points at: kind, category, MIME, size, mtime, the resolved path, and the `line`, `end_line`, `col` of a `:12`, `:12:3` or `#L12-L30` suffix |
| `GET /files/list?path=` | `file-list` | `files`, `files.read` | a folder: folders first, then by name; at most 500 entries, `truncated`, `omitted`, `omitted_at_least` |
| `GET /files/read?path=&max=` | `file-text` | `files`, `files.read` | a text file's first `max` bytes (256 KiB by default, 2 MiB at most): `text`, `truncated`, `encoding` (`utf-8`) |
| `GET /files/raw?path=` | (bytes) | `files`, `files.read` | the file itself, for images, media and downloads (below) |
| `GET /previews` | `preview-list` | `previews`, `read` | the dev servers: shared with `swarmbox-preview` or only detected; state (`up`, `listening`, `down`), latency, public and local URLs; at most 100 |
| `GET /usage?period=24h\|7d\|30d\|all` | `usage-report` | `usage`, `read` | the period's totals and the previous span's, the cost breakdown, cache hit and saving, a series per hour, day or week split by agent, and rows per agent, model and worktree (50 each) |
| `GET /worktrees/{id}` | `worktree-detail` | `worktrees.detail`, `read` | branch and base, ahead and behind, uncommitted, mergeability (`can_merge`, `merge_block`, `conflict_files`, `landed`), commits (50), diffstat and files (100), and the main checkout with its push job |
| `GET /worktrees/{id}/diff?file=` | `diff` | `worktrees.detail`, `read` | the unified diff against the base, of one file or all, at most 256 KiB, `truncated` |
| `POST /worktrees/{id}/push` | answers `push-job` | `worktrees.push`, `agents.manage`, signed | starts the push of the repository's main checkout (the branch the worktree merges into), as the Studio's Push now; the worktree's own branch is never pushed |
| `POST /worktrees/{id}/sync` | `worktree-sync-request` → `worktree-sync-result` | `worktrees.detail`, `agents.manage`, signed | merge the base in, or `rebase: true`; a conflict is aborted and answered as a 200 with `ok: false` and its files, like merge |
| `POST /worktrees/{id}/remove` | `worktree-remove-request` → `ack` | `worktrees.detail`, `agents.manage`, signed | delete the worktree and its branch; `confirm: true` is required, `force: true` loses uncommitted and unmerged work |

- **Files.** The four reads use the Studio's own checks (`resolveAndStat`, `allowedRoots`, `isRestrictedPath`): only under
  the box user's home and `/tmp`, symlinks resolved before the check, and never the agents' logins, SSH and GPG keys or the
  box's env file. Paths travel with the home as `~` (`~/shop-api/README.md`; `/tmp/...` stays absolute) and go back to the
  box as they came. `cwd` (stat only) resolves a relative path against an agent's folder. The refusals are errors of
  §4.1: `400 missing_path`, `not_a_directory`, `not_a_file`; `403 outside_root`, `restricted_path`, `permission_denied`;
  `404 not_found`; `422 not_text` (read of a file whose first 4 KiB hold a NUL byte); `422 too_large` (raw).
- **Raw.** The body is the file's bytes, with `Content-Type` from the box's MIME map (`application/octet-stream` when
  unknown), `Content-Length`, `X-Content-Type-Options: nosniff`, `Cache-Control: no-store` and
  `Content-Security-Policy: sandbox; default-src 'none'`, so an HTML or SVG file never runs as a page of the box's origin.
  `Range` is honoured (`206`, for video and audio). A file over **20 MiB** is `422 too_large`. Folders and FIFOs are
  `400 not_a_file`.
- **Previews.** Each server is probed when asked (at most 1.5 s each), so the app refetches instead of caching. A detected
  port has no public URL until someone shares it; the local URLs are the box's own (`127.0.0.1`), shown and copied, never
  opened by the app. The agents' and the box's own servers are never listed.
- **Usage.** Money is US dollars at the list prices of `prices_as_of`; tokens of a model with no price count in
  `unpriced_tokens`. `previous` is the span of the same length just before (null for `all`). The series is hourly for
  `24h`, daily for `7d` and `30d`, and for `all` daily up to 92 days of records, then weekly from Monday (UTC); empty
  buckets are left out. A box without `swarmbox-usage` answers `503 unavailable`.
- **Worktree detail.** `{id}` is a `worktree_id` of the snapshot, or of a worktree a live tab or a parked session uses.
  The push job rides in `main.push` while it runs and after (until a newer commit makes it stale): polling the detail is
  how the app follows a push, with its phase (`hook`, `send`), the last 4 KiB of output and, when refused, the reason.
  Push is refused with `409 push_running`, `dirty_base`, `detached_head` or `no_remote`; sync with `409 dirty_worktree`,
  `operation_in_progress` or `base_missing`; remove without `force` with `409 dirty_worktree`, `unmerged_commits` or
  `base_missing`. Merge, push, sync and remove are signed (§ Signed commands of `contracts/README.md`), never step-up; the
  journal carries what follows (`worktree.updated`, `worktree.removed`, `folder.updated`).
- **The box's language.** `meta.ui_language` (`auto`, `en-US`, `pt-BR`) is the Studio's Settings > Language choice. The
  app uses it as the default of its own "System" choice: `auto` means the phone's language. It is absent from a box
  before 1.9.
- **Unchanged.** `agent.pulse` (1.6) was already in `frame.schema.json`; the control frames table above now names it.

## 4.8 1.10: the writes the app was missing, part 1: previews, park, worktrees and the main checkout (2026-12-05)

Writes the Studio already makes and `/m/v1` did not, so the app no longer falls back to "ask the sysop" for them. Each
mirrors a Studio route (`previews-gallery.mjs`, `routes-tabs.mjs` pins and close, `routes-worktrees.mjs`) and runs the
same code there; each part has its capability in `/meta`. All are signed commands (§ Signed commands of
`contracts/README.md`) with scope `agents.manage`, never step-up, and audited by the box.

| Endpoint | Schema | Capability | What it does |
|---|---|---|---|
| `POST /previews/{port}/share` | → `preview-share-result` | `previews.manage` | shares a detected port with `swarmbox-preview`: its name and its public and local URLs |
| `DELETE /previews/{port}` | `preview-remove-request` → `preview-remove-result` | `previews.manage` | stops sharing it (the server keeps running); a port that still answers needs `confirm: true` |
| `POST /previews/prune` | → `preview-remove-result` | `previews.manage` | stops sharing every port nothing listens on; no confirm |
| `POST /agents/{id}/close` | `agent-close-request` → `ack` | `agents.park` for `park` | `park: true` keeps the session as a parked one, with its worktree, to wake later; `drop_pin` (1.7) forgets it; both is a 400 |
| `PATCH /parked/{pin_id}` | `parked-rename-request` → `ack` | `agents.park` | renames a parked session (1 to 60 characters, cleaned as a tab's rename) |
| `DELETE /parked/{pin_id}` | `parked-forget-request` → `ack` | `agents.park` | forgets it: it can no longer be woken with its conversation; `confirm: true` |
| `POST /worktrees/{id}/commit` | `worktree-commit-request` → `worktree-agent-result` | `worktrees.commit` | the worktree's own agent commits (the Studio's commit prompt); `then_merge: {squash?, clean?}` queues a merge for when it has |
| `POST /worktrees/{id}/resolve` | (`{}`) → `worktree-agent-result` | `worktrees.commit` | the worktree's own agent merges its base in and resolves the conflict (the Studio's resolve-conflict prompt) |
| `DELETE /worktrees/{id}/queued-merge` | → `worktree-agent-result` | `worktrees.commit` | cancels the merge queued after a commit; idempotent (`queued: false` either way) |
| `POST /repos/{repo}/main` | `repo-main-request` → `ack`, or `push-job` for `push` | `repos.main` | `commit`, `verify`, `verify_and_push`, `push`, `fix_push`, `undo_merge` on the main checkout; `undo_merge` needs `confirm: true` |
| `POST /repos/{repo}/merge-all` | `merge-all-request` → `merge-all-result` | `repos.main` | merges every worktree that can be, one after the other, stopping at the first failure: `merged`, `queued`, `refused` with a reason each; `confirm: true` |

- **Confirms the box enforces.** A destructive write without `confirm: true` is refused with `400 confirm_required`, so an
  old or buggy client cannot skip the person's confirm: forgetting a parked session, `undo_merge`, merge all, and
  stopping the share of a port that still answers (`details.state`: `up` or `listening`). Writes that lose nothing take
  no confirm: sharing (undone by stopping it), stopping the share of a down port and prune (it can be shared again),
  renaming (renamed back), park (woken), commit and resolve (the agent's own work), cancelling a queued merge. The app
  shows an Undo instead where one exists.
- **The agent's writes.** Commit and resolve type the Studio's prompt into the worktree's live agent tab, so the agent
  does the work and the journal follows it (`agent.updated`, `worktree.updated`); with no agent there, `409
  no_worktree_agent` (open one first). `commit` and `fix_push` on main need the agent on main (`409 no_main_agent`).
  `goal_id` is null: no sysop goal is made.
- **Repositories.** `{repo}` is the repository's `folder_id` (`snapshot.folders`, a worktree's `folder_id`); an unknown one
  is `404 no_such_repo`. `push` answers the 1.9 `push-job`, followed through `GET /worktrees/{id}`'s `main.push`.
- **Errors** reuse the 1.9 codes: `dirty_worktree`, `operation_in_progress`, `push_running`, `dirty_base`, `no_remote`,
  plus `no_main_agent`, `no_worktree_agent`, `no_failed_push`, `nothing_to_commit`, `nothing_to_resolve`,
  `nothing_to_undo`, all 409; `confirm_required`, `bad_port` and `preview_refused` (`swarmbox-preview` would not share
  it, such as the box's own web port) are 400; `no_such_pin`, `no_such_repo` and `not_shared` are 404. (1.9's worktree
  remove keeps answering `400 bad_body` without its confirm.)

## 4.9 1.12: this box's settings (2026-12-06)

The settings of the Studio's Settings that matter on a phone, as one read and one write (capability `box.settings`).
Administration (jobs, stacks, packages, addons, local models) is 1.14's (§4.11), not this. 1.12 also carries the box's theme
(`meta.theme`, a `box.theme` event).

| Endpoint | Schema | What it does |
|---|---|---|
| `GET /box/settings` | → `box-settings` | the agents' language and the Studio's (`auto`, `en-US`, `pt-BR`), the default agent and the installed ones, the worktree mode (`ask`, `new`, `same`), and the facts: version, commit, image, voice model, counts of packages, local models and addons (each `null` when the box cannot tell) |
| `PATCH /box/settings` | `box-settings-request` → `box-settings` | changes what it sends (at least one field): signed, scope `agents.manage`, no step-up, audited |

- **The same files as the Studio.** The languages are `language.json` (`agent-language.mjs`), the worktree mode is
  `worktree-prefs.json` (`ask`, `auto` as `new`, `off` as `same`), so the Studio and the app always agree.
- **The default agent** is the box's own choice (`default_agent` in `session-prefs.json`): it wins over the host's
  `AGENT` until changed again, and needs no restart. It must be installed: else `400 unknown_agent`.
- **Errors:** `400 bad_body` (empty, an unknown field or value), `400 unknown_agent`.
- **The box's theme** (`meta.theme`, `box.theme`): the family the Studio and the cockpit show (`herdr-web-theme`:
  `catppuccin`, `purple-glow`, `tokyo-night`, `nord`, `rose-pine`), absent before 1.12. It is read-only on the app: the
  family is the box's people's choice, and the app's "Same as the box" shows it in the phone's own dark or light mode
  (each family has both on the app; the Studio's are dark). A change journals one `box.theme` with the new family.

## 4.10 1.13: the terminal, live (2026-12-06)

The tab's terminal as its PTY paints it, for the full-screen terminal (capability `terminal.stream`; 07-terminal §7.2).
The polled `GET /agents/{id}/screen` stays: the Lens's preview reads it, and the app falls back to it on a box without
the capability or while the socket is down.

| Endpoint | Schema | What it does |
|---|---|---|
| `WS /agents/{id}/terminal/ws` | text frames → `terminal-frame`; binary frames: the output | `hello {agent_id, heartbeat_s}`, then for each hold of this device `replay {cols, rows, alt_screen?}` and the bytes that repaint the history and the screen, then the live bytes; `size {cols, rows}` when the PTY takes another size; `ping`/`pong` both ways |

- **One stream, not two.** The bytes are those of the stream `PUT /agents/{id}/size` opens and holds for this device: the
  socket attaches nothing of its own, so it never sizes the PTY, and it is quiet while the device holds nothing. Each
  new hold (the first `PUT`, or one after the hold lapsed) starts with a `replay`: the app starts a fresh terminal of
  that size. The replay is the box's own picture of the tab (`@xterm/headless`): the scrollback it keeps (200 lines)
  and the screen in colour, then the cursor.
- **Raw, kept in memory.** Like the Studio's terminal, the bytes are not through the secrets filter of `/screen`; the
  token needs `terminal.read`, and the app never writes them to its cache.
- **Nothing typed goes on it.** Keys and lines stay `POST /agents/{id}/send` (signed, step-up into a blocked agent).
- **Closes:** `4401` the token ended, `4403` the device was unpaired, `4404` the tab closed, `4408` the phone fell silent
  or reads too slowly (more than 1 MiB unsent): open it again, which brings a new replay. Refusals before it opens are
  the REST routes' (`401`, `403 scope_denied`, `404 no_such_agent`).

## 4.11 1.14: sysop settings, activity, context, uploads and box administration (2026-12-06)

The second half of the write audit: sysop settings beyond autonomy, sysop activity (events, automations, notes),
repository context read and rewrite, file/image uploads for `send`, and box administration (jobs, restart, stacks,
packages, addons, local models). Each mirrors the Studio's own route in `routes-system.mjs` and `routes-box.mjs` and
shares its code path; each group ships behind its own capability in `/meta`.

### Sysop settings, activity, context and uploads

| Endpoint | Schema | Capability, scope | What it does |
|---|---|---|---|
| `PATCH /sysop/config` | `sysop-config-request` → `ack` | `sysop`, `goal`, signed | updates any subset of `autonomy`, `brain`, `model`, `countdown` (whole seconds, 0–30), `autoname`, `autocontext`, `summaries` (`auto`, `on`, `off`). `meta.sysop` reports them plus the `brains` and `models` the box offers |
| `GET /sysop/events?repo=&since=` | `sysop-event-list` | `sysop.activity`, `read` | background sysop events (`autoname`, `autocontext`, `notify`, `automation`, `other`), capped at 200 |
| `GET /sysop/automations` | `automation-list` | `sysop.activity`, `read` | active, paused and recently ended (6 h) schedules and triggers, capped at 50 |
| `POST /sysop/automations/{id}` | `automation-action-request` → `ack` | `sysop.activity`, `goal`, signed | `pause`, `resume`, or `cancel` (destructive: requires `confirm: true`) |
| `GET /sysop/notes` | `sysop-note-list` | `sysop.activity`, `read` | persistent sysop notes with previews, sorted by name, capped at 100 |
| `DELETE /sysop/notes/{name}` | `sysop-note-delete-request` → `ack` | `sysop.activity`, `goal`, signed | deletes a note; destructive: requires `confirm: true` |
| `GET /repos/{repo}/context` | `repo-context` | `repos.context`, `read` | the repository's orientation digest: `text` (capped at 256 KiB), `state`, `written_at`, `age_sec`, `base_commit`, `error` |
| `POST /repos/{repo}/context/rewrite` | (`{}`) → `ack` (202) | `repos.context`, `goal`, signed | regenerates the repository's digest in the background |
| `POST /uploads` | (bytes) → `upload-result` | `uploads`, `terminal.write`, signed | uploads an image or file (raw bytes, `Content-Type`, optional `X-SB-Filename`, 10 MiB cap); returns a box `path` ready to pass in `POST /agents/{id}/send` `attachments` (run mode only, 1–5 paths; `text` may be empty when `attachments` is set) |

- **The sysop's settings are the Studio's** (`SWARMBOX_SYSOP_*`, `swarmbox_sysop/config.py`). The app picks `brain` and
  `model` from `meta.sysop.brains` and `models`; a command template the Studio set reads as `brain: custom`, which the
  app shows and never sends (`400 bad_body`). `meta.sysop.countdown` is what the box holds (0–60 s, maybe a fraction);
  the app sets whole seconds 0–30.

### Box administration (`capability: box.admin`, `scope: box.admin`, step-up always)

The `box.admin` scope is granted at pairing (the owner takes it from one device on the box) and **every** `box.admin` call requires a signed
request with `step_up=1`. Long writes return `202 Accepted` with a `job` (`job.schema.json`), which carries `phases`
and a `log_tail` (capped at 8 KiB) so the app can follow it in a dismissible progress sheet.

| Endpoint | Schema | What it does |
|---|---|---|
| `GET /jobs` | `job-list` | running and recent box administration jobs (running first, capped at 50) |
| `GET /jobs/{id}` | `job` | one job with its phases, progress line and `log_tail` |
| `POST /jobs/{id}/cancel` | `job-cancel-request` → `job` | cancels a cancellable running job; requires `confirm: true` |
| `POST /box/restart` | `box-restart-request` → `job` (202) | restarts the container through the host warden; requires `confirm: true`; answers 202 before the restart runs |
| `GET /stacks` | `stack-list` | Nix/devenv state, store usage, `reclaimable_bytes`, known projects (`trusted`, `built`, `orphan`) and any running stack job |
| `POST /stacks/project` | `stack-project-request` → `job` (202) | `{path, action: trust|build}` on a project from `GET /stacks` |
| `POST /stacks/gc` | `stack-gc-request` → `job` (202) | Nix store garbage collection; requires `confirm: true` |
| `GET /packages` | `package-list` | installed box-wide nixpkgs packages and any running package job |
| `GET /packages/search?q=` | `package-search-result` | searches the nixpkgs package index (capped at 50 hits) |
| `POST /packages/{name}` | `package-action-request` → `job` (202) | `{action: add|remove}`; `remove` requires `confirm: true` |
| `GET /addons` | `addon-list` | available addons with install state, version, `can_remove`, `can_update` and `restarts_service` |
| `POST /addons/{name}` | `addon-action-request` → `job` (202) | `{action: enable|disable}` |
| `GET /models` | `model-list` | local models catalogue, GPU headroom (`gpu_free_mb`, `gpu_total_mb`), active/loaded model and any running model job |
| `POST /models/{id}` | `model-action-request` → `job` (202) or `ack` | `{action: load|unload|default|remove}`; `remove` requires `confirm: true` |
| `GET /models/search?q=` | `model-search-result` | searches Hugging Face GGUF repositories with size and `fits` headroom check |
| `POST /models/add` | `model-add-request` → `job` (202) | adds and downloads a `.gguf` model by `ref` (optional `name`) |
| `POST /models/engine` | `model-engine-request` → `job` (202) or `ack` | `{action: update|reset, backend?, version?}`; `reset` requires `confirm: true` |

- **Confirms the box enforces.** Every destructive 1.14 write refuses a missing or false `confirm` with `400 confirm_required`:
  cancelling an automation, deleting a sysop note, cancelling a job, restarting the box, `stacks/gc`, removing a package,
  removing a local model, and resetting an inference engine.
- **Errors.** `400 confirm_required`, `bad_body`, `bad_search`, `bad_packages`, `bad_model_ref`, `bad_model_name`,
  `bad_model_search`, `bad_engine_backend`, `bad_engine_version`, `empty_upload`, `bad_filename`; `403 scope_denied`,
  `step_up_required`; `404 no_such_automation`, `no_such_note`, `no_such_repo`, `no_context`, `job_lost`, `unknown_project`,
  `unknown_addon`, `unknown_model`; `409 job_busy` (`details.job` carries the running job), `job_not_cancellable`,
  `orphan_project`, `addon_remove_refused`, `models_not_installed`, `model_in_use`, `box_no_warden`, `box_busy`,
  `automation_failed`; `413 too_large`; `415 unsupported_media_type`; `502 packages_search_failed`, `model_search_failed`.

## 4.12 1.15: a timer run says which run it is (2026-12-07)

A goal a schedule or a trigger started (`source` `schedule` or `trigger`, `automation_id` set) is the sysop's own run, not
someone's words. Its `text` is the frame and prompt the sysop wrote (`[automation a2 (every 10 min, run 4 …)]` then the
prompt), which the app should not draw as the user's message. 1.15 adds what an app needs to draw it as a run, with no new
endpoint or capability:

| Field | On | What it is |
|---|---|---|
| `automation_name` | Goal | the schedule's or trigger's short name (the sysop's `name`, else the first words of its prompt), at most 80 characters |
| `automation_run` | Goal | which run of the automation this goal is, from 1 |
| `quiet` | Goal, `goal.ended` | the run ended with nothing new (`done(quiet: true)`): its `reply` is one short line for the record, not a message for the user; `false` until it ends |

- **Only on a timer run.** The three fields are optional and never `null`: a goal without an `automation_id` has none of
  them (the schema refuses it), and a goal a box wrote before it knew them simply lacks what it lacks (an old run has
  `automation_id` but maybe no name or number). `goal.ended` carries `quiet` only for a timer run.
- **An older app** ignores them (a field it does not know is ignored, §4.5) and keeps drawing the goal as before.
- Examples: `event/29-goal.created-schedule-run.json`, `event/30-goal.ended-quiet-run.json`; refused:
  `event/invalid/a-typed-goal-with-a-run-number.json`, `a-quiet-goal-ended-that-is-null.json`.

## 4.13 1.16: a failed goal says why in the app's words, and a late run says it is late (2026-12-07)

A failed goal's `reply` is the box's own sentence, in English (`lost: the sysop restarted while this goal was in flight …`):
the app cannot word it in the person's language. 1.16 adds a code beside it, and the mark of a timer run that ran late,
with no new endpoint or capability:

| Field | On | What it is |
|---|---|---|
| `error_code` | Goal, `goal.ended` | why a failed goal failed: `lost` (the sysop restarted while it was in flight), `queue_full`, `service_stopped`, `disk_full`, `internal`, `brain_login` (the sysop's model is not logged in), `brain_quota` (its model is out of quota) |
| `late` | Goal | a timer run whose time passed while the sysop was down, run once when it came back |

- **Optional and never `null`.** `error_code` is only on a `failed` goal whose failure has a code (the schema refuses it on
  any other state); a failure without one (the brain's own words) has none, and its `reply` is what to show. `late` is
  only on a timer run, like the 1.15 fields.
- **An older app** ignores both and keeps showing `reply`.
- Examples: `event/31-goal.ended-lost.json`, `event/32-goal.created-late-run.json`; refused:
  `event/invalid/a-done-goal-with-an-error-code.json`, `a-typed-goal-that-is-late.json`.

## 4.14 1.17: every failure of the sysop has its code, and automations have names (2026-12-07)

The Studio's sysop (the `sb/sysop-gold` work) words each failure once, in the box language, and names its schedules. The app
needs the same data ([sysop-gold-gap.md](../sysop-gold-gap.md)); 1.17 adds it, with no new endpoint or capability:

| Field | On | What it is |
|---|---|---|
| `error_code` | Goal, `goal.ended` | adds `brain_overloaded`, `brain_timeout` (out of time), `brain_exit` (the model stopped), `brain_error` (another failure of the model) and `incomplete` (the turn ended without its final reply: it did not finish) |
| `error_until` | Goal, `goal.ended` | when the model has quota again, only beside `brain_quota` |
| `name`, `about` | automation (`GET /sysop/automations`) | its short name, and what it does in one plain line of the box language |
| `paused_by` | automation | who paused it: `user`, `sysop`, `phone`, or `brain` (out of quota or logged out: it resumes by itself); only on a paused one |
| `max_runs`, `failed_runs` | automation | its run limit, and how many runs failed for a reason of the box (they do not count toward the limit) |
| `restore` | `POST /sysop/automations/{id}` | undoes a cancel within 10 minutes (the Studio's Undo); 409 `automation_failed` after that |

- **Optional and never `null`**, as the 1.15 and 1.16 fields. An older app reads an unknown `error_code` as unknown and
  shows `reply`, and ignores the automation fields.
- Examples: `event/33-goal.ended-quota-until.json`, `event/34-goal.ended-incomplete.json`, `automation-list/named.json`,
  `automation-action-request/restore.json`; refused: `event/invalid/an-until-without-quota.json`,
  `automation-list/invalid/paused-by-on-an-active-one.json`.

## 4.15 1.18: a new session in a new folder (2026-12-10)

The Studio's New agent can start an agent in a folder that does not exist yet (New folder…, a name typed in its search, or a
path that is not there). 1.18 gives the app the same, on the endpoint it already uses, so the folder and the session come in one
signed command: a retried or lost request never leaves a folder without its session, nor a session without its folder.

| Field | On | What it is |
|---|---|---|
| `new_folder: {git_init}` | `POST /agents` (`agent-create-request`) | `cwd` does not exist yet: the box makes it, with the folders missing on its way, runs `git init` in it when `git_init` is true (the box user's own default branch, no commit), then opens the tab there |
| `agents.new_folder` | `/meta` capabilities | the box takes `new_folder`; the app offers New folder only then |

- **All or nothing** (`new-folder.mjs`, shared with the Studio's `POST /api/dirs`). A `cwd` that is already there is refused
  with `409 folder_exists` and left alone: a typo never starts an agent in someone else's project. A folder that cannot be made
  is `400` or `403 folder_failed`; a `git init` that fails is `500 git_init_failed`, and the folder it made is removed. A tab
  that then fails to open takes the folder away too.
- **It needs `cwd`, and refuses `worktree_choice`**: a new folder has no commits to branch a worktree from (the schema says
  both).
- **`agent-create-request` is new as a file**: `POST /agents` (1.7) had no schema; it now has one, with the 1.7 fields as the
  box already took them.
- **An older box** has no `agents.new_folder`, and would refuse the field (`400 bad_body`, it takes only the fields it knows):
  the app never sends it there.
- Examples: `agent-create-request/claude-in-a-new-repository.json`, `shell-in-a-new-plain-folder.json`,
  `meta/box-1.18-with-new-folder.json`; refused: `agent-create-request/invalid/new-folder-without-cwd.json`,
  `new-folder-in-a-worktree.json`, `git-init-as-text.json`, `new-folder-without-git-init.json`.
