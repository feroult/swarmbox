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

  testWidgets('compact, the dock is one 48 px row with its controls still 48 px', (tester) async {
    // In a column, as at the foot of a screen.
    await tester.pumpWidget(
      MaterialApp(
        theme: SbTheme.dark(),
        home: const Scaffold(
          body: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [SbDock(placeholder: 'Steer…', stopLabel: 'Stop', speakLabel: 'Speak', compact: true)],
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(SbDock)).height, 48 + SbDock.compactPadding.vertical);
    expect(tester.getSize(find.byKey(const Key('dock-capsule'))).height, 48);
    expect(tester.getSize(find.byKey(const Key('dock-speak'))).height, 48);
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

  testWidgets('with a field: typed text shows Send in Speak\'s place, and Send sends it', (tester) async {
    final sent = <String>[];
    final text = TextEditingController();
    addTearDown(text.dispose);
    await _pump(
      tester,
      SbDock(
        placeholder: 'Tell the sysop…',
        speakLabel: 'Speak',
        controller: text,
        onSubmit: sent.add,
        sendLabel: 'Send',
      ),
    );
    expect(find.byKey(const Key('dock-send')), findsNothing);
    await tester.enterText(find.byKey(const Key('dock-field')), 'run the tests');
    await tester.pump();
    await tester.tap(find.byKey(const Key('dock-send')));
    expect(sent, ['run the tests']);
  });

  testWidgets('Speak held: a press starts, a release ends; slid left past the distance, it discards', (tester) async {
    final calls = <String>[];
    await _pump(
      tester,
      SbDock(
        placeholder: 'Tell the sysop…',
        speakLabel: 'Speak',
        onSpeakStart: () => calls.add('start'),
        onSpeakSlide: (armed) => calls.add('slide $armed'),
        onSpeakEnd: ({required discard}) => calls.add('end $discard'),
      ),
    );
    final speak = tester.getCenter(find.byKey(const Key('dock-speak')));
    var g = await tester.startGesture(speak);
    await g.up();
    g = await tester.startGesture(speak);
    await g.moveBy(const Offset(-100, 0));
    await g.moveBy(const Offset(60, 0));
    await g.moveBy(const Offset(-60, 0));
    await g.up();
    expect(calls, ['start', 'end false', 'start', 'slide true', 'slide false', 'slide true', 'end true']);
  });

  testWidgets('Speak is felt: a press, each crossing of the discard line, and the release', (tester) async {
    final felt = <SbHaptic>[];
    await _pump(
      tester,
      SbDock(placeholder: 'Tell the sysop…', speakLabel: 'Speak', onSpeakStart: () {}, onHaptic: felt.add),
    );
    final g = await tester.startGesture(tester.getCenter(find.byKey(const Key('dock-speak'))));
    await g.moveBy(const Offset(-100, 0));
    await g.moveBy(const Offset(60, 0));
    await g.up();
    expect(felt, [SbHaptic.medium, SbHaptic.selection, SbHaptic.selection, SbHaptic.light]);
  });

  testWidgets('Speak disabled: no hold, and a tap still reaches onSpeak (to say why)', (tester) async {
    final calls = <String>[];
    await _pump(
      tester,
      SbDock(
        placeholder: 'Tell the sysop…',
        speakLabel: 'Speak',
        speakEnabled: false,
        onSpeak: () => calls.add('why'),
        onSpeakStart: () => calls.add('start'),
      ),
    );
    await tester.tap(find.byKey(const Key('dock-speak')));
    expect(calls, ['why']);
  });
}
