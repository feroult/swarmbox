import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_harness.dart';

/// The demo's capsule over home (M63): it never covers a card, hides on the way down, returns on the way up, and on a
/// tablet stands in the list pane's head.
final _capsule = find.byKey(const Key('demo-capsule'));
final _slide = find.byKey(const Key('demo-capsule-slide'));
final _list = find.byKey(const Key('home-list'));

bool _shown(WidgetTester tester) => tester.widget<AnimatedSlide>(_slide).offset == Offset.zero;

void _size(WidgetTester tester, Size logical) {
  tester.view
    ..physicalSize = logical * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('it hides while the list scrolls down and returns on the way up', (tester) async {
    await pumpDemoApp(tester);
    expect(_shown(tester), isTrue);
    await tester.drag(_list, const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(_shown(tester), isFalse);
    await tester.drag(_list, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(_shown(tester), isTrue);
  });

  testWidgets('at the list\'s end it is back, and the last card ends above it', (tester) async {
    await pumpDemoApp(tester);
    await tester.drag(_list, const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(_shown(tester), isTrue);
    final cards = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('home-agent-'),
    );
    final lastBottom = cards
        .evaluate()
        .map((e) => tester.getRect(find.byWidget(e.widget)).bottom)
        .reduce((a, b) => a > b ? a : b);
    expect(lastBottom, lessThanOrEqualTo(tester.getTopLeft(_capsule).dy));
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
