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
        attachments: $checkedConvert('attachments', (v) => (v as List<dynamic>?)?.map((e) => e as String).toList()),
      );
      return val;
    });

Map<String, dynamic> _$SendRequestToJson(_SendRequest instance) => <String, dynamic>{
  'mode': instance.mode,
  'text': instance.text,
  'attachments': ?instance.attachments,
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

_CreateAgentRequest _$CreateAgentRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_CreateAgentRequest', json, ($checkedConvert) {
      final val = _CreateAgentRequest(
        kind: $checkedConvert('kind', (v) => v as String),
        cwd: $checkedConvert('cwd', (v) => v as String?),
        title: $checkedConvert('title', (v) => v as String?),
        worktreeChoice: $checkedConvert('worktree_choice', (v) => v as String?),
        resume: $checkedConvert('resume', (v) => v as String?),
        newFolder: $checkedConvert(
          'new_folder',
          (v) => v == null ? null : NewFolderRequest.fromJson(v as Map<String, dynamic>),
        ),
      );
      return val;
    }, fieldKeyMap: const {'worktreeChoice': 'worktree_choice', 'newFolder': 'new_folder'});

Map<String, dynamic> _$CreateAgentRequestToJson(_CreateAgentRequest instance) => <String, dynamic>{
  'kind': instance.kind,
  'cwd': ?instance.cwd,
  'title': ?instance.title,
  'worktree_choice': ?instance.worktreeChoice,
  'resume': ?instance.resume,
  'new_folder': ?instance.newFolder?.toJson(),
};

_NewFolderRequest _$NewFolderRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_NewFolderRequest', json, ($checkedConvert) {
      final val = _NewFolderRequest(gitInit: $checkedConvert('git_init', (v) => v as bool));
      return val;
    }, fieldKeyMap: const {'gitInit': 'git_init'});

Map<String, dynamic> _$NewFolderRequestToJson(_NewFolderRequest instance) => <String, dynamic>{
  'git_init': instance.gitInit,
};

_CreateAgentResult _$CreateAgentResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_CreateAgentResult', json, ($checkedConvert) {
      final val = _CreateAgentResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        agentId: $checkedConvert('agent_id', (v) => v as String),
        goalId: $checkedConvert('goal_id', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time', 'agentId': 'agent_id', 'goalId': 'goal_id'});

Map<String, dynamic> _$CreateAgentResultToJson(_CreateAgentResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'agent_id': instance.agentId,
  'goal_id': instance.goalId,
};

_CloseAgentRequest _$CloseAgentRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_CloseAgentRequest', json, ($checkedConvert) {
      final val = _CloseAgentRequest(
        dropPin: $checkedConvert('drop_pin', (v) => v as bool?),
        park: $checkedConvert('park', (v) => v as bool?),
      );
      return val;
    }, fieldKeyMap: const {'dropPin': 'drop_pin'});

Map<String, dynamic> _$CloseAgentRequestToJson(_CloseAgentRequest instance) => <String, dynamic>{
  'drop_pin': ?instance.dropPin,
  'park': ?instance.park,
};

_RenameAgentRequest _$RenameAgentRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_RenameAgentRequest', json, ($checkedConvert) {
      final val = _RenameAgentRequest(title: $checkedConvert('title', (v) => v as String));
      return val;
    });

Map<String, dynamic> _$RenameAgentRequestToJson(_RenameAgentRequest instance) => <String, dynamic>{
  'title': instance.title,
};

_RespondDialogRequest _$RespondDialogRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_RespondDialogRequest', json, ($checkedConvert) {
      final val = _RespondDialogRequest(dialogId: $checkedConvert('dialog_id', (v) => v as String));
      return val;
    }, fieldKeyMap: const {'dialogId': 'dialog_id'});

Map<String, dynamic> _$RespondDialogRequestToJson(_RespondDialogRequest instance) => <String, dynamic>{
  'dialog_id': instance.dialogId,
};

_WakeParkedRequest _$WakeParkedRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_WakeParkedRequest', json, ($checkedConvert) {
      final val = _WakeParkedRequest(worktreeChoice: $checkedConvert('worktree_choice', (v) => v as String?));
      return val;
    }, fieldKeyMap: const {'worktreeChoice': 'worktree_choice'});

Map<String, dynamic> _$WakeParkedRequestToJson(_WakeParkedRequest instance) => <String, dynamic>{
  'worktree_choice': ?instance.worktreeChoice,
};

_WakeParkedResult _$WakeParkedResultFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_WakeParkedResult',
  json,
  ($checkedConvert) {
    final val = _WakeParkedResult(
      serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
      seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
      ok: $checkedConvert('ok', (v) => v as bool),
      agentId: $checkedConvert('agent_id', (v) => v as String),
      alreadyLive: $checkedConvert('already_live', (v) => v as bool),
      goalId: $checkedConvert('goal_id', (v) => v as String?),
    );
    return val;
  },
  fieldKeyMap: const {
    'serverTime': 'server_time',
    'agentId': 'agent_id',
    'alreadyLive': 'already_live',
    'goalId': 'goal_id',
  },
);

Map<String, dynamic> _$WakeParkedResultToJson(_WakeParkedResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'agent_id': instance.agentId,
  'already_live': instance.alreadyLive,
  'goal_id': instance.goalId,
};

_MergeWorktreeRequest _$MergeWorktreeRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_MergeWorktreeRequest', json, ($checkedConvert) {
      final val = _MergeWorktreeRequest(
        squash: $checkedConvert('squash', (v) => v as bool?),
        clean: $checkedConvert('clean', (v) => v as bool?),
      );
      return val;
    });

Map<String, dynamic> _$MergeWorktreeRequestToJson(_MergeWorktreeRequest instance) => <String, dynamic>{
  'squash': ?instance.squash,
  'clean': ?instance.clean,
};

_MergeWorktreeResult _$MergeWorktreeResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_MergeWorktreeResult', json, ($checkedConvert) {
      final val = _MergeWorktreeResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        merged: $checkedConvert('merged', (v) => v as bool),
        conflict: $checkedConvert('conflict', (v) => v as bool),
        files: $checkedConvert(
          'files',
          (v) => (v as List<dynamic>?)?.map((e) => e as String).toList() ?? const <String>[],
        ),
        message: $checkedConvert('message', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$MergeWorktreeResultToJson(_MergeWorktreeResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'merged': instance.merged,
  'conflict': instance.conflict,
  'files': instance.files,
  'message': instance.message,
};

_UpdateSysopConfigRequest _$UpdateSysopConfigRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_UpdateSysopConfigRequest', json, ($checkedConvert) {
      final val = _UpdateSysopConfigRequest(
        autonomy: $checkedConvert(
          'autonomy',
          (v) => $enumDecodeNullable(_$AutonomyEnumMap, v, unknownValue: Autonomy.unknown),
        ),
        brain: $checkedConvert('brain', (v) => v as String?),
        model: $checkedConvert('model', (v) => v as String?),
        countdown: $checkedConvert('countdown', (v) => (v as num?)?.toInt()),
        autoname: $checkedConvert('autoname', (v) => v as bool?),
        autocontext: $checkedConvert('autocontext', (v) => v as bool?),
        summaries: $checkedConvert(
          'summaries',
          (v) => $enumDecodeNullable(_$SummariesModeEnumMap, v, unknownValue: SummariesMode.unknown),
        ),
      );
      return val;
    });

Map<String, dynamic> _$UpdateSysopConfigRequestToJson(_UpdateSysopConfigRequest instance) => <String, dynamic>{
  'autonomy': ?_$AutonomyEnumMap[instance.autonomy],
  'brain': ?instance.brain,
  'model': ?instance.model,
  'countdown': ?instance.countdown,
  'autoname': ?instance.autoname,
  'autocontext': ?instance.autocontext,
  'summaries': ?_$SummariesModeEnumMap[instance.summaries],
};

const _$AutonomyEnumMap = {
  Autonomy.confirmAll: 'confirm-all',
  Autonomy.confirmRisky: 'confirm-risky',
  Autonomy.auto: 'auto',
  Autonomy.fullAuto: 'full-auto',
  Autonomy.unknown: 'unknown',
};

const _$SummariesModeEnumMap = {
  SummariesMode.auto: 'auto',
  SummariesMode.on: 'on',
  SummariesMode.off: 'off',
  SummariesMode.unknown: 'unknown',
};

_VoiceTranscriptResult _$VoiceTranscriptResultFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_VoiceTranscriptResult', json, ($checkedConvert) {
      final val = _VoiceTranscriptResult(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        ok: $checkedConvert('ok', (v) => v as bool),
        text: $checkedConvert('text', (v) => v as String),
        confidence: $checkedConvert('confidence', (v) => (v as num).toDouble()),
        riskyHint: $checkedConvert('risky_hint', (v) => v as bool? ?? false),
        state: $checkedConvert(
          'state',
          (v) =>
              $enumDecodeNullable(_$VoiceTranscribeStateEnumMap, v, unknownValue: VoiceTranscribeState.unknown) ??
              VoiceTranscribeState.transcribed,
        ),
        message: $checkedConvert('message', (v) => v as String?),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time', 'riskyHint': 'risky_hint'});

Map<String, dynamic> _$VoiceTranscriptResultToJson(_VoiceTranscriptResult instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'ok': instance.ok,
  'text': instance.text,
  'confidence': instance.confidence,
  'risky_hint': instance.riskyHint,
  'state': _$VoiceTranscribeStateEnumMap[instance.state]!,
  'message': instance.message,
};

const _$VoiceTranscribeStateEnumMap = {
  VoiceTranscribeState.transcribed: 'transcribed',
  VoiceTranscribeState.nothingHeard: 'nothing_heard',
  VoiceTranscribeState.unknown: 'unknown',
};
