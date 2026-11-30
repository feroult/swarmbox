// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'pending.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Approval _$ApprovalFromJson(Map<String, dynamic> json) => $checkedCreate('_Approval', json, ($checkedConvert) {
  final val = _Approval(
    approvalId: $checkedConvert('approval_id', (v) => v as String),
    goalId: $checkedConvert('goal_id', (v) => v as String),
    agentId: $checkedConvert('agent_id', (v) => v as String?),
    mode: $checkedConvert('mode', (v) => $enumDecode(_$ApprovalModeEnumMap, v, unknownValue: ApprovalMode.unknown)),
    risk: $checkedConvert('risk', (v) => $enumDecode(_$RiskEnumMap, v, unknownValue: Risk.unknown)),
    reasons: $checkedConvert(
      'reasons',
      (v) => (v as List<dynamic>?)?.map((e) => e as String).toList() ?? const <String>[],
    ),
    action: $checkedConvert('action', (v) => v as String),
    text: $checkedConvert('text', (v) => v as String),
    deadline: $checkedConvert('deadline', (v) => const NullableTimestampConverter().fromJson(v as String?)),
    state: $checkedConvert('state', (v) => $enumDecode(_$ApprovalStateEnumMap, v, unknownValue: ApprovalState.unknown)),
  );
  return val;
}, fieldKeyMap: const {'approvalId': 'approval_id', 'goalId': 'goal_id', 'agentId': 'agent_id'});

Map<String, dynamic> _$ApprovalToJson(_Approval instance) => <String, dynamic>{
  'approval_id': instance.approvalId,
  'goal_id': instance.goalId,
  'agent_id': instance.agentId,
  'mode': _$ApprovalModeEnumMap[instance.mode]!,
  'risk': _$RiskEnumMap[instance.risk]!,
  'reasons': instance.reasons,
  'action': instance.action,
  'text': instance.text,
  'deadline': const NullableTimestampConverter().toJson(instance.deadline),
  'state': _$ApprovalStateEnumMap[instance.state]!,
};

const _$ApprovalModeEnumMap = {
  ApprovalMode.approval: 'approval',
  ApprovalMode.countdown: 'countdown',
  ApprovalMode.unknown: 'unknown',
};

const _$RiskEnumMap = {Risk.low: 'low', Risk.medium: 'medium', Risk.high: 'high', Risk.unknown: 'unknown'};

const _$ApprovalStateEnumMap = {
  ApprovalState.pending: 'pending',
  ApprovalState.allowed: 'allowed',
  ApprovalState.cancelled: 'cancelled',
  ApprovalState.expired: 'expired',
  ApprovalState.unknown: 'unknown',
};

_Question _$QuestionFromJson(Map<String, dynamic> json) => $checkedCreate('_Question', json, ($checkedConvert) {
  final val = _Question(
    questionId: $checkedConvert('question_id', (v) => v as String),
    goalId: $checkedConvert('goal_id', (v) => v as String),
    text: $checkedConvert('text', (v) => v as String),
    options: $checkedConvert(
      'options',
      (v) => (v as List<dynamic>?)?.map((e) => e as String).toList() ?? const <String>[],
    ),
    deadline: $checkedConvert('deadline', (v) => const NullableTimestampConverter().fromJson(v as String?)),
    state: $checkedConvert('state', (v) => $enumDecode(_$QuestionStateEnumMap, v, unknownValue: QuestionState.unknown)),
    answer: $checkedConvert('answer', (v) => v as String?),
  );
  return val;
}, fieldKeyMap: const {'questionId': 'question_id', 'goalId': 'goal_id'});

Map<String, dynamic> _$QuestionToJson(_Question instance) => <String, dynamic>{
  'question_id': instance.questionId,
  'goal_id': instance.goalId,
  'text': instance.text,
  'options': instance.options,
  'deadline': const NullableTimestampConverter().toJson(instance.deadline),
  'state': _$QuestionStateEnumMap[instance.state]!,
  'answer': instance.answer,
};

const _$QuestionStateEnumMap = {
  QuestionState.pending: 'pending',
  QuestionState.answered: 'answered',
  QuestionState.expired: 'expired',
  QuestionState.unknown: 'unknown',
};

_Pending _$PendingFromJson(Map<String, dynamic> json) => $checkedCreate('_Pending', json, ($checkedConvert) {
  final val = _Pending(
    approvals: $checkedConvert(
      'approvals',
      (v) =>
          (v as List<dynamic>?)?.map((e) => Approval.fromJson(e as Map<String, dynamic>)).toList() ??
          const <Approval>[],
    ),
    questions: $checkedConvert(
      'questions',
      (v) =>
          (v as List<dynamic>?)?.map((e) => Question.fromJson(e as Map<String, dynamic>)).toList() ??
          const <Question>[],
    ),
  );
  return val;
});

Map<String, dynamic> _$PendingToJson(_Pending instance) => <String, dynamic>{
  'approvals': instance.approvals.map((e) => e.toJson()).toList(),
  'questions': instance.questions.map((e) => e.toJson()).toList(),
};
