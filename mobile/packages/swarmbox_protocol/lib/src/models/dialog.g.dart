// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dialog.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_DialogDescriptor _$DialogDescriptorFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_DialogDescriptor', json, ($checkedConvert) {
      final val = _DialogDescriptor(
        dialogId: $checkedConvert('dialog_id', (v) => v as String),
        kind: $checkedConvert('kind', (v) => $enumDecode(_$DialogKindEnumMap, v, unknownValue: DialogKind.unknown)),
        title: $checkedConvert('title', (v) => v as String),
        detail: $checkedConvert('detail', (v) => v as String?),
        risk: $checkedConvert('risk', (v) => $enumDecode(_$RiskEnumMap, v, unknownValue: Risk.unknown)),
        options: $checkedConvert(
          'options',
          (v) => (v as List<dynamic>).map((e) => DialogOption.fromJson(e as Map<String, dynamic>)).toList(),
        ),
        fallback: $checkedConvert(
          'fallback',
          (v) => $enumDecodeNullable(_$DialogFallbackEnumMap, v, unknownValue: DialogFallback.unknown),
        ),
      );
      return val;
    }, fieldKeyMap: const {'dialogId': 'dialog_id'});

Map<String, dynamic> _$DialogDescriptorToJson(_DialogDescriptor instance) => <String, dynamic>{
  'dialog_id': instance.dialogId,
  'kind': _$DialogKindEnumMap[instance.kind]!,
  'title': instance.title,
  'detail': instance.detail,
  'risk': _$RiskEnumMap[instance.risk]!,
  'options': instance.options.map((e) => e.toJson()).toList(),
  'fallback': _$DialogFallbackEnumMap[instance.fallback],
};

const _$DialogKindEnumMap = {
  DialogKind.permission: 'permission',
  DialogKind.question: 'question',
  DialogKind.auth: 'auth',
  DialogKind.other: 'other',
  DialogKind.unknown: 'unknown',
};

const _$RiskEnumMap = {Risk.low: 'low', Risk.medium: 'medium', Risk.high: 'high', Risk.unknown: 'unknown'};

const _$DialogFallbackEnumMap = {DialogFallback.rawLens: 'raw_lens', DialogFallback.unknown: 'unknown'};

_DialogOption _$DialogOptionFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_DialogOption', json, ($checkedConvert) {
      final val = _DialogOption(
        id: $checkedConvert('id', (v) => v as String),
        label: $checkedConvert('label', (v) => v as String),
        style: $checkedConvert(
          'style',
          (v) => $enumDecode(_$DialogOptionStyleEnumMap, v, unknownValue: DialogOptionStyle.unknown),
        ),
      );
      return val;
    });

Map<String, dynamic> _$DialogOptionToJson(_DialogOption instance) => <String, dynamic>{
  'id': instance.id,
  'label': instance.label,
  'style': _$DialogOptionStyleEnumMap[instance.style]!,
};

const _$DialogOptionStyleEnumMap = {
  DialogOptionStyle.primary: 'primary',
  DialogOptionStyle.secondary: 'secondary',
  DialogOptionStyle.danger: 'danger',
  DialogOptionStyle.unknown: 'unknown',
};
