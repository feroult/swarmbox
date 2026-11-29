# Spike: the workers.dev route (Access + Worker + Workers VPC)

Status: **plan, not run**. It decides whether `remote setup` can work without a domain ([README](README.md)). It needs a
real Cloudflare account, so it runs once, with the owner, against a test server and never against the live box.

## Questions, in order of weight

| # | Question | Pass |
|---|---|---|
| Q1 | Does a **WebSocket upgrade** pass from a Worker through a VPC Service binding to the origin? The docs only describe `fetch()`. | an echo socket stays open both ways |
| Q2 | Can the VPC Service point at **`127.0.0.1:<port>`** on the `cloudflared` host? | the test server answers |
| Q3 | Does Access on the Worker's `workers.dev` hostname **refuse** a request without login, and let the allowed e-mail in? | 302 to the Access login without a session; another e-mail refused |
| Q4 | Can an Access **Service Auth** policy cover the path `/m/*` on that hostname (the app's layer 1)? | `CF-Access-Client-Id`/`-Secret` headers pass on `/m/`, browser paths still ask for the code |
| Q5 | Does a socket **stay open for 10 minutes** of steady traffic (about 50 KB/s, like an agent's TUI), and what latency does it add? Does the Worker show CPU time per message? | no drop; round trip noted against the domain route |
| Q6 | Can the API create the `workers.dev` subdomain and the Zero Trust organization? | both by API, or the exact manual step noted |
| Q7 | Does the Worker see `Cf-Access-Jwt-Assertion`, so it can validate it before forwarding? | the header is present and verifies against the team's keys |

Q1 decides the route: the Web Studio runs on two WebSockets. If Q1 fails, the route is dropped, and the README's
recommendation falls back to "domain route, plus Tailscale for people without a domain".

## Prerequisites (the owner)

1. A free Cloudflare account, with **no domain** on it, so the test proves exactly that.
2. Zero Trust switched on (team name, Free plan) and a `workers.dev` subdomain picked, unless Q6 is being tried.
3. An API token, deleted after the spike, with Workers Scripts: Edit, Cloudflare Tunnel: Edit, Access: Apps and
   Policies: Edit, Access: Service Tokens: Edit, and the Connectivity Directory permission that VPC Services require. The
   exact name of that last one is to be found.
4. The token in a file, never in the chat or on a command line: `umask 077; cat > ~/.cf-test-token`.
5. The e-mail to allow, and a phone on mobile data for Q3.

## Setup

All names start with `swarmbox-test-` and are removed by exact name (AGENTS.md).

1. **Test server**: a stdlib server on `127.0.0.1`, random port, that serves one page and a WebSocket echo with a
   steady-stream mode for Q5. It is **never** the Web Studio, which would expose a shell.
2. **Tunnel** `swarmbox-test` and its connector container `swarmbox-test-cloudflared` (the pinned image of `cloudflare-setup.py`).
3. **VPC Service** `swarmbox-test` → `127.0.0.1:<port>` over that tunnel.
4. **Worker** `swarmbox-test` with the binding `BOX`. A sketch, to be tested rather than trusted:

   ```js
   export default {
     async fetch(request, env) {
       // Q7: verify Cf-Access-Jwt-Assertion here before forwarding
       return env.BOX.fetch(request);   // Q1: does this carry the Upgrade: websocket?
     },
   };
   ```

5. **Access** switched on for the Worker's `workers.dev` hostname, the e-mail policy, and a Service Auth policy on `/m/*` (Q4).

## Results (to fill in)

| # | Result | Notes |
|---|---|---|
| Q1 | | |
| Q2 | | |
| Q3 | | |
| Q4 | | |
| Q5 | | |
| Q6 | | |
| Q7 | | |

## Cleanup

Remove each item by exact name: the Worker, the VPC Service, the Access application, its policies and the service token,
the tunnel, the container `swarmbox-test-cloudflared`, and the test server's process (ended by its PID, never by name).
Then the owner deletes the API token in the dashboard and removes `~/.cf-test-token`.
