import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import 'enums.dart';

part 'goal.freezed.dart';
part 'goal.g.dart';

/// What someone asked the sysop, and what it did (goal.schema.json).
@freezed
abstract class Goal with _$Goal {
  const factory Goal({
    required String goalId,

    /// Made on the phone for a goal it sent, so the optimistic record and the box's merge.
    String? clientId,
    required String text,
    @JsonKey(unknownEnumValue: GoalSource.unknown) required GoalSource source,

    /// The tab the goal names (point, then speak).
    String? targetAgentId,
    String? automationId,

    /// A timer run (1.15): the name of its schedule or trigger; absent on any other goal and from an older box.
    @JsonKey(includeIfNull: false) String? automationName,

    /// A timer run (1.15): which run of its automation this is, from 1.
    @JsonKey(includeIfNull: false) int? automationRun,
    @JsonKey(unknownEnumValue: GoalState.unknown) required GoalState state,
    @TimestampConverter() required DateTime createdAt,
    @NullableTimestampConverter() DateTime? endedAt,

    /// The sysop's last words on it.
    String? reply,

    /// 1.16: why a failed goal failed; absent on any other goal, on a failure without a code and from an older box.
    @JsonKey(includeIfNull: false, unknownEnumValue: GoalErrorCode.unknown) GoalErrorCode? errorCode,

    /// 1.17: when the sysop's model has quota again, beside [GoalErrorCode.brainQuota] only.
    @JsonKey(includeIfNull: false) @NullableTimestampConverter() DateTime? errorUntil,

    /// A timer run (1.15) that ended with nothing new: one short line, not a message for the user. Absent on any other goal.
    @JsonKey(includeIfNull: false) bool? quiet,

    /// A timer run (1.16) that ran late, after the sysop was down past its time. Absent on any other goal.
    @JsonKey(includeIfNull: false) bool? late,

    /// Oldest first.
    @Default(<Step>[]) List<Step> steps,
  }) = _Goal;

  const Goal._();

  factory Goal.fromJson(Map<String, Object?> json) => _$GoalFromJson(json);

  /// Queued, running or held (03 §3.5).
  bool get isLive => state == GoalState.queued || state == GoalState.running || state == GoalState.waiting;
}

/// One action of a goal (step.schema.json).
@freezed
abstract class Step with _$Step {
  const factory Step({
    required String stepId,
    required String goalId,

    /// The sysop's function (`run`, `read_tab`, …): an open set.
    required String fn,

    /// The action in words, as the Studio shows it.
    required String label,
    String? agentId,
    @JsonKey(unknownEnumValue: StepState.unknown) required StepState state,
    @TimestampConverter() required DateTime at,
  }) = _Step;

  factory Step.fromJson(Map<String, Object?> json) => _$StepFromJson(json);
}
