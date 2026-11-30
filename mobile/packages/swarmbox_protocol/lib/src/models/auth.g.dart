// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'auth.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_PairOffer _$PairOfferFromJson(Map<String, dynamic> json) => $checkedCreate('_PairOffer', json, ($checkedConvert) {
  final val = _PairOffer(
    v: $checkedConvert('v', (v) => (v as num?)?.toInt() ?? 1),
    boxId: $checkedConvert('box_id', (v) => v as String),
    name: $checkedConvert('name', (v) => v as String),
    urls: $checkedConvert('urls', (v) => (v as List<dynamic>).map((e) => e as String).toList()),
    code: $checkedConvert('code', (v) => v as String),
    expiresAt: $checkedConvert('expires_at', (v) => const TimestampConverter().fromJson(v as String)),
  );
  return val;
}, fieldKeyMap: const {'boxId': 'box_id', 'expiresAt': 'expires_at'});

Map<String, dynamic> _$PairOfferToJson(_PairOffer instance) => <String, dynamic>{
  'v': instance.v,
  'box_id': instance.boxId,
  'name': instance.name,
  'urls': instance.urls,
  'code': instance.code,
  'expires_at': const TimestampConverter().toJson(instance.expiresAt),
};

_PairRequest _$PairRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_PairRequest', json, ($checkedConvert) {
      final val = _PairRequest(
        code: $checkedConvert('code', (v) => v as String?),
        devicePublicKey: $checkedConvert('device_public_key', (v) => v as String),
        deviceName: $checkedConvert('device_name', (v) => v as String),
        platform: $checkedConvert('platform', (v) => v as String),
      );
      return val;
    }, fieldKeyMap: const {'devicePublicKey': 'device_public_key', 'deviceName': 'device_name'});

Map<String, dynamic> _$PairRequestToJson(_PairRequest instance) => <String, dynamic>{
  'code': ?instance.code,
  'device_public_key': instance.devicePublicKey,
  'device_name': instance.deviceName,
  'platform': instance.platform,
};

_PairResponse _$PairResponseFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_PairResponse', json, ($checkedConvert) {
      final val = _PairResponse(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        deviceId: $checkedConvert('device_id', (v) => v as String),
        boxId: $checkedConvert('box_id', (v) => v as String),
        scopes: $checkedConvert(
          'scopes',
          (v) => (v as List<dynamic>?)?.map((e) => e as String).toList() ?? const <String>[],
        ),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time', 'deviceId': 'device_id', 'boxId': 'box_id'});

Map<String, dynamic> _$PairResponseToJson(_PairResponse instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'device_id': instance.deviceId,
  'box_id': instance.boxId,
  'scopes': instance.scopes,
};

_AuthChallengeRequest _$AuthChallengeRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AuthChallengeRequest', json, ($checkedConvert) {
      final val = _AuthChallengeRequest(deviceId: $checkedConvert('device_id', (v) => v as String));
      return val;
    }, fieldKeyMap: const {'deviceId': 'device_id'});

Map<String, dynamic> _$AuthChallengeRequestToJson(_AuthChallengeRequest instance) => <String, dynamic>{
  'device_id': instance.deviceId,
};

_AuthChallenge _$AuthChallengeFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AuthChallenge', json, ($checkedConvert) {
      final val = _AuthChallenge(
        serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
        seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
        nonce: $checkedConvert('nonce', (v) => v as String),
        expiresIn: $checkedConvert('expires_in', (v) => (v as num).toInt()),
      );
      return val;
    }, fieldKeyMap: const {'serverTime': 'server_time', 'expiresIn': 'expires_in'});

Map<String, dynamic> _$AuthChallengeToJson(_AuthChallenge instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'nonce': instance.nonce,
  'expires_in': instance.expiresIn,
};

_AuthTokenRequest _$AuthTokenRequestFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_AuthTokenRequest', json, ($checkedConvert) {
      final val = _AuthTokenRequest(
        deviceId: $checkedConvert('device_id', (v) => v as String),
        nonce: $checkedConvert('nonce', (v) => v as String),
        signature: $checkedConvert('signature', (v) => v as String),
      );
      return val;
    }, fieldKeyMap: const {'deviceId': 'device_id'});

Map<String, dynamic> _$AuthTokenRequestToJson(_AuthTokenRequest instance) => <String, dynamic>{
  'device_id': instance.deviceId,
  'nonce': instance.nonce,
  'signature': instance.signature,
};

_AuthToken _$AuthTokenFromJson(Map<String, dynamic> json) => $checkedCreate('_AuthToken', json, ($checkedConvert) {
  final val = _AuthToken(
    serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    accessToken: $checkedConvert('access_token', (v) => v as String),
    expiresIn: $checkedConvert('expires_in', (v) => (v as num).toInt()),
    scopes: $checkedConvert(
      'scopes',
      (v) => (v as List<dynamic>?)?.map((e) => e as String).toList() ?? const <String>[],
    ),
  );
  return val;
}, fieldKeyMap: const {'serverTime': 'server_time', 'accessToken': 'access_token', 'expiresIn': 'expires_in'});

Map<String, dynamic> _$AuthTokenToJson(_AuthToken instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'access_token': instance.accessToken,
  'expires_in': instance.expiresIn,
  'scopes': instance.scopes,
};
