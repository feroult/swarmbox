// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'agent.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Agent _$AgentFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_Agent',
  json,
  ($checkedConvert) {
    final val = _Agent(
      agentId: $checkedConvert('agent_id', (v) => v as String),
      index: $checkedConvert('index', (v) => (v as num).toInt()),
      title: $checkedConvert('title', (v) => v as String),
      kind: $checkedConvert('kind', (v) => $enumDecode(_$AgentKindEnumMap, v, unknownValue: AgentKind.unknown)),
      state: $checkedConvert('state', (v) => $enumDecode(_$AgentStateEnumMap, v, unknownValue: AgentState.unknown)),
      progress: $checkedConvert('progress', (v) => (v as num?)?.toInt()),
      message: $checkedConvert('message', (v) => v as String?),
      blockedKind: $checkedConvert('blocked_kind', (v) => v as String?),
      background: $checkedConvert('background', (v) => (v as num?)?.toInt()),
      program: $checkedConvert('program', (v) => v as String?),
      cwd: $checkedConvert('cwd', (v) => v as String),
      folderId: $checkedConvert('folder_id', (v) => v as String),
      branch: $checkedConvert('branch', (v) => v as String?),
      worktree: $checkedConvert(
        'worktree',
        (v) => v == null ? null : AgentWorktree.fromJson(v as Map<String, dynamic>),
      ),
      context: $checkedConvert(
        'context',
        (v) => $enumDecodeNullable(_$SessionContextEnumMap, v, unknownValue: SessionContext.unknown),
      ),
      isActive: $checkedConvert('is_active', (v) => v as bool),
      stateSince: $checkedConvert('state_since', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      pinId: $checkedConvert('pin_id', (v) => v as String?),
      summary: $checkedConvert('summary', (v) => v == null ? null : AgentSummary.fromJson(v as Map<String, dynamic>)),
      dialog: $checkedConvert('dialog', (v) => v == null ? null : DialogDescriptor.fromJson(v as Map<String, dynamic>)),
    );
    return val;
  },
  fieldKeyMap: const {
    'agentId': 'agent_id',
    'blockedKind': 'blocked_kind',
    'folderId': 'folder_id',
    'isActive': 'is_active',
    'stateSince': 'state_since',
    'pinId': 'pin_id',
  },
);

Map<String, dynamic> _$AgentToJson(_Agent instance) => <String, dynamic>{
  'agent_id': instance.agentId,
  'index': instance.index,
  'title': instance.title,
  'kind': _$AgentKindEnumMap[instance.kind]!,
  'state': _$AgentStateEnumMap[instance.state]!,
  'progress': instance.progress,
  'message': instance.message,
  'blocked_kind': instance.blockedKind,
  'background': instance.background,
  'program': instance.program,
  'cwd': instance.cwd,
  'folder_id': instance.folderId,
  'branch': instance.branch,
  'worktree': instance.worktree?.toJson(),
  'context': _$SessionContextEnumMap[instance.context],
  'is_active': instance.isActive,
  'state_since': const NullableTimestampConverter().toJson(instance.stateSince),
  'pin_id': instance.pinId,
  'summary': instance.summary?.toJson(),
  'dialog': instance.dialog?.toJson(),
};

const _$AgentKindEnumMap = {
  AgentKind.claude: 'claude',
  AgentKind.codex: 'codex',
  AgentKind.opencode: 'opencode',
  AgentKind.agy: 'agy',
  AgentKind.shell: 'shell',
  AgentKind.other: 'other',
  AgentKind.unknown: 'unknown',
};

const _$AgentStateEnumMap = {
  AgentState.idle: 'idle',
  AgentState.working: 'working',
  AgentState.blocked: 'blocked',
  AgentState.done: 'done',
  AgentState.error: 'error',
  AgentState.stalled: 'stalled',
  AgentState.unknown: 'unknown',
};

const _$SessionContextEnumMap = {
  SessionContext.ready: 'ready',
  SessionContext.preparing: 'preparing',
  SessionContext.off: 'off',
  SessionContext.none: 'none',
  SessionContext.unknown: 'unknown',
};

_AgentSummary _$AgentSummaryFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AgentSummary', json, ($checkedConvert) {
      final val = _AgentSummary(
        text: $checkedConvert('text', (v) => v as String),
        attention: $checkedConvert(
          'attention',
          (v) => $enumDecode(_$SummaryAttentionEnumMap, v, unknownValue: SummaryAttention.unknown),
        ),
        at: $checkedConvert('at', (v) => const TimestampConverter().fromJson(v as String)),
        trigger: $checkedConvert(
          'trigger',
          (v) => $enumDecode(_$SummaryTriggerEnumMap, v, unknownValue: SummaryTrigger.unknown),
        ),
        state: $checkedConvert('state', (v) => $enumDecode(_$AgentStateEnumMap, v, unknownValue: AgentState.unknown)),
        prompt: $checkedConvert('prompt', (v) => (v as num).toInt()),
      );
      return val;
    });

Map<String, dynamic> _$AgentSummaryToJson(_AgentSummary instance) => <String, dynamic>{
  'text': instance.text,
  'attention': _$SummaryAttentionEnumMap[instance.attention]!,
  'at': const TimestampConverter().toJson(instance.at),
  'trigger': _$SummaryTriggerEnumMap[instance.trigger]!,
  'state': _$AgentStateEnumMap[instance.state]!,
  'prompt': instance.prompt,
};

const _$SummaryAttentionEnumMap = {
  SummaryAttention.none: 'none',
  SummaryAttention.waiting: 'waiting',
  SummaryAttention.failed: 'failed',
  SummaryAttention.review: 'review',
  SummaryAttention.unknown: 'unknown',
};

const _$SummaryTriggerEnumMap = {
  SummaryTrigger.turn: 'turn',
  SummaryTrigger.done: 'done',
  SummaryTrigger.blocked: 'blocked',
  SummaryTrigger.cwd: 'cwd',
  SummaryTrigger.asked: 'asked',
  SummaryTrigger.catchup: 'catchup',
  SummaryTrigger.unknown: 'unknown',
};

_AgentWorktree _$AgentWorktreeFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AgentWorktree', json, ($checkedConvert) {
      final val = _AgentWorktree(
        branch: $checkedConvert('branch', (v) => v as String),
        base: $checkedConvert('base', (v) => v as String),
      );
      return val;
    });

Map<String, dynamic> _$AgentWorktreeToJson(_AgentWorktree instance) => <String, dynamic>{
  'branch': instance.branch,
  'base': instance.base,
};
