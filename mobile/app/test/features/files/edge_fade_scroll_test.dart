import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/l10n/l10n.dart';
import 'package:swarmbox/features/common/presentation/edge_fade_scroll.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

/// A wide code block or table says it scrolls sideways (mobile plan M83, §2 flaw 57; M93).
void main() {
  tearDown(() => EdgeFadeScroll.learned.value = false);

  Future<EdgeFadeScrollState> show(WidgetTester tester, double childWidth) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SbTheme.dark(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Center(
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

  testWidgets('when it all fits, nothing fades, no cue shows and nothing is said of scrolling', (tester) async {
    final semantics = tester.ensureSemantics();
    final state = await show(tester, 200);
    expect(state.fades, (false, false));
    expect(state.cue, isFalse);
    expect(tester.getSemantics(find.byType(EdgeFadeScroll)).hint, isEmpty);
    semantics.dispose();
  });

  testWidgets('its scroll cue shows until the first sideways drag, then stays away', (tester) async {
    final state = await show(tester, 900);
    expect(state.cue, isTrue);
    await tester.drag(find.byType(EdgeFadeScroll), const Offset(-40, 0));
    await tester.pumpAndSettle();
    expect(state.cue, isFalse, reason: 'learned, though the end is still hidden');
    expect(state.fades.$2, isTrue);
    // A new block, later in the session: no cue either.
    final next = await show(tester, 901);
    expect(next.cue, isFalse);
  });

  testWidgets('a screen reader hears that it scrolls sideways', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, 900);
    expect(tester.getSemantics(find.byType(EdgeFadeScroll)).hint, 'Scrolls sideways');
    semantics.dispose();
  });
}
