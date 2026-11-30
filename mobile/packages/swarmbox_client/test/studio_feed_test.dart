import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

/// A Web Studio's /ws/events on 127.0.0.1, on a port the system picks.
class _FakeStudio {
  _FakeStudio._(this._server) {
    _server.listen((request) async {
      if (request.uri.path != '/ws/events') {
        request.response.statusCode = 404;
        await request.response.close();
        return;
      }
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      opened++;
      socket.add(jsonEncode(fixture));
    });
  }

  static Future<_FakeStudio> start() async => _FakeStudio._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  final sockets = <WebSocket>[];
  int opened = 0;
  final Map<String, Object?> fixture =
      jsonDecode(File('test/fixtures/studio_snapshot.json').readAsStringSync()) as Map<String, Object?>;

  Uri get uri => Uri.parse('ws://127.0.0.1:${_server.port}/ws/events');

  void send(Map<String, Object?> message) {
    for (final s in sockets) {
      s.add(jsonEncode(message));
    }
  }

  Future<void> drop() async {
    for (final s in [...sockets]) {
      await s.close();
    }
    sockets.clear();
  }

  Future<void> close() async {
    await drop();
    await _server.close(force: true);
  }
}

void main() {
  late _FakeStudio studio;
  late StudioFeed feed;
  late List<Snapshot> seen;

  setUp(() async {
    studio = await _FakeStudio.start();
    feed = StudioFeed(studio.uri, backoff: Backoff(base: const Duration(milliseconds: 5), jitter: 0));
    seen = [];
    feed.snapshots.listen(seen.add);
    addTearDown(() async {
      await feed.close();
      await studio.close();
    });
  });

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  test('the first state, then each state message, as the next seq', () async {
    feed.start();
    await until(() => seen.length == 1);
    studio
      ..send({...studio.fixture, 'type': 'event', 'active': 't1m'})
      ..send({...studio.fixture, 'type': 'sysop'});
    await until(() => seen.length == 3);
    expect(seen.map((s) => s.headSeq.n), [1, 2, 3]);
    expect(seen[1].activeAgentId, 't1m');
    expect(feed.latest, seen.last);
  });

  test('messages that are not the state are not for the app', () async {
    feed.start();
    await until(() => seen.length == 1);
    studio
      ..send({'type': 'sysop_events', 'gid': 'g1', 'events': <Object?>[]})
      ..send({'type': 'open_url', 'url': 'https://example.com'})
      ..send({...studio.fixture, 'type': 'theme'});
    await until(() => seen.length == 2);
    expect(seen.last.headSeq.n, 2);
  });

  test('a dropped socket comes back by itself, and says so', () async {
    final states = <bool>[];
    feed.connected.listen(states.add);
    feed.start();
    await until(() => seen.length == 1);
    await studio.drop();
    await until(() => studio.opened == 2 && seen.length == 2);
    expect(states, [true, false, true]);
  });
}
