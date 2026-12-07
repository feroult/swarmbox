import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../support/app_harness.dart';

/// A schedule's runs in the sysop's conversation (G19, and the Studio's sysop gold work): one row per schedule between
/// two of your messages, never your words.
const _prompt = 'Check the shop-api build and tell me only if it broke';

/// [box] with its conversation open, scrolled up to the oldest line.
Future<void> _openChat(WidgetTester tester, FakeBox box) async {
  await pumpDemoApp(tester, link: DemoLink(box: box));
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.sysopChat);
  await tester.pumpAndSettle();
  await tester.drag(find.byKey(const Key('conversation')), const Offset(0, 400));
  await tester.pumpAndSettle();
}

/// Five quiet runs of a build watch, ten minutes apart, then one that found something; oldest first.
List<Goal> _watchRuns(FakeBox box, {String? notified}) {
  final first = designMoment.subtract(const Duration(minutes: 63));
  return [
    for (var run = 1; run <= 6; run++)
      box.addTimerRun(
        automationId: 'a2',
        name: 'shop-api build watch',
        run: run,
        prompt: _prompt,
        at: first.add(Duration(minutes: 10 * (run - 1))),
        quiet: run < 6,
        reply: run < 6 ? 'Still green: 142 of 142.' : 'The build broke: 3 tests fail.',
        notified: run < 6 ? null : notified,
      ),
  ];
}

/// The conversation's lines of a schedule: rows and shared lines.
Finder _rows() => find.byWidgetPredicate((w) {
  final key = w.key;
  return key is ValueKey<String> && (key.value.startsWith('schedule-row-') || key.value == 'shared-runs');
});

void main() {
  testWidgets('six runs of one schedule are one row with what they said, and no bubble or reply of yours', (
    tester,
  ) async {
    final box = FakeBox.design(clock: () => designMoment);
    final runs = _watchRuns(box);
    await _openChat(tester, box);
    expect(_rows(), findsOneWidget);
    expect(
      find.text('shop-api build watch · runs 1–6 · The build broke: 3 tests fail. · last 09:30'),
      findsOneWidget,
      reason: 'a run with words that told you nothing stays in its row, its first line inline',
    );
    for (final run in runs) {
      expect(find.byKey(Key('turn-${run.goalId}')), findsNothing, reason: 'a run is not your words');
      expect(find.byKey(Key('reply-${run.goalId}')), findsNothing);
    }
    expect(find.textContaining(_prompt), findsNothing);
  });

  testWidgets('a run that notified you is a bell line under its row; a tap shows what it was asked, unframed', (
    tester,
  ) async {
    final box = FakeBox.design(clock: () => designMoment);
    final runs = _watchRuns(box, notified: 'The shop-api build broke.');
    await _openChat(tester, box);
    expect(find.text('shop-api build watch · runs 1–6 · nothing new · last 09:30'), findsOneWidget);
    final news = find.byKey(Key('news-${runs.last.goalId}'));
    expect(news, findsOneWidget);
    await tester.tap(news);
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('run-sheet'));
    expect(find.descendant(of: sheet, matching: find.text(_prompt)), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.textContaining('[automation')), findsNothing);
  });

  testWidgets('a row opens its runs as ranges in a sheet', (tester) async {
    final box = FakeBox.design(clock: () => designMoment);
    final runs = _watchRuns(box, notified: 'The shop-api build broke.');
    await _openChat(tester, box);
    await tester.tap(find.byKey(Key('schedule-row-a2-${runs.first.goalId}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('row-sheet')), findsOneWidget);
    expect(find.text('runs 1–5 · nothing new · last 09:20'), findsOneWidget);
    expect(find.text('run 6 · The shop-api build broke. · 09:30'), findsOneWidget);
  });

  testWidgets('quiet schedules share one line; it opens each schedule\'s row', (tester) async {
    final box = FakeBox.design(clock: () => designMoment);
    final at = designMoment.subtract(const Duration(minutes: 30));
    for (var run = 1; run <= 3; run++) {
      box.addTimerRun(automationId: 'a4', name: 'Pulse', run: run, prompt: 'p', at: at, reply: 'pulse ok');
      box.addTimerRun(automationId: 'a6', name: 'Disk', run: run, prompt: 'd', at: at, quiet: true);
    }
    await _openChat(tester, box);
    expect(_rows(), findsOneWidget);
    expect(find.text('Pulse: pulse ok · Disk: nothing new · last 09:13'), findsOneWidget);
    await tester.tap(find.byKey(const Key('shared-runs')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shared-sheet')), findsOneWidget);
    expect(find.text('Pulse · runs 1–3 · pulse ok · last 09:13'), findsOneWidget);
  });

  testWidgets('a run that goes is its row\'s state with Stop beside it, and leaves the dock alone', (tester) async {
    final box = FakeBox.design(clock: () => designMoment);
    box.addTimerRun(
      automationId: 'a4',
      name: 'Pulse',
      run: 4,
      prompt: 'p',
      at: designMoment.add(const Duration(seconds: 5)),
      state: GoalState.running,
    );
    await _openChat(tester, box);
    await tester.drag(find.byKey(const Key('conversation')), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('Pulse · run 4 · working…'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && '${w.key}'.contains('row-stop-a4')), findsOne);
  });

  testWidgets('a run that failed on its own keeps its turn and ends its row', (tester) async {
    final box = FakeBox.design(clock: () => designMoment);
    final at = designMoment.subtract(const Duration(minutes: 30));
    box.addTimerRun(automationId: 'a4', name: 'Pulse', run: 1, prompt: 'p', at: at, reply: 'pulse ok');
    final failed = box.addTimerRun(
      automationId: 'a4',
      name: 'Pulse',
      run: 2,
      prompt: 'p',
      at: at.add(const Duration(minutes: 1)),
      state: GoalState.failed,
      reply: 'Could not read the tab.',
    );
    box.addTimerRun(
      automationId: 'a4',
      name: 'Pulse',
      run: 3,
      prompt: 'p',
      at: at.add(const Duration(minutes: 2)),
      reply: 'pulse ok',
    );
    await _openChat(tester, box);
    expect(find.byKey(Key('run-${failed.goalId}')), findsOneWidget);
    expect(_rows(), findsNWidgets(2), reason: 'the runs after it start a new row');
  });
}
