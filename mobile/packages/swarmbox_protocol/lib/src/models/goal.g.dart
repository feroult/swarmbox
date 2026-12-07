// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'goal.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Goal _$GoalFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_Goal',
  json,
  ($checkedConvert) {
    final val = _Goal(
      goalId: $checkedConvert('goal_id', (v) => v as String),
      clientId: $checkedConvert('client_id', (v) => v as String?),
      text: $checkedConvert('text', (v) => v as String),
      source: $checkedConvert('source', (v) => $enumDecode(_$GoalSourceEnumMap, v, unknownValue: GoalSource.unknown)),
      targetAgentId: $checkedConvert('target_agent_id', (v) => v as String?),
      automationId: $checkedConvert('automation_id', (v) => v as String?),
      automationName: $checkedConvert('automation_name', (v) => v as String?),
      automationRun: $checkedConvert('automation_run', (v) => (v as num?)?.toInt()),
      state: $checkedConvert('state', (v) => $enumDecode(_$GoalStateEnumMap, v, unknownValue: GoalState.unknown)),
      createdAt: $checkedConvert('created_at', (v) => const TimestampConverter().fromJson(v as String)),
      endedAt: $checkedConvert('ended_at', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      reply: $checkedConvert('reply', (v) => v as String?),
      errorCode: $checkedConvert(
        'error_code',
        (v) => $enumDecodeNullable(_$GoalErrorCodeEnumMap, v, unknownValue: GoalErrorCode.unknown),
      ),
      errorUntil: $checkedConvert('error_until', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      quiet: $checkedConvert('quiet', (v) => v as bool?),
      late: $checkedConvert('late', (v) => v as bool?),
      steps: $checkedConvert(
        'steps',
        (v) => (v as List<dynamic>?)?.map((e) => Step.fromJson(e as Map<String, dynamic>)).toList() ?? const <Step>[],
      ),
    );
    return val;
  },
  fieldKeyMap: const {
    'goalId': 'goal_id',
    'clientId': 'client_id',
    'targetAgentId': 'target_agent_id',
    'automationId': 'automation_id',
    'automationName': 'automation_name',
    'automationRun': 'automation_run',
    'createdAt': 'created_at',
    'endedAt': 'ended_at',
    'errorCode': 'error_code',
    'errorUntil': 'error_until',
  },
);

Map<String, dynamic> _$GoalToJson(_Goal instance) => <String, dynamic>{
  'goal_id': instance.goalId,
  'client_id': instance.clientId,
  'text': instance.text,
  'source': _$GoalSourceEnumMap[instance.source]!,
  'target_agent_id': instance.targetAgentId,
  'automation_id': instance.automationId,
  'automation_name': ?instance.automationName,
  'automation_run': ?instance.automationRun,
  'state': _$GoalStateEnumMap[instance.state]!,
  'created_at': const TimestampConverter().toJson(instance.createdAt),
  'ended_at': const NullableTimestampConverter().toJson(instance.endedAt),
  'reply': instance.reply,
  'error_code': ?_$GoalErrorCodeEnumMap[instance.errorCode],
  'error_until': ?const NullableTimestampConverter().toJson(instance.errorUntil),
  'quiet': ?instance.quiet,
  'late': ?instance.late,
  'steps': instance.steps.map((e) => e.toJson()).toList(),
};

const _$GoalSourceEnumMap = {
  GoalSource.app: 'app',
  GoalSource.appVoice: 'app.voice',
  GoalSource.appExplain: 'app.explain',
  GoalSource.web: 'web',
  GoalSource.panel: 'panel',
  GoalSource.cockpit: 'cockpit',
  GoalSource.voice: 'voice',
  GoalSource.cli: 'cli',
  GoalSource.agent: 'agent',
  GoalSource.schedule: 'schedule',
  GoalSource.trigger: 'trigger',
  GoalSource.other: 'other',
  GoalSource.unknown: 'unknown',
};

const _$GoalStateEnumMap = {
  GoalState.queued: 'queued',
  GoalState.running: 'running',
  GoalState.waiting: 'waiting',
  GoalState.done: 'done',
  GoalState.failed: 'failed',
  GoalState.stopped: 'stopped',
  GoalState.unknown: 'unknown',
};

const _$GoalErrorCodeEnumMap = {
  GoalErrorCode.lost: 'lost',
  GoalErrorCode.queueFull: 'queue_full',
  GoalErrorCode.serviceStopped: 'service_stopped',
  GoalErrorCode.diskFull: 'disk_full',
  GoalErrorCode.internal: 'internal',
  GoalErrorCode.brainLogin: 'brain_login',
  GoalErrorCode.brainQuota: 'brain_quota',
  GoalErrorCode.brainOverloaded: 'brain_overloaded',
  GoalErrorCode.brainTimeout: 'brain_timeout',
  GoalErrorCode.brainExit: 'brain_exit',
  GoalErrorCode.brainError: 'brain_error',
  GoalErrorCode.incomplete: 'incomplete',
  GoalErrorCode.unknown: 'unknown',
};

_Step _$StepFromJson(Map<String, dynamic> json) => $checkedCreate('_Step', json, ($checkedConvert) {
  final val = _Step(
    stepId: $checkedConvert('step_id', (v) => v as String),
    goalId: $checkedConvert('goal_id', (v) => v as String),
    fn: $checkedConvert('fn', (v) => v as String),
    label: $checkedConvert('label', (v) => v as String),
    agentId: $checkedConvert('agent_id', (v) => v as String?),
    state: $checkedConvert('state', (v) => $enumDecode(_$StepStateEnumMap, v, unknownValue: StepState.unknown)),
    at: $checkedConvert('at', (v) => const TimestampConverter().fromJson(v as String)),
  );
  return val;
}, fieldKeyMap: const {'stepId': 'step_id', 'goalId': 'goal_id', 'agentId': 'agent_id'});

Map<String, dynamic> _$StepToJson(_Step instance) => <String, dynamic>{
  'step_id': instance.stepId,
  'goal_id': instance.goalId,
  'fn': instance.fn,
  'label': instance.label,
  'agent_id': instance.agentId,
  'state': _$StepStateEnumMap[instance.state]!,
  'at': const TimestampConverter().toJson(instance.at),
};

const _$StepStateEnumMap = {
  StepState.running: 'running',
  StepState.ok: 'ok',
  StepState.failed: 'failed',
  StepState.unknown: 'unknown',
};
