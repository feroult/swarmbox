/// Usage as its screens show it (`GET /m/v1/usage`, 1.9): what the agents spent in a range, in US dollars at list
/// prices and in tokens, a bar per hour or day, and the drill-downs (by agent, model, worktree; the cache).
library;

/// The span the screen shows: the segmented control at its top.
enum UsageRange { day, week, month, all }

/// What the hero and the bars count: the $/tokens switch.
enum UsageMeasure { cost, tokens }

/// What one bar covers.
enum UsageBarSize { hour, day, week }

/// What a range's report says.
class UsageSummary {
  const UsageSummary({
    required this.range,
    required this.cost,
    required this.tokens,
    required this.previousCost,
    required this.previousTokens,
    required this.days,
    required this.barSize,
    required this.bars,
    required this.agents,
    required this.models,
    required this.worktrees,
    required this.cache,
    required this.pricesAsOf,
    required this.truncated,
    this.ever = true,
  });

  final UsageRange range;
  final double cost;
  final int tokens;

  /// The span of the same length just before; null for All.
  final double? previousCost;
  final int? previousTokens;

  /// How many days the range covers (All: since the ledger's first record), for the pace; at least 1/24.
  final double days;
  final UsageBarSize barSize;

  /// Every bucket of the range, oldest first, the empty ones as zero bars.
  final List<UsageBar> bars;
  final List<UsageAgentLine> agents;
  final List<UsageModelLine> models;
  final List<UsageWorktreeLine> worktrees;
  final UsageCache cache;

  /// The date of the list prices (`2026-11-15`).
  final String pricesAsOf;

  /// The box cut a list or the series; the totals still count everything.
  final bool truncated;

  /// Whether the box ever recorded usage (its ledger has a first record): an empty range then means a quiet one, and
  /// none means nothing has run yet.
  final bool ever;

  bool get isEmpty => cost == 0 && tokens == 0;

  /// The agent with [id], or null.
  UsageAgentLine? agent(String id) {
    for (final a in agents) {
      if (a.id == id) return a;
    }
    return null;
  }
}

/// One bucket: its start (local time) and what each agent spent in it.
class UsageBar {
  const UsageBar({
    required this.start,
    required this.cost,
    required this.tokens,
    this.byAgent = const {},
    this.partial = false,
  });

  final DateTime start;

  /// The bucket the box's clock is in (today, this hour): what it counts so far, not a whole bar.
  final bool partial;
  final double cost;
  final int tokens;

  /// By agent id: (cost, tokens).
  final Map<String, (double, int)> byAgent;

  /// What the bar counts in [measure], of all agents or only of [agent].
  double value(UsageMeasure measure, {String? agent}) {
    if (agent != null) {
      final share = byAgent[agent];
      if (share == null) return 0;
      return measure == UsageMeasure.cost ? share.$1 : share.$2.toDouble();
    }
    return measure == UsageMeasure.cost ? cost : tokens.toDouble();
  }
}

class UsageAgentLine {
  const UsageAgentLine({
    required this.id,
    required this.label,
    required this.cost,
    required this.tokens,
    required this.sessions,
    required this.messages,
    this.cacheHit,
  });

  /// The box's agent id (`claude`).
  final String id;

  /// Its name (`Claude Code`).
  final String label;
  final double cost;
  final int tokens;
  final int sessions;
  final int messages;
  final double? cacheHit;
}

class UsageModelLine {
  const UsageModelLine({
    required this.model,
    required this.cost,
    required this.tokens,
    required this.messages,
    this.cacheHit,
    this.priced = true,
  });

  final String model;
  final double cost;
  final int tokens;
  final int messages;
  final double? cacheHit;

  /// Whether the box has a list price for it (an unpriced model's tokens are in no cost).
  final bool priced;
}

class UsageWorktreeLine {
  const UsageWorktreeLine({
    required this.name,
    required this.path,
    required this.agent,
    required this.cost,
    required this.tokens,
    required this.sessions,
    this.branch,
  });

  /// Its short name (`shop-api · retry-jitter`).
  final String name;

  /// With the home as `~`.
  final String path;
  final String? branch;

  /// The agent's name that worked there.
  final String agent;
  final double cost;
  final int tokens;
  final int sessions;
}

/// What the prompt cache did in the range.
class UsageCache {
  const UsageCache({
    required this.hit,
    required this.saved,
    required this.readTokens,
    required this.writeTokens,
    required this.inputTokens,
    required this.readCost,
    required this.writeCost,
  });

  /// Cache reads over the prompt, 0 to 1; null with no prompt.
  final double? hit;

  /// What the cache saved against the input price, in dollars.
  final double saved;
  final int readTokens;
  final int writeTokens;
  final int inputTokens;
  final double readCost;
  final double writeCost;
}

/// Why there is no report.
enum UsageProblemKind {
  /// The box predates usage (m-v1 before 1.9) or the link has none (the Studio bridge).
  unsupported,

  /// The box has no ledger to read (`503 unavailable`).
  unavailable,

  /// It could not be reached or answered something else.
  failed,
}

class UsageProblem implements Exception {
  const UsageProblem(this.kind, [this.detail]);

  final UsageProblemKind kind;
  final String? detail;

  @override
  String toString() => 'UsageProblem(${kind.name}${detail == null ? '' : ': $detail'})';
}
