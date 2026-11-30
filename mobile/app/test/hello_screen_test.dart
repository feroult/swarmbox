import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/app.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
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

  group('the demo box', () {
    Future<DemoLink> pumpDemo(WidgetTester tester) async {
      final link = DemoLink();
      addTearDown(link.close);
      await tester.pumpWidget(
        ProviderScope(overrides: [boxLinkProvider.overrideWithValue(link)], child: const SwarmBoxApp()),
      );
      await tester.pump();
      return link;
    }

    testWidgets('shows the box in one line, what waits for you, and that it is a demo', (tester) async {
      await pumpDemo(tester);
      expect(find.text('devbox · 6 tabs · 2 busy'), findsOneWidget);
      expect(find.text('1 thing waits for you'), findsOneWidget);
      expect(find.byKey(const Key('demo-badge')), findsOneWidget);
    });

    testWidgets('follows the box as it changes', (tester) async {
      final link = await pumpDemo(tester);
      // One change per frame: each new state reaches the screen on the next one.
      link.box.setStatus('t4', AgentState.working, message: 'writing the plan');
      await tester.pump();
      link.box.decide('ap_9', allow: true);
      await tester.pump();
      expect(find.text('devbox · 6 tabs · 3 busy'), findsOneWidget);
      expect(find.text('nothing waits for you'), findsOneWidget);
    });
  });

  testWidgets('without a box, no box line', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: SwarmBoxApp()));
    await tester.pump();
    expect(find.byKey(const Key('box-summary')), findsNothing);
    expect(find.byKey(const Key('demo-badge')), findsNothing);
  });
}
