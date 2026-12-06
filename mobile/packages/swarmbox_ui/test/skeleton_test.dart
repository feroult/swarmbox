import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'support/golden.dart';

Future<bool> _breathes(WidgetTester tester, {bool reducedMotion = false}) async {
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: reducedMotion),
      child: MaterialApp(theme: SbTheme.dark(), home: const SbSkeleton(width: 80)),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
  // ignore: invalid_use_of_visible_for_testing_member
  return (tester.state(find.byType(SbSkeleton)) as dynamic).breathing as bool;
}

void main() {
  testWidgets('a skeleton breathes', (tester) async {
    expect(await _breathes(tester), isTrue);
  });

  testWidgets('a skeleton holds still under reduced motion', (tester) async {
    expect(await _breathes(tester, reducedMotion: true), isFalse);
  });

  testWidgets('the skeletons', (tester) async {
    await expectGoldens(
      tester,
      'skeletons',
      const Row(
        children: [
          SbSkeleton.circle(size: 44),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [SbSkeleton(width: 140, height: 14), SizedBox(height: 8), SbSkeleton(height: 10)],
            ),
          ),
        ],
      ),
      size: const Size(320, 90),
    );
  });
}
