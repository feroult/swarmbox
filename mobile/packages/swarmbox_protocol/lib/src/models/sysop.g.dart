// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sysop.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Sysop _$SysopFromJson(Map<String, dynamic> json) => $checkedCreate('_Sysop', json, ($checkedConvert) {
  final val = _Sysop(
    up: $checkedConvert('up', (v) => v as bool),
    bus: $checkedConvert('bus', (v) => $enumDecode(_$BusStateEnumMap, v, unknownValue: BusState.unknown)),
    state: $checkedConvert('state', (v) => $enumDecode(_$SysopStateEnumMap, v, unknownValue: SysopState.unknown)),
    sentence: $checkedConvert('sentence', (v) => v as String),
    autonomy: $checkedConvert('autonomy', (v) => $enumDecode(_$AutonomyEnumMap, v, unknownValue: Autonomy.unknown)),
    queueLen: $checkedConvert('queue_len', (v) => (v as num).toInt()),
    goals: $checkedConvert(
      'goals',
      (v) => (v as List<dynamic>?)?.map((e) => Goal.fromJson(e as Map<String, dynamic>)).toList() ?? const <Goal>[],
    ),
  );
  return val;
}, fieldKeyMap: const {'queueLen': 'queue_len'});

Map<String, dynamic> _$SysopToJson(_Sysop instance) => <String, dynamic>{
  'up': instance.up,
  'bus': _$BusStateEnumMap[instance.bus]!,
  'state': _$SysopStateEnumMap[instance.state]!,
  'sentence': instance.sentence,
  'autonomy': _$AutonomyEnumMap[instance.autonomy]!,
  'queue_len': instance.queueLen,
  'goals': instance.goals.map((e) => e.toJson()).toList(),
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
