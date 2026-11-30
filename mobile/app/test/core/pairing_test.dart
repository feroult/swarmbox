import 'dart:async';
import 'dart:convert';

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

final _key = DeviceKey.generate();

Pairing _pairing(Uri base, {String boxId = 'bx_0a1b2c3d4e5f', String name = 'devbox'}) =>
    Pairing(base: base, boxId: boxId, deviceId: 'd_00000001', key: _key, name: name);

/// A container with an in-memory store and a pairing that answers [pair] (the box's side is the client's tests').
ProviderContainer _container(MemoryPairingStore store, {Future<Pairing> Function(Uri base, String code)? pair}) {
  final c = ProviderContainer(
    overrides: [
      pairingStoreProvider.overrideWithValue(store),
      pairFunctionProvider.overrideWithValue(
        (base, {required code, required deviceName, required platform}) =>
            (pair ?? (b, _) async => _pairing(b))(base, code),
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
    expect(failureOf(BoxApiException(403, _error('bad_code'))), PairFailure.badCode);
    expect(failureOf(BoxApiException(429, _error('rate_limited'))), PairFailure.busy);
    expect(failureOf(BoxApiException(404, _error('not_found'))), PairFailure.notABox);
    expect(failureOf(const BoxProtocolError('HTTP 404 without a JSON object body')), PairFailure.notABox);
    expect(failureOf(const BoxUnreachable('refused')), PairFailure.unreachable);
    expect(failureOf(BoxApiException(403, _error('bad_origin'))), PairFailure.refused);
  });

  group('the known boxes', () {
    test('pairing keeps the box and its key in the store, and links to it', () async {
      final store = MemoryPairingStore();
      final c = _container(store);
      await c.read(knownBoxesProvider.future);
      final box = await c
          .read(knownBoxesProvider.notifier)
          .pair(Uri.parse('https://devbox.example.com/m/v1'), code: 'AAAAAAAAAAAAAAAAAAAAAA', deviceName: 'Phone');
      expect(c.read(knownBoxesProvider).value!.current, box);
      final again = _container(store);
      final loaded = await again.read(knownBoxesProvider.future);
      expect(loaded.current, box, reason: 'a new start reads what was kept');
      expect(loaded.current!.pairing.key.publicKeySpki, _key.publicKeySpki);
    });

    test('pairing the same box again replaces it; another box is added and linked', () async {
      final c = _container(
        MemoryPairingStore(),
        pair: (b, code) async => _pairing(b, boxId: code, name: code),
      );
      await c.read(knownBoxesProvider.future);
      final known = c.read(knownBoxesProvider.notifier);
      final base = Uri.parse('https://a.example.com/m/v1');
      await known.pair(base, code: 'bx_000001', deviceName: 'P');
      await known.pair(base, code: 'bx_000001', deviceName: 'P');
      await known.pair(base, code: 'bx_000002', deviceName: 'P');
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
          .pair(Uri.parse('https://a.example.com/m/v1'), code: 'c', deviceName: 'P');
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

  group('the paired link', () {
    test('reads the box, says each new state, and refuses commands until wave 4', () async {
      final session = _FakeSession([FakeBox.design().snapshot, FakeBox.design().snapshot]);
      final link = PairedLink(session.pairing, session: session, poll: const Duration(milliseconds: 1));
      addTearDown(link.close);
      final states = await link.changes.take(2).toList();
      expect(states, hasLength(2));
      expect(link.snapshot, states.last);
      expect(link.meta.name, 'devbox');
      await expectLater(link.decide('a', allow: true), throwsA(isA<LinkRefusal>()));
      await expectLater(link.sendGoal('x'), throwsA(isA<LinkRefusal>()));
    });

    test('a box that is away is tried again; device_revoked stops it and says so', () async {
      final revoked = Completer<void>();
      final session = _FakeSession([
        const BoxUnreachable('asleep'),
        FakeBox.design().snapshot,
        BoxApiException(403, _error('device_revoked')),
      ]);
      final link = PairedLink(
        session.pairing,
        session: session,
        poll: const Duration(milliseconds: 1),
        onRevoked: revoked.complete,
      );
      addTearDown(link.close);
      await revoked.future;
      expect(link.snapshot, isNotNull, reason: 'the state before the refusal stays');
      final reads = session.reads;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(session.reads, reads, reason: 'nothing more is asked');
    });
  });
}

/// A session whose reads answer [answers] in turn (a snapshot, or an error thrown).
class _FakeSession implements BoxSession {
  _FakeSession(this.answers);

  final List<Object> answers;
  int reads = 0;

  @override
  Pairing get pairing => _pairing(Uri.parse('http://127.0.0.1:9/m/v1'));

  @override
  BoxApi get api => _FakeApi();

  @override
  Future<Snapshot> snapshot() async {
    final next = answers[reads < answers.length ? reads : answers.length - 1];
    reads += 1;
    if (next is Snapshot) return next;
    throw next as Exception;
  }

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeApi implements BoxApi {
  @override
  Future<BoxMeta> meta() async => FakeBox.design().meta;

  @override
  void close() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
