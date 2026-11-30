// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'box_event.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_EventSubject _$EventSubjectFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_EventSubject', json, ($checkedConvert) {
      final val = _EventSubject(
        goalId: $checkedConvert('goal_id', (v) => v as String?),
        agentId: $checkedConvert('agent_id', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'goalId': 'goal_id', 'agentId': 'agent_id'});

Map<String, dynamic> _$EventSubjectToJson(_EventSubject instance) => <String, dynamic>{
  'goal_id': ?instance.goalId,
  'agent_id': ?instance.agentId,
};

_EventOrigin _$EventOriginFromJson(Map<String, dynamic> json) => $checkedCreate('_EventOrigin', json, (
  $checkedConvert,
) {
  final val = _EventOrigin(
    source: $checkedConvert('source', (v) => $enumDecode(_$OriginSourceEnumMap, v, unknownValue: OriginSource.unknown)),
    deviceId: $checkedConvert('device_id', (v) => v as String?),
    clientId: $checkedConvert('client_id', (v) => v as String?),
  );
  return val;
}, fieldKeyMap: const {'deviceId': 'device_id', 'clientId': 'client_id'});

Map<String, dynamic> _$EventOriginToJson(_EventOrigin instance) => <String, dynamic>{
  'source': _$OriginSourceEnumMap[instance.source]!,
  'device_id': instance.deviceId,
  'client_id': instance.clientId,
};

const _$OriginSourceEnumMap = {
  OriginSource.box: 'box',
  OriginSource.sysop: 'sysop',
  OriginSource.app: 'app',
  OriginSource.unknown: 'unknown',
};
