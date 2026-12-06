import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/features/connection/application/connection_provider.dart';
import 'package:swarmbox/features/connection/presentation/connection_screen.dart';

import '../support/app_harness.dart';

/// M67: a loading screen says when it is slow (after 8 s, with the way to Connection) and offers Retry (after 30 s);
/// its skeleton shimmers, still under reduced motion; a screen reader hears one label. Home, the paired boxes never
/// read, on the test's fake clock.
void main() {
  final slot = find.byKey(const Key('loading-slot'));
  final slow = find.byKey(const Key('loading-slow'));
  final details = find.byKey(const Key('loading-details'));
  final retry = find.byKey(const Key('loading-retry'));

  Future<void> pumpLoading(WidgetTester tester, {void Function()? onRetry}) => pumpApp(
    tester,
    overrides: [
      boxLinkSettledProvider.overrideWithValue(false),
      if (onRetry != null) pairedBoxesRetryProvider.overrideWithValue(onRetry),
    ],
  );

  Future<void> wait(WidgetTester tester, int seconds) async {
    await tester.pump(Duration(seconds: seconds));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('quiet at first; slow after 8 s, with Connection details; Retry only after 30 s', (tester) async {
    await pumpLoading(tester);
    expect(slot, findsOneWidget);
    expect(slow, findsNothing);
    await wait(tester, 8);
    expect(slow, findsOneWidget);
    expect(details, findsOneWidget);
    expect(retry, findsNothing);
    await wait(tester, 22);
    expect(retry, findsOneWidget);
  });

  testWidgets('Connection details opens Connection, which waits too, without a link to itself', (tester) async {
    await pumpLoading(tester);
    await wait(tester, 8);
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(find.byType(ConnectionScreen), findsOneWidget);
    expect(find.descendant(of: find.byType(ConnectionScreen), matching: slot), findsOneWidget);
    await wait(tester, 8);
    expect(find.descendant(of: find.byType(ConnectionScreen), matching: slow), findsOneWidget);
    expect(find.descendant(of: find.byType(ConnectionScreen), matching: details), findsNothing);
  });

  testWidgets('Retry reads the paired boxes again and counts its wait afresh', (tester) async {
    var retries = 0;
    await pumpLoading(tester, onRetry: () => retries++);
    await wait(tester, 30);
    await tester.tap(retry);
    await tester.pump();
    expect(retries, 1);
    expect(slow, findsNothing);
    await wait(tester, 8);
    expect(slow, findsOneWidget);
    expect(retry, findsNothing);
  });

  testWidgets('a screen reader hears one label for the skeleton, not its blocks', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpLoading(tester);
    final node = tester.getSemantics(slot);
    expect(node.label, isNotEmpty);
    expect(node.childrenCount, 0);
    semantics.dispose();
  });

  testWidgets('it shimmers with motion and stands still under reduced motion', (tester) async {
    await pumpLoading(tester); // the harness asks for reduced motion
    expect(find.descendant(of: slot, matching: find.byType(ShaderMask)), findsNothing);
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    await tester.pump();
    expect(find.descendant(of: slot, matching: find.byType(ShaderMask)), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
  });
}
