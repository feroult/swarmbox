// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'commands.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AgentScreen _$AgentScreenFromJson(Map<String, dynamic> json) => $checkedCreate('_AgentScreen', json, (
  $checkedConvert,
) {
  final val = _AgentScreen(
    serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    agentId: $checkedConvert('agent_id', (v) => v as String),
    lines: $checkedConvert('lines', (v) => (v as List<dynamic>?)?.map((e) => e as String).toList() ?? const <String>[]),
    sig: $checkedConvert('sig', (v) => v as String),
    altScreen: $checkedConvert('alt_screen', (v) => v as bool),
    styles: $checkedConvert(
      'styles',
      (v) => (v as List<dynamic>?)
          ?.map((e) => (e as List<dynamic>).map((e) => ScreenRun.fromJson(e as Map<String, dynamic>)).toList())
          .toList(),
    ),
  );
  return val;
}, fieldKeyMap: const {'serverTime': 'server_time', 'agentId': 'agent_id', 'altScreen': 'alt_screen'});

Map<String, dynamic> _$AgentScreenToJson(_AgentScreen instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'agent_id': instance.agentId,
  'lines': instance.lines,
  'sig': instance.sig,
  'alt_screen': instance.altScreen,
  'styles': ?instance.styles?.map((e) => e.map((e) => e.toJson()).toList()).toList(),
};

_ScreenRun _$ScreenRunFromJson(Map<String, dynamic> json) => $checkedCreate('_ScreenRun', json, ($checkedConvert) {
  final val = _ScreenRun(
    at: $checkedConvert('at', (v) => (v as num).toInt()),
    len: $checkedConvert('len', (v) => (v as num).toInt()),
    fg: $checkedConvert('fg', (v) => v),
    bg: $checkedConvert('bg', (v) => v),
    bold: $checkedConvert('bold', (v) => v as bool?),
    dim: $checkedConvert('dim', (v) => v as bool?),
    italic: $checkedConvert('italic', (v) => v as bool?),
    underline: $checkedConvert('underline', (v) => v as bool?),
    inverse: $checkedConvert('inverse', (v) => v as bool?),
  );
  return val;
});

Map<String, dynamic> _$ScreenRunToJson(_ScreenRun instance) => <String, dynamic>{
  'at': instance.at,
  'len': instance.len,
  'fg': ?instance.fg,
  'bg': ?instance.bg,
  'bold': ?instance.bold,
  'dim': ?instance.dim,
  'italic': ?instance.italic,
  'underline': ?instance.underline,
  'inverse': ?instance.inverse,
};

_GoalRequest _$GoalRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_GoalRequest', json, ($checkedConvert) {
      final val = _GoalRequest(
        text: $checkedConvert('text', (v) => v as String),
        agentHint: $checkedConvert('agent_hint', (v) => v as String?),
        clientId: $checkedConvert('client_id', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'agentHint': 'agent_hint', 'clientId': 'client_id'});

Map<String, dynamic> _$GoalRequestToJson(_GoalRequest instance) => <String, dynamic>{
  'text': instance.text,
  'agent_hint': instance.agentHint,
  'client_id': ?instance.clientId,
};

_DecisionRequest _$DecisionRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_DecisionRequest', json, ($checkedConvert) {
      final val = _DecisionRequest(decision: $checkedConvert('decision', (v) => v as String));
      return val;
    });

Map<String, dynamic> _$DecisionRequestToJson(_DecisionRequest instance) => <String, dynamic>{
  'decision': instance.decision,
};

_AnswerRequest _$AnswerRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AnswerRequest', json, ($checkedConvert) {
      final val = _AnswerRequest(answer: $checkedConvert('answer', (v) => v as String));
      return val;
    });

Map<String, dynamic> _$AnswerRequestToJson(_AnswerRequest instance) => <String, dynamic>{'answer': instance.answer};

_SendRequest _$SendRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_SendRequest', json, ($checkedConvert) {
      final val = _SendRequest(
        mode: $checkedConvert('mode', (v) => v as String),
        text: $checkedConvert('text', (v) => v as String),
      );
      return val;
    });

Map<String, dynamic> _$SendRequestToJson(_SendRequest instance) => <String, dynamic>{
  'mode': instance.mode,
  'text': instance.text,
};

_SizeRequest _$SizeRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_SizeRequest', json, ($checkedConvert) {
      final val = _SizeRequest(
        cols: $checkedConvert('cols', (v) => (v as num).toInt()),
        rows: $checkedConvert('rows', (v) => (v as num).toInt()),
      );
      return val;
    });

Map<String, dynamic> _$SizeRequestToJson(_SizeRequest instance) => <String, dynamic>{
  'cols': instance.cols,
  'rows': instance.rows,
};

_CommandAck _$CommandAckFromJson(Map<String, dynamic> json) => $checkedCreate('_CommandAck', json, ($checkedConvert) {
  final val = _CommandAck(
    serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    ok: $checkedConvert('ok', (v) => v as bool),
    goalId: $checkedConvert('goal_id', (v) => v as String?),
  );
  return val;
}, fieldKeyMap: const {'serverTime': 'server_time', 'goalId': 'goal_id'});

Map<String, dynamic> _$CommandAckToJson(_CommandAck instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'goal_id': instance.goalId,
};

_VoiceResult _$VoiceResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_VoiceResult', json, ($checkedConvert) {
      final val = _VoiceResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        state: $checkedConvert('state', (v) => $enumDecode(_$VoiceStateEnumMap, v, unknownValue: VoiceState.unknown)),
        message: $checkedConvert('message', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$VoiceResultToJson(_VoiceResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'state': _$VoiceStateEnumMap[instance.state]!,
  'message': instance.message,
};

const _$VoiceStateEnumMap = {
  VoiceState.sent: 'sent',
  VoiceState.nothingHeard: 'nothing_heard',
  VoiceState.noListener: 'no_listener',
  VoiceState.busy: 'busy',
  VoiceState.busDown: 'bus_down',
  VoiceState.unknown: 'unknown',
};
