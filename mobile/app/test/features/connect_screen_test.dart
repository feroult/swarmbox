import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/known_boxes.dart';
import 'package:swarmbox/features/pairing/application/connect_controller.dart';
import 'package:swarmbox/features/pairing/domain/pairing.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

const _code = 'AAAAAAAAAAAAAAAAAAAAAA';

/// The box reached through its Cloudflare login.
const _behindAccess = 'devbox.example.com';

/// The app without a box. Pairing answers as a box would (the wire is the client's tests'): [_behindAccess] pairs
/// without a code, through its Cloudflare login (plan D-n); any other asks for the code. A linked box is the demo box (a
/// paired link would poll the network).
Future<MemoryPairingStore> _pumpConnect(
  WidgetTester tester, {
  MemoryPairingStore? store,
  SbFlavor flavor = SbFlavor.mocha,
  List<Uri>? asked,
  DevicePlatform? platform,
}) async {
  final kept = store ?? MemoryPairingStore();
  await pumpApp(
    tester,
    flavor: flavor,
    overrides: [
      if (platform != null) devicePlatformProvider.overrideWithValue(platform),
      pairingStoreProvider.overrideWithValue(kept),
      pairFunctionProvider.overrideWithValue((base, {code, required deviceName, required platform, gate}) async {
        asked?.add(base);
        if (code == null && base.host != _behindAccess) {
          throw const BoxApiException(403, ApiError(code: 'code_needed', message: 'no', retryable: false));
        }
        if (code != null && code != _code) {
          throw const BoxApiException(403, ApiError(code: 'bad_code', message: 'no', retryable: false));
        }
        return Pairing(
          base: base,
          boxId: 'bx_0a1b2c3d4e5f',
          deviceId: 'd_00000001',
          key: DeviceKey.generate(),
          name: 'devbox',
        );
      }),
      boxLinkProvider.overrideWith((ref) {
        if (ref.watch(knownBoxesProvider.select((k) => k.value?.current)) == null) return null;
        final link = DemoLink(box: FakeBox.design(clock: () => designMoment));
        ref.onDispose(link.close);
        return link;
      }),
    ],
  );
  return kept;
}

/// Pairs with [address] alone; with a [code], types it once the box asked for one, and pairs again.
Future<void> _fill(WidgetTester tester, {required String address, String? code}) async {
  await tester.tap(find.byKey(const Key('connect-with-code')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('connect-code')), findsNothing, reason: 'no code until the box asks');
  await tester.enterText(find.byKey(const Key('connect-address')), address);
  await tester.tap(find.byKey(const Key('connect-pair')));
  await tester.pumpAndSettle();
  if (code == null) return;
  await tester.enterText(find.byKey(const Key('connect-code')), code);
  await tester.tap(find.byKey(const Key('connect-pair')));
  await tester.pumpAndSettle();
}

/// A store with one box that unpaired this phone.
MemoryPairingStore _withRevoked() => MemoryPairingStore(
  jsonEncode({
    'current': null,
    'boxes': [
      KnownBox(
        base: Uri.parse('https://build.example.com/m/v1'),
        boxId: 'bx_99',
        deviceId: 'd_00000009',
        privateHex: DeviceKey.generate().privateHex,
        name: 'build-server',
        pairedAt: DateTime.utc(2026, 11, 2),
        revoked: true,
      ).toJson(),
    ],
  }),
);

void main() {
  testWidgets('without a box, home is Connect: the cube, the word mark, the line, the way to pair', (tester) async {
    await _pumpConnect(tester);
    expect(find.byType(SbSwarmCube), findsOneWidget);
    expect(find.text('SwarmBox'), findsOneWidget);
    expect(find.text('Your sysop and its agents, in your pocket.'), findsOneWidget);
    expect(find.byKey(const Key('back')), findsNothing);
    expect(find.text('No code needed behind your Cloudflare login.'), findsOneWidget);
    // The command never breaks: its spaces are non-breaking.
    expect(find.text('Elsewhere, run swarmbox\u00A0mobile\u00A0pair on the box.', findRichText: true), findsOneWidget);
  });

  testWidgets('the Sysop chat opened without a box is Connect, never an empty chat', (tester) async {
    await _pumpConnect(tester);
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.sysopChat);
    await tester.pumpAndSettle();
    expect(find.text('Your sysop and its agents, in your pocket.'), findsOneWidget);
  });

  for (final (platform, label) in [
    (DevicePlatform.ios, "This phone's name"),
    (DevicePlatform.android, "This phone's name"),
    (DevicePlatform.web, "This device's name"),
    (DevicePlatform.linux, "This device's name"),
  ]) {
    testWidgets('the device\'s name field on ${platform.name}: $label', (tester) async {
      await _pumpConnect(tester, platform: platform);
      await tester.tap(find.byKey(const Key('connect-with-code')));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
    });
  }

  testWidgets('through the Cloudflare login, the address alone pairs: home is the sysop', (tester) async {
    final asked = <Uri>[];
    final store = await _pumpConnect(tester, asked: asked);
    await _fill(tester, address: _behindAccess);
    expect(asked, [Uri.parse('https://devbox.example.com/m/v1')]);
    expect(find.byKey(const Key('head-title')), findsOneWidget);
    expect(jsonDecode(store.value!), containsPair('current', 'bx_0a1b2c3d4e5f'));
  });

  testWidgets('a box that wants a code asks for it, and pairs with it', (tester) async {
    final asked = <Uri>[];
    await _pumpConnect(tester, asked: asked);
    await _fill(tester, address: '192.168.1.20:7681');
    expect(
      find.text('This box asks for a pairing code here. Run swarmbox mobile pair on it, and type the code.'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('connect-code')), _code);
    await tester.tap(find.byKey(const Key('connect-pair')));
    await tester.pumpAndSettle();
    expect(asked, [Uri.parse('http://192.168.1.20:7681/m/v1'), Uri.parse('http://192.168.1.20:7681/m/v1')]);
    expect(find.byKey(const Key('head-title')), findsOneWidget);
  });

  testWidgets('a wrong code says so, and typing again clears it', (tester) async {
    await _pumpConnect(tester);
    await _fill(tester, address: '192.168.1.20:7681', code: 'BBBBBBBBBBBBBBBBBBBBBB');
    expect(find.text('The code is wrong, used or ended. Make a new one on the box.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('connect-code')), _code);
    await tester.pump();
    expect(find.byKey(const Key('connect-failure')), findsNothing);
  });

  testWidgets('an address that is not one is refused before anything is sent', (tester) async {
    final asked = <Uri>[];
    await _pumpConnect(tester, asked: asked);
    await _fill(tester, address: 'dev box');
    expect(find.byKey(const Key('connect-failure')), findsOneWidget);
    expect(asked, isEmpty);
  });

  testWidgets('a box that unpaired the phone is listed, marked, and cannot be linked', (tester) async {
    await _pumpConnect(tester, store: _withRevoked());
    expect(find.text('build-server'), findsOneWidget);
    expect(find.text('unpaired by the box'), findsOneWidget);
    await tester.tap(find.byKey(const Key('known-bx_99')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('head-title')), findsNothing);
  });

  testWidgets('opened from the sysop, it has Back, and pairing returns to the sysop', (tester) async {
    await _pumpConnect(tester);
    await _fill(tester, address: _behindAccess);
    final router = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);
    unawaited(router.push(Routes.connect));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('back')), findsOneWidget);
    expect(find.text('linked'), findsOneWidget, reason: 'the box now in the list, linked');
    await tester.tap(find.byKey(const Key('known-bx_0a1b2c3d4e5f')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('head-title')), findsOneWidget);
  });

  for (final flavor in SbFlavor.values) {
    testWidgets('screen 01 in ${flavor.label}', (tester) async {
      await _pumpConnect(tester, store: _withRevoked(), flavor: flavor);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/connect.${flavor.name}.png'));
    });
  }

  testWidgets('screen 01, the form with a refusal', (tester) async {
    await _pumpConnect(tester);
    await _fill(tester, address: '192.168.1.20:7681', code: 'BBBBBBBBBBBBBBBBBBBBBB');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/connect_form.mocha.png'));
  });

  testWidgets('at 200 % text, nothing overflows', (tester) async {
    await pumpApp(tester, textScale: 2, overrides: [pairingStoreProvider.overrideWithValue(_withRevoked())]);
    await tester.tap(find.byKey(const Key('connect-with-code')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
