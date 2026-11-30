// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'error.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ErrorResponse _$ErrorResponseFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_ErrorResponse', json, ($checkedConvert) {
      final val = _ErrorResponse(
        error: $checkedConvert('error', (v) => ApiError.fromJson(v as Map<String, dynamic>)),
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$ErrorResponseToJson(_ErrorResponse instance) => <String, dynamic>{
  'error': instance.error.toJson(),
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
};

_ApiError _$ApiErrorFromJson(Map<String, dynamic> json) => $checkedCreate('_ApiError', json, ($checkedConvert) {
  final val = _ApiError(
    code: $checkedConvert('code', (v) => v as String),
    message: $checkedConvert('message', (v) => v as String),
    retryable: $checkedConvert('retryable', (v) => v as bool),
    details: $checkedConvert('details', (v) => v as Map<String, dynamic>?),
  );
  return val;
});

Map<String, dynamic> _$ApiErrorToJson(_ApiError instance) => <String, dynamic>{
  'code': instance.code,
  'message': instance.message,
  'retryable': instance.retryable,
  'details': ?instance.details,
};
