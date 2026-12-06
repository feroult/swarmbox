import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/l10n.dart';
import '../../common/presentation/step_up_sheet.dart';
import '../../onboarding/application/onboarding_provider.dart';
import '../../onboarding/domain/onboarding.dart';
import '../../onboarding/presentation/context_tips.dart';
import '../application/sysop_home_provider.dart';
import '../domain/turn.dart';
import 'command_words.dart';

/// An action held for you, in the conversation (screen 04): its question, its time left, the action exactly, why;
/// Allow is held, never tapped (plan step 2.5), Cancel is a tap. Allowing a `high` risk asks for the step-up first
/// (Face ID or the PIN on a phone, an explicit confirmation of the exact action elsewhere); a cancelled step-up sends
/// nothing. What goes wrong is said under the buttons, and while the link is not live they are disabled, with why.
class HeldActionBlock extends ConsumerStatefulWidget {
  const HeldActionBlock({super.key, required this.held});

  final HeldAction held;

  @override
  ConsumerState<HeldActionBlock> createState() => _HeldActionBlockState();
}

class _HeldActionBlockState extends ConsumerState<HeldActionBlock> {
  bool _busy = false;
  String? _failure;

  HeldAction get held => widget.held;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final left = ref.watch(timeLeftProvider(held.deadline));
    final unable = ref.watch(unableProvider);
    final agent = held.agentTitle;
    final question = held.countdown
        ? (agent == null ? l10n.heldCountdownOnBox : l10n.heldCountdownIn(agent))
        : (agent == null ? l10n.heldAllowOnBox : l10n.heldAllowIn(agent));
    final can = unable == null && !_busy;
    final block = SbDecisionBlock(
      key: Key('held-${held.approvalId}'),
      question: question,
      timeLeft: left == null ? null : _clock(left),
      command: held.text,
      risk: held.risk == Risk.low ? null : l10n.risk(held.risk.name),
      reasons: held.reasons,
      // The gold prototype's risk card for what is not low risk.
      warn: held.risk != Risk.low,
      primaryLabel: held.countdown ? l10n.runNow : l10n.holdToAllow,
      primaryHoldHint: l10n.holdToAllow,
      onPrimaryTapHint: () => _say(context, l10n.holdToAllow),
      onPrimary: can ? () => _decide(allow: true) : null,
      secondaryLabel: held.countdown ? l10n.cancel : l10n.deny,
      onSecondary: can
          ? () {
              ref.read(hapticsProvider).light();
              unawaited(_decide(allow: false));
            }
          : null,
      onHaptic: ref.read(hapticsProvider).play,
      footer: _busy ? l10n.sending : (_failure ?? (unable == null ? null : context.unableWords(unable))),
      footerAlarm: _failure != null && !_busy,
    );
    // A countdown runs by itself (Run now is a tap): the hold tip is for an action held for you.
    if (held.countdown) return block;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HoldToAllowTip(approvalId: held.approvalId),
        block,
      ],
    );
  }

  Future<void> _decide({required bool allow}) async {
    final l10n = context.l10n;
    final commands = ref.read(sysopCommandsProvider);
    if (allow && !held.countdown) ref.read(onboardingProvider.notifier).tipSeen(Tip.holdToAllow); // the hold, learnt
    var stepUp = false;
    if (allow && held.risk == Risk.high) {
      final agent = held.agentTitle;
      final question = agent == null ? l10n.stepUpAllowOnBox(held.text) : l10n.stepUpAllow(held.text, agent);
      stepUp = await commands.attest(
        reason: question,
        confirm: () async =>
            mounted &&
            await confirmExactly(
              context,
              question: agent == null ? l10n.heldAllowOnBox : l10n.heldAllowIn(agent),
              action: held.text,
            ),
      );
      if (!mounted) return;
      if (!stepUp) {
        setState(() => _failure = l10n.stepUpCancelled);
        return;
      }
    }
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await commands.decide(held.approvalId, allow: allow, stepUp: stepUp);
    } on CommandFailure catch (f) {
      if (mounted) _failure = context.failureWords(f.kind);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static void _say(BuildContext context, String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 2)));

  /// `0:47`.
  static String _clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}
