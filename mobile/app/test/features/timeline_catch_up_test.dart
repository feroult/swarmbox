import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';

/// The gold prototype's timeline on an agent's screen, the Sysop card's time, and the catch-up of the Sysop's chat.
void _go(WidgetTester tester, String path) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);

void main() {
  testWidgets('the timeline: each summary seen stays, the newest bright, with a badge of why and its time', (
    tester,
  ) async {
    final link = await pumpDemoApp(tester);
    final box = link.box;
    final first = box.agent('t1').summary!;
    box.setSummary(
      't1',
      AgentSummary(
        text: 'Ran the retry tests: all 142 pass.',
        attention: SummaryAttention.review,
        at: designMoment,
        trigger: SummaryTrigger.done,
        state: AgentState.done,
        prompt: first.prompt + 1,
      ),
    );
    await tester.pumpAndSettle();
    _go(tester, Routes.lens('t1'));
    await tester.pumpAndSettle();
    expect(find.text(first.text), findsOneWidget, reason: 'the earlier summary, kept by the app');
    expect(find.text('Ran the retry tests: all 142 pass.'), findsOneWidget);
    Finder inTimeline(String word) =>
        find.descendant(of: find.byKey(const Key('lens-summary')), matching: find.text(word));
    expect(inTimeline('Done'), findsOneWidget);
    expect(inTimeline('Turn ended'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(first.text)).dy,
      lessThan(tester.getTopLeft(find.text('Ran the retry tests: all 142 pass.')).dy),
      reason: 'oldest first',
    );
    expect(inTimeline('Sysop'), findsWidgets, reason: 'what the sysop did in the tab, in the same timeline');
  });

  testWidgets('the Sysop card says how long ago the sysop last spoke', (tester) async {
    await pumpDemoApp(tester);
    expect(find.byKey(const Key('sysop-card-age')), findsOneWidget);
  });

  testWidgets('the Sysop chat: "While you were away" and a catch-up of the new summaries, then they are seen', (
    tester,
  ) async {
    await pumpDemoApp(tester);
    expect(find.byKey(const Key('unread-badge')), findsOneWidget);
    await tester.tap(find.byKey(const Key('sysop-pinned-card')));
    await tester.pumpAndSettle();
    expect(find.text('WHILE YOU WERE AWAY'), findsOneWidget);
    expect(find.byKey(const Key('catch-up')), findsOneWidget);
    expect(find.textContaining('updates since'), findsOneWidget);
    // An agent's pill opens it.
    await tester.tap(find.descendant(of: find.byKey(const Key('catch-up')), matching: find.byType(InkWell)).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lens-title')), findsOneWidget);
    _go(tester, Routes.sysop);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('unread-badge')), findsNothing, reason: 'the catch-up was read');
  });

  testWidgets('a summary from yesterday sits under YESTERDAY, today\'s under TODAY', (tester) async {
    final box = FakeBox.design(clock: () => designMoment);
    final first = box.agent('t1').summary!;
    box.setSummary('t1', first.copyWith(at: designMoment.subtract(const Duration(days: 1))));
    final link = await pumpDemoApp(tester, link: DemoLink(box: box));
    link.box.setSummary('t1', first.copyWith(text: 'Back at it today.', at: designMoment, prompt: first.prompt + 1));
    await tester.pumpAndSettle();
    _go(tester, Routes.lens('t1'));
    await tester.pumpAndSettle();
    expect(find.text('YESTERDAY'), findsOneWidget);
    expect(find.text('TODAY'), findsOneWidget);
    expect(tester.getTopLeft(find.text('YESTERDAY')).dy, lessThan(tester.getTopLeft(find.text('TODAY')).dy));
  });

  testWidgets('the sysop\'s reply is prose: **bold**, `code` and lists, never raw marks', (tester) async {
    final link = await pumpDemoApp(tester);
    final goal = link.box.sendGoal('What can you do?');
    link.box.endGoal(goal.goalId, GoalState.done, reply: 'I can:\n- **Shell:** run `ls`\n- **Git:** merge');
    await tester.pumpAndSettle();
    _go(tester, Routes.sysopChat);
    await tester.pumpAndSettle();
    final reply = find.byKey(Key('reply-${goal.goalId}'));
    expect(reply, findsOneWidget);
    expect(find.descendant(of: reply, matching: find.textContaining('**', findRichText: true)), findsNothing);
    expect(find.descendant(of: reply, matching: find.text('•')), findsNWidgets(2));
    expect(
      find.descendant(of: reply, matching: find.textContaining('Shell: run ls', findRichText: true)),
      findsOneWidget,
    );
  });
}
