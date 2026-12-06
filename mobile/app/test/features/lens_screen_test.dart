import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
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
  testWidgets('a working agent: header, worktree branch, status strip with progress, and sysop steps', (tester) async {
    await _openLens(tester, 't1');
    expect(find.byKey(const Key('lens-title')), findsOneWidget);
    expect(find.text('Auth Retry Fix'), findsOneWidget);
    expect(find.text('auth-retry → main'), findsOneWidget);
    expect(find.byKey(const Key('lens-state')), findsOneWidget);
    expect(find.text('83%'), findsOneWidget);
    expect(find.text('read Auth Retry Fix · 1 failing test'), findsOneWidget);
    expect(find.text('run Auth Retry Fix · fix tests/test_auth…'), findsOneWidget);
    expect(find.text('run shop-api · waiting for you'), findsNothing, reason: 'that one was in another tab');
  });

  testWidgets('a blocked agent: the strip says only the state; the card its command; More keys opens the keys', (
    tester,
  ) async {
    await _openLens(tester, 't2');
    expect(find.byKey(const Key('lens-state')), findsOneWidget);
    expect(find.text('Permission dialog in terminal'), findsOneWidget);
    expect(
      find.text('Bash(rm -rf dist)'),
      findsOneWidget,
      reason: 'the command is the card\'s, not repeated in the strip',
    );
    expect(find.byKey(const Key('key-grid')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const Key('dialog-more-keys')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('dialog-more-keys')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dialog-keys-sheet')), findsOneWidget);
    expect(find.byKey(const Key('key-pager')), findsOneWidget, reason: 'the terminal\'s paged keys bar');
  });

  testWidgets('the terminal preview opens the terminal full screen, with the Studio\'s keys', (tester) async {
    await _openLens(tester, 't1');
    await tester.scrollUntilVisible(
      find.byKey(const Key('agent-terminal-preview')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('AGENT TERMINAL · live'), findsOneWidget);
    await tester.tap(find.byKey(const Key('agent-terminal-preview')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
    for (final key in ['esc', 'tab', 'ctrl-c', 'left', 'up', 'down', 'right', 'enter']) {
      expect(find.byKey(Key('shell-key-$key')), findsOneWidget, reason: key);
    }
    expect(find.byKey(const Key('shell-key-1')), findsNothing, reason: 'a digit is typed with the phone\'s keyboard');
  });

  testWidgets('the composer\'s segmented control: through the sysop, or straight to the agent', (tester) async {
    await _openLens(tester, 't1');
    expect(find.byKey(const Key('lens-mode')), findsOneWidget);
    expect(find.text('Tell the sysop…'), findsOneWidget);

    await tester.tap(find.byKey(const Key('mode-direct')));
    await tester.pumpAndSettle();
    expect(find.text('Type to the agent…'), findsOneWidget, reason: 'the placeholder follows the mode');

    await tester.tap(find.byKey(const Key('mode-sysop')));
    await tester.pumpAndSettle();
    expect(find.text('Tell the sysop…'), findsOneWidget);
  });

  testWidgets('a plain shell opens straight into its terminal, full screen', (tester) async {
    await _openLens(tester, 't5');
    expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
    expect(find.byKey(const Key('shell-key-ctrl-c')), findsOneWidget);
    expect(find.byKey(const Key('shell-input')), findsOneWidget);
    expect(find.byKey(const Key('shell-key-tab')), findsOneWidget);
    expect(find.byKey(const Key('shell-key-enter')), findsOneWidget);
    expect(find.byKey(const Key('mode-sysop')), findsNothing, reason: 'plain shells do not use SYSOP mode');
  });

  testWidgets('when its tab closes, the Lens says so', (tester) async {
    final link = await pumpDemoApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    container.read(routerProvider).go(Routes.lens('t4'));
    await tester.pumpAndSettle();
    link.box.closeAgent('t4', dropPin: true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lens-closed')), findsOneWidget);
    expect(find.text('Rate Limits'), findsOneWidget, reason: 'its last known name');
    expect(find.textContaining('Closed at'), findsOneWidget, reason: 'one sentence with when it closed');
    expect(find.byKey(const Key('lens-closed-summary')), findsOneWidget, reason: 'its last summary stays');
    expect(find.byKey(const Key('lens-closed-wake')), findsNothing, reason: 'nothing parked to wake');
    await tester.tap(find.byKey(const Key('lens-closed-home')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lens-closed')), findsNothing);
  });

  testWidgets('a closed tab the box parked offers Wake, which opens the woken tab', (tester) async {
    final link = await pumpDemoApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    container.read(routerProvider).go(Routes.lens('t2'));
    await tester.pumpAndSettle();
    link.box.closeAgent('t2');
    await tester.pumpAndSettle();
    expect(find.text('Backoff Cap'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lens-closed-wake')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lens-closed')), findsNothing);
    expect(find.byKey(const Key('lens-state')), findsOneWidget, reason: 'the woken tab\'s Lens');
  });

  testWidgets('the timeline folds identical consecutive summaries into the newest', (tester) async {
    final link = await pumpDemoApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    container.read(routerProvider).go(Routes.lens('t4'));
    await tester.pumpAndSettle();
    final t4 = link.box.agent('t4');
    link.box.setSummary('t4', t4.summary!.copyWith(at: t4.summary!.at.add(const Duration(minutes: 3))));
    await tester.pumpAndSettle();
    expect(find.text(t4.summary!.text), findsOneWidget);
  });

  for (final id in ['t1', 't2', 't5']) {
    testWidgets('at 200 % text nothing overflows ($id)', (tester) async {
      await pumpDemoApp(tester, textScale: 2);
      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      container.read(routerProvider).go(Routes.lens(id));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  for (final flavor in SbFlavor.values) {
    for (final id in ['t1', 't2']) {
      testWidgets('the Lens of $id in ${flavor.label}', (tester) async {
        await _openLens(tester, id, flavor: flavor);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/lens_$id.${flavor.name}.png'));
      });
    }
  }
}
