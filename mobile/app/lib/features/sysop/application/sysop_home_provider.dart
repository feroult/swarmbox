import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_clock.dart';
import '../../../core/connection/box_link.dart';
import '../../agents/application/agent_cards.dart';
import '../../agents/domain/agent_card.dart';
import '../../connection/application/connection_provider.dart';
import '../domain/sysop_home.dart';
import '../domain/turn.dart';

/// What you point at (ux §4). Until you choose, the target of the live goal is pointed at (screen 04: steering goes to
/// it); a tap points at another agent, a tap on the pointed one clears it.
sealed class PointChoice {
  const PointChoice();
}

/// Not chosen: the live goal's target.
final class FollowGoal extends PointChoice {
  const FollowGoal();
}

/// Chosen: an agent, or nothing ([agentId] null).
final class Chosen extends PointChoice {
  const Chosen(this.agentId);

  final String? agentId;
}

final pointedAgentProvider = NotifierProvider<PointedAgent, PointChoice>(PointedAgent.new);

class PointedAgent extends Notifier<PointChoice> {
  @override
  PointChoice build() => const FollowGoal();

  /// Points at [agentId], or clears it when it is the one pointed at now ([current]).
  void toggle(String agentId, {String? current}) => state = Chosen(current == agentId ? null : agentId);

  void clear() => state = const Chosen(null);
}

/// Before screen 04 has a box to show: the paired boxes still loading, no box (Connect), or a box not answered yet.
enum SysopStart { loading, noBox, reaching }

final sysopStartProvider = Provider<SysopStart>((ref) {
  if (!ref.watch(boxLinkSettledProvider)) return SysopStart.loading;
  return ref.watch(boxLinkProvider) == null ? SysopStart.noBox : SysopStart.reaching;
});

/// The linked box's name, while it has not answered yet.
final linkedBoxNameProvider = Provider<String?>((ref) => ref.watch(boxLinkProvider)?.meta.name);

/// Screen 04 from the linked box; null without one.
final sysopHomeProvider = Provider<SysopHome?>((ref) {
  final link = ref.watch(boxLinkProvider);
  final snapshot = ref.watch(boxSnapshotProvider).value;
  if (link == null || snapshot == null) return null;
  final cards = {for (final a in snapshot.agents) a.agentId: agentCard(a)};
  // The rail keeps the Studio's grouping: by folder, in the folders' order, then by tab (the design's 04).
  final folderOrder = {for (final (i, f) in snapshot.folders.indexed) f.folderId: i};
  int folderOf(wire.Agent a) => folderOrder[a.folderId] ?? folderOrder.length;
  final railAgents = [
    for (final a in snapshot.agents)
      if (a.kind != wire.AgentKind.shell) a,
  ]..sort((a, b) => folderOf(a) != folderOf(b) ? folderOf(a).compareTo(folderOf(b)) : a.index.compareTo(b.index));
  final goals = snapshot.sysop?.goals ?? const <wire.Goal>[];
  final liveTarget = goals.where((g) => g.isLive).lastOrNull?.targetAgentId;
  final pointedId = switch (ref.watch(pointedAgentProvider)) {
    FollowGoal() => liveTarget,
    Chosen(:final agentId) => agentId,
  };
  final status = ref.watch(boxLinkStatusProvider).value ?? link.status;
  return SysopHome(
    boxName: link.meta.name,
    agents: [for (final a in railAgents) cards[a.agentId]!],
    turns: [for (final g in goals) _turn(g, snapshot, cards)],
    hasSysop: snapshot.sysop != null,
    mark: switch (link.kind) {
      LinkKind.box => SourceMark.none,
      LinkKind.demo => SourceMark.demo,
      LinkKind.studio => SourceMark.readOnly,
    },
    // An agent that is gone is no longer pointed at.
    pointed: pointedId == null ? null : cards[pointedId],
    link: healthOf(status.health),
    lastLive: status.lastLive,
  );
});

/// How long a held action or a question still has, in the box's time; null without a deadline. Zero when it is past.
final timeLeftProvider = Provider.family<Duration?, DateTime?>((ref, deadline) {
  if (deadline == null) return null;
  final left = deadline.difference(ref.watch(boxNowProvider));
  return left.isNegative ? Duration.zero : left;
});

/// What a person does on screen 04.
final sysopCommandsProvider = Provider<SysopCommands>(SysopCommands.new);

class SysopCommands {
  SysopCommands(this._ref);

  final Ref _ref;

  BoxLink get _link => _ref.read(boxLinkProvider) ?? (throw StateError('no box'));

  /// Allows or cancels a held action. Throws a [CommandFailure] the screen can say.
  Future<void> decide(String approvalId, {required bool allow}) async {
    try {
      await _link.decide(approvalId, allow: allow);
    } on LinkRefusal catch (r) {
      throw CommandFailure(switch (r.code) {
        'read_only' => CommandFailureKind.readOnly,
        'approval_expired' => CommandFailureKind.expired,
        'no_such_approval' || 'already_decided' => CommandFailureKind.gone,
        _ => CommandFailureKind.refused,
      });
    }
  }
}

enum CommandFailureKind {
  /// Its time ran out before the decision.
  expired,

  /// It was decided elsewhere, or is no longer there.
  gone,

  /// The box said no.
  refused,

  /// This view of the box only reads it.
  readOnly,
}

/// A command that did not go through, as the screen says it.
final class CommandFailure implements Exception {
  const CommandFailure(this.kind);

  final CommandFailureKind kind;
}

Turn _turn(wire.Goal g, wire.Snapshot s, Map<String, AgentCard> cards) {
  final approval = s.pending.approvals.where((a) => a.goalId == g.goalId).firstOrNull;
  final question = s.pending.questions.where((q) => q.goalId == g.goalId).firstOrNull;
  return Turn(
    goalId: g.goalId,
    text: g.text,
    origin: switch (g.source) {
      wire.GoalSource.voice || wire.GoalSource.appVoice => GoalOrigin.voice,
      wire.GoalSource.app || wire.GoalSource.appExplain => GoalOrigin.typed,
      wire.GoalSource.web || wire.GoalSource.panel => GoalOrigin.studio,
      wire.GoalSource.cockpit => GoalOrigin.cockpit,
      wire.GoalSource.cli => GoalOrigin.cli,
      wire.GoalSource.agent => GoalOrigin.agent,
      wire.GoalSource.schedule => GoalOrigin.schedule,
      wire.GoalSource.trigger => GoalOrigin.trigger,
      wire.GoalSource.other || wire.GoalSource.unknown => GoalOrigin.other,
    },
    createdAt: g.createdAt,
    live: g.isLive,
    steps: [
      for (final step in g.steps)
        StepLine(step.label, switch (step.state) {
          wire.StepState.ok => StepMark.done,
          wire.StepState.running || wire.StepState.unknown => StepMark.live,
          wire.StepState.failed => StepMark.failed,
        }),
    ],
    target: g.targetAgentId == null ? null : cards[g.targetAgentId],
    reply: g.reply,
    held: approval == null
        ? null
        : HeldAction(
            approvalId: approval.approvalId,
            countdown: approval.mode == wire.ApprovalMode.countdown,
            risk: switch (approval.risk) {
              wire.Risk.low => Risk.low,
              wire.Risk.medium => Risk.medium,
              wire.Risk.high => Risk.high,
              wire.Risk.unknown => Risk.unknown,
            },
            reasons: approval.reasons,
            text: approval.text,
            agentTitle: approval.agentId == null ? null : cards[approval.agentId]?.title,
            deadline: approval.deadline,
          ),
    question: question == null
        ? null
        : SysopQuestion(
            questionId: question.questionId,
            text: question.text,
            options: question.options,
            deadline: question.deadline,
          ),
  );
}
