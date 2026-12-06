import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/feedback/haptics.dart';
import 'package:swarmbox/core/storage/local_cache.dart';
import 'package:swarmbox/features/notifications/application/notification_mapper.dart';
import 'package:swarmbox/features/notifications/application/notification_prefs_provider.dart';
import 'package:swarmbox/features/notifications/data/notification_driver.dart';
import 'package:swarmbox/features/notifications/domain/notification_item.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';
import '../support/links.dart';

const _strings = NotificationStrings(
  approvalTitle: 'Approval needed',
  approvalForAgentTitle: _approvalForAgent,
  questionTitle: 'Sysop asks',
  blockedTitle: _blockedTitle,
  blockedFallbackBody: 'Waiting for permission',
  goalFinishedTitle: 'Goal finished',
  goalFailedTitle: 'Goal failed',
  sysopNoticeTitle: _sysopNoticeTitle,
  denyLabel: 'Deny',
  allowLabel: 'Allow',
);

String _approvalForAgent(String agent) => 'Approval needed · $agent';
String _blockedTitle(String agent) => '$agent needs you';
String _sysopNoticeTitle(String box) => '$box · Sysop';

final class _FakeNotificationDriver implements NotificationDriver {
  _FakeNotificationDriver({this.permission = NotificationPermission.notDetermined, this.canOpenSystemSettings = true});

  NotificationPermission permission;
  @override
  final bool canOpenSystemSettings;
  @override
  bool get isWeb => false;

  NotificationActionHandler? onAction;
  int initCalls = 0;
  int requestCalls = 0;
  int openSettingsCalls = 0;
  final List<NotificationItem> shown = [];
  final List<String> tests = [];
  final List<int> cancelled = [];

  @override
  Future<void> init(NotificationActionHandler handler) async {
    initCalls++;
    onAction = handler;
  }

  @override
  Future<NotificationPermission> checkPermission() async => permission;

  @override
  Future<NotificationPermission> requestPermission() async {
    requestCalls++;
    permission = NotificationPermission.granted;
    return permission;
  }

  @override
  Future<void> openSystemSettings() async {
    openSettingsCalls++;
  }

  @override
  Future<void> show(NotificationItem item, {required String denyLabel, required String allowLabel}) async {
    shown.add(item);
  }

  @override
  Future<void> showTest({required String title, required String body}) async => tests.add(title);

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
  }

  @override
  void dispose() {}
}

final class _FakeBadgeDriver implements BadgeDriver {
  final List<int> counts = [];

  @override
  Future<void> setCount(int count) async => counts.add(count);
}

void _go(WidgetTester tester, String path) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);

void main() {
  group('event-to-notification mapping', () {
    test('maps a newly arrived approval to an urgent notification with approvalId and sysopChat route', () {
      final base = FakeBox.design(clock: () => designMoment).snapshot;
      final next = base.copyWith(
        pending: base.pending.copyWith(
          approvals: [
            ...base.pending.approvals,
            const Approval(
              approvalId: 'ap_new',
              goalId: 'g1',
              agentId: 't1',
              mode: ApprovalMode.approval,
              risk: Risk.high,
              action: 'run',
              text: 'rm -rf build/',
              state: ApprovalState.pending,
            ),
          ],
        ),
      );
      final items = diffSnapshotNotifications(base, next, strings: _strings);
      expect(items, hasLength(1));
      expect(items.single.kind, NotificationKind.approval);
      expect(items.single.urgency, NotificationUrgency.urgent);
      expect(items.single.approvalId, 'ap_new');
      expect(items.single.body, 'rm -rf build/');
      expect(items.single.route, Routes.sysopChat);
    });

    test('maps a newly arrived question to a warn notification routed to sysopChat', () {
      final base = FakeBox.design(clock: () => designMoment).snapshot;
      final next = base.copyWith(
        pending: base.pending.copyWith(
          questions: [
            ...base.pending.questions,
            const Question(
              questionId: 'q_new',
              goalId: 'g1',
              text: 'Should I run migrations?',
              options: ['Yes', 'No'],
              state: QuestionState.pending,
            ),
          ],
        ),
      );
      final items = diffSnapshotNotifications(base, next, strings: _strings);
      expect(items, hasLength(1));
      expect(items.single.kind, NotificationKind.question);
      expect(items.single.urgency, NotificationUrgency.warn);
      expect(items.single.body, 'Should I run migrations?');
      expect(items.single.route, Routes.sysopChat);
    });

    test('maps an agent transitioning into blocked to its Lens route and ignores already-blocked agents', () {
      final base = FakeBox.design(clock: () => designMoment).snapshot;
      final working = base.agents.firstWhere((a) => a.state != AgentState.blocked);
      final next = base.copyWith(
        agents: [
          for (final a in base.agents)
            if (a.agentId == working.agentId)
              a.copyWith(
                state: AgentState.blocked,
                dialog: const DialogDescriptor(
                  dialogId: 'dlg_1',
                  kind: DialogKind.permission,
                  title: 'Allow command?',
                  detail: 'git push --force',
                  risk: Risk.high,
                  options: [],
                ),
              )
            else
              a,
        ],
      );
      final items = diffSnapshotNotifications(base, next, strings: _strings);
      expect(items, hasLength(1));
      expect(items.single.kind, NotificationKind.blockedAgent);
      expect(items.single.urgency, NotificationUrgency.warn);
      expect(items.single.body, 'git push --force');
      expect(items.single.route, Routes.lens(working.agentId));
    });

    test('maps a live goal transitioning to done or failed and ignores already-finished goals', () {
      final base = FakeBox.design(clock: () => designMoment).snapshot;
      final liveGoal = Goal(
        goalId: 'g_live',
        text: 'Run tests',
        source: GoalSource.app,
        state: GoalState.running,
        createdAt: designMoment,
      );
      final withLive = base.copyWith(sysop: base.sysop!.copyWith(goals: [...base.sysop!.goals, liveGoal]));
      final finished = withLive.copyWith(
        sysop: withLive.sysop!.copyWith(
          goals: [
            for (final g in withLive.sysop!.goals)
              if (g.goalId == 'g_live') g.copyWith(state: GoalState.done, reply: 'All 42 tests passed.') else g,
          ],
        ),
      );
      final items = diffSnapshotNotifications(withLive, finished, strings: _strings);
      expect(items, hasLength(1));
      expect(items.single.kind, NotificationKind.finishedGoal);
      expect(items.single.urgency, NotificationUrgency.info);
      expect(items.single.title, 'Goal finished');
      expect(items.single.body, 'All 42 tests passed.');
      expect(items.single.route, Routes.sysopChat);
    });

    test('maps sysop.notify levels to notification urgencies', () {
      final event = SysopNotification(
        notify: const SysopNotify(text: 'Disk almost full', level: NotifyLevel.urgent, severity: AttentionSeverity.p0),
        at: designMoment,
        seq: const Seq('1', 99),
      );
      final item = mapSysopNotification(event, boxName: 'devbox', strings: _strings);
      expect(item.kind, NotificationKind.sysopNotice);
      expect(item.urgency, NotificationUrgency.urgent);
      expect(item.title, 'devbox · Sysop');
      expect(item.body, 'Disk almost full');
      expect(item.route, Routes.sysopChat);
    });
  });

  group('runtime, badge and Settings', () {
    testWidgets('never requests permission on launch, syncs app badge to Inbox count, and handles Deny/tap actions', (
      tester,
    ) async {
      final driver = _FakeNotificationDriver();
      final badge = _FakeBadgeDriver();
      final link = TestLink();
      await pumpDemoApp(
        tester,
        link: link,
        overrides: [
          hapticEngineProvider.overrideWithValue(RecordingHaptics()),
          notificationDriverProvider.overrideWithValue(driver),
          badgeDriverProvider.overrideWithValue(badge),
        ],
      );

      expect(driver.initCalls, 1);
      expect(driver.requestCalls, 0, reason: 'permission is never requested on launch');
      expect(driver.shown, isEmpty, reason: 'initial snapshot is baseline, not news');
      expect(badge.counts.last, greaterThan(0), reason: 'badge mirrors initial Inbox count');

      // A new approval arrives on a new goal: notification is delivered and badge increments.
      final beforeBadge = badge.counts.last;
      final newGoalId = await link.sendGoal('deploy');
      await tester.pumpAndSettle();
      link.box.hold(
        Approval(
          approvalId: 'ap_live',
          goalId: newGoalId!,
          mode: ApprovalMode.approval,
          risk: Risk.high,
          action: 'run',
          text: 'terraform apply',
          state: ApprovalState.pending,
        ),
      );
      await tester.pumpAndSettle();
      expect(driver.shown.map((n) => n.approvalId), contains('ap_live'));
      expect(badge.counts.last, beforeBadge + 1);

      // Tapping Deny on the notification cancels the approval directly without navigating.
      driver.onAction!(const NotificationActionEvent(route: Routes.sysopChat, approvalId: 'ap_live', isDeny: true));
      await tester.pumpAndSettle();
      expect(link.box.snapshot.pending.approvals.where((a) => a.approvalId == 'ap_live'), isEmpty);

      // Tapping a notification deep-links to its route.
      driver.onAction!(NotificationActionEvent(route: Routes.lens('t1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('lens-body')), findsOneWidget);
    });

    testWidgets('Settings › Notifications requests permission in context and persists per-kind switches', (
      tester,
    ) async {
      final driver = _FakeNotificationDriver(permission: NotificationPermission.notDetermined);
      final cache = MemoryLocalCacheStore();
      final link = TestLink();
      await pumpDemoApp(
        tester,
        link: link,
        cache: cache,
        overrides: [
          hapticEngineProvider.overrideWithValue(RecordingHaptics()),
          notificationDriverProvider.overrideWithValue(driver),
          badgeDriverProvider.overrideWithValue(_FakeBadgeDriver()),
        ],
      );
      _go(tester, Routes.settings);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.byKey(const Key('notif-enable')), 200);
      await tester.ensureVisible(find.byKey(const Key('notif-enable')));
      await tester.pumpAndSettle();

      expect(driver.requestCalls, 0);
      await tester.tap(find.byKey(const Key('notif-enable')));
      await tester.pumpAndSettle();
      expect(driver.requestCalls, 1);
      expect(find.byKey(const Key('notif-enable')), findsNothing, reason: 'hidden once granted');

      // Turn off Approvals switch and verify persistence + suppression.
      await tester.scrollUntilVisible(find.byKey(const Key('notif-switch-approval')), 200);
      await tester.tap(find.byKey(const Key('notif-switch-approval')));
      await tester.pumpAndSettle();
      final saved = jsonDecode(cache.data[notificationsPrefsKey]!) as Map<String, Object?>;
      expect(saved['approvals'], isFalse);

      link.box.hold(
        const Approval(
          approvalId: 'ap_muted',
          goalId: 'g1',
          mode: ApprovalMode.approval,
          risk: Risk.medium,
          action: 'run',
          text: 'echo muted',
          state: ApprovalState.pending,
        ),
      );
      await tester.pumpAndSettle();
      expect(driver.shown.where((n) => n.approvalId == 'ap_muted'), isEmpty);
    });

    testWidgets('Settings › Notifications opens system notification settings when denied on mobile', (tester) async {
      final driver = _FakeNotificationDriver(permission: NotificationPermission.denied, canOpenSystemSettings: true);
      await pumpDemoApp(
        tester,
        overrides: [
          hapticEngineProvider.overrideWithValue(RecordingHaptics()),
          notificationDriverProvider.overrideWithValue(driver),
          badgeDriverProvider.overrideWithValue(_FakeBadgeDriver()),
        ],
      );
      _go(tester, Routes.settings);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.byKey(const Key('notif-denied')), 200);
      await tester.ensureVisible(find.byKey(const Key('notif-denied')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('notif-denied')));
      await tester.pumpAndSettle();
      expect(driver.openSettingsCalls, 1);
    });
    Future<_FakeNotificationDriver> openNotifications(
      WidgetTester tester,
      NotificationPermission permission, {
      Finder? until,
    }) async {
      final driver = _FakeNotificationDriver(permission: permission);
      await pumpDemoApp(
        tester,
        overrides: [
          hapticEngineProvider.overrideWithValue(RecordingHaptics()),
          notificationDriverProvider.overrideWithValue(driver),
          badgeDriverProvider.overrideWithValue(_FakeBadgeDriver()),
        ],
      );
      _go(tester, Routes.settings);
      await tester.pumpAndSettle();
      final target = until ?? find.byKey(const Key('notif-switch-sysopNotice'));
      await tester.scrollUntilVisible(target, 200);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      return driver;
    }

    bool switchEnabled(WidgetTester tester) =>
        tester
            .widget<Switch>(
              find.descendant(of: find.byKey(const Key('notif-switch-approval')), matching: find.byType(Switch)),
            )
            .onChanged !=
        null;

    testWidgets('Settings › Notifications keeps the kind switches off and disabled until permission is granted', (
      tester,
    ) async {
      await openNotifications(tester, NotificationPermission.notDetermined);
      expect(switchEnabled(tester), isFalse);
      expect(find.byKey(const Key('notif-test')), findsNothing);
    });

    testWidgets('Settings › Notifications reads the permission again when the app returns to the foreground', (
      tester,
    ) async {
      final driver = await openNotifications(tester, NotificationPermission.denied);
      expect(find.byKey(const Key('notif-denied')), findsOneWidget);
      driver.permission = NotificationPermission.granted;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notif-denied')), findsNothing);
      expect(switchEnabled(tester), isTrue);
    });

    testWidgets('Settings › Notifications sends a test notification once allowed', (tester) async {
      final driver = await openNotifications(
        tester,
        NotificationPermission.granted,
        until: find.byKey(const Key('notif-test')),
      );
      await tester.tap(find.byKey(const Key('notif-test')));
      await tester.pumpAndSettle();
      expect(driver.tests, hasLength(1));
    });
  });
}
