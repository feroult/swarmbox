import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../../router/routes.dart';
import '../domain/notification_item.dart';

/// Localized strings used by [diffSnapshotNotifications] and [mapSysopNotification], decoupled from `BuildContext` so
/// the mapper is pure Dart and directly unit-testable.
final class NotificationStrings {
  const NotificationStrings({
    required this.approvalTitle,
    required this.approvalForAgentTitle,
    required this.questionTitle,
    required this.blockedTitle,
    required this.blockedFallbackBody,
    required this.goalFinishedTitle,
    required this.goalFailedTitle,
    required this.sysopNoticeTitle,
    required this.denyLabel,
    required this.allowLabel,
  });

  final String approvalTitle;
  final String Function(String agent) approvalForAgentTitle;
  final String questionTitle;
  final String Function(String agent) blockedTitle;
  final String blockedFallbackBody;
  final String goalFinishedTitle;
  final String goalFailedTitle;
  final String Function(String box) sysopNoticeTitle;
  final String denyLabel;
  final String allowLabel;
}

/// Computes the local notifications to fire when the box moves from [previous] to [next]:
/// - new pending approvals (with Deny action; Allow opens the app for step-up);
/// - new open questions;
/// - agents that transitioned into [wire.AgentState.blocked];
/// - goals that transitioned from live to [wire.GoalState.done] or [wire.GoalState.failed].
///
/// Items already present in [previous] are never re-notified.
List<NotificationItem> diffSnapshotNotifications(
  wire.Snapshot previous,
  wire.Snapshot next, {
  required NotificationStrings strings,
}) {
  final items = <NotificationItem>[];
  final agentsById = {for (final a in next.agents) a.agentId: a};

  // 1. New pending approvals.
  final prevApprovalIds = {for (final a in previous.pending.approvals) a.approvalId};
  for (final approval in next.pending.approvals) {
    if (approval.state != wire.ApprovalState.pending) continue;
    if (prevApprovalIds.contains(approval.approvalId)) continue;
    final agentTitle = approval.agentId != null ? agentsById[approval.agentId!]?.title : null;
    final dedupeKey = 'approval:${approval.approvalId}';
    items.add(
      NotificationItem(
        id: notificationIdFor(dedupeKey),
        dedupeKey: dedupeKey,
        kind: NotificationKind.approval,
        urgency: NotificationUrgency.urgent,
        title: agentTitle != null ? strings.approvalForAgentTitle(agentTitle) : strings.approvalTitle,
        body: approval.text.trim().isNotEmpty ? approval.text.trim() : approval.action,
        route: Routes.sysopChat,
        approvalId: approval.approvalId,
        tag: dedupeKey,
      ),
    );
  }

  // 2. New open questions.
  final prevQuestionIds = {for (final q in previous.pending.questions) q.questionId};
  for (final question in next.pending.questions) {
    if (question.state != wire.QuestionState.pending) continue;
    if (prevQuestionIds.contains(question.questionId)) continue;
    final dedupeKey = 'question:${question.questionId}';
    items.add(
      NotificationItem(
        id: notificationIdFor(dedupeKey),
        dedupeKey: dedupeKey,
        kind: NotificationKind.question,
        urgency: NotificationUrgency.warn,
        title: strings.questionTitle,
        body: question.text.trim(),
        route: Routes.sysopChat,
        tag: dedupeKey,
      ),
    );
  }

  // 3. Agents newly entering the blocked state.
  final prevAgentStates = {for (final a in previous.agents) a.agentId: a.state};
  for (final agent in next.agents) {
    if (agent.state != wire.AgentState.blocked) continue;
    if (prevAgentStates[agent.agentId] == wire.AgentState.blocked) continue;
    final dedupeKey =
        'blocked:${agent.agentId}:${agent.dialog?.dialogId ?? agent.stateSince?.millisecondsSinceEpoch ?? 0}';
    items.add(
      NotificationItem(
        id: notificationIdFor(dedupeKey),
        dedupeKey: dedupeKey,
        kind: NotificationKind.blockedAgent,
        urgency: NotificationUrgency.warn,
        title: strings.blockedTitle(agent.title),
        body: _blockedBody(agent, strings.blockedFallbackBody),
        route: Routes.lens(agent.agentId),
        tag: 'blocked:${agent.agentId}',
      ),
    );
  }

  // 4. Goals transitioning from live to finished (done or failed).
  final prevGoalsById = {for (final g in previous.sysop?.goals ?? const <wire.Goal>[]) g.goalId: g};
  for (final goal in next.sysop?.goals ?? const <wire.Goal>[]) {
    if (goal.state != wire.GoalState.done && goal.state != wire.GoalState.failed) continue;
    final prevGoal = prevGoalsById[goal.goalId];
    if (prevGoal == null || !prevGoal.isLive) continue;
    final failed = goal.state == wire.GoalState.failed;
    final dedupeKey = 'goal:${goal.goalId}:${goal.state.name}';
    final reply = goal.reply?.trim();
    items.add(
      NotificationItem(
        id: notificationIdFor(dedupeKey),
        dedupeKey: dedupeKey,
        kind: NotificationKind.finishedGoal,
        urgency: failed ? NotificationUrgency.warn : NotificationUrgency.info,
        title: failed ? strings.goalFailedTitle : strings.goalFinishedTitle,
        body: (reply != null && reply.isNotEmpty) ? reply : goal.text.trim(),
        route: Routes.sysopChat,
        tag: 'goal:${goal.goalId}',
      ),
    );
  }

  return items;
}

/// Maps a live `sysop.notify` event to a [NotificationItem].
NotificationItem mapSysopNotification(
  SysopNotification event, {
  required String boxName,
  required NotificationStrings strings,
}) {
  final dedupeKey = 'notify:${event.seq}';
  final urgency = switch (event.notify.level) {
    wire.NotifyLevel.urgent => NotificationUrgency.urgent,
    wire.NotifyLevel.warn => NotificationUrgency.warn,
    wire.NotifyLevel.ok || wire.NotifyLevel.unknown => NotificationUrgency.info,
  };
  return NotificationItem(
    id: notificationIdFor(dedupeKey),
    dedupeKey: dedupeKey,
    kind: NotificationKind.sysopNotice,
    urgency: urgency,
    title: strings.sysopNoticeTitle(boxName),
    body: event.notify.text.trim(),
    route: Routes.sysopChat,
    tag: dedupeKey,
  );
}

String _blockedBody(wire.Agent agent, String fallback) {
  final dialog = agent.dialog;
  if (dialog != null) {
    final detail = dialog.detail?.trim();
    if (detail != null && detail.isNotEmpty) return detail;
    final title = dialog.title.trim();
    if (title.isNotEmpty) return title;
  }
  final msg = agent.message?.trim();
  if (msg != null && msg.isNotEmpty) return msg;
  final summary = agent.summary?.text.trim();
  if (summary != null && summary.isNotEmpty) return summary;
  return fallback;
}
