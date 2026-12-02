import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';

part 'auth.freezed.dart';
part 'auth.g.dart';

// Pairing and the device's login (contracts/m-v1: pair-offer, pair-request, pair-response, auth-challenge(-request),
// auth-token(-request); the signing rule in contracts/README.md).

/// What the former `swarmbox mobile pair` showed: the box, where to reach it, a one-time code. Deprecated since 1.8.
@freezed
abstract class PairOffer with _$PairOffer {
  const factory PairOffer({
    @Default(1) int v,
    required String boxId,
    required String name,
    required List<String> urls,
    required String code,
    @TimestampConverter() required DateTime expiresAt,
  }) = _PairOffer;

  factory PairOffer.fromJson(Map<String, Object?> json) => _$PairOfferFromJson(json);
}

/// `POST /m/v1/pair`. Pairing needs no code (1.8): the app leaves [code] out (never null); it is deprecated.
@freezed
abstract class PairRequest with _$PairRequest {
  const factory PairRequest({
    @JsonKey(includeIfNull: false) String? code,
    required String devicePublicKey,
    required String deviceName,
    required String platform,
  }) = _PairRequest;

  factory PairRequest.fromJson(Map<String, Object?> json) => _$PairRequestFromJson(json);
}

/// The device as the box registered it.
@freezed
abstract class PairResponse with _$PairResponse {
  const factory PairResponse({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String deviceId,
    required String boxId,
    @Default(<String>[]) List<String> scopes,
  }) = _PairResponse;

  factory PairResponse.fromJson(Map<String, Object?> json) => _$PairResponseFromJson(json);
}

/// `POST /m/v1/auth/challenge`.
@freezed
abstract class AuthChallengeRequest with _$AuthChallengeRequest {
  const factory AuthChallengeRequest({required String deviceId}) = _AuthChallengeRequest;

  factory AuthChallengeRequest.fromJson(Map<String, Object?> json) => _$AuthChallengeRequestFromJson(json);
}

/// The nonce to sign: `<nonce>.<device_id>.<box_id>`, before [expiresIn] seconds, once.
@freezed
abstract class AuthChallenge with _$AuthChallenge {
  const factory AuthChallenge({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String nonce,
    required int expiresIn,
  }) = _AuthChallenge;

  const AuthChallenge._();

  factory AuthChallenge.fromJson(Map<String, Object?> json) => _$AuthChallengeFromJson(json);

  /// What the device key signs.
  String message({required String deviceId, required String boxId}) => '$nonce.$deviceId.$boxId';
}

/// `POST /m/v1/auth/token`.
@freezed
abstract class AuthTokenRequest with _$AuthTokenRequest {
  const factory AuthTokenRequest({required String deviceId, required String nonce, required String signature}) =
      _AuthTokenRequest;

  factory AuthTokenRequest.fromJson(Map<String, Object?> json) => _$AuthTokenRequestFromJson(json);
}

/// An opaque bearer for every other call, for [expiresIn] seconds.
@freezed
abstract class AuthToken with _$AuthToken {
  const factory AuthToken({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String accessToken,
    required int expiresIn,
    @Default(<String>[]) List<String> scopes,
  }) = _AuthToken;

  factory AuthToken.fromJson(Map<String, Object?> json) => _$AuthTokenFromJson(json);
}
