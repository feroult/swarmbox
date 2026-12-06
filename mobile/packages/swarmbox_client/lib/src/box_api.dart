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
  Future<AgentScreen?> screen(String agentId, {int? lines, String? since}) => _retrying(() async {
    final response = await _dio.getUri<Object?>(
      _uri('agents/${Uri.encodeComponent(agentId)}/screen', {'lines': ?lines?.toString(), 'since': ?since}),
      options: Options(headers: await _headers(), validateStatus: (_) => true, followRedirects: false),
    );
    if (response.statusCode == 304) return null;
    return _read(response, AgentScreen.fromJson);
  });

  // ---- The reads of 1.9 (04 §4.7); each needs its capability in `meta` ----

  /// `GET /files/stat` (1.9, `files`): what [path] points at (`~/…` or `/tmp/…`, a `:12` or `#L12-L30` suffix read as
  /// its line); a relative [path] resolves against [cwd], an agent's folder.
  Future<FileStat> fileStat(String path, {String? cwd}) =>
      _get('files/stat', FileStat.fromJson, query: {'path': path, 'cwd': ?cwd});

  /// `GET /files/list` (1.9, `files`): a folder's entries, folders first, at most 500.
  Future<FileList> fileList(String path) => _get('files/list', FileList.fromJson, query: {'path': path});

  /// `GET /files/read` (1.9, `files`): a text file's first [max] bytes (the box's 256 KiB when absent, 2 MiB at most).
  Future<FileText> fileRead(String path, {int? max}) =>
      _get('files/read', FileText.fromJson, query: {'path': path, 'max': ?max?.toString()});

  /// `GET /files/raw` (1.9, `files`): the file's bytes and type, for images, media and sharing; a file over 20 MiB is
  /// refused (`too_large`). An answer without the box's sandbox header did not come from the box, and is not trusted.
  Future<FileBytes> fileRaw(String path) => _retrying(() async {
    final response = await _dio.getUri<List<int>>(
      _uri('files/raw', {'path': path}),
      options: Options(
        headers: await _headers(),
        validateStatus: (_) => true,
        followRedirects: false,
        responseType: ResponseType.bytes,
      ),
    );
    final status = response.statusCode ?? 0;
    final bytes = response.data ?? const <int>[];
    final sandboxed = (response.headers.value('content-security-policy') ?? '').contains('sandbox');
    if (status >= 200 && status < 300 && sandboxed) {
      return FileBytes(
        Uint8List.fromList(bytes),
        mime: response.headers.value('content-type') ?? 'application/octet-stream',
      );
    }
    Object? body;
    try {
      body = jsonDecode(utf8.decode(bytes));
    } on Object {
      body = null;
    }
    final error = Response<Object?>(
      requestOptions: response.requestOptions,
      data: body,
      statusCode: status,
      headers: response.headers,
    );
    if (status >= 200 && status < 300) {
      throw BoxProtocolError('HTTP $status: raw bytes without the box\'s sandbox header', null, status);
    }
    return _read<FileBytes>(error, (_) => throw StateError('an error status read as a file'));
  });

  /// `GET /previews` (1.9, `previews`): the dev servers, probed now (refetch rather than cache).
  Future<PreviewList> previews() => _get('previews', PreviewList.fromJson);

  /// `GET /usage?period=` (1.9, `usage`): spend and tokens of [period]; `503 unavailable` on a box without the ledger.
  Future<UsageReport> usage({UsagePeriod period = UsagePeriod.week}) =>
      _get('usage', UsageReport.fromJson, query: {'period': usagePeriodWire(period)});

  /// `GET /box/settings` (1.12, `box.settings`): the box's languages, default agent, worktree mode and facts.
  Future<BoxSettings> boxSettings() => _get('box/settings', BoxSettings.fromJson);

  /// `GET /worktrees/{id}` (1.9, `worktrees.detail`): one worktree in full, with its main checkout's push job: polling
  /// it follows a push.
  Future<WorktreeDetail> worktree(String worktreeId) =>
      _get('worktrees/${Uri.encodeComponent(worktreeId)}', WorktreeDetail.fromJson);

  /// `GET /worktrees/{id}/diff` (1.9, `worktrees.detail`): the unified diff against the base, of [file] or of all.
  Future<WorktreeDiff> worktreeDiff(String worktreeId, {String? file}) =>
      _get('worktrees/${Uri.encodeComponent(worktreeId)}/diff', WorktreeDiff.fromJson, query: {'file': ?file});

  /// A read of a later minor (1.14 on): `GET` [path] with [query], its body read as [T], retried as every read is.
  /// The typed reads are [BoxSession]'s (`jobs`, `stacks`, `automations`…).
  Future<T> getAs<T>(String path, T Function(Map<String, Object?>) read, {Map<String, String> query = const {}}) =>
      _get(path, read, query: query);

  /// `POST /uploads` (1.14, `uploads`): [bytes] of an image or a file as [mime], named [filename] when given, signed
  /// over its bytes; the box path to name in `send`'s `attachments`. Never retried (a retry is a new upload).
  Future<UploadResult> upload(
    Uint8List bytes, {
    required String mime,
    String? filename,
    required CommandSigning sign,
  }) => _signed(
    _uri('uploads'),
    bytes,
    mime,
    sign,
    (r) => _read(r, UploadResult.fromJson),
    headers: {uploadFilenameHeader: ?filename},
  );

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
    Map<String, String> headers = const {},
  }) async {
    final Response<Object?> response;
    try {
      final pathAndQuery = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
      response = await _dio.requestUri<Object?>(
        uri,
        data: body.isEmpty && method == 'DELETE' ? null : body,
        options: Options(
          method: method,
          headers: {...await _headers(), ...headers, signatureHeader: sign(method, pathAndQuery, body)},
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

  Future<T> _get<T>(String path, T Function(Map<String, Object?>) read, {Map<String, String> query = const {}}) =>
      _retrying(() async {
        final response = await _dio.getUri<Object?>(
          _uri(path, query),
          options: Options(headers: await _headers(), validateStatus: (_) => true, followRedirects: false),
        );
        return _read(response, read);
      });

  /// A read, tried again with [Backoff] (or the box's `Retry-After`) while the box is unreachable or says to.
  Future<T> _retrying<T>(Future<T> Function() once) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await once();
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

/// The header that names an upload's file (1.14, `POST /uploads`).
const uploadFilenameHeader = 'X-SB-Filename';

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

/// A file's bytes as `GET /files/raw` gave them (1.9), and the type the box said.
final class FileBytes {
  const FileBytes(this.bytes, {required this.mime});

  final Uint8List bytes;

  /// The box's `Content-Type` (`image/png`, `application/octet-stream` when it does not know).
  final String mime;
}

/// [period] as `GET /usage` takes it (`24h`, `7d`, `30d`, `all`).
String usagePeriodWire(UsagePeriod period) => switch (period) {
  UsagePeriod.day => '24h',
  UsagePeriod.week => '7d',
  UsagePeriod.month => '30d',
  UsagePeriod.all => 'all',
  UsagePeriod.unknown => throw ArgumentError.value(period, 'period', 'not a period the box serves'),
};
