import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
        if (!codes.remove(body['code'])) return _error(request, 403, 'bad_code');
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
