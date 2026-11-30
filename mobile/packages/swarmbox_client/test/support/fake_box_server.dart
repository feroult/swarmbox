import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

  /// The next live event is not sent: a lost frame.
  bool loseNext = false;

  /// Nothing more is sent on the sockets, pongs included.
  bool silent = false;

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
    if (path == '/m/v1/events/ws' && WebSocketTransformer.isUpgradeRequest(request)) {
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
    switch (path) {
      case '/m/v1/meta':
        return _json(request, 200, box.meta.toJson());
      case '/m/v1/snapshot':
        return _json(request, 200, box.snapshot.toJson());
      default:
        return _json(request, 404, {
          'error': {'code': 'not_found', 'message': 'no route $path', 'retryable': false},
          'server_time': '2026-11-30T09:43:54Z',
          'seq': box.snapshot.headSeq.toString(),
        });
    }
  }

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
