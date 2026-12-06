import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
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
    // A port this test keeps, where every connection is dropped unanswered: a freed port could meanwhile go to the test
    // runner's own socket, and the retry would then fail another file's load.
    final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(silent.close);
    silent.listen((socket) => socket.destroy());
    final address = server.base.replace(port: silent.port);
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

  group('what went wrong, told apart', () {
    late HttpServer front;
    late Future<void> Function(HttpRequest) answer;
    var asked = 0;

    setUp(() async {
      asked = 0;
      front = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      front.listen((r) async {
        asked += 1;
        await answer(r);
      });
      addTearDown(() => front.close(force: true));
    });

    Uri at() => Uri.parse('http://127.0.0.1:${front.port}/m/v1');
    Future<void> page(HttpRequest r, int status) async {
      r.response
        ..statusCode = status
        ..headers.contentType = ContentType.html
        ..write('<html><body>Bad gateway</body></html>');
      await r.response.close();
    }

    String sign(String method, String path, Uint8List body) => 'sig';
    BoxApi client({Dio? dio}) {
      final c = BoxApi(at(), backoff: _quick(), dio: dio);
      addTearDown(c.close);
      return c;
    }

    for (final status in [502, 530]) {
      test('a $status page in front of the box is unreachable, and a read tries again', () async {
        answer = (r) => page(r, status);
        await expectLater(client().meta(), throwsA(isA<BoxUnreachable>()));
        expect(asked, 3, reason: 'retried as an unreachable box is');
        await expectLater(client().command('sysop/stop', const {}, sign), throwsA(isA<BoxUnreachable>()));
      });
    }

    test('a gateway that gave up waiting (524) after a command: no answer, it may have been applied', () async {
      answer = (r) => page(r, 524);
      await expectLater(client().command('sysop/stop', const {}, sign), throwsA(isA<BoxNoAnswer>()));
      expect(asked, 1, reason: 'a command is never sent twice on its own');
    });

    test('a command sent and not answered in time is no answer, not unreachable', () async {
      answer = (r) async {
        await Future<void>.delayed(const Duration(milliseconds: 600));
        await page(r, 200);
      };
      final slow = Dio(BaseOptions(receiveTimeout: const Duration(milliseconds: 100), responseType: ResponseType.json));
      await expectLater(client(dio: slow).command('sysop/stop', const {}, sign), throwsA(isA<BoxNoAnswer>()));
    });

    test('a command to a box that is not there is unreachable: nothing was sent', () async {
      final address = at();
      await front.close(force: true);
      final gone = BoxApi(address, backoff: _quick());
      addTearDown(gone.close);
      await expectLater(gone.command('sysop/stop', const {}, sign), throwsA(isA<BoxUnreachable>()));
    });

    test('a 429 waits as long as its Retry-After says, then reads', () async {
      final at0 = DateTime.now();
      answer = (r) async {
        if (asked == 1) {
          r.response
            ..statusCode = 429
            ..headers.contentType = ContentType.json
            ..headers.set('retry-after', '1')
            ..write(
              jsonEncode({
                'error': {'code': 'rate_limited', 'message': 'wait', 'retryable': true},
                'server_time': '2026-12-04T10:00:00Z',
                'seq': 'e1:1',
              }),
            );
          await r.response.close();
          return;
        }
        r.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(FakeBox.design().meta.toJson()));
        await r.response.close();
      };
      final api = BoxApi(at(), backoff: Backoff(base: const Duration(milliseconds: 5), jitter: 0));
      addTearDown(api.close);
      expect((await api.meta()).name, 'devbox');
      expect(DateTime.now().difference(at0), greaterThanOrEqualTo(const Duration(milliseconds: 950)));
    });

    test('a Retry-After longer than the backoff\'s cap is the caller\'s to wait: the error, with it', () async {
      answer = (r) async {
        r.response
          ..statusCode = 429
          ..headers.contentType = ContentType.json
          ..headers.set('retry-after', '42')
          ..write(
            jsonEncode({
              'error': {'code': 'rate_limited', 'message': 'wait', 'retryable': true},
              'server_time': '2026-12-04T10:00:00Z',
              'seq': 'e1:1',
            }),
          );
        await r.response.close();
      };
      await expectLater(
        client().meta(),
        throwsA(isA<BoxApiException>().having((e) => e.retryAfter, 'retryAfter', const Duration(seconds: 42))),
      );
      expect(asked, 1);
    });
  });

  test('on the web, a bearer token rides in the socket subprotocols', () {
    expect(bearerProtocols({'Authorization': 'Bearer abc'}), ['swarmbox.v1', 'bearer.abc']);
    expect(bearerProtocols({}), ['swarmbox.v1']);
  });
}
