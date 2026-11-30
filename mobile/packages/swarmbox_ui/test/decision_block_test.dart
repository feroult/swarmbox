import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'support/golden.dart';

SbDecisionBlock _approval({VoidCallback? onAllow, VoidCallback? onCancel}) => SbDecisionBlock(
  question: 'Allow in shop-api?',
  timeLeft: '0:47',
  command: 'sudo apt-get install -y libpq-dev',
  risk: 'high risk',
  reasons: const ['sudo', 'system package'],
  primaryLabel: 'Allow',
  secondaryLabel: 'Cancel',
  onPrimary: onAllow,
  onSecondary: onCancel,
);

Future<void> _pump(WidgetTester tester, Widget child, {double textScale = 1}) => tester.pumpWidget(
  MediaQuery(
    data: MediaQueryData(size: const Size(390, 844), textScaler: TextScaler.linear(textScale)),
    child: MaterialApp(
      theme: SbTheme.dark(),
      home: Scaffold(
        body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: child),
      ),
    ),
  ),
);

void main() {
  testWidgets('the two buttons do what they say', (tester) async {
    var allowed = 0, cancelled = 0;
    await _pump(tester, _approval(onAllow: () => allowed++, onCancel: () => cancelled++));
    await tester.tap(find.text('Allow'));
    await tester.tap(find.text('Cancel'));
    expect((allowed, cancelled), (1, 1));
  });

  testWidgets('it shows the action exactly, and the risk before the reasons', (tester) async {
    await _pump(tester, _approval());
    expect(find.text('sudo apt-get install -y libpq-dev'), findsOneWidget);
    expect(find.textContaining('high risk · sudo · system package', findRichText: true), findsOneWidget);
  });

  testWidgets('at 200 % text it still fits a phone, nothing overflows', (tester) async {
    await _pump(tester, _approval(), textScale: 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an approval and a question', (tester) async {
    await expectGoldens(
      tester,
      'decision_blocks',
      Column(
        children: [
          _approval(onAllow: () {}, onCancel: () {}),
          const SizedBox(height: 12),
          SbDecisionBlock(
            question: 'Backoff Cap asks to run a command',
            detail: 'It wants to delete the build output before it builds again.',
            command: 'Bash(rm -rf dist)',
            reasons: const ['the agent\'s own permission dialog'],
            primaryLabel: 'Yes',
            secondaryLabel: 'No',
            onPrimary: () {},
            onSecondary: () {},
          ),
        ],
      ),
      size: const Size(390, 470),
    );
  });
}
