import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/pairing/presentation/connect_screen.dart';

import '../../support/app_harness.dart';

/// The demo's capsule over home (M63, M84): at the list's top it floats over its foot; once the list scrolls it goes to
/// the head as the Demo chip's button; on a tablet it stands in the list pane's head.
final _capsule = find.byKey(const Key('demo-capsule'));
final _slide = find.byKey(const Key('demo-capsule-slide'));
final _list = find.byKey(const Key('home-list'));
final _headDemo = find.byKey(const Key('head-demo'));

bool _shown(WidgetTester tester) => tester.widget<AnimatedSlide>(_slide).offset == Offset.zero;

void _size(WidgetTester tester, Size logical) {
  tester.view
    ..physicalSize = logical * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('once the list scrolls it goes to the head, where the Demo chip is the button; at the top it is back', (
    tester,
  ) async {
    await pumpDemoApp(tester);
    expect(_shown(tester), isTrue);
    expect(_headDemo, findsNothing);
    await tester.drag(_list, const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(_shown(tester), isFalse);
    expect(_headDemo, findsOneWidget);
    await tester.drag(_list, const Offset(0, 5000));
    await tester.pumpAndSettle();
    expect(_shown(tester), isTrue);
    expect(_headDemo, findsNothing);
  });

  testWidgets('at the list\'s end it stays in the head: nothing floats over the last card', (tester) async {
    await pumpDemoApp(tester);
    await tester.drag(_list, const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(_shown(tester), isFalse);
    expect(_headDemo, findsOneWidget);
  });

  testWidgets('the head\'s Demo button opens Connect, as the capsule does', (tester) async {
    await pumpDemoApp(tester);
    await tester.drag(_list, const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(_headDemo);
    await tester.pumpAndSettle();
    expect(find.byType(ConnectScreen), findsOneWidget);
  });

  testWidgets('on a tablet it stands in the list pane\'s head, not over the list', (tester) async {
    await pumpDemoApp(tester);
    _size(tester, const Size(1024, 768));
    await tester.pumpAndSettle();
    expect(_capsule, findsOneWidget);
    expect(_slide, findsNothing);
    expect(tester.getTopLeft(_capsule).dy, lessThan(tester.getTopLeft(_list).dy));
  });
}
