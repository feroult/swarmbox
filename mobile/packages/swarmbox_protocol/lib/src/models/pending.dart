import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import 'enums.dart';

part 'pending.freezed.dart';
part 'pending.g.dart';

/// An action of the sysop held for you (approval.schema.json).
@freezed
abstract class Approval with _$Approval {
  const factory Approval({
    required String approvalId,
    required String goalId,
    String? agentId,
    @JsonKey(unknownEnumValue: ApprovalMode.unknown) required ApprovalMode mode,
    @JsonKey(unknownEnumValue: Risk.unknown) required Risk risk,
    @Default(<String>[]) List<String> reasons,

    /// The kind of action held (`run`, `input`, `close_tab`, …): an open set.
    required String action,

    /// The whole action, exactly: what Allow lets happen.
    required String text,
    @NullableTimestampConverter() DateTime? deadline,
    @JsonKey(unknownEnumValue: ApprovalState.unknown) required ApprovalState state,
  }) = _Approval;

  factory Approval.fromJson(Map<String, Object?> json) => _$ApprovalFromJson(json);
}

/// The sysop asks you (question.schema.json): options to pick, or none for an answer in words.
@freezed
abstract class Question with _$Question {
  const factory Question({
    required String questionId,
    required String goalId,
    required String text,
    @Default(<String>[]) List<String> options,
    @NullableTimestampConverter() DateTime? deadline,
    @JsonKey(unknownEnumValue: QuestionState.unknown) required QuestionState state,
    String? answer,
  }) = _Question;

  factory Question.fromJson(Map<String, Object?> json) => _$QuestionFromJson(json);
}

/// What waits for you: pending approvals and questions.
@freezed
abstract class Pending with _$Pending {
  const factory Pending({
    @Default(<Approval>[]) List<Approval> approvals,
    @Default(<Question>[]) List<Question> questions,
  }) = _Pending;

  factory Pending.fromJson(Map<String, Object?> json) => _$PendingFromJson(json);
}
