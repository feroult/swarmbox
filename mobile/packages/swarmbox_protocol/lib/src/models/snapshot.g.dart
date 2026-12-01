// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'snapshot.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Snapshot _$SnapshotFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_Snapshot',
  json,
  ($checkedConvert) {
    final val = _Snapshot(
      serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
      seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
      epoch: $checkedConvert('epoch', (v) => v as String),
      headSeq: $checkedConvert('head_seq', (v) => const SeqConverter().fromJson(v as String)),
      activeAgentId: $checkedConvert('active_agent_id', (v) => v as String?),
      agents: $checkedConvert(
        'agents',
        (v) => (v as List<dynamic>?)?.map((e) => Agent.fromJson(e as Map<String, dynamic>)).toList() ?? const <Agent>[],
      ),
      folders: $checkedConvert(
        'folders',
        (v) =>
            (v as List<dynamic>?)?.map((e) => Folder.fromJson(e as Map<String, dynamic>)).toList() ?? const <Folder>[],
      ),
      worktrees: $checkedConvert(
        'worktrees',
        (v) =>
            (v as List<dynamic>?)?.map((e) => Worktree.fromJson(e as Map<String, dynamic>)).toList() ??
            const <Worktree>[],
      ),
      parked: $checkedConvert(
        'parked',
        (v) =>
            (v as List<dynamic>?)?.map((e) => Parked.fromJson(e as Map<String, dynamic>)).toList() ?? const <Parked>[],
      ),
      sysop: $checkedConvert('sysop', (v) => v == null ? null : Sysop.fromJson(v as Map<String, dynamic>)),
      pending: $checkedConvert(
        'pending',
        (v) => v == null ? const Pending() : Pending.fromJson(v as Map<String, dynamic>),
      ),
      seenSeq: $checkedConvert('seen_seq', (v) => const NullableSeqConverter().fromJson(v as String?)),
      seenAgents: $checkedConvert(
        'seen_agents',
        (v) => const NullableTimestampMapConverter().fromJson(v as Map<String, dynamic>?),
      ),
    );
    return val;
  },
  fieldKeyMap: const {
    'serverTime': 'server_time',
    'headSeq': 'head_seq',
    'activeAgentId': 'active_agent_id',
    'seenSeq': 'seen_seq',
    'seenAgents': 'seen_agents',
  },
);

Map<String, dynamic> _$SnapshotToJson(_Snapshot instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'epoch': instance.epoch,
  'head_seq': const SeqConverter().toJson(instance.headSeq),
  'active_agent_id': instance.activeAgentId,
  'agents': instance.agents.map((e) => e.toJson()).toList(),
  'folders': instance.folders.map((e) => e.toJson()).toList(),
  'worktrees': instance.worktrees.map((e) => e.toJson()).toList(),
  'parked': instance.parked.map((e) => e.toJson()).toList(),
  'sysop': instance.sysop?.toJson(),
  'pending': instance.pending.toJson(),
  'seen_seq': ?const NullableSeqConverter().toJson(instance.seenSeq),
  'seen_agents': ?const NullableTimestampMapConverter().toJson(instance.seenAgents),
};
