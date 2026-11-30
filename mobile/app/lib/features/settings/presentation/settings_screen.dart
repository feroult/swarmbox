import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_frame.dart';
import '../application/theme_flavor.dart';

/// 10 · Settings. Its first row, the phone's theme (design.css `.set-row`: Theme · Catppuccin · the flavour); the box's
/// settings and the sysop's autonomy come with their waves (plan).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final flavor = ref.watch(themeFlavorProvider);
    return ScreenFrame(
      title: l10n.settingsTitle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Align(
          alignment: Alignment.topCenter,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: ColoredBox(
              color: c.surfaceRaised,
              child: Semantics(
                button: true,
                label: l10n.switchTheme(flavor.other.label),
                excludeSemantics: true,
                child: InkWell(
                  key: const Key('toggle-theme'),
                  onTap: () => ref.read(themeFlavorProvider.notifier).toggle(),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        children: [
                          Text(l10n.settingsTheme, style: SbTheme.sans(fontSize: 15, color: c.text)),
                          const Spacer(),
                          Text(
                            'Catppuccin · ${flavor.label}', // the theme's names: not translated
                            style: SbTheme.mono(fontSize: 12, color: c.textDim),
                          ),
                          const SizedBox(width: 6),
                          SbIcon('chev-right', color: c.textDim),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
