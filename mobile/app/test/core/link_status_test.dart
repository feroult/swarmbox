import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/app_version.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/connection/paired_link.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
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
        ..auth = true
        ..codes.add('AAAAAAAAAAAAAAAAAAAAAA');
      addTearDown(server.close);
      pairing = await pairDevice(server.base, code: 'AAAAAAAAAAAAAAAAAAAAAA', deviceName: 'Phone', platform: 'android');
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
      expect(stopped.problem, contains('403'));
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
      expect((await reach(other, LinkHealth.incompatible)).problem, contains('/m/v2'));
      server.metaPatch
        ..clear()
        ..['min_app_version'] = '9.0.0';
      final newer = open();
      expect((await reach(newer, LinkHealth.incompatible)).problem, contains('9.0.0'));
      expect(newer.snapshot, isNull, reason: 'nothing is read from a box the app does not speak');
    });

    test('a box that never answered yet is tried again until it does', () async {
      server.loginWall = false;
      final address = server.base;
      await server.close();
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
