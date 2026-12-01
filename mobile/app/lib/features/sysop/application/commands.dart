import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/box_link.dart';
import '../../../core/connection/link_status.dart';
import '../../../core/security/step_up.dart';
import '../domain/sysop_home.dart';
import 'sysop_home_provider.dart';

/// Why a command cannot be sent now, for the screens to say beside the disabled control; null when it can.
final unableProvider = Provider<Unable?>((ref) {
  final link = ref.watch(boxLinkProvider);
  if (link == null) return Unable.connecting;
  if (link.kind == LinkKind.studio) return Unable.readOnly;
  final status = ref.watch(boxLinkStatusProvider).value ?? link.status;
  return switch (status.health) {
    LinkHealth.live => null,
    LinkHealth.connecting => Unable.connecting,
    LinkHealth.degraded => Unable.offline,
    LinkHealth.needsLogin => Unable.signIn,
    LinkHealth.incompatible => Unable.update,
  };
});

/// Why Speak cannot be used now: the link's reason, or a box without the voice service; null when it can.
final speakUnableProvider = Provider<Unable?>((ref) {
  final unable = ref.watch(unableProvider);
  if (unable != null) return unable;
  final link = ref.watch(boxLinkProvider);
  return link != null && link.capabilities.contains('voice.box_stt') ? null : Unable.noVoice;
});

/// Whether the box sums up its tabs, so a summary can be asked for.
final canSummarizeProvider = Provider<bool>((ref) {
  final link = ref.watch(boxLinkProvider);
  return link != null && link.capabilities.contains('summaries');
});

/// What a person does on the sysop's screens and the Lens: every command of m-v1 1.3, through the linked box.
final sysopCommandsProvider = Provider<SysopCommands>(SysopCommands.new);

class SysopCommands {
  SysopCommands(this._ref);

  final Ref _ref;

  BoxLink get _link => _ref.read(boxLinkProvider) ?? (throw const CommandFailure(CommandFailureKind.unreachable));

  /// Allows or cancels a held action. [stepUp]: the person passed the step-up (asked for by [attest] before an allow of
  /// a high risk). Throws a [CommandFailure] the screen can say.
  Future<void> decide(String approvalId, {required bool allow, bool stepUp = false}) =>
      _run(() => _link.decide(approvalId, allow: allow, stepUp: stepUp));

  /// Answers the sysop's question, in words or with one of its options.
  Future<void> answer(String questionId, String text) => _run(() => _link.answer(questionId, text));

  /// Tells the sysop, with the agent pointed at as the hint (or [agentHint] for the Lens's agent).
  Future<void> sendGoal(String text, {String? agentHint}) {
    final hint = agentHint ?? _ref.read(sysopHomeProvider)?.pointed?.agentId;
    return _run(() => _link.sendGoal(text.trim(), agentHint: hint));
  }

  /// Ends the sysop's turn.
  Future<void> stop() => _run(_link.stop);

  /// Types into a tab: keys into its own dialog ([input]), or a line to run. Into a blocked agent it needs [stepUp].
  Future<void> send(String agentId, {required bool input, required String text, bool stepUp = false}) =>
      _run(() => _link.send(agentId, input: input, text: text, stepUp: stepUp));

  /// The tab's PTY at the full-screen terminal's [cols] × [rows], this phone its active device (held 60 s: sent again to
  /// keep it). Best effort: a box that cannot size a terminal keeps its own, and the screen still reads.
  Future<void> holdSize(String agentId, int cols, int rows) => _run(() => _link.holdSize(agentId, cols, rows));

  /// The size given back to the Studio.
  Future<void> releaseSize(String agentId) => _run(() => _link.releaseSize(agentId));

  /// Asks the sysop for a summary of a tab now.
  Future<void> requestSummary(String agentId) => _run(() => _link.requestSummary(agentId));

  /// The step-up before a risky command: the platform's biometric or PIN, saying [reason], on a phone; elsewhere
  /// [confirm], the screen's explicit confirmation of the exact action. False: cancelled, and nothing is sent.
  Future<bool> attest({required String reason, required Future<bool> Function() confirm}) async {
    final stepUp = _ref.read(stepUpProvider);
    return switch (await stepUp.kind()) {
      StepUpKind.biometric => stepUp.biometric(reason),
      StepUpKind.confirm => confirm(),
    };
  }

  static Future<T> _run<T>(Future<T> Function() command) async {
    try {
      return await command();
    } on LinkRefusal catch (r) {
      throw CommandFailure(failureOf(r.code));
    }
  }
}

/// What a refusal's code means to a person (04 §4.1, sysop-first-design §11).
CommandFailureKind failureOf(String code) => switch (code) {
  'read_only' => CommandFailureKind.readOnly,
  'approval_expired' => CommandFailureKind.expired,
  'no_such_approval' || 'already_decided' || 'no_such_question' => CommandFailureKind.gone,
  'step_up_required' => CommandFailureKind.stepUpNeeded,
  'sysop_down' => CommandFailureKind.sysopDown,
  'busy_tab' => CommandFailureKind.busy,
  'dialog_open' => CommandFailureKind.dialogOpen,
  'voice_unavailable' => CommandFailureKind.voiceUnavailable,
  'idempotency_conflict' => CommandFailureKind.duplicate,
  'stale_signature' => CommandFailureKind.clock,
  'bad_signature' => CommandFailureKind.badSignature,
  'unreachable' || 'closed' => CommandFailureKind.unreachable,
  'sign_in_needed' || 'token_expired' || 'device_revoked' => CommandFailureKind.signIn,
  'no_such_agent' => CommandFailureKind.noTab,
  _ => CommandFailureKind.refused,
};

enum CommandFailureKind {
  /// Its time ran out before the decision.
  expired,

  /// It was decided elsewhere, or is no longer there.
  gone,

  /// The box said no.
  refused,

  /// This view of the box only reads it.
  readOnly,

  /// The box wants the step-up for this, and it was not given.
  stepUpNeeded,

  /// The sysop is not running.
  sysopDown,

  /// The tab is busy with something else.
  busy,

  /// A dialog is open in the tab: answer it first.
  dialogOpen,

  /// The box has no voice service.
  voiceUnavailable,

  /// The box already had this command.
  duplicate,

  /// This phone's clock and the box's are too far apart.
  clock,

  /// The box did not recognise this phone's signature.
  badSignature,

  /// The box could not be reached.
  unreachable,

  /// The box needs a new sign-in.
  signIn,

  /// The tab is gone.
  noTab,
}

/// A command that did not go through, as the screen says it.
final class CommandFailure implements Exception {
  const CommandFailure(this.kind);

  final CommandFailureKind kind;

  @override
  String toString() => 'CommandFailure($kind)';
}
