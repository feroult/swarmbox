import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/shortcuts/app_shortcuts.dart';
import 'package:swarmbox/core/shortcuts/terminal_keys.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

/// A hardware keyboard on a tablet (M30): the app's ⌘ shortcuts, Esc, the arrows and Return, and the terminal, which
/// keeps its keys.
ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
GoRouter _router(WidgetTester tester) => _container(tester).read(routerProvider);
String _at(WidgetTester tester) => _router(tester).state.uri.path;

Future<void> _chord(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  LogicalKeyboardKey mod = LogicalKeyboardKey.metaLeft,
}) async {
  await tester.sendKeyDownEvent(mod);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(mod);
  await tester.pumpAndSettle();
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

KeyEvent _down(LogicalKeyboardKey key, {String? character}) => KeyDownEvent(
  physicalKey: PhysicalKeyboardKey.keyA,
  logicalKey: key,
  character: character,
  timeStamp: Duration.zero,
);

void main() {
  group('what a hardware key sends to the terminal', () {
    String? keys(KeyEvent e, {Set<LogicalKeyboardKey> held = const {}, bool inField = false, bool lineEmpty = true}) =>
        terminalKeysFor(e, held, inField: inField, lineEmpty: lineEmpty);

    test('Esc, Tab and the Ctrl chords are always the program\'s, even over a typed line', () {
      expect(keys(_down(LogicalKeyboardKey.escape), inField: true, lineEmpty: false), '{Esc}');
      expect(keys(_down(LogicalKeyboardKey.tab), held: {LogicalKeyboardKey.shiftLeft}), '{BTab}');
      expect(
        keys(_down(LogicalKeyboardKey.keyK), held: {LogicalKeyboardKey.controlLeft}, inField: true, lineEmpty: false),
        '{C-k}',
      );
    });

    test('⌘ chords are the app\'s, not the program\'s', () {
      expect(keys(_down(LogicalKeyboardKey.keyK, character: 'k'), held: {LogicalKeyboardKey.metaLeft}), isNull);
    });

    test('the arrows and Return edit a typed line, and go to the program over an empty one', () {
      expect(keys(_down(LogicalKeyboardKey.arrowUp), inField: true, lineEmpty: false), isNull);
      expect(keys(_down(LogicalKeyboardKey.arrowUp), inField: true), '{Up}');
      expect(keys(_down(LogicalKeyboardKey.enter), inField: true), isNull); // the field runs its line
      expect(keys(_down(LogicalKeyboardKey.enter)), '{Enter}');
    });

    test('outside the field a character goes as it is, a brace doubled so it is never read as a key', () {
      expect(keys(_down(LogicalKeyboardKey.keyA, character: 'a')), 'a');
      expect(keys(_down(LogicalKeyboardKey.braceLeft, character: '{')), '{{');
      expect(keys(_down(LogicalKeyboardKey.keyA, character: 'a'), inField: true), isNull);
    });
  });

  testWidgets('⌘N opens the New session sheet, and Esc closes it', (tester) async {
    await pumpDemoApp(tester);
    await _chord(tester, LogicalKeyboardKey.keyN);
    expect(find.byKey(const Key('new-session-sheet')), findsOneWidget);
    await _key(tester, LogicalKeyboardKey.escape);
    expect(find.byKey(const Key('new-session-sheet')), findsNothing);
    expect(_at(tester), Routes.sysop);
  });

  testWidgets('Ctrl answers as ⌘ does: Ctrl+, opens Settings, and Esc goes back home', (tester) async {
    await pumpDemoApp(tester);
    await _chord(tester, LogicalKeyboardKey.comma, mod: LogicalKeyboardKey.controlLeft);
    expect(_at(tester), Routes.settings);
    await _key(tester, LogicalKeyboardKey.escape);
    expect(_at(tester), Routes.sysop);
  });

  testWidgets('⌘1 opens home\'s first agent, ⌘2 the second', (tester) async {
    await pumpDemoApp(tester);
    final ids = _container(tester).read(shortcutAgentIdsProvider);
    expect(ids.length, greaterThanOrEqualTo(2));
    await _chord(tester, LogicalKeyboardKey.digit1);
    expect(_at(tester), Routes.lens(ids[0]));
    await _chord(tester, LogicalKeyboardKey.digit2);
    expect(_at(tester), Routes.lens(ids[1]));
  });

  testWidgets('⌘K goes to the search home registers; without one, ⌘K does nothing', (tester) async {
    await pumpDemoApp(tester);
    await _chord(tester, LogicalKeyboardKey.comma);
    await _chord(tester, LogicalKeyboardKey.keyK);
    expect(_at(tester), Routes.search, reason: "home's own search, from anywhere");
    await _key(tester, LogicalKeyboardKey.escape);
    _container(tester).read(searchShortcutProvider.notifier).set(null);
    await _chord(tester, LogicalKeyboardKey.comma);
    await _chord(tester, LogicalKeyboardKey.keyK);
    expect(_at(tester), Routes.settings);
    var searched = 0;
    _container(tester).read(searchShortcutProvider.notifier).set(() => searched++);
    await _chord(tester, LogicalKeyboardKey.keyK);
    expect(_at(tester), Routes.sysop);
    expect(searched, 1);
  });

  testWidgets('the arrows move the selection through home\'s list, and Return opens it', (tester) async {
    await pumpDemoApp(tester);
    expect(find.byKey(const Key('focus-ring')), findsNothing);
    await _key(tester, LogicalKeyboardKey.arrowDown);
    expect(primaryFocus, isNot(isA<FocusScopeNode>()));
    expect(find.byKey(const Key('focus-ring')), findsOneWidget); // the selection shows
    // Down row by row: Return on one of them opens it (pushes its screen, or its sheet).
    bool opened() => _at(tester) != Routes.sysop || find.byType(BottomSheet).evaluate().isNotEmpty;
    for (var i = 0; i < 12 && !opened(); i++) {
      await _key(tester, LogicalKeyboardKey.enter);
      if (!opened()) await _key(tester, LogicalKeyboardKey.arrowDown);
    }
    expect(opened(), isTrue);
  });

  testWidgets('in a text field the arrows stay the field\'s', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('dock-field')));
    await tester.enterText(find.byKey(const Key('dock-field')), 'abc');
    await _key(tester, LogicalKeyboardKey.arrowLeft);
    final field = tester.widget<EditableText>(
      find.descendant(of: find.byKey(const Key('dock-field')), matching: find.byType(EditableText)),
    );
    expect(field.controller.selection.baseOffset, 2);
  });

  testWidgets('⌘/ lists the shortcuts, as Settings › Help does', (tester) async {
    await pumpDemoApp(tester);
    await _chord(tester, LogicalKeyboardKey.slash);
    expect(find.byKey(const Key('shortcuts-sheet')), findsOneWidget);
    expect(find.byKey(const Key('shortcut-search')), findsOneWidget); // home's search registered itself
    await _key(tester, LogicalKeyboardKey.escape);
    _router(tester).go(Routes.settings);
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('help-shortcuts'));
    await tester.scrollUntilVisible(row, 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shortcut-newSession')), findsOneWidget);
  });

  group('the terminal keeps its keys', () {
    Future<TestLink> openShell(WidgetTester tester) async {
      final link = TestLink();
      await pumpDemoApp(tester, link: link);
      _router(tester).go(Routes.lens('t5'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
      return link;
    }

    testWidgets('Esc goes to the program, not Back', (tester) async {
      final link = await openShell(tester);
      await _key(tester, LogicalKeyboardKey.escape);
      expect(link.sends.last, ('t5', true, '{Esc}'));
      expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
    });

    testWidgets('Ctrl+K is the program\'s kill-line while ⌘, still opens Settings', (tester) async {
      final link = await openShell(tester);
      await _chord(tester, LogicalKeyboardKey.keyK, mod: LogicalKeyboardKey.controlLeft);
      expect(link.sends.last, ('t5', true, '{C-k}'));
      await _chord(tester, LogicalKeyboardKey.comma);
      expect(_at(tester), Routes.settings);
    });

    testWidgets('with the field not focused, a typed character goes straight to the program', (tester) async {
      final link = await openShell(tester);
      await _key(tester, LogicalKeyboardKey.keyL);
      expect(link.sends.last, ('t5', true, 'l'));
    });
  });
}
