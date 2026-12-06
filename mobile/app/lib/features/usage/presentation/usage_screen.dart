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
import '../../common/presentation/back_to_sysop.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../common/presentation/stale_banner.dart';
import '../application/usage_provider.dart';
import '../domain/usage.dart';
import 'usage_chart.dart';
import 'usage_format.dart';

/// Usage, phone-first: a large title with the period under it, one hero number (the spend of the period, its change
/// against the period before and its pace) whose unit is the "$ · Tokens" toggle beside it, a bar per
/// day that a finger scrubs (the hero shows the touched day while it is down; today's bar, still counting, is hatched
/// and reads "today so far"), and a grouped list of drill-downs that push: By agent, By model, By worktree, Cache.
/// Pull to refresh reads it again.
class UsageScreen extends ConsumerStatefulWidget {
  const UsageScreen({super.key});

  @override
  ConsumerState<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends ConsumerState<UsageScreen> {
  int? _scrub;

  Future<void> _refresh() async {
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
    // The gate first (M70): while the box's meta is on its way, the shape of Usage; "not reported" only when it says so.
    final served = ref.watch(usageServedProvider);
    final report = ref.watch(usageProvider);
    final summary = served.isPresent ? report.value : null;
    return Scaffold(
      body: AdaptiveSafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(alignment: Alignment.centerLeft, child: BackToSysop()),
            _Capped(child: _LargeTitle(context.l10n.usageTitle)),
            const StaleBanner(), // lost: these figures are the box's last word (M59)
            // A box where nothing ran yet has no period to choose.
            if (served.isPresent && (summary?.ever ?? true)) const _Capped(child: _Controls()),
            SizedBox(
              height: 2,
              child: report.isLoading && summary != null
                  ? LinearProgressIndicator(color: c.accent, backgroundColor: c.background, minHeight: 2)
                  : null,
            ),
            Expanded(
              // The first read, still on its way: the loading slot says when it is slow (M67).
              child: served.isUnknown || (summary == null && !report.hasError && !served.isAbsent)
                  ? LoadingSlot(
                      key: const Key('usage-loading'),
                      onRetry: served.isUnknown ? null : () => unawaited(_refresh()),
                      child: const _Capped(child: _UsageSkeleton()),
                    )
                  : RefreshSlot(
                      onRefresh: _refresh,
                      child: _Capped(
                        child: ListView(
                          key: const Key('usage-list'),
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.only(top: 8, bottom: 32),
                          children: [
                            ...switch ((summary, report.error)) {
                              _ when served.isAbsent => [
                                _problemOf(context, const UsageProblem(UsageProblemKind.unsupported)),
                              ],
                              (final UsageSummary s, _) when !report.hasError || report.isLoading => _body(context, s),
                              (_, final Object e) => [_problemOf(context, e)],
                              _ => const <Widget>[],
                            },
                            const RefreshStamp(),
                          ],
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
          key: Key(s.ever ? 'usage-empty' : 'usage-never'),
          illustration: const _EmptyChart(),
          title: s.ever ? l10n.usageEmptyTitle : l10n.usageNeverTitle,
          body: s.ever ? l10n.usageEmptyBody : l10n.usageNeverBody,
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
    final partial = s.bars.isNotEmpty && s.bars.last.partial ? s.bars.length - 1 : null;
    final topLabel = fmt.axis(UsageChart.niceTop(values.fold(0.0, (a, b) => a > b ? a : b)), measure);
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
          topLabel: topLabel,
          scale: l10n.usageChartScale(topLabel),
          partial: partial,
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

  /// Ticks under the first, the middle and the last bar; the bar still counting is `Today` (`Now`, `This week`).
  static Map<int, String> _ticks(UsageFormat fmt, UsageSummary s) {
    final n = s.bars.length;
    if (n == 0) return const {};
    return {
      for (final i in {0, if (n > 4) n ~/ 2, n - 1})
        i: s.bars[i].partial ? fmt.l10n.usageTickNow(s.barSize.name) : fmt.tick(s.bars[i].start, s.barSize),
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
        illustration: const _NoticeIcon(Icons.update_rounded),
        title: l10n.usageUnsupportedTitle,
        body: l10n.usageUnsupportedBody,
      ),
      UsageProblemKind.unavailable => _Notice(
        key: const Key('usage-unavailable'),
        illustration: const _NoticeIcon(Icons.receipt_long_rounded),
        title: l10n.usageUnavailableTitle,
        body: l10n.usageUnavailableBody,
      ),
      UsageProblemKind.failed => _Notice(
        key: const Key('usage-failed'),
        illustration: const _NoticeIcon(Icons.cloud_off_rounded),
        title: l10n.usageFailedTitle,
        body: l10n.usageFailedBody,
        action: (l10n.usageRetry, _refresh),
      ),
    };
  }
}

/// Usage before its first figures (M70): the hero's number and line, the bars, and the drill-down rows, in quiet
/// blocks where they will be.
class _UsageSkeleton extends StatelessWidget {
  const _UsageSkeleton();

  static const _bars = [0.35, 0.6, 0.45, 0.8, 0.5, 0.7, 0.3];

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      children: [
        const Align(alignment: Alignment.centerLeft, child: SbSkeleton(width: 150, height: 34, radius: 8)),
        const SizedBox(height: 10),
        const Align(alignment: Alignment.centerLeft, child: SbSkeleton(width: 200, height: 11)),
        const SizedBox(height: 24),
        SizedBox(
          height: 150,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, h) in _bars.indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: SbSkeleton(height: 150 * h, radius: 4)),
              ],
            ],
          ),
        ),
        const SizedBox(height: 28),
        Container(
          decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              for (final w in const [90.0, 110.0, 120.0, 70.0])
                SizedBox(
                  height: 48,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SbSkeleton(width: w, height: 11),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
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

/// The screen's name, large, under Back (as the system's large titles): sans 28/34 · 700.
class _LargeTitle extends StatelessWidget {
  const _LargeTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.centerLeft,
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: Semantics(
      header: true,
      child: Text(
        text,
        key: const Key('usage-title'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: SbTheme.sans(
          fontSize: 28,
          height: 34 / 28,
          fontWeight: FontWeight.w700,
          color: SbColors.of(context).text,
        ),
      ),
    ),
  );
}

/// The one number: the period's total (or an agent's), its change and its pace; the touched bar while a finger is down.
/// Its unit is the "$ · Tokens" toggle beside it: a tap on the other segment counts in it, with a selection haptic.
class _Hero extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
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
      final bar = s.bars[scrub!];
      first = bar.partial ? l10n.usageSoFar(s.barSize.name) : fmt.bar(bar.start, s.barSize);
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
            // The number and, beside it, the unit toggle ("$ · Tokens", a small labelled segmented control, not a bare
            // swap glyph; mobile plan §2 flaw 52). Its chosen segment names a token count's unit on screen; a screen
            // reader hears it with the number.
            Row(
              children: [
                // A figure wider than its room (`US$ 1.562` beside the toggle on a phone) shrinks to fit, never
                // ends in an ellipsis: the number is the screen's point. Its row keeps the full height, so the lines
                // under it do not jump while a finger scrubs from a short figure to a long one.
                Expanded(
                  child: SizedBox(
                    height: 56 * MediaQuery.textScalerOf(context).scale(1),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        number, // the hero figure: sans 48 · 700, proportional figures
                        key: const Key('usage-hero-number'),
                        semanticsLabel: measure == UsageMeasure.tokens
                            ? '$number ${l10n.usageMeasureTokens.toLowerCase()}'
                            : null,
                        maxLines: 1,
                        style: SbTheme.sans(fontSize: 48, height: 56 / 48, fontWeight: FontWeight.w700, color: c.text),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                _UnitToggle(measure: measure),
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

/// The hero's unit: "$ · Tokens", two segments on a quiet track, the chosen one raised. Each segment is a 48 px target
/// and a selected button for a screen reader, inside a group named "Unit"; a change ticks as a selection haptic.
class _UnitToggle extends ConsumerWidget {
  const _UnitToggle({required this.measure});

  final UsageMeasure measure;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Semantics(
      key: const Key('usage-measure'),
      container: true,
      explicitChildNodes: true,
      label: l10n.usageUnitLabel,
      child: SizedBox(
        width: 160,
        child: SbSegmented<UsageMeasure>(
          options: [(UsageMeasure.cost, l10n.usageUnitDollars), (UsageMeasure.tokens, l10n.usageMeasureTokens)],
          selected: measure,
          onHaptic: ref.read(hapticsProvider).play,
          onChanged: (m) => ref.read(usageMeasureProvider.notifier).set(m),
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
      onTap: () {
        HapticFeedback.selectionClick();
        onClear();
      },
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
  const _Notice({super.key, required this.illustration, required this.title, required this.body, this.action});

  final Widget illustration;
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
          illustration,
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

/// A notice's icon: 40, dim.
class _NoticeIcon extends StatelessWidget {
  const _NoticeIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Icon(icon, size: 40, color: SbColors.of(context).textDim);
}

/// The empty usage's picture: a chart with nothing in it yet, a few ghost bars over a baseline.
class _EmptyChart extends StatelessWidget {
  const _EmptyChart();

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: 160,
        height: 72,
        child: CustomPaint(
          painter: _EmptyChartPainter(bar: c.separatorStrong, baseline: c.textDim),
        ),
      ),
    );
  }
}

class _EmptyChartPainter extends CustomPainter {
  _EmptyChartPainter({required this.bar, required this.baseline});

  final Color bar, baseline;

  static const _heights = [0.35, 0.6, 0.45, 0.85, 0.55, 0.7];

  @override
  void paint(Canvas canvas, Size size) {
    final n = _heights.length;
    final slot = size.width / n;
    final bottom = size.height - 1;
    for (var i = 0; i < n; i++) {
      final h = _heights[i] * bottom;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(i * slot + 3, bottom - h, slot - 6, h),
          topLeft: const Radius.circular(5),
          topRight: const Radius.circular(5),
        ),
        Paint()..color = bar,
      );
    }
    canvas.drawLine(
      Offset(0, bottom + 0.5),
      Offset(size.width, bottom + 0.5),
      Paint()
        ..color = baseline
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_EmptyChartPainter old) => old.bar != bar || old.baseline != baseline;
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
