import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

/// Home's loading, empty-box and offline states (mobile plan M23).
void main() {
  double staleOpacity(WidgetTester tester) =>
      tester.widget<AnimatedOpacity>(find.byKey(const Key('home-stale'))).opacity;

  group('loading', () {
    for (final flavor in SbFlavor.values) {
      testWidgets('the paired boxes still being read: skeleton cards, not a blank screen (${flavor.label})', (
        tester,
      ) async {
        await pumpApp(tester, flavor: flavor, overrides: [boxLinkSettledProvider.overrideWithValue(false)]);
        expect(find.byKey(const Key('home-skeleton')), findsOneWidget);
        expect(find.byType(SbSkeleton), findsWidgets);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home_loading.${flavor.name}.png'));
      });
    }
  });

  group('an empty box', () {
    Future<void> pumpEmpty(WidgetTester tester, {SbFlavor flavor = SbFlavor.mocha}) => pumpDemoApp(
      tester,
      flavor: flavor,
      link: DemoLink.mode(DemoMode.empty, clock: () => designMoment),
    );

    for (final flavor in SbFlavor.values) {
      testWidgets('says so, under the sysop, with New session and Ask the sysop (${flavor.label})', (tester) async {
        await pumpEmpty(tester, flavor: flavor);
        expect(find.byKey(const Key('home-empty')), findsOneWidget);
        expect(find.byKey(const Key('sysop-pinned-card')), findsOneWidget);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home_empty.${flavor.name}.png'));
      });
    }

    testWidgets('a box with agents shows no empty state', (tester) async {
      await pumpDemoApp(tester);
      expect(find.byKey(const Key('home-empty')), findsNothing);
    });

    testWidgets('New session opens the new session sheet', (tester) async {
      await pumpEmpty(tester);
      await tester.tap(find.byKey(const Key('home-empty-new')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('new-session-sheet')), findsOneWidget);
    });

    testWidgets('Ask the sysop opens the conversation', (tester) async {
      await pumpEmpty(tester);
      await tester.ensureVisible(find.byKey(const Key('home-empty-ask')));
      await tester.tap(find.byKey(const Key('home-empty-ask')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('conversation-empty')), findsOneWidget);
    });
  });

  group('offline', () {
    testWidgets('lost: the banner and the dimmed last state, without Retry yet', (tester) async {
      await pumpDemoApp(tester, link: TestLink(health: LinkHealth.degraded));
      expect(find.byKey(const Key('link-banner-lost')), findsOneWidget);
      expect(find.byKey(const Key('link-retry')), findsNothing);
      expect(find.byKey(const Key('head-trying')), findsOneWidget);
      expect(staleOpacity(tester), lessThan(1));
    });

    testWidgets('after 10 s it says still trying and offers Retry, which tries again now', (tester) async {
      final link = TestLink(health: LinkHealth.degraded);
      await pumpDemoApp(tester, link: link);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(find.byKey(const Key('link-banner-stuck')), findsOneWidget);
      await tester.tap(find.byKey(const Key('link-retry')));
      await tester.pump();
      expect(link.wakes, 1);
      expect(find.byKey(const Key('link-banner-lost')), findsOneWidget, reason: 'the 10 s count again');
    });

    testWidgets('a try on the way is still lost, not back', (tester) async {
      final link = TestLink(health: LinkHealth.degraded);
      await pumpDemoApp(tester, link: link);
      link.setHealth(LinkHealth.connecting);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('link-banner-lost')), findsOneWidget);
    });

    testWidgets('back: Back online for 2 s, then nothing, and the list at full strength', (tester) async {
      final link = TestLink(health: LinkHealth.degraded);
      await pumpDemoApp(tester, link: link);
      link.setHealth(LinkHealth.live);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('link-banner-back')), findsOneWidget);
      expect(staleOpacity(tester), 1);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byKey(const Key('link-banner-back')), findsNothing);
    });

    testWidgets('live from the start: no banner', (tester) async {
      await pumpDemoApp(tester);
      expect(find.byKey(const Key('link-banner-lost')), findsNothing);
      expect(find.byKey(const Key('link-banner-back')), findsNothing);
    });

    for (final flavor in SbFlavor.values) {
      testWidgets('the stuck banner (${flavor.label})', (tester) async {
        await pumpDemoApp(
          tester,
          flavor: flavor,
          link: TestLink(health: LinkHealth.degraded),
        );
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home_offline.${flavor.name}.png'));
      });
    }
  });

  group('the demo switches', () {
    test('?demo=<mode> names a mode; anything else is the live box', () {
      expect(DemoMode.of('offline'), DemoMode.offline);
      expect(DemoMode.of(''), DemoMode.live);
      expect(DemoMode.of(null), DemoMode.live);
    });

    test('the offline demo starts lost, and a try finds it again', () async {
      final link = DemoLink.mode(DemoMode.offline, clock: () => designMoment);
      addTearDown(link.close);
      expect(link.status.health, LinkHealth.degraded);
      final back = link.statusChanges.first;
      link.wake();
      expect((await back).health, LinkHealth.live);
    });

    test('the empty demo has no tabs and nothing parked', () async {
      final link = DemoLink.mode(DemoMode.empty, clock: () => designMoment);
      addTearDown(link.close);
      expect(link.snapshot.agents, isEmpty);
      expect(link.snapshot.parked, isEmpty);
    });
  });
}
