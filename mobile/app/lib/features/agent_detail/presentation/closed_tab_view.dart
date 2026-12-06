import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/layout/adaptive_scaffold.dart';
import '../../../router/routes.dart';
import '../../common/presentation/back_to_sysop.dart';
import '../../sysop/application/commands.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../../sysop/presentation/command_words.dart';
import '../application/closed_tab.dart';

/// The Lens of a tab the box no longer has: the app bar keeps its last known name and sprite, one sentence says when
/// it closed, its last summary stays dimmed, and the ways on are at the bottom, under the thumb: Wake when the box keeps
/// it parked, and Back to home.
class ClosedTabView extends ConsumerStatefulWidget {
  const ClosedTabView({super.key, required this.agentId});

  final String agentId;

  @override
  ConsumerState<ClosedTabView> createState() => _ClosedTabViewState();
}

class _ClosedTabViewState extends ConsumerState<ClosedTabView> {
  bool _waking = false;

  Future<void> _wake(String pinId) async {
    setState(() => _waking = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final agentId = await ref.read(sysopCommandsProvider).wakeParked(pinId);
      if (mounted) context.go(Routes.lens(agentId));
    } on CommandFailure catch (f) {
      if (!mounted) return;
      setState(() => _waking = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final tab = ref.watch(closedTabProvider(widget.agentId));
    final pinId = tab.parkedPinId;
    final title = tab.title ?? l10n.closedTabUnknown;
    final sprite = tab.sprite ?? 'shell';
    final closedAt = tab.closedAt?.toLocal();
    final time = closedAt == null
        ? null
        : DateFormat.Hm(Localizations.localeOf(context).toLanguageTag()).format(closedAt);
    final sentence = switch ((pinId != null, time)) {
      (true, final String t) => l10n.closedTabParkedAt(t),
      (false, final String t) => l10n.closedTabGoneAt(t),
      (true, null) => l10n.closedTabParkedEarlier,
      (false, null) => l10n.closedTabGoneEarlier,
    };
    final summary = tab.summary;

    return Scaffold(
      body: AdaptiveSafeArea(
        child: Column(
          key: const Key('lens-closed'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The app bar keeps the tab's identity: its sprite, dimmed, and its last name, "closed" under it.
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 16, 4),
                child: Row(
                  children: [
                    const BackToSysop(),
                    const SizedBox(width: 4),
                    SbSpriteWell(sprite: sprite, size: 32, spriteSize: 16, dimmed: true),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            key: const Key('lens-title'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SbTheme.mono(
                              fontSize: 15,
                              height: 20 / 15,
                              fontWeight: FontWeight.w700,
                              color: c.text,
                            ),
                          ),
                          Text(
                            l10n.closedTabState,
                            style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: c.textDim),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: SbSpriteWell(sprite: sprite, size: 72, spriteSize: 32, dimmed: true)),
                      const SizedBox(height: 20),
                      Text(
                        sentence,
                        key: const Key('lens-closed-line'),
                        textAlign: TextAlign.center,
                        style: SbTheme.sans(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w500, color: c.text),
                      ),
                      if (summary != null) ...[
                        const SizedBox(height: 24),
                        Opacity(
                          opacity: 0.6,
                          child: Container(
                            key: const Key('lens-closed-summary'),
                            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                            decoration: BoxDecoration(color: c.surfaceRaised, borderRadius: BorderRadius.circular(14)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.closedTabLastSummary, // a label: mono 10.5 · +0.1em
                                  style: SbTheme.mono(
                                    fontSize: 10.5,
                                    height: 14 / 10.5,
                                    color: c.textDim,
                                  ).copyWith(letterSpacing: 1.05),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  summary,
                                  style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (pinId != null) ...[
                    FilledButton(
                      key: const Key('lens-closed-wake'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: _waking ? null : () => _wake(pinId),
                      child: Text(l10n.closedTabWake),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (pinId != null)
                    OutlinedButton(
                      key: const Key('lens-closed-home'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: () => context.go(Routes.sysop),
                      child: Text(l10n.closedTabHome),
                    )
                  else
                    FilledButton(
                      key: const Key('lens-closed-home'),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: () => context.go(Routes.sysop),
                      child: Text(l10n.closedTabHome),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
