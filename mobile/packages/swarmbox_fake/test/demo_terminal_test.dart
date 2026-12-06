import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:test/test.dart';

/// The demo's terminal wraps like Claude Code: at words, never mid-word (mobile plan M93, flaw 65).
void main() {
  final escape = RegExp(r'\x1b\[[0-9;]*[A-Za-z]');
  String plain(String s) => s.replaceAll(escape, '');

  test('a long line wraps at its words, each continuation under the text it continues', () {
    const line = '● The failures share one cause: the expiry check uses < where the spec says <=.';
    final rows = DemoTerminal.wrapLine(line, 30);
    expect(rows, ['● The failures share one', '  cause: the expiry check uses', '  < where the spec says <=.']);
  });

  test('colour escapes take no room and stay with their words', () {
    const line = '\x1b[1m> plan the change differently and then run the tests\x1b[0m';
    final rows = DemoTerminal.wrapLine(line, 20);
    for (final r in rows) {
      expect(plain(r).length, lessThanOrEqualTo(20));
    }
    expect(rows.map(plain).join(' ').replaceAll(RegExp(' +'), ' '), plain(line));
    expect(rows.first, startsWith('\x1b[1m'));
    expect(rows.last, endsWith('\x1b[0m'));
  });

  test('a word longer than a row is broken where it must; a line that fits is left alone', () {
    expect(DemoTerminal.wrapLine('x' * 25, 10).map((r) => r.length), [10, 10, 5]);
    expect(DemoTerminal.wrapLine('short line', 80), ['short line']);
  });

  test('the replay of every tab on a phone-wide terminal cuts no word', () {
    final box = FakeBox.design();
    for (final a in box.snapshot.agents) {
      final rows = plain(DemoTerminal(box, a.agentId).replay(cols: 38)).split('\r\n');
      for (final r in rows) {
        expect(r.runes.length, lessThanOrEqualTo(38), reason: 'a row the terminal itself would cut: "$r"');
      }
    }
  });
}
