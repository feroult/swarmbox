import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_clock.dart';
import '../../../core/connection/box_link.dart';
import '../../agents/application/agent_cards.dart';
import '../../agents/domain/agent_card.dart';
import '../domain/sysop_home.dart';
import '../domain/turn.dart';

/// The agent you point at (ux §4: a tap points, a tap again clears): its tab address, or null.
final pointedAgentProvider = NotifierProvider<PointedAgent, String?>(PointedAgent.new);

class PointedAgent extends Notifier<String?> {
  @override
  String? build() => null;

  /// Points at [agentId], or clears it when it is the one pointed at.
  void toggle(String agentId) => state = state == agentId ? null : agentId;

  void clear() => state = null;
}

/// Screen 04 from the linked box; null without one.
final sysopHomeProvider = Provider<SysopHome?>((ref) {
  final link = ref.watch(boxLinkProvider);
  final snapshot = ref.watch(boxSnapshotProvider).value;
  if (link == null || snapshot == null) return null;
  final cards = {for (final a in snapshot.agents) a.agentId: agentCard(a)};
  final pointedId = ref.watch(pointedAgentProvider);
  return SysopHome(
    boxName: link.meta.name,
    agents: [
      for (final a in snapshot.agents)
        if (a.kind != wire.AgentKind.shell) cards[a.agentId]!,
    ],
    turns: [for (final g in snapshot.sysop?.goals ?? const <wire.Goal>[]) _turn(g, snapshot, cards)],
    hasSysop: snapshot.sysop != null,
    // An agent that is gone is no longer pointed at.
    pointed: pointedId == null ? null : cards[pointedId],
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

  /// Allows or cancels a held action.
  Future<void> decide(String approvalId, {required bool allow}) => _link.decide(approvalId, allow: allow);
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
