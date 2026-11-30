import 'dart:math';

import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';
import 'package:test/test.dart';

Backoff _quick() => Backoff(base: const Duration(milliseconds: 5), max: const Duration(milliseconds: 20), jitter: 0);

void main() {
  late FakeBoxServer server;
  late BoxApi api;

  setUp(() async {
    server = await FakeBoxServer.start(FakeBox.design());
    api = BoxApi(server.base, backoff: _quick(), headers: () => {'Authorization': 'Bearer t0ken'});
    addTearDown(() async {
      api.close();
      await server.close();
    });
  });

  test('reads the meta and the snapshot, with the link headers', () async {
    final meta = await api.meta();
    final snapshot = await api.snapshot();
    expect(meta.name, 'devbox');
    expect(snapshot.agents.length, 6);
    expect(snapshot.headSeq, meta.headSeq);
    expect(server.requestHeaders.map((h) => h.value('authorization')), everyElement('Bearer t0ken'));
  });

  test('a retryable error is tried again, and the read succeeds', () async {
    server.failures.add((503, 'sysop_down', true));
    expect((await api.meta()).name, 'devbox');
    expect(server.requestHeaders.length, 2);
  });

  test('an error that is not retryable is the box\'s own, at once', () async {
    server.failures.add((403, 'device_revoked', false));
    await expectLater(
      api.meta(),
      throwsA(isA<BoxApiException>().having((e) => (e.status, e.error.code), 'error', (403, 'device_revoked'))),
    );
    expect(server.requestHeaders.length, 1);
  });

  test('a retryable error that lasts ends as that error, after the retries', () async {
    server.failures.addAll([(503, 'bus_down', true), (503, 'bus_down', true), (503, 'bus_down', true)]);
    await expectLater(api.snapshot(), throwsA(isA<BoxApiException>()));
    expect(server.requestHeaders.length, 3);
  });

  test('a login page in front of the box is a login wall, not the box\'s error', () async {
    server.loginWall = true;
    await expectLater(
      api.meta(),
      throwsA(isA<BoxProtocolError>().having((e) => (e.status, e.isLoginWall), 'wall', (403, true))),
    );
  });

  test('a redirect to a login page is a login wall too, not followed', () async {
    server.loginRedirect = true;
    await expectLater(
      api.meta(),
      throwsA(isA<BoxProtocolError>().having((e) => (e.status, e.isLoginWall), 'wall', (302, true))),
    );
    expect(server.requestHeaders, hasLength(1), reason: 'the login page was not asked');
  });

  test('a box that is not there is unreachable', () async {
    final address = server.base;
    await server.close();
    final gone = BoxApi(address, backoff: _quick(), retries: 1);
    addTearDown(gone.close);
    await expectLater(gone.meta(), throwsA(isA<BoxUnreachable>()));
  });

  group('backoff', () {
    test('doubles from its base up to its cap', () {
      final b = Backoff(jitter: 0);
      expect(
        [for (var i = 0; i < 8; i++) b.delay(i).inMilliseconds],
        [500, 1000, 2000, 4000, 8000, 16000, 30000, 30000],
      );
    });

    test('spreads each wait within its jitter, never past the cap', () {
      final b = Backoff(random: Random(7));
      for (var i = 0; i < 200; i++) {
        final d = b.delay(2).inMilliseconds;
        expect(d, inInclusiveRange(1600, 2400));
        expect(b.delay(40), lessThanOrEqualTo(const Duration(seconds: 30)));
      }
    });
  });

  test('on the web, a bearer token rides in the socket subprotocols', () {
    expect(bearerProtocols({'Authorization': 'Bearer abc'}), ['swarmbox.v1', 'bearer.abc']);
    expect(bearerProtocols({}), ['swarmbox.v1']);
  });
}
