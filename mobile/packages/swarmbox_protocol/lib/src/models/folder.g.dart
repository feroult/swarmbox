// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'folder.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Folder _$FolderFromJson(Map<String, dynamic> json) => $checkedCreate('_Folder', json, ($checkedConvert) {
  final val = _Folder(
    folderId: $checkedConvert('folder_id', (v) => v as String),
    name: $checkedConvert('name', (v) => v as String),
    path: $checkedConvert('path', (v) => v as String),
    git: $checkedConvert('git', (v) => v as bool),
    branch: $checkedConvert('branch', (v) => v as String?),
    uncommitted: $checkedConvert('uncommitted', (v) => (v as num?)?.toInt()),
    ahead: $checkedConvert('ahead', (v) => (v as num?)?.toInt()),
    behind: $checkedConvert('behind', (v) => (v as num?)?.toInt()),
    upstream: $checkedConvert('upstream', (v) => v as String?),
    context: $checkedConvert('context', (v) => v == null ? null : RepoContext.fromJson(v as Map<String, dynamic>)),
  );
  return val;
}, fieldKeyMap: const {'folderId': 'folder_id'});

Map<String, dynamic> _$FolderToJson(_Folder instance) => <String, dynamic>{
  'folder_id': instance.folderId,
  'name': instance.name,
  'path': instance.path,
  'git': instance.git,
  'branch': instance.branch,
  'uncommitted': instance.uncommitted,
  'ahead': instance.ahead,
  'behind': instance.behind,
  'upstream': instance.upstream,
  'context': instance.context?.toJson(),
};

_RepoContext _$RepoContextFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_RepoContext', json, ($checkedConvert) {
      final val = _RepoContext(
        state: $checkedConvert(
          'state',
          (v) => $enumDecode(_$RepoContextStateEnumMap, v, unknownValue: RepoContextState.unknown),
        ),
        writtenAt: $checkedConvert('written_at', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      );
      return val;
    }, fieldKeyMap: const {'writtenAt': 'written_at'});

Map<String, dynamic> _$RepoContextToJson(_RepoContext instance) => <String, dynamic>{
  'state': _$RepoContextStateEnumMap[instance.state]!,
  'written_at': const NullableTimestampConverter().toJson(instance.writtenAt),
};

const _$RepoContextStateEnumMap = {
  RepoContextState.ready: 'ready',
  RepoContextState.writing: 'writing',
  RepoContextState.stuck: 'stuck',
  RepoContextState.failed: 'failed',
  RepoContextState.unknown: 'unknown',
};
