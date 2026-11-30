import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'support/golden.dart';

SbAgentTile _tile({
  String name = 'Auth Retry Fix',
  String status = 'working 83%',
  SbDot dot = SbDot.working,
  String sprite = 'claude',
  bool pointed = false,
  VoidCallback? onPoint,
  VoidCallback? onOpen,
  VoidCallback? onLongPress,
}) => SbAgentTile(
  sprite: sprite,
  name: name,
  status: status,
  dot: dot,
  pointed: pointed,
  semanticsLabel: '$name, claude, $status, auth-retry',
  pointLabel: 'Point at',
  openLabel: 'Open',
  onPoint: onPoint,
  onOpen: onOpen,
  onLongPress: onLongPress,
);

Future<void> _pump(WidgetTester tester, Widget tile, {bool screenReader = false}) => tester.pumpWidget(
  MediaQuery(
    data: MediaQueryData(accessibleNavigation: screenReader, disableAnimations: true),
    child: MaterialApp(
      theme: SbTheme.dark(),
      home: Scaffold(body: Center(child: tile)),
    ),
  ),
);

void main() {
  testWidgets('a tap points, after the double-tap timeout, and does not open', (tester) async {
    var points = 0, opens = 0;
    await _pump(tester, _tile(onPoint: () => points++, onOpen: () => opens++));
    await tester.tap(find.byType(SbAgentTile));
    expect(points, 0, reason: 'a single tap waits for a possible second one');
    await tester.pump(kDoubleTapTimeout);
    expect((points, opens), (1, 0));
  });

  testWidgets('a double tap opens, and does not point', (tester) async {
    var points = 0, opens = 0;
    await _pump(tester, _tile(onPoint: () => points++, onOpen: () => opens++));
    await tester.tap(find.byType(SbAgentTile));
    await tester.pump(kDoubleTapMinTime);
    await tester.tap(find.byType(SbAgentTile));
    await tester.pumpAndSettle();
    expect((points, opens), (0, 1));
  });

  testWidgets('a long press asks for the quick actions', (tester) async {
    var long = 0;
    await _pump(tester, _tile(onLongPress: () => long++, onPoint: () {}));
    await tester.longPress(find.byType(SbAgentTile));
    expect(long, 1);
  });

  testWidgets('touch-down answers at once: the tile darkens before the tap is decided', (tester) async {
    await _pump(tester, _tile(onPoint: () {}, onOpen: () {}));
    Color background() =>
        ((tester.widget<AnimatedContainer>(find.byType(AnimatedContainer)).decoration!) as BoxDecoration).color!;
    final rest = background();
    final gesture = await tester.startGesture(tester.getCenter(find.byType(SbAgentTile)));
    await tester.pump(kPressTimeout);
    expect(background(), isNot(rest));
    await gesture.up();
    await tester.pump(kDoubleTapTimeout);
    expect(background(), rest);
  });

  testWidgets('a screen reader hears name, agent, state and branch, and has Point at and Open', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, _tile(onPoint: () {}, onOpen: () {}, pointed: true));
    final node = tester.getSemantics(find.byType(SbAgentTile));
    expect(node.label, 'Auth Retry Fix, claude, working 83%, auth-retry');
    expect(node.getSemanticsData().customSemanticsActionIds, hasLength(2));
    expect(node.flagsCollection.isSelected, Tristate.isTrue);
    semantics.dispose();
  });

  testWidgets('with a screen reader, activating it opens it', (tester) async {
    var points = 0, opens = 0;
    await _pump(tester, _tile(onPoint: () => points++, onOpen: () => opens++), screenReader: true);
    await tester.tap(find.byType(SbAgentTile));
    await tester.pumpAndSettle();
    expect((points, opens), (0, 1));
  });

  testWidgets('the rail\'s tiles', (tester) async {
    await expectGoldens(
      tester,
      'agent_tiles',
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _tile(pointed: true),
          _tile(name: 'Backoff Cap', status: 'blocked', dot: SbDot.blocked, sprite: 'agy'),
          _tile(name: 'Rate Limits', status: 'done', dot: SbDot.done, sprite: 'opencode'),
          _tile(name: 'App Flutter UX', status: 'idle', dot: SbDot.idle),
          _tile(name: 'A name far too long for the rail', status: 'error', dot: SbDot.error, sprite: 'codex'),
          _tile(name: 'podman', status: 'working', sprite: 'shell'),
        ],
      ),
      size: const Size(520, 260),
    );
  });

  testWidgets('a note under the state, in the tone of what it asks; dimmed when stale', (tester) async {
    await expectGoldens(
      tester,
      'agent_tile_notes',
      Row(
        children: [
          SbAgentTile(
            sprite: 'agy',
            name: 'Backoff Cap',
            status: 'blocked',
            dot: SbDot.blocked,
            semanticsLabel: 'Backoff Cap',
            pointLabel: 'Point at',
            openLabel: 'Open',
            note: 'Wants to run sudo apt-get install libpq-dev.',
            noteTone: SbTone.waiting,
          ),
          const SizedBox(width: 8),
          SbAgentTile(
            sprite: 'claude',
            name: 'Auth Retry Fix',
            status: 'working 83%',
            dot: SbDot.working,
            semanticsLabel: 'Auth Retry Fix',
            pointLabel: 'Point at',
            openLabel: 'Open',
            note: 'Found the failing test.',
            noteDim: true,
          ),
        ],
      ),
      size: const Size(390, 190),
    );
  });
}
