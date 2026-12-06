import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/feedback/haptics.dart';
import 'package:swarmbox/features/agents/domain/agent_card.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show AgentState, PulseKind;

import '../../support/app_harness.dart';
import '../../support/fakes.dart';

AgentCard _card(AgentStatus status, {bool stuck = false, bool starting = false, WorkAxis? work}) => AgentCard(
  agentId: 't1',
  index: 1,
  title: 'T',
  sprite: 'claude',
  kindName: 'claude',
  isShell: false,
  status: status,
  stuck: stuck,
  starting: starting,
  work: work,
);

/// The design's box with a tab in every state a card shows (`?demo=states`).
DemoLink _gallery() => DemoLink(box: FakeBox.design(clock: () => designMoment)..addStateGallery());

Future<void> _show(WidgetTester tester, String key) async {
  await tester.scrollUntilVisible(find.byKey(Key(key)), 200, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  group('the two axes (card-status.js)', () {
    test('the agent axis: needing you wins, then stuck, then starting', () {
      expect(_card(AgentStatus.blocked, stuck: true).axis, AgentAxis.blocked);
      expect(_card(AgentStatus.error, starting: true).axis, AgentAxis.error);
      expect(_card(AgentStatus.working, stuck: true, starting: true).axis, AgentAxis.stuck);
      expect(_card(AgentStatus.idle, starting: true).axis, AgentAxis.starting);
      expect(_card(AgentStatus.unknown).axis, AgentAxis.idle);
    });

    test('the work axis: uncommitted first, then a conflict, then commits to merge, else merged', () {
      WorkKind kind({int ahead = 0, int uncommitted = 0, bool canMerge = true, int conflicts = 0}) => WorkAxis.of(
        ahead: ahead,
        uncommitted: uncommitted,
        canMerge: canMerge,
        conflicts: conflicts,
        base: 'main',
      ).kind;
      expect(kind(ahead: 2, uncommitted: 1, canMerge: false, conflicts: 1), WorkKind.changed);
      expect(kind(ahead: 2, canMerge: false, conflicts: 1), WorkKind.conflict);
      expect(kind(ahead: 2, canMerge: false), WorkKind.unmerged, reason: 'blocked for another reason is no conflict');
      expect(kind(), WorkKind.merged);
    });

    test('the next step: the agent while it needs you, its work once it is finished', () {
      const conflict = WorkAxis(WorkKind.conflict, n: 2);
      expect(_card(AgentStatus.blocked, work: conflict).nextStep, NextStep.answer);
      expect(_card(AgentStatus.error).nextStep, NextStep.readError);
      expect(_card(AgentStatus.working, work: conflict).nextStep, isNull);
      expect(_card(AgentStatus.done, work: conflict).nextStep, NextStep.resolve);
      expect(_card(AgentStatus.idle, work: conflict).nextStep, NextStep.resolve);
      expect(_card(AgentStatus.done).nextStep, NextStep.readAnswer);
      expect(_card(AgentStatus.idle).nextStep, isNull);
    });
  });

  testWidgets('a live pulse takes the working card\'s line, and goes when the turn ends', (tester) async {
    final link = await pumpDemoApp(tester);
    final onCard = find.descendant(of: find.byKey(const Key('home-agent-t1')), matching: find.text('Editing auth.py'));
    link.box.pulse('t1', PulseKind.edit, 'Editing auth.py', progress: 90);
    await tester.pumpAndSettle();
    expect(onCard, findsOneWidget);
    expect(find.text('working 90%'), findsOneWidget, reason: 'the pulse\'s progress is the newest');
    link.box.setStatus('t1', AgentState.done);
    await tester.pumpAndSettle();
    expect(onCard, findsNothing);
  });

  testWidgets('stuck? is a word like every state; its footer row explains it in a sheet that opens the agent', (
    tester,
  ) async {
    await pumpDemoApp(tester, link: _gallery());
    await _show(tester, 'home-next-tg2');
    expect(
      find.descendant(of: find.byKey(const Key('home-state-tg2')), matching: find.byType(InkWell)),
      findsNothing,
      reason: 'the state is no button of its own',
    );
    await tester.tap(find.byKey(const Key('home-next-tg2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stuck-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('stuck-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lens-title')), findsOneWidget);
    expect(find.text('Schema Migration'), findsWidgets);
  });

  group('the working card\'s line changes by a fade-through', () {
    final line = find.byKey(const Key('home-line-t1'));

    /// How opaque each line under the switch is drawn now (one FadeTransition per line it holds).
    List<double> opacities(WidgetTester tester) => [
      for (final e in find.descendant(of: line, matching: find.byType(FadeTransition)).evaluate())
        (e.widget as FadeTransition).opacity.value,
    ];

    /// A first pulse comes to the working card: pumps until its line has begun to switch (the box's event arrives a
    /// microtask later).
    Future<DemoLink> pulse(WidgetTester tester) async {
      final link = await pumpDemoApp(tester);
      // Motion on, as on most phones (the harness reduces it, which runs every transition 20 times faster).
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures();
      link.box.pulse('t1', PulseKind.test, 'pytest -q (124/142)', progress: 87);
      for (var i = 0; i < 10 && find.descendant(of: line, matching: find.byType(Text)).evaluate().length < 2; i++) {
        await tester.pump();
      }
      return link;
    }

    testWidgets('the two lines are never drawn at once', (tester) async {
      await pulse(tester);
      expect(
        find.descendant(of: line, matching: find.byType(Text)),
        findsNWidgets(2),
        reason: 'both are built',
      );
      for (var t = 0; t <= 320; t += 16) {
        expect(opacities(tester).where((o) => o > 0).length, lessThanOrEqualTo(1), reason: 'at $t ms');
        await tester.pump(const Duration(milliseconds: 16));
      }
    });

    testWidgets('a pulse\'s tick changes its text with no switch at all', (tester) async {
      final link = await pulse(tester);
      await tester.pump(const Duration(milliseconds: 400)); // the first switch is over
      link.box.pulse('t1', PulseKind.test, 'pytest -q (129/142)', progress: 91);
      await tester.pump();
      expect(find.descendant(of: line, matching: find.byType(Text)), findsOneWidget);
    });

    testWidgets('golden mid-switch: no garbled glyphs', (tester) async {
      await pulse(tester);
      await tester.pump(const Duration(milliseconds: 120));
      await expectLater(
        find.byKey(const Key('home-agent-t1')),
        matchesGoldenFile('../goldens/card_switching.mocha.png'),
      );
    });
  });

  testWidgets('a tap on the next step does it: a blocked card opens its Lens with the dialog', (tester) async {
    await pumpDemoApp(tester);
    await _show(tester, 'home-next-t2');
    await tester.tap(find.byKey(const Key('home-next-t2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lens-title')), findsOneWidget);
    expect(find.text('Backoff Cap'), findsWidgets);
  });

  testWidgets('a tab that comes to need you, with the app in front, is felt as a notification; working on is not', (
    tester,
  ) async {
    final haptics = RecordingHaptics();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final link = await pumpDemoApp(tester, overrides: [hapticEngineProvider.overrideWithValue(haptics)]);
    link.box.setStatus('t1', AgentState.working, progress: 95);
    await tester.pumpAndSettle();
    expect(haptics.played, isEmpty);
    link.box.setStatus('t1', AgentState.error, message: 'tests crashed');
    await tester.pumpAndSettle();
    expect(haptics.played, [SbHaptic.notify]);
  });

  group('a golden per state', () {
    for (final (state, key) in [
      ('starting', 'home-agent-tg1'),
      ('working', 'home-agent-t1'),
      ('blocked', 'home-agent-t2'),
      ('error', 'home-agent-tg3'),
      ('stuck', 'home-agent-tg2'),
      ('done', 'home-agent-t4'),
      ('idle', 'home-agent-t3'),
      ('background', 'home-agent-tg4'),
      ('changed', 'work-wt_docs-refresh'),
      ('unmerged', 'work-wt_retry-jitter'),
      ('conflict', 'work-wt_rate-window'),
    ]) {
      testWidgets(state, (tester) async {
        await pumpDemoApp(tester, link: _gallery());
        await _show(tester, key);
        // The card, or the worktree's row around its chip: each is its own layer.
        await expectLater(find.byKey(Key(key)), matchesGoldenFile('../goldens/card_$state.mocha.png'));
      });
    }
  });
}
