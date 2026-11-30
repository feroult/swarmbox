import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';
import 'package:swarmbox_ui/testing.dart';

/// Draws [child] in both themes, still (no animation), with the real fonts, and compares each with its golden
/// `goldens/<name>.<mocha|latte>.png`. Goldens are made on Linux (`flutter test --update-goldens`), like CI's.
Future<void> expectGoldens(WidgetTester tester, String name, Widget child, {Size size = const Size(390, 200)}) async {
  await loadSbFonts();
  for (final flavor in SbFlavor.values) {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: SbTheme.of(flavor),
          home: Scaffold(
            body: RepaintBoundary(
              key: const Key('golden'),
              child: Padding(padding: const EdgeInsets.all(16), child: child),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(find.byKey(const Key('golden')), matchesGoldenFile('goldens/$name.${flavor.name}.png'));
  }
}
