import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../application/locale_choice.dart';
import 'language_section.dart';

/// Settings › Language, where the system has no per-app language (the web, Android before 13): a pushed list, the
/// chosen one checked. A tap applies at once and is kept on this device; Back returns to Settings.
class LanguageScreen extends ConsumerWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final chosen = ref.watch(appLanguageProvider);
    final device = AppLanguage.forDevice(View.of(context).platformDispatcher.locale);
    return ScreenFrame(
      title: l10n.languageTitle,
      child: ListView(
        key: const Key('language-list'),
        padding: const EdgeInsets.only(top: 16, bottom: 32),
        children: [
          SetGroup(
            children: [
              for (final l in AppLanguage.values)
                Semantics(
                  selected: l == chosen,
                  inMutuallyExclusiveGroup: true,
                  child: SetRow(
                    key: Key('language-${l.name}'),
                    label: languageName(l10n, l),
                    detail: l == AppLanguage.system ? languageName(l10n, device) : null,
                    chevron: false,
                    trailing: l == chosen ? Icon(Icons.check_rounded, size: 22, color: c.accent) : null,
                    onTap: () => ref.read(appLanguageProvider.notifier).set(l),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
