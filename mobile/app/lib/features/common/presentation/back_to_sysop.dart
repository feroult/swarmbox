import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';

/// The design's Back (an icon button, top left): one step back, and to the sysop when there is nothing to go back to
/// (a screen opened by a deep link). Back always returns towards the sysop (ux §4).
class BackToSysop extends StatelessWidget {
  const BackToSysop({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    key: const Key('back'),
    tooltip: context.l10n.back,
    color: SbColors.of(context).textMuted,
    icon: const Icon(Icons.arrow_back_ios_new, size: 16),
    onPressed: () => context.canPop() ? context.pop() : context.go('/'),
  );
}
