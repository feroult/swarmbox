import 'package:freezed_annotation/freezed_annotation.dart';

import '../models/dialog.dart';
import '../models/enums.dart';
import '../wire/converters.dart';

part 'payloads.freezed.dart';
part 'payloads.g.dart';

// The `data` of the events that do not carry a whole model (event.schema.json).

/// `agent.status`: the OSC 7501 status changed.
@freezed
abstract class AgentStatus with _$AgentStatus {
  const factory AgentStatus({
    required String agentId,
    @JsonKey(unknownEnumValue: AgentState.unknown) required AgentState state,
    int? progress,
    String? message,
    String? blockedKind,

    /// While idle: how many things the turn left running (1.7).
    int? background,
    @NullableTimestampConverter() DateTime? since,
  }) = _AgentStatus;

  factory AgentStatus.fromJson(Map<String, Object?> json) => _$AgentStatusFromJson(json);
}

/// `agent.removed`: a tab closed.
@freezed
abstract class AgentRef with _$AgentRef {
  const factory AgentRef({required String agentId}) = _AgentRef;

  factory AgentRef.fromJson(Map<String, Object?> json) => _$AgentRefFromJson(json);
}

/// `folder.removed`: no tab, worktree or parked session is in it any more (1.1).
@freezed
abstract class FolderRef with _$FolderRef {
  const factory FolderRef({required String folderId}) = _FolderRef;

  factory FolderRef.fromJson(Map<String, Object?> json) => _$FolderRefFromJson(json);
}

/// `worktree.removed`: a worktree was merged or dropped (1.1).
@freezed
abstract class WorktreeRef with _$WorktreeRef {
  const factory WorktreeRef({required String worktreeId}) = _WorktreeRef;

  factory WorktreeRef.fromJson(Map<String, Object?> json) => _$WorktreeRefFromJson(json);
}

/// `parked.removed`: a parked session was woken or dropped (1.1).
@freezed
abstract class ParkedRef with _$ParkedRef {
  const factory ParkedRef({required String pinId}) = _ParkedRef;

  factory ParkedRef.fromJson(Map<String, Object?> json) => _$ParkedRefFromJson(json);
}

/// `sysop.state`: the sysop's state changed (its goals come as goal events).
@freezed
abstract class SysopStatus with _$SysopStatus {
  const factory SysopStatus({
    required bool up,
    @JsonKey(unknownEnumValue: BusState.unknown) required BusState bus,
    @JsonKey(unknownEnumValue: SysopState.unknown) required SysopState state,
    required String sentence,
    @JsonKey(unknownEnumValue: Autonomy.unknown) required Autonomy autonomy,
    required int queueLen,
  }) = _SysopStatus;

  factory SysopStatus.fromJson(Map<String, Object?> json) => _$SysopStatusFromJson(json);
}

/// `goal.started`.
@freezed
abstract class GoalRef with _$GoalRef {
  const factory GoalRef({required String goalId}) = _GoalRef;

  factory GoalRef.fromJson(Map<String, Object?> json) => _$GoalRefFromJson(json);
}

/// `goal.say`: the sysop said something.
@freezed
abstract class GoalSaid with _$GoalSaid {
  const factory GoalSaid({required String goalId, required String text}) = _GoalSaid;

  factory GoalSaid.fromJson(Map<String, Object?> json) => _$GoalSaidFromJson(json);
}

/// `goal.ended`.
@freezed
abstract class GoalEnded with _$GoalEnded {
  const factory GoalEnded({
    required String goalId,
    @JsonKey(unknownEnumValue: GoalState.unknown) required GoalState state,
    String? reply,

    /// 1.15: a timer run that ended with nothing new (Goal.quiet); absent on any other goal.
    @JsonKey(includeIfNull: false) bool? quiet,

    /// 1.16: why it failed (Goal.errorCode); absent unless it failed with a code.
    @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,

    /// 1.17: when the model has quota again (Goal.errorUntil); beside brainQuota only.
    @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,
  }) = _GoalEnded;

  factory GoalEnded.fromJson(Map<String, Object?> json) => _$GoalEndedFromJson(json);
}

/// `approval.resolved`: decided, or expired.
@freezed
abstract class ApprovalResolved with _$ApprovalResolved {
  const factory ApprovalResolved({
    required String approvalId,
    @JsonKey(unknownEnumValue: ApprovalState.unknown) required ApprovalState state,

    /// A device id, or `panel` for the Studio.
    String? decidedBy,
  }) = _ApprovalResolved;

  factory ApprovalResolved.fromJson(Map<String, Object?> json) => _$ApprovalResolvedFromJson(json);
}

/// `question.resolved`: answered, or expired.
@freezed
abstract class QuestionResolved with _$QuestionResolved {
  const factory QuestionResolved({
    required String questionId,
    @JsonKey(unknownEnumValue: QuestionState.unknown) required QuestionState state,
    String? answer,
  }) = _QuestionResolved;

  factory QuestionResolved.fromJson(Map<String, Object?> json) => _$QuestionResolvedFromJson(json);
}

/// `agent.dialog.opened`: a structured dialog opened in a blocked tab (1.6).
@freezed
abstract class AgentDialogOpened with _$AgentDialogOpened {
  const factory AgentDialogOpened({required String agentId, required DialogDescriptor dialog}) = _AgentDialogOpened;

  factory AgentDialogOpened.fromJson(Map<String, Object?> json) => _$AgentDialogOpenedFromJson(json);
}

/// `agent.dialog.resolved`: a structured dialog was resolved or dismissed (1.6).
@freezed
abstract class AgentDialogResolved with _$AgentDialogResolved {
  const factory AgentDialogResolved({required String agentId, required String dialogId, String? optionId, String? by}) =
      _AgentDialogResolved;

  factory AgentDialogResolved.fromJson(Map<String, Object?> json) => _$AgentDialogResolvedFromJson(json);
}

/// `agent.stalled`: a working tab showed zero progress for the stall threshold (1.6).
@freezed
abstract class AgentStalled with _$AgentStalled {
  const factory AgentStalled({required String agentId, required int silentForS, String? lastActivity}) = _AgentStalled;

  factory AgentStalled.fromJson(Map<String, Object?> json) => _$AgentStalledFromJson(json);
}

/// `box.theme`: the Studio's or the cockpit's theme family changed (1.12).
@freezed
abstract class BoxThemeChanged with _$BoxThemeChanged {
  const factory BoxThemeChanged({@JsonKey(unknownEnumValue: BoxTheme.unknown) required BoxTheme theme}) =
      _BoxThemeChanged;

  factory BoxThemeChanged.fromJson(Map<String, Object?> json) => _$BoxThemeChangedFromJson(json);
}

/// `sysop.notify`: a notification from the sysop routed by the attention engine (1.6).
@freezed
abstract class SysopNotify with _$SysopNotify {
  const factory SysopNotify({
    required String text,
    @JsonKey(unknownEnumValue: NotifyLevel.unknown) required NotifyLevel level,
    @JsonKey(unknownEnumValue: AttentionSeverity.unknown) required AttentionSeverity severity,
  }) = _SysopNotify;

  factory SysopNotify.fromJson(Map<String, Object?> json) => _$SysopNotifyFromJson(json);
}
