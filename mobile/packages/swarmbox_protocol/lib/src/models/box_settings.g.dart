// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'box_settings.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_BoxSettings _$BoxSettingsFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_BoxSettings',
  json,
  ($checkedConvert) {
    final val = _BoxSettings(
      serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
      seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
      agentLanguage: $checkedConvert(
        'agent_language',
        (v) => $enumDecode(_$UiLanguageEnumMap, v, unknownValue: UiLanguage.unknown),
      ),
      uiLanguage: $checkedConvert(
        'ui_language',
        (v) => $enumDecode(_$UiLanguageEnumMap, v, unknownValue: UiLanguage.unknown),
      ),
      defaultAgent: $checkedConvert('default_agent', (v) => v as String?),
      agents: $checkedConvert(
        'agents',
        (v) =>
            (v as List<dynamic>?)?.map((e) => BoxAgent.fromJson(e as Map<String, dynamic>)).toList() ??
            const <BoxAgent>[],
      ),
      worktreeMode: $checkedConvert(
        'worktree_mode',
        (v) => $enumDecode(_$WorktreeModeEnumMap, v, unknownValue: WorktreeMode.unknown),
      ),
      facts: $checkedConvert('facts', (v) => BoxFacts.fromJson(v as Map<String, dynamic>)),
    );
    return val;
  },
  fieldKeyMap: const {
    'serverTime': 'server_time',
    'agentLanguage': 'agent_language',
    'uiLanguage': 'ui_language',
    'defaultAgent': 'default_agent',
    'worktreeMode': 'worktree_mode',
  },
);

Map<String, dynamic> _$BoxSettingsToJson(_BoxSettings instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'agent_language': _$UiLanguageEnumMap[instance.agentLanguage]!,
  'ui_language': _$UiLanguageEnumMap[instance.uiLanguage]!,
  'default_agent': instance.defaultAgent,
  'agents': instance.agents.map((e) => e.toJson()).toList(),
  'worktree_mode': _$WorktreeModeEnumMap[instance.worktreeMode]!,
  'facts': instance.facts.toJson(),
};

const _$UiLanguageEnumMap = {
  UiLanguage.auto: 'auto',
  UiLanguage.enUs: 'en-US',
  UiLanguage.ptBr: 'pt-BR',
  UiLanguage.unknown: 'unknown',
};

const _$WorktreeModeEnumMap = {
  WorktreeMode.ask: 'ask',
  WorktreeMode.newWorktree: 'new',
  WorktreeMode.sameFolder: 'same',
  WorktreeMode.unknown: 'unknown',
};

_BoxAgent _$BoxAgentFromJson(Map<String, dynamic> json) => $checkedCreate('_BoxAgent', json, ($checkedConvert) {
  final val = _BoxAgent(
    id: $checkedConvert('id', (v) => v as String),
    name: $checkedConvert('name', (v) => v as String),
  );
  return val;
});

Map<String, dynamic> _$BoxAgentToJson(_BoxAgent instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
};

_BoxFacts _$BoxFactsFromJson(Map<String, dynamic> json) => $checkedCreate('_BoxFacts', json, ($checkedConvert) {
  final val = _BoxFacts(
    version: $checkedConvert('version', (v) => v as String),
    commit: $checkedConvert('commit', (v) => v as String?),
    image: $checkedConvert('image', (v) => v as String?),
    voiceModel: $checkedConvert('voice_model', (v) => v as String?),
    packages: $checkedConvert('packages', (v) => (v as num?)?.toInt()),
    localModels: $checkedConvert('local_models', (v) => (v as num?)?.toInt()),
    addons: $checkedConvert('addons', (v) => (v as num?)?.toInt()),
  );
  return val;
}, fieldKeyMap: const {'voiceModel': 'voice_model', 'localModels': 'local_models'});

Map<String, dynamic> _$BoxFactsToJson(_BoxFacts instance) => <String, dynamic>{
  'version': instance.version,
  'commit': instance.commit,
  'image': instance.image,
  'voice_model': instance.voiceModel,
  'packages': instance.packages,
  'local_models': instance.localModels,
  'addons': instance.addons,
};

_UpdateBoxSettingsRequest _$UpdateBoxSettingsRequestFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_UpdateBoxSettingsRequest',
  json,
  ($checkedConvert) {
    final val = _UpdateBoxSettingsRequest(
      agentLanguage: $checkedConvert('agent_language', (v) => $enumDecodeNullable(_$UiLanguageEnumMap, v)),
      uiLanguage: $checkedConvert('ui_language', (v) => $enumDecodeNullable(_$UiLanguageEnumMap, v)),
      defaultAgent: $checkedConvert('default_agent', (v) => v as String?),
      worktreeMode: $checkedConvert('worktree_mode', (v) => $enumDecodeNullable(_$WorktreeModeEnumMap, v)),
    );
    return val;
  },
  fieldKeyMap: const {
    'agentLanguage': 'agent_language',
    'uiLanguage': 'ui_language',
    'defaultAgent': 'default_agent',
    'worktreeMode': 'worktree_mode',
  },
);

Map<String, dynamic> _$UpdateBoxSettingsRequestToJson(_UpdateBoxSettingsRequest instance) => <String, dynamic>{
  'agent_language': ?_$UiLanguageEnumMap[instance.agentLanguage],
  'ui_language': ?_$UiLanguageEnumMap[instance.uiLanguage],
  'default_agent': ?instance.defaultAgent,
  'worktree_mode': ?_$WorktreeModeEnumMap[instance.worktreeMode],
};
