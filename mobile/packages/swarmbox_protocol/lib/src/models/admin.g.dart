// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'admin.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_SysopEventList _$SysopEventListFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_SysopEventList', json, ($checkedConvert) {
      final val = _SysopEventList(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        events: $checkedConvert(
          'events',
          (v) =>
              (v as List<dynamic>?)?.map((e) => SysopEventItem.fromJson(e as Map<String, dynamic>)).toList() ??
              const <SysopEventItem>[],
        ),
        truncated: $checkedConvert('truncated', (v) => v as bool),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$SysopEventListToJson(_SysopEventList instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'events': instance.events.map((e) => e.toJson()).toList(),
  'truncated': instance.truncated,
};

_SysopEventItem _$SysopEventItemFromJson(Map<String, dynamic> json) => $checkedCreate('_SysopEventItem', json, (
  $checkedConvert,
) {
  final val = _SysopEventItem(
    id: $checkedConvert('id', (v) => v as String),
    kind: $checkedConvert('kind', (v) => $enumDecode(_$SysopEventKindEnumMap, v, unknownValue: SysopEventKind.unknown)),
    ts: $checkedConvert('ts', (v) => const TimestampConverter().fromJson(v as String)),
    text: $checkedConvert('text', (v) => v as String),
    agentId: $checkedConvert('agent_id', (v) => v as String?),
    repo: $checkedConvert('repo', (v) => v as String?),
    phase: $checkedConvert('phase', (v) => v as String?),
    level: $checkedConvert(
      'level',
      (v) => $enumDecodeNullable(_$NotifyLevelEnumMap, v, unknownValue: NotifyLevel.unknown),
    ),
    automationId: $checkedConvert('automation_id', (v) => v as String?),
    error: $checkedConvert('error', (v) => v as String?),
    tookMs: $checkedConvert('took_ms', (v) => (v as num?)?.toInt()),
  );
  return val;
}, fieldKeyMap: const {'agentId': 'agent_id', 'automationId': 'automation_id', 'tookMs': 'took_ms'});

Map<String, dynamic> _$SysopEventItemToJson(_SysopEventItem instance) => <String, dynamic>{
  'id': instance.id,
  'kind': _$SysopEventKindEnumMap[instance.kind]!,
  'ts': const TimestampConverter().toJson(instance.ts),
  'text': instance.text,
  'agent_id': instance.agentId,
  'repo': instance.repo,
  'phase': instance.phase,
  'level': _$NotifyLevelEnumMap[instance.level],
  'automation_id': instance.automationId,
  'error': instance.error,
  'took_ms': instance.tookMs,
};

const _$SysopEventKindEnumMap = {
  SysopEventKind.autoname: 'autoname',
  SysopEventKind.autocontext: 'autocontext',
  SysopEventKind.notify: 'notify',
  SysopEventKind.automation: 'automation',
  SysopEventKind.other: 'other',
  SysopEventKind.unknown: 'unknown',
};

const _$NotifyLevelEnumMap = {
  NotifyLevel.ok: 'ok',
  NotifyLevel.warn: 'warn',
  NotifyLevel.urgent: 'urgent',
  NotifyLevel.unknown: 'unknown',
};

_AutomationList _$AutomationListFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AutomationList', json, ($checkedConvert) {
      final val = _AutomationList(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        automations: $checkedConvert(
          'automations',
          (v) =>
              (v as List<dynamic>?)?.map((e) => AutomationItem.fromJson(e as Map<String, dynamic>)).toList() ??
              const <AutomationItem>[],
        ),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$AutomationListToJson(_AutomationList instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'automations': instance.automations.map((e) => e.toJson()).toList(),
};

_AutomationItem _$AutomationItemFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_AutomationItem',
  json,
  ($checkedConvert) {
    final val = _AutomationItem(
      id: $checkedConvert('id', (v) => v as String),
      kind: $checkedConvert(
        'kind',
        (v) => $enumDecode(_$AutomationKindEnumMap, v, unknownValue: AutomationKind.unknown),
      ),
      state: $checkedConvert(
        'state',
        (v) => $enumDecode(_$AutomationStateEnumMap, v, unknownValue: AutomationState.unknown),
      ),
      description: $checkedConvert('description', (v) => v as String),
      prompt: $checkedConvert('prompt', (v) => v as String),
      runs: $checkedConvert('runs', (v) => (v as num).toInt()),
      nextAt: $checkedConvert('next_at', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      lastAt: $checkedConvert('last_at', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      expiresAt: $checkedConvert('expires_at', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      endedAt: $checkedConvert('ended_at', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      agentId: $checkedConvert('agent_id', (v) => v as String?),
      why: $checkedConvert('why', (v) => v as String?),
      name: $checkedConvert('name', (v) => v as String?),
      about: $checkedConvert('about', (v) => v as String?),
      pausedBy: $checkedConvert(
        'paused_by',
        (v) => $enumDecodeNullable(_$AutomationPausedByEnumMap, v, unknownValue: AutomationPausedBy.unknown),
      ),
      maxRuns: $checkedConvert('max_runs', (v) => (v as num?)?.toInt()),
      failedRuns: $checkedConvert('failed_runs', (v) => (v as num?)?.toInt()),
    );
    return val;
  },
  fieldKeyMap: const {
    'nextAt': 'next_at',
    'lastAt': 'last_at',
    'expiresAt': 'expires_at',
    'endedAt': 'ended_at',
    'agentId': 'agent_id',
    'pausedBy': 'paused_by',
    'maxRuns': 'max_runs',
    'failedRuns': 'failed_runs',
  },
);

Map<String, dynamic> _$AutomationItemToJson(_AutomationItem instance) => <String, dynamic>{
  'id': instance.id,
  'kind': _$AutomationKindEnumMap[instance.kind]!,
  'state': _$AutomationStateEnumMap[instance.state]!,
  'description': instance.description,
  'prompt': instance.prompt,
  'runs': instance.runs,
  'next_at': const NullableTimestampConverter().toJson(instance.nextAt),
  'last_at': const NullableTimestampConverter().toJson(instance.lastAt),
  'expires_at': const NullableTimestampConverter().toJson(instance.expiresAt),
  'ended_at': const NullableTimestampConverter().toJson(instance.endedAt),
  'agent_id': instance.agentId,
  'why': instance.why,
  'name': ?instance.name,
  'about': ?instance.about,
  'paused_by': ?_$AutomationPausedByEnumMap[instance.pausedBy],
  'max_runs': ?instance.maxRuns,
  'failed_runs': ?instance.failedRuns,
};

const _$AutomationKindEnumMap = {
  AutomationKind.schedule: 'schedule',
  AutomationKind.trigger: 'trigger',
  AutomationKind.unknown: 'unknown',
};

const _$AutomationStateEnumMap = {
  AutomationState.active: 'active',
  AutomationState.paused: 'paused',
  AutomationState.ended: 'ended',
  AutomationState.unknown: 'unknown',
};

const _$AutomationPausedByEnumMap = {
  AutomationPausedBy.user: 'user',
  AutomationPausedBy.sysop: 'sysop',
  AutomationPausedBy.phone: 'phone',
  AutomationPausedBy.brain: 'brain',
  AutomationPausedBy.unknown: 'unknown',
};

_AutomationActionRequest _$AutomationActionRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AutomationActionRequest', json, ($checkedConvert) {
      final val = _AutomationActionRequest(
        action: $checkedConvert(
          'action',
          (v) => $enumDecode(_$AutomationActionEnumMap, v, unknownValue: AutomationAction.unknown),
        ),
        confirm: $checkedConvert('confirm', (v) => v as bool?),
      );
      return val;
    });

Map<String, dynamic> _$AutomationActionRequestToJson(_AutomationActionRequest instance) => <String, dynamic>{
  'action': _$AutomationActionEnumMap[instance.action]!,
  'confirm': ?instance.confirm,
};

const _$AutomationActionEnumMap = {
  AutomationAction.pause: 'pause',
  AutomationAction.resume: 'resume',
  AutomationAction.cancel: 'cancel',
  AutomationAction.restore: 'restore',
  AutomationAction.unknown: 'unknown',
};

_SysopNoteList _$SysopNoteListFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_SysopNoteList', json, ($checkedConvert) {
      final val = _SysopNoteList(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        notes: $checkedConvert(
          'notes',
          (v) =>
              (v as List<dynamic>?)?.map((e) => SysopNoteItem.fromJson(e as Map<String, dynamic>)).toList() ??
              const <SysopNoteItem>[],
        ),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$SysopNoteListToJson(_SysopNoteList instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'notes': instance.notes.map((e) => e.toJson()).toList(),
};

_SysopNoteItem _$SysopNoteItemFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_SysopNoteItem', json, ($checkedConvert) {
      final val = _SysopNoteItem(
        name: $checkedConvert('name', (v) => v as String),
        preview: $checkedConvert('preview', (v) => v as String),
        updatedAt: $checkedConvert('updated_at', (v) => const TimestampConverter().fromJson(v as String)),
      );
      return val;
    }, fieldKeyMap: const {'updatedAt': 'updated_at'});

Map<String, dynamic> _$SysopNoteItemToJson(_SysopNoteItem instance) => <String, dynamic>{
  'name': instance.name,
  'preview': instance.preview,
  'updated_at': const TimestampConverter().toJson(instance.updatedAt),
};

_DeleteSysopNoteRequest _$DeleteSysopNoteRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_DeleteSysopNoteRequest', json, ($checkedConvert) {
      final val = _DeleteSysopNoteRequest(confirm: $checkedConvert('confirm', (v) => v as bool? ?? true));
      return val;
    });

Map<String, dynamic> _$DeleteSysopNoteRequestToJson(_DeleteSysopNoteRequest instance) => <String, dynamic>{
  'confirm': instance.confirm,
};

_RepoContextDetail _$RepoContextDetailFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_RepoContextDetail',
  json,
  ($checkedConvert) {
    final val = _RepoContextDetail(
      serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
      seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
      repo: $checkedConvert('repo', (v) => v as String),
      name: $checkedConvert('name', (v) => v as String),
      state: $checkedConvert(
        'state',
        (v) => $enumDecode(_$RepoContextStateEnumMap, v, unknownValue: RepoContextState.unknown),
      ),
      text: $checkedConvert('text', (v) => v as String?),
      truncated: $checkedConvert('truncated', (v) => v as bool),
      writtenAt: $checkedConvert('written_at', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      ageSec: $checkedConvert('age_sec', (v) => (v as num?)?.toInt()),
      baseCommit: $checkedConvert('base_commit', (v) => v as String?),
      error: $checkedConvert('error', (v) => v as String?),
    );
    return val;
  },
  fieldKeyMap: const {
    'serverTime': 'server_time',
    'writtenAt': 'written_at',
    'ageSec': 'age_sec',
    'baseCommit': 'base_commit',
  },
);

Map<String, dynamic> _$RepoContextDetailToJson(_RepoContextDetail instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'repo': instance.repo,
  'name': instance.name,
  'state': _$RepoContextStateEnumMap[instance.state]!,
  'text': instance.text,
  'truncated': instance.truncated,
  'written_at': const NullableTimestampConverter().toJson(instance.writtenAt),
  'age_sec': instance.ageSec,
  'base_commit': instance.baseCommit,
  'error': instance.error,
};

const _$RepoContextStateEnumMap = {
  RepoContextState.ready: 'ready',
  RepoContextState.writing: 'writing',
  RepoContextState.stuck: 'stuck',
  RepoContextState.failed: 'failed',
  RepoContextState.unknown: 'unknown',
};

_UploadResult _$UploadResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_UploadResult', json, ($checkedConvert) {
      final val = _UploadResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        path: $checkedConvert('path', (v) => v as String),
        name: $checkedConvert('name', (v) => v as String),
        bytes: $checkedConvert('bytes', (v) => (v as num).toInt()),
        mime: $checkedConvert('mime', (v) => v as String),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$UploadResultToJson(_UploadResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'path': instance.path,
  'name': instance.name,
  'bytes': instance.bytes,
  'mime': instance.mime,
};

_JobPhase _$JobPhaseFromJson(Map<String, dynamic> json) => $checkedCreate('_JobPhase', json, ($checkedConvert) {
  final val = _JobPhase(
    name: $checkedConvert('name', (v) => v as String),
    state: $checkedConvert('state', (v) => $enumDecode(_$JobPhaseStateEnumMap, v, unknownValue: JobPhaseState.unknown)),
  );
  return val;
});

Map<String, dynamic> _$JobPhaseToJson(_JobPhase instance) => <String, dynamic>{
  'name': instance.name,
  'state': _$JobPhaseStateEnumMap[instance.state]!,
};

const _$JobPhaseStateEnumMap = {
  JobPhaseState.pending: 'pending',
  JobPhaseState.running: 'running',
  JobPhaseState.ok: 'ok',
  JobPhaseState.failed: 'failed',
  JobPhaseState.skipped: 'skipped',
  JobPhaseState.unknown: 'unknown',
};

_AdminJob _$AdminJobFromJson(Map<String, dynamic> json) => $checkedCreate('_AdminJob', json, ($checkedConvert) {
  final val = _AdminJob(
    id: $checkedConvert('id', (v) => v as String),
    key: $checkedConvert('key', (v) => v as String),
    action: $checkedConvert('action', (v) => v as String),
    target: $checkedConvert('target', (v) => v as String?),
    state: $checkedConvert('state', (v) => $enumDecode(_$JobStateEnumMap, v, unknownValue: JobState.unknown)),
    cancellable: $checkedConvert('cancellable', (v) => v as bool),
    phase: $checkedConvert('phase', (v) => v as String?),
    phases: $checkedConvert(
      'phases',
      (v) =>
          (v as List<dynamic>?)?.map((e) => JobPhase.fromJson(e as Map<String, dynamic>)).toList() ??
          const <JobPhase>[],
    ),
    progress: $checkedConvert('progress', (v) => v as String?),
    logTail: $checkedConvert('log_tail', (v) => v as String),
    message: $checkedConvert('message', (v) => v as String?),
    error: $checkedConvert('error', (v) => v as String?),
    startedAt: $checkedConvert('started_at', (v) => const TimestampConverter().fromJson(v as String)),
    endedAt: $checkedConvert('ended_at', (v) => const NullableTimestampConverter().fromJson(v as String?)),
  );
  return val;
}, fieldKeyMap: const {'logTail': 'log_tail', 'startedAt': 'started_at', 'endedAt': 'ended_at'});

Map<String, dynamic> _$AdminJobToJson(_AdminJob instance) => <String, dynamic>{
  'id': instance.id,
  'key': instance.key,
  'action': instance.action,
  'target': instance.target,
  'state': _$JobStateEnumMap[instance.state]!,
  'cancellable': instance.cancellable,
  'phase': instance.phase,
  'phases': instance.phases.map((e) => e.toJson()).toList(),
  'progress': instance.progress,
  'log_tail': instance.logTail,
  'message': instance.message,
  'error': instance.error,
  'started_at': const TimestampConverter().toJson(instance.startedAt),
  'ended_at': const NullableTimestampConverter().toJson(instance.endedAt),
};

const _$JobStateEnumMap = {
  JobState.running: 'running',
  JobState.ok: 'ok',
  JobState.failed: 'failed',
  JobState.cancelled: 'cancelled',
  JobState.unknown: 'unknown',
};

_JobResponse _$JobResponseFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_JobResponse', json, ($checkedConvert) {
      final val = _JobResponse(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        job: $checkedConvert('job', (v) => AdminJob.fromJson(v as Map<String, dynamic>)),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$JobResponseToJson(_JobResponse instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'job': instance.job.toJson(),
};

_JobList _$JobListFromJson(Map<String, dynamic> json) => $checkedCreate('_JobList', json, ($checkedConvert) {
  final val = _JobList(
    serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    jobs: $checkedConvert(
      'jobs',
      (v) =>
          (v as List<dynamic>?)?.map((e) => AdminJob.fromJson(e as Map<String, dynamic>)).toList() ??
          const <AdminJob>[],
    ),
  );
  return val;
}, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$JobListToJson(_JobList instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'jobs': instance.jobs.map((e) => e.toJson()).toList(),
};

_CancelJobRequest _$CancelJobRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_CancelJobRequest', json, ($checkedConvert) {
      final val = _CancelJobRequest(confirm: $checkedConvert('confirm', (v) => v as bool? ?? true));
      return val;
    });

Map<String, dynamic> _$CancelJobRequestToJson(_CancelJobRequest instance) => <String, dynamic>{
  'confirm': instance.confirm,
};

_RestartBoxRequest _$RestartBoxRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_RestartBoxRequest', json, ($checkedConvert) {
      final val = _RestartBoxRequest(confirm: $checkedConvert('confirm', (v) => v as bool? ?? true));
      return val;
    });

Map<String, dynamic> _$RestartBoxRequestToJson(_RestartBoxRequest instance) => <String, dynamic>{
  'confirm': instance.confirm,
};

_StackProject _$StackProjectFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_StackProject', json, ($checkedConvert) {
      final val = _StackProject(
        path: $checkedConvert('path', (v) => v as String),
        repo: $checkedConvert('repo', (v) => v as String?),
        part: $checkedConvert('part', (v) => v as String?),
        worktree: $checkedConvert('worktree', (v) => v as String?),
        recipe: $checkedConvert('recipe', (v) => v as String?),
        trusted: $checkedConvert('trusted', (v) => v as bool),
        built: $checkedConvert('built', (v) => v as bool),
        agentActive: $checkedConvert('agent_active', (v) => v as bool),
        orphan: $checkedConvert('orphan', (v) => v as bool),
      );
      return val;
    }, fieldKeyMap: const {'agentActive': 'agent_active'});

Map<String, dynamic> _$StackProjectToJson(_StackProject instance) => <String, dynamic>{
  'path': instance.path,
  'repo': instance.repo,
  'part': instance.part,
  'worktree': instance.worktree,
  'recipe': instance.recipe,
  'trusted': instance.trusted,
  'built': instance.built,
  'agent_active': instance.agentActive,
  'orphan': instance.orphan,
};

_StackList _$StackListFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_StackList',
  json,
  ($checkedConvert) {
    final val = _StackList(
      serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
      seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
      available: $checkedConvert('available', (v) => v as bool),
      state: $checkedConvert('state', (v) => $enumDecode(_$StackStateEnumMap, v, unknownValue: StackState.unknown)),
      nixVersion: $checkedConvert('nix_version', (v) => v as String?),
      storeUsedBytes: $checkedConvert('store_used_bytes', (v) => (v as num?)?.toInt()),
      storeFreeBytes: $checkedConvert('store_free_bytes', (v) => (v as num?)?.toInt()),
      reclaimableBytes: $checkedConvert('reclaimable_bytes', (v) => (v as num?)?.toInt()),
      projects: $checkedConvert(
        'projects',
        (v) =>
            (v as List<dynamic>?)?.map((e) => StackProject.fromJson(e as Map<String, dynamic>)).toList() ??
            const <StackProject>[],
      ),
      runningJob: $checkedConvert(
        'running_job',
        (v) => v == null ? null : AdminJob.fromJson(v as Map<String, dynamic>),
      ),
    );
    return val;
  },
  fieldKeyMap: const {
    'serverTime': 'server_time',
    'nixVersion': 'nix_version',
    'storeUsedBytes': 'store_used_bytes',
    'storeFreeBytes': 'store_free_bytes',
    'reclaimableBytes': 'reclaimable_bytes',
    'runningJob': 'running_job',
  },
);

Map<String, dynamic> _$StackListToJson(_StackList instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'available': instance.available,
  'state': _$StackStateEnumMap[instance.state]!,
  'nix_version': instance.nixVersion,
  'store_used_bytes': instance.storeUsedBytes,
  'store_free_bytes': instance.storeFreeBytes,
  'reclaimable_bytes': instance.reclaimableBytes,
  'projects': instance.projects.map((e) => e.toJson()).toList(),
  'running_job': instance.runningJob?.toJson(),
};

const _$StackStateEnumMap = {
  StackState.ready: 'ready',
  StackState.notSetUp: 'not_set_up',
  StackState.broken: 'broken',
  StackState.unavailable: 'unavailable',
  StackState.unknown: 'unknown',
};

_StackProjectRequest _$StackProjectRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_StackProjectRequest', json, ($checkedConvert) {
      final val = _StackProjectRequest(
        path: $checkedConvert('path', (v) => v as String),
        action: $checkedConvert(
          'action',
          (v) => $enumDecode(_$StackProjectActionEnumMap, v, unknownValue: StackProjectAction.unknown),
        ),
      );
      return val;
    });

Map<String, dynamic> _$StackProjectRequestToJson(_StackProjectRequest instance) => <String, dynamic>{
  'path': instance.path,
  'action': _$StackProjectActionEnumMap[instance.action]!,
};

const _$StackProjectActionEnumMap = {
  StackProjectAction.trust: 'trust',
  StackProjectAction.build: 'build',
  StackProjectAction.unknown: 'unknown',
};

_StackGcRequest _$StackGcRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_StackGcRequest', json, ($checkedConvert) {
      final val = _StackGcRequest(confirm: $checkedConvert('confirm', (v) => v as bool? ?? true));
      return val;
    });

Map<String, dynamic> _$StackGcRequestToJson(_StackGcRequest instance) => <String, dynamic>{'confirm': instance.confirm};

_BoxPackage _$BoxPackageFromJson(Map<String, dynamic> json) => $checkedCreate('_BoxPackage', json, ($checkedConvert) {
  final val = _BoxPackage(
    name: $checkedConvert('name', (v) => v as String),
    version: $checkedConvert('version', (v) => v as String?),
    description: $checkedConvert('description', (v) => v as String?),
  );
  return val;
});

Map<String, dynamic> _$BoxPackageToJson(_BoxPackage instance) => <String, dynamic>{
  'name': instance.name,
  'version': instance.version,
  'description': instance.description,
};

_PackageList _$PackageListFromJson(Map<String, dynamic> json) => $checkedCreate('_PackageList', json, (
  $checkedConvert,
) {
  final val = _PackageList(
    serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    available: $checkedConvert('available', (v) => v as bool),
    setUp: $checkedConvert('set_up', (v) => v as bool),
    packages: $checkedConvert(
      'packages',
      (v) =>
          (v as List<dynamic>?)?.map((e) => BoxPackage.fromJson(e as Map<String, dynamic>)).toList() ??
          const <BoxPackage>[],
    ),
    runningJob: $checkedConvert('running_job', (v) => v == null ? null : AdminJob.fromJson(v as Map<String, dynamic>)),
  );
  return val;
}, fieldKeyMap: const {'serverTime': 'server_time', 'setUp': 'set_up', 'runningJob': 'running_job'});

Map<String, dynamic> _$PackageListToJson(_PackageList instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'available': instance.available,
  'set_up': instance.setUp,
  'packages': instance.packages.map((e) => e.toJson()).toList(),
  'running_job': instance.runningJob?.toJson(),
};

_PackageSearchHit _$PackageSearchHitFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_PackageSearchHit', json, ($checkedConvert) {
      final val = _PackageSearchHit(
        name: $checkedConvert('name', (v) => v as String),
        version: $checkedConvert('version', (v) => v as String?),
        description: $checkedConvert('description', (v) => v as String?),
        installed: $checkedConvert('installed', (v) => v as bool),
      );
      return val;
    });

Map<String, dynamic> _$PackageSearchHitToJson(_PackageSearchHit instance) => <String, dynamic>{
  'name': instance.name,
  'version': instance.version,
  'description': instance.description,
  'installed': instance.installed,
};

_PackageSearchResult _$PackageSearchResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_PackageSearchResult', json, ($checkedConvert) {
      final val = _PackageSearchResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        query: $checkedConvert('query', (v) => v as String),
        total: $checkedConvert('total', (v) => (v as num).toInt()),
        results: $checkedConvert(
          'results',
          (v) =>
              (v as List<dynamic>?)?.map((e) => PackageSearchHit.fromJson(e as Map<String, dynamic>)).toList() ??
              const <PackageSearchHit>[],
        ),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$PackageSearchResultToJson(_PackageSearchResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'query': instance.query,
  'total': instance.total,
  'results': instance.results.map((e) => e.toJson()).toList(),
};

_PackageActionRequest _$PackageActionRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_PackageActionRequest', json, ($checkedConvert) {
      final val = _PackageActionRequest(
        action: $checkedConvert(
          'action',
          (v) => $enumDecode(_$PackageActionEnumMap, v, unknownValue: PackageAction.unknown),
        ),
        confirm: $checkedConvert('confirm', (v) => v as bool?),
      );
      return val;
    });

Map<String, dynamic> _$PackageActionRequestToJson(_PackageActionRequest instance) => <String, dynamic>{
  'action': _$PackageActionEnumMap[instance.action]!,
  'confirm': ?instance.confirm,
};

const _$PackageActionEnumMap = {
  PackageAction.add: 'add',
  PackageAction.remove: 'remove',
  PackageAction.unknown: 'unknown',
};

_BoxAddon _$BoxAddonFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_BoxAddon',
  json,
  ($checkedConvert) {
    final val = _BoxAddon(
      name: $checkedConvert('name', (v) => v as String),
      description: $checkedConvert('description', (v) => v as String),
      installed: $checkedConvert('installed', (v) => v as bool),
      version: $checkedConvert('version', (v) => v as String?),
      isAgent: $checkedConvert('is_agent', (v) => v as bool),
      canRemove: $checkedConvert('can_remove', (v) => v as bool),
      canUpdate: $checkedConvert('can_update', (v) => v as bool),
      updateAvailable: $checkedConvert('update_available', (v) => v as bool),
      restartsService: $checkedConvert('restarts_service', (v) => v as bool),
    );
    return val;
  },
  fieldKeyMap: const {
    'isAgent': 'is_agent',
    'canRemove': 'can_remove',
    'canUpdate': 'can_update',
    'updateAvailable': 'update_available',
    'restartsService': 'restarts_service',
  },
);

Map<String, dynamic> _$BoxAddonToJson(_BoxAddon instance) => <String, dynamic>{
  'name': instance.name,
  'description': instance.description,
  'installed': instance.installed,
  'version': instance.version,
  'is_agent': instance.isAgent,
  'can_remove': instance.canRemove,
  'can_update': instance.canUpdate,
  'update_available': instance.updateAvailable,
  'restarts_service': instance.restartsService,
};

_AddonList _$AddonListFromJson(Map<String, dynamic> json) => $checkedCreate('_AddonList', json, ($checkedConvert) {
  final val = _AddonList(
    serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    addons: $checkedConvert(
      'addons',
      (v) =>
          (v as List<dynamic>?)?.map((e) => BoxAddon.fromJson(e as Map<String, dynamic>)).toList() ??
          const <BoxAddon>[],
    ),
  );
  return val;
}, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$AddonListToJson(_AddonList instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'addons': instance.addons.map((e) => e.toJson()).toList(),
};

_AddonActionRequest _$AddonActionRequestFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_AddonActionRequest',
  json,
  ($checkedConvert) {
    final val = _AddonActionRequest(
      action: $checkedConvert('action', (v) => $enumDecode(_$AddonActionEnumMap, v, unknownValue: AddonAction.unknown)),
    );
    return val;
  },
);

Map<String, dynamic> _$AddonActionRequestToJson(_AddonActionRequest instance) => <String, dynamic>{
  'action': _$AddonActionEnumMap[instance.action]!,
};

const _$AddonActionEnumMap = {
  AddonAction.enable: 'enable',
  AddonAction.disable: 'disable',
  AddonAction.unknown: 'unknown',
};

_LocalModel _$LocalModelFromJson(Map<String, dynamic> json) => $checkedCreate('_LocalModel', json, ($checkedConvert) {
  final val = _LocalModel(
    id: $checkedConvert('id', (v) => v as String),
    sizeBytes: $checkedConvert('size_bytes', (v) => (v as num?)?.toInt()),
    context: $checkedConvert('context', (v) => (v as num?)?.toInt()),
    needMb: $checkedConvert('need_mb', (v) => (v as num?)?.toInt()),
    downloaded: $checkedConvert('downloaded', (v) => v as bool),
    loaded: $checkedConvert('loaded', (v) => v as bool),
    isDefault: $checkedConvert('is_default', (v) => v as bool),
  );
  return val;
}, fieldKeyMap: const {'sizeBytes': 'size_bytes', 'needMb': 'need_mb', 'isDefault': 'is_default'});

Map<String, dynamic> _$LocalModelToJson(_LocalModel instance) => <String, dynamic>{
  'id': instance.id,
  'size_bytes': instance.sizeBytes,
  'context': instance.context,
  'need_mb': instance.needMb,
  'downloaded': instance.downloaded,
  'loaded': instance.loaded,
  'is_default': instance.isDefault,
};

_ModelList _$ModelListFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_ModelList',
  json,
  ($checkedConvert) {
    final val = _ModelList(
      serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
      seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
      available: $checkedConvert('available', (v) => v as bool),
      activeModel: $checkedConvert('active_model', (v) => v as String?),
      loadedModel: $checkedConvert('loaded_model', (v) => v as String?),
      device: $checkedConvert('device', (v) => v as String?),
      gpuFreeMb: $checkedConvert('gpu_free_mb', (v) => (v as num?)?.toInt()),
      gpuTotalMb: $checkedConvert('gpu_total_mb', (v) => (v as num?)?.toInt()),
      problem: $checkedConvert('problem', (v) => v as String?),
      models: $checkedConvert(
        'models',
        (v) =>
            (v as List<dynamic>?)?.map((e) => LocalModel.fromJson(e as Map<String, dynamic>)).toList() ??
            const <LocalModel>[],
      ),
      runningJob: $checkedConvert(
        'running_job',
        (v) => v == null ? null : AdminJob.fromJson(v as Map<String, dynamic>),
      ),
    );
    return val;
  },
  fieldKeyMap: const {
    'serverTime': 'server_time',
    'activeModel': 'active_model',
    'loadedModel': 'loaded_model',
    'gpuFreeMb': 'gpu_free_mb',
    'gpuTotalMb': 'gpu_total_mb',
    'runningJob': 'running_job',
  },
);

Map<String, dynamic> _$ModelListToJson(_ModelList instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'available': instance.available,
  'active_model': instance.activeModel,
  'loaded_model': instance.loadedModel,
  'device': instance.device,
  'gpu_free_mb': instance.gpuFreeMb,
  'gpu_total_mb': instance.gpuTotalMb,
  'problem': instance.problem,
  'models': instance.models.map((e) => e.toJson()).toList(),
  'running_job': instance.runningJob?.toJson(),
};

_ModelActionRequest _$ModelActionRequestFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_ModelActionRequest',
  json,
  ($checkedConvert) {
    final val = _ModelActionRequest(
      action: $checkedConvert('action', (v) => $enumDecode(_$ModelActionEnumMap, v, unknownValue: ModelAction.unknown)),
      confirm: $checkedConvert('confirm', (v) => v as bool?),
    );
    return val;
  },
);

Map<String, dynamic> _$ModelActionRequestToJson(_ModelActionRequest instance) => <String, dynamic>{
  'action': _$ModelActionEnumMap[instance.action]!,
  'confirm': ?instance.confirm,
};

const _$ModelActionEnumMap = {
  ModelAction.load: 'load',
  ModelAction.unload: 'unload',
  ModelAction.makeDefault: 'default',
  ModelAction.remove: 'remove',
  ModelAction.unknown: 'unknown',
};

_ModelSearchHit _$ModelSearchHitFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_ModelSearchHit', json, ($checkedConvert) {
      final val = _ModelSearchHit(
        repo: $checkedConvert('repo', (v) => v as String),
        ref: $checkedConvert('ref', (v) => v as String?),
        sizeBytes: $checkedConvert('size_bytes', (v) => (v as num?)?.toInt()),
        needMb: $checkedConvert('need_mb', (v) => (v as num?)?.toInt()),
        fits: $checkedConvert('fits', (v) => v as bool?),
        score: $checkedConvert('score', (v) => (v as num?)?.toInt()),
      );
      return val;
    }, fieldKeyMap: const {'sizeBytes': 'size_bytes', 'needMb': 'need_mb'});

Map<String, dynamic> _$ModelSearchHitToJson(_ModelSearchHit instance) => <String, dynamic>{
  'repo': instance.repo,
  'ref': instance.ref,
  'size_bytes': instance.sizeBytes,
  'need_mb': instance.needMb,
  'fits': instance.fits,
  'score': instance.score,
};

_ModelSearchResult _$ModelSearchResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_ModelSearchResult', json, ($checkedConvert) {
      final val = _ModelSearchResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        query: $checkedConvert('query', (v) => v as String),
        results: $checkedConvert(
          'results',
          (v) =>
              (v as List<dynamic>?)?.map((e) => ModelSearchHit.fromJson(e as Map<String, dynamic>)).toList() ??
              const <ModelSearchHit>[],
        ),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$ModelSearchResultToJson(_ModelSearchResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'query': instance.query,
  'results': instance.results.map((e) => e.toJson()).toList(),
};

_ModelAddRequest _$ModelAddRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_ModelAddRequest', json, ($checkedConvert) {
      final val = _ModelAddRequest(
        ref: $checkedConvert('ref', (v) => v as String),
        name: $checkedConvert('name', (v) => v as String?),
      );
      return val;
    });

Map<String, dynamic> _$ModelAddRequestToJson(_ModelAddRequest instance) => <String, dynamic>{
  'ref': instance.ref,
  'name': ?instance.name,
};

_ModelEngineRequest _$ModelEngineRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_ModelEngineRequest', json, ($checkedConvert) {
      final val = _ModelEngineRequest(
        action: $checkedConvert(
          'action',
          (v) => $enumDecode(_$ModelEngineActionEnumMap, v, unknownValue: ModelEngineAction.unknown),
        ),
        backend: $checkedConvert(
          'backend',
          (v) => $enumDecodeNullable(_$ModelEngineBackendEnumMap, v, unknownValue: ModelEngineBackend.unknown),
        ),
        version: $checkedConvert('version', (v) => v as String?),
        confirm: $checkedConvert('confirm', (v) => v as bool?),
      );
      return val;
    });

Map<String, dynamic> _$ModelEngineRequestToJson(_ModelEngineRequest instance) => <String, dynamic>{
  'action': _$ModelEngineActionEnumMap[instance.action]!,
  'backend': ?_$ModelEngineBackendEnumMap[instance.backend],
  'version': ?instance.version,
  'confirm': ?instance.confirm,
};

const _$ModelEngineActionEnumMap = {
  ModelEngineAction.update: 'update',
  ModelEngineAction.reset: 'reset',
  ModelEngineAction.unknown: 'unknown',
};

const _$ModelEngineBackendEnumMap = {
  ModelEngineBackend.llamacpp: 'llamacpp',
  ModelEngineBackend.basalt: 'basalt',
  ModelEngineBackend.unknown: 'unknown',
};
