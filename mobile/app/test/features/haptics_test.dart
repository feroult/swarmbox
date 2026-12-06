import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/feedback/haptics.dart';
import 'package:swarmbox/core/storage/local_cache.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';
import '../support/links.dart';

Future<(TestLink, RecordingHaptics)> _pump(
  WidgetTester tester, {
  RecordingHaptics? haptics,
  LocalCacheStore? cache,
  TestLink? link,
}) async {
  final felt = haptics ?? RecordingHaptics();
  final test = link ?? TestLink();
  await pumpDemoApp(tester, link: test, cache: cache, overrides: [hapticEngineProvider.overrideWithValue(felt)]);
  return (test, felt);
}

void _go(WidgetTester tester, String path) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);

/// Pulls [list] down past the indicator's trigger and lets the refresh finish.
Future<void> _pull(WidgetTester tester, Key list) async {
  await tester.fling(find.byKey(list), const Offset(0, 400), 1000);
  await tester.pumpAndSettle();
}

void main() {
  group('the switch', () {
    testWidgets('off in Settings: nothing is felt, and it is kept on this device', (tester) async {
      final cache = MemoryLocalCacheStore();
      final (_, felt) = await _pump(tester, cache: cache);
      _go(tester, Routes.settings);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('haptics-switch')), 200);
      await tester.ensureVisible(find.byKey(const Key('haptics-switch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('haptics-switch')));
      await tester.pumpAndSettle();
      expect(cache.data[hapticsChoiceKey], 'off');
      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      container.read(hapticsProvider).heavy();
      expect(felt.played, isEmpty);
    });

    testWidgets('a device without haptics (the web): the switch is off and disabled, nothing is felt', (tester) async {
      final (_, felt) = await _pump(tester, haptics: RecordingHaptics(available: false));
      _go(tester, Routes.settings);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const Key('haptics-switch')), 200);
      expect(find.text('This device has no haptics.'), findsOneWidget);
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(hapticsProvider).heavy();
      expect(felt.played, isEmpty);
    });
  });

  group('pull to refresh', () {
    testWidgets('home: the link is asked to try again now, with a haptic', (tester) async {
      final (link, felt) = await _pump(tester);
      await _pull(tester, const Key('home-list'));
      expect(link.wakes, 1);
      expect(felt.played, [SbHaptic.medium]);
    });

    testWidgets('the Lens: a summary is asked for, and the Lens says so', (tester) async {
      final (link, _) = await _pump(tester);
      _go(tester, Routes.lens('t3'));
      await tester.pumpAndSettle();
      await _pull(tester, const Key('lens-body'));
      expect(link.box.agent('t3').summary!.trigger, SummaryTrigger.asked);
      expect(find.byKey(const Key('lens-summary-asked')), findsOneWidget);
    });
  });

  group('commitments', () {
    testWidgets('Deny is a light tap', (tester) async {
      final (_, felt) = await _pump(tester);
      await tester.tap(find.byKey(const Key('sysop-pinned-card')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('decision-secondary')));
      await tester.tap(find.byKey(const Key('decision-secondary')));
      await tester.pumpAndSettle();
      expect(felt.played, [SbHaptic.light]);
    });

    testWidgets('an approval arriving while the app is in front is felt; the ones already there are not', (
      tester,
    ) async {
      final (link, felt) = await _pump(tester);
      expect(felt.played, isEmpty, reason: 'the design box\'s approval was there from the start');
      link.box.hold(
        const Approval(
          approvalId: 'ap_new',
          goalId: 'g_new',
          mode: ApprovalMode.approval,
          risk: Risk.medium,
          action: 'shell',
          text: 'npm publish',
          state: ApprovalState.pending,
        ),
      );
      await tester.pumpAndSettle();
      expect(felt.played, [SbHaptic.notify]);
    });
  });
}
