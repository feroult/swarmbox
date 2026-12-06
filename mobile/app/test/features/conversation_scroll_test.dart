import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/features/sysop/application/unread_provider.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';

/// Where the sysop's conversation opens: the first unread (the catch-up), else the top of the latest turn.
void _go(WidgetTester tester, String path) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);

double _top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

void main() {
  testWidgets('with unread summaries taller than the screen, it opens at "While you were away"', (tester) async {
    final box = FakeBox.design(clock: () => designMoment);
    for (var i = 0; i < 10; i++) {
      final a = box.createAgent(kind: 'claude', title: 'Agent $i');
      box.setSummary(
        a.agentId,
        AgentSummary(
          text: 'Agent $i finished a long piece of work that is worth a careful look before merging.',
          attention: SummaryAttention.review,
          at: designMoment,
          trigger: SummaryTrigger.done,
          state: AgentState.done,
          prompt: 1,
        ),
      );
    }
    await pumpDemoApp(tester, link: DemoLink(box: box));
    _go(tester, Routes.sysopChat);
    await tester.pumpAndSettle();
    final list = find.byKey(const Key('conversation'));
    final away = find.byKey(const Key('while-you-were-away'));
    expect(away, findsOneWidget);
    expect(_top(tester, away), greaterThanOrEqualTo(_top(tester, list)), reason: 'not scrolled past');
    expect(_top(tester, away), lessThan(_top(tester, list) + 60), reason: 'at the top of the view');
  });

  testWidgets(
    'with nothing unread, it opens at the top of the latest turn (the briefing below), its long reply under it',
    (tester) async {
      final link = await pumpDemoApp(tester);
      _go(tester, Routes.sysopChat);
      await tester.pumpAndSettle();
      _go(tester, Routes.sysop); // the catch-up is read, then put away
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(catchUpProvider.notifier).clear();
      final goal = link.box.sendGoal('Explain the release steps');
      link.box.endGoal(
        goal.goalId,
        GoalState.done,
        reply: [for (var i = 1; i <= 40; i++) 'Step $i of the release.'].join('\n\n'),
      );
      await tester.pumpAndSettle();
      _go(tester, Routes.sysopChat);
      await tester.pumpAndSettle();
      final list = find.byKey(const Key('conversation'));
      final turn = find.byKey(Key('turn-${goal.goalId}'));
      expect(_top(tester, turn), greaterThanOrEqualTo(_top(tester, list)));
      expect(_top(tester, turn), lessThan(_top(tester, list) + 60));
      expect(find.text('Explain the release steps'), findsOneWidget);
    },
  );
}
