# MCP servers

Every agent of the box (Claude Code, Codex, OpenCode, Antigravity, Grok, GitHub Copilot, and any agent addon with an `agent/mcp.sh`) gets the same MCP
servers, configured once: in **Settings > MCP** of the Web Studio, with `swarmbox-mcp` in a terminal of the box, or with
`swarmbox mcp ...` on the host. Remote servers, API keys and OAuth are handled by the box, so no agent has to log in to a server
and no secret is written into an agent's configuration.

## What a server is

A folder with a `config.json`, at two levels merged field by field (the user's field wins):

| Level | Path | Who writes it |
|---|---|---|
| image | `/etc/swarmbox/mcp/<name>/config.json` (`container/mcp/`) | the image: `chrome-devtools` |
| user | `<workspace>/.config/swarmbox/mcp/<name>/config.json` | Settings > MCP, `swarmbox-mcp add/edit`, or by hand |

Names are lowercase letters, digits, `-` and `_`, at most 48 (an agent prefixes its tools with the name: `mcp__<name>__<tool>`).

```jsonc
// a server that runs in the box (stdio)
{"command": "my-mcp", "args": ["--flag"], "env": {"API_KEY": "${secret:API_KEY}"}, "lazy": true}
// a remote server with an API key
{"url": "https://api.githubcopilot.com/mcp/", "headers": {"Authorization": "Bearer ${secret:GITHUB_TOKEN}"}}
// a remote server with OAuth
{"url": "https://mcp.linear.app/mcp", "auth": {"type": "oauth"}, "agents": ["claude", "codex"]}
```

| Field | Meaning |
|---|---|
| `command`, `args`, `env` | a stdio server: the program and its environment |
| `lazy` | stdio: start it at its first tool call (`swarmbox-mcp-lazy`, design.md) |
| `browserUrlArgs` | stdio: the args to use when the host sets `BROWSER_URL` (`${BROWSER_URL}` is replaced), or in the shared browser mode, where the box's own Chromium is the URL and `swarmbox-browser mcp` runs the server ([browser.md](browser.md)) |
| `url`, `transport` | a remote server: Streamable HTTP (`http`, the default) or the legacy HTTP+SSE transport (`sse`) |
| `headers` | remote: headers sent with every request |
| `auth` | remote: `{"type": "oauth", "scopes": [...], "clientId": "...", "clientSecret": "${secret:...}"}` (all but `type` optional) |
| `agents` | the agent ids that get it (absent: every agent) |
| `enabled` | `false` switches it off (the way to turn off a server of the image) |
| `title`, `description`, `docs`, `catalog` | for people: shown in Settings > MCP |

A value of `env` or `headers` (and `auth.clientId`, `auth.clientSecret`) may hold `${secret:KEY}`: the box puts the secret in at the moment
the server starts. Secrets live in `<workspace>/.local/share/swarmbox/mcp/secrets/<name>.json` (0600, folder 0700); `swarmbox-mcp list`
says which are set, never their values.

## How the agents get them

```
config.json (image + user) ──► swarmbox-mcp generate ──► mcp-servers.json            (servers for every agent)
          secrets, tokens                                 mcp-agents/<agent>.json     (+ the servers scoped to that agent)
                                                                   │
                         swarmbox-addon prepare [--mcp] ──► agent/mcp.sh of each agent, in the agent's own format
                                                             claude: ~/.claude/mcp-servers.json (--mcp-config)
                                                             codex: a managed block of ~/.codex/config.toml
                                                             opencode: /tmp/swarmbox/opencode.json, .mcp.servers (OPENCODE_CONFIG)
                                                             agy: SwarmBox's own folder under ~/.gemini/config/, which agy loads
                                                             grok: a plugin of SwarmBox in ~/.grok/plugins/swarmbox, enabled in config.toml
                                                             copilot: a plugin of SwarmBox in ~/.copilot/swarmbox-plugin, given by its function
```

* `serve` runs `swarmbox-mcp generate` and `swarmbox-addon prepare` at every start (step 7). Every change made through the Web Studio
  or `swarmbox-mcp` runs `swarmbox-mcp sync` (generate, then `swarmbox-addon prepare --mcp`, only the agents' `agent/mcp.sh`): a new
  agent session gets it at once. A session already running keeps the servers it started with (no agent reloads its MCP list): restart it.
* A stdio server with no secret goes to the agents as it is (no extra process). A remote server, or one with secrets, goes as
  `{"command": "swarmbox-mcp", "args": ["run", "<name>"]}`: the launcher reads the secrets and tokens when it starts, so the agents'
  files only ever name the server.
* A server that is not ready (a secret missing, OAuth not connected or expired) is left out of every list until it is, so an agent never
  shows a failing server; connecting it syncs again.
* Codex's block lies between `# BEGIN swarmbox mcp` and `# END swarmbox mcp`, at the end of `config.toml` (TOML: a key after a table belongs
  to it, so the block moves back to the end at every sync); a `[mcp_servers.<name>]` the user writes outside it wins over the box's.

## The launcher and the HTTP bridge

`swarmbox-mcp run NAME` is what an agent starts. For a stdio server it `exec`s the command with the secrets in its environment. For a
remote server it is a bridge, JSON-RPC lines on standard input and output to the server's HTTP endpoint:

* Streamable HTTP (2025-03-26 and later): one POST per message with `Accept: application/json, text/event-stream`, the answer as JSON or as an
  SSE stream (whose notifications and requests also reach the agent), `Mcp-Session-Id` from the `initialize` answer on every later
  request, `MCP-Protocol-Version` once negotiated, the GET stream for what the server sends by itself (none when it answers 405), a new
  session opened quietly when the server forgets the old one (404: the agent's `initialize` is replayed, its answer dropped), `DELETE` at
  the end. Requests run concurrently: a long tool call never holds a `ping`.
* Legacy HTTP+SSE (2024-11-05): with `"transport": "sse"`, or when the server refuses the first POST with 400, 404 or 405 (the backwards
  compatibility the specification describes): the `endpoint` event, POSTs to it, answers on the stream.
* Every request carries the server's `headers` and, for OAuth, `Authorization: Bearer <access token>`. A 401 refreshes the token once and
  retries; when that fails the request is answered with JSON-RPC error -32001 and a message that says how to connect the server again,
  and the server shows "Not connected" in Settings.

## OAuth

As the MCP authorization specification (2025-06-18, 2025-11-25) asks of a client:

1. **Discovery.** An unauthenticated `initialize`: a 401's `WWW-Authenticate` gives `resource_metadata` (and `scope`); else the well-known
   URIs of RFC 9728 (`/.well-known/oauth-protected-resource` with the path, then without). The protected resource metadata names the
   authorization server, whose metadata comes from RFC 8414 or OpenID Connect discovery (path inserted, then appended). A server of the
   2025-03-26 revision with neither gets its origin's default endpoints (`/authorize`, `/token`, `/register`).
2. **The client.** One configured in `auth.clientId` (and `clientSecret`), else one registered with RFC 7591 dynamic client registration:
   a public client (`token_endpoint_auth_method: none`) for the redirect URI, kept per authorization server and redirect URI. A server
   without registration needs a configured client.
3. **The authorization.** The authorization code grant with PKCE S256 (SwarmBox refuses a server whose metadata lists PKCE methods
   without S256), a random `state` of one use valid 10 minutes, `resource` (RFC 8707: the token is bound to that server) and the scopes of
   the configuration, else of the challenge, else of the metadata. The answer's `iss` (RFC 9207) must be the authorization server's.
4. **Tokens.** In `<workspace>/.local/share/swarmbox/mcp/auth/<name>.json` (0600). An access token is refreshed 60 seconds before it expires
   or when the server refuses it, under an exclusive lock of that file: the sessions of every agent share the server's tokens, and with
   refresh token rotation a refresh token spent twice would log them all out. A session that waited for the lock uses the token the
   other one obtained. `swarmbox-mcp logout` revokes the refresh and access tokens (RFC 7009) when the server offers revocation.

**The redirect.** The person's browser is not on the box (a laptop or a phone through the tunnel), so the box cannot listen on a
loopback port of that browser. The Web Studio registers its own address, `https://<studio>/api/mcp/oauth/callback` (the origin of
the page that pressed Connect, checked against the request's Host), and that route finishes the authorization. In a terminal,
`swarmbox-mcp login NAME` uses `http://127.0.0.1:33418/callback` (accepted by servers for native apps): the browser lands on a page that
does not load, and the person pastes its address back; the `state` ties it to the authorization that was started.

## The commands

```
swarmbox-mcp list [--json]                     servers, state (ready, needs_secret, needs_login, disabled, invalid), last test
swarmbox-mcp add NAME --url URL [--oauth | --bearer KEY | --header N=V] [--agents a,b]
swarmbox-mcp add NAME --command CMD [--arg A]... [--env K=V]... [--secret KEY] [--lazy]
swarmbox-mcp edit NAME --json                  {"config": {field: value | null}, "secrets": {KEY: value | null}} on stdin
swarmbox-mcp secret NAME KEY [--unset]         the value on stdin (asked without echo in a terminal)
swarmbox-mcp login NAME | logout NAME          OAuth
swarmbox-mcp test NAME                         start it as an agent would: initialize, its tools, the time it took
swarmbox-mcp probe --url URL                   before adding: can the box reach it, and how it signs in (oauth, token, none)
swarmbox-mcp enable|disable|remove NAME        remove only a server of the user (one of the image: disable)
swarmbox-mcp catalog                           a short list kept in the box (`add <id>` adds one)
```

`--json` gives every command's result as JSON (the Web Studio's interface); a refusal is `{"ok": false, "error": <code>, "message"}` with
exit 1, or 2 for a usage error.

## The Web Studio

Settings > MCP has two groups, the way Packages does:

- **Find a server** searches the official [MCP Registry](https://registry.modelcontextprotocol.io) as the person types (350 ms after the
  last key, two letters at least; Enter at once). The Studio's server asks the registry (`mcp-registry.mjs`: the first word to the
  registry's name search, every word then matched against name, title and description; answers kept 10 minutes) and returns at most 60.
  The registry has no popularity: results are ranked by the publisher's own server first (the namespace is the word searched), then
  verified, then title. **Verified** (✓, the filter on by default) means the server runs on the domain its publisher proved it owns (a
  reverse-DNS namespace, which the registry checks), or comes from the GitHub account that published it: it says who runs it, not that
  it is good. Adding a remote that asks for nothing first runs `probe`: an OAuth server gets "Add and sign in" (the login window opens
  in the same click), one that answers 401 without OAuth gets a token field. A package (npm with `npx`, PyPI with `uvx`) runs in the box,
  its secret variables asked first. A custom server is **on the internet** (a URL), **on this computer** (a port and path of
  `host.containers.internal`), or **in the box** (a command).
- **Your servers**: one row each, the ones that need something first (a secret, a login, a failed test), with its state or why its last
  test failed; the row opens in place: address, agents, last test, tools, secrets, and the actions (Remove, Disconnect, Test, Edit).

A failed test of a remote also says why the box could not reach it (`reach`: refused, timeout, unresolved, unreachable), and the page
explains it; for a server on this computer, too, whether the box knows the name at all: `list --json` gives `hostAccess`, true when
`/etc/hosts` has `host.containers.internal` (Podman's own entry, or `--add-host` with `HOST_ACCESS=1`). When it is false the page says that host
access is off and is set on the host only (it gives the box the computer's services): `swarmbox config set HOST_ACCESS 1 && swarmbox reset`
on the computer. On Linux such a server must listen on more than
127.0.0.1; a box started on another network may keep the old address of the computer until it restarts.

Routes: `GET /api/mcp`, `GET /api/mcp/registry?q=`, `POST /api/mcp/probe` `{url}`, `POST /api/mcp/servers` (add),
`POST /api/mcp/servers/<name>/<action>`, `GET /api/mcp/oauth/callback`. Secrets go to `swarmbox-mcp` on its standard input, never as an
argument.

## Decisions

| | Decision | Why |
|---|---|---|
| M1 | Remote servers reach every agent through the box's bridge, not each agent's own HTTP client | one OAuth login for all agents and sessions, tokens refreshed in one place, no secret in an agent's file, every agent supports stdio |
| M2 | A server that is not ready is left out of the agents' lists | an agent shows no failing server; sync adds it the moment it is ready |
| M3 | The OAuth redirect is the Web Studio's own URL | the person's browser is elsewhere; a loopback redirect only works with a pasted address (the terminal's fallback) |
| M4 | Refresh under a file lock, with the stale token compared | rotating refresh tokens are spent once across every concurrent session |
| M5 | Codex gets a managed block in its own config.toml | Codex reads MCP servers only there; the block keeps the user's part intact |
| M6 | Per-agent lists beside the common one | each agent's `agent/mcp.sh` stays a plain format conversion of one file |
| M7 | Settings searches the MCP Registry, not a list kept in the box | a hand-picked list was arbitrary and went stale; the registry is the ecosystem's own index. `swarmbox-mcp catalog` keeps a short hand-kept list (`CATALOG` in `swarmbox_mcp.py`: GitHub, Linear, Notion, Sentry, Stripe, Context7, DeepWiki, Cloudflare Docs) for `swarmbox-mcp add <id>` in a terminal |
| M8 | "Verified" is the publisher's proven domain (or GitHub account), not a curated list | the registry has no popularity or review; the namespace is what it checks |
| M9 | The search goes through the Studio's server | the browser may be on a phone behind a tunnel; one cache and one timeout for every page |
