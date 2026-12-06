import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

/// The Lens of a tab the box no longer has: its last known name and sprite, "This session has ended", and the ways
/// on at the bottom, under the thumb: Wake when the box keeps it parked, and Back to home.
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

    return Scaffold(
      body: AdaptiveSafeArea(
        child: Column(
          key: const Key('lens-closed'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 6, 12, 6),
              child: Align(alignment: AlignmentDirectional.centerStart, child: BackToSysop()),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SbSpriteWell(sprite: tab.sprite ?? 'shell', size: 72, spriteSize: 32, dimmed: true),
                      const SizedBox(height: 20),
                      Text(
                        title,
                        key: const Key('lens-title'),
                        textAlign: TextAlign.center,
                        style: SbTheme.sans(fontSize: 22, height: 28 / 22, fontWeight: FontWeight.w700, color: c.text),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.closedTabEnded,
                        textAlign: TextAlign.center,
                        style: SbTheme.sans(fontSize: 15, height: 22 / 15, color: c.textMuted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        pinId != null ? l10n.closedTabParked : l10n.closedTabGone,
                        textAlign: TextAlign.center,
                        style: SbTheme.sans(fontSize: 13, height: 18 / 13, color: c.textDim),
                      ),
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
                  OutlinedButton(
                    key: const Key('lens-closed-home'),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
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
