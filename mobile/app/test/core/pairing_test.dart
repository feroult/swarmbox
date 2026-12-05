import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/known_boxes.dart';
import 'package:swarmbox/core/connection/paired_link.dart';
import 'package:swarmbox/features/pairing/application/connect_controller.dart';
import 'package:swarmbox/features/pairing/domain/pairing.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_testing/swarmbox_testing.dart';

final _key = DeviceKey.generate();

Pairing _pairing(Uri base, {String boxId = 'bx_0a1b2c3d4e5f', String name = 'devbox'}) =>
    Pairing(base: base, boxId: boxId, deviceId: 'd_00000001', key: _key, name: name);

/// A container with an in-memory store and a pairing that answers [pair] (the box's side is the client's tests').
ProviderContainer _container(MemoryPairingStore store, {Future<Pairing> Function(Uri base, String deviceName)? pair}) {
  final c = ProviderContainer(
    overrides: [
      pairingStoreProvider.overrideWithValue(store),
      pairFunctionProvider.overrideWithValue(
        (base, {required deviceName, required platform, gate}) =>
            (pair ?? (b, _) async => _pairing(b))(base, deviceName),
      ),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

ApiError _error(String code) => ApiError(code: code, message: 'refused', retryable: false);

void main() {
  group('the address a person types', () {
    final cases = {
      'devbox.example.com': 'https://devbox.example.com/m/v1',
      'https://devbox.example.com/': 'https://devbox.example.com/m/v1',
      'devbox.example.com/m/v1': 'https://devbox.example.com/m/v1',
      '192.168.1.20:7681': 'http://192.168.1.20:7681/m/v1',
      'localhost:7681': 'http://localhost:7681/m/v1',
      'devbox.local:7681': 'http://devbox.local:7681/m/v1',
      ' http://10.0.0.2:7681/m/v1/ ': 'http://10.0.0.2:7681/m/v1',
    };
    for (final MapEntry(key: typed, value: base) in cases.entries) {
      test('"$typed" is $base', () => expect(boxApiBase(typed).toString(), base));
    }
    for (final typed in ['', '   ', 'ftp://box', 'dev box', 'http://']) {
      test('"$typed" is not an address', () => expect(boxApiBase(typed), isNull));
    }
  });

  test('a pairing\'s errors as the person reads them', () {
    expect(failureOf(BoxApiException(429, _error('rate_limited'))), PairFailure.busy);
    expect(failureOf(BoxApiException(404, _error('not_found'))), PairFailure.notABox);
    expect(failureOf(const BoxProtocolError('HTTP 404 without a JSON object body')), PairFailure.notABox);
    expect(failureOf(const BoxUnreachable('refused')), PairFailure.unreachable);
    expect(failureOf(BoxApiException(403, _error('bad_origin'))), PairFailure.refused);
  });

  test(
    'a 5xx without the box\'s body (Cloudflare\'s 502 or 530) and no answer in time are unreachable, never refused',
    () {
      expect(failureOf(const BoxUnreachable('HTTP 530 from in front of the box')), PairFailure.unreachable);
      expect(
        failureOf(const BoxProtocolError('HTTP 502 without a JSON object body', null, 502)),
        PairFailure.unreachable,
      );
      expect(failureOf(const BoxNoAnswer('receiveTimeout')), PairFailure.unreachable);
    },
  );

  test('a box at its cap of phones is its own failure, with the box\'s words', () {
    expect(failureOf(BoxApiException(422, _error('blocked_action'))), PairFailure.full);
  });

  test('a box older than m-v1 1.8, which still wants a pairing code, is a box to update', () {
    expect(failureOf(BoxApiException(403, _error('code_needed'))), PairFailure.boxTooOld);
    expect(failureOf(BoxApiException(403, _error('bad_code'))), PairFailure.boxTooOld);
  });

  group('the known boxes', () {
    test('pairing keeps the box and its key in the store, and links to it', () async {
      final store = MemoryPairingStore();
      final c = _container(store);
      await c.read(knownBoxesProvider.future);
      final box = await c
          .read(knownBoxesProvider.notifier)
          .pair(Uri.parse('https://devbox.example.com/m/v1'), deviceName: 'Phone');
      expect(c.read(knownBoxesProvider).value!.current, box);
      final again = _container(store);
      final loaded = await again.read(knownBoxesProvider.future);
      expect(loaded.current, box, reason: 'a new start reads what was kept');
      expect(loaded.current!.pairing.key.publicKeySpki, _key.publicKeySpki);
    });

    test('pairing the same box again replaces it; another box is added and linked', () async {
      final c = _container(
        MemoryPairingStore(),
        pair: (b, boxId) async => _pairing(b, boxId: boxId, name: boxId),
      );
      await c.read(knownBoxesProvider.future);
      final known = c.read(knownBoxesProvider.notifier);
      final base = Uri.parse('https://a.example.com/m/v1');
      // The fake answers the device name as the box's id.
      await known.pair(base, deviceName: 'bx_000001');
      await known.pair(base, deviceName: 'bx_000001');
      await known.pair(base, deviceName: 'bx_000002');
      final boxes = c.read(knownBoxesProvider).value!;
      expect(boxes.boxes.map((b) => b.boxId), ['bx_000002', 'bx_000001']);
      expect(boxes.current!.boxId, 'bx_000002');
      await known.select('bx_000001');
      expect(c.read(knownBoxesProvider).value!.current!.boxId, 'bx_000001');
    });

    test('a box that unpaired the phone stays in the list, marked, and links to nothing', () async {
      final c = _container(MemoryPairingStore());
      await c.read(knownBoxesProvider.future);
      final box = await c
          .read(knownBoxesProvider.notifier)
          .pair(Uri.parse('https://a.example.com/m/v1'), deviceName: 'P');
      await c.read(knownBoxesProvider.notifier).markRevoked(box.boxId);
      final known = c.read(knownBoxesProvider).value!;
      expect(known.current, isNull);
      expect(known.boxes.single.revoked, isTrue);
      expect(c.read(boxEntriesProvider).single.revoked, isTrue);
      await c.read(knownBoxesProvider.notifier).select(box.boxId);
      expect(c.read(knownBoxesProvider).value!.current, isNull, reason: 'a revoked box is never linked again');
    });

    test('a store another version wrote is read as no box, not a crash', () async {
      final c = _container(MemoryPairingStore('{"boxes": "?"}'));
      expect((await c.read(knownBoxesProvider.future)).boxes, isEmpty);
    });

    test('the link follows the current box: a paired box\'s link, nothing once it is revoked', () async {
      final store = MemoryPairingStore(
        jsonEncode({
          'current': 'bx_0a1b2c3d4e5f',
          'boxes': [KnownBox.of(_pairing(Uri.parse('http://127.0.0.1:9/m/v1')), pairedAt: DateTime.utc(2026)).toJson()],
        }),
      );
      final c = _container(store);
      expect(c.read(boxLinkSettledProvider), isFalse, reason: 'still loading');
      await c.read(knownBoxesProvider.future);
      final link = c.read(boxLinkProvider);
      expect(link, isA<PairedLink>());
      expect(link!.kind, LinkKind.box);
      expect(link.meta.name, 'devbox');
      await c.read(knownBoxesProvider.notifier).markRevoked('bx_0a1b2c3d4e5f');
      expect(c.read(boxLinkProvider), isNull);
      expect(c.read(boxLinkSettledProvider), isTrue);
    });
  });

  group('the paired link, against a fake box with its pairing, login and events socket', () {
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

    /// The link's next state that [test] accepts.
    Future<Snapshot> next(PairedLink link, bool Function(Snapshot) test) =>
        link.changes.firstWhere(test).timeout(const Duration(seconds: 5));

    test('loads the snapshot, then follows the box live over the socket', () async {
      final link = PairedLink(pairing);
      addTearDown(link.close);
      final first = await next(link, (_) => true);
      expect(first.agents, isNotEmpty);
      expect(link.meta.name, 'devbox');
      await _until(() => link.live);
      server.box.setStatus('t1', AgentState.blocked, message: 'allow?');
      final after = await next(link, (s) => s.agents.first.state == AgentState.blocked);
      expect(after.headSeq.n, greaterThan(first.headSeq.n));
      await expectLater(
        link.decide('ap_9', allow: true),
        throwsA(isA<LinkRefusal>().having((r) => r.code, 'code', 'step_up_required')),
      );
    });

    test('its commands are signed with the device key; the box\'s refusals keep their codes', () async {
      final link = PairedLink(pairing);
      addTearDown(link.close);
      await next(link, (_) => true);
      expect(await link.sendGoal('run the tests here', agentHint: 't1'), isNotNull);
      expect(server.commands.last.deviceId, pairing.deviceId);
      await link.decide('ap_9', allow: true, stepUp: true);
      expect(server.commands.last.signature!.stepUp, isTrue);
      await expectLater(
        link.decide('ap_9', allow: false),
        throwsA(isA<LinkRefusal>().having((r) => r.code, 'code', 'approval_expired')),
      );
      expect((await link.screen('t2'))!.lines, isNotEmpty);
      await link.requestSummary('t1');
      expect(link.capabilities, contains('voice.box_stt'));
    });

    test('a token that ended means a new login, and the box is followed again', () async {
      final link = PairedLink(pairing);
      addTearDown(link.close);
      await next(link, (_) => true);
      await _until(() => link.live);
      server.expireTokens();
      await server.dropSockets();
      await _until(() => link.live);
      server.box.setStatus('t1', AgentState.done);
      await next(link, (s) => s.agents.first.state == AgentState.done);
    });

    test('a device the box unpaired stops, and says so', () async {
      final revoked = Completer<void>();
      final link = PairedLink(pairing, onRevoked: revoked.complete);
      addTearDown(link.close);
      await next(link, (_) => true);
      await _until(() => link.live);
      server.devices.remove(pairing.deviceId);
      await server.dropSockets();
      await revoked.future.timeout(const Duration(seconds: 5));
      expect(link.snapshot, isNotNull, reason: 'the last state stays on screen');
    });
  });
}

/// Waits until [done] holds (5 s at most).
Future<void> _until(bool Function() done) async {
  final until = DateTime.now().add(const Duration(seconds: 5));
  while (!done()) {
    if (DateTime.now().isAfter(until)) throw TimeoutException('never');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
