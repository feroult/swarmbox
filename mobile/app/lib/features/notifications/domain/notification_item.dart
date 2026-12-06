import 'package:flutter/foundation.dart';

/// Which kind of box event produced a local notification (mobile plan M26).
enum NotificationKind {
  /// A held action waiting for Allow / Deny.
  approval,

  /// A question from the sysop.
  question,

  /// An agent that entered the blocked state (waiting on its own dialog).
  blockedAgent,

  /// A sysop goal that finished (done or failed).
  finishedGoal,

  /// A live `sysop.notify` notice routed by the attention engine.
  sysopNotice,
}

/// Urgency level mapped to platform channels (`info`, `warn`, `urgent`).
enum NotificationUrgency { info, warn, urgent }

/// The OS or browser permission state for local notifications.
enum NotificationPermission {
  /// Not yet checked.
  unknown,

  /// Permission has not been requested yet; ask in context, never on launch.
  notDetermined,

  /// Notifications are allowed.
  granted,

  /// Notifications were denied (on mobile, open system settings to re-enable).
  denied,

  /// This platform or browser has no notification API.
  unsupported,
}

/// Per-kind notification switches stored on this device.
@immutable
final class NotificationPrefs {
  const NotificationPrefs({
    this.approvals = true,
    this.questions = true,
    this.blockedAgents = true,
    this.finishedGoals = true,
    this.sysopNotices = true,
  });

  factory NotificationPrefs.fromJson(Map<String, Object?> json) => NotificationPrefs(
    approvals: json['approvals'] as bool? ?? true,
    questions: json['questions'] as bool? ?? true,
    blockedAgents: json['blockedAgents'] as bool? ?? true,
    finishedGoals: json['finishedGoals'] as bool? ?? true,
    sysopNotices: json['sysopNotices'] as bool? ?? true,
  );

  final bool approvals;
  final bool questions;
  final bool blockedAgents;
  final bool finishedGoals;
  final bool sysopNotices;

  bool isEnabled(NotificationKind kind) => switch (kind) {
    NotificationKind.approval => approvals,
    NotificationKind.question => questions,
    NotificationKind.blockedAgent => blockedAgents,
    NotificationKind.finishedGoal => finishedGoals,
    NotificationKind.sysopNotice => sysopNotices,
  };

  NotificationPrefs withKind(NotificationKind kind, {required bool enabled}) => switch (kind) {
    NotificationKind.approval => NotificationPrefs(
      approvals: enabled,
      questions: questions,
      blockedAgents: blockedAgents,
      finishedGoals: finishedGoals,
      sysopNotices: sysopNotices,
    ),
    NotificationKind.question => NotificationPrefs(
      approvals: approvals,
      questions: enabled,
      blockedAgents: blockedAgents,
      finishedGoals: finishedGoals,
      sysopNotices: sysopNotices,
    ),
    NotificationKind.blockedAgent => NotificationPrefs(
      approvals: approvals,
      questions: questions,
      blockedAgents: enabled,
      finishedGoals: finishedGoals,
      sysopNotices: sysopNotices,
    ),
    NotificationKind.finishedGoal => NotificationPrefs(
      approvals: approvals,
      questions: questions,
      blockedAgents: blockedAgents,
      finishedGoals: enabled,
      sysopNotices: sysopNotices,
    ),
    NotificationKind.sysopNotice => NotificationPrefs(
      approvals: approvals,
      questions: questions,
      blockedAgents: blockedAgents,
      finishedGoals: finishedGoals,
      sysopNotices: enabled,
    ),
  };

  Map<String, bool> toJson() => {
    'approvals': approvals,
    'questions': questions,
    'blockedAgents': blockedAgents,
    'finishedGoals': finishedGoals,
    'sysopNotices': sysopNotices,
  };

  @override
  bool operator ==(Object other) =>
      other is NotificationPrefs &&
      other.approvals == approvals &&
      other.questions == questions &&
      other.blockedAgents == blockedAgents &&
      other.finishedGoals == finishedGoals &&
      other.sysopNotices == sysopNotices;

  @override
  int get hashCode => Object.hash(approvals, questions, blockedAgents, finishedGoals, sysopNotices);
}

/// A local notification ready to be shown by the platform driver.
@immutable
final class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.dedupeKey,
    required this.kind,
    required this.urgency,
    required this.title,
    required this.body,
    required this.route,
    this.approvalId,
    this.tag,
  });

  /// Stable positive 31-bit integer id derived from [dedupeKey].
  final int id;

  /// Unique key for deduplication and browser notification tagging.
  final String dedupeKey;

  final NotificationKind kind;
  final NotificationUrgency urgency;
  final String title;
  final String body;

  /// Deep-link route opened when the notification (or Allow) is tapped.
  final String route;

  /// Present on [NotificationKind.approval] so the platform can offer a Deny action.
  final String? approvalId;

  /// Optional grouping/replacement tag.
  final String? tag;

  @override
  bool operator ==(Object other) =>
      other is NotificationItem &&
      other.id == id &&
      other.dedupeKey == dedupeKey &&
      other.kind == kind &&
      other.urgency == urgency &&
      other.title == title &&
      other.body == body &&
      other.route == route &&
      other.approvalId == approvalId &&
      other.tag == tag;

  @override
  int get hashCode => Object.hash(id, dedupeKey, kind, urgency, title, body, route, approvalId, tag);
}

/// A user interaction with a delivered notification: either tapping it (deep link) or tapping Deny on an approval.
@immutable
final class NotificationActionEvent {
  const NotificationActionEvent({required this.route, this.approvalId, this.isDeny = false});

  final String route;
  final String? approvalId;

  /// True when the person tapped the Deny action on an approval notification (safe without step-up).
  /// Allow is never silent because of step-up: it opens the app to [route].
  final bool isDeny;

  @override
  bool operator ==(Object other) =>
      other is NotificationActionEvent &&
      other.route == route &&
      other.approvalId == approvalId &&
      other.isDeny == isDeny;

  @override
  int get hashCode => Object.hash(route, approvalId, isDeny);
}

/// Deterministic positive 31-bit FNV-1a hash so the same [dedupeKey] always gets the same notification id.
int notificationIdFor(String dedupeKey) {
  var hash = 0x811c9dc5;
  for (final codeUnit in dedupeKey.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash == 0 ? 1 : hash;
}
