// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'payloads.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AgentStatus _$AgentStatusFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AgentStatus', json, ($checkedConvert) {
      final val = _AgentStatus(
        agentId: $checkedConvert('agent_id', (v) => v as String),
        state: $checkedConvert('state', (v) => $enumDecode(_$AgentStateEnumMap, v, unknownValue: AgentState.unknown)),
        progress: $checkedConvert('progress', (v) => (v as num?)?.toInt()),
        message: $checkedConvert('message', (v) => v as String?),
        blockedKind: $checkedConvert('blocked_kind', (v) => v as String?),
        background: $checkedConvert('background', (v) => (v as num?)?.toInt()),
        since: $checkedConvert('since', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      );
      return val;
    }, fieldKeyMap: const {'agentId': 'agent_id', 'blockedKind': 'blocked_kind'});

Map<String, dynamic> _$AgentStatusToJson(_AgentStatus instance) => <String, dynamic>{
  'agent_id': instance.agentId,
  'state': _$AgentStateEnumMap[instance.state]!,
  'progress': instance.progress,
  'message': instance.message,
  'blocked_kind': instance.blockedKind,
  'background': instance.background,
  'since': const NullableTimestampConverter().toJson(instance.since),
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

_AgentRef _$AgentRefFromJson(Map<String, dynamic> json) => $checkedCreate('_AgentRef', json, ($checkedConvert) {
  final val = _AgentRef(agentId: $checkedConvert('agent_id', (v) => v as String));
  return val;
}, fieldKeyMap: const {'agentId': 'agent_id'});

Map<String, dynamic> _$AgentRefToJson(_AgentRef instance) => <String, dynamic>{'agent_id': instance.agentId};

_FolderRef _$FolderRefFromJson(Map<String, dynamic> json) => $checkedCreate('_FolderRef', json, ($checkedConvert) {
  final val = _FolderRef(folderId: $checkedConvert('folder_id', (v) => v as String));
  return val;
}, fieldKeyMap: const {'folderId': 'folder_id'});

Map<String, dynamic> _$FolderRefToJson(_FolderRef instance) => <String, dynamic>{'folder_id': instance.folderId};

_WorktreeRef _$WorktreeRefFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_WorktreeRef', json, ($checkedConvert) {
      final val = _WorktreeRef(worktreeId: $checkedConvert('worktree_id', (v) => v as String));
      return val;
    }, fieldKeyMap: const {'worktreeId': 'worktree_id'});

Map<String, dynamic> _$WorktreeRefToJson(_WorktreeRef instance) => <String, dynamic>{
  'worktree_id': instance.worktreeId,
};

_ParkedRef _$ParkedRefFromJson(Map<String, dynamic> json) => $checkedCreate('_ParkedRef', json, ($checkedConvert) {
  final val = _ParkedRef(pinId: $checkedConvert('pin_id', (v) => v as String));
  return val;
}, fieldKeyMap: const {'pinId': 'pin_id'});

Map<String, dynamic> _$ParkedRefToJson(_ParkedRef instance) => <String, dynamic>{'pin_id': instance.pinId};

_SysopStatus _$SysopStatusFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_SysopStatus', json, ($checkedConvert) {
      final val = _SysopStatus(
        up: $checkedConvert('up', (v) => v as bool),
        bus: $checkedConvert('bus', (v) => $enumDecode(_$BusStateEnumMap, v, unknownValue: BusState.unknown)),
        state: $checkedConvert('state', (v) => $enumDecode(_$SysopStateEnumMap, v, unknownValue: SysopState.unknown)),
        sentence: $checkedConvert('sentence', (v) => v as String),
        autonomy: $checkedConvert('autonomy', (v) => $enumDecode(_$AutonomyEnumMap, v, unknownValue: Autonomy.unknown)),
        queueLen: $checkedConvert('queue_len', (v) => (v as num).toInt()),
      );
      return val;
    }, fieldKeyMap: const {'queueLen': 'queue_len'});

Map<String, dynamic> _$SysopStatusToJson(_SysopStatus instance) => <String, dynamic>{
  'up': instance.up,
  'bus': _$BusStateEnumMap[instance.bus]!,
  'state': _$SysopStateEnumMap[instance.state]!,
  'sentence': instance.sentence,
  'autonomy': _$AutonomyEnumMap[instance.autonomy]!,
  'queue_len': instance.queueLen,
};

const _$BusStateEnumMap = {
  BusState.connected: 'connected',
  BusState.down: 'down',
  BusState.stopped: 'stopped',
  BusState.unknown: 'unknown',
};

const _$SysopStateEnumMap = {
  SysopState.off: 'off',
  SysopState.idle: 'idle',
  SysopState.queued: 'queued',
  SysopState.working: 'working',
  SysopState.approval: 'approval',
  SysopState.countdown: 'countdown',
  SysopState.done: 'done',
  SysopState.stopped: 'stopped',
  SysopState.failed: 'failed',
  SysopState.unknown: 'unknown',
};

const _$AutonomyEnumMap = {
  Autonomy.confirmAll: 'confirm-all',
  Autonomy.confirmRisky: 'confirm-risky',
  Autonomy.auto: 'auto',
  Autonomy.fullAuto: 'full-auto',
  Autonomy.unknown: 'unknown',
};

_GoalRef _$GoalRefFromJson(Map<String, dynamic> json) => $checkedCreate('_GoalRef', json, ($checkedConvert) {
  final val = _GoalRef(goalId: $checkedConvert('goal_id', (v) => v as String));
  return val;
}, fieldKeyMap: const {'goalId': 'goal_id'});

Map<String, dynamic> _$GoalRefToJson(_GoalRef instance) => <String, dynamic>{'goal_id': instance.goalId};

_GoalSaid _$GoalSaidFromJson(Map<String, dynamic> json) => $checkedCreate('_GoalSaid', json, ($checkedConvert) {
  final val = _GoalSaid(
    goalId: $checkedConvert('goal_id', (v) => v as String),
    text: $checkedConvert('text', (v) => v as String),
  );
  return val;
}, fieldKeyMap: const {'goalId': 'goal_id'});

Map<String, dynamic> _$GoalSaidToJson(_GoalSaid instance) => <String, dynamic>{
  'goal_id': instance.goalId,
  'text': instance.text,
};

_GoalEnded _$GoalEndedFromJson(Map<String, dynamic> json) => $checkedCreate('_GoalEnded', json, ($checkedConvert) {
  final val = _GoalEnded(
    goalId: $checkedConvert('goal_id', (v) => v as String),
    state: $checkedConvert('state', (v) => $enumDecode(_$GoalStateEnumMap, v, unknownValue: GoalState.unknown)),
    reply: $checkedConvert('reply', (v) => v as String?),
    quiet: $checkedConvert('quiet', (v) => v as bool?),
    errorCode: $checkedConvert(
      'error_code',
      (v) => $enumDecodeNullable(_$GoalErrorCodeEnumMap, v, unknownValue: GoalErrorCode.unknown),
    ),
    errorUntil: $checkedConvert('error_until', (v) => const NullableTimestampConverter().fromJson(v as String?)),
  );
  return val;
}, fieldKeyMap: const {'goalId': 'goal_id', 'errorCode': 'error_code', 'errorUntil': 'error_until'});

Map<String, dynamic> _$GoalEndedToJson(_GoalEnded instance) => <String, dynamic>{
  'goal_id': instance.goalId,
  'state': _$GoalStateEnumMap[instance.state]!,
  'reply': instance.reply,
  'quiet': ?instance.quiet,
  'error_code': ?_$GoalErrorCodeEnumMap[instance.errorCode],
  'error_until': ?const NullableTimestampConverter().toJson(instance.errorUntil),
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

_ApprovalResolved _$ApprovalResolvedFromJson(Map<String, dynamic> json) => $checkedCreate('_ApprovalResolved', json, (
  $checkedConvert,
) {
  final val = _ApprovalResolved(
    approvalId: $checkedConvert('approval_id', (v) => v as String),
    state: $checkedConvert('state', (v) => $enumDecode(_$ApprovalStateEnumMap, v, unknownValue: ApprovalState.unknown)),
    decidedBy: $checkedConvert('decided_by', (v) => v as String?),
  );
  return val;
}, fieldKeyMap: const {'approvalId': 'approval_id', 'decidedBy': 'decided_by'});

Map<String, dynamic> _$ApprovalResolvedToJson(_ApprovalResolved instance) => <String, dynamic>{
  'approval_id': instance.approvalId,
  'state': _$ApprovalStateEnumMap[instance.state]!,
  'decided_by': instance.decidedBy,
};

const _$ApprovalStateEnumMap = {
  ApprovalState.pending: 'pending',
  ApprovalState.allowed: 'allowed',
  ApprovalState.cancelled: 'cancelled',
  ApprovalState.expired: 'expired',
  ApprovalState.unknown: 'unknown',
};

_QuestionResolved _$QuestionResolvedFromJson(Map<String, dynamic> json) => $checkedCreate('_QuestionResolved', json, (
  $checkedConvert,
) {
  final val = _QuestionResolved(
    questionId: $checkedConvert('question_id', (v) => v as String),
    state: $checkedConvert('state', (v) => $enumDecode(_$QuestionStateEnumMap, v, unknownValue: QuestionState.unknown)),
    answer: $checkedConvert('answer', (v) => v as String?),
  );
  return val;
}, fieldKeyMap: const {'questionId': 'question_id'});

Map<String, dynamic> _$QuestionResolvedToJson(_QuestionResolved instance) => <String, dynamic>{
  'question_id': instance.questionId,
  'state': _$QuestionStateEnumMap[instance.state]!,
  'answer': instance.answer,
};

const _$QuestionStateEnumMap = {
  QuestionState.pending: 'pending',
  QuestionState.answered: 'answered',
  QuestionState.expired: 'expired',
  QuestionState.unknown: 'unknown',
};

_AgentDialogOpened _$AgentDialogOpenedFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AgentDialogOpened', json, ($checkedConvert) {
      final val = _AgentDialogOpened(
        agentId: $checkedConvert('agent_id', (v) => v as String),
        dialog: $checkedConvert('dialog', (v) => DialogDescriptor.fromJson(v as Map<String, dynamic>)),
      );
      return val;
    }, fieldKeyMap: const {'agentId': 'agent_id'});

Map<String, dynamic> _$AgentDialogOpenedToJson(_AgentDialogOpened instance) => <String, dynamic>{
  'agent_id': instance.agentId,
  'dialog': instance.dialog.toJson(),
};

_AgentDialogResolved _$AgentDialogResolvedFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AgentDialogResolved', json, ($checkedConvert) {
      final val = _AgentDialogResolved(
        agentId: $checkedConvert('agent_id', (v) => v as String),
        dialogId: $checkedConvert('dialog_id', (v) => v as String),
        optionId: $checkedConvert('option_id', (v) => v as String?),
        by: $checkedConvert('by', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'agentId': 'agent_id', 'dialogId': 'dialog_id', 'optionId': 'option_id'});

Map<String, dynamic> _$AgentDialogResolvedToJson(_AgentDialogResolved instance) => <String, dynamic>{
  'agent_id': instance.agentId,
  'dialog_id': instance.dialogId,
  'option_id': instance.optionId,
  'by': instance.by,
};

_AgentStalled _$AgentStalledFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AgentStalled', json, ($checkedConvert) {
      final val = _AgentStalled(
        agentId: $checkedConvert('agent_id', (v) => v as String),
        silentForS: $checkedConvert('silent_for_s', (v) => (v as num).toInt()),
        lastActivity: $checkedConvert('last_activity', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'agentId': 'agent_id', 'silentForS': 'silent_for_s', 'lastActivity': 'last_activity'});

Map<String, dynamic> _$AgentStalledToJson(_AgentStalled instance) => <String, dynamic>{
  'agent_id': instance.agentId,
  'silent_for_s': instance.silentForS,
  'last_activity': instance.lastActivity,
};

_BoxThemeChanged _$BoxThemeChangedFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_BoxThemeChanged', json, ($checkedConvert) {
      final val = _BoxThemeChanged(
        theme: $checkedConvert('theme', (v) => $enumDecode(_$BoxThemeEnumMap, v, unknownValue: BoxTheme.unknown)),
      );
      return val;
    });

Map<String, dynamic> _$BoxThemeChangedToJson(_BoxThemeChanged instance) => <String, dynamic>{
  'theme': _$BoxThemeEnumMap[instance.theme]!,
};

const _$BoxThemeEnumMap = {
  BoxTheme.catppuccin: 'catppuccin',
  BoxTheme.purpleGlow: 'purple-glow',
  BoxTheme.tokyoNight: 'tokyo-night',
  BoxTheme.nord: 'nord',
  BoxTheme.rosePine: 'rose-pine',
  BoxTheme.unknown: 'unknown',
};

_SysopNotify _$SysopNotifyFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_SysopNotify', json, ($checkedConvert) {
      final val = _SysopNotify(
        text: $checkedConvert('text', (v) => v as String),
        level: $checkedConvert('level', (v) => $enumDecode(_$NotifyLevelEnumMap, v, unknownValue: NotifyLevel.unknown)),
        severity: $checkedConvert(
          'severity',
          (v) => $enumDecode(_$AttentionSeverityEnumMap, v, unknownValue: AttentionSeverity.unknown),
        ),
      );
      return val;
    });

Map<String, dynamic> _$SysopNotifyToJson(_SysopNotify instance) => <String, dynamic>{
  'text': instance.text,
  'level': _$NotifyLevelEnumMap[instance.level]!,
  'severity': _$AttentionSeverityEnumMap[instance.severity]!,
};

const _$NotifyLevelEnumMap = {
  NotifyLevel.ok: 'ok',
  NotifyLevel.warn: 'warn',
  NotifyLevel.urgent: 'urgent',
  NotifyLevel.unknown: 'unknown',
};

const _$AttentionSeverityEnumMap = {
  AttentionSeverity.p0: 'p0',
  AttentionSeverity.p1: 'p1',
  AttentionSeverity.p2: 'p2',
  AttentionSeverity.unknown: 'unknown',
};
