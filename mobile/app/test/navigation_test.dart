import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/app.dart';
import 'package:swarmbox/core/connection/known_boxes.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

/// The app without a box (home is Connect), with its router at hand.
Future<ProviderContainer> _pumpApp(WidgetTester tester) async {
  final container = ProviderContainer(overrides: [pairingStoreProvider.overrideWithValue(MemoryPairingStore())]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const SwarmBoxApp()));
  return container;
}

/// Home without a box: Connect, with no Back.
Finder get _home => find.byWidgetPredicate(
  (w) => w.key == const Key('connect-with-code') && find.byKey(const Key('back')).evaluate().isEmpty,
);

void main() {
  const screens = {
    Routes.sessions: 'Sessions',
    Routes.activity: 'Activity',
    Routes.settings: 'Settings',
    Routes.connect: 'Your sysop and its agents',
  };

  for (final MapEntry(key: path, value: title) in {...screens, Routes.lens('t1'): 'This tab is closed.'}.entries) {
    testWidgets('$path opens from the sysop, and Back returns to it', (tester) async {
      final container = await _pumpApp(tester);
      unawaited(container.read(routerProvider).push(path));
      await tester.pumpAndSettle();
      expect(find.textContaining(title, findRichText: true), findsWidgets);
      expect(_home, findsNothing);
      await tester.tap(find.byKey(const Key('back')));
      await tester.pumpAndSettle();
      expect(_home, findsOneWidget);
    });
  }

  testWidgets('the Lens opened from Sessions goes back to Sessions, then to the sysop', (tester) async {
    final router = (await _pumpApp(tester)).read(routerProvider);
    unawaited(router.push(Routes.sessions));
    await tester.pumpAndSettle();
    unawaited(router.push(Routes.lens('t2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sessions', findRichText: true), findsOneWidget);
    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();
    expect(_home, findsOneWidget);
  });

  testWidgets('a deep link to a Lens builds the way back to the sysop', (tester) async {
    final router = (await _pumpApp(tester)).read(routerProvider);
    router.go(Routes.lens('t3'));
    await tester.pumpAndSettle();
    expect(find.text('t3', findRichText: true), findsOneWidget);
    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();
    expect(_home, findsOneWidget);
  });

  testWidgets('a path the app does not know says so, and Back returns to the sysop', (tester) async {
    final router = (await _pumpApp(tester)).read(routerProvider);
    router.go('/hologram/7');
    await tester.pumpAndSettle();
    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('/hologram/7'), findsOneWidget);
    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();
    expect(_home, findsOneWidget);
  });
}
