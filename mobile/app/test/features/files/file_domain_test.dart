import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/features/agent_detail/domain/terminal_links.dart';
import 'package:swarmbox/features/files/application/highlight.dart';
import 'package:swarmbox/features/files/domain/csv_table.dart';
import 'package:swarmbox/features/files/domain/doc_links.dart';
import 'package:swarmbox/features/files/domain/file_doc.dart';
import 'package:swarmbox/features/files/domain/json_tree.dart';

void main() {
  group('CsvTable', () {
    test('a quoted field keeps its separator, its quotes and its line break', () {
      final t = CsvTable.parse('a,b\n"x, y","say ""hi""\nthere"\n');
      expect(t.header, ['a', 'b']);
      expect(t.rows, [
        ['x, y', 'say "hi"\nthere'],
      ]);
    });

    test('a short row is padded to the widest one', () {
      final t = CsvTable.parse('a,b,c\n1\n');
      expect(t.rows.single, ['1', '', '']);
    });

    test('a tab separator splits on tabs', () {
      expect(CsvTable.parse('a\tb\n1\t2', separator: '\t').rows.single, ['1', '2']);
    });

    test('only the first rows are kept, and the cut is told', () {
      final text = ['h', for (var i = 0; i < CsvTable.maxRows + 3; i++) '$i'].join('\n');
      final t = CsvTable.parse(text);
      expect(t.rows, hasLength(CsvTable.maxRows));
      expect(t.cut, isTrue);
    });
  });

  group('JsonTree', () {
    test('the root and its first level start open, deeper ones closed', () {
      final rows = JsonTree.parse('{"a": {"b": {"c": 1}}, "n": [1, 2]}').rows;
      expect(rows.map((r) => (r.key, r.open)).toList(), [
        (null, true),
        ('a', true),
        ('b', false),
        ('n', true),
        ('[0]', false),
        ('[1]', false),
      ]);
    });

    test('a toggle opens a closed row and shows its children', () {
      final tree = JsonTree.parse('{"a": {"b": {"c": true}}}');
      final b = tree.rows.firstWhere((r) => r.key == 'b');
      tree.toggle(b.id);
      final c = tree.rows.firstWhere((r) => r.key == 'c');
      expect((c.type, c.value, c.depth), (JsonType.boolean, 'true', 3));
    });

    test('keys holding dots and slashes stay apart', () {
      final tree = JsonTree.parse('{"a.b": {"x": 1}, "a": {"b": {"y": 2}}}');
      final ids = tree.rows.map((r) => r.id).toSet();
      expect(ids, hasLength(tree.rows.length));
    });

    test('text that is not JSON is refused', () {
      expect(() => JsonTree.parse('{nope'), throwsFormatException);
    });
  });

  group('document links', () {
    test('a relative link joins the document\'s folder, and keeps a line range', () {
      expect(
        resolveDocLink('src/retry.py#L10-L12', dir: '~/shop-api'),
        const DocLink(DocLinkKind.file, '~/shop-api/src/retry.py#L10-L12'),
      );
    });

    test('.. climbs, but never above the home', () {
      expect(joinBoxPath('~/shop-api/docs', '../README.md'), '~/shop-api/README.md');
      expect(joinBoxPath('~', '../x'), '~/x');
    });

    test('a heading fragment is dropped from a file link', () {
      expect(resolveDocLink('a.md#usage', dir: '/w').target, '/w/a.md');
    });

    test('web, anchor and other schemes are told apart', () {
      expect(resolveDocLink('https://x.dev', dir: '/').kind, DocLinkKind.web);
      expect(resolveDocLink('#usage', dir: '/'), const DocLink(DocLinkKind.anchor, 'usage'));
      expect(resolveDocLink('mailto:a@b.c', dir: '/').kind, DocLinkKind.other);
    });
  });

  group('file names', () {
    test('a picture is known by its extension, with or without a line suffix', () {
      expect(looksLikeImage('~/a/b.PNG'), isTrue);
      expect(looksLikeImage('~/a/b.jpeg:3'), isTrue);
      expect(looksLikeImage('~/a/b.svg'), isFalse);
    });

    test('a language comes from the extension or the whole name', () {
      expect(languageForName('retry.py'), 'python');
      expect(languageForName('Dockerfile'), 'dockerfile');
      expect(languageForName('NOTES'), isNull);
    });

    test('sizes read as a person reads them', () {
      expect([formatSize(812), formatSize(12700), formatSize(3250585)], ['812 B', '12 KB', '3.1 MB']);
    });

    test('box refusals map to worded problems', () {
      expect(FileFailure.fromCode('restricted_path').problem, FileProblem.restricted);
      expect(FileFailure.fromCode('not_found').problem, FileProblem.notFound);
      expect(FileFailure.fromCode('something_new').problem, FileProblem.other);
    });
  });

  group('highlighting', () {
    test('runs split into lines, keywords carry a scope', () {
      final lines = highlightLines('def f():\n    return 1', 'python');
      expect(lines, hasLength(2));
      expect(lines.first.first.scope, 'keyword');
      expect(lines.map((l) => l.map((r) => r.text).join()).toList(), ['def f():', '    return 1']);
    });

    test('an unknown language is plain text, line for line', () {
      final lines = highlightLines('a\nb', 'klingon');
      expect(lines.map((l) => l.single.scope).toList(), [null, null]);
    });
  });

  group('terminal path to the viewer', () {
    test('the viewer gets the path resolved, with its line range kept', () {
      const link = TerminalLink(TerminalLinkKind.path, 'src/retry.py:12');
      expect(link.viewTarget(cwd: '~/shop-api'), '~/shop-api/src/retry.py:12');
      const range = TerminalLink(TerminalLinkKind.path, 'a.py#L3-L5');
      expect(range.viewTarget(cwd: '/w'), '/w/a.py#L3-L5');
    });
  });
}
