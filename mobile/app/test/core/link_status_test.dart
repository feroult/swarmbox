import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/app_version.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/connection/paired_link.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';

void main() {
  test('the app\'s version is the pubspec\'s', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version: '));
    expect(line.substring(9).split('+').first, appVersion);
  });

  test('a version is at least another, part by part; one that is not a version never is', () {
    expect(atLeastVersion('0.1.0', '0.1.0'), isTrue);
    expect(atLeastVersion('0.10.0', '0.9.9'), isTrue);
    expect(atLeastVersion('0.1.0+3', '0.1.0'), isTrue);
    expect(atLeastVersion('0.1.0', '0.2.0'), isFalse);
    expect(atLeastVersion('1.0', '0.1.0'), isFalse);
    expect(atLeastVersion('0.1.0', 'x'), isFalse);
  });

  group('the paired link\'s state (02\'s state machine), against the fake box', () {
    late FakeBoxServer server;
    late Pairing pairing;

    // flutter test answers every HTTP call 400 by default; these talk to a real server on 127.0.0.1.
    setUpAll(() {
      final mocked = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = mocked);
    });

    setUp(() async {
      server = await FakeBoxServer.start(FakeBox.design())
        ..auth = true;
      addTearDown(server.close);
      pairing = await pairDevice(server.base, deviceName: 'Phone', platform: 'android');
    });

    PairedLink open() {
      final link = PairedLink(pairing, firstRetry: const Duration(milliseconds: 50));
      addTearDown(link.close);
      return link;
    }

    Future<LinkStatus> reach(PairedLink link, LinkHealth health) async {
      if (link.status.health == health) return link.status;
      return link.statusChanges.firstWhere((s) => s.health == health).timeout(const Duration(seconds: 5));
    }

    test('connecting, then live; the socket lost is degraded, with when it was last live; then live again', () async {
      final link = open();
      expect(link.status.health, LinkHealth.connecting);
      final live = await reach(link, LinkHealth.live);
      expect(live.lastLive, isNotNull);
      await server.dropSockets();
      final degraded = await reach(link, LinkHealth.degraded);
      expect(degraded.lastLive, isNotNull);
      expect(degraded.retryIn, isNotNull);
      expect(link.snapshot, isNotNull, reason: 'the last state stays on screen');
      await reach(link, LinkHealth.live);
    });

    test('a login page in front of the box stops the link: no retry until retry()', () async {
      server.loginWall = true;
      final link = open();
      final stopped = await reach(link, LinkHealth.needsLogin);
      expect(stopped.halted, isTrue);
      expect(stopped.problem?.detail, contains('403'));
      final asked = server.requestHeaders.length;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(server.requestHeaders.length, asked, reason: 'never a retry storm');
      server.loginWall = false;
      await link.retry();
      await reach(link, LinkHealth.live);
    });

    test('a box of another major of the API is incompatible, and so is one that asks for a newer app', () async {
      server.metaPatch['api_version'] = '2.0';
      final other = open();
      expect(
        (await reach(other, LinkHealth.incompatible)).problem,
        const LinkProblem(LinkProblemKind.otherApi, boxApi: '2'),
      );
      server.metaPatch
        ..clear()
        ..['min_app_version'] = '9.0.0';
      final newer = open();
      expect((await reach(newer, LinkHealth.incompatible)).problem?.minApp, '9.0.0');
      expect(newer.snapshot, isNull, reason: 'nothing is read from a box the app does not speak');
    });

    /// Every status the link goes through from now, kept.
    List<LinkStatus> watch(PairedLink link) {
      final seen = <LinkStatus>[];
      final sub = link.statusChanges.listen(seen.add);
      addTearDown(sub.cancel);
      return seen;
    }

    Future<Snapshot> queueOf(PairedLink link, int n) =>
        link.changes.firstWhere((s) => s.sysop?.queueLen == n).timeout(const Duration(seconds: 5));

    test('a reset whose snapshot fails once: degraded, tried again, then live and following', () async {
      final link = open();
      await reach(link, LinkHealth.live);
      final seen = watch(link);
      server.failures.add((500, 'internal', false));
      server.sendFrame({'type': 'reset', 'reason': 'too_old'});
      await reach(link, LinkHealth.degraded);
      await reach(link, LinkHealth.live);
      expect(seen.map((s) => s.health), containsAllInOrder([LinkHealth.degraded, LinkHealth.live]));
      final next = queueOf(link, 9);
      server.box.setSysop(queueLen: 9);
      await next;
      expect(link.live, isTrue);
    });

    test('in that state, wake() reads the snapshot now, not at the backoff\'s next try', () async {
      final link = PairedLink(pairing, firstRetry: const Duration(seconds: 30));
      addTearDown(link.close);
      await reach(link, LinkHealth.live);
      server.failures.add((500, 'internal', false));
      server.sendFrame({'type': 'reset', 'reason': 'too_old'});
      final degraded = await reach(link, LinkHealth.degraded);
      expect(degraded.retryIn, greaterThan(const Duration(seconds: 20)));
      link.wake();
      await reach(link, LinkHealth.live);
    });

    test('the meta is read again after a drop: what the box can do follows it', () async {
      server.metaPatch['capabilities'] = ['terminal'];
      final link = open();
      await reach(link, LinkHealth.live);
      expect(link.capabilities, isNot(contains('sysop')));
      server.metaPatch['capabilities'] = ['terminal', 'sysop'];
      await server.dropSockets();
      await reach(link, LinkHealth.degraded);
      await reach(link, LinkHealth.live);
      for (var i = 0; i < 100 && !link.capabilities.contains('sysop'); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(link.capabilities, contains('sysop'));
    });

    test('a token of 5 s is renewed before it ends: never degraded over 12 s', () async {
      server.tokenSeconds = 5;
      final link = open();
      await reach(link, LinkHealth.live);
      final seen = watch(link);
      await Future<void>.delayed(const Duration(seconds: 12));
      expect(seen.map((s) => s.health), isNot(contains(LinkHealth.degraded)));
      expect(link.status.health, LinkHealth.live);
      expect(server.socketSince.length, greaterThanOrEqualTo(3), reason: 'the socket moved to each new token');
      expect(server.refusedSockets, 0);
    });

    test('a 4401 close logs in before the next connect: never a try with the token that ended', () async {
      // A socket that tries again at once: the login must come before it, not race it.
      final link = PairedLink(
        pairing,
        firstRetry: const Duration(milliseconds: 50),
        socket: (base, headers) => EventSocket(
          base,
          headers: headers,
          backoff: Backoff(base: Duration.zero),
        ),
      );
      addTearDown(link.close);
      await reach(link, LinkHealth.live);
      server.expireTokens();
      await server.dropSockets(code: 4401, reason: 'token_expired');
      await reach(link, LinkHealth.degraded);
      await reach(link, LinkHealth.live);
      expect(server.refusedSockets, 0);
    });

    test('a 401 with the box\'s own body (bad_challenge) is tried again, never a sign-in halt', () async {
      server.failures.add((401, 'bad_challenge', false));
      final link = open();
      final seen = watch(link);
      await reach(link, LinkHealth.live);
      expect(seen.map((s) => s.health), isNot(contains(LinkHealth.needsLogin)));
    });

    test('a box that never answered yet is tried again until it does', () async {
      // A port this test keeps, where every connection is dropped unanswered. Not a closed port: the link retries until
      // teardown, and a freed port can go to the test runner's own socket, which then fails another file's load.
      final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(silent.close);
      silent.listen((socket) => socket.destroy());
      final address = server.base.replace(port: silent.port);
      final link = PairedLink(
        Pairing(base: address, boxId: pairing.boxId, deviceId: pairing.deviceId, key: pairing.key, name: 'devbox'),
        firstRetry: const Duration(milliseconds: 50),
      );
      addTearDown(link.close);
      final noted = await link.statusChanges.first.timeout(const Duration(seconds: 5));
      expect(noted.health, LinkHealth.connecting);
      expect(noted.problem, isNotNull);
    });
  });
}
