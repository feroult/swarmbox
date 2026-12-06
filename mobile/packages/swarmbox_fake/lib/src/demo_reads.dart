part of 'fake_box.dart';

// The demo box's 1.9 reads (04 §4.7): a small file tree, two repositories' worktrees with their commits and diffs, the
// dev servers, and a ledger of usage. Made from fixed data and the box's clock, so a reload shows the same box.

/// A file of the demo tree: its text (or bytes, base64) and how long ago it changed.
final class _DemoFile {
  const _DemoFile(this.age, {this.text, this.base64});

  final Duration age;
  final String? text;
  final String? base64;

  Uint8List get bytes => text != null ? Uint8List.fromList(utf8.encode(text!)) : base64Decode(base64!);
}

/// A chart of the capped backoff, 160 × 96: a real PNG, so the viewer has an image to show.
const _backoffPng =
    'iVBORw0KGgoAAAANSUhEUgAAAKAAAABgCAIAAAAVRe7OAAABJElEQVR42u3csQ2CQBiG4ZuEEZiMgils2MOwi+NQ2EpCYuN5HsREuf9J3gq/SLgnWJq6'
    'rs82jJd3H+lEJcCABViABViABViAAQMGLMACLMACLMCAC8DLNG9FvnK73rcKV9Z9zabmm4/d/fUpvMFVPU8z2/8s/UQDBgwYMGDAgLEBBgwYMGDAgAED'
    'BgwYMGDAgAEDBgwYMGDAgAEDBgwYMGDAgAEDBgwYMGDAgAEDBgwYcBg2wIABAwYMGDBgwIABAwYMGDBgwIABAwYMGDBgwIABA24ZODIbYMCAAQMGDBgw'
    'YMCAAQMGDBgw4N8DYwNsCdgSMGDAgAEDdsSAYQC2BGz5fWBHDNgSsCVgS8CWgAF/BFYDpeb/kDJ4gAELsAALsABrbw9U0nTWc3PNKQAAAABJRU5ErkJg'
    'gg==';

/// The waits full jitter draws, under the 30 s cap, 160 × 96: a second picture of the folder, to swipe to.
const _jitterPng =
    'iVBORw0KGgoAAAANSUhEUgAAAKAAAABgCAIAAAAVRe7OAAABsUlEQVR42u3c3U3DMBSAUU/SEZDKDCzKS5fpGAzBK0hIPBTi/EBs3+sjfQ8IkVB6Yiet'
    'G8r1+UWJK5fLkxIHGLAAC7AAC7AACzBgARZgARZgAVYF2Ipp3G5vr59ZD07bF7Ap2jlYEwLfb+8KmhEc/sxqigYM2EWWEoxywIBlihZgARZgAZb1YPcH'
    'yxQtwBpg4QHw0IqADdOVnQBOfpQAdpElwAKsPldhgMMAH2MGnHwcA3YOVpNB+b8fhwY8DbAVU+vBcg7WaTcXAZ4duP7rAIcnB5wKeO+uACc/VgC7ihZg'
    'ARZgAfamFeDRgRsfE4CTD3rAySdq68GN/m9zr30awclnBcBeJgmwADuVAs4oBDjzfUGm6MCfUI9CDjj5mAbsKlqABdgrIsC9OQHPMl7jvuq1Htxtffe8'
    '3SZfD/51tG2/c37XOI44h6cC/v56L/DqURJ36i6B2M4bImfIDXI0lOhz7LBP8XTASzPe4bd2VzdZ+oERnvpmj6E0+2Pqp7RV5i2bBxpb/YF/Dq/tVUZn'
    'HfLh+0sbHrj8ib6sOzTw4Sf6j5sD9l40YAEWYAEWYAHWYx9tSszbfsLFLwAAAABJRU5ErkJggg==';

/// The demo tree, by path (the home as `~`). Folders are what the paths imply.
final Map<String, _DemoFile> _demoTree = {
  '~/shop-api/README.md': const _DemoFile(Duration(minutes: 38), text: _readme),
  '~/shop-api/pyproject.toml': const _DemoFile(Duration(days: 10), text: _pyproject),
  '~/shop-api/.gitignore': const _DemoFile(Duration(days: 40), text: '.venv/\n__pycache__/\n.env\n.worktrees/\n'),
  '~/shop-api/openapi.json': const _DemoFile(Duration(days: 2), text: _openapi),
  '~/shop-api/src/app.py': const _DemoFile(Duration(days: 3), text: _appPy),
  '~/shop-api/src/payments/retry.py': const _DemoFile(Duration(minutes: 24), text: _retryPy),
  '~/shop-api/src/auth/token.py': const _DemoFile(Duration(minutes: 6), text: _tokenPy),
  '~/shop-api/tests/test_retry.py': const _DemoFile(Duration(minutes: 22), text: _testRetryPy),
  '~/shop-api/docs/img/backoff.png': const _DemoFile(Duration(minutes: 30), base64: _backoffPng),
  '~/shop-api/docs/img/jitter.png': const _DemoFile(Duration(minutes: 28), base64: _jitterPng),
  '~/shop-api/docs/architecture.md': const _DemoFile(Duration(days: 6), text: _architecture),
  '~/shop-api/data/orders.csv': const _DemoFile(Duration(hours: 5), text: _ordersCsv),
  '~/swarmbox/README.md': const _DemoFile(Duration(days: 1), text: _swarmboxReadme),
  '~/swarmbox/mobile/app/lib/main.dart': const _DemoFile(Duration(hours: 2), text: _mainDart),
  '~/swarmbox/mobile/docs/plan.md': const _DemoFile(Duration(minutes: 12), text: _planMd),
  '/tmp/shots/checkout.png': const _DemoFile(Duration(minutes: 4), base64: _backoffPng),
  '/tmp/coverage/index.html': const _DemoFile(Duration(minutes: 50), text: _coverageHtml),
  '~/.ssh/id_ed25519': const _DemoFile(Duration(days: 90), text: 'never served'),
};

/// Under these the box refuses to read (logins, keys, its env file), as `isRestrictedPath` does.
const _restricted = ['~/.ssh', '~/.gnupg', '~/.config/swarmbox', '~/.claude/.credentials.json'];

/// The box's MIME map, by extension, and the viewer's category of each.
const _types = <String, (FileCategory, String)>{
  'md': (FileCategory.markdown, 'text/markdown; charset=utf-8'),
  'png': (FileCategory.image, 'image/png'),
  'jpg': (FileCategory.image, 'image/jpeg'),
  'svg': (FileCategory.image, 'image/svg+xml'),
  'html': (FileCategory.html, 'text/html; charset=utf-8'),
  'pdf': (FileCategory.pdf, 'application/pdf'),
  'mp4': (FileCategory.video, 'video/mp4'),
  'mp3': (FileCategory.audio, 'audio/mpeg'),
  'json': (FileCategory.json, 'application/json; charset=utf-8'),
  'csv': (FileCategory.code, 'text/csv; charset=utf-8'),
  'py': (FileCategory.code, 'text/x-python; charset=utf-8'),
  'dart': (FileCategory.code, 'text/x-dart; charset=utf-8'),
  'toml': (FileCategory.code, 'text/plain; charset=utf-8'),
  'gitignore': (FileCategory.code, 'text/plain; charset=utf-8'),
};

/// One worktree's story: its commits (newest first) and the files it changed, each with its diff's hunks.
final class _DemoBranch {
  const _DemoBranch({
    required this.commits,
    required this.files,
    this.behind = 0,
    this.uncommitted = 0,
    this.conflictFiles = const [],
  });

  final List<(String sha, String subject, Duration age)> commits;
  final List<(String path, FileChange status, String hunks)> files;
  final int behind;
  final int uncommitted;
  final List<String> conflictFiles;
}

/// The design box's worktrees: the snapshot's own and the ones its tabs work in.
const _demoBranches = <String, _DemoBranch>{
  'retry-jitter': _DemoBranch(
    behind: 1,
    commits: [
      ('9f2c4e1', 'retry: cap the backoff at 30 s', Duration(minutes: 24)),
      ('3b71d0a', 'retry: add full jitter to the payment client', Duration(hours: 15)),
    ],
    files: [
      ('src/payments/retry.py', FileChange.modified, _retryHunks),
      ('tests/test_retry.py', FileChange.added, _testRetryHunks),
      ('docs/img/backoff.png', FileChange.added, ''),
    ],
  ),
  'auth-retry': _DemoBranch(
    uncommitted: 1,
    commits: [('c41e9b2', 'auth: compare the expiry with <=', Duration(minutes: 9))],
    files: [('src/auth/token.py', FileChange.modified, _tokenHunks)],
  ),
  'backoff-cap': _DemoBranch(
    behind: 2,
    conflictFiles: ['src/payments/retry.py'],
    commits: [
      ('7d0a5f3', 'retry: read the cap from settings', Duration(hours: 2)),
      ('e19b8c4', 'settings: add PAYMENTS_BACKOFF_CAP', Duration(hours: 3)),
    ],
    files: [('src/payments/retry.py', FileChange.modified, _capHunks)],
  ),
  'wt-0340': _DemoBranch(
    commits: [
      ('5a3e2d1', 'docs(mobile): the native file viewer', Duration(minutes: 12)),
      ('0b9f7c6', 'docs(mobile): previews and usage, phone-first', Duration(minutes: 40)),
      ('d2c8e40', 'docs(mobile): the parity matrix', Duration(hours: 1)),
    ],
    files: [('mobile/docs/plan.md', FileChange.modified, _planHunks)],
  ),
};

/// One worktree as the demo box sees it now: its repository, its story, and what syncs changed.
final class _DemoWorktree {
  _DemoWorktree(this._box, this.id, this.folder, this.branch, this.base, {this.live});

  final FakeBox _box;
  final String id;
  final Folder folder;
  final String branch;
  final String base;

  /// The snapshot's record, when it is one of the snapshot's worktrees.
  final Worktree? live;

  _DemoBranch get story => _demoBranches[branch] ?? const _DemoBranch(commits: [], files: []);

  int get ahead => _box._landed.contains(id) ? 0 : live?.ahead ?? story.commits.length + (_box._mergeCommits[id] ?? 0);
  int get behind => _box._synced[id] ?? story.behind;
  int get uncommitted => _box._committedUncommitted[id] ?? live?.uncommitted ?? story.uncommitted;
  bool get canMerge => live != null ? live!.canMerge && live!.conflicts == 0 : story.conflictFiles.isEmpty;
}

/// A push of a repository's main checkout: when it started, and what it sends.
final class _DemoPush {
  _DemoPush({
    required this.jobId,
    required this.branch,
    required this.upstream,
    required this.at,
    required this.commits,
  });

  final String jobId;
  final String branch;
  final String upstream;
  final DateTime at;
  final int commits;

  /// The folder's ahead was set to 0 once it finished.
  bool settled = false;
}

/// How long the demo's push takes: the hook first, then the send.
const _hookTime = Duration(milliseconds: 1200);
const _pushTime = Duration(seconds: 3);

/// A record of the usage ledger: one session's tokens in one hour.
final class _UsageRecord {
  const _UsageRecord(
    this.at,
    this.agent,
    this.model,
    this.worktree,
    this.session,
    this.tokens,
    this.messages,
    this.web,
  );

  final DateTime at;
  final String agent;
  final String model;
  final int worktree;
  final String session;
  final UsageTokens tokens;
  final int messages;
  final int web;
}

/// Dollars per million tokens: input, output, cache read, cache write (null: no price).
const _prices = <String, (double, double, double, double)?>{
  'claude-opus-5-5': (5, 25, 0.5, 6.25),
  'claude-sonnet-5-5': (3, 15, 0.3, 3.75),
  'gpt-5.1-codex': (1.25, 10, 0.125, 1.25),
  'qwen3-coder-30b': null,
};

const _agentModels = {
  'claude': ['claude-opus-5-5', 'claude-sonnet-5-5'],
  'codex': ['gpt-5.1-codex'],
  'opencode': ['qwen3-coder-30b'],
};

const _agentLabels = {'claude': 'Claude Code', 'codex': 'Codex', 'opencode': 'OpenCode'};

/// The worktrees the ledger's sessions ran in: (name, path, branch).
const _usageWorktrees = [
  ('shop-api · retry-jitter', '~/shop-api/.worktrees/retry-jitter', 'retry-jitter'),
  ('shop-api · auth-retry', '~/shop-api/.worktrees/auth-retry', 'auth-retry'),
  ('shop-api', '~/shop-api', 'main'),
  ('swarmbox · wt-0340', '~/swarmbox/.worktrees/wt-0340', 'wt-0340'),
];

/// How many days back the ledger goes.
const _ledgerDays = 40;

/// The ledger, made from each day's number, so the same day always has the same sessions.
List<_UsageRecord> _ledger(DateTime now) {
  final today = DateTime.utc(now.year, now.month, now.day);
  final out = <_UsageRecord>[];
  for (var back = _ledgerDays - 1; back >= 0; back--) {
    final day = today.subtract(Duration(days: back));
    var seed = day.millisecondsSinceEpoch ~/ 86400000;
    int next(int n) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return (seed >> 8) % n;
    }

    final weekend = day.weekday >= DateTime.saturday;
    final sessions = weekend ? 1 + next(2) : 3 + next(4);
    for (var s = 0; s < sessions; s++) {
      final agent = switch (next(10)) {
        < 7 => 'claude',
        < 9 => 'codex',
        _ => 'opencode',
      };
      final models = _agentModels[agent]!;
      final model = models[next(models.length)];
      final worktree = next(_usageWorktrees.length);
      final start = 8 + next(12);
      final hours = 1 + next(3);
      for (var h = 0; h < hours; h++) {
        final at = day.add(Duration(hours: start + h, minutes: next(60)));
        if (at.isAfter(now)) continue;
        final scale = 1 + next(6);
        out.add(
          _UsageRecord(
            at,
            agent,
            model,
            worktree,
            '${day.month}${day.day}-$s',
            UsageTokens(
              input: 9000 * scale + next(4000),
              output: 14000 * scale + next(9000),
              cacheRead: 610000 * scale + next(200000),
              cacheWrite: 42000 * scale + next(20000),
            ),
            12 * scale + next(10),
            next(8) == 0 ? 1 + next(3) : 0,
          ),
        );
      }
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out;
}

double _round(double v) => (v * 1e6).roundToDouble() / 1e6;

UsageCostKinds _costKinds(_UsageRecord r) {
  final p = _prices[r.model];
  if (p == null) return const UsageCostKinds(input: 0, output: 0, cacheRead: 0, cacheWrite: 0, webSearch: 0);
  final t = r.tokens;
  return UsageCostKinds(
    input: t.input * p.$1 / 1e6,
    output: t.output * p.$2 / 1e6,
    cacheRead: t.cacheRead * p.$3 / 1e6,
    cacheWrite: t.cacheWrite * p.$4 / 1e6,
    webSearch: r.web * 0.01,
  );
}

double _cost(_UsageRecord r) {
  final k = _costKinds(r);
  return k.input + k.output + k.cacheRead + k.cacheWrite + k.webSearch;
}

int _totalTokens(UsageTokens t) => t.input + t.output + t.cacheRead + t.cacheWrite;

UsageTokens _sumTokens(Iterable<_UsageRecord> rs) => UsageTokens(
  input: rs.fold(0, (s, r) => s + r.tokens.input),
  output: rs.fold(0, (s, r) => s + r.tokens.output),
  cacheRead: rs.fold(0, (s, r) => s + r.tokens.cacheRead),
  cacheWrite: rs.fold(0, (s, r) => s + r.tokens.cacheWrite),
);

double? _cacheHit(UsageTokens t) {
  final prompt = t.input + t.cacheRead + t.cacheWrite;
  return prompt == 0 ? null : _round(t.cacheRead / prompt);
}

double _sumCost(Iterable<_UsageRecord> rs) => _round(rs.fold(0.0, (s, r) => s + _cost(r)));

int _unpriced(Iterable<_UsageRecord> rs) =>
    rs.where((r) => _prices[r.model] == null).fold(0, (s, r) => s + _totalTokens(r.tokens));

/// The report of [period] from the ledger, as `/api/usage` sums it; with no [ledger], a box where nothing ran yet.
UsageReport _usageReport(DateTime now, Seq seq, UsagePeriod period, {bool ledger = true}) {
  final records = ledger ? _ledger(now) : const <_UsageRecord>[];
  final span = switch (period) {
    UsagePeriod.day => const Duration(hours: 24),
    UsagePeriod.week => const Duration(days: 7),
    UsagePeriod.month => const Duration(days: 30),
    _ => null,
  };
  final since = span == null ? null : now.subtract(span);
  final rs = [
    for (final r in records)
      if (since == null || !r.at.isBefore(since)) r,
  ];
  final tokens = _sumTokens(rs);
  final kinds = rs.map(_costKinds);
  final total = UsageTotal(
    cost: _sumCost(rs),
    totalTokens: _totalTokens(tokens),
    tokens: tokens,
    unpricedTokens: _unpriced(rs),
    costKinds: UsageCostKinds(
      input: _round(kinds.fold(0.0, (s, k) => s + k.input)),
      output: _round(kinds.fold(0.0, (s, k) => s + k.output)),
      cacheRead: _round(kinds.fold(0.0, (s, k) => s + k.cacheRead)),
      cacheWrite: _round(kinds.fold(0.0, (s, k) => s + k.cacheWrite)),
      webSearch: _round(kinds.fold(0.0, (s, k) => s + k.webSearch)),
    ),
    cacheHit: _cacheHit(tokens),
    cacheSaved: _round(
      rs.fold(0.0, (s, r) {
        final p = _prices[r.model];
        return p == null ? s : s + r.tokens.cacheRead * (p.$1 - p.$3) / 1e6;
      }),
    ),
    sessions: rs.map((r) => r.session).toSet().length,
    messages: rs.fold(0, (s, r) => s + r.messages),
  );
  UsagePrevious? previous;
  if (since != null) {
    final start = since.subtract(span!);
    final before = [
      for (final r in records)
        if (!r.at.isBefore(start) && r.at.isBefore(since)) r,
    ];
    final t = _sumTokens(before);
    previous = UsagePrevious(
      start: start,
      end: since,
      cost: _sumCost(before),
      totalTokens: _totalTokens(t),
      tokens: t,
      unpricedTokens: _unpriced(before),
      cacheHit: _cacheHit(t),
      sessions: before.map((r) => r.session).toSet().length,
    );
  }
  final bucket = period == UsagePeriod.day ? UsageBucket.hour : UsageBucket.day;
  DateTime bucketOf(DateTime at) => bucket == UsageBucket.hour
      ? DateTime.utc(at.year, at.month, at.day, at.hour)
      : DateTime.utc(at.year, at.month, at.day);
  final byBucket = <DateTime, List<_UsageRecord>>{};
  for (final r in rs) {
    (byBucket[bucketOf(r.at)] ??= []).add(r);
  }
  List<T> byKey<T, K>(Iterable<_UsageRecord> rs, K Function(_UsageRecord) key, T Function(K, List<_UsageRecord>) row) {
    final groups = <K, List<_UsageRecord>>{};
    for (final r in rs) {
      (groups[key(r)] ??= []).add(r);
    }
    return [for (final e in groups.entries) row(e.key, e.value)];
  }

  final series = [
    for (final e in byBucket.entries)
      UsagePoint(
        start: e.key,
        cost: _sumCost(e.value),
        totalTokens: _totalTokens(_sumTokens(e.value)),
        agents: byKey(
          e.value,
          (r) => r.agent,
          (a, rs) => UsageAgentShare(agent: a, cost: _sumCost(rs), totalTokens: _totalTokens(_sumTokens(rs))),
        )..sort((a, b) => b.cost.compareTo(a.cost)),
      ),
  ];
  final agents = byKey(rs, (r) => r.agent, (a, rs) {
    final t = _sumTokens(rs);
    return UsageAgentRow(
      agent: a,
      label: _agentLabels[a] ?? a,
      cost: _sumCost(rs),
      totalTokens: _totalTokens(t),
      tokens: t,
      cacheHit: _cacheHit(t),
      sessions: rs.map((r) => r.session).toSet().length,
      messages: rs.fold(0, (s, r) => s + r.messages),
      last: rs.last.at,
    );
  })..sort((a, b) => b.cost.compareTo(a.cost));
  final models = byKey(rs, (r) => r.model, (m, rs) {
    final t = _sumTokens(rs);
    final p = _prices[m];
    return UsageModelRow(
      model: m,
      cost: _sumCost(rs),
      totalTokens: _totalTokens(t),
      tokens: t,
      cacheHit: _cacheHit(t),
      messages: rs.fold(0, (s, r) => s + r.messages),
      price: p == null ? null : UsagePrice(input: p.$1, output: p.$2, cacheRead: p.$3),
    );
  })..sort((a, b) => b.cost.compareTo(a.cost));
  final worktrees = byKey(rs, (r) => (r.worktree, r.agent), (k, rs) {
    final w = _usageWorktrees[k.$1];
    return UsageWorktreeRow(
      worktree: w.$1,
      path: w.$2,
      branch: w.$3,
      agent: k.$2,
      cost: _sumCost(rs),
      totalTokens: _totalTokens(_sumTokens(rs)),
      sessions: rs.map((r) => r.session).toSet().length,
      last: rs.last.at,
    );
  })..sort((a, b) => b.cost.compareTo(a.cost));
  return UsageReport(
    serverTime: now,
    seq: seq,
    period: period,
    since: since,
    firstRecord: records.isEmpty ? null : records.first.at,
    pricesAsOf: '2026-11-15',
    total: total,
    previous: previous,
    bucket: bucket,
    series: series,
    agents: agents,
    models: models,
    worktrees: worktrees,
    truncated: false,
  );
}

// ---- The tree's texts ----

const _readme = '''# shop-api

The payments and orders API behind the shop: Python 3.12, FastAPI and Postgres.

## Run it

```sh
uv sync
uv run fastapi dev src/app.py
```

The API listens on port 8000; its docs are at `/docs`.

## Retries

Calls to the payment provider retry with **full jitter**, capped at 30 s
([`src/payments/retry.py`](src/payments/retry.py#L10-L12)). The design is in
[architecture.md](docs/architecture.md).

![The capped backoff](docs/img/backoff.png)

> [!NOTE]
> A payment that times out is never charged twice: the order id is the provider's
> idempotency key.

| Attempt | Longest wait |
|--------:|-------------:|
| 1 | 0.5 s |
| 2 | 1 s |
| 3 | 2 s |
| 6 | 16 s |
| 7+ | 30 s |

## Layout

- `src/app.py`: the routes
- `src/payments/`: the provider's client and its retries
- `src/auth/`: tokens
- `tests/`: `uv run pytest -q`
- `data/orders.csv`: a sample of last week's orders

## Next

- [x] Full jitter on the payment client
- [x] Cap the backoff at 30 s
- [ ] Read the cap from settings
''';

const _pyproject = '''[project]
name = "shop-api"
version = "0.14.2"
requires-python = ">=3.12"
dependencies = [
  "fastapi>=0.115",
  "httpx>=0.28",
  "psycopg[binary]>=3.2",
]

[tool.pytest.ini_options]
testpaths = ["tests"]
''';

const _openapi = '''{
  "openapi": "3.1.0",
  "info": { "title": "shop-api", "version": "0.14.2" },
  "paths": {
    "/orders": {
      "get": { "summary": "List orders", "responses": { "200": { "description": "The orders" } } },
      "post": { "summary": "Create an order", "responses": { "201": { "description": "Created" } } }
    },
    "/orders/{id}/pay": {
      "post": { "summary": "Pay an order", "responses": { "202": { "description": "Payment started" } } }
    }
  }
}
''';

const _appPy = '''from fastapi import FastAPI

from payments.retry import with_retries
from payments.client import charge

app = FastAPI(title="shop-api")


@app.post("/orders/{order_id}/pay", status_code=202)
async def pay(order_id: str) -> dict[str, str]:
    payment = await with_retries(lambda: charge(order_id))
    return {"order": order_id, "payment": payment.id}
''';

const _retryPy = '''import asyncio
import random
from collections.abc import Awaitable, Callable

BASE = 0.5
CAP = 30.0
ATTEMPTS = 8


def backoff(attempt: int) -> float:
    """Full jitter: a random wait up to the exponential step, capped."""
    return random.uniform(0, min(CAP, BASE * 2**attempt))


async def with_retries[T](call: Callable[[], Awaitable[T]]) -> T:
    for attempt in range(ATTEMPTS):
        try:
            return await call()
        except TimeoutError:
            if attempt == ATTEMPTS - 1:
                raise
            await asyncio.sleep(backoff(attempt))
    raise AssertionError("unreachable")
''';

const _tokenPy = '''from datetime import datetime, UTC


def expired(expires_at: datetime, now: datetime | None = None) -> bool:
    now = now or datetime.now(UTC)
    return expires_at <= now
''';

const _testRetryPy = '''import pytest

from payments.retry import CAP, backoff, with_retries


def test_backoff_is_capped():
    assert all(backoff(n) <= CAP for n in range(20))


@pytest.mark.asyncio
async def test_retries_until_it_works():
    calls = []

    async def flaky():
        calls.append(1)
        if len(calls) < 3:
            raise TimeoutError
        return "ok"

    assert await with_retries(flaky) == "ok"
    assert len(calls) == 3
''';

const _architecture = '''# Architecture

```
phone ──► Cloudflare ──► shop-api ──► Postgres
                            │
                            └──► payment provider (retries, §Retries)
```

Each order moves `new → paid → shipped`; a payment that times out is retried with
full jitter and never charged twice (the provider's idempotency key is the order id).

```mermaid
stateDiagram-v2
  [*] --> new
  new --> paid: charge ok
  paid --> shipped
```

> [!WARNING]
> Never retry a `4xx` from the provider: only timeouts and `5xx`.

Back to the [README](../README.md).
''';

const _ordersCsv = '''order_id,created_at,customer,items,total_usd,status
o_1042,2026-11-24T09:12:00Z,c_311,3,58.40,shipped
o_1043,2026-11-24T10:03:00Z,c_097,1,12.00,shipped
o_1044,2026-11-25T14:41:00Z,c_311,2,31.90,paid
o_1045,2026-11-26T08:20:00Z,c_502,5,104.75,paid
o_1046,2026-11-27T19:55:00Z,c_128,1,9.99,new
o_1047,2026-11-28T11:30:00Z,c_097,4,77.10,new
''';

const _swarmboxReadme = '''# SwarmBox

One box for your coding agents: they build, test and run freely inside it, and you watch
and steer them from the Web Studio, the terminal Cockpit, or your phone.
''';

// The imports as one literal per line: the workspace's import check reads a line that starts with `import`.
const _mainDart =
    "import 'package:flutter/material.dart';\n"
    "import 'package:flutter_riverpod/flutter_riverpod.dart';\n"
    '\n'
    "import 'app.dart';\n"
    '''

/// The app starts here: Riverpod's scope around the router.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: SwarmBoxApp()));
}
''';

const _planMd = '''# The app's plan

## Round 3 · See files, previews and usage

- **M13** The native file viewer: Markdown, code, images, share.
- **M14** Previews: the dev servers, opened in the in-app browser.
- **M16** Usage, phone-first: today, this week, by agent.

Each screen reads what the box serves in m-v1 1.9.
''';

const _coverageHtml = '''<!doctype html>
<html><head><title>Coverage · shop-api</title></head>
<body><h1>Coverage 87%</h1><p>src/payments/retry.py 100%</p></body></html>
''';

// ---- The worktrees' hunks ----

const _retryHunks = '''@@ -1,20 +1,26 @@
 import asyncio
+import random
 from collections.abc import Awaitable, Callable

-DELAY = 1.0
-ATTEMPTS = 5
+BASE = 0.5
+CAP = 30.0
+ATTEMPTS = 8
+
+
+def backoff(attempt: int) -> float:
+    """Full jitter: a random wait up to the exponential step, capped."""
+    return random.uniform(0, min(CAP, BASE * 2**attempt))


 async def with_retries[T](call: Callable[[], Awaitable[T]]) -> T:
     for attempt in range(ATTEMPTS):
         try:
             return await call()
         except TimeoutError:
             if attempt == ATTEMPTS - 1:
                 raise
-            await asyncio.sleep(DELAY * (attempt + 1))
+            await asyncio.sleep(backoff(attempt))
     raise AssertionError("unreachable")
''';

const _testRetryHunks = '''@@ -0,0 +1,8 @@
+import pytest
+
+from payments.retry import CAP, backoff, with_retries
+
+
+def test_backoff_is_capped():
+    assert all(backoff(n) <= CAP for n in range(20))
+
''';

const _tokenHunks = '''@@ -3,4 +3,4 @@ from datetime import datetime, UTC

 def expired(expires_at: datetime, now: datetime | None = None) -> bool:
     now = now or datetime.now(UTC)
-    return expires_at < now
+    return expires_at <= now
''';

const _capHunks = '''@@ -1,6 +1,8 @@
 import asyncio
 from collections.abc import Awaitable, Callable

+from settings import PAYMENTS_BACKOFF_CAP
+
 DELAY = 1.0
-ATTEMPTS = 5
+ATTEMPTS = 6
''';

const _planHunks = '''@@ -1,5 +1,9 @@
 # The app's plan

+## Round 3 · See files, previews and usage
+
+- **M13** The native file viewer: Markdown, code, images, share.
+
 Each screen reads what the box serves in m-v1 1.9.
''';
