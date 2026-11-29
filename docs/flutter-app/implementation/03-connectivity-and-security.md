# 03 · Connectivity, authentication and security

## The starting point

The Web Studio listens on `127.0.0.1:<WEB_PORT>` of the host and has **no login of its own**. Remote access is Cloudflare Access (e-mail
one-time code) in front of a tunnel (`docs/cloudflare.md`). Whoever passes that login gets a shell with `sudo` in the box
(`docs/design.md`, section 12). A phone app therefore holds, in practice, the keys of the box: it must be treated like an SSH client.

## How a native app gets through Cloudflare Access

| Option | How | Verdict |
|---|---|---|
| A. Per-device **service token** | Access policy gets a "Service Auth" rule; the app sends `CF-Access-Client-Id` / `CF-Access-Client-Secret` on every request and socket | **Chosen.** Revocable per device in the dashboard, no cookie dance, works for sockets. Needs a pairing command (below) |
| B. Browser login, capture `CF_Authorization` | `flutter_web_auth_2` opens the Access login; the app reads the JWT from the redirect (Access's `cdn-cgi/access/cli`-style flow) | **Fallback.** No box change, but the session expires with `--session`, the flow is fragile on iOS, and the app must re-login |
| C. In-app WebView login, read cookies | `webview_flutter` cookie manager | Rejected: an embedded login page is a phishing pattern and reviewers dislike it |
| D. Private network (Tailscale / WireGuard) to the host | the app talks to the host's port through the VPN | Supported as "advanced": the user brings the VPN; the app adds nothing but a host field. Still needs a login of its own on the box (architecture track) before it is safe |

> Recommendation of 2026-11-29 ([connectivity study](../connectivity/README.md#for-the-app-layer-1)): **one** service token per box,
> created by `remote setup --mobile`, with per-device identity and revocation done by the device key of
> [architecture/06](../architecture/06-auth-and-security.md). A token per device needs the Cloudflare API token at every pairing.

### Pairing (needs the architecture track)

Proposed box side: `swarmbox remote pair [--name phone]` (on the host, where the Cloudflare credentials already live) creates a service
token scoped to this box's Access application, adds it to the policy, and prints a QR code containing:

```json
{"v":1,"host":"swarmbox.example.com","box":"swarmbox","id":"<client id>","secret":"<client secret>","expires":"2027-11-28"}
```

The app scans it (`mobile_scanner`), stores the secret in secure storage, calls `GET /api/health`, and shows the box. `swarmbox remote
unpair phone` revokes it. The QR is shown once, in the host terminal, never written to disk.

## Credential storage

- `flutter_secure_storage`: iOS Keychain with `KeychainAccessibility.first_unlock_this_device` (no iCloud sync, no restore to another
  device); Android `EncryptedSharedPreferences` / Keystore-backed storage, with `allowBackup="false"` and data-extraction rules excluding it.
- Secrets never go to drift, preferences, logs, crash reports or the clipboard.
- Unpair or "Forget box" wipes the secret, the cache and the notification state of that box.

## App lock

- `local_auth` with biometrics or the device passcode, required at cold start and after N minutes in the background (default 5,
  configurable, "always" allowed).
- **Step-up**: allowing a held sysop action, typing in a terminal, merging or removing a worktree, and closing a tab ask again if the last
  unlock is older than 60 s. Reading never does.
- The app switcher shows a blurred cover (`FLAG_SECURE` on Android also blocks screenshots of the terminal screen; a setting can relax it
  for the conversation screens).

## Transport

- HTTPS and WSS only for a remote box; plain HTTP is accepted only for `127.0.0.1` / an emulator during development (dev flavor).
- Android: `network_security_config.xml` disallows cleartext in prod. iOS: ATS on, no exceptions in prod.
- Every socket and request carries the Access headers through one dio interceptor and one socket factory, so no code path can forget them.
- No `Origin` header is sent (the server accepts its absence and refuses a foreign one).
- 401 / 403 / an Access login HTML page instead of JSON → state `needsLogin`, never a retry storm.

## What the app sends into the box

Only what the user did: a goal, an allow, a cancel, an answer, stop, new, automation pause/resume/cancel, note delete, and keystrokes in an
opened terminal. Text from a notification action (for example "Allow") is accepted only after the step-up unlock. A deep link can
**open** a screen but can never trigger an action.

## Threat model (summary)

| Threat | Mitigation |
|---|---|
| Lost or stolen phone | app lock, device-bound Keychain item, per-device token revocable with `unpair` or the Zero Trust dashboard |
| Shoulder surfing / screenshots of a terminal | `FLAG_SECURE` on terminal screens, blurred app switcher |
| Malicious deep link or notification payload | links only navigate; payloads are ids, never commands; content fetched from the box after unlock |
| Text from a pane rendered in the app (prompt injection into the UI) | sysop replies and terminal text are rendered as text/markdown without HTML, links need a confirmation, no auto-open |
| Secrets in logs | one redaction function (token-like strings, `CF-Access-*`, cookies) applied in the log sink and in crash reports, unit-tested |
| A compromised dependency | small dependency list (01), lockfile committed, `dart pub outdated` and OSV scan in CI (07) |
| An older or newer box | `api` version check, tolerant reader, `incompatible` state with an explanation |

## Offline and background behaviour

- Offline: the cached conversation and the last agent list are readable, clearly marked "last seen at …"; every action is disabled
  (no queued goals: a goal typed offline might run hours later in a different context).
- Background: sockets close after the OS allows (iOS: seconds); state is refreshed on resume. Notifications while closed are the push
  path of [04](04-terminal-voice-notifications.md).
