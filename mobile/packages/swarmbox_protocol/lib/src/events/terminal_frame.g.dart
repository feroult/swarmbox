// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'terminal_frame.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TerminalHelloFrame _$TerminalHelloFrameFromJson(Map<String, dynamic> json) =>
    $checkedCreate('TerminalHelloFrame', json, ($checkedConvert) {
      final val = TerminalHelloFrame(
        agentId: $checkedConvert('agent_id', (v) => v as String),
        heartbeatS: $checkedConvert('heartbeat_s', (v) => (v as num).toInt()),
        $type: $checkedConvert('type', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'agentId': 'agent_id', 'heartbeatS': 'heartbeat_s', r'$type': 'type'});

Map<String, dynamic> _$TerminalHelloFrameToJson(TerminalHelloFrame instance) => <String, dynamic>{
  'agent_id': instance.agentId,
  'heartbeat_s': instance.heartbeatS,
  'type': instance.$type,
};

TerminalReplayFrame _$TerminalReplayFrameFromJson(Map<String, dynamic> json) =>
    $checkedCreate('TerminalReplayFrame', json, ($checkedConvert) {
      final val = TerminalReplayFrame(
        cols: $checkedConvert('cols', (v) => (v as num).toInt()),
        rows: $checkedConvert('rows', (v) => (v as num).toInt()),
        altScreen: $checkedConvert('alt_screen', (v) => v as bool?),
        $type: $checkedConvert('type', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'altScreen': 'alt_screen', r'$type': 'type'});

Map<String, dynamic> _$TerminalReplayFrameToJson(TerminalReplayFrame instance) => <String, dynamic>{
  'cols': instance.cols,
  'rows': instance.rows,
  'alt_screen': ?instance.altScreen,
  'type': instance.$type,
};

TerminalSizeFrame _$TerminalSizeFrameFromJson(Map<String, dynamic> json) =>
    $checkedCreate('TerminalSizeFrame', json, ($checkedConvert) {
      final val = TerminalSizeFrame(
        cols: $checkedConvert('cols', (v) => (v as num).toInt()),
        rows: $checkedConvert('rows', (v) => (v as num).toInt()),
        $type: $checkedConvert('type', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {r'$type': 'type'});

Map<String, dynamic> _$TerminalSizeFrameToJson(TerminalSizeFrame instance) => <String, dynamic>{
  'cols': instance.cols,
  'rows': instance.rows,
  'type': instance.$type,
};

TerminalPingFrame _$TerminalPingFrameFromJson(Map<String, dynamic> json) =>
    $checkedCreate('TerminalPingFrame', json, ($checkedConvert) {
      final val = TerminalPingFrame($type: $checkedConvert('type', (v) => v as String?));
      return val;
    }, fieldKeyMap: const {r'$type': 'type'});

Map<String, dynamic> _$TerminalPingFrameToJson(TerminalPingFrame instance) => <String, dynamic>{'type': instance.$type};

TerminalPongFrame _$TerminalPongFrameFromJson(Map<String, dynamic> json) =>
    $checkedCreate('TerminalPongFrame', json, ($checkedConvert) {
      final val = TerminalPongFrame($type: $checkedConvert('type', (v) => v as String?));
      return val;
    }, fieldKeyMap: const {r'$type': 'type'});

Map<String, dynamic> _$TerminalPongFrameToJson(TerminalPongFrame instance) => <String, dynamic>{'type': instance.$type};

UnknownTerminalFrame _$UnknownTerminalFrameFromJson(Map<String, dynamic> json) =>
    $checkedCreate('UnknownTerminalFrame', json, ($checkedConvert) {
      final val = UnknownTerminalFrame($type: $checkedConvert('type', (v) => v as String?));
      return val;
    }, fieldKeyMap: const {r'$type': 'type'});

Map<String, dynamic> _$UnknownTerminalFrameToJson(UnknownTerminalFrame instance) => <String, dynamic>{
  'type': instance.$type,
};
