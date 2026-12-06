import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/agents/domain/agent_card.dart';
import 'package:swarmbox/features/agents/presentation/held_pulse.dart';

/// A card's live line between two pulses (mobile plan M83, §2 flaw 56).
void main() {
  const pulse = AgentPulse(label: 'pytest -q (118/142)', progress: 83);

  Future<void> show(WidgetTester tester, {AgentPulse? pulse, bool working = true}) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: HeldPulse(pulse: pulse, working: working, builder: (context, shown) => Text(shown?.label ?? 'summary')),
    ),
  );

  testWidgets('a pulse that lapses while the agent works stays for the grace, then the summary shows', (tester) async {
    await show(tester, pulse: pulse);
    await show(tester);
    expect(find.text(pulse.label), findsOneWidget);
    await tester.pump(HeldPulse.hold + const Duration(milliseconds: 1));
    expect(find.text('summary'), findsOneWidget);
  });

  testWidgets('when the agent stops working its pulse goes at once', (tester) async {
    await show(tester, pulse: pulse);
    await show(tester, working: false);
    expect(find.text('summary'), findsOneWidget);
  });
}
