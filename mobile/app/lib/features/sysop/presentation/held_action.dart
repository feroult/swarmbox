import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../application/sysop_home_provider.dart';
import '../domain/turn.dart';

/// An action held for you, in the conversation (screen 04): its question, its time left, the action exactly, why;
/// Allow is held, never tapped (plan step 2.5), Cancel is a tap.
class HeldActionBlock extends ConsumerWidget {
  const HeldActionBlock({super.key, required this.held});

  final HeldAction held;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final left = ref.watch(timeLeftProvider(held.deadline));
    final agent = held.agentTitle;
    final question = held.countdown
        ? (agent == null ? l10n.heldCountdownOnBox : l10n.heldCountdownIn(agent))
        : (agent == null ? l10n.heldAllowOnBox : l10n.heldAllowIn(agent));
    return SbDecisionBlock(
      key: Key('held-${held.approvalId}'),
      question: question,
      timeLeft: left == null ? null : _clock(left),
      command: held.text,
      risk: held.risk == Risk.low ? null : l10n.risk(held.risk.name),
      reasons: held.reasons,
      primaryLabel: held.countdown ? l10n.runNow : l10n.allow,
      primaryHoldHint: l10n.holdToAllow,
      onPrimaryTapHint: () => _say(context, l10n.holdToAllow),
      onPrimary: () => _decide(context, ref, allow: true),
      secondaryLabel: l10n.cancel,
      onSecondary: () => _decide(context, ref, allow: false),
    );
  }

  Future<void> _decide(BuildContext context, WidgetRef ref, {required bool allow}) async {
    final l10n = context.l10n;
    try {
      await ref.read(sysopCommandsProvider).decide(held.approvalId, allow: allow);
    } on CommandFailure catch (f) {
      if (!context.mounted) return;
      _say(context, switch (f.kind) {
        CommandFailureKind.expired => l10n.failureExpired,
        CommandFailureKind.gone => l10n.failureGone,
        CommandFailureKind.refused => l10n.failureRefused,
        CommandFailureKind.readOnly => l10n.failureReadOnly,
      });
    }
  }

  static void _say(BuildContext context, String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

  /// `0:47`.
  static String _clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}
