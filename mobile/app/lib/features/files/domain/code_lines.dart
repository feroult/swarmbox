/// A piece of a line of code in one highlight scope (`keyword`, `string`, `comment`…; null for plain text).
final class CodeRun {
  const CodeRun(this.text, [this.scope]);

  final String text;
  final String? scope;

  @override
  bool operator ==(Object other) => other is CodeRun && other.text == text && other.scope == scope;

  @override
  int get hashCode => Object.hash(text, scope);

  @override
  String toString() => scope == null ? text : '$scope($text)';
}

/// One line of code, as runs (no newline in any).
typedef CodeLine = List<CodeRun>;

/// [text] as plain lines, one run each (a trailing newline makes no empty last line).
List<CodeLine> plainLines(String text) {
  final lines = text.split('\n');
  if (lines.length > 1 && lines.last.isEmpty) lines.removeLast();
  return [
    for (final l in lines) [CodeRun(l.endsWith('\r') ? l.substring(0, l.length - 1) : l)],
  ];
}
