import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

void main() {
  testWidgets('a repository head reads one sentence, and a tap on it is a button that opens its sheet', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpDemoApp(tester);
    final head = tester.getSemantics(find.byKey(const Key('group-shop-api')));
    expect(head.label, 'shop-api: 3 agents, context ready, written 2 hours ago, 2 commits to push');
    expect(head.hint, isNotEmpty);
    expect(head.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('the chevron folds the group; the head then counts what it hides', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpDemoApp(tester);
    final fold = find.byKey(const Key('fold-shop-api'));
    expect(tester.getSemantics(fold), isSemantics(isButton: true, hasExpandedState: true, isExpanded: true));
    await tester.tap(fold);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-agent-t1')), findsNothing);
    expect(find.byKey(const Key('repo-sheet-shop-api')), findsNothing);
    expect(find.text('3 agents'), findsOneWidget);
    expect(tester.getSemantics(fold), isSemantics(isButton: true, hasExpandedState: true, isExpanded: false));
    handle.dispose();
  });

  testWidgets('the sheet: main status and context, New agent here opens New agent in the repository', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('group-shop-api')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('repo-sheet-shop-api')), findsOneWidget);
    expect(find.byKey(const Key('repo-sheet-main')), findsOneWidget);
    expect(find.byKey(const Key('repo-sheet-context')), findsOneWidget);
    await tester.tap(find.byKey(const Key('repo-sheet-new-agent')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('repo-sheet-shop-api')), findsNothing);
    expect(find.byKey(const Key('new-session-sheet')), findsOneWidget);
  });

  testWidgets('Browse files opens the folder browser at the repository', (tester) async {
    await pumpDemoApp(tester);
    await tester.tap(find.byKey(const Key('group-shop-api')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('repo-sheet-browse')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('repo-sheet-shop-api')), findsNothing);
    expect(find.byKey(const Key('folder-screen')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('folder-title')).last).data, 'shop-api');
    expect(find.text('README.md'), findsOneWidget);
  });

  testWidgets('Merge all asks first, then gives the sysop a goal naming the worktrees and shows its conversation', (
    tester,
  ) async {
    final link = TestLink();
    await pumpDemoApp(tester, link: link);
    await tester.tap(find.byKey(const Key('group-shop-api')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('repo-sheet-merge-all')));
    await tester.pumpAndSettle();
    expect(link.goals, isEmpty);
    await tester.tap(find.byKey(const Key('repo-merge-all-confirm')));
    await tester.pumpAndSettle();
    final branches = link.box.snapshot.worktrees.map((w) => w.branch);
    expect(link.goals.single.$1, allOf([for (final b in branches) contains(b)]));
    expect(find.byKey(const Key('sysop-pinned-card')), findsNothing);
  });

  testWidgets('a repository with nothing waiting offers no Merge all', (tester) async {
    await pumpDemoApp(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('group-swarmbox')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Clear of the dock at the bottom: the cards above it are taller with their next steps.
    await tester.ensureVisible(find.byKey(const Key('group-swarmbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-swarmbox')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('repo-sheet-swarmbox')), findsOneWidget);
    expect(find.byKey(const Key('repo-sheet-merge-all')), findsNothing);
  });
}
