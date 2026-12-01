# SwarmBox native app (Flutter): concept study

Status: **concept only** (2026-11-28, against commit `2c9be7a`). Nothing here is built and nothing in the box changes. The mobile
web version of the Web Studio stays; this study is what a complete native Flutter app would be, next to it.

**What to build next: [plan.md](plan.md)**, the plan of record, wave by wave, with the decisions still open and the box changes
each wave needs.

Update (2026-11-30): the study moved to `mobile/docs/` and the first code exists: the app's skeleton in `mobile/app/` and
`mobile/packages/`, a hello screen in the Studio's theme ([implementation/09-skeleton.md](implementation/09-skeleton.md)).

Update (2026-11-29): a review of remote access ([connectivity/](connectivity/README.md)) and a plan to build the full app with an
agent swarm ([swarm-plan.md](swarm-plan.md)) were added. The plan recommends how to settle each disagreement below.

The common idea: **the sysop is the centre of the app**. You talk to it by voice or text, it acts through the tabs, and you steer,
approve or stop it. The agents and the shells are items around that conversation; a **tap** opens one to understand what is happening, a
**press and hold** points the sysop at it.

## The study

| Part | Start here | In short |
|---|---|---|
| Design | [design/index.html](design/index.html) | Ten screens as one story, pixel-perfect, in the Studio's Catppuccin theme (Mocha and Latte), with the colour, type and spacing spec. |
| UX | [ux/README.md](ux/README.md) | The experience behind the screens: principles, navigation and gestures, flows, supervision, states, notifications, open questions. |
| Architecture | [architecture/README.md](architecture/README.md) | The parts and how they talk: app layers, data model, the Mobile API contracts, real time and offline, security and pairing, terminal, voice, push, the box-side changes, the decisions. |
| Implementation | [implementation/README.md](implementation/README.md) | How to build it: the Flutter stack, project structure, connectivity and security, terminal, voice and notifications, design system, quality, delivery, roadmap. |
| Connectivity | [connectivity/README.md](connectivity/README.md) | Reaching the box without a domain: Tailscale, ngrok and Cloudflare weighed, the `workers.dev` route (Access + Worker + Workers VPC) and [its spike](connectivity/workers-vpc-spike.md), a simpler `remote setup`, one service token per box. |
| Swarm plan | [swarm-plan.md](swarm-plan.md) | How to build it with parallel agents: the disagreements settled, the owner's decisions, the contracts frozen first, workstreams and waves. |

### Design ([design/](design/))

Open `design/index.html` in a browser, from the disk or from the Web Studio's file preview (it needs no network: the fonts are
embedded). Read left to right: 01 Connect, 02 Voice, 03 The sysop asks, 04 Sysop (home, an action held for approval), 05 Sessions,
06 Agent Lens, 07 Blocked agent, 08 Notifications, 09 Activity, 10 Settings. MOCHA / LATTE on top switches the theme; a tap on an
agent jumps to the Lens, a long press (or a right click) points at it. `?only=lens,lock` shows a few screens, `#lock` jumps to one.

It uses the Studio's own data model and words: the sysop's tab titles, repo groups with the repository context, commits to push
and worktrees, shells, parked sessions, the states `working 83%`, `blocked`, `done`, `idle`, and the agents' pixel sprites. It is
deliberately minimal: one surface level, hairlines only where they separate, colour only for state and risk.

### UX ([ux/](ux/))

Home is the conversation with the sysop, with the agents' tiles above it and Speak as the strongest control. One decision block
serves an approval and a question of the sysop: the question in words, the exact text, one line of why, two buttons. An agent's
own permission dialog is answered by you in its Lens, never by the sysop. The lock screen carries the live goal, approvals (Cancel
works locked) and agents that wait.

### Architecture ([architecture/](architecture/))

The app talks to a dedicated, versioned **Mobile API `/m/v1`** served by the existing Node gateway (native, inert until a phone is paired: [plan.md](plan.md) D-k): REST
for commands, one WebSocket for events with an **event journal and sequence numbers** for resume, and one WebSocket per open
terminal. Security has two layers (a transport gate such as Cloudflare Access, plus a per-device key paired by QR) and step-up for
risky actions. Push goes through a content-free or end-to-end-encrypted relay, and box events can wake the sysop. The design is
**sysop-first, not sysop-only**: approve, stop and the terminal work directly, so the app still works when the brain is down.

### Implementation ([implementation/](implementation/))

Flutter stable and Dart 3, with Riverpod 3, go_router, freezed, dio, drift and flutter_secure_storage. The terminal is the Dart
`xterm` renderer (a spike first, xterm.js in a WebView as the fallback). Voice uses `record` to the box's Whisper. Local
notifications while connected, then an optional self-hosted push (ntfy / UnifiedPush), with no Firebase and no telemetry by
default. A `swarmbox_ui` package derives its tokens from the box's themes. Tests from unit to golden, integration and contract
tests against a real Web Studio; GitHub Actions and fastlane; a phased roadmap with a risk register.

## Where the parts disagree (to settle before building)

They were written in parallel. These points differ. The last column is the recommendation of 2026-11-29; the owner decides:

| Topic | Architecture | Implementation | Design and UX assume | Recommended ([swarm-plan.md](swarm-plan.md)) |
|---|---|---|---|---|
| What the app talks to | a new façade `/m/v1` with an event journal | the existing Web Studio endpoints (`/ws/events`, `/api/sysop/*`), plus small additions | either; it needs an explicit goal target, the sysop's reading of an agent, and user input to an agent's dialog (ux §10) | the `/m/v1` façade |
| Speech to text | on-device by default, the box's Whisper on request | the box's Whisper (on-device not chosen: parity and privacy) | the words show live while you speak (screen 02), which needs on-device or streaming recognition | hybrid: on-device by default, Whisper on request |
| Push when the app is closed | an E2E-encrypted relay to APNs/FCM (relay, ntfy or own Firebase, pluggable) | local notifications first, then optional ntfy / UnifiedPush, never Firebase | approvals on the lock screen with Cancel without unlocking, and a Live Activity for the running goal | the E2E relay; APNs, and FCM only (no other Firebase) on Android; UnifiedPush as the alternative |
| Pairing | a QR from the box and a per-device key | `swarmbox remote pair` with a per-device Cloudflare service token | a pairing code next to `swarmbox url` (screen 01; the command is a proposal) | QR + device key; one service token per box |

## Files

```
mobile/docs/
├── README.md                this index
├── design/
│   ├── index.html           the ten screens and the spec
│   ├── design.css           tokens (Mocha, Latte) and components
│   └── fonts.css            JetBrains Mono (OFL), embedded: the Studio's file preview cannot fetch fonts
├── ux/
│   └── README.md
├── architecture/
│   ├── README.md
│   └── 01-context.md … 11-decisions.md
├── implementation/
│   ├── README.md
│   └── 01-stack.md … 08-roadmap.md
├── connectivity/
│   ├── README.md            remote access without a domain
│   └── workers-vpc-spike.md the test that decides the workers.dev route
└── swarm-plan.md            building it with parallel agents
```
