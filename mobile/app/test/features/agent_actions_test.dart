import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/features/agents/application/agent_facts.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

Agent? _agent(TestLink link, String id) => link.snapshot.agents.where((a) => a.agentId == id).firstOrNull;

Future<TestLink> _home(WidgetTester tester, {LinkHealth health = LinkHealth.live}) async {
  final link = TestLink(health: health);
  await pumpDemoApp(tester, link: link);
  return link;
}

/// Drags agent [id]'s card sideways by [dx] (negative: towards the start edge, showing the trailing actions).
Future<void> _swipe(WidgetTester tester, String id, double dx) async {
  await tester.drag(find.byKey(Key('home-agent-$id')), Offset(dx, 0));
  await tester.pumpAndSettle();
}

Future<void> _longPress(WidgetTester tester, String id) async {
  await tester.longPress(find.byKey(Key('home-agent-$id')));
  await tester.pumpAndSettle();
}

void main() {
  group('swipe actions on a home card', () {
    testWidgets('a short trailing swipe leaves Interrupt and Close open; Interrupt interrupts', (tester) async {
      final link = await _home(tester);
      expect(_agent(link, 't1')!.state, AgentState.working);
      await _swipe(tester, 't1', -150);
      expect(find.byKey(const Key('swipe-close-t1')), findsOneWidget);
      await tester.tap(find.byKey(const Key('swipe-interrupt-t1')));
      await tester.pumpAndSettle();
      expect(_agent(link, 't1')!.state, isNot(AgentState.working));
      expect(find.byKey(const Key('swipe-close-t1')), findsNothing, reason: 'the row closes after an action');
    });

    testWidgets('a full trailing swipe asks before closing; Cancel keeps the tab, Close closes it', (tester) async {
      final link = await _home(tester);
      await _swipe(tester, 't1', -340);
      expect(find.byKey(const Key('agent-close-confirm')), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(_agent(link, 't1'), isNotNull);
      await _swipe(tester, 't1', -340);
      await tester.tap(find.byKey(const Key('agent-close-yes')));
      await tester.pumpAndSettle();
      expect(_agent(link, 't1'), isNull);
    });

    testWidgets('a leading swipe offers Point, which points the sysop at the agent', (tester) async {
      await _home(tester);
      await _swipe(tester, 't2', 120);
      await tester.tap(find.byKey(const Key('swipe-point-t2')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byKey(const Key('dock-target')), matching: find.text('Backoff Cap')),
        findsOneWidget,
      );
    });

    testWidgets('a screen reader gets Point, Interrupt and Close as custom actions of the card', (tester) async {
      final handle = tester.ensureSemantics();
      await _home(tester);
      final data = tester.getSemantics(find.byKey(const Key('home-agent-t1'))).getSemanticsData();
      final labels = {
        for (final id in data.customSemanticsActionIds ?? <int>[]) CustomSemanticsAction.getAction(id)!.label,
      };
      expect(labels, containsAll(['Point at', 'Interrupt', 'Close']));
      handle.dispose();
    });
  });

  group('the context sheet', () {
    testWidgets('a long press offers every action, Close last', (tester) async {
      await _home(tester);
      await _longPress(tester, 't2');
      final order = [
        for (final a in ['point', 'open', 'rename', 'interrupt', 'copyPath', 'copyBranch', 'sharePath', 'close'])
          tester.getTopLeft(find.byKey(Key('agent-action-$a'))).dy,
      ];
      expect(order, orderedEquals([...order]..sort()));
    });

    testWidgets('what needs the box says why it cannot be used while offline', (tester) async {
      await _home(tester, health: LinkHealth.degraded);
      await _longPress(tester, 't2');
      final why = find.descendant(
        of: find.byKey(const Key('agent-action-rename')),
        matching: find.textContaining('Offline'),
      );
      expect(why, findsOneWidget);
      await tester.tap(find.byKey(const Key('agent-action-rename')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rename-sheet')), findsNothing, reason: 'a disabled item does nothing');
    });

    testWidgets('Rename: the name is selected, and the keyboard\'s Done renames', (tester) async {
      final link = await _home(tester);
      await _longPress(tester, 't2');
      await tester.tap(find.byKey(const Key('agent-action-rename')));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byKey(const Key('rename-field')));
      expect(field.controller!.selection, const TextSelection(baseOffset: 0, extentOffset: 'Backoff Cap'.length));
      await tester.enterText(find.byKey(const Key('rename-field')), 'Backoff limit');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(_agent(link, 't2')!.title, 'Backoff limit');
      expect(find.byKey(const Key('rename-sheet')), findsNothing);
    });

    testWidgets('Close confirms, saying what becomes of the work', (tester) async {
      final link = await _home(tester);
      await _longPress(tester, 't1');
      await tester.tap(find.byKey(const Key('agent-action-close')));
      await tester.pumpAndSettle();
      expect(find.textContaining('It is working'), findsOneWidget);
      expect(find.textContaining('auth-retry'), findsWidgets);
      await tester.tap(find.byKey(const Key('agent-close-yes')));
      await tester.pumpAndSettle();
      expect(_agent(link, 't1'), isNull);
    });
  });

  group('the Lens header', () {
    Future<void> openLens(WidgetTester tester) async {
      await _home(tester);
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.lens('t2'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lens-actions')));
      await tester.pumpAndSettle();
    }

    testWidgets('its icon opens the same actions, without Open', (tester) async {
      await openLens(tester);
      expect(find.byKey(const Key('agent-actions')), findsOneWidget);
      expect(find.byKey(const Key('agent-action-close')), findsOneWidget);
      expect(find.byKey(const Key('agent-action-open')), findsNothing);
    });

    testWidgets('on a tablet, an anchored menu instead of a sheet', (tester) async {
      await _home(tester);
      tester.view
        ..physicalSize = const Size(1024, 768)
        ..devicePixelRatio = 1;
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.lens('t2'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lens-actions')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('agent-actions')), findsNothing);
      expect(find.byKey(const Key('agent-action-rename')), findsOneWidget);
    });
  });

  test('what a Close leaves: parked, parked with its worktree, the worktree pending, or nothing', () {
    AgentFacts facts({required bool pinned, String? worktree}) =>
        AgentFacts(cwd: '~/x', working: false, pinned: pinned, worktreeBranch: worktree);
    expect(facts(pinned: true).closeOutcome, CloseOutcome.parked);
    expect(facts(pinned: true, worktree: 'w').closeOutcome, CloseOutcome.parkedWithWorktree);
    expect(facts(pinned: false, worktree: 'w').closeOutcome, CloseOutcome.worktreePending);
    expect(facts(pinned: false).closeOutcome, CloseOutcome.ends);
  });
}
