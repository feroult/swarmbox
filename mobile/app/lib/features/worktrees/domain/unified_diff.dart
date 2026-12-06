/// What a line of a unified diff is.
enum DiffLineKind {
  /// `@@ -12,7 +12,9 @@ def retry():`: where a hunk starts.
  hunk,

  /// `+…`: added.
  added,

  /// `-…`: removed.
  removed,

  /// ` …`: unchanged context.
  context,

  /// `\ No newline at end of file`, and other notes git writes between lines.
  note,
}

/// One line of a file's diff, without its `+`, `-` or space; the line numbers before and after where it has them.
final class DiffLine {
  const DiffLine(this.kind, this.text, {this.oldNo, this.newNo});

  final DiffLineKind kind;
  final String text;
  final int? oldNo;
  final int? newNo;
}

/// A file's unified diff, read: its lines (headers left out), and whether git called it binary.
final class FileDiff {
  const FileDiff({required this.lines, this.binary = false, this.truncated = false});

  final List<DiffLine> lines;
  final bool binary;

  /// The box sent only the start of it.
  final bool truncated;

  bool get isEmpty => lines.isEmpty && !binary;

  /// The largest line number, for the gutter's width.
  int get widestNumber {
    var n = 0;
    for (final l in lines) {
      if ((l.oldNo ?? 0) > n) n = l.oldNo!;
      if ((l.newNo ?? 0) > n) n = l.newNo!;
    }
    return n;
  }
}

final _hunkHead = RegExp(r'^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@(.*)$');

/// Reads [text], git's unified diff of one file (or of several: their lines follow each other), into lines numbered
/// as before and after. The `diff --git`, `index`, mode, `---` and `+++` headers are left out; `Binary files … differ`
/// marks it [FileDiff.binary].
FileDiff parseUnifiedDiff(String text, {bool truncated = false}) {
  final out = <DiffLine>[];
  var binary = false;
  var inHunk = false;
  var oldNo = 0;
  var newNo = 0;
  for (final raw in text.split('\n')) {
    final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
    if (line.startsWith('diff --git ')) {
      inHunk = false;
      continue;
    }
    final head = _hunkHead.firstMatch(line);
    if (head != null) {
      inHunk = true;
      oldNo = int.parse(head.group(1)!);
      newNo = int.parse(head.group(2)!);
      out.add(DiffLine(DiffLineKind.hunk, line));
      continue;
    }
    if (!inHunk) {
      if (line.startsWith('Binary files ') && line.endsWith(' differ')) binary = true;
      continue;
    }
    if (line.isEmpty) continue; // the text's last newline
    switch (line[0]) {
      case '+':
        out.add(DiffLine(DiffLineKind.added, line.substring(1), newNo: newNo++));
      case '-':
        out.add(DiffLine(DiffLineKind.removed, line.substring(1), oldNo: oldNo++));
      case ' ':
        out.add(DiffLine(DiffLineKind.context, line.substring(1), oldNo: oldNo++, newNo: newNo++));
      case r'\':
        out.add(DiffLine(DiffLineKind.note, line.substring(1).trim()));
      default:
        inHunk = false;
    }
  }
  return FileDiff(lines: out, binary: binary, truncated: truncated);
}
