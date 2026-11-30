import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/studio_link.dart';
import 'package:swarmbox/features/sysop/application/sysop_home_provider.dart';
import 'package:swarmbox/features/sysop/domain/sysop_home.dart';
import 'package:swarmbox/main.dart' show studioEvents;

/// A Web Studio that sends one state, shaped as a real one (swarmbox_client's fixture).
Future<HttpServer> _studio() async {
  final fixture = File('../packages/swarmbox_client/test/fixtures/studio_snapshot.json').readAsStringSync();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async => (await WebSocketTransformer.upgrade(request)).add(fixture));
  return server;
}

void main() {
  test('the screens read a real box through the Studio, marked read-only', () async {
    final server = await _studio();
    final link = StudioLink(Uri.parse('ws://127.0.0.1:${server.port}/ws/events'), name: 'devbox');
    final container = ProviderContainer(overrides: [boxLinkProvider.overrideWithValue(link)]);
    addTearDown(() async {
      container.dispose();
      await link.close();
      await server.close(force: true);
    });
    container.listen(boxSnapshotProvider, (_, _) {});
    await container.read(boxSnapshotProvider.future);
    for (var i = 0; i < 100 && container.read(sysopHomeProvider) == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final home = container.read(sysopHomeProvider)!;
    expect(home.boxName, 'devbox');
    expect(home.mark, SourceMark.readOnly);
    expect(home.agents.map((a) => a.title), ['Auth Retry Fix', 'agy']);
    await expectLater(
      container.read(sysopCommandsProvider).decide('p3', allow: true),
      throwsA(isA<CommandFailure>().having((f) => f.kind, 'kind', CommandFailureKind.readOnly)),
    );
  });

  test('which Studio: the define, then ?studio=<url>, then ?studio for the page\'s own origin, else none', () {
    final page = Uri.parse('http://localhost:9898/phone.html?studio');
    expect(studioEvents({'studio': ''}, page), Uri.parse('ws://localhost:9898/ws/events'));
    expect(studioEvents({'studio': 'ws://10.0.2.2:7681/ws/events'}, page), Uri.parse('ws://10.0.2.2:7681/ws/events'));
    expect(studioEvents({}, page, define: 'ws://box.lan:7681/ws/events'), Uri.parse('ws://box.lan:7681/ws/events'));
    expect(studioEvents({}, page), isNull);
    expect(studioEvents({'studio': ''}, Uri.parse('https://box.example/')), Uri.parse('wss://box.example/ws/events'));
  });
}
