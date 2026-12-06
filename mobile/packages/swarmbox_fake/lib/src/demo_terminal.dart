import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'fake_box.dart';

/// The demo box's live terminal of one tab (m-v1 1.13, `WS /agents/{id}/terminal/ws`): the bytes its stream would
/// paint. [replay] is what a fresh terminal starts from: the session so far (some history to scroll back through) and
/// the tab's screen in colour; [update] repaints the screen in place when the tab's state moved, as an agent's TUI
/// redraws its last lines, so the history above stays.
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
    return '\x1b[0m${[...history, for (final l in _shown) colourLine(l)].join('\r\n')}';
  }

  /// The screen again where it changed (null: it did not): back up over the lines painted last, write the new ones,
  /// clear what is left below.
  String? update({int cols = 80}) {
    final now = box.screen(agentId).lines;
    if (_sameLines(now, _shown)) return null;
    final up = _rows > 1 ? '\x1b[${_rows - 1}A' : '';
    _shown = now;
    _rows = _rowsOf(now, cols);
    return '$up\r${[for (final l in now) '${colourLine(l)}\x1b[K'].join('\r\n')}\x1b[J';
  }

  /// How many rows [lines] take in a terminal [cols] wide (a longer line wraps).
  static int _rowsOf(List<String> lines, int cols) =>
      lines.fold(0, (n, l) => n + (l.runes.length <= cols ? 1 : (l.runes.length + cols - 1) ~/ cols));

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
