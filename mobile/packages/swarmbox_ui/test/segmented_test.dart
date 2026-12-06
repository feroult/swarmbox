import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

void main() {
  testWidgets('a change is felt as a selection click; the chosen one is not', (tester) async {
    final felt = <SbHaptic>[];
    final chosen = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: SbTheme.dark(),
        home: Scaffold(
          body: SbSegmented<int>(
            options: const [(1, 'One'), (2, 'Two')],
            selected: 1,
            onChanged: chosen.add,
            onHaptic: felt.add,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('segment-One')));
    await tester.tap(find.byKey(const Key('segment-Two')));
    expect(felt, [SbHaptic.selection]);
    expect(chosen, [2]);
  });
}
