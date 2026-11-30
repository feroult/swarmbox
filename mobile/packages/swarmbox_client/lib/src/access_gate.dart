import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:pointycastle/digests/sha256.dart';

import 'errors.dart';

/// The header that carries the Access token on every call and the socket (06 §6.1a): `Authorization` stays the box's.
const accessTokenHeader = 'cf-access-token';

/// Opens [url] in the system's browser (ASWebAuthenticationSession, Custom Tabs) and answers the URL it was sent back
/// to, on [callbackScheme]: the only part of the sign-in that is the platform's (the app gives one; a test fakes it).
typedef BrowserLogin = Future<Uri> Function(Uri url, {required String callbackScheme});

/// The box is behind Cloudflare Access with Managed OAuth (plan D-m): a 401 that names where to learn how to sign in.
final class AccessRequired implements Exception {
  const AccessRequired(this.resourceMetadata);

  /// The resource's metadata (RFC 9728): it names the authorization server.
  final Uri resourceMetadata;

  @override
  String toString() => 'AccessRequired($resourceMetadata)';
}

/// The Access sign-in ended (no refresh token, or a refused one): the person signs in again in the browser.
final class AccessSignInNeeded implements Exception {
  const AccessSignInNeeded(this.reason);

  final String reason;

  @override
  String toString() => 'AccessSignInNeeded($reason)';
}

/// A 401 of Access in front of the box, read from its `WWW-Authenticate` (`Bearer ... resource_metadata="..."`); null
/// for any other answer.
AccessRequired? accessRequiredOf(int status, String? wwwAuthenticate) {
  if (status != 401 || wwwAuthenticate == null || !wwwAuthenticate.toLowerCase().startsWith('bearer')) return null;
  final m = RegExp('resource_metadata="([^"]+)"').firstMatch(wwwAuthenticate);
  final url = m == null ? null : Uri.tryParse(m.group(1)!);
  return url == null || !url.isScheme('https') && !url.isScheme('http') ? null : AccessRequired(url);
}

/// This app as an OAuth client of one Access team: its endpoints and its registration (a public client, no secret).
final class AccessClient {
  const AccessClient({
    required this.authorizationEndpoint,
    required this.tokenEndpoint,
    required this.clientId,
    required this.redirectUri,
    required this.resource,
    this.revocationEndpoint,
  });

  factory AccessClient.fromJson(Map<String, Object?> json) => AccessClient(
    authorizationEndpoint: Uri.parse(json['authorization_endpoint']! as String),
    tokenEndpoint: Uri.parse(json['token_endpoint']! as String),
    revocationEndpoint: json['revocation_endpoint'] == null ? null : Uri.parse(json['revocation_endpoint']! as String),
    clientId: json['client_id']! as String,
    redirectUri: Uri.parse(json['redirect_uri']! as String),
    resource: json['resource']! as String,
  );

  final Uri authorizationEndpoint;
  final Uri tokenEndpoint;
  final Uri? revocationEndpoint;
  final String clientId;
  final Uri redirectUri;

  /// What the tokens are for (RFC 8707): the box's `/m/v1` root.
  final String resource;

  Map<String, Object?> toJson() => {
    'authorization_endpoint': authorizationEndpoint.toString(),
    'token_endpoint': tokenEndpoint.toString(),
    'revocation_endpoint': revocationEndpoint?.toString(),
    'client_id': clientId,
    'redirect_uri': redirectUri.toString(),
    'resource': resource,
  };

  /// Learns the authorization server from the resource's metadata (RFC 9728, then RFC 8414) and registers this app with
  /// it (RFC 7591, a public client with [redirectUri]).
  static Future<AccessClient> discover(
    AccessRequired required, {
    required Uri redirectUri,
    required String resource,
    String clientName = 'SwarmBox',
    Dio? dio,
  }) async {
    final http = dio ?? _newDio();
    try {
      final protected = await _json(http.getUri<Object?>(required.resourceMetadata));
      final servers = protected['authorization_servers'];
      if (servers is! List || servers.isEmpty || servers.first is! String) {
        throw const BoxProtocolError('the resource metadata names no authorization server');
      }
      final issuer = Uri.parse(servers.first as String);
      final meta = await _json(
        http.getUri<Object?>(issuer.replace(path: '${issuer.path}/.well-known/oauth-authorization-server')),
      );
      final methods = meta['code_challenge_methods_supported'];
      if (methods is! List || !methods.contains('S256')) {
        throw const BoxProtocolError('the authorization server does not do PKCE S256');
      }
      final registration = meta['registration_endpoint'];
      if (registration is! String) throw const BoxProtocolError('the authorization server registers no client');
      final client = await _json(
        http.postUri<Object?>(
          Uri.parse(registration),
          data: {
            'client_name': clientName,
            'redirect_uris': [redirectUri.toString()],
            'grant_types': ['authorization_code', 'refresh_token'],
            'response_types': ['code'],
            'token_endpoint_auth_method': 'none',
          },
        ),
      );
      return AccessClient(
        authorizationEndpoint: Uri.parse(meta['authorization_endpoint']! as String),
        tokenEndpoint: Uri.parse(meta['token_endpoint']! as String),
        revocationEndpoint: meta['revocation_endpoint'] is String
            ? Uri.parse(meta['revocation_endpoint']! as String)
            : null,
        clientId: client['client_id']! as String,
        redirectUri: redirectUri,
        resource: resource,
      );
    } finally {
      if (dio == null) http.close();
    }
  }
}

/// The Access side of one box (plan D-m): signs in in the browser (authorization code with PKCE S256 and a state), keeps
/// the access token in memory and the refresh token where [onRefreshToken] puts it (it rotates at each use), and gives
/// the `cf-access-token` header, refreshed a minute before it ends.
class AccessGate {
  AccessGate(
    this.client, {
    String? refreshToken,
    Future<String?> Function()? loadRefreshToken,
    this.onRefreshToken,
    Dio? dio,
    DateTime Function()? clock,
    Random? random,
  }) : _refresh = refreshToken,
       _load = loadRefreshToken,
       _dio = dio ?? _newDio(),
       _clock = clock ?? DateTime.now,
       _random = random ?? Random.secure();

  final AccessClient client;

  /// Called with each new refresh token (null after a sign-out): the app keeps it in secure storage.
  final void Function(String? refreshToken)? onRefreshToken;

  /// Reads the kept refresh token, once, at the first refresh (the app's secure storage is asynchronous).
  Future<String?> Function()? _load;

  final Dio _dio;
  final DateTime Function() _clock;
  final Random _random;
  String? _refresh;
  String? _access;
  DateTime? _accessEnds;
  Future<void>? _refreshing;

  /// Whether the gate can give a token without the browser (a kept token not read yet counts).
  bool get signedIn => _refresh != null || _load != null || (_access != null && _clock().isBefore(_accessEnds!));

  /// Signs in in the browser: the person enters the Access login (the Studio's e-mail code), and the gate keeps the
  /// tokens. Throws [AccessSignInNeeded] when the browser came back without a code (cancelled, refused).
  Future<void> signIn(BrowserLogin browser) async {
    final verifier = _token(48);
    final state = _token(16);
    final challenge = base64Url
        .encode(SHA256Digest().process(Uint8List.fromList(ascii.encode(verifier))))
        .replaceAll('=', '');
    final url = client.authorizationEndpoint.replace(
      queryParameters: {
        ...client.authorizationEndpoint.queryParameters,
        'response_type': 'code',
        'client_id': client.clientId,
        'redirect_uri': client.redirectUri.toString(),
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
        'resource': client.resource,
      },
    );
    final back = await browser(url, callbackScheme: client.redirectUri.scheme);
    final p = back.queryParameters;
    if (p['state'] != state) throw const AccessSignInNeeded('the browser came back with another state');
    final code = p['code'];
    if (code == null) throw AccessSignInNeeded(p['error_description'] ?? p['error'] ?? 'no code');
    await _grant({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': client.redirectUri.toString(),
      'client_id': client.clientId,
      'code_verifier': verifier,
      'resource': client.resource,
    });
  }

  /// The headers for a call or the socket: the Access token, refreshed when it ends within a minute. Throws
  /// [AccessSignInNeeded] when only the browser can give one.
  Future<Map<String, String>> headers() async {
    final ends = _accessEnds;
    if (_access == null || ends == null || _clock().isAfter(ends.subtract(const Duration(minutes: 1)))) {
      await refresh();
    }
    return {accessTokenHeader: _access!};
  }

  /// A new access token from the refresh token (one refresh at a time).
  Future<void> refresh() => _refreshing ??= () async {
    try {
      final load = _load;
      _load = null;
      if (_refresh == null && load != null) _refresh = await load();
      final token = _refresh;
      if (token == null) throw const AccessSignInNeeded('not signed in');
      await _grant({
        'grant_type': 'refresh_token',
        'refresh_token': token,
        'client_id': client.clientId,
        'resource': client.resource,
      });
    } finally {
      _refreshing = null;
    }
  }();

  /// Forgets the access token: the next call refreshes (Access refused it before its end).
  void dropAccessToken() {
    _access = null;
    _accessEnds = null;
  }

  /// Signs out: the refresh token is revoked at the authorization server and forgotten.
  Future<void> signOut() async {
    final token = _refresh;
    _refresh = null;
    dropAccessToken();
    onRefreshToken?.call(null);
    final revoke = client.revocationEndpoint;
    if (token == null || revoke == null) return;
    try {
      await _dio.postUri<Object?>(
        revoke,
        data: {'token': token, 'token_type_hint': 'refresh_token', 'client_id': client.clientId},
        options: Options(contentType: Headers.formUrlEncodedContentType, validateStatus: (_) => true),
      );
    } on DioException {
      // the token is forgotten here anyway; Access ends it at the grant's end
    }
  }

  void close() => _dio.close(force: true);

  Future<void> _grant(Map<String, String> form) async {
    final Response<Object?> response;
    try {
      response = await _dio.postUri<Object?>(
        client.tokenEndpoint,
        data: form,
        options: Options(contentType: Headers.formUrlEncodedContentType, validateStatus: (_) => true),
      );
    } on DioException catch (e) {
      throw BoxUnreachable(e.error ?? e.type);
    }
    final body = response.data;
    final status = response.statusCode ?? 0;
    if (status >= 400 && status < 500) {
      // invalid_grant and its kind: the refresh token ended or was revoked, the code was used.
      final error = body is Map ? body['error'] : null;
      if (form['grant_type'] == 'refresh_token') {
        _refresh = null;
        onRefreshToken?.call(null);
      }
      throw AccessSignInNeeded('$status ${error ?? 'refused'}');
    }
    if (body is! Map<String, Object?> || body['access_token'] is! String) {
      throw BoxProtocolError('HTTP $status from the token endpoint without a token', body, status);
    }
    _access = body['access_token']! as String;
    final seconds = body['expires_in'] is int ? body['expires_in']! as int : 900;
    _accessEnds = _clock().add(Duration(seconds: seconds));
    final refresh = body['refresh_token'];
    if (refresh is String && refresh != _refresh) {
      _refresh = refresh;
      onRefreshToken?.call(refresh);
    }
  }

  String _token(int bytes) =>
      base64Url.encode(List<int>.generate(bytes, (_) => _random.nextInt(256))).replaceAll('=', '');
}

Dio _newDio() => Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    responseType: ResponseType.json,
  ),
);

Future<Map<String, Object?>> _json(Future<Response<Object?>> call) async {
  final Response<Object?> response;
  try {
    response = await call;
  } on DioException catch (e) {
    if (e.response != null) {
      final status = e.response!.statusCode;
      throw BoxProtocolError('HTTP $status from the Access sign-in', e.response!.data, status);
    }
    throw BoxUnreachable(e.error ?? e.type);
  }
  final body = response.data;
  if (body is Map<String, Object?>) return body;
  if (body is String) {
    final decoded = jsonDecode(body);
    if (decoded is Map<String, Object?>) return decoded;
  }
  throw BoxProtocolError(
    'HTTP ${response.statusCode} from the Access sign-in without a JSON object',
    body,
    response.statusCode,
  );
}
