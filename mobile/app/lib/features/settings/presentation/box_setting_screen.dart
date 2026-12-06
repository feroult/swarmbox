import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../sysop/application/commands.dart' show CommandFailure;
import '../../sysop/presentation/command_words.dart';
import '../application/box_settings.dart';
import '../domain/box_settings_info.dart';
import 'box_section.dart';

/// One of Settings › This box's lists, pushed: the choices of [kind], the box's checked. A tap sends the change at
/// once (a spinner in place of the check while it goes), a haptic when the box took it, and the check moves to the
/// box's answer; a refusal is said and nothing moves. Back returns to Settings.
class BoxSettingScreen extends ConsumerStatefulWidget {
  const BoxSettingScreen({super.key, required this.kind});

  final BoxSettingKind kind;

  @override
  ConsumerState<BoxSettingScreen> createState() => _BoxSettingScreenState();
}

/// A choice of a list: the value it sends, its words and, for some, a second line.
typedef _Choice = ({Object value, String label, String? detail});

class _BoxSettingScreenState extends ConsumerState<BoxSettingScreen> {
  /// The choice being sent.
  Object? _sending;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final info = ref.watch(boxSettingsProvider).value;
    final kind = widget.kind;
    final choices = info == null ? const <_Choice>[] : _choices(info);
    final current = info == null ? null : _current(info);
    return ScreenFrame(
      title: boxSettingTitle(l10n, kind),
      child: ListView(
        key: Key('box-setting-list-${kind.name}'),
        padding: const EdgeInsets.only(top: 16, bottom: 32),
        children: [
          if (info == null)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator.adaptive()),
            )
          else ...[
            SetGroup(
              children: [
                if (choices.isEmpty) SetRow(label: l10n.boxSettingsNoAgents, labelColor: c.textMuted),
                for (final choice in choices)
                  Semantics(
                    selected: choice.value == current,
                    inMutuallyExclusiveGroup: true,
                    child: SetRow(
                      key: Key('box-choice-${kind.name}-${_keyOf(choice.value)}'),
                      label: choice.label,
                      detail: choice.detail,
                      chevron: false,
                      trailing: choice.value == _sending
                          ? SizedBox.square(
                              dimension: 22,
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                              ),
                            )
                          : choice.value == current
                          ? Icon(Icons.check_rounded, size: 22, color: c.accent)
                          : const SizedBox.square(dimension: 22),
                      onTap: _sending == null && choice.value != current ? () => _choose(choice.value) : null,
                    ),
                  ),
              ],
            ),
            SetFoot(_foot(l10n)),
          ],
        ],
      ),
    );
  }

  List<_Choice> _choices(BoxSettingsInfo info) {
    final l10n = context.l10n;
    return switch (widget.kind) {
      BoxSettingKind.agentLanguage || BoxSettingKind.uiLanguage => [
        for (final l in BoxLanguage.values)
          (
            value: l,
            label: boxLanguageName(l10n, l, agents: widget.kind == BoxSettingKind.agentLanguage),
            detail: null,
          ),
      ],
      BoxSettingKind.defaultAgent => [for (final a in info.agents) (value: a.id, label: a.name, detail: null)],
      BoxSettingKind.newSessions => [
        for (final p in NewSessionPlace.values)
          (
            value: p,
            label: newSessionPlaceName(l10n, p),
            detail: switch (p) {
              NewSessionPlace.ask => l10n.boxSettingsAskDetail,
              NewSessionPlace.worktree => l10n.boxSettingsWorktreeDetail,
              NewSessionPlace.sameFolder => l10n.boxSettingsSameFolderDetail,
            },
          ),
      ],
    };
  }

  Object? _current(BoxSettingsInfo info) => switch (widget.kind) {
    BoxSettingKind.agentLanguage => info.agentLanguage,
    BoxSettingKind.uiLanguage => info.uiLanguage,
    BoxSettingKind.defaultAgent => info.defaultAgent,
    BoxSettingKind.newSessions => info.newSessions,
  };

  String _foot(AppLocalizations l10n) => switch (widget.kind) {
    BoxSettingKind.agentLanguage => l10n.boxSettingsAgentLanguageFoot,
    BoxSettingKind.uiLanguage => l10n.boxSettingsUiLanguageFoot,
    BoxSettingKind.defaultAgent => l10n.boxSettingsDefaultAgentFoot,
    BoxSettingKind.newSessions => l10n.boxSettingsNewSessionsFoot,
  };

  static String _keyOf(Object value) => value is Enum ? value.name : '$value';

  Future<void> _choose(Object value) async {
    setState(() => _sending = value);
    final settings = ref.read(boxSettingsProvider.notifier);
    try {
      await switch (widget.kind) {
        BoxSettingKind.agentLanguage => settings.change(agentLanguage: value as BoxLanguage),
        BoxSettingKind.uiLanguage => settings.change(uiLanguage: value as BoxLanguage),
        BoxSettingKind.defaultAgent => settings.change(defaultAgent: value as String),
        BoxSettingKind.newSessions => settings.change(newSessions: value as NewSessionPlace),
      };
      unawaited(HapticFeedback.selectionClick());
    } on CommandFailure catch (f) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(context.failureWords(f.kind)), duration: const Duration(seconds: 3)));
      }
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }
}
