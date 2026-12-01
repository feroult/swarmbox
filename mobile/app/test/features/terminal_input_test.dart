import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

/// Typing into a terminal from the phone. The full-screen terminal's keys reach the tab as the box's key names (swarmbox-tabs KEYS: {Esc}, {C-c}, {Tab}...), and what
/// is typed in its field runs on Enter.
Future<TestLink> _openShell(WidgetTester tester) async {
  final link = TestLink();
  await pumpDemoApp(tester, link: link);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.lens('t5'));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
  return link;
}

void main() {
  testWidgets('Ctrl+C sends the box\'s C-c key', (tester) async {
    final link = await _openShell(tester);
    await tester.tap(find.byKey(const Key('shell-key-ctrl-c')));
    await tester.pumpAndSettle();
    expect(link.sends.last, ('t5', true, '{C-c}'));
  });

  // The Studio's touch keys: those a phone's keyboard hides.
  for (final (label, keys) in [
    ('esc', '{Esc}'),
    ('tab', '{Tab}'),
    ('left', '{Left}'),
    ('up', '{Up}'),
    ('down', '{Down}'),
    ('right', '{Right}'),
    ('enter', '{Enter}'),
  ]) {
    testWidgets('the $label key sends $keys', (tester) async {
      final link = await _openShell(tester);
      await tester.tap(find.byKey(Key('shell-key-$label')));
      await tester.pumpAndSettle();
      expect(link.sends.last, ('t5', true, keys));
    });
  }

  testWidgets('typed text runs on the keyboard\'s Enter, and the field empties', (tester) async {
    final link = await _openShell(tester);
    await tester.enterText(find.byKey(const Key('shell-input')), 'git status');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(link.sends.last, ('t5', false, 'git status'));
    expect(tester.widget<TextField>(find.byKey(const Key('shell-input'))).controller!.text, isEmpty);
  });

  testWidgets('Ctrl+C goes out while the command it stops is still being confirmed', (tester) async {
    final link = await _openShell(tester);
    final confirming = Completer<void>();
    link.runGate = confirming.future;
    await tester.enterText(find.byKey(const Key('shell-input')), 'sleep 30');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    await tester.tap(find.byKey(const Key('shell-key-ctrl-c')));
    await tester.pump();
    expect(link.sends, [('t5', false, 'sleep 30'), ('t5', true, '{C-c}')]);
    confirming.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('after Enter the field keeps the focus, and takes the next command at once', (tester) async {
    final link = await _openShell(tester);
    final confirming = Completer<void>();
    link.runGate = confirming.future;
    await tester.tap(find.byKey(const Key('shell-input')));
    await tester.enterText(find.byKey(const Key('shell-input')), 'make build');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    final field = tester.widget<TextField>(find.byKey(const Key('shell-input')));
    expect(field.enabled, isNot(false));
    expect(field.controller!.text, isEmpty);
    expect(
      FocusScope.of(tester.element(find.byKey(const Key('shell-input')))).focusedChild,
      isNotNull,
      reason: 'the phone keyboard stays up',
    );
    await tester.enterText(find.byKey(const Key('shell-input')), 'ls');
    expect(field.controller!.text, 'ls');
    confirming.complete();
    await tester.pumpAndSettle();
    expect(field.controller!.text, 'ls', reason: 'the first command\'s answer does not wipe the next one');
  });

  testWidgets('a command refused comes back to the field', (tester) async {
    final link = await _openShell(tester);
    link.refuse['send'] = 'busy_tab';
    await tester.enterText(find.byKey(const Key('shell-input')), 'git push');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const Key('shell-input'))).controller!.text, 'git push');
  });

  testWidgets('DIRECT in an agent: the text goes to its terminal, the field stays usable while the box confirms it', (
    tester,
  ) async {
    final link = TestLink();
    await pumpDemoApp(tester, link: link);
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.lens('t1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('mode-direct')));
    await tester.pumpAndSettle();
    final confirming = Completer<void>();
    link.runGate = confirming.future;
    await tester.enterText(find.byKey(const Key('dock-field')), 'run the tests');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(link.sends.last, ('t1', false, 'run the tests'));
    final field = tester.widget<TextField>(find.byKey(const Key('dock-field')));
    expect(field.enabled, isNot(false));
    expect(field.controller!.text, isEmpty);
    confirming.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a second command typed while the first is being confirmed waits its turn, and both go, in order', (
    tester,
  ) async {
    final link = await _openShell(tester);
    final confirming = Completer<void>();
    link.runGate = confirming.future;
    await tester.enterText(find.byKey(const Key('shell-input')), 'make');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    await tester.enterText(find.byKey(const Key('shell-input')), 'make test');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(find.text('Sending…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      link.sizes.whereType<(String, int, int)>().toSet(),
      hasLength(1),
      reason: 'the line never costs the terminal a row',
    );
    expect(link.sends, [('t5', false, 'make')], reason: 'the second waits for the first');
    confirming.complete();
    await tester.pumpAndSettle();
    expect(link.sends, [('t5', false, 'make'), ('t5', false, 'make test')]);
    expect(find.text('Sending…'), findsNothing);
  });

  testWidgets('offline, the shell says so instead of "live", and its keys are off', (tester) async {
    final link = TestLink(health: LinkHealth.degraded);
    await pumpDemoApp(tester, link: link);
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.lens('t5'));
    await tester.pumpAndSettle();
    expect(find.text('Offline: nothing can be sent until the box is back'), findsOneWidget);
    await tester.tap(find.byKey(const Key('shell-key-ctrl-c')));
    await tester.pumpAndSettle();
    expect(link.sends, isEmpty);
  });
}
