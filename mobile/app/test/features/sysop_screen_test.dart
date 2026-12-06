import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/l10n/generated/app_localizations_en.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart'
    show AgentState, AgentSummary, SummaryAttention, SummaryTrigger;
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

void main() {
  testWidgets('the head: cube, box name, live agent/shell counts, demo badge, quiet Inbox pill', (tester) async {
    await pumpDemoApp(tester);
    expect(find.byType(SbCubeMark), findsOneWidget);
    expect(find.text('devbox'), findsOneWidget);
    expect(find.byKey(const Key('head-sub')), findsOneWidget);
    expect(find.byKey(const Key('to-inbox')), findsOneWidget);
    expect(find.byKey(const Key('to-new-session')), findsOneWidget);
  });

  testWidgets('Inbox pill counts what needs you and updates live', (tester) async {
    final link = await pumpDemoApp(tester);
    Text badge() => tester.widget<Text>(
      find.descendant(of: find.byKey(const Key('to-inbox')), matching: find.byKey(const Key('needs-you'))),
    );
    expect(badge().data, '3');
    link.box.setStatus('t2', AgentState.working);
    await tester.pumpAndSettle();
    expect(badge().data, '2');
  });

  testWidgets('Home shows pinned Sysop card, grouped agents, and expandable Shells/Parked row', (tester) async {
    await pumpDemoApp(tester);
    expect(find.byKey(const Key('sysop-pinned-card')), findsOneWidget);
    for (final id in ['t1', 't2', 't3', 't4']) {
      expect(find.byKey(Key('home-agent-$id'), skipOffstage: false), findsOneWidget);
    }
    // Plain shell t5 starts folded under Shells · Parked
    expect(find.byKey(const Key('home-shell-t5')), findsNothing);
    await tester.drag(find.byKey(const Key('home-list')), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('toggle-shells')));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const Key('home-list')), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-shell-t5')), findsOneWidget);
  });

  testWidgets('the Sysop card\'s header is a sentence that counts the agents it watches, as a screen reader hears it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpDemoApp(tester);
    final words = AppLocalizationsEn().operatorWatching(4);
    expect(tester.widget<Text>(find.byKey(const Key('sysop-card-watching'))).data, words);
    expect(find.semantics.byLabel(RegExp(RegExp.escape(words))), findsOne);
    handle.dispose();
  });

  testWidgets('the Shells/Parked row is one button with its state, opened by the semantics tap and by its far edge', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpDemoApp(tester);
    await tester.drag(find.byKey(const Key('home-list')), const Offset(0, -400));
    await tester.pumpAndSettle();
    final row = find.byKey(const Key('toggle-shells-semantics'));
    expect(
      tester.getSemantics(row),
      isSemantics(isButton: true, hasExpandedState: true, isExpanded: false, hasTapAction: true),
    );
    tester.semantics.tap(find.semantics.byLabel(RegExp(r'^Shells')));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(row), isSemantics(isButton: true, hasExpandedState: true, isExpanded: true));
    // Folded again from the chevron's end of the row, far from the words.
    final box = tester.getRect(find.byKey(const Key('toggle-shells')));
    await tester.tapAt(Offset(box.right - 6, box.center.dy));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(row), isSemantics(isButton: true, hasExpandedState: true, isExpanded: false));
    handle.dispose();
  });

  testWidgets('tapping pinned Sysop card opens full-screen Sysop conversation with held action', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('sysop-pinned-card')));
    await tester.pumpAndSettle();
    final time = DateFormat.Hm('en').format(DateTime.utc(2026, 11, 30, 9, 41).toLocal());
    expect(find.text('Fix the failing auth test and get the build green'), findsOneWidget);
    expect(find.text('voice · Auth Retry Fix · $time'), findsOneWidget);
    expect(find.text('run shop-api · waiting for you'), findsOneWidget);
    expect(find.text('Allow in shop-api?'), findsOneWidget);
    expect(find.text('0:47'), findsOneWidget);
    expect(find.text('sudo apt-get install -y libpq-dev'), findsOneWidget);
  });

  testWidgets('a tap on an agent row opens its Lens; Back returns to Home', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('home-agent-t2')));
    await tester.pumpAndSettle();
    expect(find.text('Backoff Cap'), findsOneWidget);
    await tester.tap(find.byKey(const Key('back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('head-title')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('dock-target')), matching: find.text('Auth Retry Fix')),
      findsOneWidget,
      reason: 'opening is not pointing: the live goal\'s target stays',
    );
  });

  testWidgets('a long press points the sysop at an agent; again stops; tapping the chip clears it', (tester) async {
    await pumpDemoApp(tester);
    Finder target(String name) => find.descendant(of: find.byKey(const Key('dock-target')), matching: find.text(name));
    expect(target('Auth Retry Fix'), findsOneWidget);
    await tester.longPress(find.byKey(const Key('home-agent-t2')));
    await tester.pumpAndSettle();
    expect(find.text('Point the sysop at it'), findsOneWidget);
    await tester.tap(find.byKey(const Key('agent-action-point')));
    await tester.pumpAndSettle();
    expect(target('Backoff Cap'), findsOneWidget);
    await tester.longPress(find.byKey(const Key('home-agent-t2')));
    await tester.pumpAndSettle();
    expect(find.text('Stop pointing at it'), findsOneWidget);
    await tester.tap(find.byKey(const Key('agent-action-point')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dock-target')), findsNothing);
    await tester.longPress(find.byKey(const Key('home-agent-t1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agent-action-point')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dock-target')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dock-target')), findsNothing);
  });

  testWidgets('a screen reader: an agent row opens on tap and exposes Point at action', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpDemoApp(tester);
    final row = find.semantics.byLabel(RegExp('^Backoff Cap, agy'));
    tester.semantics.customAction(row, const CustomSemanticsAction(label: 'Point at'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byKey(const Key('dock-target')), matching: find.text('Backoff Cap')),
      findsOneWidget,
    );
    tester.semantics.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Backoff Cap'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('New session sheet opens from + button and supports switching to Shell', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('to-new-session')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-session-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('new-session-agent')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-session-agent-claude')), findsOneWidget);
    await tester.tap(find.byKey(const Key('new-session-agent-shell')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-session-submit')), findsOneWidget);
  });

  testWidgets('Inbox sheet shows held actions and blocked agents', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('to-inbox')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('inbox-sheet'));
    expect(sheet, findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('Allow in shop-api?')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.text('Backoff Cap')), findsOneWidget);
  });

  testWidgets('Allow, held, lets it happen in Sysop chat; tapped says Hold to allow', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('sysop-pinned-card')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('decision-primary')));
    await tester.pump();
    expect(find.descendant(of: find.byType(SnackBar), matching: find.text('Hold to allow')), findsOneWidget);
    expect(find.text('Allow in shop-api?'), findsOneWidget);

    final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('decision-primary'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Allow in shop-api?'), findsNothing);
  });

  testWidgets('Deny stops the held action', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('sysop-pinned-card')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('decision-secondary')));
    await tester.pumpAndSettle();
    expect(find.text('Allow in shop-api?'), findsNothing);
  });

  testWidgets('it follows the box: a tab that starts working updates live counts', (tester) async {
    final link = await pumpDemoApp(tester);
    expect(find.textContaining('2 busy', findRichText: true), findsOneWidget);
    link.box.setStatus('t4', AgentState.working, message: 'writing the plan');
    await tester.pumpAndSettle();
    expect(find.textContaining('3 busy', findRichText: true), findsOneWidget);
  });

  testWidgets('at 200 % text nothing overflows', (tester) async {
    await pumpDemoApp(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('devbox'), findsOneWidget);
  });

  for (final flavor in SbFlavor.values) {
    testWidgets('screen 04 in ${flavor.label}', (tester) async {
      await pumpDemoApp(tester, flavor: flavor);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sysop_home.${flavor.name}.png'));
    });
  }

  group('the sysop\'s summaries (sysop-first-design §5)', () {
    AgentSummary summary(String text, SummaryAttention attention, {int minutes = 1}) => AgentSummary(
      text: text,
      attention: attention,
      at: designMoment.add(Duration(minutes: minutes)),
      trigger: SummaryTrigger.turn,
      state: AgentState.idle,
      prompt: 1,
    );

    testWidgets('one that needs you arrives: appears in Sysop conversation and taps open the agent', (tester) async {
      final link = await pumpDemoApp(tester);
      await tester.tap(find.byKey(const Key('sysop-pinned-card')));
      await tester.pumpAndSettle();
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
      expect(find.text('App Flutter UX'), findsOneWidget);
    });

    testWidgets('failed and review make lines in Sysop conversation; none does not', (tester) async {
      final link = await pumpDemoApp(tester);
      await tester.tap(find.byKey(const Key('sysop-pinned-card')));
      await tester.pumpAndSettle();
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
