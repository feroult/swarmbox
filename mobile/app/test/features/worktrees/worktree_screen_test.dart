import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/features/notifications/application/notification_prefs_provider.dart';
import 'package:swarmbox/features/notifications/data/notification_driver.dart';
import 'package:swarmbox/features/notifications/domain/notification_item.dart';
import 'package:swarmbox/features/sysop/presentation/sysop_chat_screen.dart';
import 'package:swarmbox/features/worktrees/application/worktree_provider.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../support/app_harness.dart';
import '../../support/fakes.dart';

/// The demo box, recording the worktree commands the screen sends, on a clock the test moves; [detailed] says whether
/// its meta has `worktrees.detail`, [syncRefusal] refuses a sync.
class _Link extends DemoLink {
  _Link({this.detailed = true, this.syncRefusal}) : super(box: FakeBox.design(clock: () => _now));

  static DateTime _now = designMoment;

  final bool detailed;
  final LinkRefusal? syncRefusal;
  final merges = <(String, bool?, bool?)>[];
  final removes = <(String, bool)>[];
  final goals = <String>[];

  @override
  Set<String> get capabilities => {
    for (final c in super.capabilities)
      if (detailed || c != BoxCapability.worktreesDetail) c,
  };

  @override
  Future<MergeWorktreeResult> mergeWorktree(String worktreeId, {bool? squash, bool? clean}) {
    merges.add((worktreeId, squash, clean));
    return super.mergeWorktree(worktreeId, squash: squash, clean: clean);
  }

  @override
  Future<void> removeWorktree(String worktreeId, {bool force = false}) {
    removes.add((worktreeId, force));
    return super.removeWorktree(worktreeId, force: force);
  }

  @override
  Future<SyncWorktreeResult> syncWorktree(String worktreeId, {bool rebase = false}) async {
    if (syncRefusal != null) throw syncRefusal!;
    return super.syncWorktree(worktreeId, rebase: rebase);
  }

  @override
  Future<String?> sendGoal(String text, {String? agentHint}) {
    goals.add(text);
    return super.sendGoal(text, agentHint: agentHint);
  }
}

class _Driver implements NotificationDriver {
  final shown = <NotificationItem>[];

  @override
  bool get isWeb => false;

  @override
  bool get canOpenSystemSettings => false;

  @override
  Future<void> init(NotificationActionHandler onAction) async {}

  @override
  Future<NotificationPermission> checkPermission() async => NotificationPermission.granted;

  @override
  Future<NotificationPermission> requestPermission() async => NotificationPermission.granted;

  @override
  Future<void> openSystemSettings() async {}

  @override
  Future<void> show(NotificationItem item, {required String denyLabel, required String allowLabel}) async =>
      shown.add(item);

  @override
  Future<void> showTest({required String title, required String body}) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  void dispose() {}
}

GoRouter _router(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);

Future<_Link> _open(WidgetTester tester, String worktreeId, {_Link? link, FakeStepUp? stepUp}) async {
  final box = link ?? _Link();
  await pumpDemoApp(tester, link: box, stepUp: stepUp);
  _router(tester).go(Routes.worktree(worktreeId));
  await tester.pumpAndSettle();
  return box;
}

void main() {
  setUp(() => _Link._now = designMoment);

  testWidgets('a worktree row on home opens its screen', (tester) async {
    await pumpDemoApp(tester, link: _Link());
    await tester.ensureVisible(find.byKey(const Key('worktree-wt_retry-jitter')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('worktree-wt_retry-jitter')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('worktree-screen')), findsOneWidget);
    expect(find.text('retry-jitter'), findsOneWidget);
  });

  testWidgets('without the detail capability the row does not open a screen', (tester) async {
    await pumpDemoApp(tester, link: _Link(detailed: false));
    expect(find.byKey(const Key('worktree-wt_retry-jitter')), findsNothing);
    expect(find.byKey(const Key('merge-wt_retry-jitter')), findsOneWidget);
  });

  testWidgets('Merge opens its options, confirms Close & remove, merges and goes back', (tester) async {
    final link = await _open(tester, 'wt_retry-jitter');
    await tester.tap(find.byKey(const Key('wt-merge')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wt-merge-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('wt-squash')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wt-merge-go')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wt-merge-confirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('wt-merge-confirm-ok')));
    await tester.pumpAndSettle();
    expect(link.merges, [('wt_retry-jitter', true, true)]);
    expect(find.byKey(const Key('worktree-screen')), findsNothing);
  });

  testWidgets('with uncommitted files Close & remove is off and the merge keeps the worktree', (tester) async {
    final link = await _open(tester, 'wt_auth-retry');
    expect(find.byKey(const Key('wt-chip-changed')), findsOneWidget);
    await tester.tap(find.byKey(const Key('wt-merge')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wt-merge-go')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wt-merge-confirm')), findsNothing);
    expect(link.merges, [('wt_auth-retry', false, false)]);
    expect(find.byKey(const Key('worktree-screen')), findsOneWidget);
  });

  testWidgets('a conflict offers Resolve with the Sysop, which hands it over with its files', (tester) async {
    final link = await _open(tester, 'wt_backoff-cap');
    expect(find.byKey(const Key('wt-conflict')), findsOneWidget);
    expect(find.byKey(const Key('wt-merge')), findsNothing);
    await tester.tap(find.byKey(const Key('wt-resolve')));
    await tester.pumpAndSettle();
    expect(link.goals.single, contains('src/payments/retry.py'));
    expect(find.byType(SysopChatScreen), findsOneWidget);
  });

  testWidgets('a dirty main checkout offers no merge and says why', (tester) async {
    await _open(tester, 'wt_wt-0340');
    expect(find.byKey(const Key('wt-merge')), findsNothing);
    expect(find.byKey(const Key('wt-no-merge')), findsOneWidget);
  });

  testWidgets('a file pushes its diff, and the next arrow shows the next file', (tester) async {
    await _open(tester, 'wt_retry-jitter');
    await tester.tap(find.byKey(const Key('wt-file-src/payments/retry.py')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wt-diff-lines')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('wt-diff-title'))).data, 'retry.py');
    await tester.tap(find.byKey(const Key('wt-diff-next')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('wt-diff-title'))).data, 'test_retry.py');
  });

  testWidgets('the wrap toggle lets long lines scroll sideways', (tester) async {
    await _open(tester, 'wt_retry-jitter');
    await tester.tap(find.byKey(const Key('wt-file-src/payments/retry.py')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wt-diff-sideways')), findsNothing);
    await tester.tap(find.byKey(const Key('wt-diff-wrap')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wt-diff-sideways')), findsOneWidget);
  });

  testWidgets('Push shows its steps in a sheet until it is pushed', (tester) async {
    WorktreePushNotifier.every = const Duration(milliseconds: 100);
    addTearDown(() => WorktreePushNotifier.every = const Duration(seconds: 1));
    await _open(tester, 'wt_retry-jitter');
    await tester.tap(find.byKey(const Key('wt-push')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('wt-push-sheet')), findsOneWidget);
    expect(find.text('Hide'), findsOneWidget);
    _Link._now = designMoment.add(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Pushed 2 commits'), findsOneWidget);
  });

  testWidgets('a push that ends in the background is told by a notification that opens the worktree', (tester) async {
    WorktreePushNotifier.every = const Duration(milliseconds: 100);
    addTearDown(() => WorktreePushNotifier.every = const Duration(seconds: 1));
    final driver = _Driver();
    final link = _Link();
    await pumpDemoApp(tester, link: link, overrides: [notificationDriverProvider.overrideWithValue(driver)]);
    _router(tester).go(Routes.worktree('wt_retry-jitter'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wt-push')));
    await tester.pump(const Duration(milliseconds: 300));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    _Link._now = designMoment.add(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(driver.shown.single.title, 'Pushed main');
    expect(driver.shown.single.route, Routes.worktree('wt_retry-jitter'));
  });

  testWidgets('Remove says what is lost, asks the step-up, removes with force and goes back', (tester) async {
    final stepUp = FakeStepUp();
    final link = await _open(tester, 'wt_wt-0340', stepUp: stepUp);
    await tester.ensureVisible(find.byKey(const Key('wt-remove')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wt-remove')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wt-remove-confirm')), findsOneWidget);
    expect(find.textContaining('3 commits not in main'), findsOneWidget);
    await tester.tap(find.byKey(const Key('wt-remove-ok')));
    await tester.pumpAndSettle();
    expect(stepUp.asked, hasLength(1));
    expect(link.removes, [('wt_wt-0340', true)]);
    expect(find.byKey(const Key('worktree-screen')), findsNothing);
  });

  testWidgets('a step-up that fails sends no remove', (tester) async {
    final stepUp = FakeStepUp(passes: false);
    final link = await _open(tester, 'wt_wt-0340', stepUp: stepUp);
    await tester.ensureVisible(find.byKey(const Key('wt-remove')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wt-remove')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wt-remove-ok')));
    await tester.pumpAndSettle();
    expect(link.removes, isEmpty);
    expect(find.byKey(const Key('worktree-screen')), findsOneWidget);
  });

  testWidgets('Sync is in the menu, and a refusal is said in words', (tester) async {
    await _open(tester, 'wt_auth-retry', link: _Link(syncRefusal: const LinkRefusal('dirty_worktree', 'x')));
    await tester.tap(find.byKey(const Key('wt-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wt-menu-sync')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wt-sync-merge')));
    await tester.pumpAndSettle();
    expect(find.text('It has uncommitted files'), findsOneWidget);
  });

  testWidgets('a sync that would conflict offers the Sysop', (tester) async {
    await _open(tester, 'wt_backoff-cap');
    await tester.tap(find.byKey(const Key('wt-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wt-menu-sync')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wt-sync-rebase')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wt-sync-conflict')), findsOneWidget);
  });

  testWidgets('a worktree the box no longer has says it is gone', (tester) async {
    await _open(tester, 'wt_nope');
    expect(find.text('This worktree is gone'), findsOneWidget);
  });
}
