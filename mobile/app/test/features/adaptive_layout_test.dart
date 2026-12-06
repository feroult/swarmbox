import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/known_boxes.dart';
import 'package:swarmbox/core/layout/breakpoints.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

/// The window as a phone or tablet of [width] × [height] points; the harness puts it back after the test.
void _window(WidgetTester tester, double width, double height) {
  tester.view.physicalSize = Size(width * 3, height * 3);
}

void main() {
  test('the width classes: compact under 600, medium to 840, expanded past it', () {
    expect(Breakpoints.widthClassOf(599), WidthClass.compact);
    expect(Breakpoints.widthClassOf(600), WidthClass.medium);
    expect(Breakpoints.widthClassOf(840), WidthClass.medium);
    expect(Breakpoints.widthClassOf(841), WidthClass.expanded);
    expect(Breakpoints.isPhoneLandscape(const Size(844, 390)), isTrue);
    expect(Breakpoints.isPhoneLandscape(const Size(1024, 768)), isFalse);
    expect(Breakpoints.isPhoneLandscape(const Size(390, 844)), isFalse);
  });

  testWidgets('on a medium window (an iPad upright), home is the phone\'s column: 720 wide at most, centred', (
    tester,
  ) async {
    // Expanded windows split into list and detail (two_pane_test.dart); a medium one is one screen.
    await pumpDemoApp(tester);
    _window(tester, 834, 1194);
    await tester.pumpAndSettle();
    final list = tester.getRect(find.byKey(const Key('home-list')));
    expect(list.width, Breakpoints.contentMax);
    expect(list.center.dx, 834 / 2);
    expect(tester.getRect(find.byType(SbDock)).width, lessThanOrEqualTo(Breakpoints.contentMax));
  });

  testWidgets('the sysop card\'s age sits at the card\'s end, not floating in its middle', (tester) async {
    await pumpDemoApp(tester);
    _window(tester, 834, 1194);
    await tester.pumpAndSettle();
    final card = tester.getRect(find.byKey(const Key('sysop-pinned-card')));
    final age = tester.getRect(find.byKey(const Key('sysop-card-age')));
    expect(card.right - age.right, lessThan(20));
  });

  testWidgets('a phone on its side: the head and the dock leave 60 % of the height to the list', (tester) async {
    await pumpDemoApp(tester);
    _window(tester, 844, 390);
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(const Key('home-list'))).height, greaterThanOrEqualTo(390 * 0.6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the keyboard never covers the focused field: the home dock rises above it', (tester) async {
    await pumpDemoApp(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
    await tester.tap(find.byKey(const Key('dock-field')));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const Key('dock-field'))).bottom, lessThanOrEqualTo(844 - 300));
  });

  testWidgets('the keyboard never covers the focused field: Connect\'s form scrolls it into view', (tester) async {
    await pumpApp(tester, overrides: [pairingStoreProvider.overrideWithValue(MemoryPairingStore())]);
    _window(tester, 844, 390);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('connect-with-code')));
    await tester.tap(find.byKey(const Key('connect-with-code')));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 160 * 3);
    await tester.showKeyboard(find.byKey(const Key('connect-name')));
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byKey(const Key('connect-name')));
    expect(field.top, greaterThanOrEqualTo(0));
    expect(field.bottom, lessThanOrEqualTo(390 - 160));
  });
}
