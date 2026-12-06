import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../../core/connection/box_link.dart';
import '../../../core/connection/known.dart';
import '../domain/usage.dart';

/// The range Usage shows: 7 days until the person picks another; kept while the app runs, so the drill-downs follow.
final usageRangeProvider = NotifierProvider<UsageRangeChoice, UsageRange>(UsageRangeChoice.new);

class UsageRangeChoice extends Notifier<UsageRange> {
  @override
  UsageRange build() => UsageRange.week;

  void set(UsageRange range) => state = range;
}

/// Dollars or tokens.
final usageMeasureProvider = NotifierProvider<UsageMeasureChoice, UsageMeasure>(UsageMeasureChoice.new);

class UsageMeasureChoice extends Notifier<UsageMeasure> {
  @override
  UsageMeasure build() => UsageMeasure.cost;

  void set(UsageMeasure measure) => state = measure;
}

/// The agent the chart and the hero are narrowed to (a tap in By agent), or null for all of them.
final usageAgentFilterProvider = NotifierProvider<UsageAgentFilter, String?>(UsageAgentFilter.new);

class UsageAgentFilter extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? agent) => state = agent;
}

/// The report of the chosen range, read from the box; a new range keeps the last report on screen while it loads.
/// Fails with a [UsageProblem]; never retried by itself (pull to refresh tries again). While the box's meta is not known
/// it waits (still loading), so a capability not known yet is never read as not reported (M70).
final usageProvider = FutureProvider.autoDispose<UsageSummary>((ref) async {
  final range = ref.watch(usageRangeProvider);
  final served = ref.watch(usageServedProvider);
  if (served.isUnknown) return Completer<UsageSummary>().future;
  final link = ref.watch(boxLinkProvider);
  if (served.isAbsent || link == null) throw const UsageProblem(UsageProblemKind.unsupported);
  try {
    return usageSummaryOf(await link.usage(period: _periodOf(range)), range);
  } on LinkRefusal catch (e) {
    throw UsageProblem(switch (e.code) {
      'unsupported' => UsageProblemKind.unsupported,
      'unavailable' => UsageProblemKind.unavailable,
      _ => UsageProblemKind.failed,
    }, e.message);
  }
}, retry: (_, _) => null);

UsagePeriod _periodOf(UsageRange range) => switch (range) {
  UsageRange.day => UsagePeriod.day,
  UsageRange.week => UsagePeriod.week,
  UsageRange.month => UsagePeriod.month,
  UsageRange.all => UsagePeriod.all,
};

/// [report] as the screens show it: the series with every empty bucket of the range filled in as a zero bar (the box
/// leaves them out), in local time.
UsageSummary usageSummaryOf(UsageReport report, UsageRange range) {
  final size = switch (report.bucket) {
    UsageBucket.hour => UsageBarSize.hour,
    UsageBucket.week => UsageBarSize.week,
    _ => UsageBarSize.day,
  };
  final step = switch (size) {
    UsageBarSize.hour => const Duration(hours: 1),
    UsageBarSize.day => const Duration(days: 1),
    UsageBarSize.week => const Duration(days: 7),
  };
  final now = report.serverTime.toUtc();
  final start = (report.since ?? report.firstRecord)?.toUtc();
  final points = {for (final p in report.series) p.start.toUtc(): p};
  final bars = <UsageBar>[];
  if (points.isNotEmpty) {
    // The box's buckets keep their alignment (its midnight, its hour): step from one of them back to the range's start.
    var t = points.keys.reduce((a, b) => a.isBefore(b) ? a : b);
    if (start != null) {
      while (t.isAfter(start)) {
        t = t.subtract(step);
      }
    }
    final last = points.keys.reduce((a, b) => a.isAfter(b) ? a : b);
    while (!t.isAfter(now) || !t.isAfter(last)) {
      final p = points[t];
      bars.add(
        UsageBar(
          start: t.toLocal(),
          cost: p?.cost ?? 0,
          tokens: p?.totalTokens ?? 0,
          byAgent: {for (final a in p?.agents ?? const <UsageAgentShare>[]) a.agent: (a.cost, a.totalTokens)},
          partial: !t.isAfter(now) && t.add(step).isAfter(now),
        ),
      );
      t = t.add(step);
    }
  }
  final span = start == null ? Duration.zero : now.difference(start);
  final total = report.total;
  return UsageSummary(
    range: range,
    cost: total.cost,
    tokens: total.totalTokens,
    previousCost: report.previous?.cost,
    previousTokens: report.previous?.totalTokens,
    days: span.inMinutes < 60 ? 1 / 24 : span.inMinutes / (24 * 60),
    barSize: size,
    bars: bars,
    agents: [
      for (final a in report.agents)
        UsageAgentLine(
          id: a.agent,
          label: a.label,
          cost: a.cost,
          tokens: a.totalTokens,
          sessions: a.sessions,
          messages: a.messages,
          cacheHit: a.cacheHit,
        ),
    ],
    models: [
      for (final m in report.models)
        UsageModelLine(
          model: m.model,
          cost: m.cost,
          tokens: m.totalTokens,
          messages: m.messages,
          cacheHit: m.cacheHit,
          priced: m.price != null,
        ),
    ],
    worktrees: [
      for (final w in report.worktrees)
        UsageWorktreeLine(
          name: w.worktree,
          path: w.path,
          branch: w.branch,
          agent: _labelOf(report, w.agent),
          cost: w.cost,
          tokens: w.totalTokens,
          sessions: w.sessions,
        ),
    ],
    cache: UsageCache(
      hit: total.cacheHit,
      saved: total.cacheSaved,
      readTokens: total.tokens.cacheRead,
      writeTokens: total.tokens.cacheWrite,
      inputTokens: total.tokens.input,
      readCost: total.costKinds.cacheRead,
      writeCost: total.costKinds.cacheWrite,
    ),
    pricesAsOf: report.pricesAsOf,
    truncated: report.truncated,
    ever: report.firstRecord != null || report.series.isNotEmpty,
  );
}

String _labelOf(UsageReport report, String agent) {
  for (final a in report.agents) {
    if (a.agent == agent) return a.label;
  }
  return agent;
}

/// Whether the linked box reports usage (m-v1 1.9 `usage`), as the app knows it: unknown until the box's meta arrives,
/// absent when it says it does not (only then is "not reported" true).
final usageServedProvider = Provider<Known<String>>((ref) => ref.watch(boxCapabilityProvider(BoxCapability.usage)));
