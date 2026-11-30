// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'worktree.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Worktree _$WorktreeFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_Worktree',
  json,
  ($checkedConvert) {
    final val = _Worktree(
      worktreeId: $checkedConvert('worktree_id', (v) => v as String),
      folderId: $checkedConvert('folder_id', (v) => v as String),
      branch: $checkedConvert('branch', (v) => v as String),
      base: $checkedConvert('base', (v) => v as String),
      ahead: $checkedConvert('ahead', (v) => (v as num).toInt()),
      uncommitted: $checkedConvert('uncommitted', (v) => (v as num).toInt()),
      canMerge: $checkedConvert('can_merge', (v) => v as bool),
      conflicts: $checkedConvert('conflicts', (v) => (v as num).toInt()),
      createdAt: $checkedConvert('created_at', (v) => const TimestampConverter().fromJson(v as String)),
    );
    return val;
  },
  fieldKeyMap: const {
    'worktreeId': 'worktree_id',
    'folderId': 'folder_id',
    'canMerge': 'can_merge',
    'createdAt': 'created_at',
  },
);

Map<String, dynamic> _$WorktreeToJson(_Worktree instance) => <String, dynamic>{
  'worktree_id': instance.worktreeId,
  'folder_id': instance.folderId,
  'branch': instance.branch,
  'base': instance.base,
  'ahead': instance.ahead,
  'uncommitted': instance.uncommitted,
  'can_merge': instance.canMerge,
  'conflicts': instance.conflicts,
  'created_at': const TimestampConverter().toJson(instance.createdAt),
};
