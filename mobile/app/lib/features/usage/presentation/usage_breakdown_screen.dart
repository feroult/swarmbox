import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../application/usage_provider.dart';
import '../domain/usage.dart';
import 'usage_format.dart';
import 'usage_screen.dart';

/// A drill-down of Usage, pushed from its list: a ranked list with a proportional bar under each row, in the period
/// and the measure Usage shows. In By agent a tap narrows Usage's chart to that agent and returns to it; Cache shows
/// the cache's hit, what it saved, its tokens, and the hit of each model.
class UsageBreakdownScreen extends ConsumerWidget {
  const UsageBreakdownScreen({super.key, required this.kind});

  final UsageBreakdownKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fmt = UsageFormat(context);
    final range = ref.watch(usageRangeProvider);
    final summary = ref.watch(usageProvider).value;
    final title = switch (kind) {
      UsageBreakdownKind.agents => l10n.usageByAgent,
      UsageBreakdownKind.models => l10n.usageByModel,
      UsageBreakdownKind.worktrees => l10n.usageByWorktree,
      UsageBreakdownKind.cache => l10n.usageCache,
    };
    return ScreenFrame(
      title: title,
      after: [TextSpan(text: fmt.rangeLong(range))],
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: summary == null
              ? const Center(child: CircularProgressIndicator.adaptive())
              : ListView(
                  key: Key('usage-${kind.name}'),
                  padding: const EdgeInsets.only(top: 8, bottom: 32),
                  children: switch (kind) {
                    UsageBreakdownKind.cache => _cache(context, summary),
                    _ => _ranked(context, ref, summary),
                  },
                ),
        ),
      ),
    );
  }

  List<Widget> _ranked(BuildContext context, WidgetRef ref, UsageSummary s) {
    final l10n = context.l10n;
    final fmt = UsageFormat(context);
    final measure = ref.watch(usageMeasureProvider);
    final filter = ref.watch(usageAgentFilterProvider);
    double v(double cost, int tokens) => measure == UsageMeasure.cost ? cost : tokens.toDouble();
    final List<_Entry> rows = switch (kind) {
      UsageBreakdownKind.agents => [
        for (final a in s.agents)
          (
            key: Key('usage-agent-${a.id}'),
            label: a.label,
            mono: false,
            detail: '${l10n.usageSessions(a.sessions)} · ${l10n.usageMessages(a.messages)}',
            value: v(a.cost, a.tokens),
            selected: a.id == filter,
            onTap: () {
              HapticFeedback.selectionClick();
              ref.read(usageAgentFilterProvider.notifier).set(a.id == filter ? null : a.id);
              context.pop();
            },
          ),
      ],
      UsageBreakdownKind.models => [
        for (final m in s.models)
          (
            key: null,
            label: m.model,
            mono: true,
            detail: [
              l10n.usageMessages(m.messages),
              if (m.cacheHit != null) l10n.usageCacheHit(fmt.percent(m.cacheHit!)),
              if (!m.priced) l10n.usageNoPrice,
            ].join(' · '),
            value: v(m.cost, m.tokens),
            selected: false,
            onTap: null,
          ),
      ],
      _ => [
        for (final w in s.worktrees)
          (
            key: null,
            label: w.name,
            mono: false,
            detail: [w.agent, ?w.branch, l10n.usageSessions(w.sessions)].join(' · '),
            value: v(w.cost, w.tokens),
            selected: false,
            onTap: null,
          ),
      ],
    };
    final max = rows.fold(0.0, (m, r) => r.value > m ? r.value : m);
    return [
      SetGroup(
        children: [
          for (final r in rows)
            _Line(
              key: r.key,
              label: r.label,
              mono: r.mono,
              detail: r.detail,
              share: max <= 0 ? 0 : r.value / max,
              shown: fmt.value(r.value, measure),
              selected: r.selected,
              onTap: r.onTap,
            ),
        ],
      ),
      if (kind == UsageBreakdownKind.agents) UsageNote(l10n.usageByAgentHint),
      if (kind == UsageBreakdownKind.worktrees) UsageNote(l10n.usageByWorktreeNote),
      if (s.truncated) UsageNote(l10n.usageTruncated),
    ];
  }

  List<Widget> _cache(BuildContext context, UsageSummary s) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final fmt = UsageFormat(context);
    final cache = s.cache;
    final models = [
      for (final m in s.models)
        if (m.cacheHit != null) m,
    ]..sort((a, b) => b.cacheHit!.compareTo(a.cacheHit!));
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              cache.hit == null ? '–' : fmt.percent(cache.hit!), // the hero figure: sans 48 · 700
              key: const Key('usage-cache-hit'),
              style: SbTheme.sans(fontSize: 48, height: 56 / 48, fontWeight: FontWeight.w700, color: c.text),
            ),
            Text(
              l10n.usageCacheHitRate,
              style: SbTheme.sans(fontSize: 14, height: 20 / 14, color: c.textMuted),
            ),
            const SizedBox(height: 2),
            Text(
              l10n.usageCacheSaved(fmt.money(cache.saved)),
              style: SbTheme.mono(fontSize: 12, height: 16 / 12, color: c.textDim),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      SetGroup(
        children: [
          SetRow(label: l10n.usageCacheReads, value: '${fmt.tokens(cache.readTokens)} · ${fmt.money(cache.readCost)}'),
          SetRow(
            label: l10n.usageCacheWrites,
            value: '${fmt.tokens(cache.writeTokens)} · ${fmt.money(cache.writeCost)}',
          ),
          SetRow(label: l10n.usageCacheInput, value: fmt.tokens(cache.inputTokens)),
        ],
      ),
      if (models.isNotEmpty) ...[
        SetHead(l10n.usageCacheByModel),
        SetGroup(
          children: [
            for (final m in models)
              _Line(label: m.model, mono: true, share: m.cacheHit!, shown: fmt.percent(m.cacheHit!)),
          ],
        ),
      ],
      UsageNote(l10n.usageCacheDefinition),
    ];
  }
}

/// A row of a ranked list, before it is drawn against the largest.
typedef _Entry = ({
  Key? key,
  String label,
  bool mono,
  String? detail,
  double value,
  bool selected,
  VoidCallback? onTap,
});

/// A ranked row: the name, a second line, the value on the right, and a bar under it as long as its [share] (of the
/// first row, or of 100%).
class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.label,
    required this.share,
    required this.shown,
    this.detail,
    this.mono = false,
    this.selected = false,
    this.onTap,
  });

  final String label;
  final double share;
  final String shown;
  final String? detail;
  final bool mono;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final share = this.share.clamp(0.0, 1.0);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mono
                        ? SbTheme.mono(fontSize: 13.5, height: 20 / 13.5, color: c.text)
                        : SbTheme.sans(fontSize: 15, height: 20 / 15, color: c.text),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  shown,
                  style: SbTheme.mono(fontSize: 13, height: 20 / 13, fontWeight: FontWeight.w600, color: c.text),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 8),
                  selected ? Icon(Icons.check_rounded, size: 20, color: c.accent) : const SizedBox(width: 20),
                ],
              ],
            ),
            if (detail != null && detail!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  detail!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                ),
              ),
            const SizedBox(height: 8),
            // The proportional bar: a quiet track, the share in the accent, rounded.
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 4,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: c.quiet),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: share,
                      child: ColoredBox(color: c.accent),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final labelled = '$label, $shown${detail == null || detail!.isEmpty ? '' : ', $detail'}';
    if (onTap == null) return Semantics(container: true, label: labelled, excludeSemantics: true, child: row);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: labelled,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}
