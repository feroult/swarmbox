import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'support/golden.dart';

const _target = SbTarget(sprite: 'claude', name: 'Auth Retry Fix');

Future<void> _pump(WidgetTester tester, SbDock dock) => tester.pumpWidget(
  MaterialApp(
    theme: SbTheme.dark(),
    home: Scaffold(
      body: Align(alignment: Alignment.bottomCenter, child: dock),
    ),
  ),
);

void main() {
  testWidgets('each part does its own thing', (tester) async {
    final calls = <String>[];
    await _pump(
      tester,
      SbDock(
        placeholder: 'Steer…',
        target: _target,
        stopLabel: 'Stop',
        speakLabel: 'Speak',
        onCapsule: () => calls.add('capsule'),
        onClearTarget: () => calls.add('clear'),
        onStop: () => calls.add('stop'),
        onSpeak: () => calls.add('speak'),
      ),
    );
    for (final key in ['dock-target', 'dock-capsule', 'dock-stop', 'dock-speak']) {
      await tester.tap(find.byKey(Key(key)));
    }
    expect(calls, ['clear', 'capsule', 'stop', 'speak']);
  });

  testWidgets('without a goal running there is no Stop, and without a target no chip', (tester) async {
    await _pump(tester, const SbDock(placeholder: 'Tell the sysop…', speakLabel: 'Speak', speakWithLabel: true));
    expect(find.byKey(const Key('dock-stop')), findsNothing);
    expect(find.byKey(const Key('dock-target')), findsNothing);
    expect(find.text('Speak'), findsOneWidget);
  });

  testWidgets('a screen reader hears Stop and Speak by name', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      SbDock(placeholder: 'Steer…', stopLabel: 'Stop', speakLabel: 'Speak', onStop: () {}, onSpeak: () {}),
    );
    expect(find.bySemanticsLabel('Stop'), findsOneWidget);
    expect(find.bySemanticsLabel('Speak'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the docks of screens 04 and 05', (tester) async {
    await expectGoldens(
      tester,
      'docks',
      const Column(
        children: [
          SbDock(placeholder: 'Steer…', target: _target, stopLabel: 'Stop', speakLabel: 'Speak'),
          SbDock(placeholder: 'Tell the sysop…', target: _target, speakLabel: 'Speak', speakWithLabel: true),
          SbDock(placeholder: 'Tell the sysop…', speakLabel: 'Speak', speakWithLabel: true),
        ],
      ),
      size: const Size(390, 230),
    );
  });
}
