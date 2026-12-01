import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart'
    show AgentState, AgentSummary, SummaryAttention, SummaryTrigger;
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

/// The demo app, on an agent's Lens.
Future<void> _openLens(WidgetTester tester, String agentId, {SbFlavor flavor = SbFlavor.mocha}) async {
  await pumpDemoApp(tester, flavor: flavor);
  final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  container.read(routerProvider).go(Routes.lens(agentId));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a working agent: its state large, how far and for how long, its message', (tester) async {
    await _openLens(tester, 't1');
    expect(find.text('Auth Retry Fix  claude · tab 1', findRichText: true), findsOneWidget);
    expect(find.text('Working  83% · 5m 52s', findRichText: true), findsOneWidget);
    expect(find.text('pytest -q · 118 of 142'), findsOneWidget);
  });

  testWidgets('its facts: the branch into its base, the folder, the sysop\'s context', (tester) async {
    await _openLens(tester, 't1');
    expect(
      find.descendant(of: find.byKey(const Key('lens-branch')), matching: find.text('auth-retry → main')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const Key('lens-cwd')), matching: find.text('~/shop-api/.worktrees/auth-retry')),
      findsOneWidget,
    );
    expect(find.descendant(of: find.byKey(const Key('lens-context')), matching: find.text('context')), findsOneWidget);
  });

  testWidgets('what the sysop did in this tab, and how much today', (tester) async {
    await _openLens(tester, 't1');
    await tester.scrollUntilVisible(
      find.text('THE SYSOP HERE · 2 TODAY'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('read Auth Retry Fix · 1 failing test'), findsOneWidget);
    expect(find.text('run Auth Retry Fix · fix tests/test_auth…'), findsOneWidget);
    expect(find.text('run shop-api · waiting for you'), findsNothing, reason: 'that one was in another tab');
    expect(find.text('today'), findsNothing, reason: 'the count is in the header, no footer row repeats it');
  });

  testWidgets('a blocked agent says so, in amber, with what it waits on', (tester) async {
    await _openLens(tester, 't2');
    expect(find.text('Blocked  3m 39s', findRichText: true), findsOneWidget);
    expect(find.text('Bash(rm -rf dist)'), findsOneWidget);
  });

  testWidgets('when its tab closes, the Lens says so', (tester) async {
    final link = await pumpDemoApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    container.read(routerProvider).go(Routes.lens('t4'));
    await tester.pumpAndSettle();
    link.box.closeTab('t4');
    await tester.pumpAndSettle();
    expect(find.text('This tab is closed.'), findsOneWidget);
  });

  for (final id in ['t1', 't2']) {
    testWidgets('at 200 % text nothing overflows ($id)', (tester) async {
      await pumpDemoApp(tester, textScale: 2);
      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      container.read(routerProvider).go(Routes.lens(id));
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(const Key('lens-body')), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the screen is the main surface: as tall as it shows, never more than its room, the bar right under it', (
    tester,
  ) async {
    await _openLens(tester, 't1');
    await tester.scrollUntilVisible(find.byKey(const Key('lens-run')), 200, scrollable: find.byType(Scrollable).first);
    final well = tester.getRect(find.byKey(const Key('lens-screen-well')));
    // The demo's t1 shows five lines: the well fits them (no tall empty box), at least 96 high.
    expect(well.height, greaterThanOrEqualTo(96));
    expect(well.height, lessThan(280));
    expect(well.height, lessThanOrEqualTo(844 * 0.55));
    final bar = tester.getRect(find.byKey(const Key('lens-run')));
    expect(bar.top - well.bottom, moreOrLessEquals(8, epsilon: 0.5));
  });

  group('the keys', () {
    testWidgets('folded away while the agent works, a tap on Keys shows them as two even rows', (tester) async {
      await _openLens(tester, 't1');
      await tester.scrollUntilVisible(
        find.byKey(const Key('run-keys-toggle')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('run-key-grid')), findsNothing);
      await tester.tap(find.byKey(const Key('run-keys-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('run-key-grid')), findsOneWidget);
      // 1 2 3 y n on one row, ↑ ↓ Enter Esc on the other: each row's keys share its width.
      double width(String k) => tester.getSize(find.byKey(Key('run-key-$k'))).width;
      double top(String k) => tester.getTopLeft(find.byKey(Key('run-key-$k'))).dy;
      expect(['2', '3', 'y', 'n'].map(top), everyElement(top('1')));
      expect(['down', 'enter', 'esc'].map(top), everyElement(top('up')));
      expect(top('up'), greaterThan(top('1')));
      expect(['2', '3', 'y', 'n'].map(width), everyElement(moreOrLessEquals(width('1'))));
      expect(['down', 'enter', 'esc'].map(width), everyElement(moreOrLessEquals(width('up'))));
      expect(tester.getSize(find.byKey(const Key('run-key-1'))).height, 44);
    });

    testWidgets('open by themselves when the sysop says the agent waits for an answer', (tester) async {
      final link = await pumpDemoApp(tester);
      link.box.setSummary(
        't1',
        AgentSummary(
          text: 'Asks which test file to run first.',
          attention: SummaryAttention.waiting,
          at: designMoment.add(const Duration(minutes: 1)),
          trigger: SummaryTrigger.turn,
          state: AgentState.idle,
          prompt: 1,
        ),
      );
      link.box.setStatus('t1', AgentState.idle);
      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      container.read(routerProvider).go(Routes.lens('t1'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('run-key-grid')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('run-key-grid')), findsOneWidget);
    });

    testWidgets('a blocked agent\'s dialog has the same grid, open', (tester) async {
      await _openLens(tester, 't2');
      await tester.scrollUntilVisible(
        find.byKey(const Key('key-grid')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('lens-run')), findsNothing);
      expect(find.byKey(const Key('key-grid')), findsOneWidget);
    });
  });

  for (final flavor in SbFlavor.values) {
    for (final id in ['t1', 't2']) {
      testWidgets('the Lens of $id in ${flavor.label}', (tester) async {
        await _openLens(tester, id, flavor: flavor);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/lens_$id.${flavor.name}.png'));
      });
    }
  }
}
