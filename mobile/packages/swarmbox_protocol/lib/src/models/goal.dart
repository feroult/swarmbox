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
    @JsonKey(unknownEnumValue: GoalState.unknown) required GoalState state,
    @TimestampConverter() required DateTime createdAt,
    @NullableTimestampConverter() DateTime? endedAt,

    /// The sysop's last words on it.
    String? reply,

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
