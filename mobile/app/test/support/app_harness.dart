import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/app.dart';
import 'package:swarmbox/core/connection/box_clock.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/security/step_up.dart';
import 'package:swarmbox/core/storage/local_cache.dart';
import 'package:swarmbox/features/onboarding/application/onboarding_provider.dart';
import 'package:swarmbox/features/onboarding/domain/onboarding.dart';
import 'package:swarmbox/features/settings/application/theme_flavor.dart';
import 'package:swarmbox/features/voice/data/microphone.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'fakes.dart';

/// The design's moment: the demo box's approval has 47 seconds.
final designMoment = DateTime.utc(2026, 11, 30, 9, 43, 54);

/// The whole app on the design's box, on an iPhone 15's screen (390 × 844 pt), still (no animation), at the design's
/// moment. Returns the demo link, to script the box.
///
/// The platform's parts are fakes: [stepUp] (a biometric that passes, by default) and [microphone].
Future<DemoLink> pumpDemoApp(
  WidgetTester tester, {
  SbFlavor? flavor = SbFlavor.mocha,
  double textScale = 1,
  DemoLink? link,
  StepUp? stepUp,
  Microphone? microphone,
  Locale? locale,
  LocalCacheStore? cache,
  OnboardingState? onboarding = OnboardingState.done,
  List<Override> overrides = const [],
}) async {
  final demo = link ?? DemoLink(box: FakeBox.design(clock: () => designMoment));
  addTearDown(demo.close);
  await pumpApp(
    tester,
    flavor: flavor,
    textScale: textScale,
    locale: locale,
    cache: cache,
    onboarding: onboarding,
    overrides: [
      boxLinkProvider.overrideWithValue(demo),
      stepUpProvider.overrideWithValue(stepUp ?? FakeStepUp()),
      microphoneProvider.overrideWithValue(microphone ?? FakeMicrophone()),
      ...overrides,
    ],
  );
  return demo;
}

/// The whole app with [overrides], on an iPhone 15's screen, still, at the design's moment; in [flavor], or with null
/// as a new install starts (the theme follows the system). The welcome and the tips are seen already ([onboarding]),
/// unless a test passes null: then they are read from [cache], as on a phone.
Future<void> pumpApp(
  WidgetTester tester, {
  required List<Override> overrides,
  SbFlavor? flavor = SbFlavor.mocha,
  double textScale = 1,
  Locale? locale,
  LocalCacheStore? cache,
  OnboardingState? onboarding = OnboardingState.done,
}) async {
  tester.view
    ..physicalSize = const Size(390 * 3, 844 * 3)
    ..devicePixelRatio = 3;
  tester.platformDispatcher
    ..textScaleFactorTestValue = textScale
    ..accessibilityFeaturesTestValue = const _Still();
  if (locale != null) {
    tester.platformDispatcher
      ..localeTestValue = locale
      ..localesTestValue = [locale];
  }
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher
      ..clearLocaleTestValue()
      ..clearLocalesTestValue()
      ..clearTextScaleFactorTestValue()
      ..clearAccessibilityFeaturesTestValue();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        localCacheStoreProvider.overrideWithValue(cache ?? MemoryLocalCacheStore()),
        if (onboarding != null) initialOnboardingProvider.overrideWithValue(onboarding),
        ...overrides,
        phoneClockProvider.overrideWithValue(() => designMoment),
        initialFlavorProvider.overrideWithValue(flavor),
      ],
      child: const SwarmBoxApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// No animation (the pulse of a working dot never settles otherwise).
class _Still implements AccessibilityFeatures {
  const _Still();

  @override
  bool get disableAnimations => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => false;
}
