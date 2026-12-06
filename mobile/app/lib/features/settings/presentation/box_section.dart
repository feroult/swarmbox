import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../router/routes.dart';
import '../../common/application/link_actions.dart';
import '../../common/presentation/set_list.dart';
import '../application/box_settings.dart';
import '../domain/box_settings_info.dart';

/// Settings › This box: the box's own settings as rows that push a selection list (the agents' language, the
/// interface's, the default agent, where new sessions work), its facts (long press copies the version, image or
/// commit), and, only where the app has no administration of its own, one quiet row to the Web Studio in the browser
/// view inside the app.
class BoxSection extends ConsumerWidget {
  const BoxSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(boxSettingsAvailableProvider)) return const SizedBox.shrink();
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final async = ref.watch(boxSettingsProvider);
    final info = async.value;
    final studio = ref.watch(studioUrlProvider);
    void open(BoxSettingKind kind) => context.push(Routes.boxSetting(kind.name));
    String? valueOf(BoxSettingKind kind) => info == null ? null : boxSettingValue(l10n, info, kind);
    return Column(
      key: const Key('box-settings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SetHead(l10n.boxSettingsHead),
        SetGroup(
          children: [
            if (async.hasError && info == null)
              SetRow(
                key: const Key('box-settings-retry'),
                label: l10n.boxSettingsLoadFailed,
                labelColor: c.textMuted,
                value: l10n.boxSettingsTryAgain,
                chevron: false,
                onTap: () => ref.invalidate(boxSettingsProvider),
              )
            else
              for (final kind in BoxSettingKind.values)
                SetRow(
                  key: Key('box-setting-${kind.name}'),
                  label: boxSettingTitle(l10n, kind),
                  value: valueOf(kind),
                  onTap: info == null ? null : () => open(kind),
                  chevron: true,
                ),
          ],
        ),
        SetFoot(l10n.boxSettingsFoot),
        if (info != null) ...[
          SetHead(l10n.boxSettingsFactsHead),
          SetGroup(
            key: const Key('box-facts'),
            children: [
              _CopyRow(key: const Key('box-fact-version'), label: l10n.boxSettingsVersion, value: info.version),
              if (info.image case final image?)
                _CopyRow(key: const Key('box-fact-image'), label: l10n.boxSettingsImage, value: image),
              if (info.commit case final commit?)
                _CopyRow(
                  key: const Key('box-fact-commit'),
                  label: l10n.boxSettingsCommit,
                  value: commit,
                  shown: commit.length > 12 ? commit.substring(0, 12) : commit,
                ),
              if (info.voiceModel case final model?) SetRow(label: l10n.boxSettingsVoiceModel, value: model),
              if (info.packages case final n?) SetRow(label: l10n.boxSettingsPackages, value: '$n'),
              if (info.localModels case final n?) SetRow(label: l10n.boxSettingsLocalModels, value: '$n'),
              if (info.addons case final n?) SetRow(label: l10n.boxSettingsAddons, value: '$n'),
            ],
          ),
          SetFoot(l10n.boxSettingsFactsFoot),
        ],
        if (studio != null) ...[
          SetGroup(
            children: [
              SetRow(
                key: const Key('box-more-in-studio'),
                label: l10n.boxSettingsMoreInStudio,
                labelColor: c.textMuted,
                onTap: () => unawaited(_openStudio(context, ref, studio)),
              ),
            ],
          ),
          SetFoot(l10n.boxSettingsMoreFoot),
        ],
      ],
    );
  }

  Future<void> _openStudio(BuildContext context, WidgetRef ref, String url) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failed = context.l10n.boxSettingsOpenFailed;
    if (!await ref.read(linkActionsProvider).openInApp(url)) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failed), duration: const Duration(seconds: 3)));
    }
  }
}

/// A fact whose long press copies [value] (with a haptic and a brief "Copied"); [shown] is what the row shows.
class _CopyRow extends ConsumerWidget {
  const _CopyRow({super.key, required this.label, required this.value, this.shown});

  final String label;
  final String value;
  final String? shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SetRow(
    label: label,
    value: shown ?? value,
    semanticsLabel: '$label, ${shown ?? value}',
    onLongPress: () async {
      final messenger = ScaffoldMessenger.maybeOf(context);
      final copied = context.l10n.boxSettingsCopied;
      await ref.read(linkActionsProvider).copy(value);
      unawaited(HapticFeedback.mediumImpact());
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(copied), duration: const Duration(seconds: 2)));
    },
  );
}

/// The title of a box setting's row and of its pushed list.
String boxSettingTitle(AppLocalizations l10n, BoxSettingKind kind) => switch (kind) {
  BoxSettingKind.agentLanguage => l10n.boxSettingsAgentLanguage,
  BoxSettingKind.uiLanguage => l10n.boxSettingsUiLanguage,
  BoxSettingKind.defaultAgent => l10n.boxSettingsDefaultAgent,
  BoxSettingKind.newSessions => l10n.boxSettingsNewSessions,
};

/// What a box setting is now, in words; null when the box sent a value this app does not know.
String? boxSettingValue(AppLocalizations l10n, BoxSettingsInfo info, BoxSettingKind kind) => switch (kind) {
  BoxSettingKind.agentLanguage => switch (info.agentLanguage) {
    null => null,
    final l => boxLanguageName(l10n, l, agents: true),
  },
  BoxSettingKind.uiLanguage => switch (info.uiLanguage) {
    null => null,
    final l => boxLanguageName(l10n, l, agents: false),
  },
  BoxSettingKind.defaultAgent => info.defaultAgentName ?? l10n.boxSettingsNoAgents,
  BoxSettingKind.newSessions => switch (info.newSessions) {
    null => null,
    final p => newSessionPlaceName(l10n, p),
  },
};

String boxLanguageName(AppLocalizations l10n, BoxLanguage l, {required bool agents}) => switch (l) {
  BoxLanguage.auto => agents ? l10n.boxSettingsAgentAuto : l10n.boxSettingsUiAuto,
  BoxLanguage.english => l10n.languageEnglish,
  BoxLanguage.portuguese => l10n.languagePortuguese,
};

String newSessionPlaceName(AppLocalizations l10n, NewSessionPlace p) => switch (p) {
  NewSessionPlace.ask => l10n.boxSettingsAsk,
  NewSessionPlace.worktree => l10n.boxSettingsWorktree,
  NewSessionPlace.sameFolder => l10n.boxSettingsSameFolder,
};
