import 'package:freezed_annotation/freezed_annotation.dart';

import '../models/agent.dart';
import '../models/folder.dart';
import '../models/goal.dart';
import '../models/parked.dart';
import '../models/pending.dart';
import '../models/worktree.dart';
import 'payloads.dart';

part 'event_data.freezed.dart';

/// What an event says, one case per type of event.schema.json. A type this app does not know is an [UnknownEvent],
/// kept whole: it is stored and not shown (04 §4.5), never an error.
@Freezed(fromJson: false, toJson: false)
sealed class EventData with _$EventData {
  /// `agent.added`: a tab opened.
  const factory EventData.agentAdded(Agent agent) = AgentAdded;

  /// `agent.updated`: anything of a tab but its status changed; the whole agent.
  const factory EventData.agentUpdated(Agent agent) = AgentUpdated;

  /// `agent.status`.
  const factory EventData.agentStatus(AgentStatus status) = AgentStatusChanged;

  /// `agent.removed`: a tab closed.
  const factory EventData.agentRemoved(AgentRef agent) = AgentRemoved;

  /// `sysop.state`.
  const factory EventData.sysopState(SysopStatus status) = SysopStateChanged;

  /// `goal.created`: a goal was accepted.
  const factory EventData.goalCreated(Goal goal) = GoalCreated;

  /// `goal.started`.
  const factory EventData.goalStarted(GoalRef goal) = GoalStarted;

  /// `goal.step`: a step began or ended; the whole step, matched by its id.
  const factory EventData.goalStep(Step step) = GoalStepped;

  /// `goal.say`.
  const factory EventData.goalSay(GoalSaid said) = GoalSay;

  /// `goal.ended`.
  const factory EventData.goalEnded(GoalEnded ended) = GoalEndedEvent;

  /// `approval.pending`: an action is held for you.
  const factory EventData.approvalPending(Approval approval) = ApprovalPending;

  /// `approval.resolved`.
  const factory EventData.approvalResolved(ApprovalResolved resolved) = ApprovalResolvedEvent;

  /// `question.pending`: the sysop asks you.
  const factory EventData.questionPending(Question question) = QuestionPending;

  /// `question.resolved`.
  const factory EventData.questionResolved(QuestionResolved resolved) = QuestionResolvedEvent;

  /// `folder.updated`: a folder's facts changed, or a folder appeared; the whole folder (1.1).
  const factory EventData.folderUpdated(Folder folder) = FolderUpdated;

  /// `folder.removed` (1.1).
  const factory EventData.folderRemoved(FolderRef folder) = FolderRemoved;

  /// `worktree.updated`: a worktree was made or changed; the whole worktree (1.1).
  const factory EventData.worktreeUpdated(Worktree worktree) = WorktreeUpdated;

  /// `worktree.removed` (1.1).
  const factory EventData.worktreeRemoved(WorktreeRef worktree) = WorktreeRemoved;

  /// `parked.updated`: a session was parked, or a parked one changed; the whole parked session (1.1).
  const factory EventData.parkedUpdated(Parked parked) = ParkedUpdated;

  /// `parked.removed` (1.1).
  const factory EventData.parkedRemoved(ParkedRef parked) = ParkedRemoved;

  /// `agent.dialog.opened`: a structured dialog opened in a blocked tab (1.6).
  const factory EventData.agentDialogOpened(AgentDialogOpened opened) = AgentDialogOpenedEvent;

  /// `agent.dialog.resolved`: a structured dialog was resolved or dismissed (1.6).
  const factory EventData.agentDialogResolved(AgentDialogResolved resolved) = AgentDialogResolvedEvent;

  /// `agent.stalled`: a working tab showed zero progress for the stall threshold (1.6).
  const factory EventData.agentStalled(AgentStalled stalled) = AgentStalledEvent;

  /// `sysop.notify`: a notification from the sysop routed by the attention engine (1.6).
  const factory EventData.sysopNotify(SysopNotify notify) = SysopNotifyEvent;

  /// `box.theme`: the box's theme family changed (1.12).
  const factory EventData.boxTheme(BoxThemeChanged changed) = BoxThemeEvent;

  /// A type this app does not know: its name and its data, as they came.
  const factory EventData.unknown(String type, Map<String, Object?> data) = UnknownEvent;

  const EventData._();

  /// Reads the `data` of an event of [type].
  factory EventData.fromWire(String type, Map<String, Object?> data) => switch (type) {
    'agent.added' => EventData.agentAdded(Agent.fromJson(data)),
    'agent.updated' => EventData.agentUpdated(Agent.fromJson(data)),
    'agent.status' => EventData.agentStatus(AgentStatus.fromJson(data)),
    'agent.removed' => EventData.agentRemoved(AgentRef.fromJson(data)),
    'sysop.state' => EventData.sysopState(SysopStatus.fromJson(data)),
    'goal.created' => EventData.goalCreated(Goal.fromJson(data)),
    'goal.started' => EventData.goalStarted(GoalRef.fromJson(data)),
    'goal.step' => EventData.goalStep(Step.fromJson(data)),
    'goal.say' => EventData.goalSay(GoalSaid.fromJson(data)),
    'goal.ended' => EventData.goalEnded(GoalEnded.fromJson(data)),
    'approval.pending' => EventData.approvalPending(Approval.fromJson(data)),
    'approval.resolved' => EventData.approvalResolved(ApprovalResolved.fromJson(data)),
    'question.pending' => EventData.questionPending(Question.fromJson(data)),
    'question.resolved' => EventData.questionResolved(QuestionResolved.fromJson(data)),
    'folder.updated' => EventData.folderUpdated(Folder.fromJson(data)),
    'folder.removed' => EventData.folderRemoved(FolderRef.fromJson(data)),
    'worktree.updated' => EventData.worktreeUpdated(Worktree.fromJson(data)),
    'worktree.removed' => EventData.worktreeRemoved(WorktreeRef.fromJson(data)),
    'parked.updated' => EventData.parkedUpdated(Parked.fromJson(data)),
    'parked.removed' => EventData.parkedRemoved(ParkedRef.fromJson(data)),
    'agent.dialog.opened' => EventData.agentDialogOpened(AgentDialogOpened.fromJson(data)),
    'agent.dialog.resolved' => EventData.agentDialogResolved(AgentDialogResolved.fromJson(data)),
    'agent.stalled' => EventData.agentStalled(AgentStalled.fromJson(data)),
    'sysop.notify' => EventData.sysopNotify(SysopNotify.fromJson(data)),
    'box.theme' => EventData.boxTheme(BoxThemeChanged.fromJson(data)),
    _ => EventData.unknown(type, data),
  };

  /// The event's type on the wire.
  String get type => switch (this) {
    AgentAdded() => 'agent.added',
    AgentUpdated() => 'agent.updated',
    AgentStatusChanged() => 'agent.status',
    AgentRemoved() => 'agent.removed',
    SysopStateChanged() => 'sysop.state',
    GoalCreated() => 'goal.created',
    GoalStarted() => 'goal.started',
    GoalStepped() => 'goal.step',
    GoalSay() => 'goal.say',
    GoalEndedEvent() => 'goal.ended',
    ApprovalPending() => 'approval.pending',
    ApprovalResolvedEvent() => 'approval.resolved',
    QuestionPending() => 'question.pending',
    QuestionResolvedEvent() => 'question.resolved',
    FolderUpdated() => 'folder.updated',
    FolderRemoved() => 'folder.removed',
    WorktreeUpdated() => 'worktree.updated',
    WorktreeRemoved() => 'worktree.removed',
    ParkedUpdated() => 'parked.updated',
    ParkedRemoved() => 'parked.removed',
    AgentDialogOpenedEvent() => 'agent.dialog.opened',
    AgentDialogResolvedEvent() => 'agent.dialog.resolved',
    AgentStalledEvent() => 'agent.stalled',
    SysopNotifyEvent() => 'sysop.notify',
    BoxThemeEvent() => 'box.theme',
    UnknownEvent(:final type) => type,
  };

  /// The `data` on the wire.
  Map<String, Object?> toWire() => switch (this) {
    AgentAdded(:final agent) || AgentUpdated(:final agent) => agent.toJson(),
    AgentStatusChanged(:final status) => status.toJson(),
    AgentRemoved(:final agent) => agent.toJson(),
    SysopStateChanged(:final status) => status.toJson(),
    GoalCreated(:final goal) => goal.toJson(),
    GoalStarted(:final goal) => goal.toJson(),
    GoalStepped(:final step) => step.toJson(),
    GoalSay(:final said) => said.toJson(),
    GoalEndedEvent(:final ended) => ended.toJson(),
    ApprovalPending(:final approval) => approval.toJson(),
    ApprovalResolvedEvent(:final resolved) => resolved.toJson(),
    QuestionPending(:final question) => question.toJson(),
    QuestionResolvedEvent(:final resolved) => resolved.toJson(),
    FolderUpdated(:final folder) => folder.toJson(),
    FolderRemoved(:final folder) => folder.toJson(),
    WorktreeUpdated(:final worktree) => worktree.toJson(),
    WorktreeRemoved(:final worktree) => worktree.toJson(),
    ParkedUpdated(:final parked) => parked.toJson(),
    ParkedRemoved(:final parked) => parked.toJson(),
    AgentDialogOpenedEvent(:final opened) => opened.toJson(),
    AgentDialogResolvedEvent(:final resolved) => resolved.toJson(),
    AgentStalledEvent(:final stalled) => stalled.toJson(),
    SysopNotifyEvent(:final notify) => notify.toJson(),
    BoxThemeEvent(:final changed) => changed.toJson(),
    UnknownEvent(:final data) => data,
  };
}
