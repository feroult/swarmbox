import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

/// The demo app, on an agent's Lens.
Future<void> _openLens(WidgetTester tester, String agentId, {SbFlavor flavor = SbFlavor.mocha}) async {
  await pumpDemoApp(tester, flavor: flavor);
  final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  container.read(routerProvider).go(Routes.lens(agentId));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a working agent: its state large, how far and for how long, its message', (tester) async {
    await _openLens(tester, 't1');
    expect(find.text('Auth Retry Fix  claude · tab 1', findRichText: true), findsOneWidget);
    expect(find.text('Working  83% · 5m 52s', findRichText: true), findsOneWidget);
    expect(find.text('pytest -q · 118 of 142'), findsOneWidget);
  });

  testWidgets('its facts: the branch into its base, the folder, the sysop\'s context', (tester) async {
    await _openLens(tester, 't1');
    expect(
      find.descendant(of: find.byKey(const Key('lens-branch')), matching: find.text('auth-retry → main')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const Key('lens-cwd')), matching: find.text('~/shop-api/.worktrees/auth-retry')),
      findsOneWidget,
    );
    expect(find.descendant(of: find.byKey(const Key('lens-context')), matching: find.text('context')), findsOneWidget);
  });

  testWidgets('what the sysop did in this tab, and how much today', (tester) async {
    await _openLens(tester, 't1');
    expect(find.text('read Auth Retry Fix · 1 failing test'), findsOneWidget);
    expect(find.text('run Auth Retry Fix · fix tests/test_auth…'), findsOneWidget);
    expect(find.text('run shop-api · waiting for you'), findsNothing, reason: 'that one was in another tab');
    await tester.scrollUntilVisible(find.text('2 sysop actions'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('2 sysop actions'), findsOneWidget);
  });

  testWidgets('a blocked agent says so, in amber, with what it waits on', (tester) async {
    await _openLens(tester, 't2');
    expect(find.text('Blocked  3m 39s', findRichText: true), findsOneWidget);
    expect(find.text('Bash(rm -rf dist)'), findsOneWidget);
  });

  testWidgets('when its tab closes, the Lens says so', (tester) async {
    final link = await pumpDemoApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    container.read(routerProvider).go(Routes.lens('t4'));
    await tester.pumpAndSettle();
    link.box.closeTab('t4');
    await tester.pumpAndSettle();
    expect(find.text('This tab is closed.'), findsOneWidget);
  });

  testWidgets('at 200 % text nothing overflows', (tester) async {
    await pumpDemoApp(tester, textScale: 2);
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    container.read(routerProvider).go(Routes.lens('t1'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  for (final flavor in SbFlavor.values) {
    for (final id in ['t1', 't2']) {
      testWidgets('the Lens of $id in ${flavor.label}', (tester) async {
        await _openLens(tester, id, flavor: flavor);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/lens_$id.${flavor.name}.png'));
      });
    }
  }
}
