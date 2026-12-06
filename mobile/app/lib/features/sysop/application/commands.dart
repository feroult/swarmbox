import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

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

/// Whether the box parks tabs on request and renames and forgets parked sessions (m-v1 1.10).
final canParkProvider = Provider<bool>((ref) {
  final link = ref.watch(boxLinkProvider);
  return link != null && link.capabilities.contains('agents.park');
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

  /// Opens a new agent or shell deterministically (0 LLM). Returns the new `agentId`.
  Future<String> createAgent({
    required String kind,
    String? cwd,
    String? title,
    String? worktreeChoice,
    String? resume,
  }) =>
      _run(() => _link.createAgent(kind: kind, cwd: cwd, title: title, worktreeChoice: worktreeChoice, resume: resume))
          .then((r) => r.agentId);

  /// Closes a tab deterministically.
  Future<void> closeAgent(String agentId, {bool? dropPin}) => _run(() => _link.closeAgent(agentId, dropPin: dropPin));

  /// Renames a tab deterministically.
  Future<void> renameAgent(String agentId, String title) => _run(() => _link.renameAgent(agentId, title));

  /// Interrupts a tab deterministically.
  Future<void> interruptAgent(String agentId) => _run(() => _link.interruptAgent(agentId));

  /// Responds to a structured L2 agent dialog with atomic [dialogId].
  Future<void> respondDialog(String agentId, String optionId, {required String dialogId, bool stepUp = false}) =>
      _run(() => _link.respondDialog(agentId, optionId, dialogId: dialogId, stepUp: stepUp));

  /// Wakes a parked session deterministically (0 LLM). Returns the woken `agentId`.
  Future<String> wakeParked(String pinId, {String? worktreeChoice}) =>
      _run(() => _link.wakeParked(pinId, worktreeChoice: worktreeChoice)).then((r) => r.agentId);

  /// Merges a worktree deterministically (0 LLM); returns conflict info when manual/sysop resolution is needed.
  Future<MergeOutcome> mergeWorktree(String worktreeId, {bool? squash, bool? clean}) => _run(() async {
    final res = await _link.mergeWorktree(worktreeId, squash: squash, clean: clean);
    return MergeOutcome(merged: res.merged, conflict: res.conflict, files: res.files, message: res.message);
  });

  /// Resets the sysop conversation (new session).
  Future<void> resetSysop() => _run(_link.resetSysop);

  /// Updates the sysop's autonomy setting.
  Future<void> updateSysopConfig(AutonomyLevel level) => _run(
    () => _link.updateSysopConfig(switch (level) {
      AutonomyLevel.fullAuto => wire.Autonomy.fullAuto,
      AutonomyLevel.auto => wire.Autonomy.auto,
      AutonomyLevel.confirmRisky => wire.Autonomy.confirmRisky,
      AutonomyLevel.confirmAll => wire.Autonomy.confirmAll,
      AutonomyLevel.unknown => wire.Autonomy.unknown,
    }),
  );

  /// The step-up before a risky command: the platform's biometric or PIN, saying [reason], on a phone; elsewhere
  /// [confirm], the screen's explicit confirmation of the exact action. False: cancelled, and nothing is sent.
  Future<bool> attest({required String reason, required Future<bool> Function() confirm}) async {
    final stepUp = _ref.read(stepUpProvider);
    return switch (await stepUp.kind()) {
      StepUpKind.biometric => stepUp.biometric(reason),
      StepUpKind.confirm => confirm(),
    };
  }

  // ---- M50: park a tab, and change its parked session (m-v1 1.10, `agents.park`) ----

  /// Parks a tab: closes it and keeps its conversation, to wake later. Returns the parked session's pin once the box's
  /// state shows it (within [wait]), for an Undo that wakes it again; null when it does not show in time.
  Future<String?> parkAgent(String agentId, {Duration wait = const Duration(seconds: 3)}) async {
    final own = _ref.read(boxSnapshotProvider).value?.agents.where((a) => a.agentId == agentId).firstOrNull?.pinId;
    final before = _parkedPins();
    await _run(() => _link.closeAgent(agentId, park: true));
    final deadline = DateTime.now().add(wait);
    while (true) {
      final pins = _parkedPins();
      if (own != null && pins.contains(own)) return own;
      final fresh = pins.difference(before);
      if (own == null && fresh.isNotEmpty) return fresh.first;
      if (DateTime.now().isAfter(deadline)) return null;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  Set<String> _parkedPins() => {...?_ref.read(boxSnapshotProvider).value?.parked.map((p) => p.pinId)};

  /// Renames a parked session (1 to 60 characters).
  Future<void> renameParked(String pinId, String title) => _run(() => _link.renameParked(pinId, title.trim()));

  /// Forgets a parked session, after the person confirmed: its conversation can no longer be woken.
  Future<void> forgetParked(String pinId) => _run(() => _link.forgetParked(pinId));

  static Future<T> _run<T>(Future<T> Function() command) async {
    try {
      return await command();
    } on LinkRefusal catch (r) {
      throw CommandFailure(failureOf(r.code));
    }
  }
}

/// Outcome of a deterministic worktree merge.
final class MergeOutcome {
  const MergeOutcome({required this.merged, required this.conflict, this.files = const [], this.message});

  final bool merged;
  final bool conflict;
  final List<String> files;
  final String? message;
}

/// What a refusal's code means to a person (04 §4.1, sysop-first-design §11).
CommandFailureKind failureOf(String code) => switch (code) {
  'read_only' => CommandFailureKind.readOnly,
  'approval_expired' || 'dialog_expired' => CommandFailureKind.expired,
  'no_such_approval' ||
  'already_decided' ||
  'no_such_question' ||
  'no_such_worktree' ||
  'no_such_pin' ||
  'no_such_automation' ||
  'no_such_note' => CommandFailureKind.gone,
  'step_up_required' => CommandFailureKind.stepUpNeeded,
  'sysop_down' => CommandFailureKind.sysopDown,
  'busy_tab' => CommandFailureKind.busy,
  'dialog_open' => CommandFailureKind.dialogOpen,
  'voice_unavailable' => CommandFailureKind.voiceUnavailable,
  'idempotency_conflict' => CommandFailureKind.duplicate,
  'stale_signature' => CommandFailureKind.clock,
  'bad_signature' => CommandFailureKind.badSignature,
  'unreachable' || 'closed' => CommandFailureKind.unreachable,
  'no_answer' => CommandFailureKind.unanswered,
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

  /// The box could not be reached: nothing was sent.
  unreachable,

  /// It was sent, and no answer came in time: the box may have done it.
  unanswered,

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
