#!/usr/bin/env python3
"""swarmbox-usage: the tokens the agents of the box spent, and what they would cost at API prices, per worktree and agent.

It reads the agents' own session transcripts, nothing else, and changes nothing. How to read them is each agent's own knowledge: the
`usage.py` hook of its addon (docs/agents-design.md 3.2), found through the agent registry; today Claude Code's projects and Codex's
rollouts. An agent without that hook is not in the report.

A session belongs to the folder it started in; a folder inside a SwarmBox worktree (…/worktrees/<repo>/<name>/…) counts for that
worktree. The cost is an estimate at the Claude API's list prices (PRICES_AS_OF, docs/usage.md), priced per request and per kind of
token: input; output; cache reads at the model's own rate (0.025x to 0.1x the input price); cache writes at 1.25x input for 5 minutes
and 2x for 1 hour; then fast mode at 2x, US-only inference (`inference_geo: us`) at 1.1x, Claude Haiku 5.5's higher prices for a
prompt over 100,000 tokens, and $10 per 1,000 web searches. A subscription bills differently, and a model without a price (Codex's)
shows its tokens and no cost. More prices, or other ones: a JSON file `{"<model prefix>": {"input": 3, "output": 15, "cache_read":
0.3}}` (dollars per million tokens; a prefix of the file matches any model id that starts with it) given with --prices or
$SWARMBOX_USAGE_PRICES.

Usage:
  swarmbox-usage                     per worktree and agent, all time
  swarmbox-usage --since 7d          the last 7 days (also 24h, or a date: 2026-12-01)
  swarmbox-usage --by model          per model (also: agent, worktree, session)
  swarmbox-usage --json              the same as JSON (what the Web Studio's Usage panel reads)
  swarmbox-usage --json --timeline   with the tokens and cost of each hour (UTC) per group, for a chart over time
"""
import argparse
import json
import os
import re
import sys
from datetime import datetime, timedelta, timezone

for _d in (os.path.dirname(os.path.realpath(__file__)), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_agents.py")):
        sys.path.insert(0, _d)
        break

import swarmbox_agents  # noqa: E402  - the agent registry: which agents there are, and their usage hooks

# Dollars per million tokens: input, output, cache read (cache hits and refreshes), from the Claude API's pricing page
# (platform.claude.com/docs/en/about-claude/pricing) on PRICES_AS_OF. A built-in id matches the model itself, or the model with a date
# (-20250929, @20250929) or a context tag ([1m]) after it: never a newer model that only starts the same way (claude-opus-5 is not
# claude-opus-5-6), which shows no price rather than a wrong one.
PRICES_AS_OF = "2026-12-04"
PRICES = {
    "claude-fable-5-2": (8.0, 40.0, 0.20),
    "claude-mythos-5-2": (8.0, 40.0, 0.20),
    "claude-fable-5-1": (10.0, 50.0, 0.25),
    "claude-mythos-5-1": (10.0, 50.0, 0.25),
    "claude-fable-5": (10.0, 50.0, 1.0),
    "claude-mythos-5": (10.0, 50.0, 1.0),
    "claude-opus-5-5": (4.0, 20.0, 0.20),
    "claude-opus-5": (5.0, 25.0, 0.50),
    "claude-opus-4-8": (5.0, 25.0, 0.50),
    "claude-opus-4-7": (5.0, 25.0, 0.50),
    "claude-opus-4-6": (5.0, 25.0, 0.50),
    "claude-opus-4-5": (5.0, 25.0, 0.50),
    "claude-opus-4-1": (15.0, 75.0, 1.50),
    "claude-opus-4": (15.0, 75.0, 1.50),
    "claude-sonnet-5-5": (2.0, 10.0, 0.10),
    "claude-sonnet-5": (2.0, 10.0, 0.20),
    "claude-sonnet-4-6": (3.0, 15.0, 0.30),
    "claude-sonnet-4-5": (3.0, 15.0, 0.30),
    "claude-sonnet-4": (3.0, 15.0, 0.30),
    "claude-haiku-5-5": (0.10, 0.50, 0.01),
    "claude-haiku-4-5": (1.0, 5.0, 0.10),
}
# A model priced by prompt length: above the threshold (input + cache reads + cache writes of the request) the whole request pays these.
LONG_PROMPT = {"claude-haiku-5-5": (100_000, (0.50, 2.50, 0.05))}
CACHE_WRITE_5M = 1.25
CACHE_WRITE_1H = 2.0
FAST_FACTOR = 2.0          # fast mode: 2x every kind of token (Claude Opus 5.5, Opus 5, Fable 5.2, Mythos 5.2)
US_GEO_FACTOR = 1.1        # inference_geo "us": 1.1x every kind of token
WEB_SEARCH_DOLLARS = 0.01  # $10 per 1,000 searches
TOKEN_FIELDS = ("input", "output", "cache_read", "cache_write")
COST_KINDS = TOKEN_FIELDS + ("web_search",)
GROUPS = ("worktree", "agent", "model", "session")
WORKTREE_RE = re.compile(r"^(.*/worktrees/[^/]+/[^/]+)(?:/|$)")
BUILTIN_TAIL_RE = re.compile(r"(?:[-@]\d{8})?(?:\[[^\]]*\])?")


def load_prices(path):
    """The prices: {id or prefix: ((input, output, cache_read), loose)}, the built-in ones exact (BUILTIN_TAIL_RE), those of the JSON
    file at path (if any) over them, loose: they match any model id that starts with them."""
    prices = {k: (v, False) for k, v in PRICES.items()}
    if not path:
        return prices
    with open(path, encoding="utf-8") as f:
        extra = json.load(f)
    if not isinstance(extra, dict):
        raise ValueError(f"{path}: expected an object of model prefixes")
    for prefix, p in extra.items():
        if not isinstance(p, dict) or not all(isinstance(p.get(k), (int, float)) for k in ("input", "output")):
            raise ValueError(f"{path}: {prefix}: needs numbers for input and output")
        prices[prefix] = ((float(p["input"]), float(p["output"]), float(p.get("cache_read", p["input"] * 0.1))), True)
    return prices


def price_for(model, prices):
    """(id, (input, output, cache_read)) of the longest price id that matches the model, or (None, None)."""
    best = None
    for key, (p, loose) in prices.items():
        if not model.startswith(key) or (best and len(key) <= len(best)):
            continue
        if loose or BUILTIN_TAIL_RE.fullmatch(model[len(key):]):
            best = key
    return (best, prices[best][0]) if best else (None, None)


def cost_of(rec, prices):
    """Dollars of one usage record (one request) per kind of token (COST_KINDS), or None when its model has no price."""
    key, p = price_for(rec["model"], prices)
    if p is None:
        return None
    long = LONG_PROMPT.get(key)
    if long and rec["input"] + rec["cache_read"] + rec["cache_write_5m"] + rec["cache_write_1h"] > long[0]:
        p = long[1]
    inp, out, cread = p
    factor = (FAST_FACTOR if rec.get("speed") == "fast" else 1.0) * (US_GEO_FACTOR if rec.get("geo") == "us" else 1.0)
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
    key, p = price_for(rec["model"], prices)
    if p is None:
        return None
    long = LONG_PROMPT.get(key)
    if long and rec["input"] + rec["cache_read"] + rec["cache_write_5m"] + rec["cache_write_1h"] > long[0]:
        p = long[1]
    inp, _out, cread = p
    factor = (FAST_FACTOR if rec.get("speed") == "fast" else 1.0) * (US_GEO_FACTOR if rec.get("geo") == "us" else 1.0)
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


def agent_records(home, env):
    """The usage records of every agent of the registry that has a usage hook, each with its agent's id and a parsed timestamp."""
    for a in swarmbox_agents.agents(env):
        mod = swarmbox_agents.hook(a["id"], "usage", env)
        if mod is None:
            continue
        try:
            for r in mod.records(home, env):
                rec = {"agent": a["id"], "session": str(r.get("session") or "?"), "cwd": r.get("cwd") or "",
                       "branch": r.get("branch") or "", "model": r.get("model") or "?", "speed": r.get("speed") or "",
                       "geo": r.get("geo") or "", "web_search": int(r.get("web_search") or 0),
                       "ts": parse_ts(r.get("ts")) if r.get("ts") else None}
                for k in RECORD_FIELDS:
                    rec[k] = int(r.get(k) or 0)
                yield rec
        except Exception as e:  # noqa: BLE001  - one agent's broken reader does not hide the others
            sys.stderr.write("swarmbox-usage: the usage hook of %s failed: %s\n" % (a["id"], e))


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
                               "cache_saved": 0.0, "unpriced_tokens": 0, "web_searches": 0, "last": None}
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


def timeline(records, by, prices, home, since=None):
    """The tokens and cost of each hour (UTC, oldest first) per group, and per kind of token: [{"t": iso hour, "tokens": {key: n},
    "cost": {key: $}, "kinds": {"tokens": {kind: n}, "cost": {kind: $}}}]. Only hours with usage are there; a record without a time is
    not."""
    hours = {}
    for rec in records:
        if rec["ts"] is None or (since and rec["ts"] < since):
            continue
        ts = rec["ts"] if rec["ts"].tzinfo else rec["ts"].replace(tzinfo=timezone.utc)
        hour = ts.astimezone(timezone.utc).replace(minute=0, second=0, microsecond=0)
        h = hours.setdefault(hour, {"tokens": {}, "cost": {}, "kind_tokens": dict.fromkeys(TOKEN_FIELDS, 0), "kind_cost": {}})
        key = group_key(rec, by, home)
        h["tokens"][key] = h["tokens"].get(key, 0) + sum(rec[k] for k in RECORD_FIELDS)
        for k, v in (("input", rec["input"]), ("output", rec["output"]), ("cache_read", rec["cache_read"]),
                     ("cache_write", rec["cache_write_5m"] + rec["cache_write_1h"])):
            h["kind_tokens"][k] += v
        kinds = cost_of(rec, prices)
        if kinds:
            dollars = sum(kinds.values())
            if dollars:
                h["cost"][key] = h["cost"].get(key, 0.0) + dollars
            for k, v in kinds.items():
                if v:
                    h["kind_cost"][k] = h["kind_cost"].get(k, 0.0) + v
    return [{"t": hour.isoformat().replace("+00:00", "Z"), "tokens": h["tokens"], "cost": {k: round(v, 6) for k, v in h["cost"].items()},
             "kinds": {"tokens": {k: v for k, v in h["kind_tokens"].items() if v}, "cost": {k: round(v, 6) for k, v in h["kind_cost"].items()}}}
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


def render_table(rows, total, by):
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
    ck = total["cost_kinds"]
    if total["cost"]:
        parts = [(k.replace("_", " "), ck[k]) for k in COST_KINDS if ck[k]]
        out.append("Cost by kind: " + ", ".join(f"{name} ${v:,.2f} ({v / total['cost']:.0%})" for name, v in parts)
                   + f"; the cache saved ${total['cache_saved']:,.2f}.")
    out.append(f"Cost: an estimate at Claude API list prices of {PRICES_AS_OF}, not a bill. HIT: cache reads / prompt tokens.")
    return "\n".join(out)


def main(argv=None):
    ap = argparse.ArgumentParser(prog="swarmbox-usage", description="Tokens and estimated cost of the box's agents, per worktree.")
    ap.add_argument("--by", choices=GROUPS, default="worktree", help="group by (default: worktree and agent)")
    ap.add_argument("--since", help="only usage since: 24h, 7d, 2w or a date (2026-12-01)")
    ap.add_argument("--json", action="store_true", help="print JSON")
    ap.add_argument("--timeline", action="store_true", help="with --json: add the tokens and cost of each hour per group")
    ap.add_argument("--prices", default=os.environ.get("SWARMBOX_USAGE_PRICES", ""), help="JSON file with more model prices")
    args = ap.parse_args(argv)

    home = os.path.expanduser("~")
    now = datetime.now(timezone.utc)
    try:
        since = parse_since(args.since, now)
        prices = load_prices(args.prices)
    except (OSError, ValueError) as e:
        print(f"swarmbox-usage: {e}", file=sys.stderr)
        return 2

    env = os.environ
    readers = [a["id"] for a in swarmbox_agents.agents(env) if a["hooks"].get("usage")]
    records = list(agent_records(home, env))
    rows, total = summarize(records, args.by, prices, home, since)
    if args.json:
        report = {"by": args.by, "since": since.isoformat() if since else None, "generated": now.isoformat(),
                  "agents": readers, "prices_as_of": PRICES_AS_OF, "rows": rows, "total": total}
        if args.timeline:
            report["timeline"] = timeline(records, args.by, prices, home, since)
        json.dump(report, sys.stdout, indent=None)
        sys.stdout.write("\n")
        return 0
    if not rows:
        print("No agent usage found" + (" in that period." if since else " (agents read: %s)." % (", ".join(readers) or "none")))
        return 0
    print(render_table(rows, total, args.by))
    return 0


if __name__ == "__main__":
    sys.exit(main())
