import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../common/presentation/set_list.dart';
import '../application/theme_flavor.dart';

/// Settings' Appearance: the mode (System, the phone's dark or light; Light; Dark) as a segmented control, applied at
/// once, and the theme family as a row that pushes its list (the box's, or one of this device's own). Both are kept.
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key, this.first = false});

  /// The list's first section (no box above it).
  final bool first;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mode = ref.watch(themeModeProvider);
    final chosen = ref.watch(themeFamilyChoiceProvider);
    final shown = ref.watch(shownFamilyProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetHead(l10n.settingsAppearance, first: first),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Semantics(
            label: l10n.appearanceMode,
            container: true,
            child: SbSegmented<ThemeModeChoice>(
              key: const Key('theme'),
              options: [
                (ThemeModeChoice.system, l10n.appearanceSystem),
                (ThemeModeChoice.light, l10n.appearanceLight),
                (ThemeModeChoice.dark, l10n.appearanceDark),
              ],
              selected: mode,
              onHaptic: ref.read(hapticsProvider).play,
              onChanged: (m) => ref.read(themeModeProvider.notifier).set(m),
            ),
          ),
        ),
        SetFoot(l10n.appearanceModeLine),
        const SizedBox(height: 12),
        SetGroup(
          children: [
            SetRow(
              key: const Key('theme-family'),
              label: l10n.appearanceTheme,
              leading: SbThemeSwatch(family: shown, brightness: Theme.of(context).brightness),
              value: chosen == null ? l10n.appearanceThemeBox : chosen.label,
              onTap: () => context.push(Routes.settingsTheme),
            ),
          ],
        ),
      ],
    );
  }
}
