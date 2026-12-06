import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/feedback/haptics.dart';
import 'package:swarmbox/features/agents/domain/repo_context.dart';
import 'package:swarmbox/features/agents/domain/sessions.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';
import '../support/links.dart';

const _shopApi = 'f_3a9c1e07b2d4f611';

/// A demo box whose clock the test moves, so a rewrite's few seconds pass.
final class _Clock {
  DateTime now = designMoment;
}

/// A link whose box has written no context yet for any repository.
final class _NoContextLink extends TestLink {
  final List<String> rewrites = [];

  @override
  Future<RepoContextDetail> repoContext(String repoId) async =>
      throw const LinkRefusal('no_context', 'the sysop has written none');

  @override
  Future<void> rewriteRepoContext(String repoId) async => rewrites.add(repoId);
}

Future<RecordingHaptics> _pump(WidgetTester tester, TestLink link) async {
  final felt = RecordingHaptics();
  await pumpDemoApp(tester, link: link, overrides: [hapticEngineProvider.overrideWithValue(felt)]);
  return felt;
}

void _go(WidgetTester tester, String path) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('group-shop-api')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the repo sheet\'s context row pushes the viewer, which draws the context as Markdown', (tester) async {
    await _pump(tester, TestLink());
    await _openSheet(tester);
    await tester.tap(find.byKey(const Key('repo-sheet-context')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('repo-sheet-shop-api')), findsNothing);
    expect(find.byKey(const Key('repo-context-screen')), findsOneWidget);
    expect(find.byKey(const Key('markdown')), findsOneWidget);
    expect(find.byKey(const Key('ctx-facts')), findsOneWidget);
    expect(find.byKey(const Key('ctx-rewrite')), findsOneWidget);
  });

  testWidgets('without repos.context the row only says the state and opens nothing', (tester) async {
    final link = TestLink(only: FakeBox.design().meta.capabilities.difference({BoxCapability.reposContext}));
    await _pump(tester, link);
    await _openSheet(tester);
    await tester.tap(find.byKey(const Key('repo-sheet-context')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('repo-context-screen')), findsNothing);
    expect(find.byKey(const Key('repo-sheet-shop-api')), findsOneWidget);
  });

  testWidgets('Rewrite asks first; Cancel writes nothing', (tester) async {
    final clock = _Clock();
    final link = TestLink(box: FakeBox.design(clock: () => clock.now));
    await _pump(tester, link);
    _go(tester, Routes.repoContext(_shopApi));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ctx-rewrite')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ctx-rewrite-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ctx-rewrite-cancel')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ctx-writing')), findsNothing);
    final folder = link.box.snapshot.folders.firstWhere((f) => f.folderId == _shopApi);
    expect(folder.context?.state, RepoContextState.ready);
  });

  testWidgets('a confirmed rewrite shows its progress, then the new context with a haptic', (tester) async {
    final clock = _Clock();
    final link = TestLink(box: FakeBox.design(clock: () => clock.now));
    final felt = await _pump(tester, link);
    _go(tester, Routes.repoContext(_shopApi));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ctx-rewrite')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ctx-rewrite-confirm')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('ctx-writing')), findsOneWidget);
    expect(find.byKey(const Key('ctx-rewrite')), findsNothing);
    expect(felt.played, [SbHaptic.medium]);

    clock.now = clock.now.add(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('ctx-writing')), findsNothing);
    expect(find.byKey(const Key('ctx-rewrite')), findsOneWidget);
    expect(felt.played, [SbHaptic.medium, SbHaptic.notify]);
    await tester.pumpAndSettle(const Duration(seconds: 4));
  });

  testWidgets('a repository with no context yet: an empty state and Write the context', (tester) async {
    final link = _NoContextLink();
    await _pump(tester, link);
    _go(tester, Routes.repoContext(_shopApi));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ctx-none')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ctx-rewrite')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ctx-rewrite-confirm')));
    await tester.pump();
    expect(link.rewrites, [_shopApi]);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('ctx-writing')), findsOneWidget);
  });

  group('rewriteOutcome', () {
    final before = RepoContextView(name: 'shop', mark: RepoContextMark.ready, writtenAt: DateTime.utc(2026, 1, 1));

    test('the same context is still running', () {
      expect(rewriteOutcome(before, before, sawWriting: false), isNull);
      expect(rewriteOutcome(before, null, sawWriting: false), isNull);
    });

    test('a context written since is done', () {
      final now = RepoContextView(name: 'shop', mark: RepoContextMark.ready, writtenAt: DateTime.utc(2026, 1, 2));
      expect(rewriteOutcome(before, now, sawWriting: false), RewritePhase.done);
      expect(rewriteOutcome(null, now, sawWriting: false), RewritePhase.done);
    });

    test('a failure after writing, or a new error, is a failed rewrite', () {
      const failed = RepoContextView(name: 'shop', mark: RepoContextMark.failed, error: 'no answer');
      expect(rewriteOutcome(before, failed, sawWriting: true), RewritePhase.failed);
      expect(rewriteOutcome(before, failed, sawWriting: false), RewritePhase.failed);
      expect(rewriteOutcome(failed, failed, sawWriting: false), isNull, reason: 'the old failure, not yet a new one');
    });
  });
}
