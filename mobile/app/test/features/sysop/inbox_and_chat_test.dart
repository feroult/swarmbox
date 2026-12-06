import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/onboarding/domain/onboarding.dart';
import 'package:swarmbox/features/sysop/application/refresh.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../../support/app_harness.dart';

/// The welcome seen, no tip seen yet.
const _tipsDue = OnboardingState(loaded: true, welcomeSeen: true);

/// A second action the sysop holds, beside the design box's `ap_9`.
const _second = Approval(
  approvalId: 'ap_10',
  goalId: 'g42',
  agentId: 't5',
  mode: ApprovalMode.approval,
  risk: Risk.medium,
  action: 'run',
  text: 'npm ci',
  state: ApprovalState.pending,
);

Future<void> _openInbox(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('to-inbox')));
  await tester.pumpAndSettle();
}

Future<void> _closeInbox(WidgetTester tester) async {
  Navigator.of(tester.element(find.byKey(const Key('inbox-sheet')))).pop();
  await tester.pumpAndSettle();
}

Future<void> _go(WidgetTester tester, String route) async {
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(route);
  await tester.pumpAndSettle();
}

Finder _inSheet(Finder f) => find.descendant(of: find.byKey(const Key('inbox-sheet')), matching: f);

void main() {
  group('the Inbox', () {
    testWidgets('groups what needs you by who asks: the sysop, then the agents', (tester) async {
      await pumpDemoApp(tester);
      await _openInbox(tester);
      final sysop = tester.getTopLeft(_inSheet(find.byKey(const Key('inbox-sysop-asks')))).dy;
      final held = tester.getTopLeft(_inSheet(find.byKey(const Key('held-ap_9')))).dy;
      final agents = tester.getTopLeft(_inSheet(find.byKey(const Key('inbox-agents-ask')))).dy;
      final agent = tester.getTopLeft(_inSheet(find.text('Backoff Cap'))).dy;
      expect([sysop, held, agents, agent], orderedEquals([sysop, held, agents, agent]..sort()));
    });

    testWidgets('a section with nobody asking is not shown', (tester) async {
      final link = await pumpDemoApp(tester);
      link.box.expireApproval('ap_9');
      await tester.pumpAndSettle();
      await _openInbox(tester);
      expect(_inSheet(find.byKey(const Key('inbox-sysop-asks'))), findsNothing);
      expect(_inSheet(find.byKey(const Key('inbox-agents-ask'))), findsOneWidget);
    });

    testWidgets('a tap on a blocked agent opens its Lens, where it is answered', (tester) async {
      await pumpDemoApp(tester);
      await _openInbox(tester);
      await tester.tap(_inSheet(find.text('Backoff Cap')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('inbox-sheet')), findsNothing);
      expect(tester.widget<Text>(find.byKey(const Key('lens-title'))).data, 'Backoff Cap');
    });
  });

  group('the approval tip, once', () {
    testWidgets('it goes with the first approval only', (tester) async {
      final link = await pumpDemoApp(tester, onboarding: _tipsDue);
      final goal = link.box.sendGoal('install the dependencies');
      link.box.hold(_second.copyWith(goalId: goal.goalId));
      await tester.pumpAndSettle();
      await _openInbox(tester);
      expect(_inSheet(find.byKey(const Key('held-ap_10'), skipOffstage: false)), findsOneWidget);
      expect(_inSheet(find.byKey(const Key('tip-holdToAllow'), skipOffstage: false)), findsOneWidget);
      final tip = tester.getTopLeft(_inSheet(find.byKey(const Key('tip-holdToAllow')))).dy;
      final held = [
        for (final id in ['ap_9', 'ap_10'])
          tester.getTopLeft(_inSheet(find.byKey(Key('held-$id'), skipOffstage: false))).dy,
      ];
      expect(held.every((dy) => tip < dy), isTrue);
    });

    testWidgets('shown in the Inbox, the chat does not show it again; the Inbox does, until it is dismissed', (
      tester,
    ) async {
      await pumpDemoApp(tester, onboarding: _tipsDue);
      await _openInbox(tester);
      expect(_inSheet(find.byKey(const Key('tip-holdToAllow'))), findsOneWidget);
      await _closeInbox(tester);
      await _go(tester, Routes.sysopChat);
      expect(find.byKey(const Key('held-ap_9')), findsOneWidget);
      expect(find.byKey(const Key('tip-holdToAllow')), findsNothing);
      await _go(tester, Routes.sysop);
      await _openInbox(tester);
      await tester.tap(_inSheet(find.byKey(const Key('tip-holdToAllow-dismiss'))));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tip-holdToAllow')), findsNothing);
      await _closeInbox(tester);
      await _openInbox(tester);
      expect(find.byKey(const Key('tip-holdToAllow')), findsNothing);
    });

    testWidgets('dismissed in the chat, it is gone from the Inbox too', (tester) async {
      await pumpDemoApp(tester, onboarding: _tipsDue);
      await _go(tester, Routes.sysopChat);
      await tester.tap(find.byKey(const Key('tip-holdToAllow-dismiss')));
      await tester.pumpAndSettle();
      await _go(tester, Routes.sysop);
      await _openInbox(tester);
      expect(_inSheet(find.byKey(const Key('held-ap_9'))), findsOneWidget);
      expect(find.byKey(const Key('tip-holdToAllow')), findsNothing);
    });
  });

  group('the chat', () {
    testWidgets('has no refresh button: a pull down reads the box afresh', (tester) async {
      var pulls = 0;
      await pumpDemoApp(
        tester,
        overrides: [homeRefreshProvider.overrideWithValue(({Duration patience = Duration.zero}) async => pulls++)],
      );
      await _go(tester, Routes.sysopChat);
      expect(find.byIcon(Icons.refresh), findsNothing);
      // The feed is anchored at its newest line (at the bottom): at its oldest, a pull down goes on into a refresh.
      final feed = tester.state<ScrollableState>(
        find.descendant(of: find.byKey(const Key('conversation')), matching: find.byType(Scrollable)),
      );
      feed.position.jumpTo(feed.position.maxScrollExtent);
      await tester.pump();
      await tester.fling(find.byKey(const Key('conversation')), const Offset(0, 400), 1200);
      await tester.pumpAndSettle();
      expect(pulls, 1);
    });

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      testWidgets('New conversation is in the menu (${platform.name})', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        await pumpDemoApp(tester);
        await _go(tester, Routes.sysopChat);
        expect(find.byKey(const Key('sysop-reset-button')), findsNothing);
        await tester.tap(find.byKey(const Key('sysop-chat-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sysop-reset-button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sysop-reset-dialog')), findsOneWidget);
        await tester.tap(find.byKey(const Key('sysop-reset-cancel')));
        await tester.pumpAndSettle();
        debugDefaultTargetPlatformOverride = null;
      });
    }
  });
}
