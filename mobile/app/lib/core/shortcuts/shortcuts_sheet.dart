import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../l10n/l10n.dart';
import '../platform/adaptive.dart';
import 'app_shortcuts.dart';
import 'shortcut_keys.dart';

/// The hardware keyboard's shortcuts, listed in a sheet (Settings › Help, or ⌘/ from anywhere). Flutter cannot give
/// them to the iPad's hold-⌘ overlay or Android's keyboard shortcuts helper, so the app lists them itself.
Future<void> showShortcutsSheet(BuildContext context) =>
    showSbSheet<void>(context, builder: (sheet, _) => const ShortcutsList());

/// The list of [AppShortcut]s with their key caps in the platform's spelling (⌘ on iOS, Ctrl on Android).
class ShortcutsList extends ConsumerWidget {
  const ShortcutsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final platform = Theme.of(context).platform;
    final hasSearch = ref.watch(searchShortcutProvider) != null;
    final command = usesCommandKey(platform) ? '⌘' : l10n.shortcutsMeta;
    String label(AppShortcut s) => switch (s) {
      AppShortcut.search => l10n.shortcutsSearch,
      AppShortcut.newSession => l10n.shortcutsNewSession,
      AppShortcut.agent => l10n.shortcutsAgent,
      AppShortcut.settings => l10n.shortcutsSettings,
      AppShortcut.back => l10n.shortcutsBack,
      AppShortcut.move => l10n.shortcutsMove,
      AppShortcut.open => l10n.shortcutsOpen,
      AppShortcut.help => l10n.shortcutsHelp,
    };
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const Key('shortcuts-sheet'),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.shortcutsTitle,
              style: SbTheme.sans(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, color: c.text),
            ),
            const SizedBox(height: 8),
            for (final s in AppShortcut.values)
              if (s != AppShortcut.search || hasSearch)
                MergeSemantics(
                  child: Container(
                    key: Key('shortcut-${s.name}'),
                    constraints: const BoxConstraints(minHeight: 48),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: c.separator)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label(s),
                            style: SbTheme.sans(fontSize: 15, height: 20 / 15, color: c.text),
                          ),
                        ),
                        const SizedBox(width: 12),
                        for (final cap in shortcutCaps(s, platform, ctrl: l10n.shortcutsCtrl)) _Cap(cap),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: 12),
            Text(
              l10n.shortcutsTerminalNote(command),
              style: SbTheme.sans(fontSize: 13.5, height: 19 / 13.5, color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// One key, drawn as a keyboard's cap.
class _Cap extends StatelessWidget {
  const _Cap(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    return Container(
      margin: const EdgeInsets.only(left: 4),
      constraints: const BoxConstraints(minWidth: 26),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.separator),
        boxShadow: [BoxShadow(color: c.separatorStrong, offset: const Offset(0, 1.5))],
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: SbTheme.mono(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.text),
      ),
    );
  }
}
