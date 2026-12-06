import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/platform/platform_look.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

import '../support/app_harness.dart';

/// M58: on a phone nothing is drawn highlighted until a hardware key moves the focus. A mouse resting over a row (the
/// web app in a desktop browser, a screenshot's parked pointer) is not a selection; after Tab, M30's ring shows.

/// The first preview's row (shop-web, :5173).
final _row = find.byKey(const Key('preview-5173-row'));

/// Opens Previews in the app, on the [look] platform, inside a browser that says it is a desktop (Linux).
Future<void> _previews(WidgetTester tester, TargetPlatform? look) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.linux;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  await pumpDemoApp(tester, overrides: [if (look != null) platformLookProvider.overrideWithValue(look)]);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.previews);
  await tester.pumpAndSettle();
}

/// The mouse, resting over the first preview's row.
Future<void> _hoverFirstRow(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  addTearDown(mouse.removePointer);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(tester.getCenter(_row));
  await tester.pumpAndSettle();
}

/// The ink drawn on the first preview's row (its hover, focus or press overlays).
MaterialInkController _rowInk(WidgetTester tester) => Material.of(tester.element(_row));

/// Fails on any overlay (a rectangle over the row: hover, focus, press) in a colour you can see.
PaintPattern _noOverlay() => paints
  ..everything((method, args) {
    if (method == #drawRect) {
      for (final a in args) {
        // ignore: only_throw_errors, the paints matcher takes a thrown String as the reason it failed
        if (a is Paint && a.color.a > 0) throw 'drew an overlay in ${a.color}';
      }
    }
    return true;
  });

void main() {
  testWidgets('on a touch platform a resting mouse highlights nothing until a key; Tab then shows the ring', (
    tester,
  ) async {
    await _previews(tester, TargetPlatform.iOS);
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    await _hoverFirstRow(tester);
    expect(_rowInk(tester), _noOverlay());
    expect(find.byKey(const Key('focus-ring')), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.traditional);
    expect(find.byKey(const Key('focus-ring')), findsOneWidget);
  });

  testWidgets('on a desktop the hover still shows', (tester) async {
    await _previews(tester, null);
    await _hoverFirstRow(tester);
    final hover = Theme.of(tester.element(_row)).hoverColor;
    expect(hover.a, greaterThan(0));
    expect(_rowInk(tester), paints..rect(color: hover));
  });

  testWidgets('a press on iOS dims the row, with no ripple', (tester) async {
    await _previews(tester, TargetPlatform.iOS);
    final finger = await tester.startGesture(tester.getCenter(_row));
    addTearDown(finger.up);
    await tester.pump(const Duration(milliseconds: 150)); // past the tap's press timeout
    await tester.pump(const Duration(milliseconds: 250)); // the dim fades in, before a long press (500 ms)
    final dim = Theme.of(tester.element(_row)).highlightColor;
    expect(dim.a, greaterThan(0));
    expect(_rowInk(tester), paints..rect(color: dim));
    expect(_rowInk(tester), isNot(paints..circle()));
  });
}
