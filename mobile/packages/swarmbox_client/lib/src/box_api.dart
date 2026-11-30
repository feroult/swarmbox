import 'dart:async';

import 'package:dio/dio.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'backoff.dart';
import 'errors.dart';

/// The headers every call to a box carries (the bearer token, Cloudflare Access's), asked for at each call so a
/// refreshed token is used at once.
typedef HeadersProvider = FutureOr<Map<String, String>> Function();

/// The REST side of `/m/v1` (04 §4.2). Reads are retried with [Backoff] when the box is unreachable or answers a
/// retryable error; every other error is a [BoxApiException] with the box's own code.
class BoxApi {
  BoxApi(this.base, {HeadersProvider? headers, Dio? dio, Backoff? backoff, this.retries = 2})
    : _headers = headers ?? (() => const {}),
      _backoff = backoff ?? Backoff(),
      _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 20),
              responseType: ResponseType.json,
            ),
          );

  /// The API's root, `https://<host>/m/v1`.
  final Uri base;

  /// How many times a read is tried again.
  final int retries;

  final HeadersProvider _headers;
  final Backoff _backoff;
  final Dio _dio;

  /// `GET /meta`.
  Future<BoxMeta> meta() => _get('meta', BoxMeta.fromJson);

  /// `GET /snapshot`.
  Future<Snapshot> snapshot() => _get('snapshot', Snapshot.fromJson);

  void close() => _dio.close(force: true);

  Future<T> _get<T>(String path, T Function(Map<String, Object?>) read) async {
    for (var attempt = 0; ; attempt++) {
      try {
        final response = await _dio.getUri<Object?>(
          base.replace(path: '${base.path}/$path'),
          options: Options(headers: await _headers(), validateStatus: (_) => true),
        );
        final T value = _read(response, read);
        return value;
      } on BoxApiException catch (e) {
        if (!e.retryable || attempt >= retries) rethrow;
      } on DioException catch (e) {
        if (attempt >= retries) throw BoxUnreachable(e.error ?? e.type);
      }
      await Future<void>.delayed(_backoff.delay(attempt));
    }
  }

  static T _read<T>(Response<Object?> response, T Function(Map<String, Object?>) read) {
    final status = response.statusCode ?? 0;
    final body = response.data;
    if (body is! Map<String, Object?>) {
      throw BoxProtocolError('HTTP $status without a JSON object body', body);
    }
    if (status >= 200 && status < 300) {
      try {
        return read(body);
      } on Object catch (e) {
        throw BoxProtocolError('HTTP $status with a body the contract does not allow', e);
      }
    }
    try {
      throw BoxApiException(status, ErrorResponse.fromJson(body).error);
    } on BoxApiException {
      rethrow;
    } on Object catch (e) {
      throw BoxProtocolError('HTTP $status without the error body of 04 §4.1', e);
    }
  }
}
