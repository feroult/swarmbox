import '../../agents/domain/agent_card.dart';

/// The sysop's context of a session, as the Lens says it.
enum LensContext { ready, preparing, off, none }

/// One thing the sysop did in this tab.
final class LensStep {
  const LensStep({required this.label, required this.done, required this.at, this.failed = false});

  final String label;

  /// Ended (✓), or still going (●).
  final bool done;

  /// Ended in a failure (✕).
  final bool failed;
  final DateTime at;
}

/// Screen 06, an agent's Lens, as plain values.
final class Lens {
  const Lens({
    required this.card,
    required this.cwd,
    required this.steps,
    required this.stepsToday,
    this.base,
    this.context,
    this.stateSince,
  });

  final AgentCard card;

  /// Its folder, with the home as ~.
  final String cwd;

  /// The branch it merges into, when it runs in a worktree.
  final String? base;
  final LensContext? context;

  /// When its state last changed, in the box's time.
  final DateTime? stateSince;

  /// The sysop's last actions in this tab, oldest first.
  final List<LensStep> steps;

  /// How many of them were today.
  final int stepsToday;
}

/// The tab's screen on its Lens (sysop-first-design §3.9): the box's redacted text, for debugging.
final class ScreenText {
  const ScreenText({
    this.lines = const [],
    this.styles = const [],
    this.loaded = false,
    this.failed = false,
    this.altScreen = false,
  });

  /// The last lines, oldest first, secrets replaced: the text as it is, no mark.
  final List<String> lines;

  /// Each line's styled runs (one list per line of [lines], maybe empty): the colours the box gave, else its marks.
  final List<List<TermRun>> styles;

  /// A screen came at least once.
  final bool loaded;

  /// The last read failed (the last screen, if any, stays).
  final bool failed;

  /// A full-screen program is on (an editor, a TUI).
  final bool altScreen;
}

/// A colour of a terminal: a palette index (0 to 255) or a 24-bit `0xRRGGBB` ([rgb]).
extension type const TermColor._(int _v) {
  const TermColor.index(int i) : _v = i;
  const TermColor.rgb(int rgb) : _v = 0x1000000 | rgb;

  /// `#rrggbb`, else a palette index.
  bool get isRgb => _v >= 0x1000000;
  int get value => _v & 0xFFFFFF;
}

/// Characters of a line in one style: from [at], [len] of them (code points, as the box counts).
final class TermRun {
  const TermRun({
    required this.at,
    required this.len,
    this.fg,
    this.bg,
    this.bold = false,
    this.dim = false,
    this.italic = false,
    this.underline = false,
    this.inverse = false,
  });

  final int at;
  final int len;
  final TermColor? fg;
  final TermColor? bg;
  final bool bold;
  final bool dim;
  final bool italic;
  final bool underline;
  final bool inverse;

  @override
  bool operator ==(Object other) =>
      other is TermRun &&
      other.at == at &&
      other.len == len &&
      other.fg == fg &&
      other.bg == bg &&
      other.bold == bold &&
      other.dim == dim &&
      other.italic == italic &&
      other.underline == underline &&
      other.inverse == inverse;

  @override
  int get hashCode => Object.hash(at, len, fg, bg, bold, dim, italic, underline, inverse);

  @override
  String toString() => 'TermRun($at+$len fg=$fg bg=$bg${bold ? ' bold' : ''}${inverse ? ' inverse' : ''})';
}

/// The box's marks in a plain screen's line (no colours from it): `[sel]` reverse video, `[bg]` a background (a menu's
/// current line), `[err]` red text, as its text and runs. A text that looks like a mark came with one more `[`.
(String, List<TermRun>) markedLine(String line) {
  final out = StringBuffer();
  final runs = <TermRun>[];
  final open = <String>{};
  var at = 0; // code points written
  var from = 0;
  void text(String t) {
    if (t.isEmpty) return;
    final n = t.runes.length;
    if (open.isNotEmpty) {
      runs.add(
        TermRun(
          at: at,
          len: n,
          inverse: open.contains('sel'),
          bg: open.contains('bg') ? const TermColor.index(8) : null,
          fg: open.contains('err') ? const TermColor.index(1) : null,
        ),
      );
    }
    out.write(t);
    at += n;
  }

  for (final m in _mark.allMatches(line)) {
    text(line.substring(from, m.start));
    from = m.end;
    final brackets = m.group(1)!;
    final tag = m.group(3)!;
    if (brackets.length > 1 || tag == 'REDACTED') {
      text('${brackets.substring(brackets.length > 1 ? 1 : 0)}${m.group(2)}$tag]'); // a text, one `[` less
    } else if (m.group(2) == '/') {
      open.remove(tag);
    } else {
      open.add(tag);
    }
  }
  text(line.substring(from));
  return (out.toString(), runs);
}

final _mark = RegExp(r'(\[+)(/?)(sel|bg|err|REDACTED)\]');
