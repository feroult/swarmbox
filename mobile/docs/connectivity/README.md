# Connectivity: reaching the box without a domain (study)

Status: **study**, 2026-11-29. Nothing here is built. It reviews the ways to reach the box from outside, for the Web Studio
and for the app's transport gate (layer 1 of [06](../architecture/06-auth-and-security.md)). It feeds B14 of
[10](../architecture/10-box-changes.md) and settles open question 2 of [11](../architecture/11-decisions.md).

## The problem

`swarmbox remote setup` ([cloudflare.md](../../../box/docs/cloudflare.md)) puts Cloudflare Access (an e-mail one-time code) in front of a tunnel.
Its security design is sound, but setting it up is heavy for a user:

- it needs **a domain already on Cloudflare** (a zone). This is the biggest obstacle;
- it needs **an API token with five permissions**, created by hand;
- it needs **Zero Trust switched on** in the dashboard, which may ask for a card. Today the script stops with an error when
  it is not (`step_org` in `cloudflare-setup.py`);
- it has **never run against a real account**: the owner checklist in `cloudflare.md` is still open.

The app inherits all of this: without a domain, the only layer 1 left in [06](../architecture/06-auth-and-security.md) is a private network.

What any answer must keep:

- **A login in front of the box.** The gateway has no login, and the shell has `sudo` ([web-terminal.md](../../../box/docs/web-terminal.md)).
- **Nothing to install on the client** for the Web Studio. For the app, only the app itself.
- **No service run by us.** The optional push relay of [09](../architecture/09-push-and-wake.md) is the only exception.

## Options weighed

| Option | Domain | Client install | Login before the box | Cost | Verdict |
|---|---|---|---|---|---|
| Cloudflare Tunnel + Access on your own domain (today) | **yes** | none | e-mail code (Access) | domain, about US$ 10/year at Cloudflare Registrar | keep: stable, already built |
| Tailscale Serve (`*.ts.net`, automatic certificate) | no | **Tailscale app on every device** | tailnet membership | free for one person | keep as an alternative for people who already use it; intrusive on a work laptop (VPN extension, MDM, corporate VPN) |
| Tailscale Funnel | no | none | **none** | free | rejected: a public shell with `sudo` |
| Cloudflare quick tunnel (`trycloudflare.com`) | no | none | **none** (Access cannot be attached) | free | rejected: same reason |
| ngrok free + OAuth policy | no (one `*.ngrok-free.app` dev domain) | none | Google/GitHub OAuth with an e-mail allow-list | free, with tight limits (below) | not a default: 1 GB/month, and the policy runs on a one-time credit |
| ngrok Hobbyist | no | none | as above | US$ 8–10/month | more expensive than a domain, and weaker (no second barrier) |
| **`*.workers.dev` + Access + Workers VPC** | **no** | none | e-mail code (Access) | free (Workers VPC is free while in beta) | **candidate**, pending the [spike](workers-vpc-spike.md) |
| Free delegated domain (for example `eu.org`) added as a zone | no purchase | none | e-mail code | free | not a product flow: manual approval that takes days or weeks |

### ngrok free plan, in numbers (checked 2026-11-29)

| Limit | Value | Effect on SwarmBox |
|---|---|---|
| Data transfer out | 1 GB/month | the terminal and the agents' TUIs stream over WebSocket; daily use passes it (an estimate, not measured) |
| HTTP requests | 20k/month, 4k/min | fine: the Studio uses two WebSockets and no polling |
| Domains | one `*.ngrok-free.app` dev domain, stable across restarts | solves "no domain" |
| OAuth users | 3 traffic identities a month | fine for one person |
| Traffic Policy (OAuth, deny rules) | units **not included**; paid from a one-time US$ 5 credit (one year) | when the credit runs out, the docs do not say whether the endpoint fails closed or open |
| Interstitial page | browser `GET` only; WebSockets skip it; "Visit" sets a 7-day cookie | minor; the app's `fetch` calls would send `ngrok-skip-browser-warning` |

## Recommended: one `remote setup`, two routes

The user does not choose a route. `remote setup` looks at the account:

- **the account has a zone**: the **domain route**, as built today (`swarmbox.example.com`);
- **it has none**: the **workers.dev route** (`swarmbox.<sub>.workers.dev`), if the spike passes.

`--domain` and `--workers-dev` force a route. Daily use is the same on both: open the URL in any browser, type the e-mail
code, and the Studio opens.

```
domain route:      browser ── Access ── tunnel (public hostname) ─────────────── cloudflared ── 127.0.0.1:7681
workers.dev route: browser ── Access ── Worker ── VPC Service binding ── tunnel ── cloudflared ── 127.0.0.1:7681
```

| Provisioned | Domain route | workers.dev route |
|---|---|---|
| Access application and policy | on `<name>.<domain>` | on the Worker's `workers.dev` hostname |
| Tunnel and `cloudflared` connector (host, Podman) | yes | yes |
| Public hostname route and DNS record | yes | no |
| `workers.dev` subdomain | no | yes, created by the API if missing (`[unverified]`: the endpoint exists, not tried) |
| VPC Service (tunnel → `127.0.0.1:<port>`) and Worker | no | yes |
| Service Auth policy and service token for the app (B14) | on `/m/*` | on `/m/*` (`[unverified]` on `workers.dev`) |

### Setup as the user would see it

```
$ swarmbox remote setup
You need a free Cloudflare account (cloudflare.com/sign-up).
1) Open this link and click "Create Token":
   https://dash.cloudflare.com/profile/api-tokens?permissionGroupKeys=...&name=SwarmBox
   Paste the token (hidden): ****
✓ account "…"
✗ Zero Trust is not on yet: open https://one.dash.cloudflare.com, pick a team name and the Free plan.
  Press Enter when done...
✓ Zero Trust team "…"
✓ no domain on the account: using workers.dev (….workers.dev)
E-mail allowed to log in [you@…]:
✓ tunnel, connector, private service, Worker, e-mail login
✓ checked: the URL asks for the login
Ready: https://swarmbox.….workers.dev
```

The user does three things by hand: create the account, click the token link, and switch on Zero Trust.

## Making setup simpler, on both routes

1. **A token in one click.** Cloudflare's token template URLs (`permissionGroupKeys` on `/profile/api-tokens`) open the
   creation page with the permissions already ticked. `remote setup` prints the link, so the five-row permission table
   leaves the docs. The exact keys for Tunnel, Access, Workers and Connectivity Directory are still to check.
2. **No flags.** The zone comes from `GET /zones` (one zone: use it; several: a numbered choice; none: the workers.dev
   route). The e-mail defaults to the account's (`GET /user`).
3. **Zero Trust.** `POST /accounts/{id}/access/organizations` may create the team (`[unverified]`: it may still need the
   Free plan to be picked in the dashboard). At least replace the error with a direct link and "press Enter when done".
4. **Domain guidance.** With no zone and the domain route forced, point to Cloudflare Registrar.

## What the workers.dev route changes for security

- **The second barrier moves.** On the domain route, `cloudflared` itself requires the Access token, so a mistake in the
  Access policy cannot expose the shell. Traffic through a VPC Service does not use a public hostname, so that check
  likely does not apply (`[unverified]`). The Worker must then **validate the Access JWT** (`Cf-Access-Jwt-Assertion`,
  against the team's keys) before forwarding anything. That is a few lines, and it restores the barrier for the browser.
  The app also has layer 2 (the device key) anyway.
- **Beta.** Workers VPC is in beta: its API and price can change. The domain route stays the stable one.
- **Worker limits.** The free plan allows 100k requests/day. Passing the upstream WebSocket through, without touching its
  messages, should not count CPU time per message (to confirm in the spike).

## For the app (layer 1)

- **The app does not know the route.** The QR of [06](../architecture/06-auth-and-security.md) §6.2 carries the URLs and the service token; both
  routes fill them.
- **One service token per box, not per device.** It is created once by `remote setup --mobile`. A token per device would
  need the Cloudflare API token at every pairing, while the setup flow tells the user to delete that token afterwards.
  Revoking a single phone is layer 2's job (`swarmbox mobile revoke`). This settles open question 2 of
  [11](../architecture/11-decisions.md) and replaces the per-device token of [implementation/03](../implementation/03-connectivity-and-security.md).
- **Tailscale** stays a supported layer 1 for people who already run it (D5, option D).

## Two notes from the same review

- **Microphone prompts in the browser.** The Studio calls `getUserMedia` for every recording and stops the tracks after
  it (`container/web/herdr/public/app/voice.js`). Safari, above all on iOS and from the home screen, treats the
  permission as per session, so it asks again and again. Each origin (`localhost`, the domain, `workers.dev`) also asks on
  its own. Workaround on the web: Safari's site setting Microphone → Allow. The native app asks once, at the OS level
  ([08](../architecture/08-voice.md), [implementation/04](../implementation/04-terminal-voice-notifications.md)). This was one of the reasons to go native.
- **Web Push for the Studio.** A PWA with Web Push (VAPID keys made by each box, payload encrypted to the browser per RFC
  8291) gets notifications with **no relay of ours**. iOS supports it from 16.4 once the Studio is added to the home
  screen. It serves the web Studio only: an app's `WKWebView` has no Web Push, so the native app still needs APNs and
  the relay of [09](../architecture/09-push-and-wake.md).

## Sources

- [ngrok pricing](https://ngrok.com/pricing), [ngrok free plan limits](https://ngrok.com/docs/pricing-limits/free-plan-limits/), [ngrok OAuth action](https://ngrok.com/docs/traffic-policy/actions/oauth/)
- [Workers VPC](https://developers.cloudflare.com/workers-vpc/), [VPC Services](https://developers.cloudflare.com/workers-vpc/configuration/vpc-services), [Workers VPC open beta](https://blog.cloudflare.com/workers-vpc-open-beta/)
- [Cloudflare Access for Workers](https://developers.cloudflare.com/workers/configuration/cloudflare-access/), [Workers protected by Access](https://blog.cloudflare.com/workers-protected-by-access/)
- [Token template URLs](https://developers.cloudflare.com/fundamentals/api/how-to/account-owned-token-template), [API token permissions](https://developers.cloudflare.com/fundamentals/api/reference/permissions)
