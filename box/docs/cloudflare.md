# Remote access: `swarmbox remote` (Cloudflare Tunnel + Access, e-mail one-time code)

```
browser ── https://swarmbox.example.com ──> Cloudflare Access (email code) ──> tunnel
                                                                         │ outbound only
                                          cloudflared (Podman, this host) ┘──> 127.0.0.1:7681
```

`cloudflared` runs **on the host, not in the box**, so the tunnel credentials never reach the agent.
It only makes outbound connections: no router port, no public IP. Free plan (Zero Trust, up to 50 users); a card may
be requested to activate it. Design: section 7 of [design.md](design.md).

`swarmbox remote` is a thin wrapper over `cloudflare-setup.py`, which sits in the support folder of the script (`~/.local/share/swarmbox/host`, under `XDG_DATA_HOME` when set). It is the only part
of the host side that needs `python3` (3.8+, no other dependency; the helper itself is POSIX `sh`). If `python3` or
the script is missing, the command exits with status 3 and says so.

| Command | Runs the script's | What it does |
|---|---|---|
| `swarmbox remote setup` | `apply` | provisions everything below; idempotent |
| `swarmbox remote status` | `status` | read-only report and login check, then host-side lines (public address, connector, login session) |
| `swarmbox remote off` | `remove` | removes the hostname, stops the connector when no other hostname uses the tunnel |
| `swarmbox remote token` | `token` | prints **only** the tunnel token on stdout |

`swarmbox url` prints the local address and, when `remote setup` was run for this box, the public one. It never calls Podman.

```bash
export CLOUDFLARE_API_TOKEN=...          # or run the command and paste it when asked (input hidden)
swarmbox remote setup web.example.com --email you@example.com   # the domain (example.com) is found from the address
swarmbox remote status
swarmbox url
```

Servers of the box (a dev server, Flutter web, a demo) go through the same web port at `<N>.<domain>` (or a name, `app.<domain>`) once
`swarmbox remote setup --previews` has run, with no further change to the tunnel: see [previews.md](previews.md).

## The phone app (`--mobile`)

`swarmbox remote setup --mobile` lets the SwarmBox phone app in through the same address and the same login:

```
app ── https://web.example.com/m/v1/... ──> Access (application for /m/*, Managed OAuth) ──> tunnel ──> 7681 ──> /m/v1
```

- an *Access application* for `<name>.<domain>/m/*` with the Studio's policy and login (the same people, the same
  e-mail code) and **Managed OAuth** on (`oauth_configuration`: dynamic client registration, the app's redirect
  `dev.swarmbox.app:/oauth/callback`, localhost and loopback; the app stays signed in as long as the Studio's
  `--session`, an access token lasts 15 minutes). Without a token `/m/*` answers `401` with the sign-in's metadata, not the login page; the app opens the
  sign-in in the system browser and sends its token in `cf-access-token`. The Studio itself is unchanged, and the
  app's token opens only `/m/*`;
- the route accepts that application's token at the origin too (its AUD beside the Studio's in `audTag`);
- `mobile-access.json` in the box's state folder (the team and the application's AUD, nothing secret), so the box
  trusts Access's assertion of the person and keeps whose a phone is (the e-mail) when it pairs
  (`container/web/herdr/mobile-access.mjs`). A phone pairs without a code either way; without that file the box just
  does not know whose it is.

In the app: Connect to a box, type the address (`web.example.com`), sign in with the e-mail code. The answer is
remembered (and a setup that finds the application on Cloudflare keeps it); `--no-mobile` takes it away (the route
first, then the application, then the file), and `remote off` takes it with the rest. The setup ends by checking that
`/m/v1/meta` answers the `401` of Managed OAuth. `remote status` says on its host lines whether the box pairs the
phone through the login. Managed OAuth is a beta of Cloudflare's; the API token needs no permission beyond the five
below.

## API token

You need a domain on Cloudflare and a one-time **API token**. The quickest way is the link `swarmbox remote setup` prints
(also in `cloudflare-setup.py --help`): it opens the dashboard's "create an account token" form with the five permissions below
already ticked; pick your domain under Zone Resources and create it. The link names the permission groups by their ids
(`PERMISSION_GROUPS` in the script). By hand instead (<https://dash.cloudflare.com/profile/api-tokens> -> Create Custom Token):

| Scope   | Permission                                            | Level |
|---------|-------------------------------------------------------|-------|
| Account | Cloudflare Tunnel                                     | Edit  |
| Account | Access: Apps and Policies                             | Edit  |
| Account | Access: Organizations, Identity Providers, and Groups | Edit  |
| Zone    | DNS                                                   | Edit  |
| Zone    | Zone                                                  | Read  |

A token made only for a zone (a zone template, or only zone rows) lacks the three **account** permissions: the script then
says which permission the refused call needed and that it is an account one. Include your account and the zone in the
token's resources, and activate Zero Trust once at
<https://one.dash.cloudflare.com>. The API token is only read from the environment or the prompt: it is never stored,
never put on a command line and never printed. Delete it when the command finishes.

## What it provisions

In this order (the login always exists before anything is routable):

1. an *Access policy* allowing only your e-mail(s), and an *Access application* for `<name>.<domain>` that offers only
   the One-time PIN login (session 4h on a first setup);
2. one *Tunnel* per account (`swarmbox`), shared by all your boxes, with the route `<name>.<domain>` ->
   `http://localhost:<port>`. The route makes `cloudflared` itself require the Access token, so a mistake in the
   Access policy cannot expose the shell;
3. the proxied *DNS* record (it refuses to overwrite a non-CNAME record);
4. the `cloudflared` connector as a Podman container on the host (`swarmbox-cloudflared`, `--restart=always`);
5. a check that the hostname redirects to the Cloudflare login (a loud error if it answers without one).

Your domain, e-mails, hostname, box name and session length are remembered in `~/.config/swarmbox/cloudflare.json`
(under `XDG_CONFIG_HOME` when set), so later runs need no flags.

## Options

Options go after the subcommand and are passed to the script unchanged. The wrapper adds `--name` (from
`SWARMBOX_NAME`) and `--port` (the resolved `WEB_PORT`) first, so your own `--name` or `--port` wins.

| Option | Meaning |
|---|---|
| *address* | the address of the Web Studio (`web.example.com`), the first word after `setup` or `off`: the zone that holds it is found in the account, so one name is enough. Without an address, `--domain` or a saved setup, it is asked |
| `--domain` | the Cloudflare *zone* (`example.com`; env `SWARMBOX_WEB_DOMAIN`, remembered); the address is then `<name>.<domain>`. Given an address instead (`web.example.com`), it serves that |
| `--email` | comma-separated e-mails allowed to log in (env `SWARMBOX_WEB_EMAIL`, remembered) |
| `--name` | box name; the hostname is `<name>.<domain>` (default `swarmbox`) |
| `--hostname` | the same as the address (for example `tty.example.com`); keep it one level below the zone, the free certificate does not cover `a.b.example.com` |
| `--port` | host port of the web terminal (default 7681) |
| `--session` | login length, for example `30m` or `168h`; see "Rerun keeps the session" |
| `--tunnel` | tunnel name, shared by all hostnames (default `swarmbox`) |
| `--dry-run` | read-only: show what would change (also checks the API token); setup and off |
| `--no-connector` | do not run `cloudflared` with Podman (run it yourself, with `swarmbox remote token`) |
| `--connector-image` | the `cloudflared` image; see "The connector image" |
| `--no-verify` | skip the final login check |
| `--previews` / `--no-previews` | also route `*.<domain>` to the web port behind the same login, for [previews](previews.md) (`3030.<domain>`, `app.<domain>`), or not. Without either, a first setup on a terminal asks (default yes; no terminal: no); the answer is remembered. With `off`: `--previews` removes only the previews |
| `--mobile` / `--no-mobile` | also let the phone app in (see "The phone app"), or take it away. Never asked; remembered |
| `-y`, `--yes` | do not ask for confirmation (`remote off`) |

A second box on the same domain: `swarmbox remote setup --name second --port 7682` gives `second.example.com`.

## Tunnel token

Two different credentials. The *API token* is powerful and only needed to provision. The connector needs only the
tunnel's own, much narrower *tunnel token*, which lets whoever holds it join your tunnel. It is read on the host only
and is **never passed into the box**: `env add` refuses `SWARMBOX_CLOUDFLARE_*` names.

Where `swarmbox up` finds it, in this order:

1. the host environment variable `SWARMBOX_CLOUDFLARE_TUNNEL_TOKEN`;
2. the key `CLOUDFLARE_TUNNEL_TOKEN` in the host config file, **only when that file has mode 600**. This is the one
   secret the config may hold. A looser mode is refused with a warning naming `chmod 600 <file>`. The mode check
   is portable (`stat -c %a`, `stat -f %Lp`, then `find -perm`). `swarmbox config list` shows the key only as set.

After a successful `remote setup` on a terminal (not with `--dry-run`), when no token is stored yet, the command
**offers** to fetch it and store it; the default answer is no. By hand:

```bash
swarmbox remote token                          # only the token on stdout: usable inside $(...)
swarmbox config set CLOUDFLARE_TUNNEL_TOKEN    # type or paste it; stored with mode 600
```

`remote token` needs the API token once, so run it before deleting the API token. With a token available, every
`swarmbox` entry (`up`) makes sure the connector is up: a missing `swarmbox-cloudflared` container is created, a
stopped one is started, and one holding a different token is recreated. Without a token an existing connector is
only started when stopped. The token goes to Podman through the environment, never a command line, and is never printed.
`reset` and `stop` never touch the connector.

**Rotating.** In the Cloudflare dashboard (Networking -> Tunnels -> your tunnel; older UIs: Zero Trust -> Networks ->
Tunnels) refresh the token, put the new value in the environment or the config key, and run `swarmbox up`: it notices
the connector holds a different token and recreates it. Rotate if the token may have been exposed.

## Rerun keeps the session

Running `remote setup` again without `--session` keeps the login length already configured. The order is: an explicit `--session`, else the value on the existing Access application, else the `session`
key in `cloudflare.json`, else `4h` (a first setup only).

## Remote off

`swarmbox remote off` removes the DNS record, the tunnel route, the Access application and its policy (route first,
login last). It then stops and removes the `swarmbox-cloudflared` container, but only when the tunnel's remaining
routes name no other hostname. The tunnel itself stays in your account. `--dry-run` only reports what it would do.
It asks for confirmation unless `-y` is given.

## The connector image

The image is pinned: `docker.io/cloudflare/cloudflared:2026.10.7` (never `latest`, so an upstream release cannot change
what runs on your host unannounced). Override it, in this order, with `--connector-image`, then the environment variable
`SWARMBOX_CLOUDFLARED_IMAGE`, then the pinned default. `swarmbox up` uses the same pin. Bumping the pin is a code change
checked by a test that keeps the script and the helper equal.

## Running outside a box

`cloudflare-setup.py` also runs on its own, with the same commands (`apply`, `status`, `remove`, `token`) and the same
options, for a host where the helper is not installed. To run `cloudflared` yourself
(for example as a systemd service) use `--no-connector` with `swarmbox remote token`.

Rootless Podman does not restart a `--restart=always` container after a reboot unless `podman-restart.service` is
enabled for your user (and, on systemd, lingering lets it start without a login). `swarmbox up` brings the connector
back on the next entry in any case. The reboot behavior was not tried (no systemd in the build sandbox) and is
`[unverified]`; the checklist below covers it.

## Owner checklist: the one end-to-end run no fake can replace

No real Cloudflare account was available while this was built. The commands were tested against a fake Cloudflare API
and a fake `podman` only. Run this once, on a real host with a real domain, and note anything that differs.

1. `swarmbox remote setup --dry-run --domain example.com --email you@example.com`: reads only; it lists what it
   would create and confirms that the API token has the right scopes. Nothing changes in Cloudflare.
2. `swarmbox remote setup`: creates the policy, application, tunnel route, DNS record and the connector. Answer the
   token offer (y to keep the tunnel token at mode 600 in the host config, or n and export it).
3. `swarmbox remote status`: the report says the login check passes; host lines show the public address, the
   connector running and the login session. `swarmbox url` prints the same name.
4. Open the URL from outside your network (a phone on mobile data): Cloudflare asks for your e-mail, mails a
   one-time code, and the terminal opens after you enter it. A different e-mail must be refused.
5. Run `swarmbox remote setup` again without `--session`: the session length stays as it was.
6. Reboot behavior of the connector: reboot the host, do not run `swarmbox`, wait a minute, run
   `podman ps --filter name=swarmbox-cloudflared` and `swarmbox remote status`. Note whether it came back by itself
   (needs `podman-restart.service` enabled for your user; `systemctl --user enable --now podman-restart.service`) or
   only after `swarmbox up`.
7. `swarmbox remote off --dry-run`, then `swarmbox remote off`: the URL stops answering, the connector container is
   gone, `swarmbox remote status` reports nothing configured. Delete the API token in the Cloudflare dashboard.

Tests (fake Cloudflare API and fake podman, no network): `python3 tests/fast/test_cloudflare_setup.py`,
`python3 tests/fast/test_host_remote.py`, `python3 tests/fast/test_host_connector.py`, `python3 tests/fast/test_host_up.py`.

[Back to the README](../../README.md)
