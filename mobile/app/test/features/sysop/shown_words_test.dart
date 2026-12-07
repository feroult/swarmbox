import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/features/sysop/application/sysop_home_provider.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

/// Prose already shown is never rewritten (the Studio's G85).
Goal _goal(GoalState state, String? reply) => Goal(
  goalId: 'g1',
  text: 'status?',
  source: GoalSource.app,
  state: state,
  createdAt: DateTime.utc(2026),
  reply: reply,
);

void main() {
  test('a final reply stays as it was shown, whatever a later snapshot says', () {
    final shown = ShownWords();
    expect(shown.of(_goal(GoalState.done, 'Two agents work.')), ('Two agents work.', false));
    expect(shown.of(_goal(GoalState.done, 'Two agents work. Also, later text.')), ('Two agents work.', false));
  });

  test('a snapshot without the words of a running goal never blanks them', () {
    final shown = ShownWords();
    shown.of(_goal(GoalState.running, 'Reading the tabs'));
    expect(shown.of(_goal(GoalState.running, null)), ('Reading the tabs', false));
  });

  test('words shown before a failure stay, and the failure is said under them', () {
    final shown = ShownWords();
    shown.of(_goal(GoalState.running, 'Reading the tabs'));
    expect(shown.of(_goal(GoalState.failed, 'lost: the sysop restarted')), ('Reading the tabs', true));
  });
}
