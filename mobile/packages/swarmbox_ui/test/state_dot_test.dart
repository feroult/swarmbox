import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'support/golden.dart';

Future<bool> _pulses(WidgetTester tester, SbDot dot, {bool reducedMotion = false}) async {
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: reducedMotion),
      child: MaterialApp(theme: SbTheme.dark(), home: SbStateDot(dot)),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
  // ignore: invalid_use_of_visible_for_testing_member
  return (tester.state(find.byType(SbStateDot)) as dynamic).pulsing as bool;
}

void main() {
  testWidgets('only working and blocked pulse', (tester) async {
    for (final dot in SbDot.values) {
      expect(await _pulses(tester, dot), dot == SbDot.working || dot == SbDot.blocked, reason: dot.name);
    }
  });

  testWidgets('nothing pulses under reduced motion', (tester) async {
    expect(await _pulses(tester, SbDot.working, reducedMotion: true), isFalse);
    expect(await _pulses(tester, SbDot.blocked, reducedMotion: true), isFalse);
  });

  testWidgets('the dots', (tester) async {
    await expectGoldens(
      tester,
      'state_dots',
      Row(
        children: [
          for (final dot in SbDot.values)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Transform.scale(scale: 3, child: SbStateDot(dot)),
            ),
        ],
      ),
      size: const Size(240, 60),
    );
  });
}
