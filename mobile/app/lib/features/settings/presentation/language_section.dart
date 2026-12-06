import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../common/presentation/set_list.dart';
import '../application/locale_choice.dart';

/// Settings › Language: one row with the app's language now. Where the system chooses an app's language (iOS,
/// Android 13+) the row opens that page of the system's settings; elsewhere (the web, older Android) it pushes the
/// app's own list.
class LanguageSection extends ConsumerWidget {
  const LanguageSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final picker = ref.watch(languagePickerProvider).value ?? LanguagePicker.inApp;
    final shown = languageName(l10n, AppLanguage.forDevice(Localizations.localeOf(context)));
    final chosen = ref.watch(appLanguageProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetHead(l10n.languageSection),
        SetGroup(
          children: [
            SetRow(
              key: const Key('language'),
              label: l10n.languageAppLanguage,
              value: picker == LanguagePicker.inApp && chosen == AppLanguage.system
                  ? l10n.languageSystemNamed(shown)
                  : shown,
              onTap: () => picker == LanguagePicker.inApp
                  ? context.push(Routes.language)
                  : ref.read(openSystemLanguageProvider)(),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(30, 8, 30, 0),
          child: Text(
            l10n.languageNote(picker.name),
            style: SbTheme.mono(fontSize: 11, height: 16 / 11, color: SbColors.of(context).textDim),
          ),
        ),
      ],
    );
  }
}

/// A language's name: System in the app's language, the others each in itself.
String languageName(AppLocalizations l10n, AppLanguage language) => switch (language) {
  AppLanguage.english => l10n.languageEnglish,
  AppLanguage.portuguese => l10n.languagePortuguese,
  AppLanguage.system => l10n.languageSystem,
};
