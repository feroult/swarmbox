import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

void _go(WidgetTester tester, String path) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);

/// The background the screen in front is drawn on.
Color _background(WidgetTester tester) => SbColors.of(tester.element(find.byType(Scaffold).last)).background;

void _system(WidgetTester tester, Brightness brightness) {
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
}

void main() {
  testWidgets('a new install follows the phone\'s dark or light mode, live', (tester) async {
    _system(tester, Brightness.light);
    await pumpDemoApp(tester, flavor: null);
    expect(_background(tester), lattePalette.bg);
    _system(tester, Brightness.dark);
    await tester.pumpAndSettle();
    expect(_background(tester), mochaPalette.bg);
  });

  testWidgets('a flavour chosen in Appearance applies at once, whatever the system says', (tester) async {
    _system(tester, Brightness.dark);
    await pumpDemoApp(tester, flavor: null);
    _go(tester, Routes.settings);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byKey(const Key('theme')), matching: find.text('Latte')));
    await tester.pumpAndSettle();
    expect(_background(tester), lattePalette.bg);
  });

  testWidgets('the terminal in Latte: Latte\'s well and its own palette for the box\'s colours', (tester) async {
    final link = TestLink()
      ..screenAs = (
        [r'$ make test', 'ok   12 passed', 'warn 1 skipped', 'FAIL test_auth', r'$ ls', 'README.md  src  tests'],
        [
          [const ScreenRun(at: 0, len: 1, fg: 2, bold: true)],
          [const ScreenRun(at: 0, len: 2, fg: 2), const ScreenRun(at: 5, len: 9, fg: 8)],
          [const ScreenRun(at: 0, len: 4, fg: 3), const ScreenRun(at: 5, len: 9, fg: 8)],
          [const ScreenRun(at: 0, len: 4, fg: 1, bold: true), const ScreenRun(at: 5, len: 9, fg: 6)],
          [const ScreenRun(at: 0, len: 1, fg: 2, bold: true)],
          [const ScreenRun(at: 11, len: 3, fg: 4), const ScreenRun(at: 16, len: 5, fg: 5)],
        ],
      );
    await pumpDemoApp(tester, link: link, flavor: SbFlavor.latte);
    _go(tester, Routes.terminal('t3'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 800));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/terminal.latte.png'));
  });
}
