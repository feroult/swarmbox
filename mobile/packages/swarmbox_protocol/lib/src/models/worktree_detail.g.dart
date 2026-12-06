// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'worktree_detail.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_WorktreeDetail _$WorktreeDetailFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_WorktreeDetail',
  json,
  ($checkedConvert) {
    final val = _WorktreeDetail(
      serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
      seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
      worktreeId: $checkedConvert('worktree_id', (v) => v as String),
      folderId: $checkedConvert('folder_id', (v) => v as String),
      path: $checkedConvert('path', (v) => v as String),
      branch: $checkedConvert('branch', (v) => v as String?),
      base: $checkedConvert('base', (v) => v as String),
      head: $checkedConvert('head', (v) => v as String),
      ahead: $checkedConvert('ahead', (v) => (v as num).toInt()),
      behind: $checkedConvert('behind', (v) => (v as num).toInt()),
      uncommitted: $checkedConvert('uncommitted', (v) => (v as num).toInt()),
      canMerge: $checkedConvert('can_merge', (v) => v as bool),
      mergeBlock: $checkedConvert(
        'merge_block',
        (v) => $enumDecodeNullable(_$MergeBlockEnumMap, v, unknownValue: MergeBlock.unknown),
      ),
      landed: $checkedConvert('landed', (v) => v as bool),
      conflictFiles: $checkedConvert(
        'conflict_files',
        (v) => (v as List<dynamic>?)?.map((e) => e as String).toList() ?? const <String>[],
      ),
      commits: $checkedConvert(
        'commits',
        (v) =>
            (v as List<dynamic>?)?.map((e) => WorktreeCommit.fromJson(e as Map<String, dynamic>)).toList() ??
            const <WorktreeCommit>[],
      ),
      diffstat: $checkedConvert('diffstat', (v) => DiffStat.fromJson(v as Map<String, dynamic>)),
      files: $checkedConvert(
        'files',
        (v) =>
            (v as List<dynamic>?)?.map((e) => ChangedFile.fromJson(e as Map<String, dynamic>)).toList() ??
            const <ChangedFile>[],
      ),
      main: $checkedConvert('main', (v) => MainCheckout.fromJson(v as Map<String, dynamic>)),
    );
    return val;
  },
  fieldKeyMap: const {
    'serverTime': 'server_time',
    'worktreeId': 'worktree_id',
    'folderId': 'folder_id',
    'canMerge': 'can_merge',
    'mergeBlock': 'merge_block',
    'conflictFiles': 'conflict_files',
  },
);

Map<String, dynamic> _$WorktreeDetailToJson(_WorktreeDetail instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'worktree_id': instance.worktreeId,
  'folder_id': instance.folderId,
  'path': instance.path,
  'branch': instance.branch,
  'base': instance.base,
  'head': instance.head,
  'ahead': instance.ahead,
  'behind': instance.behind,
  'uncommitted': instance.uncommitted,
  'can_merge': instance.canMerge,
  'merge_block': _$MergeBlockEnumMap[instance.mergeBlock],
  'landed': instance.landed,
  'conflict_files': instance.conflictFiles,
  'commits': instance.commits.map((e) => e.toJson()).toList(),
  'diffstat': instance.diffstat.toJson(),
  'files': instance.files.map((e) => e.toJson()).toList(),
  'main': instance.main.toJson(),
};

const _$MergeBlockEnumMap = {
  MergeBlock.baseMissing: 'base_missing',
  MergeBlock.detachedHead: 'detached_head',
  MergeBlock.baseCheckedOutElsewhere: 'base_checked_out_elsewhere',
  MergeBlock.unknown: 'unknown',
};

_WorktreeCommit _$WorktreeCommitFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_WorktreeCommit', json, ($checkedConvert) {
      final val = _WorktreeCommit(
        sha: $checkedConvert('sha', (v) => v as String),
        subject: $checkedConvert('subject', (v) => v as String),
        author: $checkedConvert('author', (v) => v as String),
        time: $checkedConvert('time', (v) => const TimestampConverter().fromJson(v as String)),
      );
      return val;
    });

Map<String, dynamic> _$WorktreeCommitToJson(_WorktreeCommit instance) => <String, dynamic>{
  'sha': instance.sha,
  'subject': instance.subject,
  'author': instance.author,
  'time': const TimestampConverter().toJson(instance.time),
};

_DiffStat _$DiffStatFromJson(Map<String, dynamic> json) => $checkedCreate('_DiffStat', json, ($checkedConvert) {
  final val = _DiffStat(
    files: $checkedConvert('files', (v) => (v as num).toInt()),
    insertions: $checkedConvert('insertions', (v) => (v as num).toInt()),
    deletions: $checkedConvert('deletions', (v) => (v as num).toInt()),
  );
  return val;
});

Map<String, dynamic> _$DiffStatToJson(_DiffStat instance) => <String, dynamic>{
  'files': instance.files,
  'insertions': instance.insertions,
  'deletions': instance.deletions,
};

_ChangedFile _$ChangedFileFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_ChangedFile', json, ($checkedConvert) {
      final val = _ChangedFile(
        path: $checkedConvert('path', (v) => v as String),
        status: $checkedConvert('status', (v) => $enumDecode(_$FileChangeEnumMap, v, unknownValue: FileChange.unknown)),
        added: $checkedConvert('added', (v) => (v as num).toInt()),
        deleted: $checkedConvert('deleted', (v) => (v as num).toInt()),
      );
      return val;
    });

Map<String, dynamic> _$ChangedFileToJson(_ChangedFile instance) => <String, dynamic>{
  'path': instance.path,
  'status': _$FileChangeEnumMap[instance.status]!,
  'added': instance.added,
  'deleted': instance.deleted,
};

const _$FileChangeEnumMap = {
  FileChange.added: 'added',
  FileChange.modified: 'modified',
  FileChange.deleted: 'deleted',
  FileChange.renamed: 'renamed',
  FileChange.copied: 'copied',
  FileChange.typeChanged: 'type_changed',
  FileChange.unknown: 'unknown',
};

_MainCheckout _$MainCheckoutFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_MainCheckout', json, ($checkedConvert) {
      final val = _MainCheckout(
        branch: $checkedConvert('branch', (v) => v as String?),
        uncommitted: $checkedConvert('uncommitted', (v) => (v as num).toInt()),
        upstream: $checkedConvert('upstream', (v) => v as String?),
        ahead: $checkedConvert('ahead', (v) => (v as num).toInt()),
        behind: $checkedConvert('behind', (v) => (v as num).toInt()),
        push: $checkedConvert('push', (v) => v == null ? null : PushJob.fromJson(v as Map<String, dynamic>)),
      );
      return val;
    });

Map<String, dynamic> _$MainCheckoutToJson(_MainCheckout instance) => <String, dynamic>{
  'branch': instance.branch,
  'uncommitted': instance.uncommitted,
  'upstream': instance.upstream,
  'ahead': instance.ahead,
  'behind': instance.behind,
  'push': instance.push?.toJson(),
};

_PushJob _$PushJobFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_PushJob',
  json,
  ($checkedConvert) {
    final val = _PushJob(
      jobId: $checkedConvert('job_id', (v) => v as String),
      state: $checkedConvert('state', (v) => $enumDecode(_$PushStateEnumMap, v, unknownValue: PushState.unknown)),
      phase: $checkedConvert('phase', (v) => $enumDecode(_$PushPhaseEnumMap, v, unknownValue: PushPhase.unknown)),
      hook: $checkedConvert('hook', (v) => v as String?),
      branch: $checkedConvert('branch', (v) => v as String),
      upstream: $checkedConvert('upstream', (v) => v as String?),
      startedAt: $checkedConvert('started_at', (v) => const TimestampConverter().fromJson(v as String)),
      finishedAt: $checkedConvert('finished_at', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      elapsedMs: $checkedConvert('elapsed_ms', (v) => (v as num).toInt()),
      output: $checkedConvert('output', (v) => v as String),
      error: $checkedConvert('error', (v) => v as String?),
      commits: $checkedConvert('commits', (v) => (v as num?)?.toInt()),
    );
    return val;
  },
  fieldKeyMap: const {
    'jobId': 'job_id',
    'startedAt': 'started_at',
    'finishedAt': 'finished_at',
    'elapsedMs': 'elapsed_ms',
  },
);

Map<String, dynamic> _$PushJobToJson(_PushJob instance) => <String, dynamic>{
  'job_id': instance.jobId,
  'state': _$PushStateEnumMap[instance.state]!,
  'phase': _$PushPhaseEnumMap[instance.phase]!,
  'hook': instance.hook,
  'branch': instance.branch,
  'upstream': instance.upstream,
  'started_at': const TimestampConverter().toJson(instance.startedAt),
  'finished_at': const NullableTimestampConverter().toJson(instance.finishedAt),
  'elapsed_ms': instance.elapsedMs,
  'output': instance.output,
  'error': instance.error,
  'commits': instance.commits,
};

const _$PushStateEnumMap = {
  PushState.pushing: 'pushing',
  PushState.pushed: 'pushed',
  PushState.pushFailed: 'push_failed',
  PushState.unknown: 'unknown',
};

const _$PushPhaseEnumMap = {PushPhase.hook: 'hook', PushPhase.send: 'send', PushPhase.unknown: 'unknown'};

_PushStarted _$PushStartedFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_PushStarted', json, ($checkedConvert) {
      final val = _PushStarted(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        job: $checkedConvert('job', (v) => PushJob.fromJson(v as Map<String, dynamic>)),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$PushStartedToJson(_PushStarted instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'job': instance.job.toJson(),
};

_WorktreeDiff _$WorktreeDiffFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_WorktreeDiff', json, ($checkedConvert) {
      final val = _WorktreeDiff(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        worktreeId: $checkedConvert('worktree_id', (v) => v as String),
        base: $checkedConvert('base', (v) => v as String),
        branch: $checkedConvert('branch', (v) => v as String?),
        file: $checkedConvert('file', (v) => v as String?),
        text: $checkedConvert('text', (v) => v as String),
        truncated: $checkedConvert('truncated', (v) => v as bool),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time', 'worktreeId': 'worktree_id'});

Map<String, dynamic> _$WorktreeDiffToJson(_WorktreeDiff instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'worktree_id': instance.worktreeId,
  'base': instance.base,
  'branch': instance.branch,
  'file': instance.file,
  'text': instance.text,
  'truncated': instance.truncated,
};

_SyncWorktreeRequest _$SyncWorktreeRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_SyncWorktreeRequest', json, ($checkedConvert) {
      final val = _SyncWorktreeRequest(rebase: $checkedConvert('rebase', (v) => v as bool?));
      return val;
    });

Map<String, dynamic> _$SyncWorktreeRequestToJson(_SyncWorktreeRequest instance) => <String, dynamic>{
  'rebase': ?instance.rebase,
};

_SyncWorktreeResult _$SyncWorktreeResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_SyncWorktreeResult', json, ($checkedConvert) {
      final val = _SyncWorktreeResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        synced: $checkedConvert('synced', (v) => v as bool),
        conflict: $checkedConvert('conflict', (v) => v as bool),
        mode: $checkedConvert('mode', (v) => $enumDecode(_$SyncModeEnumMap, v, unknownValue: SyncMode.unknown)),
        files: $checkedConvert(
          'files',
          (v) => (v as List<dynamic>?)?.map((e) => e as String).toList() ?? const <String>[],
        ),
        ahead: $checkedConvert('ahead', (v) => (v as num).toInt()),
        behind: $checkedConvert('behind', (v) => (v as num).toInt()),
        message: $checkedConvert('message', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$SyncWorktreeResultToJson(_SyncWorktreeResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'synced': instance.synced,
  'conflict': instance.conflict,
  'mode': _$SyncModeEnumMap[instance.mode]!,
  'files': instance.files,
  'ahead': instance.ahead,
  'behind': instance.behind,
  'message': instance.message,
};

const _$SyncModeEnumMap = {SyncMode.merge: 'merge', SyncMode.rebase: 'rebase', SyncMode.unknown: 'unknown'};

_RemoveWorktreeRequest _$RemoveWorktreeRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_RemoveWorktreeRequest', json, ($checkedConvert) {
      final val = _RemoveWorktreeRequest(
        confirm: $checkedConvert('confirm', (v) => v as bool? ?? true),
        force: $checkedConvert('force', (v) => v as bool?),
      );
      return val;
    });

Map<String, dynamic> _$RemoveWorktreeRequestToJson(_RemoveWorktreeRequest instance) => <String, dynamic>{
  'confirm': instance.confirm,
  'force': ?instance.force,
};
