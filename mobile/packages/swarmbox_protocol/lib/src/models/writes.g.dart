// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'writes.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_PreviewShareResult _$PreviewShareResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_PreviewShareResult', json, ($checkedConvert) {
      final val = _PreviewShareResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        port: $checkedConvert('port', (v) => (v as num).toInt()),
        name: $checkedConvert('name', (v) => v as String?),
        urls: $checkedConvert('urls', (v) => PreviewUrls.fromJson(v as Map<String, dynamic>)),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$PreviewShareResultToJson(_PreviewShareResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'port': instance.port,
  'name': instance.name,
  'urls': instance.urls.toJson(),
};

_RemovePreviewRequest _$RemovePreviewRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_RemovePreviewRequest', json, ($checkedConvert) {
      final val = _RemovePreviewRequest(confirm: $checkedConvert('confirm', (v) => v as bool?));
      return val;
    });

Map<String, dynamic> _$RemovePreviewRequestToJson(_RemovePreviewRequest instance) => <String, dynamic>{
  'confirm': ?instance.confirm,
};

_PreviewRemoveResult _$PreviewRemoveResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_PreviewRemoveResult', json, ($checkedConvert) {
      final val = _PreviewRemoveResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        removed: $checkedConvert(
          'removed',
          (v) => (v as List<dynamic>?)?.map((e) => (e as num).toInt()).toList() ?? const <int>[],
        ),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$PreviewRemoveResultToJson(_PreviewRemoveResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'removed': instance.removed,
};

_RenameParkedRequest _$RenameParkedRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_RenameParkedRequest', json, ($checkedConvert) {
      final val = _RenameParkedRequest(title: $checkedConvert('title', (v) => v as String));
      return val;
    });

Map<String, dynamic> _$RenameParkedRequestToJson(_RenameParkedRequest instance) => <String, dynamic>{
  'title': instance.title,
};

_ForgetParkedRequest _$ForgetParkedRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_ForgetParkedRequest', json, ($checkedConvert) {
      final val = _ForgetParkedRequest(confirm: $checkedConvert('confirm', (v) => v as bool? ?? true));
      return val;
    });

Map<String, dynamic> _$ForgetParkedRequestToJson(_ForgetParkedRequest instance) => <String, dynamic>{
  'confirm': instance.confirm,
};

_CommitWorktreeRequest _$CommitWorktreeRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_CommitWorktreeRequest', json, ($checkedConvert) {
      final val = _CommitWorktreeRequest(
        thenMerge: $checkedConvert(
          'then_merge',
          (v) => v == null ? null : MergeWorktreeRequest.fromJson(v as Map<String, dynamic>),
        ),
      );
      return val;
    }, fieldKeyMap: const {'thenMerge': 'then_merge'});

Map<String, dynamic> _$CommitWorktreeRequestToJson(_CommitWorktreeRequest instance) => <String, dynamic>{
  'then_merge': ?instance.thenMerge?.toJson(),
};

_WorktreeAgentResult _$WorktreeAgentResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_WorktreeAgentResult', json, ($checkedConvert) {
      final val = _WorktreeAgentResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        agentId: $checkedConvert('agent_id', (v) => v as String?),
        queued: $checkedConvert('queued', (v) => v as bool),
        goalId: $checkedConvert('goal_id', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time', 'agentId': 'agent_id', 'goalId': 'goal_id'});

Map<String, dynamic> _$WorktreeAgentResultToJson(_WorktreeAgentResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'agent_id': instance.agentId,
  'queued': instance.queued,
  'goal_id': instance.goalId,
};

_RepoMainRequest _$RepoMainRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_RepoMainRequest', json, ($checkedConvert) {
      final val = _RepoMainRequest(
        action: $checkedConvert(
          'action',
          (v) => $enumDecode(_$RepoMainActionEnumMap, v, unknownValue: RepoMainAction.unknown),
        ),
        confirm: $checkedConvert('confirm', (v) => v as bool?),
      );
      return val;
    });

Map<String, dynamic> _$RepoMainRequestToJson(_RepoMainRequest instance) => <String, dynamic>{
  'action': _$RepoMainActionEnumMap[instance.action]!,
  'confirm': ?instance.confirm,
};

const _$RepoMainActionEnumMap = {
  RepoMainAction.commit: 'commit',
  RepoMainAction.verify: 'verify',
  RepoMainAction.verifyAndPush: 'verify_and_push',
  RepoMainAction.push: 'push',
  RepoMainAction.fixPush: 'fix_push',
  RepoMainAction.undoMerge: 'undo_merge',
  RepoMainAction.unknown: 'unknown',
};

_MergeAllRequest _$MergeAllRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_MergeAllRequest', json, ($checkedConvert) {
      final val = _MergeAllRequest(
        confirm: $checkedConvert('confirm', (v) => v as bool? ?? true),
        squash: $checkedConvert('squash', (v) => v as bool?),
        clean: $checkedConvert('clean', (v) => v as bool?),
      );
      return val;
    });

Map<String, dynamic> _$MergeAllRequestToJson(_MergeAllRequest instance) => <String, dynamic>{
  'confirm': instance.confirm,
  'squash': ?instance.squash,
  'clean': ?instance.clean,
};

_MergeAllResult _$MergeAllResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_MergeAllResult', json, ($checkedConvert) {
      final val = _MergeAllResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        merged: $checkedConvert(
          'merged',
          (v) =>
              (v as List<dynamic>?)?.map((e) => MergeAllEntry.fromJson(e as Map<String, dynamic>)).toList() ??
              const <MergeAllEntry>[],
        ),
        queued: $checkedConvert(
          'queued',
          (v) =>
              (v as List<dynamic>?)?.map((e) => MergeAllEntry.fromJson(e as Map<String, dynamic>)).toList() ??
              const <MergeAllEntry>[],
        ),
        refused: $checkedConvert(
          'refused',
          (v) =>
              (v as List<dynamic>?)?.map((e) => MergeAllEntry.fromJson(e as Map<String, dynamic>)).toList() ??
              const <MergeAllEntry>[],
        ),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$MergeAllResultToJson(_MergeAllResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'merged': instance.merged.map((e) => e.toJson()).toList(),
  'queued': instance.queued.map((e) => e.toJson()).toList(),
  'refused': instance.refused.map((e) => e.toJson()).toList(),
};

_MergeAllEntry _$MergeAllEntryFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_MergeAllEntry', json, ($checkedConvert) {
      final val = _MergeAllEntry(
        worktreeId: $checkedConvert('worktree_id', (v) => v as String),
        branch: $checkedConvert('branch', (v) => v as String),
        reason: $checkedConvert(
          'reason',
          (v) => $enumDecodeNullable(_$MergeAllReasonEnumMap, v, unknownValue: MergeAllReason.unknown),
        ),
        message: $checkedConvert('message', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'worktreeId': 'worktree_id'});

Map<String, dynamic> _$MergeAllEntryToJson(_MergeAllEntry instance) => <String, dynamic>{
  'worktree_id': instance.worktreeId,
  'branch': instance.branch,
  'reason': _$MergeAllReasonEnumMap[instance.reason],
  'message': instance.message,
};

const _$MergeAllReasonEnumMap = {
  MergeAllReason.waitsForCommit: 'waits_for_commit',
  MergeAllReason.uncommitted: 'uncommitted',
  MergeAllReason.nothingToMerge: 'nothing_to_merge',
  MergeAllReason.blocked: 'blocked',
  MergeAllReason.conflict: 'conflict',
  MergeAllReason.notTried: 'not_tried',
  MergeAllReason.unknown: 'unknown',
};
