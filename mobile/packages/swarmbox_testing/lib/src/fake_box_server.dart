import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:pointycastle/digests/sha256.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

/// A [FakeBox] behind `/m/v1` on 127.0.0.1, on a port the system picks: what the client tests talk to. It records
/// what it was asked and lets a test break things: drop the sockets, lose one live frame, fall silent, fail a call.
class FakeBoxServer {
  FakeBoxServer._(this.box, this._server, this.heartbeatS) {
    _server.listen(_handle);
    _events = box.events.listen(_broadcast);
  }

  static Future<FakeBoxServer> start(FakeBox box, {int heartbeatS = 25}) async =>
      FakeBoxServer._(box, await HttpServer.bind(InternetAddress.loopbackIPv4, 0), heartbeatS);

  final FakeBox box;
  final HttpServer _server;
  final int heartbeatS;
  late final StreamSubscription<BoxEvent> _events;
  final _sockets = <WebSocket>[];

  /// The `since` of every socket opened, in order (null: none).
  final List<String?> socketSince = [];

  /// The headers of every request, in order.
  final List<HttpHeaders> requestHeaders = [];

  /// The frames the app sent (presence, ack, pong).
  final List<Map<String, Object?>> received = [];

  /// The next calls answer this instead (status, error code, retryable), one each.
  final List<(int, String, bool)> failures = [];

  /// Something in front of the box answers instead of it, as a Cloudflare Access login page: every call is 403 HTML.
  bool loginWall = false;

  /// Access without its app sign-in in front of the box: every call is sent to the login page (302).
  bool loginRedirect = false;

  /// Cloudflare Access with Managed OAuth in front of `/m/v1` (plan D-m), as the owner's account answered it: without a
  /// valid `cf-access-token`, a 401 naming the resource's metadata; the discovery, a dynamic registration, an
  /// authorization that sends the browser back with a code, a token endpoint that checks PKCE S256, refresh tokens that
  /// rotate, a revocation.
  bool access = false;

  /// The Access login refuses (the person cancelled, or is not in the policy): the browser comes back with an error.
  bool accessDenies = false;

  /// How long an Access token lasts, in seconds.
  int accessSeconds = 900;

  /// The access tokens Access accepts now.
  final Set<String> accessTokens = {};

  /// The refresh tokens Access accepts now.
  final Set<String> refreshTokens = {};

  /// The clients registered, by id: their redirect URIs.
  final Map<String, List<String>> accessClients = {};

  /// How many times the token endpoint was asked (a test sees a refresh).
  int tokenCalls = 0;

  final Map<String, ({String challenge, String client, String redirect})> _codes = {};
  var _minted = 0;

  /// Every Access token given ends now (the next call is refused and the app refreshes).
  void expireAccessTokens() => accessTokens.clear();

  /// The `/m/v1` root's origin, where the fake authorization server lives too.
  String get _origin => 'http://127.0.0.1:${_server.port}';

  /// Fields of `GET /meta` changed from the box's own (another `api_version`, a newer `min_app_version`).
  final Map<String, Object?> metaPatch = {};

  /// The next live event is not sent: a lost frame.
  bool loseNext = false;

  /// Nothing more is sent on the sockets, pongs included.
  bool silent = false;

  /// With it, the box's pairing and login (contracts/README.md, "Pairing and signing"): a code works once, a challenge
  /// once, a signature is checked with the device's key, and `GET /snapshot` needs a token it gave.
  bool auth = false;

  /// The pairing codes still open.
  final Set<String> codes = {};

  /// The paired devices: id → public key (SPKI, base64url).
  final Map<String, String> devices = {};

  final Map<String, String> _challenges = {};
  final Map<String, String> _tokens = {};
  var _issued = 0;

  /// Every access token given ends now, as 15 minutes would.
  void expireTokens() => _tokens.clear();

  /// `https://…/m/v1` of this server.
  Uri get base => Uri.parse('http://127.0.0.1:${_server.port}/m/v1');

  /// Closes every open socket, as a network change would.
  Future<void> dropSockets() async {
    for (final s in [..._sockets]) {
      await s.close();
    }
    _sockets.clear();
  }

  /// Sends [frame] on every open socket.
  void sendFrame(Map<String, Object?> frame) {
    for (final s in _sockets) {
      s.add(jsonEncode(frame));
    }
  }

  Future<void> close() async {
    await _events.cancel();
    await dropSockets();
    await _server.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    requestHeaders.add(request.headers);
    final path = request.uri.path;
    if (access) {
      if (path.startsWith('/as/') || path.startsWith('/.well-known/')) return _accessRoute(request, path);
      if (path.startsWith('/m/') && !accessTokens.contains(request.headers.value(accessTokenHeader))) {
        request.response.headers.set(
          'www-authenticate',
          'Bearer realm="OAuth", error="invalid_token", error_description="Missing or invalid access token", '
              'resource_metadata="$_origin/.well-known/cloudflare-access-protected-resource/m/v1"',
        );
        return _json(request, 401, {'error': 'invalid_token', 'error_description': 'Missing or invalid access token'});
      }
    }
    if (loginRedirect) {
      request.response
        ..statusCode = 302
        ..headers.set('location', 'https://team.cloudflareaccess.com/cdn-cgi/access/login/web.example.com');
      await request.response.close();
      return;
    }
    if (loginWall) {
      request.response
        ..statusCode = 403
        ..headers.contentType = ContentType.html
        ..write('<html><body>Sign in with Cloudflare Access</body></html>');
      await request.response.close();
      return;
    }
    if (path == '/m/v1/events/ws' && WebSocketTransformer.isUpgradeRequest(request)) {
      if (auth) {
        final device = _tokens[_bearer(request)];
        if (device == null) return _error(request, 401, 'token_expired');
        if (!devices.containsKey(device)) return _error(request, 403, 'device_revoked');
      }
      await _socket(request);
      return;
    }
    if (failures.isNotEmpty) {
      final (status, code, retryable) = failures.removeAt(0);
      return _json(request, status, {
        'error': {'code': code, 'message': 'failed on purpose', 'retryable': retryable},
        'server_time': '2026-11-30T09:43:54Z',
        'seq': box.snapshot.headSeq.toString(),
      });
    }
    if (auth && request.method == 'POST') return _authRoute(request, path);
    switch (path) {
      case '/m/v1/meta':
        return _json(request, 200, {...box.meta.toJson(), ...metaPatch});
      case '/m/v1/snapshot':
        if (auth) {
          final device = _tokens[_bearer(request)];
          if (device == null) return _error(request, 401, 'token_expired');
          if (!devices.containsKey(device)) return _error(request, 403, 'device_revoked');
        }
        return _json(request, 200, box.snapshot.toJson());
      default:
        return _json(request, 404, {
          'error': {'code': 'not_found', 'message': 'no route $path', 'retryable': false},
          'server_time': '2026-11-30T09:43:54Z',
          'seq': box.snapshot.headSeq.toString(),
        });
    }
  }

  Future<void> _accessRoute(HttpRequest request, String path) async {
    switch (path) {
      case '/.well-known/cloudflare-access-protected-resource/m/v1':
        return _json(request, 200, {
          'resource': '$_origin/m/v1',
          'protected': true,
          'authorization_servers': ['$_origin/as'],
        });
      case '/as/.well-known/oauth-authorization-server':
        return _json(request, 200, {
          'issuer': '$_origin/as',
          'authorization_endpoint': '$_origin/as/authorize',
          'token_endpoint': '$_origin/as/token',
          'registration_endpoint': '$_origin/as/register',
          'revocation_endpoint': '$_origin/as/revoke',
          'response_types_supported': ['code'],
          'grant_types_supported': ['authorization_code', 'refresh_token'],
          'token_endpoint_auth_methods_supported': ['none'],
          'code_challenge_methods_supported': ['S256'],
        });
      case '/as/register':
        final body = jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
        final id = 'client-${accessClients.length + 1}';
        accessClients[id] = [for (final u in body['redirect_uris']! as List<Object?>) u! as String];
        return _json(request, 201, {'client_id': id, ...body});
      case '/as/authorize':
        final q = request.uri.queryParameters;
        final redirect = q['redirect_uri'] ?? '';
        if (!(accessClients[q['client_id']] ?? const []).contains(redirect) || q['code_challenge_method'] != 'S256') {
          return _json(request, 400, {'error': 'invalid_request'});
        }
        final back = Uri.parse(redirect).replace(
          queryParameters: accessDenies
              ? {'error': 'access_denied', 'state': q['state'] ?? ''}
              : {
                  'code': _mint('code', (code) {
                    _codes[code] = (challenge: q['code_challenge']!, client: q['client_id']!, redirect: redirect);
                  }),
                  'state': q['state'] ?? '',
                },
        );
        request.response
          ..statusCode = 302
          ..headers.set('location', back.toString());
        await request.response.close();
        return;
      case '/as/token':
        tokenCalls += 1;
        final form = Uri.splitQueryString(await utf8.decodeStream(request));
        final bool ok;
        if (form['grant_type'] == 'authorization_code') {
          final code = _codes.remove(form['code']);
          final verifier = form['code_verifier'] ?? '';
          final challenge = base64Url.encode(SHA256Digest().process(utf8.encode(verifier))).replaceAll('=', '');
          ok =
              code != null &&
              code.client == form['client_id'] &&
              code.redirect == form['redirect_uri'] &&
              code.challenge == challenge;
        } else if (form['grant_type'] == 'refresh_token') {
          ok = refreshTokens.remove(form['refresh_token']); // rotated: the old one works once
        } else {
          ok = false;
        }
        if (!ok) return _json(request, 400, {'error': 'invalid_grant'});
        return _json(request, 200, {
          'access_token': _mint('oauth:at', accessTokens.add),
          'token_type': 'bearer',
          'expires_in': accessSeconds,
          'refresh_token': _mint('rt', refreshTokens.add),
        });
      case '/as/revoke':
        final form = Uri.splitQueryString(await utf8.decodeStream(request));
        refreshTokens.remove(form['token']);
        accessTokens.remove(form['token']);
        return _json(request, 200, {});
      default:
        return _error(request, 404, 'not_found');
    }
  }

  String _mint(String kind, void Function(String) keep) {
    final value = '$kind-${_minted++}-${Random().nextInt(1 << 32)}';
    keep(value);
    return value;
  }

  /// The request's access token: `Authorization: Bearer`, or the web's subprotocol `bearer.<token>`.
  static String _bearer(HttpRequest request) {
    final header = request.headers.value('authorization');
    if (header != null && header.startsWith('Bearer ')) return header.substring(7);
    final protocols = request.headers.value('sec-websocket-protocol') ?? '';
    for (final p in protocols.split(',')) {
      if (p.trim().startsWith('bearer.')) return p.trim().substring(7);
    }
    return '';
  }

  Future<void> _authRoute(HttpRequest request, String path) async {
    final body = jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
    final envelope = {'server_time': '2026-11-30T09:43:54Z', 'seq': box.snapshot.headSeq.toString()};
    switch (path) {
      case '/m/v1/pair':
        // Without a code, only through Access (plan D-n: the box reads Access's assertion of the person).
        if (body['code'] == null) {
          if (!access) return _error(request, 403, 'code_needed');
        } else if (!codes.remove(body['code'])) {
          return _error(request, 403, 'bad_code');
        }
        final id = 'd_${(devices.length + 1).toRadixString(16).padLeft(8, '0')}';
        devices[id] = body['device_public_key']! as String;
        return _json(request, 200, {
          ...envelope,
          'device_id': id,
          'box_id': box.meta.boxId,
          'scopes': ['read'],
        });
      case '/m/v1/auth/challenge':
        final id = body['device_id']! as String;
        if (!devices.containsKey(id)) return _error(request, 403, 'device_revoked');
        final nonce = 'n${(_issued++).toString().padLeft(21, '0')}';
        _challenges[nonce] = id;
        return _json(request, 200, {...envelope, 'nonce': nonce, 'expires_in': 60});
      case '/m/v1/auth/token':
        final id = body['device_id']! as String;
        final nonce = body['nonce']! as String;
        if (_challenges.remove(nonce) != id) return _error(request, 401, 'bad_challenge');
        final key = devices[id];
        if (key == null) return _error(request, 403, 'device_revoked');
        if (!verifyDeviceSignature(key, '$nonce.$id.${box.meta.boxId}', body['signature']! as String)) {
          return _error(request, 403, 'bad_signature');
        }
        final token = 'tok${_issued++}';
        _tokens[token] = id;
        return _json(request, 200, {
          ...envelope,
          'access_token': token,
          'expires_in': 900,
          'scopes': ['read'],
        });
      default:
        return _error(request, 404, 'not_found');
    }
  }

  Future<void> _error(HttpRequest request, int status, String code) => _json(request, status, {
    'error': {'code': code, 'message': 'refused', 'retryable': false},
    'server_time': '2026-11-30T09:43:54Z',
    'seq': box.snapshot.headSeq.toString(),
  });

  Future<void> _socket(HttpRequest request) async {
    final since = request.uri.queryParameters['since'];
    socketSince.add(since);
    final socket = await WebSocketTransformer.upgrade(request);
    _sockets.add(socket);
    socket.listen((message) {
      final frame = jsonDecode(message as String) as Map<String, Object?>;
      received.add(frame);
      if (frame['type'] == 'ping' && !silent) socket.add(jsonEncode({'type': 'pong'}));
    }, onDone: () => _sockets.remove(socket));
    final head = box.snapshot.headSeq;
    socket.add(
      jsonEncode({
        'type': 'hello',
        'head_seq': head.toString(),
        'epoch': head.epoch,
        'server_time': '2026-11-30T09:43:54Z',
        'heartbeat_s': heartbeatS,
      }),
    );
    if (since == null) return;
    final from = Seq.parse(since);
    final missed = box.journalSince(from);
    if (missed == null) {
      socket.add(jsonEncode({'type': 'reset', 'reason': from.epoch == head.epoch ? 'too_old' : 'new_epoch'}));
      return;
    }
    for (final e in missed) {
      socket.add(jsonEncode(e.toJson()));
    }
  }

  void _broadcast(BoxEvent event) {
    if (silent) return;
    if (loseNext) {
      loseNext = false;
      return;
    }
    for (final s in _sockets) {
      s.add(jsonEncode(event.toJson()));
    }
  }

  static Future<void> _json(HttpRequest request, int status, Object body) async {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await request.response.close();
  }
}
