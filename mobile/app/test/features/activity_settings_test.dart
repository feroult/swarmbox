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
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show Pending, SysopState;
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
  group('09 · Activity', () {
    testWidgets('needs you: the held action (with Allow and Cancel), the blocked agent; today: the goal; the sysop', (
      tester,
    ) async {
      await _open(tester, Routes.activity);
      expect(find.text('NEEDS YOU'), findsOneWidget);
      expect(find.text('Allow in shop-api?'), findsOneWidget);
      expect(find.byKey(const Key('decision-secondary')), findsOneWidget);
      expect(find.text('Backoff Cap is blocked'), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);
      expect(find.text('Fix the failing auth test and get the build green'), findsOneWidget);
      expect(find.text('voice · Auth Retry Fix · waits for you'), findsOneWidget);
      expect(find.text('THE SYSOP'), findsOneWidget);
      expect(find.text('Autonomy: Confirm risky'), findsOneWidget);
    });

    testWidgets('an agent that needs you opens its Lens', (tester) async {
      await _open(tester, Routes.activity);
      await tester.tap(find.byKey(const Key('need-t2')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('lens-title')), findsOneWidget);
      expect(find.text('Backoff Cap'), findsOneWidget);
    });

    testWidgets('Cancel there decides it, as on home', (tester) async {
      await _open(tester, Routes.activity);
      await tester.tap(find.byKey(const Key('decision-secondary')));
      await tester.pumpAndSettle();
      expect(find.text('Allow in shop-api?'), findsNothing);
    });

    testWidgets('quiet: nothing needs you, nothing asked today, it says so plainly; the bell has no count', (
      tester,
    ) async {
      final design = FakeBox.design(clock: () => designMoment);
      final quiet = FakeBox(
        snapshot: design.snapshot.copyWith(
          agents: [],
          pending: const Pending(),
          sysop: design.snapshot.sysop!.copyWith(goals: [], state: SysopState.idle, sentence: 'idle'),
        ),
        meta: design.meta,
        clock: () => designMoment,
      );
      await pumpDemoApp(tester, link: DemoLink(box: quiet));
      expect(find.byKey(const Key('needs-you')), findsNothing);
      expect(find.text('Inbox'), findsOneWidget);
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.activity);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('activity-empty')), findsOneWidget);
      expect(find.text('Nothing needs you, and nothing was asked of the sysop today.'), findsOneWidget);
      expect(find.text('THE SYSOP'), findsOneWidget, reason: 'the sysop is still there');
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/activity_empty.mocha.png'));
    });

    testWidgets('at 200 % text nothing overflows', (tester) async {
      await _open(tester, Routes.activity, textScale: 2);
      expect(tester.takeException(), isNull);
    });

    for (final flavor in SbFlavor.values) {
      testWidgets('screen 09 in ${flavor.label}', (tester) async {
        await _open(tester, Routes.activity, flavor: flavor);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/activity.${flavor.name}.png'));
      });
    }
  });

  group('10 · Settings', () {
    testWidgets('the box, the theme, the sysop\'s autonomy and what it means, the versions', (tester) async {
      await _open(tester, Routes.settings);
      expect(find.text('THIS BOX'), findsOneWidget);
      expect(find.text('devbox'), findsOneWidget);
      expect(find.text('Confirm risky'), findsOneWidget);
      expect(find.text('Low risk runs after a few seconds; medium and high risk ask you.'), findsOneWidget);
      expect(find.text('The demo box lives in the app: there is nothing to forget.'), findsOneWidget);
      expect(find.byKey(const Key('forget')), findsNothing);
      await tester.scrollUntilVisible(find.text('0.1.0'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('0.1.0'), findsOneWidget);
    });

    testWidgets('the theme is a choice of two: Latte, then Mocha again', (tester) async {
      await _open(tester, Routes.settings);
      expect(Theme.of(tester.element(find.byKey(const Key('settings')))).brightness, Brightness.dark);
      await tester.tap(find.byKey(const Key('segment-Latte')));
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.byKey(const Key('settings')))).brightness, Brightness.light);
      await tester.tap(find.byKey(const Key('segment-Mocha')));
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.byKey(const Key('settings')))).brightness, Brightness.dark);
    });

    testWidgets('Connection opens the diagnostics', (tester) async {
      await _open(tester, Routes.settings);
      await tester.tap(find.byKey(const Key('to-connection')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connection-state')), findsOneWidget);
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
      expect(find.text('iOS phone'), findsOneWidget, reason: 'the name this device gave itself');
      await tester.scrollUntilVisible(find.byKey(const Key('forget')), 200, scrollable: find.byType(Scrollable).first);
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
