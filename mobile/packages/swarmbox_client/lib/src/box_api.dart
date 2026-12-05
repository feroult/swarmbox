import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'access_gate.dart';
import 'backoff.dart';
import 'command_signer.dart';
import 'errors.dart';

/// The headers every call to a box carries (the bearer token, Cloudflare Access's), asked for at each call so a
/// refreshed token is used at once.
typedef HeadersProvider = FutureOr<Map<String, String>> Function();

/// Signs a command: the value of `X-SB-Signature` for [method] on [pathAndQuery] (as sent) with [body] (the exact bytes
/// sent). Called once per attempt, so a command sent again (after a new login, or a stale ts) has a new key.
typedef CommandSigning = String Function(String method, String pathAndQuery, Uint8List body);

/// The REST side of `/m/v1` (04 §4.2). Reads are retried with [Backoff] (or the box's `Retry-After`) when the box is
/// unreachable or answers a retryable error; every other error is a [BoxApiException] with the box's own code. A 5xx
/// without the box's error body (Cloudflare's 502 or 530 page, the origin down) is [BoxUnreachable], never the box's
/// refusal; a command that went out and got no answer in time is [BoxNoAnswer] (it may have been applied).
class BoxApi {
  BoxApi(this.base, {HeadersProvider? headers, Dio? dio, Backoff? backoff, this.retries = 2, BoxTime? time})
    : _headers = headers ?? (() => const {}),
      time = time ?? BoxTime(),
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

  /// The box's time, as its answers' `server_time` showed it (shared by the clients of one box).
  final BoxTime time;

  /// `GET /meta`.
  Future<BoxMeta> meta() => _get('meta', BoxMeta.fromJson);

  /// `GET /snapshot`.
  Future<Snapshot> snapshot() => _get('snapshot', Snapshot.fromJson);

  /// `GET /briefing` (1.6): structured N4 micro-briefing, optionally scoped since [since].
  Future<Briefing> briefing({Seq? since}) => _get('briefing', Briefing.fromJson, query: {'since': ?since?.toString()});

  /// `POST /pair`: pairs this device, once. Never retried (a second call would register a second device).
  Future<PairResponse> pair(PairRequest request) => _post('pair', request.toJson(), PairResponse.fromJson);

  /// `POST /auth/challenge`: a nonce to sign.
  Future<AuthChallenge> challenge(String deviceId) =>
      _post('auth/challenge', AuthChallengeRequest(deviceId: deviceId).toJson(), AuthChallenge.fromJson);

  /// `POST /auth/token`: the signed nonce, for an access token.
  Future<AuthToken> token(AuthTokenRequest request) => _post('auth/token', request.toJson(), AuthToken.fromJson);

  /// `GET /agents/{id}/screen` (1.3): the tab's redacted screen, its last [lines]; null when it did not change since
  /// [since] (the `sig` of the last one: the box answers 304).
  Future<AgentScreen?> screen(String agentId, {int? lines, String? since}) async {
    final query = {'lines': ?lines?.toString(), 'since': ?since};
    for (var attempt = 0; ; attempt++) {
      try {
        final response = await _dio.getUri<Object?>(
          _uri('agents/${Uri.encodeComponent(agentId)}/screen', query),
          options: Options(headers: await _headers(), validateStatus: (_) => true, followRedirects: false),
        );
        if (response.statusCode == 304) return null;
        final AgentScreen value = _read(response, AgentScreen.fromJson);
        return value;
      } on BoxApiException catch (e) {
        if (!e.retryable || attempt >= retries || !_waitable(e.retryAfter)) rethrow;
        await Future<void>.delayed(e.retryAfter ?? _backoff.delay(attempt));
        continue;
      } on BoxUnreachable {
        if (attempt >= retries) rethrow;
      } on DioException catch (e) {
        if (attempt >= retries) throw BoxUnreachable(e.error ?? e.type);
      }
      await Future<void>.delayed(_backoff.delay(attempt));
    }
  }

  /// A signed command (1.3): `POST` [path] with the JSON [body], signed by [sign]; the box's `ack`. Never retried: a
  /// command that may have been applied is not sent twice (the caller decides, by the error's code).
  /// [method] is `POST` but for a resource's `PUT` and `DELETE` (1.4: a terminal's size); a `DELETE` has no body.
  Future<CommandAck> command(String path, Map<String, Object?>? body, CommandSigning sign, {String method = 'POST'}) =>
      _signed(
        _uri(path),
        body == null ? Uint8List(0) : Uint8List.fromList(utf8.encode(jsonEncode(body))),
        'application/json',
        sign,
        (r) => _read(r, CommandAck.fromJson),
        method: method,
      );

  /// `POST /voice/audio?agent_hint=` (1.3): a WAV recording, signed over its bytes. What the voice service did is a
  /// [VoiceResult] whatever the status (its 503 answers too: nobody listening, busy); an error body is an exception.
  Future<VoiceResult> voice(Uint8List wav, {String? agentHint, required CommandSigning sign}) =>
      _signed(_uri('voice/audio', {'agent_hint': ?agentHint}), wav, 'audio/wav', sign, (response) {
        final body = response.data;
        if (body is Map<String, Object?> && body.containsKey('state') && !body.containsKey('error')) {
          _learnClock(body);
          try {
            return VoiceResult.fromJson(body);
          } on Object catch (e) {
            throw BoxProtocolError('a voice answer the contract does not allow', e, response.statusCode);
          }
        }
        return _read(response, VoiceResult.fromJson);
      });

  /// A signed command (1.7) whose answer is not a plain ack: [read] its body as [T] (a new tab's id, a merge's result).
  Future<T> commandAs<T>(
    String path,
    Map<String, Object?>? body,
    CommandSigning sign,
    T Function(Map<String, Object?>) read, {
    String method = 'POST',
  }) => _signed(
    _uri(path),
    body == null ? Uint8List(0) : Uint8List.fromList(utf8.encode(jsonEncode(body))),
    'application/json',
    sign,
    (r) => _read(r, read),
    method: method,
  );

  /// `POST /voice/transcribe?agent_hint=` (1.7): a WAV recording, signed over its bytes, answered with its words and
  /// the box's confidence, no goal made. Each call is signed anew by [sign] (a retry is a new command).
  Future<VoiceTranscriptResult> transcribe(Uint8List wav, {String? agentHint, required CommandSigning sign}) => _signed(
    _uri('voice/transcribe', {'agent_hint': ?agentHint}),
    wav,
    'audio/wav',
    sign,
    (r) => _read(r, VoiceTranscriptResult.fromJson),
  );

  Future<T> _signed<T>(
    Uri uri,
    Uint8List body,
    String contentType,
    CommandSigning sign,
    T Function(Response<Object?>) read, {
    String method = 'POST',
  }) async {
    final Response<Object?> response;
    try {
      final pathAndQuery = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
      response = await _dio.requestUri<Object?>(
        uri,
        data: body.isEmpty && method == 'DELETE' ? null : body,
        options: Options(
          method: method,
          headers: {...await _headers(), signatureHeader: sign(method, pathAndQuery, body)},
          validateStatus: (_) => true,
          followRedirects: false,
          contentType: contentType,
        ),
      );
    } on DioException catch (e) {
      // Sent, and no answer in time: the box may have done it. Not connected at all: nothing reached it.
      if (e.type == DioExceptionType.sendTimeout || e.type == DioExceptionType.receiveTimeout) {
        throw BoxNoAnswer(e.error ?? e.type);
      }
      throw BoxUnreachable(e.error ?? e.type);
    }
    try {
      return read(response);
    } on BoxUnreachable catch (e) {
      // A gateway that gave up waiting for the box (504, Cloudflare's 524) had passed the command on.
      final status = response.statusCode;
      if (status == 504 || status == 524) throw BoxNoAnswer(e.cause);
      rethrow;
    }
  }

  Uri _uri(String path, [Map<String, String> query = const {}]) =>
      base.replace(path: '${base.path}/$path', queryParameters: query.isEmpty ? null : query);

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

  Future<T> _get<T>(String path, T Function(Map<String, Object?>) read, {Map<String, String> query = const {}}) async {
    for (var attempt = 0; ; attempt++) {
      try {
        final response = await _dio.getUri<Object?>(
          _uri(path, query),
          options: Options(headers: await _headers(), validateStatus: (_) => true, followRedirects: false),
        );
        final T value = _read(response, read);
        return value;
      } on BoxApiException catch (e) {
        if (!e.retryable || attempt >= retries || !_waitable(e.retryAfter)) rethrow;
        await Future<void>.delayed(e.retryAfter ?? _backoff.delay(attempt));
        continue;
      } on BoxUnreachable {
        if (attempt >= retries) rethrow;
      } on DioException catch (e) {
        if (attempt >= retries) throw BoxUnreachable(e.error ?? e.type);
      }
      await Future<void>.delayed(_backoff.delay(attempt));
    }
  }

  /// A wait the box asked for that a read sits out here; a longer one is the caller's to schedule.
  bool _waitable(Duration? retryAfter) => retryAfter == null || retryAfter <= _backoff.max;

  /// `Retry-After` in seconds (the box's, on a 429); a date or anything else is not read.
  static Duration? _retryAfterOf(Response<Object?> response) {
    final seconds = int.tryParse(response.headers.value('retry-after')?.trim() ?? '');
    return seconds == null || seconds < 0 ? null : Duration(seconds: seconds);
  }

  void _learnClock(Map<String, Object?> body) {
    final at = body['server_time'];
    final t = at is String ? DateTime.tryParse(at) : null;
    if (t != null) time.learn(t);
  }

  T _read<T>(Response<Object?> response, T Function(Map<String, Object?>) read) {
    final status = response.statusCode ?? 0;
    final access = accessRequiredOf(status, response.headers.value('www-authenticate'));
    if (access != null) throw access; // Access in front of the box, before the box
    final body = response.data;
    if (body is! Map<String, Object?>) {
      if (status >= 500) throw BoxUnreachable('HTTP $status from in front of the box');
      throw BoxProtocolError('HTTP $status without a JSON object body', body, status);
    }
    _learnClock(body);
    if (status >= 200 && status < 300) {
      try {
        return read(body);
      } on Object catch (e) {
        throw BoxProtocolError('HTTP $status with a body the contract does not allow', e, status);
      }
    }
    try {
      throw BoxApiException(status, ErrorResponse.fromJson(body).error, retryAfter: _retryAfterOf(response));
    } on BoxApiException {
      rethrow;
    } on Object catch (e) {
      if (status >= 500) throw BoxUnreachable('HTTP $status from in front of the box');
      throw BoxProtocolError('HTTP $status without the error body of 04 §4.1', e, status);
    }
  }
}

/// The box's clock as this device knows it: the skew its last answer's `server_time` showed. A signed command's `ts` is
/// the box's time (it refuses one more than 60 s away), so a phone whose clock is off still signs in time.
final class BoxTime {
  BoxTime({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// The box's clock minus this device's.
  Duration get skew => _skew;
  Duration _skew = Duration.zero;

  void learn(DateTime serverTime) => _skew = serverTime.difference(_clock().toUtc());

  /// Now, in the box's time.
  DateTime now() => _clock().toUtc().add(_skew);
}
