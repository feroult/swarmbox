import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../common/presentation/set_list.dart';
import '../application/theme_flavor.dart';

/// Settings' Appearance: System (the phone's dark or light mode), Mocha or Latte, applied at once and kept.
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key, this.first = false});

  /// The list's first section (no box above it).
  final bool first;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final choice = ref.watch(themeChoiceProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetHead(l10n.settingsAppearance, first: first),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SbSegmented<ThemeChoice>(
            key: const Key('theme'),
            options: [for (final t in ThemeChoice.values) (t, t.flavor?.label ?? l10n.appearanceSystem)],
            selected: choice,
            onHaptic: ref.read(hapticsProvider).play,
            onChanged: (t) => ref.read(themeChoiceProvider.notifier).set(t),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(30, 8, 30, 0),
          child: Text(
            l10n.appearanceSystemLine,
            style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: SbColors.of(context).textDim),
          ),
        ),
      ],
    );
  }
}
