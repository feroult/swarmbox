import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../../router/routes.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../common/presentation/stale_banner.dart';
import '../application/usage_provider.dart';
import '../domain/usage.dart';
import 'usage_chart.dart';
import 'usage_format.dart';

/// Usage, phone-first: the period and the $/tokens switch in the head's bottom, one hero number (the spend of the
/// period, its change against the period before and its pace), a bar per day that a finger scrubs (the hero shows the
/// touched day while it is down), and a grouped list of drill-downs that push: By agent, By model, By worktree, Cache.
/// Pull to refresh reads it again.
class UsageScreen extends ConsumerStatefulWidget {
  const UsageScreen({super.key});

  @override
  ConsumerState<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends ConsumerState<UsageScreen> {
  int? _scrub;

  Future<void> _refresh() async {
    unawaited(HapticFeedback.mediumImpact());
    try {
      ref.invalidate(usageProvider);
      await ref.read(usageProvider.future);
    } on UsageProblem {
      // Shown by the screen.
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final report = ref.watch(usageProvider);
    final summary = report.value;
    return Scaffold(
      body: AdaptiveSafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ScreenHead(title: context.l10n.usageTitle, trailing: const _MeasureSwitch()),
            const StaleBanner(), // lost: these figures are the box's last word (M59)
            const _Capped(child: _Controls()),
            SizedBox(
              height: 2,
              child: report.isLoading && summary != null
                  ? LinearProgressIndicator(color: c.accent, backgroundColor: c.background, minHeight: 2)
                  : null,
            ),
            Expanded(
              // The first read, still on its way: the loading slot says when it is slow (M67).
              child: summary == null && !report.hasError
                  ? LoadingSlot(
                      onRetry: () => unawaited(_refresh()),
                      child: const Padding(
                        padding: EdgeInsets.only(top: 104),
                        child: Align(alignment: Alignment.topCenter, child: CircularProgressIndicator.adaptive()),
                      ),
                    )
                  : RefreshIndicator.adaptive(
                      onRefresh: _refresh,
                      color: c.accent,
                      child: _Capped(
                        child: ListView(
                          key: const Key('usage-list'),
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.only(top: 8, bottom: 32),
                          children: switch ((summary, report.error)) {
                            (final UsageSummary s, _) when !report.hasError || report.isLoading => _body(context, s),
                            (_, final Object e) => [_problemOf(context, e)],
                            _ => const [],
                          },
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context, UsageSummary s) {
    final l10n = context.l10n;
    final fmt = UsageFormat(context);
    final measure = ref.watch(usageMeasureProvider);
    final agentId = ref.watch(usageAgentFilterProvider);
    final agent = agentId == null ? null : s.agent(agentId);
    if (s.isEmpty) {
      return [
        _Notice(
          key: const Key('usage-empty'),
          icon: Icons.insights_rounded,
          title: l10n.usageEmptyTitle,
          body: l10n.usageEmptyBody,
        ),
      ];
    }
    final values = [for (final b in s.bars) b.value(measure, agent: agentId)];
    final scrub = _scrub != null && _scrub! < values.length ? _scrub : null;
    final total = agent == null
        ? (measure == UsageMeasure.cost ? s.cost : s.tokens.toDouble())
        : (measure == UsageMeasure.cost ? agent.cost : agent.tokens.toDouble());
    final topModel = s.models.isEmpty ? null : s.models.first;
    final topAgent = s.agents.isEmpty ? null : s.agents.first;
    return [
      _Hero(summary: s, measure: measure, total: total, filtered: agentId != null, scrub: scrub, values: values),
      if (agentId != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: _FilterChip(
              label: agent?.label ?? agentId,
              onClear: () => ref.read(usageAgentFilterProvider.notifier).set(null),
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: UsageChart(
          values: values,
          ticks: _ticks(fmt, s),
          topLabel: fmt.axis(UsageChart.niceTop(values.fold(0.0, (a, b) => a > b ? a : b)), measure),
          selected: scrub,
          summary: _spoken(fmt, s, values, total, measure),
          hint: l10n.usageChartHint,
          onScrub: (i) => setState(() => _scrub = i),
        ),
      ),
      SetHead(l10n.usageBreakdown),
      SetGroup(
        children: [
          SetRow(
            key: const Key('usage-by-agent'),
            label: l10n.usageByAgent,
            value: topAgent?.label,
            onTap: () => context.push(Routes.usageBreakdown(UsageBreakdownKind.agents.name)),
          ),
          SetRow(
            key: const Key('usage-by-model'),
            label: l10n.usageByModel,
            value: topModel?.model,
            onTap: () => context.push(Routes.usageBreakdown(UsageBreakdownKind.models.name)),
          ),
          SetRow(
            key: const Key('usage-by-worktree'),
            label: l10n.usageByWorktree,
            value: s.worktrees.isEmpty ? null : s.worktrees.first.name,
            onTap: () => context.push(Routes.usageBreakdown(UsageBreakdownKind.worktrees.name)),
          ),
          SetRow(
            key: const Key('usage-cache'),
            label: l10n.usageCache,
            value: s.cache.hit == null ? null : l10n.usageCacheHit(fmt.percent(s.cache.hit!)),
            onTap: () => context.push(Routes.usageBreakdown(UsageBreakdownKind.cache.name)),
          ),
        ],
      ),
      UsageNote(l10n.usagePricesAsOf(fmt.date(s.pricesAsOf))),
      if (s.truncated) UsageNote(l10n.usageTruncated),
    ];
  }

  /// Ticks under the first, the middle and the last bar.
  static Map<int, String> _ticks(UsageFormat fmt, UsageSummary s) {
    final n = s.bars.length;
    if (n == 0) return const {};
    return {
      for (final i in {0, if (n > 4) n ~/ 2, n - 1}) i: fmt.tick(s.bars[i].start, s.barSize),
    };
  }

  /// "Last 7 days, $12.40. Highest Tue, Nov 24, $3.10."
  static String _spoken(UsageFormat fmt, UsageSummary s, List<double> values, double total, UsageMeasure measure) {
    var peak = 0;
    for (var i = 1; i < values.length; i++) {
      if (values[i] > values[peak]) peak = i;
    }
    return fmt.l10n.usageChartSummary(
      fmt.rangeLong(s.range),
      fmt.value(total, measure),
      values.isEmpty ? '' : fmt.bar(s.bars[peak].start, s.barSize),
      values.isEmpty ? fmt.value(0, measure) : fmt.value(values[peak], measure),
    );
  }

  Widget _problemOf(BuildContext context, Object e) {
    final l10n = context.l10n;
    final kind = e is UsageProblem ? e.kind : UsageProblemKind.failed;
    return switch (kind) {
      UsageProblemKind.unsupported => _Notice(
        key: const Key('usage-unsupported'),
        icon: Icons.update_rounded,
        title: l10n.usageUnsupportedTitle,
        body: l10n.usageUnsupportedBody,
      ),
      UsageProblemKind.unavailable => _Notice(
        key: const Key('usage-unavailable'),
        icon: Icons.receipt_long_rounded,
        title: l10n.usageUnavailableTitle,
        body: l10n.usageUnavailableBody,
      ),
      UsageProblemKind.failed => _Notice(
        key: const Key('usage-failed'),
        icon: Icons.cloud_off_rounded,
        title: l10n.usageFailedTitle,
        body: l10n.usageFailedBody,
        action: (l10n.usageRetry, _refresh),
      ),
    };
  }
}

/// What a drill-down lists.
enum UsageBreakdownKind { agents, models, worktrees, cache }

/// The head's bottom: the period (24 h · 7 d · 30 d · All), the width of the screen.
class _Controls extends ConsumerWidget {
  const _Controls();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = UsageFormat(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SbSegmented<UsageRange>(
        key: const Key('usage-range'),
        options: [for (final r in UsageRange.values) (r, fmt.rangeShort(r))],
        selected: ref.watch(usageRangeProvider),
        onHaptic: ref.read(hapticsProvider).play,
        onChanged: (r) => ref.read(usageRangeProvider.notifier).set(r),
      ),
    );
  }
}

/// The head's right: $ or tokens.
class _MeasureSwitch extends ConsumerWidget {
  const _MeasureSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: SizedBox(
        width: 164,
        child: SbSegmented<UsageMeasure>(
          key: const Key('usage-measure'),
          options: [(UsageMeasure.cost, l10n.usageMeasureCost), (UsageMeasure.tokens, l10n.usageMeasureTokens)],
          selected: ref.watch(usageMeasureProvider),
          onHaptic: ref.read(hapticsProvider).play,
          onChanged: (m) => ref.read(usageMeasureProvider.notifier).set(m),
        ),
      ),
    );
  }
}

/// The one number: the period's total (or an agent's), its change and its pace; the touched bar while a finger is down.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.summary,
    required this.measure,
    required this.total,
    required this.filtered,
    required this.scrub,
    required this.values,
  });

  final UsageSummary summary;
  final UsageMeasure measure;
  final double total;
  final bool filtered;
  final int? scrub;
  final List<double> values;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final fmt = UsageFormat(context);
    final s = summary;
    final String number;
    final String? first;
    IconData? icon;
    final String second;
    if (scrub != null) {
      final v = values[scrub!];
      number = fmt.figure(v, measure);
      first = fmt.bar(s.bars[scrub!].start, s.barSize);
      second = l10n.usageShareOfRange(fmt.percent(total == 0 ? 0 : v / total));
    } else {
      number = fmt.figure(total, measure);
      final previous = measure == UsageMeasure.cost ? s.previousCost : s.previousTokens?.toDouble();
      if (filtered || previous == null || previous == 0 || s.range == UsageRange.all) {
        first = fmt.rangeLong(s.range);
      } else {
        final change = (total - previous) / previous;
        final pct = fmt.percent(change.abs());
        if (pct == fmt.percent(0)) {
          first = l10n.usageChangeSame(s.range.name);
          icon = Icons.trending_flat_rounded;
        } else if (change > 0) {
          first = l10n.usageChangeUp(pct, s.range.name);
          icon = Icons.trending_up_rounded;
        } else {
          first = l10n.usageChangeDown(pct, s.range.name);
          icon = Icons.trending_down_rounded;
        }
      }
      final perDay = total / s.days;
      second = s.range == UsageRange.day || s.range == UsageRange.week
          ? l10n.usagePaceMonth(fmt.value(perDay * 30, measure))
          : l10n.usagePaceDay(fmt.value(perDay, measure));
    }
    return Semantics(
      container: true,
      liveRegion: scrub != null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          key: const Key('usage-hero'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    number, // the hero figure: sans 48 · 700, proportional figures
                    key: const Key('usage-hero-number'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SbTheme.sans(fontSize: 48, height: 56 / 48, fontWeight: FontWeight.w700, color: c.text),
                  ),
                ),
                if (measure == UsageMeasure.tokens) ...[
                  const SizedBox(width: 8),
                  Text(
                    l10n.usageMeasureTokens.toLowerCase(),
                    style: SbTheme.sans(fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w600, color: c.textMuted),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 18, color: c.textMuted), const SizedBox(width: 6)],
                Expanded(
                  child: Text(
                    first,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.textMuted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              second,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SbTheme.mono(fontSize: 12, height: 16 / 12, color: c.textDim),
            ),
          ],
        ),
      ),
    );
  }
}

/// The agent the chart shows only; a tap shows every agent again.
class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.onClear});

  final String label;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      button: true,
      label: label,
      hint: context.l10n.usageShowAll,
      excludeSemantics: true,
      child: Material(
        color: c.accentBg,
        shape: const StadiumBorder(),
        child: InkWell(
          key: const Key('usage-filter'),
          customBorder: const StadiumBorder(),
          onTap: () {
            HapticFeedback.selectionClick();
            onClear();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: SbTheme.sans(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: c.text),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An empty or failed Usage: an icon, a title, a line, and maybe a button.
class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.icon, required this.title, required this.body, this.action});

  final IconData icon;
  final String title;
  final String body;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 72, 32, 0),
      child: Column(
        children: [
          Icon(icon, size: 40, color: c.textDim),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: SbTheme.sans(fontSize: 14, height: 21 / 14, color: c.textMuted),
          ),
          if (action != null) ...[
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('usage-retry'),
              style: FilledButton.styleFrom(
                backgroundColor: c.accentStrong,
                foregroundColor: c.onAccentStrong,
                minimumSize: const Size(0, 48),
              ),
              onPressed: action!.$2,
              child: Text(action!.$1),
            ),
          ],
        ],
      ),
    );
  }
}

/// A foot note under a group: mono 11, dim.
class UsageNote extends StatelessWidget {
  const UsageNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(30, 10, 30, 0),
    child: Text(
      text,
      style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: SbColors.of(context).textDim),
    ),
  );
}

/// The list at a readable width on a tablet, centred.
class _Capped extends StatelessWidget {
  const _Capped({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: child),
  );
}
