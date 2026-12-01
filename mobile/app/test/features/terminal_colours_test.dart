import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/features/agent_detail/application/screen_poller.dart';
import 'package:swarmbox/features/agent_detail/domain/lens.dart';
import 'package:swarmbox/features/agent_detail/presentation/terminal_screen.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';

AgentScreen _screen(List<String> lines, [List<List<ScreenRun>>? styles]) => AgentScreen(
  serverTime: designMoment,
  seq: Seq.parse('e1:1'),
  agentId: 't1',
  lines: lines,
  sig: '0011223344556677',
  altScreen: false,
  styles: styles,
);

void main() {
  test('a plain screen: its marks read as runs, never shown; a text that looks like one loses its extra [', () {
    final s = screenText(_screen(['a [sel]b[/sel] [[sel] [err]x[/err] [REDACTED] [bg]menu[/bg]']));
    expect(s.lines, ['a b [sel] x [REDACTED] menu']);
    expect(s.styles.single, [
      const TermRun(at: 2, len: 1, inverse: true),
      const TermRun(at: 10, len: 1, fg: TermColor.index(1)),
      const TermRun(at: 23, len: 4, bg: TermColor.index(8)),
    ]);
  });

  test('the box\'s colours: an index, a #rrggbb, the flags; a line with none is plain', () {
    final s = screenText(
      _screen(
        ['ok', 'plain'],
        [
          [const ScreenRun(at: 0, len: 2, fg: 2, bg: '#1e1e2e', bold: true, underline: true)],
          [],
        ],
      ),
    );
    expect(s.lines, ['ok', 'plain'], reason: 'with styles, a [ is a [');
    expect(s.styles, [
      [const TermRun(at: 0, len: 2, fg: TermColor.index(2), bg: TermColor.rgb(0x1e1e2e), bold: true, underline: true)],
      <TermRun>[],
    ]);
  });

  test('a row keeps the spaces a background paints, loses the plain ones, and no blank row ends the screen', () {
    const screen = ScreenText(
      lines: ['❯ hi   ', '      ', '', '  '],
      styles: [
        [],
        [TermRun(at: 0, len: 4, bg: TermColor.index(8))],
        [],
        [],
      ],
    );
    expect(terminalRows(screen, 40).map((r) => r.$1), ['❯ hi', '    ']);
  });
}
