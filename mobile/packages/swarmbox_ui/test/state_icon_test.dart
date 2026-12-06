import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'support/golden.dart';

void main() {
  testWidgets('every state has its own icon', (tester) async {
    final icons = {for (final s in SbState.values) SbStateIcon.iconOf(s)};
    expect(icons, hasLength(SbState.values.length));
  });

  testWidgets('the state icons', (tester) async {
    await expectGoldens(
      tester,
      'state_icons',
      Wrap(spacing: 12, runSpacing: 12, children: [for (final s in SbState.values) SbStateIcon(s, size: 28)]),
    );
  });
}
