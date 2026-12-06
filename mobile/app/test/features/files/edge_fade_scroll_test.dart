import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/common/presentation/edge_fade_scroll.dart';

/// A wide code block or table says it scrolls sideways (mobile plan M83, §2 flaw 57).
void main() {
  Future<EdgeFadeScrollState> show(WidgetTester tester, double childWidth) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 300,
            height: 40,
            child: EdgeFadeScroll(child: SizedBox(width: childWidth, height: 40)),
          ),
        ),
      ),
    );
    await tester.pump();
    return tester.state<EdgeFadeScrollState>(find.byType(EdgeFadeScroll));
  }

  testWidgets('wider than its room, its end fades; scrolled to the end, its start fades instead', (tester) async {
    final state = await show(tester, 900);
    expect(state.fades, (false, true));
    await tester.drag(find.byType(EdgeFadeScroll), const Offset(-1000, 0));
    await tester.pumpAndSettle();
    expect(state.fades, (true, false));
  });

  testWidgets('when it all fits, nothing fades', (tester) async {
    final state = await show(tester, 200);
    expect(state.fades, (false, false));
  });
}
