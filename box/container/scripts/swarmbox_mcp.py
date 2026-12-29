"""swarmbox-mcp: the box's MCP servers (docs/mcp.md). The registry, the list every agent gets, secrets, OAuth, tests and the launcher.

  swarmbox-mcp [generate] [--output FILE]   write the box's list (default FILE: $SB_DATA_DIR/mcp-servers.json); serve runs it at start
  swarmbox-mcp sync                         generate, then give the list to every agent of the box (swarmbox-addon prepare --mcp)
  swarmbox mcp list [--json]                every server: where it comes from, its transport, auth, secrets, state and last test
  swarmbox mcp list [--json]             well-known servers the Web Studio offers to add
  swarmbox mcp add NAME (--command CMD [--arg A]... | --url URL) [options]   a server of the user (see add --help); --json: a spec on stdin
  swarmbox mcp edit NAME --json             change a server: {"config": {field: value or null}, "secrets": {KEY: value or null}} on stdin
  swarmbox mcp remove NAME                  remove a server of the user, its secrets and its tokens (one of the image: disable it)
  swarmbox mcp enable|disable NAME
  swarmbox mcp secret NAME KEY [--unset]    set a secret of NAME (the value on standard input), used as ${secret:KEY} in env or headers
  swarmbox mcp login NAME [--redirect-uri URI] [--json]    OAuth: the authorization URL; without --json, paste where the browser landed
  swarmbox-mcp login-finish (--url URL | --state S (--code C [--iss I] | --error E))  [--json]
  swarmbox mcp logout NAME                  revoke and forget the server's tokens
  swarmbox mcp test NAME [--json]           start the server as an agent would, initialize, list its tools; the result is kept
  swarmbox mcp probe URL [--json]     before adding a remote server: can the box reach it, and how does it sign in
  swarmbox-mcp run NAME                     the server on standard input and output, as the agents start it (secrets, OAuth, HTTP bridge)

Where things are: the image registry /etc/swarmbox/mcp/<name>/config.json and the user's $SB_CONFIG_DIR/mcp/<name>/config.json, merged
field by field (the user's field wins); secrets in $SB_DATA_DIR/mcp/secrets/<name>.json and OAuth state in $SB_DATA_DIR/mcp/auth/ (0600,
never in an agent's configuration); the last test of each server in $SB_STATE_DIR/mcp/tests/<name>.json.

A server for every agent goes to mcp-servers.json; one that names `agents` goes only to theirs, in mcp-agents/<agent>.json beside it (with
the servers of every agent). A server that is not ready (a secret missing, OAuth not connected) is left out of both until it is.

Exit codes: 0 done, 1 failed (generate: written, but a server was skipped), 2 usage or nothing written.
Test-only variables: SWARMBOX_TEST_MCP_DIR (the image registry), SWARMBOX_TEST_ADDON_BIN (swarmbox-addon for sync), SWARMBOX_TEST_HOSTS
(the hosts file read for host access).
"""
import argparse
import contextlib
import hashlib
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import threading
import queue
import time
import urllib.parse

import swarmbox_mcp_remote as remote

NAME_RE = re.compile(r"^[a-z0-9][a-z0-9_-]{0,47}$")
AGENT_RE = re.compile(r"^[a-z0-9][a-z0-9_-]{0,31}$")
KEY_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]{0,63}$")
SECRET_REF = re.compile(r"\$\{secret:([A-Za-z_][A-Za-z0-9_]{0,63})\}")
HEADER_RE = re.compile(r"^[A-Za-z0-9!#$%&'*+.^_`|~-]{1,64}$")
# what the box reads of a config.json and never gives an agent
BOX_FIELDS = ("browserUrlArgs", "enabled", "lazy", "description", "title", "agents", "auth", "url", "headers", "transport", "catalog",
              "docs")
TEST_TIMEOUT = 45
PROTOCOL = "2025-06-18"
FIELDS = {
    "title": str, "description": str, "docs": str, "catalog": str,
    "command": str, "args": list, "env": dict, "lazy": bool, "browserUrlArgs": list,
    "url": str, "transport": str, "headers": dict, "auth": dict,
    "agents": list, "enabled": bool,
}

# Well-known servers (the Web Studio's "Add server"): what each needs. `auth`: oauth (Connect in the browser), token (a secret sent in
# `header` as `prefix` + value) or none; `secret`: the secret's key; `optional`: the token can be left empty.
CATALOG = [
    {"id": "github", "title": "GitHub", "url": "https://api.githubcopilot.com/mcp/", "auth": "token", "header": "Authorization",
     "prefix": "Bearer ", "secret": "GITHUB_TOKEN", "docs": "https://github.com/github/github-mcp-server",
     "description": "Repositories, issues, pull requests, Actions and code search",
     "tokenHint": "A GitHub personal access token (fine-grained, with the repositories and permissions the agents may use)"},
    {"id": "linear", "title": "Linear", "url": "https://mcp.linear.app/mcp", "auth": "oauth",
     "docs": "https://linear.app/docs/mcp", "description": "Issues, projects and cycles"},
    {"id": "notion", "title": "Notion", "url": "https://mcp.notion.com/mcp", "auth": "oauth",
     "docs": "https://developers.notion.com/docs/mcp", "description": "Pages, databases and search of a workspace"},
    {"id": "sentry", "title": "Sentry", "url": "https://mcp.sentry.dev/mcp", "auth": "oauth",
     "docs": "https://docs.sentry.io/product/sentry-mcp/", "description": "Errors, issues and releases"},
    {"id": "stripe", "title": "Stripe", "url": "https://mcp.stripe.com", "auth": "oauth",
     "docs": "https://docs.stripe.com/mcp", "description": "Payments, customers and the Stripe docs"},
    {"id": "context7", "title": "Context7", "url": "https://mcp.context7.com/mcp", "auth": "token", "optional": True,
     "header": "CONTEXT7_API_KEY", "prefix": "", "secret": "CONTEXT7_API_KEY", "docs": "https://github.com/upstash/context7",
     "description": "Current documentation of libraries and frameworks",
     "tokenHint": "Optional: an API key raises the rate limits"},
    {"id": "deepwiki", "title": "DeepWiki", "url": "https://mcp.deepwiki.com/mcp", "auth": "none",
     "docs": "https://docs.devin.ai/work-with-devin/deepwiki-mcp", "description": "Questions about any public GitHub repository"},
    {"id": "cloudflare-docs", "title": "Cloudflare Docs", "url": "https://docs.mcp.cloudflare.com/mcp", "auth": "none",
     "docs": "https://github.com/cloudflare/mcp-server-cloudflare", "description": "Search of the Cloudflare documentation"},
]


def catalog_config(entry, args):
    """`swarmbox mcp add <catalog id>` with no --url or --command: the catalog's server, as the Web Studio adds it. A token server's
    secret is asked for (an optional one may be left empty: then no header is sent)."""
    cfg = {"url": entry["url"], "description": entry["description"]}
    if entry["auth"] == "oauth":
        cfg["auth"] = {"type": "oauth"}
    elif entry["auth"] == "token":
        key = entry["secret"]
        if entry.get("optional") and key not in args.secret:
            value = read_secret_value("value of %s (optional, Enter to skip): " % key)
            if not value:
                return cfg
            args.preset = {key: value}
        elif key not in args.secret:
            args.secret.append(key)
        cfg["headers"] = {entry["header"]: entry["prefix"] + "${secret:%s}" % key}
    return cfg


class Fail(Exception):
    """a refusal for a person: exit 1 (or 2 for usage) with this message"""

    def __init__(self, message, code=1, error="failed"):
        super().__init__(message)
        self.code, self.error = code, error


# ---- folders -----------------------------------------------------------------------------------------------------------------------
def program(name):
    """The path of one of the box's own programs: the agents that start it do not have it on their PATH."""
    return os.path.join(os.environ.get("SWARMBOX_BIN_DIR") or "/usr/local/lib/swarmbox/bin", name)


def _xdg(var, default):
    v = os.environ.get(var, "")
    v = v if v.startswith("/") else default
    return v.rstrip("/") if v != "/" else v


class Dirs:
    def __init__(self):
        home = os.environ.get("HOME", "")
        self.config = _xdg("XDG_CONFIG_HOME", home + "/.config") + "/swarmbox"
        self.data = _xdg("XDG_DATA_HOME", home + "/.local/share") + "/swarmbox"
        self.state = _xdg("XDG_STATE_HOME", home + "/.local/state") + "/swarmbox"
        self.image = os.environ.get("SWARMBOX_TEST_MCP_DIR") or "/etc/swarmbox/mcp"
        self.user = os.path.join(self.config, "mcp")
        self.secrets = os.path.join(self.data, "mcp", "secrets")
        self.auth = os.path.join(self.data, "mcp", "auth")
        self.tests = os.path.join(self.state, "mcp", "tests")
        self.out = os.path.join(self.data, "mcp-servers.json")


# ---- the registry ------------------------------------------------------------------------------------------------------------------
def read_object(path):
    """(dict, None) or (None, warning)"""
    try:
        with open(path) as f:
            v = json.load(f)
    except OSError as e:
        return None, "%s cannot be read: %s" % (path, e.strerror)
    except ValueError:
        return None, "%s is not a JSON object: ignored" % path
    if not isinstance(v, dict):
        return None, "%s is not a JSON object: ignored" % path
    return v, None


def server_names(d):
    names = set()
    for base in (d.image, d.user):
        try:
            entries = os.listdir(base)
        except OSError:
            continue
        for n in entries:
            if not n.startswith(".") and os.path.isfile(os.path.join(base, n, "config.json")):
                names.add(n)
    return sorted(names)


class Server:
    def __init__(self, d, name):
        self.d, self.name = d, name
        self.warnings = []
        self.image_cfg = self.user_cfg = None
        ip = os.path.join(d.image, name, "config.json")
        up = os.path.join(d.user, name, "config.json")
        if os.path.isfile(ip):
            self.image_cfg, w = read_object(ip)
            if w:
                self.warnings.append(w)
        if os.path.isfile(up):
            self.user_cfg, w = read_object(up)
            if w:
                self.warnings.append(w)
        self.cfg = dict(self.image_cfg or {}, **(self.user_cfg or {}))

    @property
    def exists(self):
        return self.image_cfg is not None or self.user_cfg is not None

    @property
    def source(self):
        if self.image_cfg is not None and self.user_cfg is not None:
            return "image+user"
        return "image" if self.image_cfg is not None else "user"

    @property
    def enabled(self):
        return self.cfg.get("enabled") is not False

    @property
    def remote(self):
        return isinstance(self.cfg.get("url"), str) and bool(self.cfg["url"])

    @property
    def kind(self):
        if self.remote:
            return "sse" if self.cfg.get("transport") == "sse" else "http"
        return "stdio"

    @property
    def oauth(self):
        a = self.cfg.get("auth")
        return isinstance(a, dict) and a.get("type") == "oauth"

    def problem(self):
        """why the server cannot run at all (a broken config), else None"""
        if self.remote:
            if not re.match(r"^https?://[^\s/]+", self.cfg["url"]):
                return "its url is not an http(s) URL"
            return None
        c = self.cfg.get("command")
        if not isinstance(c, str) or not c:
            return "it has no command"
        return None

    # -- secrets
    def secret_path(self):
        return os.path.join(self.d.secrets, self.name + ".json")

    def secret_values(self):
        v = remote.read_json(self.secret_path(), {})
        return v if isinstance(v, dict) else {}

    def secret_keys(self):
        """every ${secret:KEY} the config uses, in order"""
        keys = []
        for section in ("env", "headers"):
            vals = self.cfg.get(section)
            if isinstance(vals, dict):
                for v in vals.values():
                    keys += SECRET_REF.findall(str(v))
        a = self.cfg.get("auth")
        if isinstance(a, dict):
            for k in ("clientId", "clientSecret"):
                keys += SECRET_REF.findall(str(a.get(k) or ""))
        return list(dict.fromkeys(keys))

    def missing_secrets(self):
        have = self.secret_values()
        return [k for k in self.secret_keys() if not have.get(k)]

    def resolve(self, value, have=None):
        have = self.secret_values() if have is None else have
        return SECRET_REF.sub(lambda m: str(have.get(m.group(1), "")), str(value))

    def resolved(self, section):
        vals = self.cfg.get(section)
        if not isinstance(vals, dict):
            return {}
        have = self.secret_values()
        return {str(k): self.resolve(v, have) for k, v in vals.items()}

    # -- OAuth
    def oauth_client(self):
        a = self.cfg.get("auth") if isinstance(self.cfg.get("auth"), dict) else {}
        opts = {"scopes": a.get("scopes") if isinstance(a.get("scopes"), list) else None}
        if a.get("clientId"):
            opts["clientId"] = self.resolve(a["clientId"])
            if a.get("clientSecret"):
                opts["clientSecret"] = self.resolve(a["clientSecret"])
        return remote.OAuth(self.d.auth, self.name, self.cfg.get("url", ""), opts, self.resolved("headers"))

    def state(self):
        if not self.enabled:
            return "disabled"
        if self.problem():
            return "invalid"
        if self.missing_secrets():
            return "needs_secret"
        if self.oauth and self.oauth_client().state() != "connected":
            return "needs_login"
        return "ready"

    def needs_launcher(self):
        """the agents start it through `swarmbox-mcp run` (an HTTP server, or secrets to put in its environment)"""
        return self.remote or bool(self.secret_keys())

    def agents(self):
        a = self.cfg.get("agents")
        if not isinstance(a, list):
            return None
        return [x for x in a if isinstance(x, str) and AGENT_RE.match(x)]

    def browser_wrap(self, argv, shared):
        """in the shared browser mode a browser client (a server with browserUrlArgs) is run by `swarmbox-browser mcp`, which starts
        the box's Chromium first (docs/browser.md)"""
        if shared and isinstance(self.cfg.get("browserUrlArgs"), list):
            return [program("swarmbox-browser"), "mcp", "--"] + argv
        return argv

    def entry(self, browser_url="", shared=False):
        """what an agent gets: {command, args, env}"""
        if self.needs_launcher():
            e = {"command": program("swarmbox-mcp"), "args": ["run", self.name]}
            if not self.remote and self.cfg.get("lazy") is True:
                # swarmbox-mcp-lazy caches the discovery answers per command line: the config's hash makes a changed server a new entry
                rev = hashlib.sha256(json.dumps(self.cfg, sort_keys=True).encode()).hexdigest()[:12]
                e = {"command": program("swarmbox-mcp-lazy"), "args": [program("swarmbox-mcp"), "run", self.name, "--rev", rev]}
            return e
        e = {k: v for k, v in self.cfg.items() if k not in BOX_FIELDS}
        if browser_url and isinstance(self.cfg.get("browserUrlArgs"), list):
            e["args"] = [str(a).replace("${BROWSER_URL}", browser_url) for a in self.cfg["browserUrlArgs"]]
        wrapped = self.browser_wrap([e["command"]] + [str(a) for a in e.get("args") or []], shared)
        e["command"], e["args"] = wrapped[0], wrapped[1:]
        if not e["args"]:
            del e["args"]
        if self.cfg.get("lazy") is True:
            e["args"] = [e["command"]] + list(e.get("args") or [])
            e["command"] = program("swarmbox-mcp-lazy")
        return e

    def argv(self, browser_url="", shared=False):
        """the stdio server's own command line (run): browserUrlArgs applied, never lazy"""
        args = self.cfg.get("args") if isinstance(self.cfg.get("args"), list) else []
        if browser_url and isinstance(self.cfg.get("browserUrlArgs"), list):
            args = [str(a).replace("${BROWSER_URL}", browser_url) for a in self.cfg["browserUrlArgs"]]
        return self.browser_wrap([self.cfg["command"]] + [str(a) for a in args], shared)

    def last_test(self):
        v = remote.read_json(os.path.join(self.d.tests, self.name + ".json"))
        return v if isinstance(v, dict) else None

    def describe(self):
        st = self.state()
        out = {
            "name": self.name, "title": self.cfg.get("title") or "", "description": self.cfg.get("description") or "",
            "docs": self.cfg.get("docs") or "", "catalog": self.cfg.get("catalog") or "",
            "source": self.source, "enabled": self.enabled, "kind": self.kind, "state": st,
            "problem": self.problem() or "", "lazy": self.cfg.get("lazy") is True,
            "agents": self.agents(), "removable": self.image_cfg is None,
            "auth": "oauth" if self.oauth else ("headers" if self.remote and self.cfg.get("headers") else "none"),
            "secrets": [{"key": k, "set": k not in self.missing_secrets()} for k in self.secret_keys()],
            "config": {k: v for k, v in self.cfg.items() if k in FIELDS},
            "warnings": self.warnings, "test": self.last_test(),
        }
        if self.remote:
            out["url"] = self.cfg["url"]
        else:
            out["command"] = self.cfg.get("command") or ""
            out["args"] = self.cfg.get("args") if isinstance(self.cfg.get("args"), list) else []
        if self.oauth:
            o = self.oauth_client()
            t = o.tokens() or {}
            out["oauth"] = {"state": o.state(), "scope": t.get("scope") or "", "expires_at": t.get("expires_at"),
                            "refreshable": bool(t.get("refresh_token")), "issuer": (o.load().get("metadata") or {}).get("issuer") or ""}
        return out


def get_server(d, name, must_exist=True):
    if not NAME_RE.match(name or ""):
        raise Fail("%r is not a server name: lowercase letters, digits, - and _, at most 48" % name, 2, "bad_name")
    s = Server(d, name)
    if must_exist and not s.exists:
        raise Fail("there is no MCP server named %s" % name, 1, "not_found")
    return s


# ---- generate and sync -------------------------------------------------------------------------------------------------------------
def write_json_atomic(path, doc, mode=None):
    d = os.path.dirname(path) or "."
    os.makedirs(d, exist_ok=True)
    tmp = "%s.tmp.%d" % (path, os.getpid())
    try:
        with open(tmp, "w") as f:
            json.dump(doc, f, indent=2)
            f.write("\n")
        if mode is not None:
            os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp)
        raise


def browser_target(d):
    """(the browser URL of the browser clients, shared): a remote browser (SWARMBOX_BROWSER_URL) wins; else, in the shared mode of
    $SB_CONFIG_DIR/browser.json (the default: no file, or any mode but "isolated"), the box's own Chromium on 127.0.0.1
    (swarmbox-browser); in the isolated mode none (each server starts its own)"""
    remote_url = os.environ.get("SWARMBOX_BROWSER_URL", "")
    if remote_url:
        return remote_url, False
    cfg, _ = read_object(os.path.join(d.config, "browser.json"))
    if not isinstance(cfg, dict):
        cfg = {}
    if cfg.get("mode") == "isolated":
        return "", False
    port = cfg.get("port")
    if not (isinstance(port, int) and not isinstance(port, bool) and 1024 <= port <= 65535):
        port = 9222
    return "http://127.0.0.1:%d" % port, True


def generate(d, out=None, log=sys.stderr):
    out = out or d.out
    browser, shared = browser_target(d)
    warned = False
    common, scoped = {}, {}
    for name in server_names(d):
        s = Server(d, name)
        for w in s.warnings:
            log.write("swarmbox-mcp: %s\n" % w)
            warned = True
        if not s.exists or not s.enabled:
            continue
        p = s.problem()
        if p:
            log.write("swarmbox-mcp: server %s has no %s: skipped\n" % (name, "usable url" if s.remote else "command"))
            warned = True
            continue
        if s.state() != "ready":   # a secret missing, or OAuth not connected: it comes when it is ready (sync)
            continue
        e = s.entry(browser, shared)
        agents = s.agents()
        if agents is None:
            common[name] = e
        else:
            for a in agents:
                scoped.setdefault(a, {})[name] = e
    try:
        write_json_atomic(out, {"mcpServers": common})
    except OSError:
        log.write("swarmbox-mcp: cannot write %s\n" % out)
        return 2
    adir = os.path.join(os.path.dirname(out), "mcp-agents")
    try:
        for a, servers in scoped.items():
            write_json_atomic(os.path.join(adir, a + ".json"), {"mcpServers": dict(common, **servers)})
        for f in os.listdir(adir) if os.path.isdir(adir) else []:
            if f.endswith(".json") and f[:-5] not in scoped:
                os.unlink(os.path.join(adir, f))
    except OSError:
        log.write("swarmbox-mcp: cannot write the per-agent lists in %s\n" % adir)
        warned = True
    return 1 if warned else 0


def sync(d, log=sys.stderr):
    """generate, then every agent of the box gets the list in its own format (its agent/mcp.sh)"""
    rc = generate(d, log=log)
    if rc == 2:
        return 2
    addon = os.environ.get("SWARMBOX_TEST_ADDON_BIN") or shutil.which(program("swarmbox-addon"))
    if not addon:
        log.write("swarmbox-mcp: swarmbox-addon not found: the agents get the change at the next box start\n")
        return 1
    try:
        r = subprocess.run([addon, "prepare", "--mcp"], stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=180)
    except (OSError, subprocess.TimeoutExpired) as e:
        log.write("swarmbox-mcp: swarmbox-addon prepare --mcp failed: %s\n" % e)
        return 1
    for line in (r.stderr or "").splitlines():
        if line.startswith("prepare-failed:"):
            log.write("swarmbox-mcp: %s\n" % line)
    return rc if r.returncode == 0 else 1


# ---- changing servers --------------------------------------------------------------------------------------------------------------
def validate_config(cfg, name):
    """the merged config of a server the user writes: refuses what the box could not run or would misread"""
    for k, v in cfg.items():
        if k not in FIELDS:
            raise Fail("unknown field %r" % k, 2, "bad_config")
        if not isinstance(v, FIELDS[k]):
            raise Fail("%s must be a %s" % (k, FIELDS[k].__name__.replace("str", "string").replace("dict", "object")
                                          .replace("list", "list").replace("bool", "boolean")), 2, "bad_config")
    has_url, has_cmd = bool(cfg.get("url")), bool(cfg.get("command"))
    if has_url == has_cmd:
        raise Fail("a server has either a command (it runs in the box) or a url (it is remote), not %s" %
                   ("both" if has_url else "neither"), 2, "bad_config")
    if has_url:
        url = cfg["url"]
        if not re.match(r"^https?://[^\s/?#]+[^\s]*$", url) or len(url) > 2048:
            raise Fail("the url must be an http:// or https:// address", 2, "bad_url")
        if cfg.get("transport", "http") not in ("http", "sse"):
            raise Fail("transport is http (Streamable HTTP) or sse", 2, "bad_config")
        for k in ("command", "args", "env", "lazy", "browserUrlArgs"):
            if k in cfg:
                raise Fail("%s is for a server that runs in the box, not one with a url" % k, 2, "bad_config")
    else:
        if any(c in cfg["command"] for c in "\n\r\0") or len(cfg["command"]) > 1024:
            raise Fail("the command is not a program name or path", 2, "bad_config")
        for k in ("headers", "transport", "auth"):
            if k in cfg and not (k == "auth" and cfg[k].get("type") in (None, "none")):
                raise Fail("%s is for a remote server (one with a url)" % k, 2, "bad_config")
    for a in cfg.get("args") or []:
        if not isinstance(a, str) or "\0" in a:
            raise Fail("every argument is a string", 2, "bad_config")
    for section, kre in (("env", KEY_RE), ("headers", HEADER_RE)):
        for k, v in (cfg.get(section) or {}).items():
            if not kre.match(k):
                raise Fail("%r is not a valid %s name" % (k, "variable" if section == "env" else "header"), 2, "bad_config")
            if not isinstance(v, str) or any(c in v for c in "\r\n\0"):
                raise Fail("the value of %s must be one line of text" % k, 2, "bad_config")
    if "auth" in cfg:
        a = cfg["auth"]
        if a.get("type") not in ("oauth", "none"):
            raise Fail("auth.type is oauth or none", 2, "bad_config")
        if a.get("type") == "oauth":
            u = cfg.get("url", "")
            host = re.sub(r"^https?://([^/:?#]+).*$", r"\1", u)
            if not u.startswith("https://") and host not in ("localhost", "127.0.0.1", "[::1]"):
                raise Fail("OAuth needs an https:// server (or one on localhost)", 2, "bad_url")
            if "scopes" in a and (not isinstance(a["scopes"], list) or not all(isinstance(x, str) and x for x in a["scopes"])):
                raise Fail("auth.scopes is a list of scopes", 2, "bad_config")
            for k in ("clientId", "clientSecret"):
                if k in a and not isinstance(a[k], str):
                    raise Fail("auth.%s is a string" % k, 2, "bad_config")
    if "agents" in cfg:
        if not all(isinstance(x, str) and AGENT_RE.match(x) for x in cfg["agents"]):
            raise Fail("agents is a list of agent ids (the ID of each agent, as swarmbox agent list shows)", 2, "bad_config")
    return cfg


def save_secrets(s, values):
    """values: {KEY: value or None (remove)}"""
    with remote.locked(s.secret_path()):
        have = s.secret_values()
        for k, v in values.items():
            if not KEY_RE.match(str(k)):
                raise Fail("%r is not a secret name" % k, 2, "bad_secret")
            if v is None or v == "":
                have.pop(k, None)
            elif not isinstance(v, str) or any(c in v for c in "\r\n\0") or len(v) > 16384:
                raise Fail("the secret %s must be one line of text" % k, 2, "bad_secret")
            else:
                have[k] = v
        if have:
            remote.write_private(s.secret_path(), have)
        else:
            with contextlib.suppress(OSError):
                os.unlink(s.secret_path())


def write_user(s, cfg):
    path = os.path.join(s.d.user, s.name, "config.json")
    if cfg:
        write_json_atomic(path, cfg)
    else:
        with contextlib.suppress(OSError):
            os.unlink(path)
        with contextlib.suppress(OSError):
            os.rmdir(os.path.dirname(path))


def add_server(d, name, cfg, secrets_in=None, replace=False):
    s = get_server(d, name, must_exist=False)
    if s.image_cfg is not None:
        raise Fail("%s is a server of the image: change it with edit, or switch it off with disable" % name, 1, "exists")
    if s.user_cfg is not None and not replace:
        raise Fail("there is already a server named %s (replace it with --replace, or choose another name)" % name, 1, "exists")
    cfg = {k: v for k, v in cfg.items() if v is not None}
    validate_config(cfg, name)
    write_user(s, cfg)
    if replace:
        # a different remote is a different authorization: the old tokens must not go to it
        old = (s.user_cfg or {}).get("url")
        if old and old != cfg.get("url"):
            forget_auth(d, name)
    if secrets_in:
        save_secrets(Server(d, name), secrets_in)
    return Server(d, name)


def edit_server(d, name, patch, secrets_in=None):
    s = get_server(d, name)
    user = dict(s.user_cfg or {})
    for k, v in (patch or {}).items():
        if k not in FIELDS:
            raise Fail("unknown field %r" % k, 2, "bad_config")
        if v is None:
            user.pop(k, None)
        else:
            user[k] = v
    merged = dict(s.image_cfg or {}, **user)
    validate_config(merged, name)
    if s.image_cfg is not None:   # keep only what differs from the image: an update of the image still reaches the rest
        user = {k: v for k, v in user.items() if s.image_cfg.get(k) != v or k not in s.image_cfg}
    old_url = s.cfg.get("url")
    write_user(s, user)
    if old_url and old_url != merged.get("url"):
        forget_auth(d, name)
    if secrets_in:
        save_secrets(Server(d, name), secrets_in)
    return Server(d, name)


def forget_auth(d, name):
    with contextlib.suppress(OSError):
        os.unlink(os.path.join(d.auth, name + ".json"))


def remove_server(d, name):
    s = get_server(d, name)
    if s.image_cfg is not None:
        raise Fail("%s comes with the image and cannot be removed: switch it off with `swarmbox mcp disable %s`" % (name, name), 1,
                   "image_server")
    if s.oauth:
        with contextlib.suppress(remote.AuthError, OSError):
            s.oauth_client().logout()
    shutil.rmtree(os.path.join(d.user, name), ignore_errors=True)
    for p in (s.secret_path(), s.secret_path() + ".lock", os.path.join(d.auth, name + ".json"), os.path.join(d.auth, name + ".json.lock"),
              os.path.join(d.tests, name + ".json")):
        with contextlib.suppress(OSError):
            os.unlink(p)


# ---- OAuth -------------------------------------------------------------------------------------------------------------------------
CLI_REDIRECT = "http://127.0.0.1:33418/callback"


def login_start(d, name, redirect_uri):
    s = get_server(d, name)
    if not s.oauth:
        raise Fail("%s does not use OAuth (its auth is not {\"type\": \"oauth\"})" % name, 1, "not_oauth")
    missing = [k for k in s.missing_secrets()]
    if missing:
        raise Fail("set the secret %s of %s first" % (", ".join(missing), name), 1, "needs_secret")
    if not re.match(r"^https?://[^\s]+$", redirect_uri or ""):
        raise Fail("the redirect URI must be an http(s) URL", 2, "bad_redirect")
    try:
        return s.oauth_client().start(redirect_uri)
    except remote.AuthError as e:
        raise Fail(str(e), 1, "oauth_failed")


def login_finish(d, state, code=None, iss=None, error=None, error_description=None):
    pending = remote.take_pending(d.auth, state)
    if pending is None:
        raise Fail("this authorization is unknown or older than 10 minutes: press Connect again", 1, "unknown_state")
    name = pending["name"]
    if error:
        raise Fail("the authorization of %s was refused: %s" % (name, " ".join(x for x in (error, error_description) if x)), 1, "denied")
    if not code:
        raise Fail("the answer has no authorization code", 1, "no_code")
    s = get_server(d, name)
    try:
        s.oauth_client().finish(pending, code, iss)
    except remote.AuthError as e:
        raise Fail(str(e), 1, "oauth_failed")
    return name


# ---- test and run ------------------------------------------------------------------------------------------------------------------
def run_server(d, name):
    """exec the server (stdio) or bridge it (http, sse): what the agents start"""
    s = get_server(d, name)
    if not s.enabled:
        sys.stderr.write("swarmbox-mcp: %s is switched off\n" % name)
        return 1
    p = s.problem()
    if p:
        sys.stderr.write("swarmbox-mcp: %s: %s\n" % (name, p))
        return 1
    if s.remote:
        token = None
        if s.oauth:
            client = s.oauth_client()

            def token(force, stale, client=client):
                return client.access_token(force=force, stale=stale)

        def failed(client=s.oauth_client() if s.oauth else None):
            if client is not None:
                with contextlib.suppress(OSError):
                    with remote.locked(client.path):
                        data = client.load()
                        data["needs_login"] = True
                        remote.write_private(client.path, data)
        b = remote.Bridge(name, s.cfg["url"], s.resolved("headers"), token=token, transport=s.kind, on_auth_failed=failed)
        return b.run()
    env = dict(os.environ)
    env.update(s.resolved("env"))
    argv = s.argv(*browser_target(d))
    try:
        os.execvpe(argv[0], argv, env)
    except OSError as e:
        sys.stderr.write("swarmbox-mcp: %s: cannot run %s: %s\n" % (name, argv[0], e.strerror))
        return 1


# ---- reaching a remote server -------------------------------------------------------------------------------------------------------
HOST_NAME = "host.containers.internal"   # the computer that runs the box, when the box was given it (HOST_ACCESS=1, or Podman's own entry)
REACH_TIMEOUT = 5


def host_access():
    """whether the box has a name for the computer that runs it: its line in the hosts file (read, not resolved: no DNS wait)"""
    try:
        with open(os.environ.get("SWARMBOX_TEST_HOSTS") or "/etc/hosts", encoding="utf-8", errors="replace") as f:
            for line in f:
                if HOST_NAME in line.split("#", 1)[0].split()[1:]:
                    return True
    except OSError:
        pass
    return False


def reach(url, timeout=REACH_TIMEOUT):
    """whether a TCP connection to the url's host and port opens: open, unresolved (no such name here), refused (nothing listens),
    timeout (no answer: a firewall, a VPN, an address that changed) or unreachable (any other network error)"""
    p = urllib.parse.urlsplit(url)
    host = p.hostname or ""
    try:
        port = p.port or (443 if p.scheme == "https" else 80)
    except ValueError:
        return "unresolved"
    try:
        addrs = socket.getaddrinfo(host, port, type=socket.SOCK_STREAM)
    except (socket.gaierror, UnicodeError):
        return "unresolved"
    last = "unreachable"
    for family, kind, proto, _, addr in addrs[:3]:
        try:
            with socket.socket(family, kind, proto) as sk:
                sk.settimeout(timeout)
                sk.connect(addr)
                return "open"
        except ConnectionRefusedError:
            last = "refused"
        except socket.timeout:
            last = "timeout"
        except OSError:
            pass
    return last


def probe(url):
    """{'url', 'reach', 'auth', 'status'} of a remote server not added yet: an unauthenticated initialize. auth is none (it answers),
    oauth (a 401 that names its OAuth metadata, or metadata at the well-known address), token (a 401 without OAuth: a key in a header)
    or unknown (no answer, or one that says nothing about signing in)"""
    out = {"url": url, "reach": reach(url), "auth": "unknown", "status": None}
    if out["reach"] != "open":
        return out
    body = json.dumps({"jsonrpc": "2.0", "id": 0, "method": "initialize", "params": {
        "protocolVersion": PROTOCOL, "capabilities": {}, "clientInfo": {"name": "swarmbox-mcp-probe", "version": "1"}}}).encode()
    try:
        r = remote.http("POST", url, body, {"Content-Type": "application/json", "Accept": "application/json, text/event-stream"},
                        timeout=10)
    except remote.AuthError:
        return out
    out["status"] = r.status
    if 200 <= r.status < 300:
        out["auth"] = "none"
    elif r.status in (401, 403):
        challenge = remote.parse_www_authenticate(r.headers.get("WWW-Authenticate", ""))
        out["auth"] = "oauth" if challenge.get("resource_metadata") or oauth_metadata(url) else "token"
    return out


def oauth_metadata(url):
    """whether the server publishes its protected resource metadata (RFC 9728) at a well-known address"""
    for c in remote.well_known(url, "oauth-protected-resource"):
        try:
            r = remote.http("GET", c, headers={"Accept": "application/json"}, timeout=10)
        except remote.AuthError:
            continue
        doc = r.json() if r.status == 200 else None
        if isinstance(doc, dict) and isinstance(doc.get("authorization_servers"), list) and doc["authorization_servers"]:
            return True
    return False


def test_server(d, name, self_path):
    s = get_server(d, name)
    started = time.time()
    res = {"at": int(started), "ok": False, "tools": [], "server": None, "protocol": None, "error": "", "ms": None}
    try:
        p = subprocess.Popen([sys.executable, "-I", self_path, "run", name], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, bufsize=0, start_new_session=True)
    except OSError as e:
        res["error"] = "cannot start: %s" % e
        return save_test(d, name, res)
    lines = queue.Queue()
    errs = []

    def pump():
        for line in p.stdout:
            lines.put(line)
        lines.put(None)
    threading.Thread(target=pump, daemon=True).start()
    threading.Thread(target=lambda: errs.extend(p.stderr.read().decode("utf-8", "replace").splitlines()[-5:]), daemon=True).start()

    def send(obj):
        p.stdin.write((json.dumps(obj) + "\n").encode())
        p.stdin.flush()

    def answer(i):
        end = started + TEST_TIMEOUT
        while True:
            try:
                line = lines.get(timeout=max(0.1, end - time.time()))
            except queue.Empty:
                raise Fail("no answer within %d s" % TEST_TIMEOUT)
            if line is None:
                raise Fail("the server ended" + (": " + errs[-1] if errs else ""))
            try:
                m = json.loads(line)
            except ValueError:
                continue
            if isinstance(m, dict) and m.get("id") == i and ("result" in m or "error" in m):
                if "error" in m:
                    err = m["error"] if isinstance(m["error"], dict) else {}
                    if err.get("code") == remote.NEEDS_LOGIN:
                        res["needs_login"] = True
                    raise Fail(str(err.get("message") or "error %s" % err.get("code")))
                return m["result"]

    try:
        send({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {
            "protocolVersion": PROTOCOL, "capabilities": {}, "clientInfo": {"name": "swarmbox-mcp-test", "version": "1"}}})
        init = answer(1)
        res["protocol"] = init.get("protocolVersion")
        info = init.get("serverInfo") if isinstance(init.get("serverInfo"), dict) else {}
        res["server"] = {"name": str(info.get("name") or ""), "version": str(info.get("version") or "")}
        caps = init.get("capabilities") if isinstance(init.get("capabilities"), dict) else {}
        res["capabilities"] = sorted(k for k in caps if isinstance(k, str))
        send({"jsonrpc": "2.0", "method": "notifications/initialized"})
        tools, cursor, i = [], None, 2
        if "tools" in caps or not caps:
            while i < 12:
                send({"jsonrpc": "2.0", "id": i, "method": "tools/list", "params": {"cursor": cursor} if cursor else {}})
                r = answer(i)
                for t in r.get("tools") or []:
                    if isinstance(t, dict) and t.get("name"):
                        tools.append({"name": str(t["name"]), "description": str(t.get("description") or "")[:300]})
                cursor = r.get("nextCursor")
                i += 1
                if not cursor:
                    break
        res["tools"] = tools
        res["ok"] = True
    except Fail as e:
        res["error"] = str(e)
    except (OSError, ValueError) as e:
        res["error"] = "the server stopped answering: %s" % e
    finally:
        res["ms"] = int((time.time() - started) * 1000)
        if not res["ok"] and s.remote:
            res["reach"] = reach(s.cfg["url"])   # why it failed, when the reason is the network: the page says what to do
        with contextlib.suppress(OSError):
            p.stdin.close()
        try:
            p.wait(timeout=5)
        except subprocess.TimeoutExpired:
            with contextlib.suppress(OSError):
                os.killpg(p.pid, 15)
            try:
                p.wait(timeout=3)
            except subprocess.TimeoutExpired:
                with contextlib.suppress(OSError):
                    os.killpg(p.pid, 9)
    return save_test(d, name, res)


def save_test(d, name, res):
    with contextlib.suppress(OSError):
        write_json_atomic(os.path.join(d.tests, name + ".json"), res)
    return res


# ---- the command line --------------------------------------------------------------------------------------------------------------
def kv_list(items, what):
    out = {}
    for it in items or []:
        k, sep, v = it.partition("=")
        if not sep:
            raise Fail("%s %r is not KEY=VALUE" % (what, it), 2, "usage")
        out[k] = v
    return out


def read_stdin_json():
    try:
        v = json.loads(sys.stdin.read() or "{}")
    except ValueError:
        raise Fail("standard input is not JSON", 2, "bad_json")
    if not isinstance(v, dict):
        raise Fail("standard input is not a JSON object", 2, "bad_json")
    return v


def read_secret_value(prompt):
    if sys.stdin.isatty():
        import getpass
        return getpass.getpass(prompt)
    return sys.stdin.readline().rstrip("\r\n")


def print_list(rows):
    if not rows:
        print("no MCP servers (add one: swarmbox mcp add NAME --url URL, or Settings > MCP in the Web Studio)")
        return
    for r in rows:
        where = r.get("url") or " ".join([r.get("command") or ""] + (r.get("args") or [])[:3])
        scope = ",".join(r["agents"]) if r["agents"] is not None else "all agents"
        t = r.get("test") or {}
        tools = (" %d tools" % len(t.get("tools") or [])) if t.get("ok") else ""
        print("%-20s %-6s %-12s %-12s %s%s" % (r["name"], r["kind"], r["state"], scope, where[:60], tools))


class Parser(argparse.ArgumentParser):
    """the box's usage errors: one line, then where the help is, exit 2"""

    def error(self, message):
        self.exit(2, "%s: %s\ntry: swarmbox-mcp --help\n" % (self.prog, message))


def build_parser():
    p = Parser(prog="swarmbox-mcp", description="The box's MCP servers (docs/mcp.md).",
                                formatter_class=argparse.RawDescriptionHelpFormatter, epilog=__doc__.split("\n\n", 1)[1])
    sub = p.add_subparsers(dest="cmd")
    g = sub.add_parser("generate", help="write the box's list")
    g.add_argument("--output")
    sub.add_parser("sync", help="generate, then give the list to every agent")
    for n in ("list", "catalog"):
        sub.add_parser(n).add_argument("--json", action="store_true")
    a = sub.add_parser("add", help="add a server of the user")
    a.add_argument("name")
    a.add_argument("--json", action="store_true", help="read {config, secrets, replace} on standard input")
    a.add_argument("--command")
    a.add_argument("--arg", action="append", default=[], dest="args")
    a.add_argument("--url")
    a.add_argument("--transport", choices=("http", "sse"))
    a.add_argument("--env", action="append", default=[], help="KEY=VALUE (use ${secret:KEY} for a secret)")
    a.add_argument("--header", action="append", default=[], help="Name=VALUE (use ${secret:KEY} for a secret)")
    a.add_argument("--secret", action="append", default=[], help="KEY: asks for its value (or reads one line per KEY on stdin)")
    a.add_argument("--bearer", metavar="KEY", help="send the secret KEY as Authorization: Bearer (asks for its value)")
    a.add_argument("--oauth", action="store_true", help="the server uses OAuth: connect it with swarmbox mcp login NAME")
    a.add_argument("--scope", action="append", default=[])
    a.add_argument("--client-id")
    a.add_argument("--agents", help="comma-separated agent ids that get it (default: every agent)")
    a.add_argument("--lazy", action="store_true", help="start it at its first tool call (a server that runs in the box)")
    a.add_argument("--description")
    a.add_argument("--replace", action="store_true")
    a.add_argument("--no-sync", action="store_true")
    e = sub.add_parser("edit", help="change a server (JSON on standard input)")
    e.add_argument("name")
    e.add_argument("--json", action="store_true", required=True)
    e.add_argument("--no-sync", action="store_true")
    for n in ("remove", "enable", "disable", "logout"):
        x = sub.add_parser(n)
        x.add_argument("name")
        x.add_argument("--json", action="store_true")
        x.add_argument("--no-sync", action="store_true")
    s = sub.add_parser("secret", help="set or remove a secret (value on standard input)")
    s.add_argument("name")
    s.add_argument("key")
    s.add_argument("--unset", action="store_true")
    s.add_argument("--no-sync", action="store_true")
    s.add_argument("--json", action="store_true")
    li = sub.add_parser("login", help="connect a server with OAuth")
    li.add_argument("name")
    li.add_argument("--redirect-uri")
    li.add_argument("--json", action="store_true")
    lf = sub.add_parser("login-finish", help="finish an authorization")
    lf.add_argument("--url")
    lf.add_argument("--state")
    lf.add_argument("--code")
    lf.add_argument("--iss")
    lf.add_argument("--error")
    lf.add_argument("--error-description")
    lf.add_argument("--json", action="store_true")
    lf.add_argument("--no-sync", action="store_true")
    t = sub.add_parser("test", help="initialize the server and list its tools")
    t.add_argument("name")
    t.add_argument("--json", action="store_true")
    pr = sub.add_parser("probe", help="can the box reach a remote server, and how does it sign in")
    pr.add_argument("--url", required=True)
    pr.add_argument("--json", action="store_true")
    r = sub.add_parser("run", help="the server on stdio, as an agent starts it")
    r.add_argument("name")
    r.add_argument("--rev", help=argparse.SUPPRESS)   # the config's hash in a lazy server's command line (ignored here)
    return p


def emit(args, obj, text):
    if getattr(args, "json", False):
        print(json.dumps(obj))
    elif text:
        print(text)


def after_change(d, args):
    if getattr(args, "no_sync", False):
        return 0
    return sync(d)


def main(argv=None, self_path=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    self_path = self_path or os.path.abspath(sys.argv[0])
    if not argv or argv[0].startswith("--output"):
        argv = ["generate"] + argv
    if argv[0] in ("help",):
        argv = ["--help"]
    p = build_parser()
    args = p.parse_args(argv)
    d = Dirs()
    try:
        return dispatch(p, args, d, self_path)
    except Fail as e:
        if getattr(args, "json", False):
            print(json.dumps({"ok": False, "error": e.error, "message": str(e)}))
        else:
            sys.stderr.write("swarmbox-mcp: %s\n" % e)
        return e.code
    except BrokenPipeError:
        return 1


def dispatch(p, args, d, self_path):
    c = args.cmd
    if c == "generate":
        return generate(d, args.output)
    if c == "sync":
        return sync(d)
    if c == "list":
        rows = [Server(d, n).describe() for n in server_names(d)]
        if args.json:
            print(json.dumps({"servers": rows, "catalog": CATALOG, "hostAccess": host_access()}))
        else:
            print_list(rows)
        return 0
    if c == "catalog":
        if args.json:
            print(json.dumps(CATALOG))
        else:
            for e in CATALOG:
                print("%-16s %-6s %s" % (e["id"], e["auth"], e["url"]))
        return 0
    if c == "run":
        return run_server(d, args.name)
    if c == "probe":
        if not re.match(r"^https?://[^\s/?#]+[^\s]*$", args.url) or len(args.url) > 2048:
            raise Fail("the url must be an http:// or https:// address", 2, "bad_url")
        res = probe(args.url)
        emit(args, dict(res, ok=True), "%s: %s, sign-in: %s" % (args.url, res["reach"], res["auth"]))
        return 0
    if c == "test":
        res = test_server(d, args.name, self_path)
        if args.json:
            print(json.dumps(dict(res, name=args.name)))
        elif res["ok"]:
            print("%s: %s %s, protocol %s, %d tools in %d ms" % (args.name, (res["server"] or {}).get("name", "?"),
                  (res["server"] or {}).get("version", ""), res["protocol"], len(res["tools"]), res["ms"]))
            for t in res["tools"]:
                print("  %s" % t["name"])
        else:
            sys.stderr.write("swarmbox-mcp: %s: %s\n" % (args.name, res["error"]))
        return 0 if res["ok"] else 1
    if c == "add":
        if args.json:
            spec = read_stdin_json()
            cfg = spec.get("config")
            if not isinstance(cfg, dict):
                raise Fail("the spec has no config object", 2, "bad_config")
            sec = spec.get("secrets") if isinstance(spec.get("secrets"), dict) else None
            s = add_server(d, args.name, cfg, sec, bool(spec.get("replace")))
        else:
            cfg = {}
            if args.command:
                cfg.update(command=args.command, args=args.args or None, env=kv_list(args.env, "--env") or None)
                if args.lazy:
                    cfg["lazy"] = True
            if args.url:
                cfg["url"] = args.url
                if args.transport:
                    cfg["transport"] = args.transport
                headers = kv_list(args.header, "--header")
                if args.bearer:
                    headers["Authorization"] = "Bearer ${secret:%s}" % args.bearer
                cfg["headers"] = headers or None
                if args.oauth:
                    auth = {"type": "oauth"}
                    if args.scope:
                        auth["scopes"] = args.scope
                    if args.client_id:
                        auth["clientId"] = args.client_id
                    cfg["auth"] = auth
            entry = next((e for e in CATALOG if e["id"] == args.name), None)
            if not args.command and not args.url and entry:
                cfg = catalog_config(entry, args)
            if args.agents:
                cfg["agents"] = [x.strip() for x in args.agents.split(",") if x.strip()]
            if args.description:
                cfg["description"] = args.description
            keys = list(dict.fromkeys(args.secret + ([args.bearer] if args.bearer else [])))
            sec = {k: read_secret_value("value of %s: " % k) for k in keys} if keys else None
            if getattr(args, "preset", None):
                sec = dict(sec or {}, **args.preset)
            s = add_server(d, args.name, cfg, sec, args.replace)
        rc = after_change(d, args)
        st = s.describe()
        hint = ""
        if st["state"] == "needs_login":
            hint = "; connect it: swarmbox mcp login %s" % s.name
        elif st["state"] == "needs_secret":
            hint = "; set it: " + "; ".join("swarmbox mcp secret %s %s" % (s.name, x["key"]) for x in st["secrets"] if not x["set"])
        emit(args, {"ok": True, "server": st, "synced": rc == 0}, "added %s (%s)%s" % (s.name, st["state"], hint))
        return 0
    if c == "edit":
        spec = read_stdin_json()
        patch = spec.get("config") if isinstance(spec.get("config"), dict) else {}
        sec = spec.get("secrets") if isinstance(spec.get("secrets"), dict) else None
        s = edit_server(d, args.name, patch, sec)
        rc = after_change(d, args)
        emit(args, {"ok": True, "server": s.describe(), "synced": rc == 0}, "changed %s" % s.name)
        return 0
    if c in ("enable", "disable"):
        s = edit_server(d, args.name, {"enabled": None if c == "enable" else False})
        if c == "enable" and s.image_cfg is not None and s.image_cfg.get("enabled") is False:
            s = edit_server(d, args.name, {"enabled": True})
        rc = after_change(d, args)
        emit(args, {"ok": True, "server": s.describe(), "synced": rc == 0}, "%sd %s" % (c, s.name))
        return 0
    if c == "remove":
        remove_server(d, args.name)
        rc = after_change(d, args)
        emit(args, {"ok": True, "synced": rc == 0}, "removed %s" % args.name)
        return 0
    if c == "secret":
        s = get_server(d, args.name)
        if not KEY_RE.match(args.key):
            raise Fail("%r is not a secret name" % args.key, 2, "bad_secret")
        value = None if args.unset else read_secret_value("value of %s: " % args.key)
        if not args.unset and not value:
            raise Fail("no value given (use --unset to remove the secret)", 2, "bad_secret")
        save_secrets(s, {args.key: value})
        rc = after_change(d, args)
        s = Server(d, args.name)
        emit(args, {"ok": True, "server": s.describe(), "synced": rc == 0}, "%s %s of %s" % ("removed" if args.unset else "saved", args.key, s.name))
        return 0
    if c == "logout":
        s = get_server(d, args.name)
        if not s.oauth:
            raise Fail("%s does not use OAuth" % args.name, 1, "not_oauth")
        r = s.oauth_client().logout()
        rc = after_change(d, args)
        emit(args, dict(r, ok=True, server=Server(d, args.name).describe(), synced=rc == 0),
             "disconnected %s%s" % (args.name, " (tokens revoked)" if r["revoked"] else ""))
        return 0
    if c == "login":
        interactive = not args.json
        redirect = args.redirect_uri or CLI_REDIRECT
        start = login_start(d, args.name, redirect)
        if not interactive:
            print(json.dumps(dict(start, ok=True, name=args.name)))
            return 0
        print("Open this address in your browser and approve SwarmBox:\n\n  %s\n" % start["url"])
        if redirect == CLI_REDIRECT:
            print("Your browser then goes to an address on 127.0.0.1 that does not load: that is expected.")
        print("Paste the whole address your browser landed on, then Enter:")
        pasted = sys.stdin.readline().strip()
        got = remote.parse_redirect(pasted)
        if got["state"] != start["state"]:
            raise Fail("that address is not the answer to this authorization (its state differs)", 1, "unknown_state")
        name = login_finish(d, got["state"], got["code"], got["iss"], got["error"], got["error_description"])
        sync(d)
        print("connected %s" % name)
        return 0
    if c == "login-finish":
        if args.url:
            got = remote.parse_redirect(args.url)
        else:
            got = {"state": args.state, "code": args.code, "iss": args.iss, "error": args.error, "error_description": args.error_description}
        name = login_finish(d, got["state"], got["code"], got["iss"], got["error"], got["error_description"])
        rc = after_change(d, args)
        emit(args, {"ok": True, "name": name, "server": Server(d, name).describe(), "synced": rc == 0}, "connected %s" % name)
        return 0
    p.print_help()
    return 2
