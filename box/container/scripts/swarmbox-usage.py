#!/usr/bin/env python3
"""swarmbox-usage: the tokens the agents of the box spent, and what they would cost at API prices, per worktree and agent.

THE LEDGER. Each agent keeps its own transcripts, and some delete them (Claude Code after 30 days, Antigravity on `conversations clean`). So
swarmbox-usage copies every request it finds into a ledger of its own, a SQLite file at $SB_DATA_DIR/usage.db (default
~/.local/share/swarmbox/usage.db, or $SWARMBOX_USAGE_LEDGER), one row per request with the folder and branch it ran in, and reports from
the ledger: what an agent forgot, a removed worktree or an agent uninstalled stay counted. A report first copies what is new (`ingest`:
a transcript unchanged since the last time is not read again); `swarmbox-worktree remove` does it before a worktree goes, and the Web
Studio every hour. A ledger that cannot be written is kept in memory for the run.

THE ADAPTERS. How to read an agent's transcripts is that agent's own knowledge: the usage adapter `usage.py` of its addon
(docs/addons.md, "Agent addons"), found through the agent registry: `sources(home, env)` names its transcripts, `records(source, home, env)`
gives the requests of one, each with an id of its own. An agent without the adapter is not in the report.

A session belongs to the folder it started in; a folder inside a SwarmBox worktree (…/worktrees/<repo>/<name>/…) counts for that
worktree. The cost is an estimate at each vendor's list prices (PRICES_AS_OF, docs/usage.md), priced per request and per kind of token:
input; output; cache reads at the model's own rate; cache writes at 1.25x input for 5 minutes and 2x for 1 hour; then fast mode at 2x,
US-only inference (`inference_geo: us`) at 1.1x, Claude Haiku 5.5's higher prices for a prompt over 100,000 tokens, and $10 per 1,000
web searches. A subscription bills differently, and a model without a price shows its tokens and no cost. A model newer than this script
takes its price from a public catalog (models.dev, only the vendors' own prices), which --ingest downloads when a model in use has none
here (a plain GET that says nothing of the box; $SWARMBOX_USAGE_CATALOG: another address, or `off`), and until the catalog has it, that of
the nearest version of its family (claude-opus-5-9 as claude-opus-5-6), said to be an estimate. More prices, or other ones: a JSON file `{"<model prefix>": {"input": 3, "output": 15, "cache_read": 0.3}}` (dollars per million tokens; a prefix of the file matches
any model id that starts with it) given with --prices or $SWARMBOX_USAGE_PRICES.

Usage:
  swarmbox-usage                     per worktree and agent, all time
  swarmbox-usage --since 7d          the last 7 days (also 24h, or a date: 2026-12-01)
  swarmbox-usage --by model          per model (also: agent, worktree, session)
  swarmbox-usage --json              the same as JSON
  swarmbox-usage --json --timeline   with the tokens and cost of each hour (UTC) per group, for a chart over time
  swarmbox-usage --since 2026-11-28T00:00:00-03:00 --compare-days 7   from a moment, against the same days of the week before
  swarmbox-usage --by session --worktree ~/swarmbox                  the sessions of one folder
  swarmbox-usage --ingest            only copy what is new into the ledger
  swarmbox-usage --check             whether each agent's adapter still reads its transcripts (swarmbox-doctor)
"""
import argparse
import collections
import json
import os
import re
import sqlite3
import sys
import time
from datetime import datetime, timedelta, timezone

for _d in (os.path.dirname(os.path.realpath(__file__)), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_agents.py")):
        sys.path.insert(0, _d)
        break

import swarmbox_agents  # noqa: E402  - the agent registry: which agents there are, and their usage hooks

# Dollars per million tokens: input, output, cache read (cache hits and refreshes), from each vendor's pricing page (on PRICES_AS_OF
# Claude's were read there, the others checked against the catalog below):
# Claude (platform.claude.com/docs/en/about-claude/pricing), OpenAI (developers.openai.com/api/docs/pricing, the Standard tier, short
# context), Google (aistudio.google.com/docs/pricing, the Standard paid tier; thinking is billed as output), xAI (docs.grok.com/developers/pricing,
# checked 2026-12-10, the short-context rates: Grok Build writes its usage per turn, not per request, so its long-context rates, for a request whose
# prompt reaches 200,000 tokens, cannot be told apart and are not applied). A built-in id matches the model itself, or the model with a date
# (-20250929, @20250929) or a context tag ([1m]) after it: never a newer model that only starts the same way (claude-opus-5 is not
# claude-opus-5-6), whose price comes from the catalog, or as an estimate from its family (Prices.of).
PRICES_AS_OF = "2026-12-26"
PRICES = {
    "claude-fable-5-2": (8.0, 40.0, 0.20),
    "claude-mythos-5-2": (8.0, 40.0, 0.20),
    "claude-fable-5-1": (10.0, 50.0, 0.25),
    "claude-mythos-5-1": (10.0, 50.0, 0.25),
    "claude-fable-5": (10.0, 50.0, 1.0),
    "claude-mythos-5": (10.0, 50.0, 1.0),
    "claude-opus-5-6": (4.0, 20.0, 0.20),
    "claude-opus-5-5": (4.0, 20.0, 0.20),
    "claude-opus-5": (5.0, 25.0, 0.50),
    "claude-opus-4-8": (5.0, 25.0, 0.50),
    "claude-opus-4-7": (5.0, 25.0, 0.50),
    "claude-opus-4-6": (5.0, 25.0, 0.50),
    "claude-opus-4-5": (5.0, 25.0, 0.50),
    "claude-opus-4-1": (15.0, 75.0, 1.50),
    "claude-opus-4": (15.0, 75.0, 1.50),
    "claude-sonnet-5-6": (2.0, 10.0, 0.10),
    "claude-sonnet-5-5": (2.0, 10.0, 0.10),
    "claude-sonnet-5": (2.0, 10.0, 0.20),
    "claude-sonnet-4-6": (3.0, 15.0, 0.30),
    "claude-sonnet-4-5": (3.0, 15.0, 0.30),
    "claude-sonnet-4": (3.0, 15.0, 0.30),
    "claude-haiku-5-5": (0.10, 0.50, 0.01),
    "claude-haiku-4-5": (1.0, 5.0, 0.10),
    "gpt-6-luna": (0.10, 0.50, 0.01),
    "gemini-4-neon": (3.0, 15.0, 0.15),
    "grok-4.7": (2.0, 6.0, 0.50),
    "grok-4.6": (2.0, 6.0, 0.50),
    "grok-4.5": (2.0, 6.0, 0.30),
    "grok-4.3": (1.25, 2.50, 0.20),
    "grok-4.20-multi-agent-0309": (1.25, 2.50, 0.20),
    "grok-4.20-0309-reasoning": (1.25, 2.50, 0.20),
    "grok-4.20-0309-non-reasoning": (1.25, 2.50, 0.20),
}
# A model priced by prompt length: above the threshold (input + cache reads + cache writes of the request) the whole request pays these.
LONG_PROMPT = {"claude-haiku-5-5": (100_000, (0.50, 2.50, 0.05))}
CACHE_WRITE_5M = 1.25
CACHE_WRITE_1H = 2.0
FAST_FACTOR = 2.0          # fast mode: 2x every kind of token (Claude Opus 5.6, Opus 5.5, Opus 5, Fable 5.2, Mythos 5.2)
US_GEO_FACTOR = 1.1        # inference_geo "us": 1.1x every kind of token
WEB_SEARCH_DOLLARS = 0.01  # $10 per 1,000 searches
TOKEN_FIELDS = ("input", "output", "cache_read", "cache_write")
COST_KINDS = TOKEN_FIELDS + ("web_search",)
GROUPS = ("worktree", "agent", "model", "session")
WORKTREE_RE = re.compile(r"^(.*/worktrees/[^/]+/[^/]+)(?:/|$)")
BUILTIN_TAIL_RE = re.compile(r"(?:[-@]\d{8})?(?:\[[^\]]*\])?")


# The catalog of prices: {vendor: {"models": {id: {"cost": {"input", "output", "cache_read", "tiers"}}}}}, dollars per million tokens.
# Only the vendors' own entries, of the ids their models have. Kept beside the ledger, only the prices.
CATALOG_URL = "https://models.dev/api.json"
CATALOG_VENDORS = {"anthropic": "claude-", "openai": "gpt-", "google": "gemini-", "xai": "grok-"}
CATALOG_MAX = 64 * 1024 * 1024
CATALOG_RETRY = 86400          # a model still without a price: ask again after a day
CATALOG_REFRESH = 7 * 86400    # a price in use that came from the catalog: read it again after a week
CATALOG_USED = 30 * 86400      # a model in use: one with a request in the last 30 days
MODEL_TAIL_RE = re.compile(r"(?:[-@]\d{8})?(?:\[[^\]]*\])?$")
VERSION_RE = re.compile(r"(\D*-)(\d{1,3}(?:[-.]\d{1,3})*)(?!\d)(.*)")

# id: the price's own id (or prefix); long: (tokens, rates) of a longer prompt or None; source: file, built-in, catalog or similar (the
# price of the nearest version of the model's family: an estimate)
Price = collections.namedtuple("Price", "id rates long source")


def family_of(model):
    """((what is before the version, what is after it), the version as numbers): claude-opus-5-6 -> (("claude-opus-", ""), (5, 6)),
    gpt-6.1-sol -> (("gpt-", "-sol"), (6, 1)); None for an id without a version."""
    m = VERSION_RE.fullmatch(MODEL_TAIL_RE.sub("", model))
    return ((m.group(1), m.group(3)), tuple(int(n) for n in re.split(r"[-.]", m.group(2)))) if m else None


class Prices:
    """The price of any model: the prices file's and the built-in ones, then the catalog's, then a relative's."""

    def __init__(self, extra=None, catalog=None):
        self.known = {k: Price(k, v, LONG_PROMPT.get(k), "built-in") for k, v in PRICES.items()}
        self.known.update((k, Price(k, v, None, "file")) for k, v in (extra or {}).items())
        self.catalog = {k: Price(k, rates, long, "catalog") for k, (rates, long) in (catalog or {}).items()}
        self.found = {}

    def of(self, model):
        """The Price of a model, or None."""
        if model not in self.found:
            self.found[model] = self._match(model, self.known) or self._match(model, self.catalog) or self._similar(model)
        return self.found[model]

    @staticmethod
    def _match(model, prices):
        """The longest id that matches: one of the file any model id that starts with it, the others as BUILTIN_TAIL_RE says."""
        hits = [p for k, p in prices.items() if model.startswith(k) and (p.source == "file" or BUILTIN_TAIL_RE.fullmatch(model[len(k):]))]
        return max(hits, key=lambda p: len(p.id)) if hits else None

    def _similar(self, model):
        """The newest version of the same family before this one, else the oldest after it."""
        mine = family_of(model)
        if not mine:
            return None
        relatives = [(fam[1], p) for p in {**self.catalog, **self.known}.values() for fam in [family_of(p.id)] if fam and fam[0] == mine[0]]
        older = [r for r in relatives if r[0] <= mine[1]]
        if not relatives:
            return None
        _version, p = max(older, key=lambda r: r[0]) if older else min(relatives, key=lambda r: r[0])
        return p._replace(source="similar")


def load_prices(path, catalog=None):
    """The Prices, with those of the JSON file at path (if any)."""
    if not path:
        return Prices(catalog=catalog)
    with open(path, encoding="utf-8") as f:
        extra = json.load(f)
    if not isinstance(extra, dict):
        raise ValueError(f"{path}: expected an object of model prefixes")
    rates = {}
    for prefix, p in extra.items():
        if not isinstance(p, dict) or not all(isinstance(p.get(k), (int, float)) for k in ("input", "output")):
            raise ValueError(f"{path}: {prefix}: needs numbers for input and output")
        rates[prefix] = (float(p["input"]), float(p["output"]), float(p.get("cache_read", p["input"] * 0.1)))
    return Prices(rates, catalog)


def catalog_rates(cost):
    """(input, output, cache read) of a catalog's cost, or None when it is not one: a free or absurd price is no price."""
    if not isinstance(cost, dict):
        return None
    v = [cost.get("input"), cost.get("output"), cost.get("cache_read")]
    if v[2] is None and isinstance(v[0], (int, float)):
        v[2] = v[0] * 0.1
    if not all(isinstance(x, (int, float)) and not isinstance(x, bool) and 0 < x <= 1000 for x in v):
        return None
    return tuple(float(x) for x in v)


def catalog_prices(doc):
    """{id: [rates, [tokens, rates] or None]} of a catalog's document. The prices of a long prompt only for Claude: the other agents'
    records are not one per request (see PRICES)."""
    out = {}
    for vendor, prefix in CATALOG_VENDORS.items():
        models = (doc.get(vendor) or {}).get("models") or {}
        for mid, m in models.items():
            cost = m.get("cost") if isinstance(m, dict) else None
            rates = catalog_rates(cost)
            if not mid.startswith(prefix) or not rates:
                continue
            long = None
            for t in (cost.get("tiers") or []) if vendor == "anthropic" else []:
                tier, more = t.get("tier") or {}, catalog_rates(t)
                if tier.get("type") == "context" and isinstance(tier.get("size"), int) and more:
                    long = [tier["size"], more]
                    break
            out[mid] = [rates, long]
    return out


def catalog_path(ledger):
    return os.path.join(os.path.dirname(ledger), "usage-prices.json")


def read_catalog(path):
    """(when it was downloaded, {id: (rates, long)}) of the kept catalog; (0, {}) without one that can be read."""
    try:
        with open(path, encoding="utf-8") as f:
            d = json.load(f)
        return float(d["fetched"]), {k: (tuple(r), (long[0], tuple(long[1])) if long else None) for k, (r, long) in d["prices"].items()}
    except (OSError, ValueError, KeyError, TypeError, AttributeError, IndexError):
        return 0.0, {}


def update_catalog(con, path, prices_file, env):
    """Download the catalog when a model in use needs it: one of its vendors' without a price of its own, or one priced by a catalog a
    week old. Whatever fails leaves the kept one, and the next --ingest tries again."""
    url = env.get("SWARMBOX_USAGE_CATALOG") or CATALOG_URL
    if url == "off":
        return
    fetched, kept = read_catalog(path)
    age = time.time() - fetched
    if 0 <= age < CATALOG_RETRY:
        return
    prices = load_prices(prices_file, kept)
    used = [m for (m,) in con.execute("SELECT DISTINCT model FROM records WHERE ts >= ?", (time.time() - CATALOG_USED,))
            if m and m.startswith(tuple(CATALOG_VENDORS.values()))]
    sources = {p.source if p else "" for p in map(prices.of, used)}
    if not sources & {"", "similar"} and not ("catalog" in sources and not 0 <= age < CATALOG_REFRESH):
        return
    import http.client      # only here: a report never goes to the network, and starts faster without them
    import urllib.request
    try:
        if not url.startswith(("https://", "http://")):
            raise ValueError("not an http address")
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "swarmbox-usage"}), timeout=30) as r:
            body = r.read(CATALOG_MAX + 1)
        if len(body) > CATALOG_MAX:
            raise ValueError("too long")
        new = catalog_prices(json.loads(body))
        if not new:
            raise ValueError("no prices in it")
        # a model the catalog no longer has keeps the price it had: its old requests are still in the ledger
        tmp = "%s.%d.tmp" % (path, os.getpid())
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump({"fetched": time.time(), "url": url, "prices": {**kept, **new}}, f)
        os.replace(tmp, path)
    except (OSError, ValueError, AttributeError, TypeError, http.client.HTTPException) as e:
        sys.stderr.write("swarmbox-usage: the price catalog %s was not read: %s\n" % (url, e))


def rates_of(rec, prices):
    """((input, output, cache read), factor) of one usage record (one request), or None when its model has no price."""
    p = prices.of(rec["model"])
    if p is None:
        return None
    prompt = rec["input"] + rec["cache_read"] + rec["cache_write_5m"] + rec["cache_write_1h"]
    rates = p.long[1] if p.long and prompt > p.long[0] else p.rates
    return rates, (FAST_FACTOR if rec.get("speed") == "fast" else 1.0) * (US_GEO_FACTOR if rec.get("geo") == "us" else 1.0)


def cost_of(rec, prices):
    """Dollars of one usage record (one request) per kind of token (COST_KINDS), or None when its model has no price."""
    found = rates_of(rec, prices)
    if found is None:
        return None
    (inp, out, cread), factor = found
    return {
        "input": rec["input"] * inp / 1e6 * factor,
        "output": rec["output"] * out / 1e6 * factor,
        "cache_read": rec["cache_read"] * cread / 1e6 * factor,
        "cache_write": (rec["cache_write_5m"] * CACHE_WRITE_5M + rec["cache_write_1h"] * CACHE_WRITE_1H) * inp / 1e6 * factor,
        "web_search": rec.get("web_search", 0) * WEB_SEARCH_DOLLARS,
    }


def cache_saved(rec, prices):
    """What the cache saved this request, in dollars: its reads at the input price less what they cost, less the writes' premium over
    the input price. None when the model has no price."""
    found = rates_of(rec, prices)
    if found is None:
        return None
    (inp, _out, cread), factor = found
    return (rec["cache_read"] * (inp - cread) - rec["cache_write_5m"] * inp * (CACHE_WRITE_5M - 1)
            - rec["cache_write_1h"] * inp * (CACHE_WRITE_1H - 1)) / 1e6 * factor


def parse_ts(s):
    try:
        return datetime.fromisoformat(str(s).replace("Z", "+00:00"))
    except ValueError:
        return None


def worktree_of(cwd, home):
    """The folder a session counts for: its SwarmBox worktree when it is in one, else the folder itself (with ~ for home)."""
    if not cwd:
        return "?"
    m = WORKTREE_RE.match(cwd)
    path = m.group(1) if m else cwd.rstrip("/") or "/"
    if home and (path == home or path.startswith(home.rstrip("/") + "/")):
        path = "~" + path[len(home.rstrip("/")):]
    return path


def worktree_label(path):
    """The short name of a worktree folder: <repo>/<name> for a SwarmBox worktree, else the folder as worktree_of gave it."""
    m = WORKTREE_RE.match(path + "/")
    return "/".join(m.group(1).rsplit("/", 2)[-2:]) if m else path


RECORD_FIELDS = ("input", "output", "cache_read", "cache_write_5m", "cache_write_1h")


# ---- the ledger ---------------------------------------------------------------------------------------------------------------

LEDGER_SCHEMA = 1
COLUMNS = ("agent", "id", "source", "session", "cwd", "branch", "model", "ts", "speed", "geo", "web_search") + RECORD_FIELDS
LEDGER_SQL = """
CREATE TABLE IF NOT EXISTS records (agent TEXT NOT NULL, id TEXT NOT NULL, source TEXT NOT NULL, session TEXT, cwd TEXT, branch TEXT,
  model TEXT, ts REAL, speed TEXT, geo TEXT, web_search INTEGER, input INTEGER, output INTEGER, cache_read INTEGER,
  cache_write_5m INTEGER, cache_write_1h INTEGER, PRIMARY KEY (agent, id));
CREATE INDEX IF NOT EXISTS records_ts ON records (ts);
CREATE TABLE IF NOT EXISTS sources (agent TEXT NOT NULL, path TEXT NOT NULL, signature TEXT, records INTEGER, read_at REAL,
  PRIMARY KEY (agent, path));
"""
# A record seen again from the source it came from replaces itself (a message the agent finished writing); from another source (a
# message copied into a resumed session) it changes nothing: the first source keeps it.
UPSERT_SQL = ("INSERT INTO records (%s) VALUES (%s) ON CONFLICT (agent, id) DO UPDATE SET %s WHERE records.source = excluded.source"
              % (", ".join(COLUMNS), ", ".join("?" * len(COLUMNS)),
                 ", ".join("%s = excluded.%s" % (c, c) for c in COLUMNS if c not in ("agent", "id", "source"))))


def ledger_path(home, env):
    if env.get("SWARMBOX_USAGE_LEDGER"):
        return env["SWARMBOX_USAGE_LEDGER"]
    data = env.get("SB_DATA_DIR") or os.path.join(env.get("XDG_DATA_HOME") or os.path.join(home, ".local", "share"), "swarmbox")
    return os.path.join(data, "usage.db")


def open_ledger(path):
    """The ledger at path, created when missing; one in memory (and a word on stderr) when that file cannot be used."""
    try:
        os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
        con = sqlite3.connect(path, timeout=30)
        con.execute("PRAGMA journal_mode=WAL")
        con.executescript(LEDGER_SQL)
        version = con.execute("PRAGMA user_version").fetchone()[0]
        if version > LEDGER_SCHEMA:
            raise sqlite3.DatabaseError("the ledger is of a newer swarmbox-usage (schema %d)" % version)
        con.execute("PRAGMA user_version = %d" % LEDGER_SCHEMA)
        return con
    except (OSError, sqlite3.Error) as e:
        sys.stderr.write("swarmbox-usage: the ledger %s cannot be used (%s): counting in memory\n" % (path, e))
        con = sqlite3.connect(":memory:")
        con.executescript(LEDGER_SQL)
        return con


def signature(path):
    """What says a source changed: the size and time of the file, and of its SQLite write-ahead log when it has one."""
    parts = []
    for p in (path, path + "-wal"):
        try:
            st = os.stat(p)
        except OSError:
            continue
        parts.append("%d:%d" % (st.st_size, st.st_mtime_ns))
    return "/".join(parts)


def ts_seconds(value):
    """A record's time as UTC seconds: from ISO 8601 or a number of seconds; None when it has none."""
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        return float(value) if value > 0 else None
    if not value:
        return None
    dt = parse_ts(value)
    if dt is None:
        return None
    return (dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)).timestamp()


def git_branch(folder):
    """The branch checked out in the git repository or worktree that holds folder, from its HEAD file; "" when there is none."""
    d = os.path.abspath(folder)
    while True:
        dot = os.path.join(d, ".git")
        head = None
        if os.path.isdir(dot):
            head = os.path.join(dot, "HEAD")
        elif os.path.isfile(dot):
            try:
                with open(dot, encoding="utf-8") as f:
                    line = f.readline().strip()
            except OSError:
                return ""
            if line.startswith("gitdir:"):
                gd = line[7:].strip()
                head = os.path.join(gd if os.path.isabs(gd) else os.path.join(d, gd), "HEAD")
        if head:
            try:
                with open(head, encoding="utf-8") as f:
                    ref = f.readline().strip()
            except OSError:
                return ""
            return ref[len("ref: refs/heads/"):] if ref.startswith("ref: refs/heads/") else ""
        parent = os.path.dirname(d)
        if parent == d:
            return ""
        d = parent


def ingest(con, home, env):
    """Copy into the ledger the records of every source that changed since it was last read, agent by agent, each through its usage
    adapter. A record without a branch takes the one checked out in its folder now (so a worktree read before it is removed keeps its
    branch). One agent's broken adapter does not stop the others. -> {agent: {"sources", "read", "records"}}"""
    stats = {}
    branches = {}
    for a in swarmbox_agents.agents(env):
        mod = swarmbox_agents.hook(a["id"], "usage", env)
        if mod is None:
            continue
        st = stats[a["id"]] = {"sources": 0, "read": 0, "records": 0}
        known = dict(con.execute("SELECT path, signature FROM sources WHERE agent = ?", (a["id"],)).fetchall())
        try:
            for src in mod.sources(home, env):
                st["sources"] += 1
                sig = signature(src)
                if sig and known.get(src) == sig:
                    continue
                rows = []
                for r in mod.records(src, home, env):
                    if not r.get("id"):
                        continue
                    cwd = r.get("cwd") or ""
                    branch = r.get("branch") or ""
                    if not branch and cwd:
                        # from the worktree's own folder when the session ran in one (a subfolder may be gone), else its folder
                        m = WORKTREE_RE.match(cwd)
                        top = m.group(1) if m else cwd
                        if top not in branches:
                            branches[top] = git_branch(top) if os.path.isdir(top) else ""
                        branch = branches[top]
                    rows.append((a["id"], str(r["id"]), src, str(r.get("session") or "?"), cwd, branch, r.get("model") or "?",
                                 ts_seconds(r.get("ts")), r.get("speed") or "", r.get("geo") or "", int(r.get("web_search") or 0))
                                + tuple(int(r.get(k) or 0) for k in RECORD_FIELDS))
                with con:
                    con.executemany(UPSERT_SQL, rows)
                    con.execute("INSERT INTO sources (agent, path, signature, records, read_at) VALUES (?, ?, ?, ?, ?) "
                                "ON CONFLICT (agent, path) DO UPDATE SET signature = excluded.signature, records = excluded.records, "
                                "read_at = excluded.read_at", (a["id"], src, sig, len(rows), time.time()))
                st["read"] += 1
                st["records"] += len(rows)
        except Exception as e:  # noqa: BLE001  - one agent's broken adapter does not hide the others
            sys.stderr.write("swarmbox-usage: the usage adapter of %s failed: %s\n" % (a["id"], e))
    return stats


def ledger_records(con, since=None):
    """The records of the ledger (those since `since`, a datetime, when given), as the report reads them: ts a UTC datetime or None."""
    q = "SELECT %s FROM records" % ", ".join(COLUMNS)
    args = ()
    if since is not None:
        q += " WHERE ts >= ?"
        args = (since.timestamp(),)
    for row in con.execute(q, args):
        rec = dict(zip(COLUMNS, row))
        rec["ts"] = datetime.fromtimestamp(rec["ts"], timezone.utc) if rec["ts"] is not None else None
        for k in RECORD_FIELDS + ("web_search",):
            rec[k] = rec[k] or 0
        yield rec


def check(con, home, env):
    """Whether each agent's adapter still reads its transcripts: [{agent, label, sources, records, recent_sources, recent_records,
    ok}]. An agent whose transcripts changed in the last week but gave no record then is not ok: its format probably changed."""
    out = []
    week = time.time() - 7 * 86400
    for a in swarmbox_agents.agents(env):
        if not a["hooks"].get("usage"):
            continue
        rows = con.execute("SELECT path, records, read_at FROM sources WHERE agent = ?", (a["id"],)).fetchall()
        recent = []
        for path, n, _read in rows:
            try:
                if os.stat(path).st_mtime >= week:
                    recent.append(n or 0)
            except OSError:
                continue
        total = con.execute("SELECT COUNT(*) FROM records WHERE agent = ?", (a["id"],)).fetchone()[0]
        out.append({"agent": a["id"], "label": a.get("label") or a["id"], "sources": len(rows), "records": total,
                    "recent_sources": len(recent), "recent_records": sum(recent), "ok": not recent or sum(recent) > 0})
    return out


def parse_since(text, now):
    if not text:
        return None
    m = re.fullmatch(r"(\d+)([hdw])", text.strip())
    if m:
        n, unit = int(m.group(1)), m.group(2)
        return now - timedelta(hours=n) if unit == "h" else now - timedelta(days=n * (7 if unit == "w" else 1))
    ts = parse_ts(text.strip())
    if ts is None:
        raise ValueError(f"--since: {text!r} is not like 24h, 7d, 2w or 2026-12-01")
    return ts if ts.tzinfo else ts.replace(tzinfo=timezone.utc)


def summarize(records, by, prices, home, since=None):
    """The rows of the report, most expensive (then most tokens) first, and their total."""
    rows = {}
    total = {"tokens": dict.fromkeys(TOKEN_FIELDS, 0), "cost": 0.0, "cost_kinds": dict.fromkeys(COST_KINDS, 0.0), "cache_saved": 0.0,
             "unpriced_tokens": 0, "messages": 0, "sessions": set(), "web_searches": 0}
    for rec in records:
        if since and (rec["ts"] is None or rec["ts"] < since):
            continue
        wt = worktree_of(rec["cwd"], home)
        if by == "worktree":
            key = (wt, rec["agent"])
        else:
            key = (rec["agent"] if by == "agent" else rec["model"] if by == "model" else rec["session"],)
        row = rows.get(key)
        if row is None:
            row = rows[key] = {"agent": rec["agent"], "worktree": worktree_label(wt), "path": wt, "branch": rec["branch"], "model": rec["model"],
                               "session": rec["session"], "models": set(), "sessions": set(), "messages": 0,
                               "tokens": dict.fromkeys(TOKEN_FIELDS, 0), "cost": 0.0, "cost_kinds": dict.fromkeys(COST_KINDS, 0.0),
                               "cache_saved": 0.0, "unpriced_tokens": 0, "web_searches": 0, "first": None, "last": None}
        row["branch"] = row["branch"] or rec["branch"]
        n = {"input": rec["input"], "output": rec["output"], "cache_read": rec["cache_read"],
             "cache_write": rec["cache_write_5m"] + rec["cache_write_1h"]}
        kinds = cost_of(rec, prices)
        saved = cache_saved(rec, prices)
        for target in (row, total):
            for k in TOKEN_FIELDS:
                target["tokens"][k] += n[k]
            target["messages"] += 1
            target["web_searches"] += rec.get("web_search", 0)
            target["sessions"].add((rec["agent"], rec["session"]))
            if kinds is None:
                target["unpriced_tokens"] += sum(n.values())
            else:
                target["cost"] += sum(kinds.values())
                target["cache_saved"] += saved
                for k in COST_KINDS:
                    target["cost_kinds"][k] += kinds[k]
        row["models"].add(rec["model"])
        if rec["ts"] and (row["last"] is None or rec["ts"] > row["last"]):
            row["last"] = rec["ts"]
        if rec["ts"] and (row["first"] is None or rec["ts"] < row["first"]):
            row["first"] = rec["ts"]
    out = []
    for row in rows.values():
        row["models"] = sorted(row["models"])
        row["sessions"] = len(row["sessions"])
        row["total_tokens"] = sum(row["tokens"].values())
        row["cost"] = round(row["cost"], 6)
        row["cost_kinds"] = {k: round(v, 6) for k, v in row["cost_kinds"].items()}
        row["cache_saved"] = round(row["cache_saved"], 6)
        row["cache_hit"] = cache_hit(row["tokens"])
        row["last"] = row["last"].isoformat() if row["last"] else None
        row["first"] = row["first"].isoformat() if row["first"] else None
        if by != "session":
            row.pop("session")
        if by != "model":
            row.pop("model")
        if by not in ("worktree", "session"):
            for k in ("worktree", "path", "branch"):
                row.pop(k)
        out.append(row)
    out.sort(key=lambda r: (-r["cost"], -r["total_tokens"]))
    total["sessions"] = len(total["sessions"])
    total["total_tokens"] = sum(total["tokens"].values())
    total["cost"] = round(total["cost"], 6)
    total["cost_kinds"] = {k: round(v, 6) for k, v in total["cost_kinds"].items()}
    total["cache_saved"] = round(total["cache_saved"], 6)
    total["cache_hit"] = cache_hit(total["tokens"])
    return out, total


def cache_hit(tokens):
    """The share of the prompt tokens read from the cache: cache reads / (input + cache reads + cache writes), or None with no prompt."""
    prompt = tokens["input"] + tokens["cache_read"] + tokens["cache_write"]
    return round(tokens["cache_read"] / prompt, 4) if prompt else None


def group_key(rec, by, home):
    """The name a record counts under in the timeline: its worktree's short name, its agent, model or session."""
    if by == "worktree":
        return worktree_label(worktree_of(rec["cwd"], home))
    return rec["agent"] if by == "agent" else rec["model"] if by == "model" else rec["session"]


def timeline(records, by, prices, home, since=None, until=None):
    """The tokens and cost of each hour (UTC, oldest first) per group, and per kind of token: [{"t": iso hour, "tokens": {key: n},
    "cost": {key: $}, "kinds": {"tokens": {kind: n}, "cost": {kind: $}}, "group_kinds": {key: {kind: n}}, "worktrees": {short name:
    [tokens, $]}}]. Only hours with usage in [since, until) are there; a record without a time is not."""
    hours = {}
    for rec in records:
        if rec["ts"] is None or (since and rec["ts"] < since) or (until and rec["ts"] >= until):
            continue
        ts = rec["ts"] if rec["ts"].tzinfo else rec["ts"].replace(tzinfo=timezone.utc)
        hour = ts.astimezone(timezone.utc).replace(minute=0, second=0, microsecond=0)
        h = hours.setdefault(hour, {"tokens": {}, "cost": {}, "kind_tokens": dict.fromkeys(TOKEN_FIELDS, 0), "kind_cost": {},
                                    "group_kinds": {}, "worktrees": {}})
        key = group_key(rec, by, home)
        n = sum(rec[k] for k in RECORD_FIELDS)
        h["tokens"][key] = h["tokens"].get(key, 0) + n
        gk = h["group_kinds"].setdefault(key, dict.fromkeys(TOKEN_FIELDS, 0))
        for k, v in (("input", rec["input"]), ("output", rec["output"]), ("cache_read", rec["cache_read"]),
                     ("cache_write", rec["cache_write_5m"] + rec["cache_write_1h"])):
            h["kind_tokens"][k] += v
            gk[k] += v
        wt = h["worktrees"].setdefault(worktree_label(worktree_of(rec["cwd"], home)), [0, 0.0])
        wt[0] += n
        kinds = cost_of(rec, prices)
        if kinds:
            dollars = sum(kinds.values())
            wt[1] += dollars
            if dollars:
                h["cost"][key] = h["cost"].get(key, 0.0) + dollars
            for k, v in kinds.items():
                if v:
                    h["kind_cost"][k] = h["kind_cost"].get(k, 0.0) + v
    return [{"t": hour.isoformat().replace("+00:00", "Z"), "tokens": h["tokens"], "cost": {k: round(v, 6) for k, v in h["cost"].items()},
             "kinds": {"tokens": {k: v for k, v in h["kind_tokens"].items() if v}, "cost": {k: round(v, 6) for k, v in h["kind_cost"].items()}},
             "group_kinds": {g: {k: v for k, v in kinds.items() if v} for g, kinds in h["group_kinds"].items()},
             "worktrees": {w: [n, round(c, 6)] for w, (n, c) in h["worktrees"].items()}}
            for hour, h in sorted(hours.items())]


def human(n):
    for unit, size in (("B", 1e9), ("M", 1e6), ("k", 1e3)):
        if n >= size:
            return f"{n / size:.1f}{unit}"
    return str(n)


def pct(share):
    return "-" if share is None else f"{share:.0%}" if share >= 0.01 or share == 0 else "<1%"


def money(row):
    if row["cost"] == 0 and row["unpriced_tokens"]:
        return "—"
    return f"${row['cost']:,.2f}" + ("+" if row["unpriced_tokens"] else "")


def render_table(rows, total, by, prices):
    label = {"worktree": "WORKTREE", "agent": "AGENT", "model": "MODEL", "session": "SESSION"}[by]
    head = [label] + (["AGENT", "BRANCH"] if by == "worktree" else ["AGENT"] if by in ("model", "session") else []) + \
        ["SESS", "INPUT", "OUTPUT", "CACHE RD", "CACHE WR", "HIT", "COST"]
    lines = []
    for r in rows:
        first = r["worktree"] if by == "worktree" else r["agent"] if by == "agent" else r["model"] if by == "model" else r["session"]
        extra = [r["agent"], r["branch"] or "-"] if by == "worktree" else [r["agent"]] if by in ("model", "session") else []
        t = r["tokens"]
        lines.append([first] + extra + [str(r["sessions"]), human(t["input"]), human(t["output"]), human(t["cache_read"]),
                                        human(t["cache_write"]), pct(r["cache_hit"]), money(r)])
    t = total["tokens"]
    foot = ["TOTAL"] + [""] * (len(head) - 8) + [str(total["sessions"]), human(t["input"]), human(t["output"]),
                                                human(t["cache_read"]), human(t["cache_write"]), pct(total["cache_hit"]), money(total)]
    widths = [max(len(row[i]) for row in [head, foot] + lines) for i in range(len(head))]

    def fmt(cells):
        return "  ".join(c.ljust(w) if i < len(head) - 6 else c.rjust(w) for i, (c, w) in enumerate(zip(cells, widths))).rstrip()

    out = [fmt(head)] + [fmt(row) for row in lines] + [fmt(foot)]
    if total["unpriced_tokens"]:
        out.append(f"+ {human(total['unpriced_tokens'])} tokens of models without a price are not in the cost (--prices adds them)")
    like = {m: prices.of(m) for r in rows for m in r["models"]}
    like = ["%s as %s" % (m, p.id) for m, p in sorted(like.items()) if p and p.source == "similar"]
    if like:
        out.append("Priced as the nearest version until their own price is known: " + ", ".join(like))
    ck = total["cost_kinds"]
    if total["cost"]:
        parts = [(k.replace("_", " "), ck[k]) for k in COST_KINDS if ck[k]]
        out.append("Cost by kind: " + ", ".join(f"{name} ${v:,.2f} ({v / total['cost']:.0%})" for name, v in parts)
                   + f"; the cache saved ${total['cache_saved']:,.2f}.")
    out.append(f"Cost: an estimate at the vendors' list prices of {PRICES_AS_OF}, not a bill. HIT: cache reads / prompt tokens.")
    return "\n".join(out)


def period_total(records, prices, start, end):
    """The cost and tokens of the records in [start, end): {"start", "end", "cost", "total_tokens", "unpriced_tokens", "tokens": {kind:
    n}, "cache_hit", "sessions"}."""
    out = {"start": start.isoformat(), "end": end.isoformat(), "cost": 0.0, "total_tokens": 0, "unpriced_tokens": 0,
           "tokens": dict.fromkeys(TOKEN_FIELDS, 0)}
    sessions = set()
    for rec in records:
        if rec["ts"] is None or not start <= rec["ts"] < end:
            continue
        n = sum(rec[k] for k in RECORD_FIELDS)
        out["total_tokens"] += n
        sessions.add((rec["agent"], rec["session"]))
        for k, v in (("input", rec["input"]), ("output", rec["output"]), ("cache_read", rec["cache_read"]),
                     ("cache_write", rec["cache_write_5m"] + rec["cache_write_1h"])):
            out["tokens"][k] += v
        kinds = cost_of(rec, prices)
        if kinds is None:
            out["unpriced_tokens"] += n
        else:
            out["cost"] += sum(kinds.values())
    out["cost"] = round(out["cost"], 6)
    out["cache_hit"] = cache_hit(out["tokens"])
    out["sessions"] = len(sessions)
    return out


def model_rows(records, prices, home, since):
    """The report's rows per model, each with its list price (dollars per million tokens: input, output, cache read) or None, and
    in price_like the model whose price it is when that is only an estimate."""
    rows, _total = summarize(records, "model", prices, home, since)
    for r in rows:
        p = prices.of(r["model"])
        r["price"] = dict(zip(("input", "output", "cache_read"), p.rates)) if p else None
        r["price_like"] = p.id if p and p.source == "similar" else None
    return rows


class _Parser(argparse.ArgumentParser):
    """An argument error is one line and a pointer to --help on stderr, exit 2 (the convention of the box's commands)."""

    def error(self, message):
        self.exit(2, "%s: %s\ntry: %s --help\n" % (self.prog, message, self.prog))


def main(argv=None):
    ap = _Parser(prog="swarmbox-usage", description="Tokens and estimated cost of the box's agents, per worktree.")
    ap.add_argument("--by", choices=GROUPS, default="worktree", help="group by (default: worktree and agent)")
    ap.add_argument("--since", help="only usage since: 24h, 7d, 2w or a date (2026-12-01)")
    ap.add_argument("--json", action="store_true", help="print JSON")
    ap.add_argument("--timeline", action="store_true", help="with --json: add the tokens and cost of each hour per group")
    ap.add_argument("--timeline-by", choices=GROUPS, help="with --timeline: the groups of the timeline (default: those of --by)")
    ap.add_argument("--compare-days", type=int, metavar="N",
                    help="with --since: the period before is the same span N days earlier (7: the same days of the week before)")
    ap.add_argument("--worktree", metavar="FOLDER", help="only the sessions of this folder, as the report names it (path)")
    ap.add_argument("--prices", default=os.environ.get("SWARMBOX_USAGE_PRICES", ""), help="JSON file with more model prices")
    ap.add_argument("--ingest", action="store_true", help="only copy what is new from the agents' transcripts into the ledger")
    ap.add_argument("--no-ingest", action="store_true", help="report from the ledger as it is, without reading the transcripts")
    ap.add_argument("--check", action="store_true", help="whether each agent's usage adapter still reads its transcripts")
    argv = list(sys.argv[1:] if argv is None else argv)
    args = ap.parse_args(["--help"] if argv == ["help"] else argv)

    home = os.path.expanduser("~")
    env = os.environ
    now = datetime.now(timezone.utc)
    path = ledger_path(home, env)
    try:
        since = parse_since(args.since, now)
        prices = load_prices(args.prices, read_catalog(catalog_path(path))[1])
    except FileNotFoundError:
        print(f"swarmbox-usage: --prices {args.prices}: no such file", file=sys.stderr)
        return 2
    except (OSError, ValueError) as e:
        print(f"swarmbox-usage: {e}", file=sys.stderr)
        return 2
    # a wrong argument is refused before the ingest reads every transcript
    if args.compare_days is not None and (args.compare_days < 1 or not since):
        print("swarmbox-usage: --compare-days needs --since and a number of days from 1", file=sys.stderr)
        return 2

    con = open_ledger(path)
    stats = {} if args.no_ingest else ingest(con, home, env)
    if args.ingest:
        update_catalog(con, catalog_path(path), args.prices, env)
        if args.json:
            json.dump({"ledger": path, "agents": stats}, sys.stdout)
            sys.stdout.write("\n")
        else:
            for aid, st in stats.items():
                print("%-12s %d sources, %d read, %d records" % (aid, st["sources"], st["read"], st["records"]))
        return 0
    if args.check:
        res = check(con, home, env)
        if args.json:
            json.dump({"ledger": path, "agents": res}, sys.stdout)
            sys.stdout.write("\n")
        else:
            for r in res:
                print("%-12s %s  %d transcripts, %d records%s" % (r["agent"], "ok  " if r["ok"] else "FAIL", r["sources"], r["records"],
                      "" if r["ok"] else "; %d changed this week gave none: the adapter no longer reads them" % r["recent_sources"]))
        return 0 if all(r["ok"] for r in res) else 1

    info = {a["id"]: {"label": a.get("label") or a["id"], "color": a.get("color") or ""} for a in swarmbox_agents.agents(env)}
    readers = [a["id"] for a in swarmbox_agents.agents(env) if a["hooks"].get("usage")]
    # the period before: the span just before since, or (--compare-days) the same span N days earlier
    shift = timedelta(days=args.compare_days) if args.compare_days else (now - since if since else None)
    previous_start, previous_end = (since - shift, now - shift) if since else (None, None)
    if previous_end is not None and previous_end > since:
        previous_end = since
    records = list(ledger_records(con, previous_start))
    if args.worktree:
        records = [r for r in records if worktree_of(r["cwd"], home) == args.worktree]
    rows, total = summarize(records, args.by, prices, home, since)
    if args.json:
        first = con.execute("SELECT MIN(ts) FROM records").fetchone()[0]
        report = {"by": args.by, "since": since.isoformat() if since else None, "generated": now.isoformat(),
                  "agents": readers, "agent_info": info, "prices_as_of": PRICES_AS_OF, "rows": rows, "total": total,
                  "previous": period_total(records, prices, previous_start, previous_end) if since else None,
                  "models": model_rows(records, prices, home, since),
                  "ledger": {"path": path, "first": datetime.fromtimestamp(first, timezone.utc).isoformat() if first else None}}
        if args.timeline:
            report["timeline"] = timeline(records, args.timeline_by or args.by, prices, home, since)
            if since:
                report["previous_timeline"] = timeline(records, args.timeline_by or args.by, prices, home, previous_start, previous_end)
        json.dump(report, sys.stdout, indent=None)
        sys.stdout.write("\n")
        return 0
    if not rows:
        print("No agent usage found" + (" in that period." if since else " (agents read: %s)." % (", ".join(readers) or "none")))
        return 0
    print(render_table(rows, total, args.by, prices))
    return 0


if __name__ == "__main__":
    sys.exit(swarmbox_agents.run_main(main))
