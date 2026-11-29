# 08 · Roadmap, estimates and risks

Estimates are in **engineer-weeks** for one experienced Flutter engineer (an agent-assisted pace is faster but the review time is the same).
Ranges include tests, accessibility and review; they exclude the UX and architecture tracks' own work, listed as dependencies. Totals:
about **20–28 engineer-weeks** to a store release (phase 3), plus phase 4.

## Phase 0 · Foundations and spikes (2–3 weeks)

| Work | Estimate |
|---|---|
| Workspace, flavors, lints, CI `analyze` + `test`, FVM pin, dependency pins and licence check | 3–4 d |
| `swarmbox_protocol` from captured fixtures; tolerant reader; unit tests | 2–3 d |
| Terminal spike (04): `xterm` vs WebView with recorded agent sessions, decision record | 3–4 d |
| Cloudflare Access spike (03): service-token headers on dio and `dart:io` sockets through a real tunnel; browser-login fallback | 2 d |
| Token generator from the box themes; `swarmbox_ui` skeleton; Widgetbook | 2 d |

**Exit:** both spikes decided and written down; CI green; an empty app themed from the box palettes.
**Needs:** fixture JSON Schema or capture permission (architecture), first screen list (UX).

## Phase 1 · Sysop-first MVP, internal (6–8 weeks)

| Work | Estimate |
|---|---|
| Connection layer: state machine, backoff, resume, replay merge, diagnostics screen | 1.5 w |
| Pairing (manual host + service token; QR once `remote pair` exists), secure storage, app lock, step-up | 1 w |
| Sysop conversation: goals, step log, approval card with countdown, questions, stop / new, cached history (drift) | 2 w |
| Agents: list/rail with live states, double tap → agent detail (viewer-mode terminal), sysop steps for that tab | 1.5 w |
| Voice: hold-to-talk, states, permissions, audio session | 0.5 w |
| Local notifications while connected; Android optional watcher service | 0.5–1 w |
| `FakeBoxServer`, widget tests and goldens for all of the above, a11y pass | spread, included |

**Exit:** the owner uses it daily against a real box for two weeks; no crash in the log; budgets of 06 met on two reference devices.
**Needs:** `api` version in `/api/health`; gesture map and screens (UX).

## Phase 2 · Control beyond the sysop (5–7 weeks)

| Work | Estimate |
|---|---|
| Owner mode in the terminal: claim, key bar, hardware keyboard, selection/copy/paste confirm | 1.5–2 w |
| Tabs: open agent/shell in a folder or new worktree, rename, close (with step-up) | 1 w |
| Worktrees: status, diff viewer, merge / remove with confirmation | 1.5 w |
| Automations and notes: list, pause/resume/cancel, delete | 0.5 w |
| Box screen: health, addons, system section, theme follow / override | 0.5 w |
| Multi-box support (switcher, per-box notifications) | 0.5–1 w |

**Exit:** everything the mobile web version does is possible in the app; contract tests cover every endpoint used.

## Phase 3 · Release (4–6 weeks)

| Work | Estimate |
|---|---|
| Self-hosted push: UnifiedPush/ntfy on Android; iOS path chosen with the architecture track | 1.5–2.5 w |
| Integration tests with patrol on emulators; device smoke matrix | 1 w |
| fastlane, signing, TestFlight / Play internal, demo mode for store review, store listings (en, pt-BR) | 1–1.5 w |
| Security review of the app (threat model of 03 re-checked, redaction, storage, deep links), fixes | 0.5–1 w |

**Exit:** public beta on TestFlight and Play closed testing, then production with staged rollout; APK on GitHub Releases.

## Phase 4 · Polish and reach (ongoing, 3–5 weeks)

iOS Live Activity / Android ongoing notification for a running goal; home-screen widgets (agents waiting for you); tablet layouts
(sysop + agent side by side); share-sheet "send to sysop" (a link or text becomes a goal draft, never sent without a tap); F-Droid build;
Wear OS / watchOS approvals only if phase 3 data shows approvals dominate usage.

## Risk register

| # | Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|---|
| R1 | The Dart terminal renders some agent UIs wrongly or slowly | medium | high | phase-0 spike with real recordings; `TerminalSurface` interface; WebView fallback; upstream patches |
| R2 | Cloudflare Access with a native client: service tokens need a box-side pairing command that does not exist yet | high (it does not exist) | high | architecture dependency raised now; browser-login fallback for phase 1; manual token entry for the owner |
| R3 | Push on iOS without a third-party relay is not possible (APNs) | certain | medium | phases 1–2 work without push; offer ntfy-based or self-run relay as an opt-in; be explicit in the UI |
| R4 | Phone resizing the shared PTY disrupts the desktop session | high if ignored | high | viewer mode by default, explicit claim (04); a widget test asserts no `resize` with `claim` is sent in viewer mode |
| R5 | Protocol drift: the Web Studio changes a message the app parses | medium | medium | contract tests in the same repo and PR; tolerant reader; `api` version |
| R6 | Store review rejects a "remote shell" app or asks for a login it can test | medium | medium | demo mode with scripted fake box; clear description; no code download or execution on the device |
| R7 | A lost phone becomes a root shell in the box | low | very high | app lock + step-up, device-bound secrets, per-device revocation, short default session length documented |
| R8 | Double-tap interaction feels laggy (300 ms single-tap delay) or is not discoverable | high | medium | instant `onTapDown` feedback, visible "Open" affordance, long-press menu; UX track validates with users |
| R9 | Package abandonment (terminal, secure storage, notifications) | medium | medium | wrappers in our own packages; quarterly dependency review; forks inside the repo if needed |
| R10 | Golden test flakiness across Flutter upgrades and fonts | medium | low | alchemist CI goldens on Linux only, bundled fonts, goldens updated in a dedicated PR per Flutter upgrade |
| R11 | Scope creep: the app duplicates the Web Studio feature by feature | medium | medium | sysop-first phases; parity only in phase 2 and only for what the phone makes sense for |
| R12 | Only one maintainer knows Flutter | medium | medium | the conventions here, generated code committed, Widgetbook as living documentation |

## Decisions to take before phase 0

1. Monorepo `mobile/` folder (recommended) or a separate repository.
2. Bundle id prefix and the developer accounts (Apple Developer Program, Play Console) owner.
3. Whether iOS push is in scope for the first public release (R3).
4. Riverpod (recommended) or Bloc, if the maintainers have a strong preference.
