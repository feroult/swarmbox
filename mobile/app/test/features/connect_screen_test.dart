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

/// The box reached through its Cloudflare login.
const _behindAccess = 'devbox.example.com';

/// A box older than m-v1 1.8: it still wants a pairing code.
const _oldBox = 'old.example.com';

/// A box with as many phones paired as it keeps.
const _fullBox = 'full.example.com';

/// A box behind a tunnel whose origin is down: Cloudflare's 530 page.
const _downBox = 'down.example.com';

const _fullWords =
    'the box has as many paired devices as it keeps: revoke an old one first (swarmbox mobile revoke <device>)';

/// The app without a box. Pairing answers as a box would (the wire is the client's tests'): any box pairs without a
/// code (m-v1 1.8), but [_oldBox] answers `code_needed`. A linked box is the demo box (a paired link would poll the
/// network).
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
      pairFunctionProvider.overrideWithValue((base, {required deviceName, required platform, gate}) async {
        asked?.add(base);
        if (base.host == _oldBox) {
          throw const BoxApiException(403, ApiError(code: 'code_needed', message: 'no', retryable: false));
        }
        if (base.host == _fullBox) {
          throw const BoxApiException(422, ApiError(code: 'blocked_action', message: _fullWords, retryable: false));
        }
        if (base.host == _downBox) throw const BoxUnreachable('HTTP 530 from in front of the box');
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

/// Opens the form, types [address] and pairs.
Future<void> _fill(WidgetTester tester, {required String address}) async {
  await tester.tap(find.byKey(const Key('connect-with-code')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('connect-address')), address);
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
    expect(find.text("You sign in with your box's Cloudflare login. No code."), findsOneWidget);
    expect(find.textContaining('mobile pair', findRichText: true), findsNothing);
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

  testWidgets('the form is the address and the name, no pairing code', (tester) async {
    await _pumpConnect(tester);
    await tester.tap(find.byKey(const Key('connect-with-code')));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.byKey(const Key('connect-address')), findsOneWidget);
    expect(find.byKey(const Key('connect-name')), findsOneWidget);
  });

  testWidgets('the address alone pairs, at once: home is the sysop', (tester) async {
    final asked = <Uri>[];
    final store = await _pumpConnect(tester, asked: asked);
    await _fill(tester, address: _behindAccess);
    expect(asked, [Uri.parse('https://devbox.example.com/m/v1')], reason: 'one pairing, nothing asked after it');
    expect(find.byKey(const Key('head-title')), findsOneWidget);
    expect(jsonDecode(store.value!), containsPair('current', 'bx_0a1b2c3d4e5f'));
  });

  testWidgets('a box that still wants a code is one to update, and typing again clears it', (tester) async {
    await _pumpConnect(tester);
    await _fill(tester, address: _oldBox);
    expect(find.text('This box still asks for a pairing code. Update it, then pair again.'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2), reason: 'no code field appears');
    await tester.enterText(find.byKey(const Key('connect-address')), _behindAccess);
    await tester.pump();
    expect(find.byKey(const Key('connect-failure')), findsNothing);
  });

  testWidgets('a box at its cap says so in its words, and how to make room', (tester) async {
    await _pumpConnect(tester);
    await _fill(tester, address: _fullBox);
    final line = tester.widget<Text>(find.byKey(const Key('connect-failure'))).data!;
    expect(line, contains('swarmbox mobile revoke'));
    expect(line, contains(_fullWords));
  });

  testWidgets('a tunnel whose box is down is unreachable, not "not a box"', (tester) async {
    await _pumpConnect(tester);
    await _fill(tester, address: _downBox);
    expect(
      find.text('Nothing answered at that address. Is the box on, and this phone on its network?'),
      findsOneWidget,
    );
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

  testWidgets('a box that unpaired the phone can be forgotten from Connect', (tester) async {
    final store = await _pumpConnect(tester, store: _withRevoked());
    await tester.tap(find.byKey(const Key('forget-bx_99')));
    await tester.pumpAndSettle();
    expect(find.text('build-server'), findsNothing);
    expect(jsonDecode(store.value!), {'current': null, 'boxes': <Object?>[]});
  });

  testWidgets('the device\'s name takes no control character and 64 at most, with a counter', (tester) async {
    await _pumpConnect(tester);
    await tester.tap(find.byKey(const Key('connect-with-code')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('connect-name')), 'Fer\u0007 ${'x' * 100}');
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.descendant(of: find.byKey(const Key('connect-name')), matching: find.byType(TextField)),
    );
    expect(field.controller!.text, 'Fer ${'x' * 60}');
    expect(find.text('64/64'), findsOneWidget);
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
    await _fill(tester, address: _oldBox);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/connect_form.mocha.png'));
  });

  testWidgets('at 200 % text, nothing overflows', (tester) async {
    await pumpApp(tester, textScale: 2, overrides: [pairingStoreProvider.overrideWithValue(_withRevoked())]);
    await tester.tap(find.byKey(const Key('connect-with-code')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
