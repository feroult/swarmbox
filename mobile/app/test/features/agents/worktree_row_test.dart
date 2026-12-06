import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/features/agents/domain/agent_card.dart';
import 'package:swarmbox/features/agents/domain/sessions.dart';
import 'package:swarmbox/features/agents/presentation/worktree_row.dart';
import 'package:swarmbox/features/sysop/presentation/sysop_chat_screen.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../support/app_harness.dart';

/// The demo box with its state gallery (a worktree not committed, one in conflict), recording merges and goals;
/// [detailed] says whether its meta has `worktrees.detail` (the worktree's own screen).
class _Link extends DemoLink {
  _Link({this.detailed = true}) : super(box: FakeBox.design(clock: () => designMoment)..addStateGallery());

  final bool detailed;
  final merges = <String>[];
  final goals = <String>[];

  @override
  Set<String> get capabilities => {
    for (final c in super.capabilities)
      if (detailed || c != BoxCapability.worktreesDetail) c,
  };

  @override
  Future<MergeWorktreeResult> mergeWorktree(String worktreeId, {bool? squash, bool? clean}) {
    merges.add(worktreeId);
    return super.mergeWorktree(worktreeId, squash: squash, clean: clean);
  }

  @override
  Future<String?> sendGoal(String text, {String? agentHint}) {
    goals.add(text);
    return super.sendGoal(text, agentHint: agentHint);
  }
}

Future<void> _show(WidgetTester tester, Key key) async {
  await tester.scrollUntilVisible(find.byKey(key), 200, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(find.byKey(key)); // clear of the dock and the demo capsule
  await tester.pumpAndSettle();
}

WorktreeRow _row({WorkAxis? work, int ahead = 2, bool canMerge = true}) =>
    WorktreeRow(worktreeId: 'w', branch: 'b', base: 'main', ahead: ahead, canMerge: canMerge, work: work);

void main() {
  test('the trailing action follows the work: Merge clean, Resolve a conflict, none while not committed', () {
    expect(worktreeRowAction(_row(work: const WorkAxis(WorkKind.unmerged, n: 2))), WorktreeRowAction.merge);
    expect(
      worktreeRowAction(_row(work: const WorkAxis(WorkKind.conflict, n: 4), canMerge: false)),
      WorktreeRowAction.resolve,
    );
    expect(worktreeRowAction(_row(work: const WorkAxis(WorkKind.changed, n: 3))), WorktreeRowAction.none);
    expect(worktreeRowAction(_row(work: const WorkAxis(WorkKind.merged), ahead: 0)), WorktreeRowAction.none);
    expect(worktreeRowAction(_row(ahead: 3, canMerge: false)), WorktreeRowAction.none);
  });

  testWidgets('Merge opens the worktree with its merge sheet, and merges nothing by itself', (tester) async {
    final link = _Link();
    await pumpDemoApp(tester, link: link);
    await _show(tester, const Key('merge-wt_retry-jitter'));
    await tester.tap(find.byKey(const Key('merge-wt_retry-jitter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('worktree-screen')), findsOneWidget);
    expect(find.byKey(const Key('wt-merge-sheet')), findsOneWidget);
    expect(link.merges, isEmpty);
  });

  testWidgets('without the worktree screen Merge asks first; Cancel merges nothing, Merge merges', (tester) async {
    final link = _Link(detailed: false);
    await pumpDemoApp(tester, link: link);
    await _show(tester, const Key('merge-wt_retry-jitter'));
    await tester.tap(find.byKey(const Key('merge-wt_retry-jitter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wt-row-merge-confirm')), findsOneWidget);
    await tester.tapAt(const Offset(8, 8)); // the barrier
    await tester.pumpAndSettle();
    expect(link.merges, isEmpty);
    await tester.tap(find.byKey(const Key('merge-wt_retry-jitter')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wt-row-merge-ok')));
    await tester.pumpAndSettle();
    expect(link.merges, ['wt_retry-jitter']);
  });

  testWidgets('a conflict offers Resolve, not Merge, which hands it to the Sysop', (tester) async {
    final link = _Link();
    await pumpDemoApp(tester, link: link);
    await _show(tester, const Key('resolve-wt_rate-window'));
    expect(find.byKey(const Key('merge-wt_rate-window')), findsNothing);
    await tester.tap(find.byKey(const Key('resolve-wt_rate-window')));
    await tester.pumpAndSettle();
    expect(link.goals.single, contains('rate-window'));
    expect(find.byType(SysopChatScreen), findsOneWidget);
    expect(link.merges, isEmpty);
  });

  testWidgets('work not committed offers no action; the row opens the worktree', (tester) async {
    await pumpDemoApp(tester, link: _Link());
    await _show(tester, const Key('worktree-wt_docs-refresh'));
    expect(find.byKey(const Key('merge-wt_docs-refresh')), findsNothing);
    expect(find.byKey(const Key('resolve-wt_docs-refresh')), findsNothing);
    await tester.tap(find.byKey(const Key('worktree-wt_docs-refresh')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('worktree-screen')), findsOneWidget);
    expect(find.byKey(const Key('wt-merge-sheet')), findsNothing);
  });

  testWidgets('a swipe from the end edge uncovers Merge, which opens the merge sheet', (tester) async {
    await pumpDemoApp(tester, link: _Link());
    await _show(tester, const Key('worktree-wt_retry-jitter'));
    await tester.drag(find.byKey(const Key('worktree-wt_retry-jitter')), const Offset(-100, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('swipe-merge-wt_retry-jitter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wt-merge-sheet')), findsOneWidget);
  });

  testWidgets('a screen reader gets the row\'s action as a custom action', (tester) async {
    final handle = tester.ensureSemantics();
    final link = _Link();
    await pumpDemoApp(tester, link: link);
    await _show(tester, const Key('resolve-wt_rate-window'));
    final node = tester.getSemantics(find.byKey(const Key('swipe-wt-wt_rate-window')));
    final ids = node.getSemanticsData().customSemanticsActionIds ?? const <int>[];
    expect(ids, hasLength(1));
    expect(CustomSemanticsAction.getAction(ids.single), isNotNull);
    handle.dispose();
  });

  testWidgets('for a screen reader the row is one node whose tap opens the worktree, not the merge', (tester) async {
    final handle = tester.ensureSemantics();
    final link = _Link();
    await pumpDemoApp(tester, link: link);
    await _show(tester, const Key('merge-wt_retry-jitter'));
    final node = tester.getSemantics(find.byKey(const Key('swipe-wt-wt_retry-jitter')));
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(type: SemanticsAction.tap, viewId: tester.view.viewId, nodeId: node.id),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('worktree-screen')), findsOneWidget);
    expect(find.byKey(const Key('wt-merge-sheet')), findsNothing);
    expect(link.merges, isEmpty);
    handle.dispose();
  });
}
