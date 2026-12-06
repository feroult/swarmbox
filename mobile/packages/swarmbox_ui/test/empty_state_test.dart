import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'support/golden.dart';

void main() {
  testWidgets('a screen reader hears the title as a header, not the illustration', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: SbTheme.dark(),
        home: const Scaffold(body: SbEmptyState(title: 'Nothing here')),
      ),
    );
    expect(tester.getSemantics(find.text('Nothing here')), matchesSemantics(label: 'Nothing here', isHeader: true));
    expect(find.bySemanticsLabel(RegExp('codex|claude')), findsNothing);
    semantics.dispose();
  });

  testWidgets('the empty state', (tester) async {
    await expectGoldens(
      tester,
      'empty_state',
      SbEmptyState(
        title: 'No sessions yet',
        body: 'Start an agent in one of your repositories, or ask the sysop to.',
        actions: [
          FilledButton(onPressed: () {}, child: const Text('New session')),
          OutlinedButton(onPressed: () {}, child: const Text('Ask the sysop')),
        ],
      ),
      size: const Size(390, 420),
    );
  });
}
