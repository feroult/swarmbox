import 'dart:async';

import 'package:dio/dio.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'access_gate.dart';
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

  /// `POST /pair`: pairs this device with a one-time code, once. Never retried (a code works once).
  Future<PairResponse> pair(PairRequest request) => _post('pair', request.toJson(), PairResponse.fromJson);

  /// `POST /auth/challenge`: a nonce to sign.
  Future<AuthChallenge> challenge(String deviceId) =>
      _post('auth/challenge', AuthChallengeRequest(deviceId: deviceId).toJson(), AuthChallenge.fromJson);

  /// `POST /auth/token`: the signed nonce, for an access token.
  Future<AuthToken> token(AuthTokenRequest request) => _post('auth/token', request.toJson(), AuthToken.fromJson);

  // The box never redirects (followRedirects: false below): a redirect is something in front of it, a login page.
  Future<T> _post<T>(String path, Map<String, Object?> body, T Function(Map<String, Object?>) read) async {
    final Response<Object?> response;
    try {
      response = await _dio.postUri<Object?>(
        base.replace(path: '${base.path}/$path'),
        data: body,
        options: Options(
          headers: await _headers(),
          validateStatus: (_) => true,
          followRedirects: false,
          contentType: 'application/json',
        ),
      );
    } on DioException catch (e) {
      throw BoxUnreachable(e.error ?? e.type);
    }
    final T value = _read(response, read);
    return value;
  }

  void close() => _dio.close(force: true);

  Future<T> _get<T>(String path, T Function(Map<String, Object?>) read) async {
    for (var attempt = 0; ; attempt++) {
      try {
        final response = await _dio.getUri<Object?>(
          base.replace(path: '${base.path}/$path'),
          options: Options(headers: await _headers(), validateStatus: (_) => true, followRedirects: false),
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
    final access = accessRequiredOf(status, response.headers.value('www-authenticate'));
    if (access != null) throw access; // Access in front of the box, before the box
    final body = response.data;
    if (body is! Map<String, Object?>) {
      throw BoxProtocolError('HTTP $status without a JSON object body', body, status);
    }
    if (status >= 200 && status < 300) {
      try {
        return read(body);
      } on Object catch (e) {
        throw BoxProtocolError('HTTP $status with a body the contract does not allow', e, status);
      }
    }
    try {
      throw BoxApiException(status, ErrorResponse.fromJson(body).error);
    } on BoxApiException {
      rethrow;
    } on Object catch (e) {
      throw BoxProtocolError('HTTP $status without the error body of 04 §4.1', e, status);
    }
  }
}
