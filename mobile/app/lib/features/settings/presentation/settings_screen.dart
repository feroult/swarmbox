import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../common/presentation/screen_frame.dart';
import '../application/theme_flavor.dart';

/// 10 · Settings. The phone's theme (design.css `.set-row`: Theme · Catppuccin · the flavour) and the connection's
/// diagnostics; the box's settings and the sysop's autonomy come with their waves (plan).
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Row(
                    key: const Key('toggle-theme'),
                    label: l10n.settingsTheme,
                    value: 'Catppuccin · ${flavor.label}', // the theme's names: not translated
                    semantics: l10n.switchTheme(flavor.other.label),
                    onTap: () => ref.read(themeFlavorProvider.notifier).toggle(),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 14),
                    child: Container(height: 1, color: c.separator),
                  ),
                  _Row(
                    key: const Key('to-connection'),
                    label: l10n.settingsConnection,
                    onTap: () => context.push(Routes.connection),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A set row: the label, its value (mono, dim) and a chevron.
class _Row extends StatelessWidget {
  const _Row({super.key, required this.label, required this.onTap, this.value, this.semantics});

  final String label;
  final String? value;
  final String? semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Semantics(
      button: true,
      label: semantics ?? label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Text(label, style: SbTheme.sans(fontSize: 15, color: c.text)),
                const Spacer(),
                if (value != null) Text(value!, style: SbTheme.mono(fontSize: 12, color: c.textDim)),
                const SizedBox(width: 6),
                SbIcon('chev-right', color: c.textDim),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
