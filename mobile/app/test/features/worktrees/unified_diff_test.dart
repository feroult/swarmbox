import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/features/worktrees/domain/unified_diff.dart';

void main() {
  test('numbers each line as before and after, and leaves the headers out', () {
    final diff = parseUnifiedDiff(
      'diff --git a/x.py b/x.py\n'
      'index 1a2b3c4..5d6e7f8 100644\n'
      '--- a/x.py\n'
      '+++ b/x.py\n'
      '@@ -10,3 +10,4 @@ def f():\n'
      ' a\n'
      '-b\n'
      '+c\n'
      '+d\n'
      ' e\n'
      r'\ No newline at end of file'
      '\n',
    );
    expect(diff.lines.map((l) => l.kind), [
      DiffLineKind.hunk,
      DiffLineKind.context,
      DiffLineKind.removed,
      DiffLineKind.added,
      DiffLineKind.added,
      DiffLineKind.context,
      DiffLineKind.note,
    ]);
    expect(
      [for (final l in diff.lines) (l.oldNo, l.newNo)],
      [(null, null), (10, 10), (11, null), (null, 11), (null, 12), (12, 13), (null, null)],
    );
    expect(diff.lines[3].text, 'c');
    expect(diff.widestNumber, 13);
  });

  test('a binary file has no lines and says so', () {
    final diff = parseUnifiedDiff(
      'diff --git a/i.png b/i.png\nnew file mode 100644\nindex 0000000..5d6e7f8\n'
      'Binary files /dev/null and b/i.png differ\n',
    );
    expect(diff.binary, isTrue);
    expect(diff.lines, isEmpty);
  });

  test('a second file restarts the numbering at its own hunk', () {
    final diff = parseUnifiedDiff(
      'diff --git a/a b/a\n--- a/a\n+++ b/a\n@@ -1 +1 @@\n-x\n+y\n'
      'diff --git a/b b/b\n--- a/b\n+++ b/b\n@@ -40,1 +40,2 @@\n z\n+w\n',
    );
    expect(diff.lines.last.newNo, 41);
    expect(diff.lines.where((l) => l.kind == DiffLineKind.hunk), hasLength(2));
  });
}
