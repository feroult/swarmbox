import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/known_boxes.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_client/swarmbox_client.dart' show DeviceKey;
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

Future<DemoLink> _open(
  WidgetTester tester,
  String path, {
  SbFlavor flavor = SbFlavor.mocha,
  double textScale = 1,
}) async {
  final link = await pumpDemoApp(tester, flavor: flavor, textScale: textScale);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);
  await tester.pumpAndSettle();
  return link;
}

/// The demo box as if it were paired: its link says it is a box, so Settings can forget it.
class _PairedDemo extends DemoLink {
  _PairedDemo() : super(box: FakeBox.design(clock: () => designMoment));

  @override
  LinkKind get kind => LinkKind.box;
}

MemoryPairingStore _paired() => MemoryPairingStore(
  jsonEncode({
    'current': 'bx_1',
    'boxes': [
      KnownBox(
        base: Uri.parse('https://devbox.example.com/m/v1'),
        boxId: 'bx_1',
        deviceId: 'd_00000001',
        privateHex: DeviceKey.generate().privateHex,
        name: 'devbox',
        pairedAt: DateTime.utc(2026, 11, 2),
        deviceName: 'iOS phone',
      ).toJson(),
    ],
  }),
);

void main() {
  group('10 · Settings', () {
    testWidgets('the box, the theme, the sysop\'s autonomy and what it means, the versions', (tester) async {
      await _open(tester, Routes.settings);
      expect(find.descendant(of: find.byKey(const Key('to-hub')), matching: find.text('devbox')), findsOneWidget);
      expect(find.text('Confirm risky'), findsOneWidget);
      expect(find.text('Low risk runs after a few seconds; medium and high risk ask you.'), findsOneWidget);
      final scrollable = find.byType(Scrollable).first;
      final nothing = find.text('The demo box lives in the app: there is nothing to forget.');
      await tester.scrollUntilVisible(nothing, 200, scrollable: scrollable);
      expect(nothing, findsOneWidget);
      expect(find.byKey(const Key('forget')), findsNothing);
      await tester.scrollUntilVisible(find.text('0.1.0'), 200, scrollable: scrollable);
      expect(find.text('0.1.0'), findsOneWidget);
    });

    testWidgets('the mode is a choice: Light, then Dark again', (tester) async {
      await _open(tester, Routes.settings);
      expect(Theme.of(tester.element(find.byKey(const Key('settings')))).brightness, Brightness.dark);
      await tester.tap(find.byKey(const Key('segment-Light')));
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.byKey(const Key('settings')))).brightness, Brightness.light);
      await tester.tap(find.byKey(const Key('segment-Dark')));
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.byKey(const Key('settings')))).brightness, Brightness.dark);
    });

    testWidgets('the box\'s row opens its hub, from which Back goes home', (tester) async {
      await _open(tester, Routes.settings);
      await tester.tap(find.byKey(const Key('to-hub')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('box-hub')), findsOneWidget);
      await tester.tap(find.byKey(const Key('back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('head-title')), findsOneWidget);
    });

    testWidgets('Settings holds only the app\'s rows: the box\'s are in its hub', (tester) async {
      await _open(tester, Routes.settings);
      final position = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      const boxRows = ['to-connection', 'hub-connection', 'hub-usage', 'hub-previews', 'box-settings', 'box-facts'];
      while (true) {
        for (final key in boxRows) {
          expect(find.byKey(Key(key)), findsNothing);
        }
        if (position.pixels >= position.maxScrollExtent) break;
        position.jumpTo((position.pixels + 300).clamp(0, position.maxScrollExtent));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('Forget this box asks first; Cancel keeps it, Forget returns to Connect with the box gone', (
      tester,
    ) async {
      final store = _paired();
      await pumpApp(
        tester,
        overrides: [
          pairingStoreProvider.overrideWithValue(store),
          boxLinkProvider.overrideWith((ref) {
            if (ref.watch(knownBoxesProvider.select((k) => k.value?.current)) == null) return null;
            final link = _PairedDemo();
            ref.onDispose(link.close);
            return link;
          }),
        ],
      );
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.settings);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('forget')), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('iOS phone'), findsOneWidget, reason: 'the name this device gave itself');
      await tester.ensureVisible(find.byKey(const Key('forget')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('forget')));
      await tester.pumpAndSettle();
      expect(find.text('Forget devbox?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('forget-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings')), findsOneWidget);
      expect((jsonDecode(store.value!) as Map<String, Object?>)['current'], 'bx_1');
      await tester.tap(find.byKey(const Key('forget')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('forget-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connect-with-code')), findsOneWidget);
      expect(find.byKey(const Key('back')), findsNothing, reason: 'home is Connect');
      expect((jsonDecode(store.value!) as Map<String, Object?>)['boxes'], isEmpty);
    });

    testWidgets('at 200 % text nothing overflows', (tester) async {
      await _open(tester, Routes.settings, textScale: 2);
      await tester.drag(find.byKey(const Key('settings')), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    for (final flavor in SbFlavor.values) {
      testWidgets('screen 10 in ${flavor.label}', (tester) async {
        await _open(tester, Routes.settings, flavor: flavor);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/settings.${flavor.name}.png'));
      });
    }
  });
}
