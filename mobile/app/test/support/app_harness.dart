import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/app.dart';
import 'package:swarmbox/core/connection/box_clock.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/features/settings/application/theme_flavor.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// The design's moment: the demo box's approval has 47 seconds.
final designMoment = DateTime.utc(2026, 11, 30, 9, 43, 54);

/// The whole app on the design's box, on an iPhone 15's screen (390 × 844 pt), still (no animation), at the design's
/// moment. Returns the demo link, to script the box.
Future<DemoLink> pumpDemoApp(WidgetTester tester, {SbFlavor flavor = SbFlavor.mocha, double textScale = 1}) async {
  final link = DemoLink(box: FakeBox.design(clock: () => designMoment));
  addTearDown(link.close);
  await pumpApp(tester, flavor: flavor, textScale: textScale, overrides: [boxLinkProvider.overrideWithValue(link)]);
  return link;
}

/// The whole app with [overrides], on an iPhone 15's screen, still, at the design's moment.
Future<void> pumpApp(
  WidgetTester tester, {
  required List<Override> overrides,
  SbFlavor flavor = SbFlavor.mocha,
  double textScale = 1,
}) async {
  tester.view
    ..physicalSize = const Size(390 * 3, 844 * 3)
    ..devicePixelRatio = 3;
  tester.platformDispatcher
    ..textScaleFactorTestValue = textScale
    ..accessibilityFeaturesTestValue = const _Still();
  addTearDown(() {
    tester.view.reset();
    tester.platformDispatcher
      ..clearTextScaleFactorTestValue()
      ..clearAccessibilityFeaturesTestValue();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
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
