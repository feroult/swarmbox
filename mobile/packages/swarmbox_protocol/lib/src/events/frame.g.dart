// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'frame.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

HelloFrame _$HelloFrameFromJson(Map<String, dynamic> json) => $checkedCreate(
  'HelloFrame',
  json,
  ($checkedConvert) {
    final val = HelloFrame(
      headSeq: $checkedConvert('head_seq', (v) => const SeqConverter().fromJson(v as String)),
      epoch: $checkedConvert('epoch', (v) => v as String),
      serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
      heartbeatS: $checkedConvert('heartbeat_s', (v) => (v as num).toInt()),
      $type: $checkedConvert('type', (v) => v as String?),
    );
    return val;
  },
  fieldKeyMap: const {
    'headSeq': 'head_seq',
    'serverTime': 'server_time',
    'heartbeatS': 'heartbeat_s',
    r'$type': 'type',
  },
);

Map<String, dynamic> _$HelloFrameToJson(HelloFrame instance) => <String, dynamic>{
  'head_seq': const SeqConverter().toJson(instance.headSeq),
  'epoch': instance.epoch,
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'heartbeat_s': instance.heartbeatS,
  'type': instance.$type,
};

ResetFrame _$ResetFrameFromJson(Map<String, dynamic> json) => $checkedCreate('ResetFrame', json, ($checkedConvert) {
  final val = ResetFrame(
    reason: $checkedConvert('reason', (v) => $enumDecode(_$ResetReasonEnumMap, v, unknownValue: ResetReason.unknown)),
    $type: $checkedConvert('type', (v) => v as String?),
  );
  return val;
}, fieldKeyMap: const {r'$type': 'type'});

Map<String, dynamic> _$ResetFrameToJson(ResetFrame instance) => <String, dynamic>{
  'reason': _$ResetReasonEnumMap[instance.reason]!,
  'type': instance.$type,
};

const _$ResetReasonEnumMap = {
  ResetReason.tooOld: 'too_old',
  ResetReason.newEpoch: 'new_epoch',
  ResetReason.unknown: 'unknown',
};

PingFrame _$PingFrameFromJson(Map<String, dynamic> json) => $checkedCreate('PingFrame', json, ($checkedConvert) {
  final val = PingFrame($type: $checkedConvert('type', (v) => v as String?));
  return val;
}, fieldKeyMap: const {r'$type': 'type'});

Map<String, dynamic> _$PingFrameToJson(PingFrame instance) => <String, dynamic>{'type': instance.$type};

PongFrame _$PongFrameFromJson(Map<String, dynamic> json) => $checkedCreate('PongFrame', json, ($checkedConvert) {
  final val = PongFrame($type: $checkedConvert('type', (v) => v as String?));
  return val;
}, fieldKeyMap: const {r'$type': 'type'});

Map<String, dynamic> _$PongFrameToJson(PongFrame instance) => <String, dynamic>{'type': instance.$type};

PresenceFrame _$PresenceFrameFromJson(Map<String, dynamic> json) => $checkedCreate('PresenceFrame', json, (
  $checkedConvert,
) {
  final val = PresenceFrame(
    state: $checkedConvert('state', (v) => $enumDecode(_$PresenceStateEnumMap, v, unknownValue: PresenceState.unknown)),
    agentId: $checkedConvert('agent_id', (v) => v as String?),
    $type: $checkedConvert('type', (v) => v as String?),
  );
  return val;
}, fieldKeyMap: const {'agentId': 'agent_id', r'$type': 'type'});

Map<String, dynamic> _$PresenceFrameToJson(PresenceFrame instance) => <String, dynamic>{
  'state': _$PresenceStateEnumMap[instance.state]!,
  'agent_id': ?instance.agentId,
  'type': instance.$type,
};

const _$PresenceStateEnumMap = {
  PresenceState.foreground: 'foreground',
  PresenceState.background: 'background',
  PresenceState.unknown: 'unknown',
};

AckFrame _$AckFrameFromJson(Map<String, dynamic> json) => $checkedCreate('AckFrame', json, ($checkedConvert) {
  final val = AckFrame(
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    $type: $checkedConvert('type', (v) => v as String?),
  );
  return val;
}, fieldKeyMap: const {r'$type': 'type'});

Map<String, dynamic> _$AckFrameToJson(AckFrame instance) => <String, dynamic>{
  'seq': const SeqConverter().toJson(instance.seq),
  'type': instance.$type,
};

ReadSyncedFrame _$ReadSyncedFrameFromJson(Map<String, dynamic> json) => $checkedCreate('ReadSyncedFrame', json, (
  $checkedConvert,
) {
  final val = ReadSyncedFrame(
    seenSeq: $checkedConvert('seen_seq', (v) => const NullableSeqConverter().fromJson(v as String?)),
    seenAgents: $checkedConvert(
      'seen_agents',
      (v) => v == null ? const <String, DateTime>{} : const TimestampMapConverter().fromJson(v as Map<String, dynamic>),
    ),
    $type: $checkedConvert('type', (v) => v as String?),
  );
  return val;
}, fieldKeyMap: const {'seenSeq': 'seen_seq', 'seenAgents': 'seen_agents', r'$type': 'type'});

Map<String, dynamic> _$ReadSyncedFrameToJson(ReadSyncedFrame instance) => <String, dynamic>{
  'seen_seq': const NullableSeqConverter().toJson(instance.seenSeq),
  'seen_agents': const TimestampMapConverter().toJson(instance.seenAgents),
  'type': instance.$type,
};

AgentPulseFrame _$AgentPulseFrameFromJson(Map<String, dynamic> json) =>
    $checkedCreate('AgentPulseFrame', json, ($checkedConvert) {
      final val = AgentPulseFrame(
        agentId: $checkedConvert('agent_id', (v) => v as String),
        kind: $checkedConvert('kind', (v) => $enumDecode(_$PulseKindEnumMap, v, unknownValue: PulseKind.unknown)),
        label: $checkedConvert('label', (v) => v as String),
        progress: $checkedConvert('progress', (v) => (v as num?)?.toInt()),
        $type: $checkedConvert('type', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'agentId': 'agent_id', r'$type': 'type'});

Map<String, dynamic> _$AgentPulseFrameToJson(AgentPulseFrame instance) => <String, dynamic>{
  'agent_id': instance.agentId,
  'kind': _$PulseKindEnumMap[instance.kind]!,
  'label': instance.label,
  'progress': ?instance.progress,
  'type': instance.$type,
};

const _$PulseKindEnumMap = {
  PulseKind.edit: 'edit',
  PulseKind.shell: 'shell',
  PulseKind.test: 'test',
  PulseKind.search: 'search',
  PulseKind.think: 'think',
  PulseKind.other: 'other',
  PulseKind.unknown: 'unknown',
};

UnknownFrame _$UnknownFrameFromJson(Map<String, dynamic> json) =>
    $checkedCreate('UnknownFrame', json, ($checkedConvert) {
      final val = UnknownFrame($type: $checkedConvert('type', (v) => v as String?));
      return val;
    }, fieldKeyMap: const {r'$type': 'type'});

Map<String, dynamic> _$UnknownFrameToJson(UnknownFrame instance) => <String, dynamic>{'type': instance.$type};
