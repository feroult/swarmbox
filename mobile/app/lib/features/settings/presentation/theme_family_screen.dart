import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../application/theme_flavor.dart';

/// Settings › Appearance › Theme, pushed: "Same as the box" (the default, saying the family the box shows), then the
/// five families, each with a live swatch in the mode on screen and the chosen one checked. A tap applies it at once,
/// with a haptic, and the list stays (the screen itself takes the new theme); back returns to Settings.
class ThemeFamilyScreen extends ConsumerWidget {
  const ThemeFamilyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final brightness = Theme.of(context).brightness;
    final chosen = ref.watch(themeFamilyChoiceProvider);
    final box = ref.watch(boxThemeProvider);
    void choose(SbFamily? family) {
      if (family == chosen) return;
      ref.read(hapticsProvider).play(SbHaptic.selection);
      ref.read(themeFamilyChoiceProvider.notifier).set(family);
    }

    Widget row({required Key key, required SbFamily family, required String label, String? detail, SbFamily? value}) {
      final selected = value == chosen;
      return Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: SetRow(
          key: key,
          label: label,
          detail: detail,
          leading: SbThemeSwatch(family: family, brightness: brightness),
          chevron: false,
          trailing: selected
              ? Icon(Icons.check_rounded, size: 22, color: c.accent)
              : const SizedBox.square(dimension: 22),
          onTap: () => choose(value),
        ),
      );
    }

    final boxShown = box ?? SbFamily.catppuccin;
    return ScreenFrame(
      title: l10n.appearanceTheme,
      child: ListView(
        key: const Key('theme-family-list'),
        padding: const EdgeInsets.only(top: 16, bottom: 32),
        children: [
          SetGroup(
            children: [
              row(
                key: const Key('theme-choice-box'),
                family: boxShown,
                label: l10n.appearanceThemeBox,
                detail: box == null
                    ? l10n.appearanceThemeBoxSilent(boxShown.label)
                    : l10n.appearanceThemeBoxNow(boxShown.label),
                value: null,
              ),
            ],
          ),
          SetHead(l10n.appearanceThemeFamiliesHead),
          SetGroup(
            children: [
              for (final family in SbFamily.values)
                row(key: Key('theme-choice-${family.id}'), family: family, label: family.label, value: family),
            ],
          ),
          SetFoot(l10n.appearanceThemeFoot),
        ],
      ),
    );
  }
}
