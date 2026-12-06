import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/demo_mode.dart';
import 'package:swarmbox/core/connection/known_boxes.dart';
import 'package:swarmbox/core/security/step_up.dart';
import 'package:swarmbox/core/storage/local_cache.dart';
import 'package:swarmbox/features/onboarding/domain/onboarding.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';

import '../../support/app_harness.dart';
import '../../support/fakes.dart';

/// The welcome seen, no tip seen yet.
const _tipsDue = OnboardingState(loaded: true, welcomeSeen: true);

/// The app as a new install starts: no box, the demo a button away (no beat: the test drives the box); the onboarding
/// read from [cache] unless [onboarding] says.
Future<void> _pumpFresh(WidgetTester tester, {LocalCacheStore? cache, OnboardingState? onboarding}) => pumpApp(
  tester,
  cache: cache,
  onboarding: onboarding,
  overrides: [
    pairingStoreProvider.overrideWithValue(MemoryPairingStore()),
    stepUpProvider.overrideWithValue(FakeStepUp()),
    demoLinkFactoryProvider.overrideWithValue(() => DemoLink(box: FakeBox.design(clock: () => designMoment))),
  ],
);

/// Taps [key], scrolled into view first (a long list builds what is far down only when it comes near).
Future<void> _tap(WidgetTester tester, String key) async {
  if (find.byKey(Key(key)).evaluate().isEmpty) {
    await tester.scrollUntilVisible(find.byKey(Key(key)), 300, scrollable: find.byType(Scrollable).first);
  }
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _go(WidgetTester tester, String route) async {
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(route);
  await tester.pumpAndSettle();
}

void main() {
  group('the welcome', () {
    testWidgets('the first run shows it before Connect; Continue steps through its pages to Connect', (tester) async {
      await _pumpFresh(tester);
      expect(find.byKey(const Key('welcome')), findsOneWidget);
      expect(find.byKey(const Key('connect-with-code')), findsNothing);
      for (final page in [0, 1, 2]) {
        expect(find.byKey(Key('welcome-page-$page')), findsOneWidget);
        await _tap(tester, 'welcome-continue');
      }
      expect(find.byKey(const Key('welcome')), findsNothing);
      expect(find.byKey(const Key('connect-with-code')), findsOneWidget);
    });

    testWidgets('Skip ends it, and it does not show again on the next start', (tester) async {
      final cache = MemoryLocalCacheStore();
      await _pumpFresh(tester, cache: cache);
      await _tap(tester, 'welcome-skip');
      expect(find.byKey(const Key('connect-with-code')), findsOneWidget);
      await tester.pumpWidget(const SizedBox()); // the app closes
      await _pumpFresh(tester, cache: cache);
      expect(find.byKey(const Key('welcome')), findsNothing);
      expect(find.byKey(const Key('connect-with-code')), findsOneWidget);
    });

    testWidgets('Settings › Help shows it again, over Settings, and it closes back to Settings', (tester) async {
      await pumpDemoApp(tester);
      await _go(tester, Routes.settings);
      await _tap(tester, 'help-welcome');
      expect(find.byKey(const Key('welcome')), findsOneWidget);
      await _tap(tester, 'welcome-skip');
      expect(find.byKey(const Key('welcome')), findsNothing);
      expect(find.byKey(const Key('settings')), findsOneWidget);
    });
  });

  group('the demo box', () {
    testWidgets('Connect tries it; its capsule leads back to Connect, which offers no second demo', (tester) async {
      await _pumpFresh(tester, onboarding: OnboardingState.done);
      expect(find.byKey(const Key('demo-capsule')), findsNothing);
      await _tap(tester, 'connect-try-demo');
      expect(find.byKey(const Key('sysop-pinned-card')), findsOneWidget);
      await _tap(tester, 'demo-capsule');
      expect(find.byKey(const Key('connect-with-code')), findsOneWidget);
      expect(find.byKey(const Key('connect-try-demo')), findsNothing);
      await _tap(tester, 'back');
      expect(find.byKey(const Key('demo-capsule')), findsOneWidget, reason: 'Back stays in the demo');
    });

    testWidgets('Settings › Help leaves it: home is Connect again', (tester) async {
      await _pumpFresh(tester, onboarding: OnboardingState.done);
      await _tap(tester, 'connect-try-demo');
      await _go(tester, Routes.settings);
      await _tap(tester, 'help-leave-demo');
      expect(find.byKey(const Key('connect-try-demo')), findsOneWidget);
      expect(find.byKey(const Key('sysop-pinned-card')), findsNothing);
    });
  });

  group('tips in context', () {
    testWidgets('home shows the hold-to-point tip once: dismissed, it stays gone', (tester) async {
      final cache = MemoryLocalCacheStore({onboardingWelcomeKey: 'seen'});
      await pumpDemoApp(tester, cache: cache, onboarding: null);
      expect(find.byKey(const Key('tip-holdToPoint')), findsOneWidget);
      await _tap(tester, 'tip-holdToPoint-dismiss');
      expect(find.byKey(const Key('tip-holdToPoint')), findsNothing);
      expect(cache.data[onboardingTipsKey], 'holdToPoint');
    });

    testWidgets('pointing the sysop at an agent is the tip learnt', (tester) async {
      await pumpDemoApp(tester, onboarding: _tipsDue);
      await tester.longPress(find.byKey(const Key('home-agent-t2'))); // t1 is the live goal's: t2 is a new pointing
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('agent-action-point')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tip-holdToPoint')), findsNothing);
    });

    testWidgets('the first held approval shows press-and-hold; an allow held to its end is the tip learnt', (
      tester,
    ) async {
      await pumpDemoApp(tester, onboarding: _tipsDue);
      await _tap(tester, 'sysop-pinned-card');
      expect(find.byKey(const Key('tip-holdToAllow')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('decision-primary')));
      final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('decision-primary'))));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tip-holdToAllow')), findsNothing);
    });

    testWidgets('Settings › Help › Reset tips shows them again', (tester) async {
      await pumpDemoApp(tester);
      expect(find.byKey(const Key('tip-holdToPoint')), findsNothing);
      await _go(tester, Routes.settings);
      await _tap(tester, 'help-reset-tips');
      await _go(tester, Routes.sysop);
      expect(find.byKey(const Key('tip-holdToPoint')), findsOneWidget);
    });
  });

  testWidgets("the device name's counter says to a screen reader what it shows", (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpFresh(tester, onboarding: OnboardingState.done);
    await _tap(tester, 'connect-with-code');
    final shown = tester.widget<Text>(find.textContaining(RegExp(r'^\d+/64$'))).data!;
    final count = shown.split('/').first;
    expect(find.semantics.byLabel('$count of 64 characters'), findsOne);
    expect(find.bySemanticsLabel(RegExp('remaining')), findsNothing);
    semantics.dispose();
  });
}
