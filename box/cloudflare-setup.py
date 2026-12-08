#!/usr/bin/env python3
"""Provision remote access to a SwarmBox web terminal through Cloudflare.

Creates (or updates, or leaves alone) everything needed to reach
the SwarmBox web terminal (`swarmbox url`) from anywhere behind an email one-time-code login:

  1. an Access policy that allows only the e-mail addresses you give
  2. an Access application for <name>.<domain> using only the One-time PIN login
  3. a Cloudflare Tunnel (one per account, shared by all your containers)
  4. the tunnel route <name>.<domain> -> http://localhost:<port>, with the origin
     itself requiring the Access token (so a policy mistake cannot expose the shell)
  5. the DNS record for the hostname
  6. the `cloudflared` connector, run with Podman on this machine
  7. with --mobile, for the phone app: an Access application for <name>.<domain>/m/* with the same
     login and Managed OAuth (the app signs in with the same e-mail code), and the box told about it

It is idempotent: run it again and it only changes what differs. Nothing is written
to disk except your non-secret answers (domain, e-mails) so the next run is shorter.
The API token is read from CLOUDFLARE_API_TOKEN or prompted, never stored or printed.

Standard library only (Python 3.8+).
"""
import argparse
import getpass
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

API_BASE = os.environ.get("CLOUDFLARE_API_BASE", "https://api.cloudflare.com/client/v4")


def load_default_name():
    """The default box name: SWARMBOX_DEFAULT_NAME of the DEFAULTS file, next to this script in the helper folder, or in
    container/host/ when run from a checkout. Read here, not passed by the helper, so the script also works on its own."""
    here = os.path.dirname(os.path.abspath(__file__))
    for folder in (here, os.path.join(here, "container", "host")):
        try:
            with open(os.path.join(folder, "DEFAULTS")) as f:
                for line in f:
                    if line.startswith("SWARMBOX_DEFAULT_NAME="):
                        value = line.split("=", 1)[1].strip().strip("'\"")
                        if value:
                            return value
        except OSError:
            continue
    sys.exit("cloudflare-setup.py: no DEFAULTS file with SWARMBOX_DEFAULT_NAME next to the script (the helper archive is incomplete).")


DEFAULT_NAME = load_default_name()

# `swarmbox remote setup|status|off|token` runs this script with SWARMBOX_REMOTE_WRAPPED set to the word the user typed: the
# help, the errors and the advice then name that command (setup is `apply` here, off is `remove`). Run directly, the script keeps
# its own names.
WRAPPED = os.environ.get("SWARMBOX_REMOTE_WRAPPED", "")
WRAPPED_WORDS = {"apply": "setup", "status": "status", "remove": "off", "token": "token"}


def run_name(command):
    """How the user runs COMMAND (apply, status, remove, token): `swarmbox remote off` when wrapped, else `cloudflare-setup.py remove`."""
    if WRAPPED:
        return "swarmbox remote " + WRAPPED_WORDS[command]
    return "%s %s" % (os.path.basename(sys.argv[0]), command)
CONNECTOR_NAME = DEFAULT_NAME + "-cloudflared"  # one connector per host, whatever the box name
# Pinned. Override with --connector-image or SWARMBOX_CLOUDFLARED_IMAGE.
DEFAULT_CONNECTOR_IMAGE = "docker.io/cloudflare/cloudflared:2026.10.7"
DEFAULT_SESSION = "4h"  # applies to a first setup only; a rerun keeps what is configured
ACCESS_HOST_MARK = "cloudflareaccess.com"
# The phone app (mobile/docs/plan.md D-m, D-n): its API is the Studio's /m/*, behind an Access application of its own with
# Managed OAuth, so the app signs in with the Studio's e-mail code in the system browser and gets a token (no service token).
MOBILE_PATH = "/m/*"
MOBILE_REDIRECT = "dev.swarmbox.app:/oauth/callback"   # the app's own scheme (mobile/app/lib/core/connection/access.dart)
MOBILE_TOKEN_LIFETIME = "15m"     # one access token

# The five permissions, as the permission group ids of Cloudflare (the same in every account: GET /accounts/<id>/tokens/permission_groups),
# in the order of the table below. TOKEN_URL opens the dashboard's "create an account token" form with them already ticked
# (https://developers.cloudflare.com/fundamentals/api/how-to/account-owned-token-template): pick the zone, create.
PERMISSION_GROUPS = (
    ("c07321b023e944ff818fec44d8203567", "Account", "Cloudflare Tunnel", "Edit"),
    ("1e13c5124ca64b72b1969a67e8829049", "Account", "Access: Apps and Policies", "Edit"),
    ("bfe0d8686a584fa680f4c53b5eb0de6d", "Account", "Access: Organizations, Identity Providers, and Groups", "Edit"),
    ("4755a26eedb94da69e1066d98aa820be", "Zone", "DNS", "Edit"),
    ("c8fed203ed3043cba015a93ad1616f1f", "Zone", "Zone", "Read"),
)
TOKEN_URL = ("https://dash.cloudflare.com/?to=/:account/api-tokens&name=SwarmBox%20remote%20setup&permissionGroupKeys="
             + urllib.parse.quote(json.dumps([{"key": g[0]} for g in PERMISSION_GROUPS], separators=(",", ":")), safe=""))
TOKENS_PAGE = "https://dash.cloudflare.com/?to=/:account/api-tokens"

TOKEN_HELP = """\
API token: open this link, pick your domain under Zone Resources, and create the token (the permissions are already ticked):
  """ + TOKEN_URL + """
By hand instead (https://dash.cloudflare.com/profile/api-tokens, "Create Custom Token"):
  Account  | Cloudflare Tunnel                                      | Edit
  Account  | Access: Apps and Policies                              | Edit
  Account  | Access: Organizations, Identity Providers, and Groups  | Edit
  Zone     | DNS                                                    | Edit
  Zone     | Zone                                                   | Read
  Resources: include your account and the zone (domain) you will use.
Zero Trust must be activated once (free plan): https://one.dash.cloudflare.com
You can delete the token as soon as the script is done."""


# --------------------------------------------------------------------------- output
def say(msg=""):
    print(msg, flush=True)


def ok(msg):
    say("  ✓ " + msg)


DRY = False


def changed(subject, verb):
    if DRY:
        say("  ~ %s would be %s" % (subject, verb))
    else:
        say("  + %s %s" % (subject, verb))


def info(msg):
    say("  · " + msg)


def warn(msg):
    print("  ! " + msg, file=sys.stderr, flush=True)


def die(msg, code=1):
    print("\nERROR: " + msg, file=sys.stderr, flush=True)
    sys.exit(code)


# --------------------------------------------------------------------------- API
class CFError(Exception):
    def __init__(self, status, errors, method, path):
        self.status = status
        self.errors = errors or []
        self.method = method
        self.path = path
        text = "; ".join("%s (code %s)" % (e.get("message"), e.get("code")) for e in self.errors)
        super().__init__("%s %s -> HTTP %s: %s" % (method, path, status, text or "no details"))


class Api:
    def __init__(self, token, dry_run=False):
        self.token = token
        self.dry_run = dry_run

    def raw(self, method, path, body=None, params=None):
        if self.dry_run and method != "GET":
            return {"success": True, "result": {}}
        url = API_BASE + path
        if params:
            url += "?" + urllib.parse.urlencode(params)
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(url, data=data, method=method, headers={
            "Authorization": "Bearer " + self.token,
            "Content-Type": "application/json",
            "User-Agent": "swarmbox-cloudflare-setup",
        })
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                payload = json.loads(r.read().decode() or "{}")
        except urllib.error.HTTPError as e:
            try:
                payload = json.loads(e.read().decode() or "{}")
            except ValueError:
                payload = {}
            raise CFError(e.code, payload.get("errors"), method, path)
        except urllib.error.URLError as e:
            die("cannot reach the Cloudflare API (%s)" % e.reason)
        if not payload.get("success", True):
            raise CFError(200, payload.get("errors"), method, path)
        return payload

    def call(self, method, path, body=None, params=None):
        return self.raw(method, path, body, params).get("result")

    def paged(self, path, params=None):
        out, page = [], 1
        while True:
            p = dict(params or {})
            p.update({"per_page": 50, "page": page})
            resp = self.raw("GET", path, params=p)
            out += resp.get("result") or []
            if page >= (resp.get("result_info") or {}).get("total_pages", 1):
                return out
            page += 1


def explain(err, token=None):
    """Turn an API error into something actionable."""
    codes = {e.get("code") for e in err.errors}
    hint = ""
    if 9109 in codes or err.status == 401:
        hint = ("Cloudflare does not recognize this token. Usual causes: a truncated or garbled paste, "
                "the Global API Key or a token ID instead of an API Token, or a revoked/expired token.\n"
                + (token_shape(token) + "\n" if token else "")
                + "Check it with:  curl -s -H \"Authorization: Bearer $CLOUDFLARE_API_TOKEN\" "
                  "https://api.cloudflare.com/client/v4/zones?per_page=1")
    elif 9999 in codes or "not_enabled" in str(err) or "not enabled" in str(err).lower():
        # (the API answers 403 for this, so it must be checked before the generic 403 case)
        hint = ("Zero Trust is not activated on this account, so the token is fine but Access cannot be used yet.\n"
                "Activate it once (free plan): open https://one.dash.cloudflare.com, choose a team name and the "
                "Free plan, then run this again.")
    elif err.status == 403:
        need = missing_permission(err.path)
        if need:
            scope, name, level = need
            hint = ("The token is valid but lacks the permission %s | %s | %s, needed for %s %s." % (scope, name, level, err.method, err.path)
                    + (" It is an ACCOUNT permission: a token made only for a zone (a zone template, or only zone rows) does not have it."
                       if scope == "Account" else " Include the zone in the token's Zone Resources.")
                    + "\n" + TOKEN_HELP)
        else:
            hint = "The token is valid but lacks a permission or access to this account/zone.\n" + TOKEN_HELP
    return "%s\n%s" % (err, hint) if hint else str(err)


def missing_permission(path):
    """(scope, name, level) of the permission a refused call needs, from its path; None when the path says nothing."""
    p = path or ""
    if "/access/organizations" in p or "/access/identity_providers" in p:
        return PERMISSION_GROUPS[2][1:]
    if "/access/apps" in p or "/access/policies" in p:
        return PERMISSION_GROUPS[1][1:]
    if "/cfd_tunnel" in p:
        return PERMISSION_GROUPS[0][1:]
    if "/dns_records" in p:
        return PERMISSION_GROUPS[3][1:]
    if p.startswith("/zones"):
        return PERMISSION_GROUPS[4][1:]
    return None


def clean_token(raw):
    """Drop terminal escape sequences (e.g. bracketed-paste markers), whitespace and control characters."""
    t = re.sub(r"\x1b\[[0-9;?]*[ -/]*[@-~]", "", raw or "")
    return re.sub(r"[^\x21-\x7e]", "", t)


def token_shape(token):
    if re.fullmatch(r"[0-9a-f]{37}", token):
        return "The value you gave has 37 hex characters: that looks like the Global API Key, which this script does not use. Create an API Token instead."
    odd = "" if re.fullmatch(r"[A-Za-z0-9_-]+", token) else " and contains unexpected characters"
    return "The token you gave has %d characters%s (tokens are letters, digits, '-' and '_')." % (len(token), odd)


# --------------------------------------------------------------------------- helpers
EMAIL_RE = re.compile(r"^[^@\s,]+@[^@\s,]+\.[^@\s,]+$")


def parse_emails(value):
    emails = sorted({e.strip().lower() for e in re.split(r"[,\s]+", value or "") if e.strip()})
    bad = [e for e in emails if not EMAIL_RE.match(e)]
    if bad:
        die("not an e-mail address: %s" % ", ".join(bad))
    return emails


def config_path():
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, "swarmbox", "cloudflare.json")


def load_saved():
    try:
        with open(config_path()) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_config(domain, emails, tunnel, session=None, hostname=None, name=None, previews=None, mobile=None):
    """Writes cloudflare.json (mode 600) through a new file made by mkstemp and renamed over the old one: a symlink at the
    final name is replaced, never written through, and the file is not readable by other accounts (security review SR-04)."""
    path = config_path()
    tmp = None
    try:
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        data = {"domain": domain, "emails": emails, "tunnel": tunnel}
        if session:
            data["session"] = session
        # additive keys: `swarmbox url` (POSIX sed) reads the same name the script serves, per box name
        if hostname:
            data["hostname"] = hostname
        if name:
            data["name"] = name
        if previews is not None:
            data["previews"] = bool(previews)
        if mobile is not None:
            data["mobile"] = bool(mobile)
        fd, tmp = tempfile.mkstemp(prefix="cloudflare.json.", dir=os.path.dirname(path))
        with os.fdopen(fd, "w") as f:
            json.dump(data, f, indent=2)
        os.chmod(tmp, 0o600)
        os.replace(tmp, path)
        tmp = None
    except OSError as e:
        warn("could not save %s (%s)" % (path, e))
    finally:
        if tmp:
            try:
                os.unlink(tmp)
            except OSError:
                pass


def ask(label, default=None):
    if not sys.stdin.isatty():
        return None
    suffix = " [%s]" % default if default else ""
    answer = input("%s%s: " % (label, suffix)).strip()
    return answer or default


# --------------------------------------------------------------------------- steps
def find_zone(api, domain):
    """Return (zone_id, account_id) for a Cloudflare zone, or explain what to use instead. Prints nothing."""
    zones = api.call("GET", "/zones", params={"name": domain})
    if not zones:
        labels = domain.split(".")
        for i in range(1, len(labels) - 1):
            parent = ".".join(labels[i:])
            if api.call("GET", "/zones", params={"name": parent}):
                die("'%s' is a subdomain, not a Cloudflare zone: the zone is '%s'.\n"
                    "  - to serve it at <name>.%s:        --domain %s\n"
                    "  - to serve exactly '%s':     --domain %s --hostname %s"
                    % (domain, parent, parent, parent, domain, parent, domain))
        die("domain '%s' was not found in this account/token. Use the zone name (e.g. example.com), "
            "make sure it is added to Cloudflare, and that the token's zone resources include it." % domain)
    return zones[0]["id"], zones[0]["account"]["id"]


def step_zone(api, domain):
    zone, account = find_zone(api, domain)
    ok("domain %s" % domain)
    return zone, account


def step_org(api, account):
    org = api.call("GET", "/accounts/%s/access/organizations" % account) or {}
    auth_domain = org.get("auth_domain") or ""
    if not auth_domain:
        die("Zero Trust has no team name yet. Open https://one.dash.cloudflare.com and finish "
            "the (free) onboarding, then run this again.")
    team = auth_domain.split(".")[0]
    ok("Zero Trust team '%s'" % team)
    return team, auth_domain


def step_idp(api, account):
    for idp in api.call("GET", "/accounts/%s/access/identity_providers" % account) or []:
        if idp.get("type") == "onetimepin":
            ok("login method: One-time PIN")
            return idp["id"]
    created = api.call("POST", "/accounts/%s/access/identity_providers" % account,
                       {"name": "One-time PIN", "type": "onetimepin", "config": {}}) or {}
    changed("login method One-time PIN", "enabled")
    return created.get("id", "<new-idp>")


def policy_emails(policy):
    emails = set()
    for rule in policy.get("include") or []:
        if set(rule) != {"email"}:
            return None
        emails.add((rule["email"] or {}).get("email", "").lower())
    return emails


def step_policy(api, account, host, emails):
    name = "SwarmBox %s" % host
    desired = {
        "name": name,
        "decision": "allow",
        "include": [{"email": {"email": e}} for e in emails],
    }
    existing = next((p for p in api.paged("/accounts/%s/access/policies" % account)
                     if p.get("name") == name), None)
    if existing is None:
        created = api.call("POST", "/accounts/%s/access/policies" % account, desired) or {}
        changed("policy '%s' (allow: %s)" % (name, ", ".join(emails)), "created")
        return created.get("id", "<new-policy>")
    same = (existing.get("decision") == "allow"
            and policy_emails(existing) == set(emails)
            and not existing.get("exclude") and not existing.get("require"))
    if same:
        ok("policy '%s' (allow: %s)" % (name, ", ".join(emails)))
    else:
        api.call("PUT", "/accounts/%s/access/policies/%s" % (account, existing["id"]), desired)
        changed("policy '%s' (allow: %s)" % (name, ", ".join(emails)), "updated")
    return existing["id"]


def step_app(api, account, host, name, session, idp_id, policy_id, saved_session=None):
    """Returns (aud, session). session=None means "not given": keep the value on the existing
    Access app, else the one saved in cloudflare.json, else the default (first setup)."""
    existing = next((a for a in api.paged("/accounts/%s/access/apps" % account, {"domain": host})
                     if a.get("domain") == host), None)
    if not session:
        session = (existing or {}).get("session_duration") or saved_session or DEFAULT_SESSION
    desired = {
        "type": "self_hosted",
        "name": "SwarmBox %s" % name,
        "domain": host,
        "session_duration": session,
        "allowed_idps": [idp_id],
        "auto_redirect_to_identity": True,
        "app_launcher_visible": False,
        "policies": [{"id": policy_id, "precedence": 1}],
    }
    if existing is None:
        created = api.call("POST", "/accounts/%s/access/apps" % account, desired) or {}
        changed("Access application for %s (session %s)" % (host, session), "created")
        return created.get("aud", "<new-aud>"), session
    same = (existing.get("type") == "self_hosted"
            and existing.get("session_duration") == session
            and existing.get("allowed_idps") == [idp_id]
            and bool(existing.get("auto_redirect_to_identity"))
            and [p.get("id") for p in existing.get("policies") or []] == [policy_id])
    if same:
        ok("Access application for %s (session %s)" % (host, session))
    else:
        api.call("PUT", "/accounts/%s/access/apps/%s" % (account, existing["id"]), desired)
        changed("Access application for %s" % host, "updated")
    return existing["aud"], session


def mobile_host(host):
    """The Access application's domain for the phone app's API: the path /m/* of the Studio's name."""
    return host + MOBILE_PATH


def find_app(api, account, domain):
    return next((a for a in api.paged("/accounts/%s/access/apps" % account, {"domain": domain})
                 if a.get("domain") == domain), None)


def mobile_oauth(session):
    """The app stays signed in (its refresh token) as long as a browser does in the Studio: one --session for both."""
    return {
        "enabled": True,
        "dynamic_client_registration": {
            "enabled": True,
            "allow_any_on_localhost": True,
            "allow_any_on_loopback": True,
            "allowed_uris": [MOBILE_REDIRECT],
        },
        "grant": {"session_duration": session, "access_token_lifetime": MOBILE_TOKEN_LIFETIME},
    }


def holds(have, want):
    """True when every value of `want` is in `have` (the API may add fields of its own); lists compare as sets."""
    if isinstance(want, dict):
        return isinstance(have, dict) and all(holds(have.get(k), v) for k, v in want.items())
    if isinstance(want, list):
        return isinstance(have, list) and sorted(map(str, have)) == sorted(map(str, want))
    return have == want


def step_mobile_app(api, account, host, name, session, idp_id, policy_id):
    """The phone app's Access application: /m/* of the Studio's name, the Studio's login and policy (the same people, the
    same e-mail code), and Managed OAuth, so a client that is not a browser gets a 401 that names the authorization server
    instead of the login page. Returns its AUD."""
    domain = mobile_host(host)
    existing = find_app(api, account, domain)
    desired = {
        "type": "self_hosted",
        # what Access's consent page shows ("Signed in to SwarmBox"): the product, and the box only when it is not the default
        "name": "SwarmBox" if name == DEFAULT_NAME else "SwarmBox %s" % name,
        "domain": domain,
        "session_duration": session,
        "allowed_idps": [idp_id],
        "auto_redirect_to_identity": True,
        "app_launcher_visible": False,
        "policies": [{"id": policy_id, "precedence": 1}],
        "oauth_configuration": mobile_oauth(session),
    }
    label = "Access application for the phone app (%s, sign-in with the e-mail code)" % domain
    if existing is None:
        created = api.call("POST", "/accounts/%s/access/apps" % account, desired) or {}
        changed(label, "created")
        return created.get("aud", "<new-mobile-aud>")
    same = (existing.get("type") == "self_hosted"
            and existing.get("session_duration") == session
            and existing.get("allowed_idps") == [idp_id]
            and [p.get("id") for p in existing.get("policies") or []] == [policy_id]
            and existing.get("name") == desired["name"]
            and holds(existing.get("oauth_configuration"), desired["oauth_configuration"]))
    if same:
        ok(label)
    else:
        api.call("PUT", "/accounts/%s/access/apps/%s" % (account, existing["id"]), desired)
        changed(label, "updated")
    return existing["aud"]


def step_mobile_off(api, account, host):
    """Takes the phone app's Access application away (its audience already left the route)."""
    for a in api.paged("/accounts/%s/access/apps" % account, {"domain": mobile_host(host)}):
        if a.get("domain") == mobile_host(host):
            api.call("DELETE", "/accounts/%s/access/apps/%s" % (account, a["id"]))
            changed("Access application for the phone app (%s)" % mobile_host(host), "removed")


def step_tunnel(api, account, tunnel_name):
    found = [t for t in api.call("GET", "/accounts/%s/cfd_tunnel" % account,
                                 params={"name": tunnel_name, "is_deleted": "false"}) or []
             if t.get("name") == tunnel_name]
    if found:
        t = found[0]
        if t.get("config_src") == "local":
            die("tunnel '%s' is configured locally (config file), so its routes cannot be managed "
                "through the API. Use another name with --tunnel." % tunnel_name)
        ok("tunnel '%s'" % tunnel_name)
        return t["id"]
    created = api.call("POST", "/accounts/%s/cfd_tunnel" % account,
                       {"name": tunnel_name, "config_src": "cloudflare"}) or {}
    changed("tunnel '%s'" % tunnel_name, "created")
    return created.get("id", "<new-tunnel>")


def is_wildcard_rule(rule):
    return str(rule.get("hostname") or "").startswith("*.")


def preview_host(domain):
    """The name the previews answer at: every name one level below the zone (3030.example.com), routed to the same web
    port as the Studio, which proxies a registered port of the box (docs/previews.md)."""
    return "*.%s" % domain


def check_wildcard_owner(api, account, tunnel_id, domain, port):
    """Refuses previews when the wildcard of the zone already routes to another web port: one box per zone has them."""
    if tunnel_id.startswith("<new"):
        return
    path = "/accounts/%s/cfd_tunnel/%s/configurations" % (account, tunnel_id)
    cur = ((api.call("GET", path) or {}).get("config") or {}).get("ingress") or []
    rule = next((r for r in cur if r.get("hostname") == preview_host(domain)), None)
    if rule and rule.get("service") != "http://localhost:%d" % port:
        die("%s already routes to %s (another box has the previews of this domain). Remove them there with "
            "`%s --previews`, or use another domain." % (preview_host(domain), rule.get("service"), run_name("remove")))


def step_route(api, account, tunnel_id, host, port, team, auds):
    """The route of one name; `auds` are the Access applications whose token the origin accepts (the Studio's, and the
    phone app's for /m/* when it is on)."""
    path = "/accounts/%s/cfd_tunnel/%s/configurations" % (account, tunnel_id)
    current = {}
    if not tunnel_id.startswith("<new"):
        current = (api.call("GET", path) or {}).get("config") or {}
    rule = {
        "hostname": host,
        "service": "http://localhost:%d" % port,
        # cloudflared itself rejects requests without a valid Access token for this app:
        # the route fails closed even if the Access application were misconfigured.
        "originRequest": {"access": {"required": True, "teamName": team, "audTag": list(auds)}},
    }
    cur = current.get("ingress") or []
    cur_rule = next((r for r in cur if r.get("hostname") == host), None)
    rule_ok = (cur_rule is not None
               and cur_rule.get("service") == rule["service"]
               and (cur_rule.get("originRequest") or {}).get("access") == rule["originRequest"]["access"])
    tail_ok = bool(cur) and "hostname" not in cur[-1]  # catch-all rule last
    # cloudflared takes the first rule that matches: a wildcard (*.example.com, the previews) must come after every exact name,
    # or it would take web.example.com too, with the wrong Access audience at the origin
    named = [r for r in cur if r.get("hostname")]
    order_ok = named == sorted(named, key=is_wildcard_rule)
    if rule_ok and tail_ok and order_ok:
        ok("route %s -> localhost:%d (Access required at the origin)" % (host, port))
        return
    others = [r for r in cur if r.get("hostname") and r["hostname"] != host]
    new_config = dict(current)
    new_config["ingress"] = sorted(others + [rule], key=is_wildcard_rule) + [{"service": "http_status:404"}]
    api.call("PUT", path, {"config": new_config})
    changed("route %s -> localhost:%d (Access required at the origin)" % (host, port), "updated" if cur_rule else "created")


def step_dns(api, zone, host, tunnel_id):
    content = "%s.cfargotunnel.com" % tunnel_id
    records = api.call("GET", "/zones/%s/dns_records" % zone, params={"name": host}) or []
    foreign = [r for r in records if r.get("type") != "CNAME"]
    if foreign:
        die("%s already has a %s record. Refusing to replace it: remove it or pick another --name."
            % (host, foreign[0].get("type")))
    wanted = {"type": "CNAME", "name": host, "content": content, "proxied": True, "ttl": 1,
              "comment": "SwarmBox web terminal"}
    if not records:
        api.call("POST", "/zones/%s/dns_records" % zone, wanted)
        changed("DNS %s -> tunnel" % host, "created")
    elif records[0].get("content") == content and records[0].get("proxied"):
        ok("DNS %s -> tunnel" % host)
    else:
        api.call("PATCH", "/zones/%s/dns_records/%s" % (zone, records[0]["id"]), wanted)
        changed("DNS %s -> tunnel" % host, "updated")


def inside_container():
    return os.path.exists("/run/.containerenv") or os.path.exists("/.dockerenv")


def run_podman(args, env=None):
    return subprocess.run(["podman"] + args, capture_output=True, text=True, env=env)


def step_connector_off(dry_run):
    """Stop and remove the connector container (only called when no hostname uses the tunnel)."""
    if not shutil.which("podman"):
        info("podman not found: if you run cloudflared yourself, stop it yourself.")
        return
    if run_podman(["inspect", "-f", "{{.State.Running}}", CONNECTOR_NAME]).returncode != 0:
        ok("no connector '%s' on this host" % CONNECTOR_NAME)
        return
    if dry_run:
        info("[dry-run] would stop and remove connector '%s'" % CONNECTOR_NAME)
        return
    r = run_podman(["rm", "-f", CONNECTOR_NAME])
    if r.returncode != 0:
        warn("could not remove the connector '%s': %s" % (CONNECTOR_NAME, (r.stderr or r.stdout).strip()[:300]))
        return
    changed("connector '%s'" % CONNECTOR_NAME, "stopped and removed")


def step_connector(api, account, tunnel_id, image, dry_run):
    if tunnel_id.startswith("<new"):
        info("[dry-run] would run the cloudflared connector (%s)" % CONNECTOR_NAME)
        return True
    token = api.call("GET", "/accounts/%s/cfd_tunnel/%s/token" % (account, tunnel_id))
    if not isinstance(token, str) or not token:
        die("could not fetch the tunnel token")
    if inside_container() and not dry_run:
        warn("running inside a container: the connector will stop when this container does, and the "
             "tunnel token will sit within reach of whatever runs here. Prefer running this script "
             "from your host shell.")
    if not shutil.which("podman"):
        warn("podman not found: run cloudflared yourself with this tunnel's token "
             "(use the `token` command), or install Podman.")
        return False
    inspect = run_podman(["inspect", "-f",
                          "{{.State.Running}}|{{range .Config.Env}}{{println .}}{{end}}", CONNECTOR_NAME])
    if inspect.returncode == 0:
        running, _, env_text = inspect.stdout.partition("|")
        same_token = ("TUNNEL_TOKEN=" + token) in env_text.splitlines()
        if same_token and running.strip() == "true":
            ok("connector '%s' is running" % CONNECTOR_NAME)
            return True
        if dry_run:
            info("[dry-run] would (re)start connector '%s'" % CONNECTOR_NAME)
            return True
        if same_token:
            run_podman(["start", CONNECTOR_NAME])
            changed("connector '%s'" % CONNECTOR_NAME, "started")
            return True
        run_podman(["rm", "-f", CONNECTOR_NAME])
    if dry_run:
        info("[dry-run] would run connector '%s' (%s)" % (CONNECTOR_NAME, image))
        return True
    env = dict(os.environ, TUNNEL_TOKEN=token)  # in the environment, not on the command line
    # --user root: in rootless Podman that is just your own user, and it avoids needing the image's
    # own user (cloudflared's is 65532) to be mappable, which it is not inside a nested container.
    r = run_podman(["run", "-d", "--name", CONNECTOR_NAME, "--restart=always", "--network=host",
                    "--user", "root", "-e", "TUNNEL_TOKEN", image, "tunnel", "--no-autoupdate", "run"], env=env)
    if r.returncode != 0:
        output = (r.stderr or r.stdout).strip()
        tail = "\n".join("      " + l for l in output.splitlines()[-3:] if l.strip())
        warn("could not start the connector '%s':\n%s" % (CONNECTOR_NAME, tail[:900]))
        if "UIDs or GIDs" in output or "user namespace" in output:
            warn("Podman cannot map this image's user. This usually means the script is running inside "
                 "a SwarmBox/nested container: run it from your host shell instead.")
        return False
    changed("connector '%s' (outbound only; no router port needed)" % CONNECTOR_NAME, "started")
    return True


# --------------------------------------------------------------------------- verification
class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **kw):
        return None


def check_protected(base_url, timeout=60):
    """Return ('protected'|'exposed'|'unknown', detail). Never follows redirects."""
    opener = urllib.request.build_opener(_NoRedirect)
    deadline = time.time() + timeout
    detail = "no answer"
    while True:
        status, location = None, ""
        try:
            req = urllib.request.Request(base_url, headers={"User-Agent": "swarmbox-cloudflare-setup"})
            with opener.open(req, timeout=10) as resp:
                status = resp.status
        except urllib.error.HTTPError as e:
            status, location = e.code, e.headers.get("Location", "") or ""
            e.close()
        except Exception as e:  # DNS not propagated yet, TLS not ready, ...
            detail = str(getattr(e, "reason", e))
        if status in (301, 302, 303, 307, 308) and ACCESS_HOST_MARK in location:
            return "protected", location.split("?")[0]
        if status == 200:
            return "exposed", "HTTP 200 without login"
        if status is not None:
            detail = "HTTP %s" % status
        if time.time() >= deadline:
            return "unknown", detail
        time.sleep(3)


# --------------------------------------------------------------------------- commands
def get_token():
    token = clean_token(os.environ.get("CLOUDFLARE_API_TOKEN", ""))
    if not token and sys.stdin.isatty():
        say(TOKEN_HELP)
        say()
        token = clean_token(getpass.getpass("Cloudflare API token (input hidden): "))
    if not token:
        die("set CLOUDFLARE_API_TOKEN (or run interactively).\n" + TOKEN_HELP)
    return token


def norm_name(value):
    return (value or "").strip().lower().rstrip(".") or None


def wanted_names(args, saved):
    """(domain or None, address or None) from the flags, the environment and the saved settings, before Cloudflare is asked.
    With neither, the address is asked: one name is enough, the zone is found from it."""
    domain = norm_name(args.domain or os.environ.get("SWARMBOX_WEB_DOMAIN"))
    host = norm_name(args.hostname)
    if not domain and not host:
        domain = norm_name(saved.get("domain"))
    if not domain and not host:
        host = norm_name(ask("Address of the Web Studio: a name on a domain of your Cloudflare account (e.g. web.example.com)"))
    if not domain and not host:
        die("give the address of the Web Studio, e.g. `swarmbox remote setup web.example.com` (or --domain example.com)")
    return domain, host


def is_zone(api, name):
    return bool(api.call("GET", "/zones", params={"name": name}))


def infer_zone(api, host):
    """The zone of the account that holds `host`: the name itself, else its parents, longest first."""
    labels = host.split(".")
    for i in range(len(labels) - 1):
        cand = ".".join(labels[i:])
        if is_zone(api, cand):
            return cand
    die("no domain of this Cloudflare account (or of this token's zones) holds '%s'. Add the domain to Cloudflare, or include "
        "its zone in the token's Zone Resources." % host)


def settle_names(api, args, saved, domain, host):
    """(zone, address): a --domain that is not a zone is the address (--domain web.example.com); a missing zone is found from the
    address. Sets args.hostname, so hostname_for serves exactly that name."""
    if domain and not host and not is_zone(api, domain):
        host, domain = domain, None
    if not domain:
        domain = infer_zone(api, host)
        if host != domain:
            info("the domain of %s is %s" % (host, domain))
    if host:
        args.hostname = host
    return domain, hostname_for(args, domain, saved)


def resolve_emails(args, saved):
    emails = args.email or os.environ.get("SWARMBOX_WEB_EMAIL") or ",".join(saved.get("emails") or []) \
        or ask("E-mails allowed to log in (comma separated)")
    return parse_emails(emails)


def hostname_for(args, domain, saved=None):
    saved = saved or {}
    host = args.hostname
    if not host and saved.get("hostname") and saved.get("name") == args.name:
        cand = str(saved["hostname"]).strip().lower()
        if cand == domain or cand.endswith("." + domain):
            host = cand  # the name this box was set up with; it is what `swarmbox url` prints
    host = (host or "%s.%s" % (args.name, domain)).strip().lower()
    if host != domain and not host.endswith("." + domain):
        die("hostname '%s' is not inside '%s'" % (host, domain))
    if host.count(".") > domain.count(".") + 1:
        warn("'%s' is more than one level below the domain: Cloudflare's free certificate only "
             "covers one level (name.%s)." % (host, domain))
    return host


def resolve_previews(args, domain, saved):
    """--previews / --no-previews, else what this box answered before, else asked once on a terminal (default yes), else off."""
    if args.previews:
        return True
    if args.no_previews:
        return False
    if "previews" in saved and saved.get("name") == args.name and saved.get("domain") == domain:
        return bool(saved["previews"])
    answer = ask("Also share the servers of the box as https://<N>.%s (previews)? It routes every name of %s that has "
                 "no record of its own to the box, behind the same login [Y/n]" % (domain, domain))
    if answer is None:
        return False
    return answer.strip().lower() in ("", "y", "yes", "s", "sim")


def box_previews_file(args):
    return os.path.join(args.box_state, "previews-host.json") if args.box_state else None


def tell_box(args, domain, previews, studio=None):
    """Adds (or removes) the preview domain where the box reads it (its state folder in the workspace: previews-host.json, its
    domains merged with those of swarmbox-preview by the Web Studio), so no step is needed inside the box. With it goes the
    Studio's own host (studio), which no preview name may take: hello.<domain> is a preview, the Studio's name never is.
    Every other key of the file (flat: the flat Studio hosts, docs/previews.md) is kept as it was. Never fatal."""
    path = box_previews_file(args)
    if not path:
        return
    try:
        current, hosts, data = [], [], {}
        if os.path.exists(path):
            with open(path) as f:
                data = json.load(f) or {}
            current = [d for d in data.get("domains") or [] if isinstance(d, str)]
            hosts = [h for h in data.get("studio") or [] if isinstance(h, str)]
        in_domain = lambda h: h == domain or h.endswith("." + domain)
        if previews:
            wanted = current if domain in current else current + [domain]
            want_hosts = hosts if not studio or studio in hosts else hosts + [studio]
        else:
            wanted = [d for d in current if d != domain]
            want_hosts = [h for h in hosts if not in_domain(h)]
        if wanted == current and want_hosts == hosts:
            if previews:
                ok("the box answers https://<N>.%s" % domain)
            return
        others = {k: v for k, v in data.items() if k not in ("domains", "studio")}
        if not wanted and not others:
            os.unlink(path)
        else:
            os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
            fd, tmp = tempfile.mkstemp(prefix="previews-host.json.", dir=os.path.dirname(path))
            with os.fdopen(fd, "w") as f:
                json.dump(dict(others, domains=wanted, **({"studio": want_hosts} if want_hosts else {})), f)
                f.write("\n")
            os.chmod(tmp, 0o644)
            os.replace(tmp, path)
        if previews:
            changed("the box answers https://<N>.%s" % domain, "told")
        else:
            changed("previews of %s in the box" % domain, "removed")
    except (OSError, ValueError, AttributeError) as e:
        warn("could not tell the box about the previews (%s): inside it run `swarmbox-preview domain %s %s`"
             % (e, "add" if previews else "rm", domain))


def resolve_mobile(args, domain, saved, existing):
    """--mobile / --no-mobile, else what this box answered before, else on when Cloudflare already has the application (a
    lost cloudflare.json must not take the phone's route away), else off. Never asked: the app is opt-in."""
    if args.mobile:
        return True
    if args.no_mobile:
        return False
    if "mobile" in saved and saved.get("name") == args.name and saved.get("domain") == domain:
        return bool(saved["mobile"]) or existing
    return existing


def box_mobile_file(args):
    return os.path.join(args.box_state, "mobile-access.json") if args.box_state else None


def tell_box_mobile(args, auth_domain, aud):
    """Writes (aud given) or removes the file the box's Web Studio reads to trust Access's assertion of the person
    (container/web/herdr/mobile-access.mjs): the team and the phone app's audience, so a phone paired behind the login
    keeps whose it is (the e-mail). Nothing secret. Never fatal: without it the phone still pairs, without the e-mail."""
    path = box_mobile_file(args)
    if not path:
        if aud:
            info("the box's state folder is unknown here: a phone pairs, but the box will not know whose it is")
        return
    try:
        if not aud:
            if os.path.exists(path):
                os.unlink(path)
                changed("the phone app's sign-in in the box", "removed")
            return
        data = {"team_domain": auth_domain, "aud": [aud]}
        try:
            with open(path) as f:
                if json.load(f) == data:
                    ok("the box knows whose a phone signed in with the e-mail code is")
                    return
        except (OSError, ValueError):
            pass
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        fd, tmp = tempfile.mkstemp(prefix="mobile-access.json.", dir=os.path.dirname(path))
        with os.fdopen(fd, "w") as f:
            json.dump(data, f)
            f.write("\n")
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
        changed("the box knows whose a phone signed in with the e-mail code is", "told")
    except OSError as e:
        warn("could not tell the box about the phone app's sign-in (%s): a phone pairs, without its e-mail" % e)


def check_mobile_gate(url, timeout=60):
    """('oauth'|'login-page'|'exposed'|'unknown', detail) for the phone app's API without a token: Managed OAuth answers 401
    with a WWW-Authenticate that names its metadata; a redirect is the browser's login page (Managed OAuth off)."""
    opener = urllib.request.build_opener(_NoRedirect)
    deadline = time.time() + timeout
    detail = "no answer"
    while True:
        status, headers = None, {}
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "swarmbox-cloudflare-setup", "Accept": "application/json"})
            with opener.open(req, timeout=10) as resp:
                status = resp.status
        except urllib.error.HTTPError as e:
            status, headers = e.code, e.headers
            e.close()
        except Exception as e:
            detail = str(getattr(e, "reason", e))
        if status == 401 and "resource_metadata" in (headers.get("WWW-Authenticate", "") or ""):
            return "oauth", "HTTP 401 with the sign-in's metadata"
        if status in (301, 302, 303, 307, 308) and ACCESS_HOST_MARK in (headers.get("Location", "") or ""):
            return "login-page", "a redirect to the login page"
        if status == 200:
            return "exposed", "HTTP 200 without a token"
        if status is not None:
            detail = "HTTP %s" % status
        if time.time() >= deadline:
            return "unknown", detail
        time.sleep(3)


def cmd_apply(args):
    saved = load_saved()
    want_domain, want_host = wanted_names(args, saved)
    emails = resolve_emails(args, saved)
    if not emails:
        die("--email is required: the addresses allowed to log in")
    if args.session is not None and not re.match(r"^\d+[mh]$", args.session):
        die("--session must look like 30m or 4h")
    global DRY
    DRY = args.dry_run or args.command == "status"
    api = Api(get_token(), dry_run=DRY)
    try:
        domain, host = settle_names(api, args, saved, want_domain, want_host)
    except CFError as e:
        die(explain(e, api.token))
    previews = resolve_previews(args, domain, saved)
    if previews and re.match(r"^(port)?\d+$", host.split(".")[0]):
        die("'%s' looks like a preview name (<N>.%s): pick another address for the Studio." % (host, domain))

    say("\nSwarmBox web terminal → https://%s%s" % (host, "   (dry run: nothing is changed)" if api.dry_run else ""))
    if previews:
        say("Previews             → https://<N>.%s (a port of the box registered with swarmbox-preview)" % domain)
    say()
    try:
        zone, account = step_zone(api, domain)
        team, auth_domain = step_org(api, account)
        mobile = resolve_mobile(args, domain, saved, find_app(api, account, mobile_host(host)) is not None)
        if mobile:
            info("phone app: https://%s%s, sign-in with the same e-mail code" % (host, MOBILE_PATH[:-1]))
        # Access first: the hostname must never be routable without a login in front of it.
        idp_id = step_idp(api, account)
        policy_id = step_policy(api, account, host, emails)
        aud, session = step_app(api, account, host, args.name, args.session, idp_id, policy_id,
                                saved.get("session"))
        maud = step_mobile_app(api, account, host, args.name, session, idp_id, policy_id) if mobile else None
        tunnel_id = step_tunnel(api, account, args.tunnel)
        step_route(api, account, tunnel_id, host, args.port, team, [aud] + ([maud] if maud else []))
        if not mobile:
            step_mobile_off(api, account, host)    # after the route, which no longer accepts its token
        step_dns(api, zone, host, tunnel_id)
        if previews:
            # the same steps for *.<domain>, in the same order (login before route), with a policy of its own
            whost = preview_host(domain)
            check_wildcard_owner(api, account, tunnel_id, domain, args.port)
            wpolicy = step_policy(api, account, whost, emails)
            waud, _ = step_app(api, account, whost, "%s previews" % args.name, session, idp_id, wpolicy)
            step_route(api, account, tunnel_id, whost, args.port, team, [waud])
            step_dns(api, zone, whost, tunnel_id)
        if not api.dry_run:
            save_config(domain, emails, args.tunnel, session, host, args.name, previews, mobile)  # before the connector, so a retry needs no flags
            tell_box(args, domain, previews, host)
            if mobile or args.no_mobile:
                tell_box_mobile(args, auth_domain, maud)
        connector_ok = True
        if not args.no_connector:
            image = args.connector_image or os.environ.get("SWARMBOX_CLOUDFLARED_IMAGE") or DEFAULT_CONNECTOR_IMAGE
            connector_ok = step_connector(api, account, tunnel_id, image, api.dry_run)
    except CFError as e:
        die(explain(e, api.token))

    exit_code = 0 if connector_ok else 3
    if not args.no_verify and not tunnel_id.startswith("<new"):
        say("\nChecking that the hostname asks for a login...")
        state, detail = check_protected("https://%s/" % host, timeout=args.verify_timeout)
        if state == "protected":
            ok("protected: unauthenticated visitors are redirected to %s" % detail)
        elif state == "exposed":
            warn("EXPOSED: https://%s answered %s. Remove it now: %s --yes"
                 % (host, detail, run_name("remove") + ("" if WRAPPED else " --name " + args.name)))
            exit_code = 2
        else:
            warn("could not confirm yet (%s). DNS/certificates can take a minute: try "
                 "`%s` shortly." % (detail, run_name("status")))
        if previews and exit_code == 0:
            state, detail = check_protected("https://1.%s/" % domain, timeout=args.verify_timeout)
            if state == "protected":
                ok("previews protected: https://<N>.%s asks for the same login" % domain)
            elif state == "exposed":
                warn("EXPOSED: https://1.%s answered %s. Remove the previews now: %s --previews --yes"
                     % (domain, detail, run_name("remove")))
                exit_code = 2
            else:
                warn("could not confirm the previews yet (%s)." % detail)
        if mobile and exit_code == 0:
            state, detail = check_mobile_gate("https://%s/m/v1/meta" % host, timeout=args.verify_timeout)
            if state == "oauth":
                ok("phone app: https://%s/m/v1 asks for the sign-in a phone can do (Managed OAuth)" % host)
            elif state == "exposed":
                warn("EXPOSED: https://%s/m/v1/meta answered %s. Turn the phone app off now: %s --no-mobile"
                     % (host, detail, run_name("apply")))
                exit_code = 2
            elif state == "login-page":
                warn("phone app: https://%s/m/v1 still answers with the browser's login page, so the app cannot sign in. "
                     "Managed OAuth can take a minute; run `%s` shortly." % (host, run_name("status")))
            else:
                warn("could not confirm the phone app's sign-in yet (%s)." % detail)
    if exit_code == 3 and not api.dry_run:
        say("\nCloudflare is configured and the hostname is protected by the login, but the connector is "
            "not running, so the page will not load yet. Fix the problem above and run this command "
            "again (it only retries what is missing), or use --no-connector to run cloudflared yourself.\n")
    elif exit_code == 0 and not api.dry_run:
        say("\nDone. Open the URL:")
        say("  https://%s   (log in with the e-mail code; `swarmbox url` prints it again)" % host)
        if previews:
            say("  https://<N>.%s       a server of the box, once `swarmbox-preview <N>` shares it" % domain)
        if mobile:
            say("  In the SwarmBox app on your phone: Connect to a box, type %s, and sign in with the e-mail code" % host)
        if not os.environ.get("SWARMBOX_REMOTE_WRAPPED"):   # `swarmbox remote setup` says these itself, after its own offer
            say("\nTo have `swarmbox` bring the tunnel up on every entry without any API token, get the tunnel's "
                "own token now (this still needs the API token), keep it on the host, and then delete the API token:\n"
                '  export SWARMBOX_CLOUDFLARE_TUNNEL_TOKEN="$(./%s token)"' % os.path.basename(sys.argv[0]))
            say("Delete the API token now: %s\n" % TOKENS_PAGE)
    return exit_code


def cmd_remove(args):
    saved = load_saved()
    want_domain, want_host = wanted_names(args, saved)
    global DRY
    DRY = args.dry_run
    api = Api(get_token(), dry_run=DRY)
    try:
        domain, box_host = settle_names(api, args, saved, want_domain, want_host)
    except CFError as e:
        die(explain(e, api.token))
    # --previews removes only the wildcard; a plain remove takes the box's name and, when they route to its port, its previews
    hosts = [preview_host(domain)] if args.previews else [box_host, preview_host(domain)]
    host = hosts[0] if args.previews else box_host
    if not args.yes:
        answer = ask("Remove the SwarmBox web access for https://%s? [y/N]" % host)
        if not answer or answer.lower() not in ("y", "yes"):
            die("aborted (use --yes to skip the question)")
    say("\nRemoving https://%s\n" % host)
    tunnel_seen, remaining = False, []
    try:
        zone, account = step_zone(api, domain)
        if not args.previews and not wildcard_is_ours(api, account, args.tunnel, domain, args.port):
            hosts = [box_host]
        for host in hosts:
            seen, remaining = remove_host(api, zone, account, args.tunnel, host)
            tunnel_seen = tunnel_seen or seen
    except CFError as e:
        die(explain(e, api.token))
    if not DRY and (args.previews or preview_host(domain) in hosts):
        tell_box(args, domain, False)
    if not DRY and not args.previews:
        tell_box_mobile(args, None, None)
    if args.previews:
        saved_now = load_saved()
        if saved_now.get("previews") and saved_now.get("domain") == domain and not DRY:
            save_config(saved_now["domain"], saved_now.get("emails") or [], saved_now.get("tunnel") or args.tunnel,
                        saved_now.get("session"), saved_now.get("hostname"), saved_now.get("name"), False)
        say("\nDone. The previews of %s are gone; https://%s is untouched." % (domain, box_host))
        return 0
    if tunnel_seen and not remaining:
        step_connector_off(DRY)
        say("\nDone. The tunnel itself was left in place (delete it in the Cloudflare dashboard if you want).")
    elif tunnel_seen:
        say("\nDone. The tunnel and the '%s' connector are still used by: %s." % (CONNECTOR_NAME, ", ".join(remaining)))
    else:
        say("\nDone. The tunnel and the '%s' connector were left in place (the tunnel was not found here)." % CONNECTOR_NAME)
    return 0


def wildcard_is_ours(api, account, tunnel_name, domain, port):
    for t in api.call("GET", "/accounts/%s/cfd_tunnel" % account,
                      params={"name": tunnel_name, "is_deleted": "false"}) or []:
        if t.get("name") != tunnel_name or t.get("config_src") == "local":
            continue
        path = "/accounts/%s/cfd_tunnel/%s/configurations" % (account, t["id"])
        for r in ((api.call("GET", path) or {}).get("config") or {}).get("ingress") or []:
            if r.get("hostname") == preview_host(domain):
                return r.get("service") == "http://localhost:%d" % port
    return False


def remove_host(api, zone, account, tunnel_name, host):
    """Takes one hostname away, route first and login last. Returns (tunnel seen, the hostnames still routed)."""
    tunnel_seen, remaining = False, []
    # Reverse order of apply: take the route away first, the login last.
    records = api.call("GET", "/zones/%s/dns_records" % zone, params={"name": host}) or []
    for r in records:
        if r.get("type") == "CNAME" and str(r.get("content", "")).endswith(".cfargotunnel.com"):
            api.call("DELETE", "/zones/%s/dns_records/%s" % (zone, r["id"]))
            changed("DNS %s" % host, "removed")
    for t in api.call("GET", "/accounts/%s/cfd_tunnel" % account,
                      params={"name": tunnel_name, "is_deleted": "false"}) or []:
        if t.get("name") != tunnel_name or t.get("config_src") == "local":
            continue
        path = "/accounts/%s/cfd_tunnel/%s/configurations" % (account, t["id"])
        config = (api.call("GET", path) or {}).get("config") or {}
        rest = [r for r in config.get("ingress") or [] if r.get("hostname") != host]
        tunnel_seen = True
        remaining += [r["hostname"] for r in rest if r.get("hostname")]
        if len(rest) != len(config.get("ingress") or []):
            config["ingress"] = rest if any(r.get("hostname") for r in rest) \
                else [{"service": "http_status:404"}]
            api.call("PUT", path, {"config": config})
            changed("route for %s" % host, "removed")
    for a in api.paged("/accounts/%s/access/apps" % account, {"domain": host}):
        if a.get("domain") == host:
            api.call("DELETE", "/accounts/%s/access/apps/%s" % (account, a["id"]))
            changed("Access application for %s" % host, "removed")
    step_mobile_off(api, account, host)    # the phone app's, before the policy it shares
    for p in api.paged("/accounts/%s/access/policies" % account):
        if p.get("name") == "SwarmBox %s" % host:
            api.call("DELETE", "/accounts/%s/access/policies/%s" % (account, p["id"]))
            changed("policy for %s" % host, "removed")
    return tunnel_seen, remaining


def cmd_token(args):
    """Print ONLY the tunnel's own token on stdout (everything else goes to stderr), for
    export SWARMBOX_CLOUDFLARE_TUNNEL_TOKEN="$(./cloudflare-setup.py token)"."""
    saved = load_saved()
    want_domain, want_host = wanted_names(args, saved)
    api = Api(get_token())
    try:
        domain, _ = settle_names(api, args, saved, want_domain, want_host)
        _zone, account = find_zone(api, domain)
        tunnels = [t for t in api.call("GET", "/accounts/%s/cfd_tunnel" % account,
                                       params={"name": args.tunnel, "is_deleted": "false"}) or []
                   if t.get("name") == args.tunnel]
        if not tunnels:
            die("tunnel '%s' does not exist in this account yet: run this script once without a command "
                "to create it." % args.tunnel)
        token = api.call("GET", "/accounts/%s/cfd_tunnel/%s/token" % (account, tunnels[0]["id"]))
    except CFError as e:
        die(explain(e, api.token))
    if not isinstance(token, str) or not token:
        die("could not fetch the tunnel token")
    print(token)
    print("(That is the tunnel's own token: it can only connect a connector to this tunnel, it cannot change "
          "anything in your Cloudflare account. The API token you just used can be deleted now.)", file=sys.stderr)
    return 0


class WrappedParser(argparse.ArgumentParser):
    """Under `swarmbox remote`: a usage error is one line and where to look, as in every command of the box."""
    def error(self, message):
        self.exit(2, "%s: %s\ntry: %s --help\n" % (self.prog, message, self.prog))


def build_parser():
    if WRAPPED:
        return build_wrapped_parser()
    p = argparse.ArgumentParser(
        prog=os.path.basename(sys.argv[0]),
        description="Provision Cloudflare access (Tunnel + Access with e-mail one-time code) "
                    "for a SwarmBox web terminal. Idempotent: safe to run again.",
        epilog=TOKEN_HELP.replace("%", "%%") + "\n\nExamples:\n"
               "  export CLOUDFLARE_API_TOKEN=...   # or just run it and paste when asked\n"
               "  %(prog)s web.example.com --email you@example.com   # the zone (example.com) is found from the address\n"
               "  %(prog)s --mobile                 # also the SwarmBox phone app (sign-in with the e-mail code)\n"
               "  %(prog)s --dry-run                # show what would change (read-only)\n"
               "  %(prog)s status                   # read-only report + login check\n"
               "  %(prog)s token                    # print ONLY the tunnel token (for SWARMBOX_CLOUDFLARE_TUNNEL_TOKEN)\n"
               "  %(prog)s remove --name " + DEFAULT_NAME + " --yes",
        formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("command", nargs="?", default="apply",
                   help="apply (default), status (read-only), remove, token (print only the tunnel token)")
    add_options(p)
    return p


def build_wrapped_parser():
    """The parser of `swarmbox remote WORD`: the host gives the command word first, so it is hidden from the help."""
    word = WRAPPED if WRAPPED in WRAPPED_WORDS.values() else "setup"
    prog = "swarmbox remote " + word
    p = WrappedParser(
        prog=prog,
        usage="%(prog)s [address] [options]" if word == "setup" else "%(prog)s [options]",
        description={"setup": "Set up remote access to the Web Studio through Cloudflare (Tunnel + Access with an e-mail "
                              "one-time code). Safe to run again.",
                     "status": "Report the remote access of this box (read-only), and check that the login is asked for.",
                     "off": "Take the remote access of this box away (its hostname, its login and, when no box uses the "
                            "tunnel any longer, the tunnel).",
                     "token": "Print only the tunnel's own token, for SWARMBOX_CLOUDFLARE_TUNNEL_TOKEN."}[word],
        epilog=TOKEN_HELP.replace("%", "%%") + "\n\nExamples:\n"
               "  swarmbox remote setup web.example.com --email you@example.com\n"
               "  swarmbox remote setup --mobile      # also the SwarmBox phone app (sign-in with the e-mail code)\n"
               "  swarmbox remote setup --dry-run     # show what would change (read-only)\n"
               "  swarmbox remote status              # read-only report + login check\n"
               "  swarmbox remote off --yes",
        formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("command", help=argparse.SUPPRESS)
    add_options(p)
    return p


def add_options(p):
    p.add_argument("address", nargs="?",
                   help="the address of the Web Studio, e.g. web.example.com: its domain (the Cloudflare zone) is found from it")
    p.add_argument("--domain", help="the Cloudflare zone, e.g. example.com; given an address instead (web.example.com), serves "
                                    "that (env SWARMBOX_WEB_DOMAIN; remembered)")
    p.add_argument("--email", help="comma-separated e-mails allowed to log in (env SWARMBOX_WEB_EMAIL; remembered)")
    p.add_argument("--name", default=DEFAULT_NAME, help="container name; hostname is <name>.<domain> (default: %s)" % DEFAULT_NAME)
    p.add_argument("--hostname", help="serve exactly this hostname instead of <name>.<domain> (e.g. tty.example.com)")
    p.add_argument("--port", type=int, default=7681, help="host port of the web terminal (default: 7681)")
    p.add_argument("--session", default=None,
                   help="login session length, e.g. 30m, 4h. Default: keep the configured value; 4h on a first setup")
    p.add_argument("--tunnel", default=DEFAULT_NAME, help="tunnel name, shared by all hostnames (default: %s)" % DEFAULT_NAME)
    p.add_argument("--dry-run", action="store_true", help="only read from Cloudflare; show what would change")
    p.add_argument("--no-connector", action="store_true", help="do not run cloudflared with Podman")
    p.add_argument("--connector-image", default=None,
                   help="cloudflared image (default: env SWARMBOX_CLOUDFLARED_IMAGE, else %s)" % DEFAULT_CONNECTOR_IMAGE)
    p.add_argument("--no-verify", action="store_true", help="skip the final login check")
    p.add_argument("--verify-timeout", type=int, default=60, help=argparse.SUPPRESS)
    p.add_argument("--previews", action="store_true",
                   help="also route *.<domain> to the web port, behind the same login: 3030.<domain> is port 3030 of "
                        "the box once swarmbox-preview registers it (remembered); "
                        + ("with off: take only the previews away" if WRAPPED else "with remove: remove only the previews"))
    p.add_argument("--no-previews", action="store_true", help="no previews, and do not ask (%s)" % ("setup" if WRAPPED else "apply"))
    p.add_argument("--mobile", action="store_true",
                   help="also let the SwarmBox phone app in: <name>.<domain>/m/* behind the same login, with Managed OAuth so "
                        "the app signs in with the e-mail code and pairs (remembered)")
    p.add_argument("--no-mobile", action="store_true", help="take the phone app's access away (%s)" % ("setup" if WRAPPED else "apply"))
    p.add_argument("--box-state", help=argparse.SUPPRESS)  # the box's state folder in its workspace (set by `swarmbox remote`)
    p.add_argument("-y", "--yes", action="store_true",
                   help="do not ask for confirmation (%s)" % ("off" if WRAPPED else "remove"))


IMAGE_REF_RE = re.compile(r"^[A-Za-z0-9._/:@][A-Za-z0-9._/:@-]*$")


def check_connector_image(args):
    """The image is a bare argument of `podman run`: a leading '-' would be read as an option (security review SR-01)."""
    image = args.connector_image or os.environ.get("SWARMBOX_CLOUDFLARED_IMAGE")
    if image and not IMAGE_REF_RE.match(image):
        die("the connector image '%s' is not an image reference (letters, digits and . _ / : @ - only, "
            "not starting with '-')" % image)


COMMANDS = ("apply", "status", "remove", "token")


def main(argv=None):
    parser = build_parser()
    args = parser.parse_intermixed_args(argv)
    if args.command not in COMMANDS:
        if args.address is not None or "." not in args.command:
            parser.error("unknown command '%s' (apply, status, remove, token; or an address such as web.example.com)" % args.command)
        args.command, args.address = "apply", args.command      # `cloudflare-setup.py web.example.com`
    if args.address is not None:
        if args.hostname and norm_name(args.hostname) != norm_name(args.address):
            parser.error("give the address once: either %s or --hostname %s" % (args.address, args.hostname))
        args.hostname = args.address
    if args.mobile and args.no_mobile:
        parser.error("--mobile and --no-mobile: give one")
    if not 1 <= args.port <= 65535:
        die("--port must be 1-65535")
    if args.command != "token":
        check_connector_image(args)
    if args.command == "remove":
        return cmd_remove(args)
    if args.command == "token":
        return cmd_token(args)
    return cmd_apply(args)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
