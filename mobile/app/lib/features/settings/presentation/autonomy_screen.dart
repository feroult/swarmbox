import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../common/presentation/screen_frame.dart';
import '../../common/presentation/set_list.dart';
import '../../common/presentation/step_up_sheet.dart';
import '../../sysop/application/commands.dart' show CommandFailure;
import '../../sysop/domain/sysop_home.dart';
import '../../sysop/presentation/command_words.dart';
import '../application/settings_provider.dart';
import '../application/sysop_config.dart';

/// Settings › Autonomy: a pushed list of the sysop's levels, from Confirm all to Full auto, each with what it means, the
/// box's level checked. A tap to less autonomy is sent at once; to more, it asks first (the platform's biometric or PIN
/// after a confirm, or, without one, the exact change to confirm), and nothing is sent when the person cancels. The
/// check moves when the box says the level changed; Back returns to Settings.
class AutonomyScreen extends ConsumerStatefulWidget {
  const AutonomyScreen({super.key});

  @override
  ConsumerState<AutonomyScreen> createState() => _AutonomyScreenState();
}

class _AutonomyScreenState extends ConsumerState<AutonomyScreen> {
  /// The level being sent, with a spinner in place of its check.
  AutonomyLevel? _sending;

  @override
  Widget build(BuildContext context) {
    final c = SbColors.of(context);
    final l10n = context.l10n;
    final info = ref.watch(settingsProvider);
    final current = info.autonomy;
    final editable = info.canEditAutonomy && info.hasSysop;
    return ScreenFrame(
      title: l10n.sysopConfigTitle,
      child: ListView(
        key: const Key('autonomy-list'),
        padding: const EdgeInsets.only(top: 16, bottom: 32),
        children: [
          SetGroup(
            children: [
              for (final level in autonomyLevels)
                Semantics(
                  selected: level == current,
                  inMutuallyExclusiveGroup: true,
                  child: SetRow(
                    key: Key('autonomy-${level.name}'),
                    label: l10n.autonomyName(level.name),
                    detail: l10n.autonomyMeaning(level.name),
                    chevron: false,
                    trailing: level == _sending
                        ? SizedBox.square(
                            dimension: 22,
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                            ),
                          )
                        : level == current
                        ? Icon(Icons.check_rounded, size: 22, color: c.accent)
                        : const SizedBox.square(dimension: 22),
                    onTap: editable && _sending == null && level != current ? () => _choose(current, level) : null,
                  ),
                ),
            ],
          ),
          SetFoot(editable ? l10n.sysopConfigNote : l10n.settingsAutonomyWhere, key: const Key('autonomy-list-foot')),
        ],
      ),
    );
  }

  Future<void> _choose(AutonomyLevel from, AutonomyLevel to) async {
    final l10n = context.l10n;
    final config = ref.read(sysopConfigProvider);
    if (raisesAutonomy(from, to)) {
      final name = l10n.autonomyName(to.name);
      final biometric = await config.hasBiometric();
      if (!mounted) return;
      // With a biometric the confirm comes first (what changes, in words), then the platform's check; without one, the
      // step-up sheet with the exact change is the confirm.
      if (biometric && !await _confirmRaise(to)) return;
      if (!mounted) return;
      final passed = await config.attest(
        reason: l10n.sysopConfigRaiseTitle(name),
        confirm: () => confirmExactly(
          context,
          question: l10n.sysopConfigRaiseTitle(name),
          action: l10n.sysopConfigChange(l10n.autonomyName(from.name), name),
        ),
      );
      if (!mounted) return;
      if (!passed) {
        _say(l10n.stepUpCancelled);
        return;
      }
    }
    setState(() => _sending = to);
    try {
      await config.setAutonomy(to);
      unawaited(HapticFeedback.selectionClick());
    } on CommandFailure catch (f) {
      if (mounted) _say(context.failureWords(f.kind));
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  /// The confirm before more autonomy: an adaptive dialog (the platform's alert), with what the new level means.
  Future<bool> _confirmRaise(AutonomyLevel to) async {
    final l10n = context.l10n;
    final sure = await showAdaptiveDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog.adaptive(
        key: const Key('autonomy-raise-dialog'),
        title: Text(l10n.sysopConfigRaiseTitle(l10n.autonomyName(to.name))),
        content: Text(l10n.autonomyMeaning(to.name)),
        actions: [
          TextButton(
            key: const Key('autonomy-raise-cancel'),
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            key: const Key('autonomy-raise-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l10n.sysopConfigRaise),
          ),
        ],
      ),
    );
    return sure ?? false;
  }

  void _say(String words) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(words), duration: const Duration(seconds: 3)));
}
