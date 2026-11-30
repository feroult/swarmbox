import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart'
    show AgentState, AgentSummary, SummaryAttention, SummaryTrigger;
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

void main() {
  testWidgets('the head: SYSOP, the box, that it is the demo, that an action waits; the bell has its dot', (
    tester,
  ) async {
    await pumpDemoApp(tester);
    expect(find.text('SYSOP'), findsOneWidget);
    expect(find.text('devbox · DEMO · allow?', findRichText: true), findsOneWidget);
    expect(find.byKey(const Key('needs-you')), findsOneWidget);
  });

  testWidgets('the rail: the four agents, no shell, and how many are busy', (tester) async {
    await pumpDemoApp(tester);
    expect(find.text('AGENTS · 4 · 2 busy'), findsOneWidget);
    for (final id in ['t1', 't2', 't3', 't4']) {
      expect(find.byKey(Key('tile-$id')), findsOneWidget);
    }
    expect(find.byKey(const Key('tile-t5')), findsNothing);
    expect(find.text('working 83%'), findsOneWidget);
  });

  testWidgets('the conversation: your words, their line, the sysop\'s steps and the held action with its time', (
    tester,
  ) async {
    await pumpDemoApp(tester);
    final time = DateFormat.Hm('en').format(DateTime.utc(2026, 11, 30, 9, 41).toLocal());
    expect(find.text('Fix the failing auth test and get the build green'), findsOneWidget);
    expect(find.text('voice · Auth Retry Fix · $time'), findsOneWidget);
    expect(find.text('run shop-api · waiting for you'), findsOneWidget);
    expect(find.text('Allow in shop-api?'), findsOneWidget);
    expect(find.text('0:47'), findsOneWidget);
    expect(find.text('sudo apt-get install -y libpq-dev'), findsOneWidget);
  });

  testWidgets('the live goal\'s target is the dock\'s target; a tap points elsewhere; a tap on the chip clears it', (
    tester,
  ) async {
    await pumpDemoApp(tester);
    Finder target(String name) => find.descendant(of: find.byKey(const Key('dock-target')), matching: find.text(name));
    expect(target('Auth Retry Fix'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tile-t2')));
    await tester.pump(kDoubleTapTimeout);
    await tester.pumpAndSettle();
    expect(target('Backoff Cap'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dock-target')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dock-target')), findsNothing);
  });

  testWidgets('a double tap opens the agent\'s Lens; Back returns to the sysop', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('tile-t2')));
    await tester.pump(kDoubleTapMinTime);
    await tester.tap(find.byKey(const Key('tile-t2')));
    await tester.pumpAndSettle();
    expect(find.text('Backoff Cap  agy · tab 2', findRichText: true), findsOneWidget);
    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();
    expect(find.text('SYSOP'), findsOneWidget);
  });

  testWidgets('a long press offers to open the agent', (tester) async {
    await pumpDemoApp(tester);
    await tester.longPress(find.byKey(const Key('tile-t1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick-open')));
    await tester.pumpAndSettle();
    expect(find.text('Auth Retry Fix  claude · tab 1', findRichText: true), findsOneWidget);
  });

  testWidgets('Allow, held, lets it happen: the block goes, and nothing waits for Allow', (tester) async {
    await pumpDemoApp(tester);
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('decision-primary'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Allow in shop-api?'), findsNothing);
    expect(find.text('devbox · DEMO', findRichText: true), findsOneWidget);
  });

  testWidgets('Allow, tapped, does nothing but say how', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('decision-primary')));
    await tester.pump();
    expect(find.text('Hold to allow'), findsOneWidget);
    expect(find.text('Allow in shop-api?'), findsOneWidget);
  });

  testWidgets('Cancel stops it', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('decision-secondary')));
    await tester.pumpAndSettle();
    expect(find.text('Allow in shop-api?'), findsNothing);
  });

  testWidgets('"all" opens Sessions and the bell Activity', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('to-sessions')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sessions', findRichText: true), findsOneWidget);
    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('to-activity')));
    await tester.pumpAndSettle();
    expect(find.text('Activity'), findsOneWidget);
  });

  testWidgets('it follows the box: a tab that starts working counts as busy', (tester) async {
    final link = await pumpDemoApp(tester);
    link.box.setStatus('t4', AgentState.working, message: 'writing the plan');
    await tester.pumpAndSettle();
    expect(find.text('AGENTS · 4 · 3 busy'), findsOneWidget);
  });

  testWidgets('at 200 % text nothing overflows', (tester) async {
    await pumpDemoApp(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('SYSOP'), findsOneWidget);
  });

  for (final flavor in SbFlavor.values) {
    testWidgets('screen 04 in ${flavor.label}', (tester) async {
      await pumpDemoApp(tester, flavor: flavor);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sysop_home.${flavor.name}.png'));
    });
  }

  testWidgets('the rail scrolls by dragging, with a mouse too (the web preview)', (tester) async {
    await pumpDemoApp(tester);
    final t4 = find.byKey(const Key('tile-t4'));
    final before = tester.getTopLeft(t4).dx;
    await tester.dragFrom(
      tester.getCenter(find.byKey(const Key('tile-t2'))),
      const Offset(-200, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(t4).dx, lessThan(before - 150));
  });

  group('the sysop\'s summaries (sysop-first-design §5)', () {
    AgentSummary summary(String text, SummaryAttention attention, {int minutes = 1}) => AgentSummary(
      text: text,
      attention: attention,
      at: designMoment.add(Duration(minutes: minutes)),
      trigger: SummaryTrigger.turn,
      state: AgentState.idle,
      prompt: 1,
    );

    testWidgets('a tile shows the summary\'s first sentence; a stale one is dimmed', (tester) async {
      await pumpDemoApp(tester);
      Text note(String id) => tester.widget<Text>(
        find.descendant(of: find.byKey(Key('tile-$id')), matching: find.byKey(const Key('tile-note'))),
      );
      expect(note('t2').data, 'Wants to run sudo apt-get install libpq-dev to build the Postgres driver.');
      final dim = tester.widget<Opacity>(
        find
            .ancestor(
              of: find.descendant(of: find.byKey(const Key('tile-t1')), matching: find.byKey(const Key('tile-note'))),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(dim.opacity, lessThan(1));
    });

    testWidgets('one that needs you arrives: a folded sysop line, once; a tap points at the agent', (tester) async {
      final link = await pumpDemoApp(tester);
      expect(find.textContaining('waits:'), findsNothing, reason: 'the summaries already there are not news');
      final waits = summary('Waits for your answer to its plan. Then it starts.', SummaryAttention.waiting);
      link.box.setSummary('t3', waits);
      await tester.pumpAndSettle();
      expect(find.text('App Flutter UX waits: Waits for your answer to its plan.'), findsOneWidget);
      link.box.setStatus('t3', AgentState.working);
      await tester.pumpAndSettle();
      expect(find.text('App Flutter UX waits: Waits for your answer to its plan.'), findsOneWidget, reason: 'once');
      await tester.tap(find.text('App Flutter UX waits: Waits for your answer to its plan.'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byKey(const Key('dock-target')), matching: find.text('App Flutter UX')),
        findsOneWidget,
      );
    });

    testWidgets('failed and review make lines; none does not', (tester) async {
      final link = await pumpDemoApp(tester);
      link.box
        ..setSummary('t3', summary('Nothing to do here.', SummaryAttention.none))
        ..setSummary('t4', summary('The build broke on pg_config.', SummaryAttention.failed, minutes: 2))
        ..setSummary('t1', summary('All 142 pass.', SummaryAttention.review, minutes: 3));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byKey(const Key('conversation')), matching: find.textContaining('Nothing to do')),
        findsNothing,
      );
      expect(find.text('Rate Limits failed: The build broke on pg_config.'), findsOneWidget);
      expect(find.text('Auth Retry Fix finished: All 142 pass.'), findsOneWidget);
    });
  });
}
