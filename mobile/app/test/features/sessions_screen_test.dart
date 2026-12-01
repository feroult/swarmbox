import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

Future<void> _openSessions(WidgetTester tester, {SbFlavor flavor = SbFlavor.mocha, double textScale = 1}) async {
  await pumpDemoApp(tester, flavor: flavor, textScale: textScale);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.sessions);
  await tester.pumpAndSettle();
}

Finder _rich(String text) => find.text(text, findRichText: true);

void main() {
  testWidgets('a repository with no agent left (the real box keeps it): Sessions still opens', (tester) async {
    final link = await pumpDemoApp(tester);
    for (final a in [...link.box.snapshot.agents]) {
      link.box.closeTab(a.agentId);
    }
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.sessions);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('sessions-title')), findsOneWidget);
  });

  testWidgets('the head: Sessions, the box, how many are busy; the filters with their counts', (tester) async {
    await _openSessions(tester);
    expect(_rich('Sessions  devbox · 2 busy'), findsOneWidget);
    expect(_rich('All  6'), findsOneWidget);
    expect(_rich('Agents  4'), findsOneWidget);
    expect(_rich('Shells  2'), findsOneWidget);
  });

  testWidgets('agents by repository, in the Studio\'s order, with each repository\'s facts', (tester) async {
    await _openSessions(tester);
    expect(
      tester.getTopLeft(find.text('shop-api').first).dy,
      lessThan(tester.getTopLeft(find.text('swarmbox').first).dy),
    );
    expect(find.text('2h'), findsOneWidget, reason: 'shop-api\'s context, written two hours ago');
    expect(find.text('↑2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget, reason: 'two agents in worktrees and one that waits');
    expect(find.text('writing'), findsOneWidget, reason: 'swarmbox\'s context');
    expect(find.text('● 3'), findsOneWidget);
  });

  testWidgets('an agent\'s three lines: name, agent and state; message; branch, context and tab', (tester) async {
    await _openSessions(tester);
    expect(find.descendant(of: find.byKey(const Key('row-t1')), matching: find.text('working 83%')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('row-t3')),
        matching: find.text('~/swarmbox/mobile/docs', findRichText: true),
      ),
      findsOneWidget,
      reason: 'without a summary or a message, its folder',
    );
    expect(find.descendant(of: find.byKey(const Key('row-t1')), matching: find.text('tab 1')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('row-t4')), matching: find.text('no context')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('row-t3')), matching: find.text('~/swarmbox/mobile/docs')),
      findsOneWidget,
    );
  });

  testWidgets('the worktree that waits, the shells, the parked session', (tester) async {
    await _openSessions(tester);
    expect(find.text('retry-jitter → main · 2 commits'), findsOneWidget);
    expect(find.text('merge'), findsOneWidget);
    expect(_rich('podman  podman compose up'), findsOneWidget);
    expect(_rich('Release 0.1.4  swarmbox · continues'), findsOneWidget);
    expect(find.text('wake'), findsOneWidget);
  });

  testWidgets('the filters: Agents hides the shells and the parked; Shells shows only the shells', (tester) async {
    await _openSessions(tester);
    await tester.tap(find.byKey(const Key('filter-agents')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('row-t6')), findsNothing);
    expect(find.text('wake'), findsNothing);
    expect(find.byKey(const Key('row-t1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('filter-shells')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('row-t1')), findsNothing);
    expect(find.byKey(const Key('row-t6')), findsOneWidget);
  });

  testWidgets('a tap opens a row\'s Lens; a long press points the sysop at it (the dock\'s target)', (tester) async {
    await _openSessions(tester);
    await tester.longPress(find.byKey(const Key('row-t2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('quick-point')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byKey(const Key('dock-target')), matching: find.text('Backoff Cap')),
      findsOneWidget,
    );
    expect(find.text('Tell it…'), findsOneWidget, reason: 'with a chip, the placeholder is short');
    await tester.tap(find.byKey(const Key('row-t4')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lens-title')), findsOneWidget);
    expect(find.text('Rate Limits'), findsOneWidget);
  });

  testWidgets('a shell row opens its terminal, full screen', (tester) async {
    await _openSessions(tester);
    await tester.tap(find.byKey(const Key('row-t6')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('lens-title')),
        matching: find.textContaining('podman', findRichText: true),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a control of a later version says so', (tester) async {
    await _openSessions(tester);
    await tester.tap(find.text('merge'));
    await tester.pump();
    expect(find.text('Not in this version yet'), findsOneWidget);
  });

  testWidgets('at 200 % text nothing overflows', (tester) async {
    await _openSessions(tester, textScale: 2);
    expect(tester.takeException(), isNull);
  });

  for (final flavor in SbFlavor.values) {
    testWidgets('screen 05 in ${flavor.label}', (tester) async {
      await _openSessions(tester, flavor: flavor);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sessions.${flavor.name}.png'));
    });
  }

  group('the sysop\'s summaries on the rows (sysop-first-design §5)', () {
    String line(WidgetTester tester, String id) =>
        tester.widget<Text>(find.byKey(Key('row-line-$id'))).textSpan!.toPlainText();
    Color? colour(WidgetTester tester, String id) => tester.widget<Text>(find.byKey(Key('row-line-$id'))).style?.color;

    testWidgets('the summary\'s first sentence replaces the message, in the colour of what it asks', (tester) async {
      await _openSessions(tester);
      expect(line(tester, 't2'), 'Wants to run sudo apt-get install libpq-dev to build the Postgres driver.');
      expect(line(tester, 't4'), 'Added a token bucket per API key and its tests: 31 pass.');
      final c = SbColors.of(tester.element(find.byKey(const Key('row-line-t2'))));
      expect(colour(tester, 't2'), c.warning, reason: 'waiting: amber');
      expect(colour(tester, 't4'), c.accent, reason: 'review: the accent');
    });

    testWidgets('a stale summary is dimmed and says the tab has moved on since', (tester) async {
      await _openSessions(tester);
      expect(
        line(tester, 't1'),
        'Found the failing test: the expiry check uses < where it needs <=. · the tab has moved on since',
      );
      final dim = tester.widget<Opacity>(
        find.ancestor(of: find.byKey(const Key('row-line-t1')), matching: find.byType(Opacity)).first,
      );
      expect(dim.opacity, lessThan(1));
    });

    testWidgets('a failed summary is red', (tester) async {
      final link = await pumpDemoApp(tester);
      link.box.setSummary(
        't3',
        AgentSummary(
          text: 'The build broke: pg_config not found. It stopped there.',
          attention: SummaryAttention.failed,
          at: designMoment,
          trigger: SummaryTrigger.turn,
          state: AgentState.idle,
          prompt: 1,
        ),
      );
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.sessions);
      await tester.pumpAndSettle();
      final c = SbColors.of(tester.element(find.byKey(const Key('row-line-t3'))));
      expect(colour(tester, 't3'), c.danger);
    });
  });
}
