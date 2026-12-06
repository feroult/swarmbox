import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/security/step_up.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';
import '../support/links.dart';

Future<TestLink> _openLens(WidgetTester tester, String agentId, {TestLink? link, StepUp? stepUp}) async {
  final test = link ?? TestLink();
  await pumpDemoApp(tester, link: test, stepUp: stepUp);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.lens(agentId));
  await tester.pumpAndSettle();
  return test;
}

String _plain(WidgetTester tester, Key key) {
  final text = tester.widget<Text>(
    find.descendant(of: find.byKey(key), matching: find.byType(Text), matchRoot: true).first,
  );
  return text.data ?? text.textSpan?.toPlainText() ?? '';
}

/// Opens the terminal's keys, in a sheet, from a permission dialog's More keys.
Future<void> _moreKeys(WidgetTester tester) async {
  await _reveal(tester, const Key('dialog-more-keys'));
  await tester.tap(find.byKey(const Key('dialog-more-keys')));
  await tester.pumpAndSettle();
}

/// Holds [key] down past the 700 ms a held answer takes.
Future<void> _hold(WidgetTester tester, Key key) async {
  await _reveal(tester, key);
  final hold = await tester.startGesture(tester.getCenter(find.byKey(key)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 800));
  await hold.up();
  await tester.pumpAndSettle();
}

/// Scrolls the Lens until [key] is built and in view: what is under its tall screen is below the fold.
Future<void> _reveal(WidgetTester tester, Key key) async {
  await tester.scrollUntilVisible(find.byKey(key), 200, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(find.byKey(key)); // whole, not a sliver of it at the edge
  await tester.pumpAndSettle();
}

void main() {
  group('the summary on top', () {
    testWidgets('its text, its age and why, in the colour of what it asks', (tester) async {
      await _openLens(tester, 't2');
      expect(_plain(tester, const Key('lens-summary-text')), startsWith('Wants to run rm -rf dist'));
      final summary = find.byKey(const Key('lens-summary-current'));
      expect(
        find.descendant(of: summary, matching: find.text('Blocked')),
        findsOneWidget,
        reason: 'why the sysop wrote it, a quiet word',
      );
      expect(find.descendant(of: summary, matching: find.byIcon(Icons.back_hand_outlined)), findsOneWidget);
      expect(find.text('09:40'), findsOneWidget, reason: 'and when');
    });

    testWidgets('a stale one is dimmed: the tab has moved on since', (tester) async {
      await _openLens(tester, 't1');
      expect(_plain(tester, const Key('lens-summary-stale')), 'the tab has moved on since');
      expect(
        tester
            .widget<Opacity>(
              find.ancestor(of: find.byKey(const Key('lens-summary-text')), matching: find.byType(Opacity)),
            )
            .opacity,
        lessThan(1),
      );
    });

    testWidgets('pulled down, the Lens asks for one now, and it comes', (tester) async {
      final link = await _openLens(tester, 't3');
      expect(find.text('No summary yet.'), findsOneWidget);
      await tester.fling(find.byKey(const Key('lens-body')), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(link.box.agent('t3').summary!.trigger, SummaryTrigger.asked);
      expect(find.text('No summary yet.'), findsNothing);
      expect(find.text('Asked: the summary comes in a moment'), findsOneWidget);
    });

    testWidgets('a box without summaries is not asked for one', (tester) async {
      final link = await _openLens(tester, 't3', link: TestLink(only: {'sysop'}));
      await tester.fling(find.byKey(const Key('lens-body')), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(link.box.agent('t3').summary, isNull);
      expect(find.byKey(const Key('lens-summary-asked')), findsNothing);
    });
  });

  group('the screen, read while the Lens is seen', () {
    testWidgets('its lines, then every 2 s; never while the app is in the background or the Lens is left', (
      tester,
    ) async {
      final link = await _openLens(tester, 't2');
      expect(_plain(tester, const Key('lens-screen-text')), contains('Do you want to proceed?'));
      final first = link.screenReads;
      await tester.pump(const Duration(seconds: 2));
      expect(link.screenReads, first + 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 10));
      expect(link.screenReads, first + 1, reason: 'in the background: no read');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(link.screenReads, first + 2, reason: 'back: a read at once');
      await tester.tap(find.byKey(const Key('back')));
      await tester.pumpAndSettle();
      final left = link.screenReads;
      await tester.pump(const Duration(seconds: 10));
      expect(link.screenReads, left, reason: 'the Lens left: no read');
    });
  });

  group('a blocked agent\'s own dialog (screen 07)', () {
    testWidgets('a key, after the step-up, goes to the tab: it is no longer blocked', (tester) async {
      final stepUp = FakeStepUp();
      final link = await _openLens(tester, 't2', stepUp: stepUp);
      await _moreKeys(tester);
      await tester.tap(find.byKey(const Key('key-enter')));
      await tester.pumpAndSettle();
      expect(stepUp.asked, ["Send {Enter} to Backoff Cap's dialog?"]);
      expect(link.stepUps, [true]);
      expect(link.box.agent('t2').state, AgentState.working);
      expect(find.byKey(const Key('lens-dialog')), findsNothing);
      expect(find.byKey(const Key('dialog-keys-sheet')), findsNothing, reason: 'answered: the keys sheet closes');
    });

    testWidgets('Allow, held, after the step-up answers 1 (Yes)', (tester) async {
      final stepUp = FakeStepUp();
      final link = await _openLens(tester, 't2', stepUp: stepUp);
      await _hold(tester, const Key('decision-primary'));
      expect(stepUp.asked, ["Send 1 to Backoff Cap's dialog?"]);
      expect(link.sends.last, ('t2', true, '1'));
    });

    testWidgets('Allow for this session, offered by the dialog and held, answers 2', (tester) async {
      final link = await _openLens(tester, 't2');
      await _hold(tester, const Key('dialog-allow-session'));
      expect(link.sends.last, ('t2', true, '2'));
    });

    testWidgets('a light tap on a held answer only says to hold it', (tester) async {
      final link = await _openLens(tester, 't2');
      await _reveal(tester, const Key('dialog-allow-session'));
      await tester.tap(find.byKey(const Key('dialog-allow-session')));
      await tester.pump();
      expect(find.text('Hold to allow for this session'), findsOneWidget);
      expect(link.sends, isEmpty);
    });

    testWidgets('Say another way… answers No (Esc), then the composer goes straight to the agent, focused', (
      tester,
    ) async {
      final link = await _openLens(tester, 't2');
      await _reveal(tester, const Key('dialog-say-another'));
      await tester.tap(find.byKey(const Key('dialog-say-another')));
      await tester.pumpAndSettle();
      expect(link.sends.last, ('t2', true, '{Esc}'));
      expect(find.text('Type to the agent…'), findsOneWidget, reason: 'the composer in Direct mode');
      final field = tester.widget<TextField>(
        find.descendant(of: find.byKey(const Key('dock-field')), matching: find.byType(TextField), matchRoot: true),
      );
      expect(field.focusNode!.hasFocus, isTrue);
      await tester.enterText(find.byKey(const Key('dock-field')), 'keep dist, clean build/ instead');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(link.sends.last, ('t2', false, 'keep dist, clean build/ instead'));
    });

    testWidgets('the step-up cancelled: nothing is sent', (tester) async {
      final link = await _openLens(tester, 't2', stepUp: FakeStepUp(passes: false));
      await _moreKeys(tester);
      await tester.tap(find.byKey(const Key('key-esc')));
      await tester.pumpAndSettle();
      expect(link.stepUps, isEmpty);
      expect(link.box.agent('t2').state, AgentState.blocked);
      expect(find.text('Not sent: you did not confirm it'), findsOneWidget);
    });

    testWidgets('on the web: the sheet shows exactly the keys', (tester) async {
      final link = await _openLens(tester, 't2', stepUp: FakeStepUp(kind_: StepUpKind.confirm));
      await _moreKeys(tester);
      await tester.enterText(find.byKey(const Key('dialog-words')), 'yes');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(const Key('step-up-action'))).data, 'yes{Enter}');
      await tester.tap(find.byKey(const Key('step-up-confirm')));
      await tester.pumpAndSettle();
      // The words, then an Enter of its own: the box refuses text and Enter together while a dialog is open.
      expect(link.stepUps, [true, true]);
    });
  });

  testWidgets('a line to run in DIRECT mode goes straight to the agent terminal', (tester) async {
    final link = await _openLens(tester, 't3');
    await tester.tap(find.byKey(const Key('mode-direct')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('dock-field')), 'make test');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect((link.box.agent('t3').state, link.box.agent('t3').message), (AgentState.working, 'make test'));
    expect(link.stepUps, [false]);
  });

  group('the full-screen terminal', () {
    testWidgets('the SwarmBox loader until the screen came and the PTY was sized for it', (tester) async {
      await _openLens(tester, 't3');
      await tester.tap(find.byKey(const Key('open-agent-terminal')));
      await tester.pump();
      await tester.pump();
      expect(find.byType(SbStageLoader), findsOneWidget);
      expect(find.text('Reading the screen…'), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 800)); // the program's moment to redraw at its new size
      expect(find.byType(SbStageLoader), findsNothing);
      expect(find.byKey(const Key('lens-screen-text')), findsOneWidget);
    });

    testWidgets('>_ opens it: a key goes to the tab, with no step-up, and the screen is read again', (tester) async {
      final link = await _openLens(tester, 't3');
      await tester.tap(find.byKey(const Key('open-agent-terminal')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
      final reads = link.screenReads;
      await tester.tap(find.byKey(const Key('shell-key-down')));
      await tester.pumpAndSettle();
      expect(link.sends.last, ('t3', true, '{Down}'));
      expect(link.stepUps, [false]);
      expect(link.screenReads, greaterThan(reads), reason: 'the key\'s echo, read at once');
    });

    testWidgets('the box sizes the PTY to what fits, again when it changes; given back on leaving', (tester) async {
      final link = await _openLens(tester, 't3');
      await tester.tap(find.byKey(const Key('open-agent-terminal')));
      await tester.pumpAndSettle();
      final (id, cols, rows) = link.sizes.single!;
      expect(id, 't3');
      expect(cols, inInclusiveRange(40, 70), reason: 'a phone\'s width of mono 12');
      expect(rows, greaterThan(20));
      tester.view.physicalSize = const Size(844, 390) * tester.view.devicePixelRatio; // turned
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400)); // the pause before the box is told
      expect(link.sizes.last!.$2, greaterThan(cols));
      expect(link.sizes.last!.$3, lessThan(rows));
      tester.view.resetPhysicalSize();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(const Key('back')));
      await tester.pumpAndSettle();
      expect(link.sizes.last, isNull, reason: 'released');
    });

    testWidgets('in the colours the box gave: bold brightens, reverse swaps, a painted space stays', (tester) async {
      final link = TestLink()
        ..screenAs = (
          ['ok  done', r'$ ls', 'sel   '],
          [
            [const ScreenRun(at: 0, len: 2, fg: 1, bold: true), const ScreenRun(at: 4, len: 4, fg: '#a6e3a1')],
            [],
            [const ScreenRun(at: 0, len: 6, inverse: true)],
          ],
        );
      await _openLens(tester, 't3', link: link);
      await tester.tap(find.byKey(const Key('open-agent-terminal')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 800));
      final spans = <TextSpan>[];
      tester.widget<Text>(find.byKey(const Key('lens-screen-text'))).textSpan!.visitChildren((s) {
        if (s is TextSpan && s.text != null) spans.add(s);
        return true;
      });
      TextSpan span(String t) => spans.firstWhere((s) => s.text == t);
      expect(span('ok').style!.color, mochaTermPalette.ansi16[9], reason: 'bold red is bright red');
      expect(span('ok').style!.fontWeight, FontWeight.w700);
      expect(span('done').style!.color, const Color(0xFFA6E3A1));
      expect(span('sel   ').style!.backgroundColor, mochaTermPalette.fg, reason: 'reversed, its spaces painted');
      expect(spans.map((s) => s.text).join(), contains(r'$ ls'));
    });

    testWidgets('a tap on the screen puts the keyboard up in the field; offline, the field keeps it', (tester) async {
      final link = await _openLens(tester, 't3');
      await tester.tap(find.byKey(const Key('open-agent-terminal')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 800));
      EditableText field() => tester.widget<EditableText>(
        find.descendant(of: find.byKey(const Key('shell-input')), matching: find.byType(EditableText)),
      );
      expect(field().focusNode.hasFocus, isFalse);
      // On the first line's prompt, not on a link of the screen.
      await tester.tapAt(tester.getTopLeft(find.byKey(const Key('lens-screen-text'))) + const Offset(4, 8));
      await tester.pump();
      expect(field().focusNode.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(find.byKey(const Key('shell-input')), 'ls');
      link.setHealth(LinkHealth.degraded);
      await tester.pump();
      expect(field().focusNode.hasFocus, isTrue, reason: 'a moment offline never closes the keyboard');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(find.byKey(const Key('shell-line')), findsOneWidget);
      expect(link.sends, isEmpty, reason: 'not sent while offline');
      expect(field().controller.text, 'ls', reason: 'kept, to send again');
    });

    testWidgets('into a blocked agent, what is typed asks for the step-up first', (tester) async {
      final stepUp = FakeStepUp();
      final link = await _openLens(tester, 't2', stepUp: stepUp);
      unawaited(
        ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
            .read(routerProvider)
            .push<void>(Routes.terminal('t2')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('shell-key-esc')));
      await tester.pumpAndSettle();
      expect(stepUp.asked, ["Send {Esc} to Backoff Cap's dialog?"]);
      expect(link.sends.last, ('t2', true, '{Esc}'));
      expect(link.stepUps.last, isTrue);
    });
  });

  testWidgets('the dock asks the sysop about this agent', (tester) async {
    final link = await _openLens(tester, 't4');
    await tester.enterText(find.byKey(const Key('dock-field')), 'what changed?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(link.box.snapshot.sysop!.goals.last.targetAgentId, 't4');
  });

  testWidgets('at 200 % text the blocked Lens does not overflow', (tester) async {
    await pumpDemoApp(tester, link: TestLink(), textScale: 2);
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.lens('t2'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
