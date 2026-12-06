import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/known_boxes.dart';
import 'package:swarmbox/core/storage/local_cache.dart';
import 'package:swarmbox/features/settings/application/theme_flavor.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart' show SbFamily;

/// What the phone keeps on itself: the theme, the boxes it knows and the offline copy of a box, each read back as it
/// was written, and each written no more than it needs.
ProviderContainer _container(List<Override> overrides) {
  final c = ProviderContainer(overrides: overrides);
  addTearDown(c.dispose);
  return c;
}

KnownBox _box(String boxId, {AccessClient? access}) => KnownBox(
  base: Uri.parse('https://$boxId.example.com/m/v1'),
  boxId: boxId,
  deviceId: 'd_00000001',
  privateHex: DeviceKey.generate().privateHex,
  name: boxId,
  pairedAt: DateTime.utc(2026, 11, 2),
  access: access,
);

/// A counting cache: how many writes reached the Keychain.
final class _CountingCache implements LocalCacheStore {
  final _memory = MemoryLocalCacheStore();
  int writes = 0;

  @override
  Future<String?> read(String key) => _memory.read(key);

  @override
  Future<void> write(String key, String value) {
    writes++;
    return _memory.write(key, value);
  }

  @override
  Future<void> delete(String key) => _memory.delete(key);
}

void main() {
  test('a new install follows the system; the theme chosen is the theme the next launch starts with', () async {
    final cache = MemoryLocalCacheStore();
    final first = ProviderContainer(overrides: [localCacheStoreProvider.overrideWithValue(cache)]);
    first.read(themeModeProvider);
    await pumpEventQueue();
    expect(first.read(themeModeProvider), ThemeModeChoice.system);
    first.read(themeModeProvider.notifier).set(ThemeModeChoice.light);
    await pumpEventQueue();
    first.dispose();

    final relaunched = _container([localCacheStoreProvider.overrideWithValue(cache)]);
    relaunched.read(themeModeProvider);
    await pumpEventQueue();
    expect(relaunched.read(themeModeProvider), ThemeModeChoice.light);
  });

  test(
    'a theme family chosen is the one the next launch starts with; a mode kept before the families still reads',
    () async {
      final cache = MemoryLocalCacheStore();
      await cache.write(themeFlavorKey, 'mocha');
      final first = ProviderContainer(overrides: [localCacheStoreProvider.overrideWithValue(cache)]);
      first
        ..read(themeModeProvider)
        ..read(themeFamilyChoiceProvider);
      await pumpEventQueue();
      expect(first.read(themeModeProvider), ThemeModeChoice.dark);
      expect(first.read(themeFamilyChoiceProvider), isNull, reason: 'a new install shows the box\'s family');
      first.read(themeFamilyChoiceProvider.notifier).set(SbFamily.nord);
      await pumpEventQueue();
      first.dispose();

      final relaunched = _container([localCacheStoreProvider.overrideWithValue(cache)]);
      relaunched.read(themeFamilyChoiceProvider);
      await pumpEventQueue();
      expect(relaunched.read(themeFamilyChoiceProvider), SbFamily.nord);
    },
  );

  group('the known boxes', () {
    test('one unreadable record costs that box only: the others load, and the next save keeps them', () async {
      final store = MemoryPairingStore(
        jsonEncode({
          'current': 'bx_a',
          'boxes': [
            _box('bx_a').toJson(),
            {'box_id': 'bx_broken', 'paired_at': 'yesterday'},
            _box('bx_b').toJson(),
          ],
        }),
      );
      final c = _container([pairingStoreProvider.overrideWithValue(store)]);
      final known = await c.read(knownBoxesProvider.future);
      expect([for (final b in known.boxes) b.boxId], ['bx_a', 'bx_b']);
      expect(known.current?.boxId, 'bx_a');

      await c.read(knownBoxesProvider.notifier).select('bx_b');
      final saved = jsonDecode(store.value!) as Map<String, Object?>;
      expect([for (final b in saved['boxes']! as List<Object?>) (b! as Map)['box_id']], ['bx_a', 'bx_b']);
    });

    test('forget removes the box\'s offline copy and signs out of its Access', () async {
      final mocked = HttpOverrides.current; // the test binding's stub answers 400 to every request
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = mocked);
      final revoked = <String>[];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        revoked.add(await utf8.decodeStream(req));
        req.response.statusCode = 200;
        await req.response.close();
      });
      final origin = 'http://127.0.0.1:${server.port}';
      final access = AccessClient(
        authorizationEndpoint: Uri.parse('$origin/authorize'),
        tokenEndpoint: Uri.parse('$origin/token'),
        revocationEndpoint: Uri.parse('$origin/revoke'),
        clientId: 'swarmbox-app',
        redirectUri: Uri.parse('dev.swarmbox.app:/oauth/callback'),
        resource: 'https://bx_a.example.com/m/v1',
      );
      final store = MemoryPairingStore(
        jsonEncode({
          'current': 'bx_a',
          'boxes': [_box('bx_a', access: access).toJson(), _box('bx_b').toJson()],
        }),
      )..keys[accessRefreshKey('bx_a')] = 'rt-1';
      final cache = MemoryLocalCacheStore({
        for (final key in [...boxCacheKeys('bx_a'), ...boxCacheKeys('bx_b')]) key: '{}',
      });
      final c = _container([
        pairingStoreProvider.overrideWithValue(store),
        localCacheStoreProvider.overrideWithValue(cache),
      ]);
      await c.read(knownBoxesProvider.future);

      await c.read(knownBoxesProvider.notifier).forget('bx_a');

      expect(cache.data.keys.where((k) => k.startsWith('swarmbox.cache.bx_a.')), isEmpty);
      expect(cache.data.keys.where((k) => k.startsWith('swarmbox.cache.bx_b.')), hasLength(4));
      expect(store.keys, isNot(contains(accessRefreshKey('bx_a'))));
      expect(revoked, hasLength(1));
      expect(Uri.splitQueryString(revoked.single)['token'], 'rt-1');
      expect([for (final b in c.read(knownBoxesProvider).value!.boxes) b.boxId], ['bx_b']);
    });

    test('the device\'s name is what the box accepts: trimmed, no control or format character, 64 at most', () async {
      final names = <String>[];
      final c = _container([
        pairingStoreProvider.overrideWithValue(MemoryPairingStore()),
        pairFunctionProvider.overrideWithValue((base, {required deviceName, required platform, gate}) async {
          names.add(deviceName);
          return Pairing(base: base, boxId: 'bx_a', deviceId: 'd_00000001', key: DeviceKey.generate(), name: 'a');
        }),
      ]);
      await c.read(knownBoxesProvider.future);
      final typed = '  Fer\u0007\u202e\'s\tiPhone ${'x' * 100}  ';
      final box = await c.read(knownBoxesProvider.notifier).pair(Uri.parse('https://a/m/v1'), deviceName: typed);
      expect(names.single, startsWith("Fer'siPhone x"));
      expect(names.single.runes, hasLength(64));
      expect(RegExp(r'[\p{Cc}\p{Cf}]', unicode: true).hasMatch(names.single), isFalse);
      expect(box.deviceName, names.single);
    });
  });

  test('the offline copy: a burst of 100 events is written at most twice', () async {
    final demo = DemoLink(box: FakeBox.design());
    addTearDown(demo.close);
    final cache = _CountingCache();
    final c = ProviderContainer(
      overrides: [boxLinkProvider.overrideWithValue(demo), localCacheStoreProvider.overrideWithValue(cache)],
    );
    final sub = c.listen(boxSnapshotProvider, (_, _) {});
    await pumpEventQueue();
    final before = cache.writes;
    expect(before, 1, reason: 'the first snapshot is kept at once');
    for (var i = 0; i < 100; i++) {
      demo.box.say('g42', 'step $i');
    }
    await pumpEventQueue();
    expect(cache.writes, before, reason: 'within the quiet time, nothing more is written');
    sub.close();
    c.dispose(); // what is pending is written when the link goes (as when the app leaves the screen)
    expect(cache.writes, before + 1);
  });
}
