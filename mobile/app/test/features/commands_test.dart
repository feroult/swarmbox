import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/security/step_up.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';
import '../support/links.dart';

Finder get _line => find.byKey(const Key('dock-line'));

String _lineText(WidgetTester tester) => tester.widget<Text>(_line).data!;

Future<void> _openSysopChat(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('sysop-pinned-card')));
  await tester.pumpAndSettle();
}

/// Holds Allow until it confirms.
Future<void> _holdAllow(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('decision-primary')));
  final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('decision-primary'))));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 800));
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  group('the dock\'s text (screen 04)', () {
    testWidgets('a goal with the pointed agent as its hint; the field clears', (tester) async {
      final link = await pumpDemoApp(tester);
      await tester.enterText(find.byKey(const Key('dock-field')), 'run the tests here');
      await tester.pump();
      expect(
        find.byKey(const Key('dock-send')),
        findsOneWidget,
        reason: 'Send takes Speak\'s place while there is text',
      );
      await tester.tap(find.byKey(const Key('dock-send')));
      await tester.pumpAndSettle();
      final goal = link.box.snapshot.sysop!.goals.last;
      expect((goal.text, goal.targetAgentId), ('run the tests here', 't1'));
      expect(tester.widget<TextField>(find.byKey(const Key('dock-field'))).controller!.text, isEmpty);
      expect(find.byKey(const Key('dock-speak')), findsOneWidget);
    });

    testWidgets('a refusal is said inline, and the words stay', (tester) async {
      final link = TestLink()..refuse['goal'] = 'sysop_down';
      await pumpDemoApp(tester, link: link);
      await tester.enterText(find.byKey(const Key('dock-field')), 'hello');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(_lineText(tester), 'The sysop is not running');
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.widget<TextField>(find.byKey(const Key('dock-field'))).controller!.text, 'hello');
    });

    testWidgets('the box unreachable: nothing was sent, in words', (tester) async {
      final link = TestLink()..refuse['goal'] = 'unreachable';
      await pumpDemoApp(tester, link: link);
      await tester.enterText(find.byKey(const Key('dock-field')), 'hello');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(_lineText(tester), 'The box could not be reached: nothing was sent');
    });

    testWidgets('sent with no answer in time: it may have been done, check before sending again', (tester) async {
      final link = TestLink()..refuse['goal'] = 'no_answer';
      await pumpDemoApp(tester, link: link);
      await tester.enterText(find.byKey(const Key('dock-field')), 'hello');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(_lineText(tester), 'The box did not answer in time: it may have done it. Check before you send it again');
    });

    testWidgets('Stop ends the live goal', (tester) async {
      final link = await pumpDemoApp(tester);
      await tester.tap(find.byKey(const Key('dock-stop')));
      await tester.pumpAndSettle();
      expect(link.box.snapshot.sysop!.goals.where((g) => g.isLive), isEmpty);
      expect(find.byKey(const Key('dock-stop')), findsNothing);
    });

    testWidgets('offline: the controls are disabled, and the field itself says why', (tester) async {
      await pumpDemoApp(tester, link: TestLink(health: LinkHealth.degraded));
      expect(find.byKey(const Key('dock-line')), findsNothing);
      final field = tester.widget<TextField>(find.byKey(const Key('dock-field')));
      expect(field.enabled, isFalse);
      expect(field.decoration?.hintText, "Offline: can't send");
      await _openSysopChat(tester);
      expect(
        find.descendant(of: find.byKey(const Key('held-ap_9')), matching: find.byKey(const Key('decision-footer'))),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('decision-secondary')));
      await tester.pumpAndSettle();
      expect(find.text('Allow in shop-api?'), findsOneWidget, reason: 'Cancel did nothing');
    });
  });

  group('Allow of a high risk asks the step-up first', () {
    testWidgets('a biometric that passes: allowed, with step_up', (tester) async {
      final stepUp = FakeStepUp();
      final link = TestLink();
      await pumpDemoApp(tester, link: link, stepUp: stepUp);
      await _openSysopChat(tester);
      await _holdAllow(tester);
      expect(stepUp.asked, ['Allow sudo apt-get install -y libpq-dev in shop-api?']);
      expect(link.stepUps, [true]);
      expect(find.text('Allow in shop-api?'), findsNothing);
    });

    testWidgets('a biometric cancelled: nothing is sent, and it says so', (tester) async {
      final link = TestLink();
      await pumpDemoApp(tester, link: link, stepUp: FakeStepUp(passes: false));
      await _openSysopChat(tester);
      await _holdAllow(tester);
      expect(link.stepUps, isEmpty);
      expect(find.text('Not sent: you did not confirm it'), findsOneWidget);
      expect(find.text('Allow in shop-api?'), findsOneWidget);
    });

    testWidgets('without a biometric (the web): a sheet with the exact action; Confirm allows', (tester) async {
      final link = TestLink();
      await pumpDemoApp(
        tester,
        link: link,
        stepUp: FakeStepUp(kind_: StepUpKind.confirm),
      );
      await _openSysopChat(tester);
      await _holdAllow(tester);
      expect(find.byKey(const Key('step-up-sheet')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('step-up-action')),
          matching: find.text('sudo apt-get install -y libpq-dev'),
        ),
        findsNothing,
      );
      expect(tester.widget<Text>(find.byKey(const Key('step-up-action'))).data, 'sudo apt-get install -y libpq-dev');
      await tester.tap(find.byKey(const Key('step-up-confirm')));
      await tester.pumpAndSettle();
      expect(link.stepUps, [true]);
    });

    testWidgets('the sheet cancelled: nothing is sent', (tester) async {
      final link = TestLink();
      await pumpDemoApp(
        tester,
        link: link,
        stepUp: FakeStepUp(kind_: StepUpKind.confirm),
      );
      await _openSysopChat(tester);
      await _holdAllow(tester);
      await tester.tap(find.byKey(const Key('step-up-cancel')));
      await tester.pumpAndSettle();
      expect(link.stepUps, isEmpty);
      expect(find.text('Not sent: you did not confirm it'), findsOneWidget);
    });

    testWidgets('Cancel needs no step-up', (tester) async {
      final stepUp = FakeStepUp();
      final link = TestLink();
      await pumpDemoApp(tester, link: link, stepUp: stepUp);
      await _openSysopChat(tester);
      await tester.tap(find.byKey(const Key('decision-secondary')));
      await tester.pumpAndSettle();
      expect(stepUp.asked, isEmpty);
      expect(link.stepUps, [false]);
    });

    testWidgets('a refusal is said under the buttons', (tester) async {
      final link = TestLink()..refuse['decide'] = 'approval_expired';
      await pumpDemoApp(tester, link: link);
      await _openSysopChat(tester);
      await tester.tap(find.byKey(const Key('decision-secondary')));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(const Key('decision-footer'))).data, 'It ended before your answer');
    });
  });

  group('the sysop asks (screen 03)', () {
    Future<TestLink> asked(WidgetTester tester) async {
      final link = TestLink();
      await pumpDemoApp(tester, link: link);
      await _openSysopChat(tester);
      link.box.ask(
        Question(
          questionId: 'q7',
          goalId: 'g42',
          text: 'Which shell installs libpq-dev?',
          options: const ['shop-api', 'podman'],
          state: QuestionState.pending,
          deadline: designMoment.add(const Duration(minutes: 4, seconds: 12)),
        ),
      );
      await tester.pumpAndSettle();
      return link;
    }

    for (final flavor in SbFlavor.values) {
      testWidgets('screen 03 in place, in ${flavor.label}; Inbox counts it', (tester) async {
        final link = TestLink();
        await pumpDemoApp(tester, link: link, flavor: flavor);
        await _openSysopChat(tester);
        link.box.ask(
          Question(
            questionId: 'q7',
            goalId: 'g42',
            text: 'Which shell installs libpq-dev?',
            options: const ['shop-api', 'podman'],
            state: QuestionState.pending,
            deadline: designMoment.add(const Duration(minutes: 4, seconds: 12)),
          ),
        );
        await tester.pumpAndSettle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sysop_asks.${flavor.name}.png'));
        await tester.tap(find.byKey(const Key('back')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('to-inbox')));
        await tester.pumpAndSettle();
        expect(find.text('Which shell installs libpq-dev?'), findsOneWidget);
      });
    }

    testWidgets('its question, its time, its options', (tester) async {
      await asked(tester);
      expect(find.text('Which shell installs libpq-dev?'), findsOneWidget);
      expect(find.text('4:12'), findsOneWidget);
      expect(find.text('podman'), findsOneWidget);
    });

    testWidgets('answered by an option', (tester) async {
      final link = await asked(tester);
      await tester.ensureVisible(find.byKey(const Key('option-1')));
      await tester.tap(find.byKey(const Key('option-1')));
      await tester.pumpAndSettle();
      expect(link.box.snapshot.pending.questions, isEmpty);
      expect(find.text('Which shell installs libpq-dev?'), findsNothing);
    });

    testWidgets('answered in words', (tester) async {
      final link = await asked(tester);
      await tester.ensureVisible(find.byKey(const Key('answer-words')));
      await tester.enterText(find.byKey(const Key('answer-words')), 'a new shell');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(link.box.snapshot.pending.questions, isEmpty);
    });
  });

  testWidgets('at 200 % text the question and the dock do not overflow', (tester) async {
    final link = TestLink();
    await pumpDemoApp(tester, link: link, textScale: 2);
    await _openSysopChat(tester);
    link.box.ask(
      const Question(
        questionId: 'q7',
        goalId: 'g42',
        text: 'Which shell installs libpq-dev?',
        options: ['shop-api', 'podman'],
        state: QuestionState.pending,
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('dock-field')), 'a long goal to see the Send button at large text');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
