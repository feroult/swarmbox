import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:swarmbox/app.dart';
import 'package:swarmbox/core/connection/known_boxes.dart';
import 'package:swarmbox/features/onboarding/application/onboarding_provider.dart';
import 'package:swarmbox/features/onboarding/domain/onboarding.dart';
import 'package:swarmbox/router/route_probe.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

/// The app without a box (home is Connect, the welcome seen), with its router at hand.
Future<GoRouter> _pumpApp(WidgetTester tester) async {
  final container = ProviderContainer(
    overrides: [
      pairingStoreProvider.overrideWithValue(MemoryPairingStore()),
      initialOnboardingProvider.overrideWithValue(OnboardingState.done),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const SwarmBoxApp()));
  return container.read(routerProvider);
}

void main() {
  const anchors = {
    Routes.settings: 'settings',
    Routes.connection: 'connection',
    '/agents/t1': 'lens',
    Routes.box: 'box-hub',
    Routes.usage: 'usage',
    Routes.previews: 'previews',
    '/hologram/7': 'not-found',
  };

  for (final MapEntry(key: path, value: id) in anchors.entries) {
    testWidgets('$path is found by its anchor, screen.$id', (tester) async {
      final semantics = tester.ensureSemantics();
      (await _pumpApp(tester)).go(path);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1)); // the push, without waiting for a spinner (Previews') to stop
      expect(find.bySemanticsIdentifier('screen.$id'), findsOneWidget);
      semantics.dispose();
    });
  }

  testWidgets('home without a box is Connect, by its anchor', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpApp(tester);
    await tester.pumpAndSettle();
    expect(find.bySemanticsIdentifier('screen.connect'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the route probe says where a push went, which the URL does not', (tester) async {
    final router = await _pumpApp(tester);
    await tester.pumpAndSettle();
    final said = <String>[];
    exposeRouteOnWeb(router, publish: said.add);
    expect(said.last, Routes.sysop);
    unawaited(router.push(Routes.settings));
    await tester.pumpAndSettle();
    expect(said.last, Routes.settings);
  });
}
