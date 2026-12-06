import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'fake_box.dart';

/// The demo box's live terminal of one tab (m-v1 1.13, `WS /agents/{id}/terminal/ws`): the bytes its stream would
/// paint. [replay] is what a fresh terminal starts from: the session so far (some history to scroll back through) and
/// the tab's screen in colour; [update] repaints the screen in place when the tab's state moved, as an agent's TUI
/// redraws its last lines, so the history above stays.
///
/// A line wider than the terminal wraps at a word, as Claude Code's own output does, with its continuation under the
/// text it continues (after a `●`, a `>` or a list number), never cut mid-word by the terminal (M93).
class DemoTerminal {
  DemoTerminal(this.box, this.agentId);

  final FakeBox box;
  final String agentId;

  /// The screen lines painted last, which [update] moves back over, and how many rows they took.
  List<String> _shown = const [];
  int _rows = 0;

  /// The session so far and the screen, for a terminal [cols] wide: what follows a replay frame.
  String replay({int cols = 80}) {
    final a = box.agent(agentId);
    _shown = box.screen(agentId).lines;
    _rows = _rowsOf(_shown, cols);
    final history = a.kind == AgentKind.shell ? _shellHistory(a) : _agentHistory(a);
    return '\x1b[0m${[
      for (final l in [...history, for (final l in _shown) colourLine(l)]) ...wrapLine(l, cols),
    ].join('\r\n')}';
  }

  /// The screen again where it changed (null: it did not): back up over the lines painted last, write the new ones,
  /// clear what is left below.
  String? update({int cols = 80}) {
    final now = box.screen(agentId).lines;
    if (_sameLines(now, _shown)) return null;
    final up = _rows > 1 ? '\x1b[${_rows - 1}A' : '';
    _shown = now;
    _rows = _rowsOf(now, cols);
    return '$up\r${[for (final l in now)
      for (final row in wrapLine(colourLine(l), cols)) '$row\x1b[K'].join('\r\n')}\x1b[J';
  }

  /// How many rows [lines] take in a terminal [cols] wide (a longer line wraps at its words).
  static int _rowsOf(List<String> lines, int cols) => lines.fold(0, (n, l) => n + wrapLine(l, cols).length);

  static final _escape = RegExp(r'\x1b\[[0-9;]*[A-Za-z]');

  /// Where a continuation starts: after the line's indent and its marker (`● `, `> `, `✻ `, `└ `, `⎿ `, `❯ `, `1. `).
  static final _marker = RegExp(r'^ *(?:[●✻>└❯⎿] |\d+\. )?');

  /// [line] (which may carry colour escapes, zero wide) as the rows of a terminal [cols] wide: broken at the last space
  /// that fits, each continuation indented under the text it continues; a word longer than a row is broken where it
  /// must. A line that fits is one row, as it is.
  static List<String> wrapLine(String line, int cols) {
    final plain = line.replaceAll(_escape, '');
    if (cols <= 0 || plain.runes.length <= cols) return [line];
    var indent = _marker.firstMatch(plain)!.group(0)!.runes.length;
    if (indent > cols ~/ 2) indent = 0;
    // The line as visible characters, each with the escapes just before it.
    final chars = <(String, String)>[];
    var pending = '';
    for (var i = 0; i < line.length;) {
      final m = _escape.matchAsPrefix(line, i);
      if (m != null) {
        pending += m.group(0)!;
        i = m.end;
        continue;
      }
      final char = i + 1 < line.length && _isLead(line.codeUnitAt(i)) ? line.substring(i, i + 2) : line[i];
      chars.add((pending, char));
      pending = '';
      i += char.length;
    }
    final rows = <String>[];
    var start = 0;
    var first = true;
    while (start < chars.length) {
      final room = first ? cols : cols - indent;
      if (chars.length - start <= room) {
        rows.add(_row(chars, start, chars.length, first ? 0 : indent) + pending);
        break;
      }
      // The last space within the room (the space itself ends the row); none: a hard break at the room.
      var cut = -1;
      for (var j = start + room; j > start; j--) {
        if (chars[j].$2 == ' ') {
          cut = j;
          break;
        }
      }
      final end = cut < 0 ? start + room : cut;
      rows.add(_row(chars, start, end, first ? 0 : indent));
      start = end;
      // The spaces at the break are not carried to the next row (their escapes are).
      var carried = '';
      while (start < chars.length && chars[start].$2 == ' ') {
        carried += chars[start].$1;
        start++;
      }
      if (start < chars.length) chars[start] = (carried + chars[start].$1, chars[start].$2);
      first = false;
    }
    return rows;
  }

  static bool _isLead(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

  static String _row(List<(String, String)> chars, int from, int to, int indent) {
    final b = StringBuffer(' ' * indent);
    for (var i = from; i < to; i++) {
      b
        ..write(chars[i].$1)
        ..write(chars[i].$2);
    }
    return b.toString();
  }

  static bool _sameLines(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// One line of the demo's screen in the colours an agent's TUI gives it: its prompt bold, a tool call green, a
  /// spinner yellow, the selected choice of a dialog cyan, a result dim.
  static String colourLine(String line) {
    const reset = '\x1b[0m';
    if (line.startsWith('> ')) return '\x1b[1m$line$reset';
    if (line.startsWith('● ')) return '\x1b[32m●$reset${line.substring(1)}';
    if (line.startsWith('✻ ')) return '\x1b[33m$line$reset';
    if (line.trimLeft().startsWith('❯ ')) return '\x1b[36m$line$reset';
    if (line.trimLeft().startsWith('└ ')) return '\x1b[2m$line$reset';
    return line;
  }

  static List<String> _agentHistory(Agent a) {
    const g = '\x1b[32m', y = '\x1b[33m', d = '\x1b[2m', b = '\x1b[1m', r = '\x1b[0m', c = '\x1b[36m';
    return [
      '$c╭────────────────────╮$r',
      '$c│$r $b✻ Welcome back$r     $c│$r',
      '$c╰────────────────────╯$r',
      '  ${d}cwd: ${a.cwd}$r',
      '',
      '$b> what changed in retry since 0.1.3?$r',
      '',
      '$g●$r Bash(git log --oneline v0.1.3.. src/retry)',
      '  $d└ e3b0c44 retry: honour Retry-After on 503$r',
      '    ${d}9f86d08 retry: backoff cap per route$r',
      '    ${d}2c26b46 retry: jitter from a seeded clock$r',
      '    ${d}fcde2b2 retry: drop the legacy sleep loop$r',
      '',
      '$g●$r Four changes since 0.1.3:',
      '  1. A 503 with Retry-After waits that long.',
      '  2. Each route can cap its backoff.',
      '  3. Jitter comes from a seeded clock, so',
      '     the tests are deterministic.',
      '  4. The old sleep loop is gone.',
      '',
      '$g●$r Read(src/retry/policy.py)',
      '  $d└ Read 214 lines$r',
      '$g●$r Read(docs/retry.md)',
      '  $d└ Read 88 lines$r',
      '',
      '$g●$r The docs still describe the sleep loop;',
      '  I will update them once the tests pass.',
      '',
      '$b> read the failing tests first$r',
      '',
      '$g●$r Read(tests/test_retry.py)',
      '  $d└ Read 142 lines$r',
      '$g●$r Bash(pytest -q tests/test_retry.py)',
      '  $d└ ..........F.....F..$r',
      '    ${y}2 failed$r, ${g}140 passed$r in 3.41s',
      '',
      '$g●$r The failures share one cause: the expiry',
      '  check uses < where the spec says <=.',
      '',
      '$g●$r Update(src/retry/policy.py)',
      '  $d└ Updated with 1 addition and 1 removal$r',
      '      ${d}88$r -    if now < expires_at:',
      '      ${d}88$r +    if now <= expires_at:',
      '',
      '$g●$r Bash(git diff --stat)',
      '  $d└ src/retry/policy.py | 2 +-$r',
      '',
    ];
  }

  static List<String> _shellHistory(Agent a) {
    const g = '\x1b[32m', bl = '\x1b[34m', d = '\x1b[2m', r = '\x1b[0m', y = '\x1b[33m';
    final p = '$g${a.title}$r:$bl~$r\$';
    return [
      '$p git status -sb',
      '## main...origin/main',
      ' M src/retry/policy.py',
      '$p git log --oneline -4',
      '${y}e3b0c44$r fix: retry expiry is inclusive',
      '${y}9f86d08$r feat: backoff cap per route',
      '${y}2c26b46$r chore: bump httpx',
      '${y}fcde2b2$r test: flaky clock in retry tests',
      '$p ls',
      '${bl}docs$r  ${bl}src$r  ${bl}tests$r  pyproject.toml  README.md',
      '$p pytest -q',
      '$d........................................$r',
      '${g}142 passed$r in 3.38s',
      '',
    ];
  }
}
