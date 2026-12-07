import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../support/app_harness.dart';

/// A schedule's runs in the sysop's conversation (G19): the sysop's runs, never your words.
const _prompt = 'Check the shop-api build and tell me only if it broke';

/// The design's box with five quiet runs of a build watch, ten minutes apart, then one that found something; the
/// runs' goals, oldest first.
Future<List<Goal>> _openChatWithRuns(WidgetTester tester) async {
  final box = FakeBox.design(clock: () => designMoment);
  final first = designMoment.subtract(const Duration(minutes: 63));
  final runs = [
    for (var run = 1; run <= 6; run++)
      box.addTimerRun(
        automationId: 'a2',
        name: 'shop-api build watch',
        run: run,
        prompt: _prompt,
        at: first.add(Duration(minutes: 10 * (run - 1))),
        quiet: run < 6,
        reply: run < 6 ? 'Still green: 142 of 142.' : 'The build broke: 3 tests fail in auth/retry_test.py.',
      ),
  ];
  await pumpDemoApp(tester, link: DemoLink(box: box));
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.sysopChat);
  await tester.pumpAndSettle();
  // Reading starts at the design's own goal, below the runs: scroll up to the oldest.
  await tester.drag(find.byKey(const Key('conversation')), const Offset(0, 300));
  await tester.pumpAndSettle();
  return runs;
}

/// The conversation's run lines: a lone run's, and the head of folded quiet runs.
Finder _runLines() => find.byWidgetPredicate((w) {
  final key = w.key;
  return key is ValueKey<String> && (key.value.startsWith('run-line-') || key.value.startsWith('quiet-runs-head-'));
});

void main() {
  testWidgets('five quiet runs and one with news are two dim lines and one sysop reply, and no bubble of yours', (
    tester,
  ) async {
    final runs = await _openChatWithRuns(tester);
    expect(_runLines(), findsNWidgets(2));
    expect(find.byKey(Key('quiet-runs-head-${runs.first.goalId}')), findsOneWidget);
    expect(find.textContaining('5 runs, nothing new · last 09:20'), findsOneWidget);
    expect(find.text('shop-api build watch · run 6 · 09:30'), findsOneWidget);
    expect(find.byKey(Key('reply-${runs.last.goalId}')), findsOneWidget);
    expect(find.textContaining('Still green'), findsNothing, reason: 'a quiet run says nothing in the conversation');
    for (final run in runs) {
      expect(find.byKey(Key('turn-${run.goalId}')), findsNothing, reason: 'a run is not your words');
    }
    expect(find.textContaining(_prompt), findsNothing);
  });

  testWidgets('a tap on a run\'s line shows what it was asked, without the box\'s frame, in a sheet', (tester) async {
    final runs = await _openChatWithRuns(tester);
    await tester.tap(find.byKey(Key('run-line-${runs.last.goalId}')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('run-sheet'));
    expect(find.descendant(of: sheet, matching: find.text(_prompt)), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.textContaining('[automation')), findsNothing);
  });

  testWidgets(
    'a tap on folded quiet runs unfolds their five lines above it, still under the finger; a tap again folds',
    (tester) async {
      final runs = await _openChatWithRuns(tester);
      final head = find.byKey(Key('quiet-runs-head-${runs.first.goalId}'));
      final at = tester.getTopLeft(head);
      await tester.tap(head);
      await tester.pumpAndSettle();
      expect(_runLines(), findsNWidgets(7));
      expect(find.text('shop-api build watch · run 1 · 08:40 · nothing new'), findsOneWidget);
      expect(tester.getTopLeft(head), at, reason: 'the line tapped does not move');
      await tester.tap(head);
      await tester.pumpAndSettle();
      expect(_runLines(), findsNWidgets(2));
    },
  );
}
