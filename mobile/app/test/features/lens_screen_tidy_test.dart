import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/features/agent_detail/presentation/lens_sections.dart';

void main() {
  test('a screen loses the blank padding at its ends, and a run of blank lines is one', () {
    final padded = [
      '',
      '',
      ' ▐▛███▛█   Claude Code',
      '',
      '',
      '',
      '',
      '❯ say hi',
      '● Hi!',
      '',
      '',
      '  ⏵⏵ bypass permissions on',
      '',
      '',
    ];
    expect(tidyScreen(padded), [' ▐▛███▛█   Claude Code', '', '❯ say hi', '● Hi!', '', '  ⏵⏵ bypass permissions on']);
    expect(tidyScreen(['', '  ', '']), isEmpty);
  });

  test('a rule the width of the window is a break, not a block of wrapped lines', () {
    expect(tidyScreen(['● Done.', '─' * 200, '❯ next', '━━━━━━━━━━', '  ─ ~/demo ─ Sonnet 5.5']), [
      '● Done.',
      '',
      '❯ next',
      '',
      '  ─ ~/demo ─ Sonnet 5.5',
    ]);
  });
}
