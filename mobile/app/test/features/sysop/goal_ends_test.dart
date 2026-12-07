import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../support/app_harness.dart';

/// How a turn ended, in the sysop's conversation (G38): its foot says queued, failed (why, in your language) or stopped.
const _lostSentence = 'lost: the sysop restarted while this goal was in flight (goals in flight are not kept)';

/// The design's box with a goal lost to a restart, one stopped and one queued; the conversation open, in [locale].
Future<(FakeBox, Goal, Goal, Goal)> _openChat(WidgetTester tester, {Locale? locale}) async {
  final box = FakeBox.design(clock: () => designMoment);
  final lost = box.addGoalIn(
    'Rebase shop-api on main and run its tests',
    GoalState.failed,
    at: designMoment.subtract(const Duration(minutes: 3)),
    reply: _lostSentence,
    errorCode: GoalErrorCode.lost,
  );
  final stopped = box.addGoalIn(
    'Summarise what changed in auth today',
    GoalState.stopped,
    at: designMoment.subtract(const Duration(minutes: 2)),
  );
  final queued = box.addGoalIn('Then open a PR for the auth fix', GoalState.queued, at: designMoment);
  await pumpDemoApp(
    tester,
    link: DemoLink(box: box),
    locale: locale,
  );
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.sysopChat);
  await tester.pumpAndSettle();
  return (box, lost, stopped, queued);
}

/// The foot of [g]'s turn, scrolled into view (an older turn is built only once it is near).
Future<String> _foot(WidgetTester tester, Goal g) async {
  final foot = find.byKey(Key('foot-${g.goalId}'));
  await tester.dragUntilVisible(foot, find.byKey(const Key('conversation')), const Offset(0, 200));
  return tester.widget<Text>(foot).data!;
}

void main() {
  testWidgets('a queued, a failed and a stopped goal each say how they ended; a code is said in Portuguese', (
    tester,
  ) async {
    final (_, lost, stopped, queued) = await _openChat(tester, locale: const Locale('pt'));
    expect(await _foot(tester, queued), 'Na fila · depois da execução atual');
    expect(await _foot(tester, lost), 'Falhou · o sysop reiniciou');
    expect(await _foot(tester, stopped), 'Parado por você');
    expect(find.textContaining('lost:'), findsNothing, reason: "the box's English sentence is not shown");
  });

  testWidgets('a tap on a failed goal of yours opens why in a sheet, and Send again sends the same words', (
    tester,
  ) async {
    final (box, lost, _, _) = await _openChat(tester);
    await _foot(tester, lost);
    await tester.tap(find.byKey(Key('foot-tap-${lost.goalId}')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('failed-goal-sheet'));
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('The sysop restarted while this goal was running, so it was lost.'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('failed-goal-send-again')));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    final sent = box.snapshot.sysop!.goals.last;
    expect((sent.text, sent.state), (lost.text, GoalState.queued));
    expect(sent.goalId, isNot(lost.goalId));
    expect(find.text('Sent again'), findsOneWidget);
  });

  testWidgets('every failure reads in your words: did not finish, out of quota until, and quota back once it works', (
    tester,
  ) async {
    final box = FakeBox.design(clock: () => designMoment);
    final at = designMoment.subtract(const Duration(minutes: 20));
    final incomplete = box.addGoalIn(
      'Create a schedule that watches the deploy',
      GoalState.failed,
      at: at,
      reply: "I'll create the schedule now.",
      errorCode: GoalErrorCode.incomplete,
    );
    final quota = box.addGoalIn(
      'How is it going?',
      GoalState.failed,
      at: at.add(const Duration(minutes: 2)),
      reply: 'the brain exited with status 1: usage limit reached',
      errorCode: GoalErrorCode.brainQuota,
      errorUntil: DateTime.utc(2026, 12, 7, 14),
    );
    await pumpDemoApp(tester, link: DemoLink(box: box));
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.sysopChat);
    await tester.pumpAndSettle();
    expect(await _foot(tester, incomplete), "Didn't finish");
    expect(find.text("I'll create the schedule now."), findsOneWidget, reason: 'its last words stay');
    expect(await _foot(tester, quota), 'Failed · out of quota until 14:00');
    expect(find.textContaining('usage limit'), findsNothing);

    box.addGoalIn('And now?', GoalState.done, at: at.add(const Duration(minutes: 5)), reply: 'All good.');
    await tester.pumpAndSettle();
    expect(await _foot(tester, quota), 'Failed · out of quota · quota back 09:29');
  });
}
