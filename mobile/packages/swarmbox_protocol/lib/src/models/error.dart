import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';

part 'error.freezed.dart';
part 'error.g.dart';

/// The body of every non-2xx answer (error.schema.json).
@freezed
abstract class ErrorResponse with _$ErrorResponse {
  const factory ErrorResponse({
    required ApiError error,
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
  }) = _ErrorResponse;

  factory ErrorResponse.fromJson(Map<String, Object?> json) => _$ErrorResponseFromJson(json);
}

/// What went wrong. The codes of swarmbox-tabs and swarmbox-sysop pass through, so [code] is an open set: the app
/// handles an unknown one by its HTTP status (04 §4.1).
@freezed
abstract class ApiError with _$ApiError {
  const factory ApiError({
    required String code,
    required String message,
    required bool retryable,

    /// Facts that depend on the code; absent when there are none.
    @JsonKey(includeIfNull: false) Map<String, Object?>? details,
  }) = _ApiError;

  factory ApiError.fromJson(Map<String, Object?> json) => _$ApiErrorFromJson(json);
}
