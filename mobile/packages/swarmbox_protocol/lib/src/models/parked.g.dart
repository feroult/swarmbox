// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'parked.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Parked _$ParkedFromJson(Map<String, dynamic> json) => $checkedCreate('_Parked', json, ($checkedConvert) {
  final val = _Parked(
    pinId: $checkedConvert('pin_id', (v) => v as String),
    title: $checkedConvert('title', (v) => v as String),
    kind: $checkedConvert('kind', (v) => $enumDecode(_$AgentKindEnumMap, v, unknownValue: AgentKind.unknown)),
    cwd: $checkedConvert('cwd', (v) => v as String),
    folderId: $checkedConvert('folder_id', (v) => v as String?),
    resume: $checkedConvert('resume', (v) => $enumDecode(_$ResumeModeEnumMap, v, unknownValue: ResumeMode.unknown)),
    missingCwd: $checkedConvert('missing_cwd', (v) => v as bool),
    worktree: $checkedConvert('worktree', (v) => v == null ? null : AgentWorktree.fromJson(v as Map<String, dynamic>)),
  );
  return val;
}, fieldKeyMap: const {'pinId': 'pin_id', 'folderId': 'folder_id', 'missingCwd': 'missing_cwd'});

Map<String, dynamic> _$ParkedToJson(_Parked instance) => <String, dynamic>{
  'pin_id': instance.pinId,
  'title': instance.title,
  'kind': _$AgentKindEnumMap[instance.kind]!,
  'cwd': instance.cwd,
  'folder_id': instance.folderId,
  'resume': _$ResumeModeEnumMap[instance.resume]!,
  'missing_cwd': instance.missingCwd,
  'worktree': instance.worktree?.toJson(),
};

const _$AgentKindEnumMap = {
  AgentKind.claude: 'claude',
  AgentKind.codex: 'codex',
  AgentKind.opencode: 'opencode',
  AgentKind.agy: 'agy',
  AgentKind.shell: 'shell',
  AgentKind.other: 'other',
  AgentKind.unknown: 'unknown',
};

const _$ResumeModeEnumMap = {
  ResumeMode.withConversation: 'continue',
  ResumeMode.fresh: 'fresh',
  ResumeMode.unknown: 'unknown',
};
