# SwarmBox native app: architecture (concept)

Status: **concept and proposal**, written on 2026-11-28 against commit `2c9be7a`. Nothing here is built. The mobile web
version of the Web Studio stays; this is what a complete native Flutter app would look like and what the box would need
for it. UX and prototypes, and the technology choices of the implementation (packages, build, CI), are separate tracks;
this folder is the **architecture** only: the parts, how they talk, the data and the contracts, and the decisions.

## The idea in one picture

The **Sysop** is the centre of the app. You talk to it (text or voice), it answers, asks, and asks for approval; the
**agents** (the tabs of the box that run Claude Code, Codex, OpenCode, Antigravity, or a shell) are items around it, and a
double tap on one opens its detail: status, folder and branch, what the Sysop did with it, the last screen, and the live
terminal. When you are away, the box keeps working, and events of the box **wake the Sysop**, which decides whether you
must be told; a push notification reaches the phone and you can answer from it.

```mermaid
flowchart LR
  subgraph Phone["Phone: Flutter app"]
    UI["Sysop console<br/>(centre)"]
    AG["Agent items<br/>double tap → detail"]
    TERM["Embedded terminal"]
    MIC["Voice"]
    DB[("Local store<br/>cache + outbox")]
    KEY["Device key<br/>(Secure Enclave / Keystore)"]
  end

  subgraph Edge["Transport"]
    CF["Cloudflare Access<br/>(or LAN / tailnet)"]
    RELAY["Push relay<br/>(E2E-encrypted, content-free)"]
    APNS["APNs / FCM"]
  end

  subgraph Box["The box"]
    GW["Web gateway (Node)<br/>+ Mobile API /m/v1"]
    J[("Event journal<br/>seq, resumable")]
    BUS(["Bus (unix socket)<br/>goal · tab.events · box.events · sysop.events"])
    SYS["Sysop service<br/>+ brain"]
    HC["herdr-core<br/>(agent tabs)"]
    VOICE["Voice service<br/>(whisper.cpp)"]
    PUSH["Push dispatcher"]
  end

  UI & AG & TERM & MIC --> DB
  UI -- "REST commands" --> CF
  DB -- "WS events (resume from seq)" --> CF
  TERM -- "WS PTY (binary)" --> CF
  CF --> GW
  GW --> J
  GW <--> BUS
  BUS <--> SYS
  SYS --> HC
  GW --> HC
  GW --> VOICE
  J --> PUSH --> RELAY --> APNS --> Phone
```

## Reading order

| # | Document | What it answers |
|---|---|---|
| 1 | [01-context.md](01-context.md) | What exists in the box today that the app builds on, the constraints, and the principles |
| 2 | [02-app-layers-and-modules.md](02-app-layers-and-modules.md) | The layers and feature modules of the Flutter app, the dependency rule, the per-box scope, the connection state machine |
| 3 | [03-data-model.md](03-data-model.md) | The entities (Box, Device, Agent, Goal, Step, Approval, Question, Notification, Automation, Note, Event), ER diagram, the local store |
| 4 | [04-contracts.md](04-contracts.md) | The Mobile API `/m/v1`: REST commands, the event stream and its envelope, the event types, errors, idempotency, versioning |
| 5 | [05-realtime-and-offline.md](05-realtime-and-offline.md) | Snapshot + journal + resume, what works offline, the outbox and its rules, app lifecycle (foreground, background, killed) |
| 6 | [06-auth-and-security.md](06-auth-and-security.md) | Two layers (transport gate + device key), pairing by QR, tokens, signed and step-up actions, threat model, revocation |
| 7 | [07-terminal.md](07-terminal.md) | The embedded agent terminal: reuse of `/ws/pty`, peek vs take over, the screen-text mode, input through the safe path |
| 8 | [08-voice.md](08-voice.md) | Voice in and out: on-device vs box Whisper, push-to-talk, hands-free, steering, speech of the Sysop's replies |
| 9 | [09-push-and-wake.md](09-push-and-wake.md) | Box events that wake the Sysop, the notification policy, the push relay, answering from a notification |
| 10 | [10-box-changes.md](10-box-changes.md) | Everything that must change on the box side, by component, with phases |
| 11 | [11-decisions.md](11-decisions.md) | The decisions with pros and cons (ADR style) and the open questions |

## The decisions in short

| # | Decision | Chosen |
|---|---|---|
| D1 | What the app talks to | A **dedicated, versioned façade `/m/v1`** in the gateway; never the Studio's internal JSON, never the bus |
| D2 | Where the façade runs | **Inside the existing Node gateway** (shares the herdr-core connection and the PTY rooms), native and inert until a phone is paired ([plan](../plan.md) D-k; the study had a `mobile` addon) |
| D3 | Transport | **REST for commands**, **one WebSocket for events** (SSE-compatible envelope), **one WebSocket per open terminal** |
| D4 | Real time and resume | **Event journal with a sequence number** on the box; the app resumes from its last `seq`, or resets from a snapshot |
| D5 | Authentication | **Two layers**: a transport gate (Cloudflare Access service token, or a private network) **and** a per-device key paired by QR; step-up (biometric + signature) for risky actions |
| D6 | Push | **Content-free or end-to-end encrypted** push through a small relay; pluggable (`relay`, `ntfy`, own Firebase); opt-in |
| D7 | Offline | **Read cache + command outbox**; goals and notes may queue, approvals and terminal input never do |
| D8 | Terminal | **Reuse the gateway's PTY bridge**, attach passive ("peek") by default so the phone never resizes your desktop; take over on demand |
| D9 | Voice | **Hybrid**: on-device speech-to-text by default, the box's Whisper when asked; on-device speech of replies |
| D10 | Role of the Sysop | **Sysop-first, not Sysop-only**: talking goes through the Sysop; approve, stop and the terminal are direct, so the app still works when the brain is down |

Details, alternatives and the reasons are in [11-decisions.md](11-decisions.md).

## Boundaries with the other tracks

- **UX and prototypes** decide screens, gestures and wording. This track assumes only what the request states: the
  Sysop console as the home, agents as items, double tap opens an agent's detail, voice at hand.
- **Technology and implementation** decides packages (state management, terminal widget, database, HTTP/WS client),
  build, flavours and CI. Where this folder names a library it is a candidate that shows the shape is possible, not a
  choice.
- **This track** fixes the contracts between the app and the box, the layering of the app, the data model, the security
  model and the changes on the box. Those are what the other two can rely on.
