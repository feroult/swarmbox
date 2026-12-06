import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/features/agents/domain/agent_card.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show AgentState, PulseKind;

import '../../support/app_harness.dart';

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

  testWidgets('a tap on stuck? explains it in a sheet, whose button opens the agent', (tester) async {
    await pumpDemoApp(tester, link: _gallery());
    await _show(tester, 'home-state-tg2');
    await tester.tap(find.byKey(const Key('home-state-tg2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stuck-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('stuck-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lens-title')), findsOneWidget);
    expect(find.text('Schema Migration'), findsWidgets);
  });

  testWidgets('a tap on the next step does it: a blocked card opens its Lens with the dialog', (tester) async {
    await pumpDemoApp(tester);
    await _show(tester, 'home-next-t2');
    await tester.tap(find.byKey(const Key('home-next-t2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lens-title')), findsOneWidget);
    expect(find.text('Backoff Cap'), findsWidgets);
  });

  testWidgets('a tab that comes to need you, with the app in front, gives a haptic; going on working does not', (
    tester,
  ) async {
    final haptics = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final link = await pumpDemoApp(tester);
    link.box.setStatus('t1', AgentState.working, progress: 95);
    await tester.pumpAndSettle();
    expect(haptics, isEmpty);
    link.box.setStatus('t1', AgentState.error, message: 'tests crashed');
    await tester.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.heavyImpact']);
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
