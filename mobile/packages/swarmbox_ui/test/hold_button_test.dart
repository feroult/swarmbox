import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

Future<void> _pump(
  WidgetTester tester, {
  VoidCallback? onConfirmed,
  VoidCallback? onTapHint,
  SbHapticCallback? onHaptic,
}) => tester.pumpWidget(
  MaterialApp(
    theme: SbTheme.dark(),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 160,
          child: SbHoldButton(
            label: 'Allow',
            hint: 'Hold to allow',
            background: const Color(0xFF9C6ADE),
            foreground: const Color(0xFFFFFFFF),
            onConfirmed: onConfirmed,
            onTapHint: onTapHint,
            onHaptic: onHaptic,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('held to the end, it acts once', (tester) async {
    var confirmed = 0;
    await _pump(tester, onConfirmed: () => confirmed++);
    final gesture = await tester.startGesture(tester.getCenter(find.byType(SbHoldButton)));
    await tester.pump(); // the first frame starts the fill's clock
    await tester.pump(const Duration(milliseconds: 750));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(confirmed, 1);
  });

  testWidgets('held, it ticks every 100 ms and lands heavy on the confirm', (tester) async {
    final felt = <SbHaptic>[];
    await _pump(tester, onConfirmed: () {}, onHaptic: felt.add);
    final gesture = await tester.startGesture(tester.getCenter(find.byType(SbHoldButton)));
    await tester.pump();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(felt, [...List.filled(6, SbHaptic.selection), SbHaptic.heavy]);
  });

  testWidgets('let go early, it does nothing', (tester) async {
    var confirmed = 0;
    await _pump(tester, onConfirmed: () => confirmed++);
    final gesture = await tester.startGesture(tester.getCenter(find.byType(SbHoldButton)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(confirmed, 0);
  });

  testWidgets('a light tap does not act: it asks for the hint', (tester) async {
    var confirmed = 0, hints = 0;
    await _pump(tester, onConfirmed: () => confirmed++, onTapHint: () => hints++);
    await tester.tap(find.byType(SbHoldButton));
    await tester.pumpAndSettle();
    expect((confirmed, hints), (0, 1));
  });

  testWidgets('a screen reader confirms by its long-press action, and hears how', (tester) async {
    final semantics = tester.ensureSemantics();
    var confirmed = 0;
    await _pump(tester, onConfirmed: () => confirmed++);
    final node = tester.getSemantics(find.byType(SbHoldButton));
    expect((node.label, node.hint), ('Allow', 'Hold to allow'));
    tester.semantics.longPress(find.semantics.byLabel('Allow'));
    expect(confirmed, 1);
    semantics.dispose();
  });

  testWidgets('its own semantics node: the text around it never merges into the button', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SbTheme.dark(),
        home: Scaffold(
          body: Semantics(
            label: 'the turn around it',
            child: Column(
              children: [
                const Text('rm -rf ~/demo2/fib.py'),
                SizedBox(
                  width: 160,
                  child: SbHoldButton(
                    label: 'Allow',
                    hint: 'Hold to allow',
                    background: const Color(0xFF9C6ADE),
                    foreground: const Color(0xFFFFFFFF),
                    onConfirmed: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.getSemantics(find.byType(SbHoldButton)), isSemantics(label: 'Allow', isButton: true));
  });
}
