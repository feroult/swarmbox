import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'support/golden.dart';

Future<void> _pump(WidgetTester tester, Widget child, {bool reducedMotion = false, bool tickers = true}) =>
    tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: reducedMotion),
        child: MaterialApp(
          theme: SbTheme.dark(),
          home: TickerMode(
            enabled: tickers,
            child: Center(child: child),
          ),
        ),
      ),
    );

bool _moving(WidgetTester tester) =>
    // ignore: invalid_use_of_visible_for_testing_member
    (tester.state(find.byType(SbSwarmCube)) as dynamic).moving as bool;

void main() {
  testWidgets('the swarm flies while animated, and a finger on it does no harm', (tester) async {
    await _pump(tester, const SbSwarmCube());
    expect(_moving(tester), isTrue);
    final finger = await tester.startGesture(tester.getCenter(find.byType(SbSwarmCube)));
    await tester.pump(const Duration(milliseconds: 500));
    await finger.moveBy(const Offset(20, 10));
    await tester.pump(const Duration(milliseconds: 500));
    await finger.up();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox()); // disposed with its ticker
  });

  testWidgets('left alone it comes to rest (no frame asked), and a touch wakes it', (tester) async {
    await _pump(tester, const SbSwarmCube());
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(minutes: 1),
    );
    expect(_moving(tester), isFalse);
    final finger = await tester.startGesture(tester.getCenter(find.byType(SbSwarmCube)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_moving(tester), isTrue);
    await finger.up();
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(minutes: 1),
    );
    expect(_moving(tester), isFalse);
  });

  testWidgets('reduced motion: the cube assembled and still, no ticker', (tester) async {
    await _pump(tester, const SbSwarmCube(), reducedMotion: true);
    expect(_moving(tester), isFalse);
  });

  testWidgets('a still mark (animate: false) never ticks', (tester) async {
    await _pump(tester, const SbSwarmCube(size: 64, animate: false));
    expect(_moving(tester), isFalse);
  });

  testWidgets('it pauses while its route is hidden', (tester) async {
    await _pump(tester, const SbSwarmCube(), tickers: false);
    expect(_moving(tester), isFalse, reason: 'a muted ticker does not tick');
    await _pump(tester, const SbSwarmCube());
    expect(_moving(tester), isTrue, reason: 'shown again, it goes on');
  });

  testWidgets('its label, when it has one, is an image for a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, const SbSwarmCube(semanticLabel: 'SwarmBox'), reducedMotion: true);
    expect(find.bySemanticsLabel('SwarmBox'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the cube assembled (reduced motion), and the small mark', (tester) async {
    await expectGoldens(
      tester,
      'swarm_cube',
      const Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [SbSwarmCube(size: 200), SbCubeMark(size: 64), SbCubeMark(), SbCubeMark(size: 16)],
      ),
      size: const Size(420, 240),
    );
  });
}
