import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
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
  testWidgets('a tap opens at once, and does not point', (tester) async {
    var points = 0, opens = 0;
    await _pump(tester, _tile(onPoint: () => points++, onOpen: () => opens++));
    await tester.tap(find.byType(SbAgentTile));
    expect((points, opens), (0, 1), reason: 'no wait for a second tap: a tap is the open');
  });

  testWidgets('a double tap is two opens of the same Lens, never a point', (tester) async {
    var points = 0, opens = 0;
    await _pump(tester, _tile(onPoint: () => points++, onOpen: () => opens++));
    await tester.tap(find.byType(SbAgentTile));
    await tester.pump(kDoubleTapMinTime);
    await tester.tap(find.byType(SbAgentTile));
    await tester.pumpAndSettle();
    expect(points, 0);
  });

  testWidgets('a long press asks for the quick actions, and does not open', (tester) async {
    var long = 0, opens = 0;
    await _pump(tester, _tile(onLongPress: () => long++, onOpen: () => opens++, onPoint: () {}));
    await tester.longPress(find.byType(SbAgentTile));
    expect((long, opens), (1, 0));
  });

  testWidgets('touch-down answers at once: the tile darkens under the finger', (tester) async {
    await _pump(tester, _tile(onPoint: () {}, onOpen: () {}));
    Color background() =>
        ((tester.widget<AnimatedContainer>(find.byType(AnimatedContainer)).decoration!) as BoxDecoration).color!;
    final rest = background();
    final gesture = await tester.startGesture(tester.getCenter(find.byType(SbAgentTile)));
    await tester.pump(kPressTimeout);
    expect(background(), isNot(rest));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(background(), rest);
  });

  testWidgets('a screen reader hears name, agent, state and branch; its tap opens, Point at is an action', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var points = 0, opens = 0, long = 0;
    await _pump(
      tester,
      _tile(onPoint: () => points++, onOpen: () => opens++, onLongPress: () => long++, pointed: true),
      screenReader: true,
    );
    final node = tester.getSemantics(find.byType(SbAgentTile));
    expect(node.label, 'Auth Retry Fix, claude, working 83%, auth-retry');
    expect(node.flagsCollection.isSelected, Tristate.isTrue);
    final data = node.getSemanticsData();
    // The tap's hint ("Open") is carried as an override, and Point at as the one named action.
    final named = {
      for (final id in data.customSemanticsActionIds!) CustomSemanticsAction.getAction(id)!.label ?? 'hint': id,
    };
    expect(named.keys, containsAll(['Point at', 'hint']));
    expect(CustomSemanticsAction.getAction(named['hint']!)!.hint, 'Open');
    final tile = find.semantics.byLabel('Auth Retry Fix, claude, working 83%, auth-retry');
    tester.semantics
      ..tap(tile)
      ..customAction(tile, const CustomSemanticsAction(label: 'Point at'))
      ..longPress(tile);
    expect((opens, points, long), (1, 1, 1));
    semantics.dispose();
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
