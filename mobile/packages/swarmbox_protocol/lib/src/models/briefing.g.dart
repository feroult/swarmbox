// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'briefing.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Briefing _$BriefingFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_Briefing',
  json,
  ($checkedConvert) {
    final val = _Briefing(
      serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
      seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
      headline: $checkedConvert('headline', (v) => v as String),
      needsYou: $checkedConvert(
        'needs_you',
        (v) =>
            (v as List<dynamic>?)?.map((e) => BriefingItem.fromJson(e as Map<String, dynamic>)).toList() ??
            const <BriefingItem>[],
      ),
      completed: $checkedConvert(
        'completed',
        (v) =>
            (v as List<dynamic>?)?.map((e) => BriefingItem.fromJson(e as Map<String, dynamic>)).toList() ??
            const <BriefingItem>[],
      ),
      working: $checkedConvert(
        'working',
        (v) =>
            (v as List<dynamic>?)?.map((e) => BriefingItem.fromJson(e as Map<String, dynamic>)).toList() ??
            const <BriefingItem>[],
      ),
      worktreesReady: $checkedConvert(
        'worktrees_ready',
        (v) =>
            (v as List<dynamic>?)?.map((e) => BriefingWorktree.fromJson(e as Map<String, dynamic>)).toList() ??
            const <BriefingWorktree>[],
      ),
      sinceSeq: $checkedConvert('since_seq', (v) => const NullableSeqConverter().fromJson(v as String?)),
    );
    return val;
  },
  fieldKeyMap: const {
    'serverTime': 'server_time',
    'needsYou': 'needs_you',
    'worktreesReady': 'worktrees_ready',
    'sinceSeq': 'since_seq',
  },
);

Map<String, dynamic> _$BriefingToJson(_Briefing instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'headline': instance.headline,
  'needs_you': instance.needsYou.map((e) => e.toJson()).toList(),
  'completed': instance.completed.map((e) => e.toJson()).toList(),
  'working': instance.working.map((e) => e.toJson()).toList(),
  'worktrees_ready': instance.worktreesReady.map((e) => e.toJson()).toList(),
  'since_seq': const NullableSeqConverter().toJson(instance.sinceSeq),
};

_BriefingItem _$BriefingItemFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_BriefingItem', json, ($checkedConvert) {
      final val = _BriefingItem(
        kind: $checkedConvert(
          'kind',
          (v) => $enumDecode(_$BriefingItemKindEnumMap, v, unknownValue: BriefingItemKind.unknown),
        ),
        id: $checkedConvert('id', (v) => v as String),
        title: $checkedConvert('title', (v) => v as String),
        detail: $checkedConvert('detail', (v) => v as String?),
        agentId: $checkedConvert('agent_id', (v) => v as String?),
        at: $checkedConvert('at', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      );
      return val;
    }, fieldKeyMap: const {'agentId': 'agent_id'});

Map<String, dynamic> _$BriefingItemToJson(_BriefingItem instance) => <String, dynamic>{
  'kind': _$BriefingItemKindEnumMap[instance.kind]!,
  'id': instance.id,
  'title': instance.title,
  'detail': instance.detail,
  'agent_id': instance.agentId,
  'at': const NullableTimestampConverter().toJson(instance.at),
};

const _$BriefingItemKindEnumMap = {
  BriefingItemKind.approval: 'approval',
  BriefingItemKind.question: 'question',
  BriefingItemKind.dialog: 'dialog',
  BriefingItemKind.blocked: 'blocked',
  BriefingItemKind.stalled: 'stalled',
  BriefingItemKind.error: 'error',
  BriefingItemKind.done: 'done',
  BriefingItemKind.working: 'working',
  BriefingItemKind.unknown: 'unknown',
};

_BriefingWorktree _$BriefingWorktreeFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_BriefingWorktree', json, ($checkedConvert) {
      final val = _BriefingWorktree(
        worktreeId: $checkedConvert('worktree_id', (v) => v as String),
        folderId: $checkedConvert('folder_id', (v) => v as String),
        branch: $checkedConvert('branch', (v) => v as String),
        base: $checkedConvert('base', (v) => v as String),
        ahead: $checkedConvert('ahead', (v) => (v as num).toInt()),
        canMerge: $checkedConvert('can_merge', (v) => v as bool),
        conflicts: $checkedConvert('conflicts', (v) => (v as num).toInt()),
      );
      return val;
    }, fieldKeyMap: const {'worktreeId': 'worktree_id', 'folderId': 'folder_id', 'canMerge': 'can_merge'});

Map<String, dynamic> _$BriefingWorktreeToJson(_BriefingWorktree instance) => <String, dynamic>{
  'worktree_id': instance.worktreeId,
  'folder_id': instance.folderId,
  'branch': instance.branch,
  'base': instance.base,
  'ahead': instance.ahead,
  'can_merge': instance.canMerge,
  'conflicts': instance.conflicts,
};
