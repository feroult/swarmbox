import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/app.dart';
import 'package:swarmbox/features/settings/application/theme_flavor.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' hide Step;
import 'package:swarmbox_ui/swarmbox_ui.dart';

Color _background(WidgetTester tester) => Theme.of(tester.element(find.byType(Scaffold))).scaffoldBackgroundColor;

void main() {
  testWidgets('the screen shows the title, the greeting and the protocol version', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: SwarmBoxApp()));
    expect(find.text('SwarmBox'), findsOneWidget);
    expect(find.text('Hello from the box'), findsOneWidget);
    expect(find.text('protocol $protocolVersion'), findsOneWidget);
  });

  testWidgets('the button switches Mocha to Latte and back', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: SwarmBoxApp()));
    expect(_background(tester), mochaPalette.bg);

    await tester.tap(find.byKey(const Key('toggle-theme')));
    await tester.pumpAndSettle();
    expect(_background(tester), lattePalette.bg);
    expect(find.text('Switch to Mocha'), findsOneWidget);

    await tester.tap(find.byKey(const Key('toggle-theme')));
    await tester.pumpAndSettle();
    expect(_background(tester), mochaPalette.bg);
  });

  testWidgets('?theme=latte opens in Latte', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          initialFlavorProvider.overrideWithValue(flavorFromQuery({'theme': 'latte'})!),
        ],
        child: const SwarmBoxApp(),
      ),
    );
    expect(_background(tester), lattePalette.bg);
  });
}
