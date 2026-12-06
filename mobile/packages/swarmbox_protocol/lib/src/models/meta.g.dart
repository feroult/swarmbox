// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'meta.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_BoxMeta _$BoxMetaFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_BoxMeta',
  json,
  ($checkedConvert) {
    final val = _BoxMeta(
      serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
      seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
      apiVersion: $checkedConvert('api_version', (v) => v as String),
      boxVersion: $checkedConvert('box_version', (v) => v as String),
      boxId: $checkedConvert('box_id', (v) => v as String),
      name: $checkedConvert('name', (v) => v as String),
      epoch: $checkedConvert('epoch', (v) => v as String),
      headSeq: $checkedConvert('head_seq', (v) => const SeqConverter().fromJson(v as String)),
      capabilities: $checkedConvert(
        'capabilities',
        (v) => (v as List<dynamic>?)?.map((e) => e as String).toSet() ?? const <String>{},
      ),
      minAppVersion: $checkedConvert('min_app_version', (v) => v as String),
      sysop: $checkedConvert('sysop', (v) => v == null ? null : MetaSysop.fromJson(v as Map<String, dynamic>)),
      uiLanguage: $checkedConvert(
        'ui_language',
        (v) => $enumDecodeNullable(_$UiLanguageEnumMap, v, unknownValue: UiLanguage.unknown),
      ),
      theme: $checkedConvert('theme', (v) => $enumDecodeNullable(_$BoxThemeEnumMap, v, unknownValue: BoxTheme.unknown)),
      deprecations: $checkedConvert(
        'deprecations',
        (v) => (v as List<dynamic>?)?.map((e) => Deprecation.fromJson(e as Map<String, dynamic>)).toList(),
      ),
    );
    return val;
  },
  fieldKeyMap: const {
    'serverTime': 'server_time',
    'apiVersion': 'api_version',
    'boxVersion': 'box_version',
    'boxId': 'box_id',
    'headSeq': 'head_seq',
    'minAppVersion': 'min_app_version',
    'uiLanguage': 'ui_language',
  },
);

Map<String, dynamic> _$BoxMetaToJson(_BoxMeta instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'api_version': instance.apiVersion,
  'box_version': instance.boxVersion,
  'box_id': instance.boxId,
  'name': instance.name,
  'epoch': instance.epoch,
  'head_seq': const SeqConverter().toJson(instance.headSeq),
  'capabilities': instance.capabilities.toList(),
  'min_app_version': instance.minAppVersion,
  'sysop': ?instance.sysop?.toJson(),
  'ui_language': ?_$UiLanguageEnumMap[instance.uiLanguage],
  'theme': ?_$BoxThemeEnumMap[instance.theme],
  'deprecations': ?instance.deprecations?.map((e) => e.toJson()).toList(),
};

const _$UiLanguageEnumMap = {
  UiLanguage.auto: 'auto',
  UiLanguage.enUs: 'en-US',
  UiLanguage.ptBr: 'pt-BR',
  UiLanguage.unknown: 'unknown',
};

const _$BoxThemeEnumMap = {
  BoxTheme.catppuccin: 'catppuccin',
  BoxTheme.purpleGlow: 'purple-glow',
  BoxTheme.tokyoNight: 'tokyo-night',
  BoxTheme.nord: 'nord',
  BoxTheme.rosePine: 'rose-pine',
  BoxTheme.unknown: 'unknown',
};

_MetaSysop _$MetaSysopFromJson(Map<String, dynamic> json) => $checkedCreate('_MetaSysop', json, ($checkedConvert) {
  final val = _MetaSysop(
    autonomy: $checkedConvert('autonomy', (v) => $enumDecode(_$AutonomyEnumMap, v, unknownValue: Autonomy.unknown)),
    brain: $checkedConvert('brain', (v) => v as String?),
    model: $checkedConvert('model', (v) => v as String?),
    countdown: $checkedConvert('countdown', (v) => (v as num?)?.toInt()),
    autoname: $checkedConvert('autoname', (v) => v as bool?),
    autocontext: $checkedConvert('autocontext', (v) => v as bool?),
    summaries: $checkedConvert(
      'summaries',
      (v) => $enumDecodeNullable(_$SummariesModeEnumMap, v, unknownValue: SummariesMode.unknown),
    ),
    brains: $checkedConvert('brains', (v) => (v as List<dynamic>?)?.map((e) => e as String).toList()),
    models: $checkedConvert('models', (v) => (v as List<dynamic>?)?.map((e) => e as String).toList()),
  );
  return val;
});

Map<String, dynamic> _$MetaSysopToJson(_MetaSysop instance) => <String, dynamic>{
  'autonomy': _$AutonomyEnumMap[instance.autonomy]!,
  'brain': ?instance.brain,
  'model': ?instance.model,
  'countdown': ?instance.countdown,
  'autoname': ?instance.autoname,
  'autocontext': ?instance.autocontext,
  'summaries': ?_$SummariesModeEnumMap[instance.summaries],
  'brains': ?instance.brains,
  'models': ?instance.models,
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

_Deprecation _$DeprecationFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_Deprecation', json, ($checkedConvert) {
      final val = _Deprecation(
        field: $checkedConvert('field', (v) => v as String),
        since: $checkedConvert('since', (v) => v as String),
        note: $checkedConvert('note', (v) => v as String?),
      );
      return val;
    });

Map<String, dynamic> _$DeprecationToJson(_Deprecation instance) => <String, dynamic>{
  'field': instance.field,
  'since': instance.since,
  'note': ?instance.note,
};
