import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../../support/app_harness.dart';

/// A schedule's runs in the sysop's conversation (G19): the sysop's runs, never your words.
const _prompt = 'Check the shop-api build and tell me only if it broke';

/// The design's box with five quiet runs of a build watch, ten minutes apart, then one that found something; the
/// runs' goals, oldest first. [box], when given, to add more later.
Future<List<Goal>> _openChatWithRuns(WidgetTester tester, {FakeBox? box}) async {
  box ??= FakeBox.design(clock: () => designMoment);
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

/// The head of the folded quiet runs of the build watch, keyed by its automation and first run.
final _head = find.byKey(const Key('quiet-runs-head-fold-a2-1'));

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
    expect(_head, findsOneWidget);
    expect(find.textContaining('5 runs, nothing new · last 09:20'), findsOneWidget);
    expect(find.text('shop-api build watch · run 6 · 09:30'), findsOneWidget);
    expect(find.byKey(Key('reply-${runs.last.goalId}')), findsOneWidget);
    expect(find.textContaining('Still green'), findsNothing, reason: 'a quiet run says nothing in the conversation');
    for (final run in runs) {
      expect(find.byKey(Key('turn-${run.goalId}')), findsNothing, reason: 'a run is not your words');
    }
    expect(find.textContaining(_prompt), findsNothing);
    final line = tester.widget<Text>(find.text('shop-api build watch · run 6 · 09:30'));
    expect(
      line.style!.fontFamily,
      isNot(SbTheme.mono().fontFamily),
      reason: 'a run line is not one of the sysop\'s steps',
    );
  });

  testWidgets('a tap on a run\'s line shows what it was asked, without the box\'s frame, in a sheet', (tester) async {
    final runs = await _openChatWithRuns(tester);
    await tester.tap(find.byKey(Key('run-line-${runs.last.goalId}')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('run-sheet'));
    expect(find.descendant(of: sheet, matching: find.text(_prompt)), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.textContaining('[automation')), findsNothing);
  });

  testWidgets('a tap on folded quiet runs unfolds their five lines under it, in place; a tap again folds', (
    tester,
  ) async {
    await _openChatWithRuns(tester);
    final at = tester.getTopLeft(_head);
    await tester.tap(_head);
    await tester.pumpAndSettle();
    expect(_runLines(), findsNWidgets(7));
    final first = find.text('run 1 · 08:40 · nothing new');
    expect(tester.getTopLeft(_head), at, reason: 'the line tapped does not move');
    expect(tester.getTopLeft(first).dy, greaterThan(at.dy), reason: 'the runs unfold under it');
    expect(
      tester.getBottomLeft(first).dy,
      lessThanOrEqualTo(tester.getBottomLeft(find.byKey(const Key('conversation'))).dy),
    );
    await tester.tap(_head);
    await tester.pumpAndSettle();
    expect(_runLines(), findsNWidgets(2));
  });

  testWidgets('unfolded quiet runs stay open as new quiet runs arrive and their first run leaves the window', (
    tester,
  ) async {
    final box = FakeBox.design(clock: () => designMoment);
    final runs = await _openChatWithRuns(tester, box: box);
    await tester.tap(_head);
    await tester.pumpAndSettle();
    // Quiet runs among the folded ones (the run with news stays the newest), until the conversation's 15-goal window
    // has dropped the design's goal and the group's first run.
    final before = box.snapshot.sysop!.goals.length;
    for (var n = 0; n < ApplyEvent.maxGoals - before + 2; n++) {
      box.addTimerRun(
        automationId: 'a2',
        name: 'shop-api build watch',
        run: 7 + n,
        prompt: _prompt,
        at: runs[4].createdAt.add(Duration(seconds: 20 * (n + 1))),
        quiet: true,
        reply: 'Still green: 142 of 142.',
      );
      await tester.pumpAndSettle();
    }
    expect(box.snapshot.sysop!.goals.map((g) => g.goalId), isNot(contains(runs.first.goalId)));
    expect(_head, findsOneWidget, reason: 'the group keeps its key');
    expect(find.text('run 1 · 08:40 · nothing new'), findsNothing);
    expect(find.text('run 2 · 08:50 · nothing new'), findsOneWidget, reason: 'still open');
  });
}
