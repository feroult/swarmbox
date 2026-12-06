import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/features/agent_detail/domain/terminal_links.dart';

List<String> paths(String text) => extractPathMatches(text).map((m) => m.link.text).toList();
List<String> links(String text) => extractLinks(text).map((m) => m.link.toString()).toList();

void main() {
  group('paths, as the Studio finds them (pathlinks.js)', () {
    test("the Studio's own sample (test_herdr_file_preview.py)", () {
      const sample =
          '• Relatório ilustrado completo: ~/.gemini/antigravity-cli/brain/abc/scratch/pixel-perfect-audit/PROPOSALS.md\n'
          '• Pasta de capturas 2x Retina: shots/\n'
          '• Telemetria: /home/agent/report/metrics.json:12:4\n'
          '• Link URI: file:///tmp/output.html\n'
          '• Ignorar: https://example.com/foo/bar.png 25/11/2026 1/2 yes/no v2.2.2\n';
      expect(paths(sample), [
        '~/.gemini/antigravity-cli/brain/abc/scratch/pixel-perfect-audit/PROPOSALS.md',
        'shots/',
        '/home/agent/report/metrics.json:12:4',
        'file:///tmp/output.html',
      ]);
    });

    final cases = <String, List<String>>{
      'file:///tmp/a.html#L10-L20': ['file:///tmp/a.html#L10-L20'],
      'open ~/work/notes.md now': ['~/work/notes.md'],
      'see ~/x/y.md:42:10.': ['~/x/y.md:42:10'],
      '~/': [],
      '/tmp/out.log': ['/tmp/out.log'],
      '/home/agent': ['/home/agent'],
      '/tmp': [],
      '/etc/passwd is not offered': [],
      '/var/tmp/x.txt': ['/var/tmp/x.txt'],
      './run.sh': ['./run.sh'],
      '../docs/README.md': ['../docs/README.md'],
      './': [],
      'docs/img/foo.png': ['docs/img/foo.png'],
      // the Studio keeps a line number only on a bare name or a rooted path
      'container/web/herdr/server.mjs:712': ['container/web/herdr/server.mjs'],
      'PROPOSALS.md': ['PROPOSALS.md'],
      'server.mjs:712': ['server.mjs:712'],
      'server.mjs#L3-L9': ['server.mjs#L3-L9'],
      'main.dart is no known extension': [],
      'and/or yes/no read/write before/after': [],
      'on 24/7 since 1/2': [],
      'version 1.0.0 and v2.2.2': [],
      'mail me at ana@site.md': [],
      'example.com': [],
      'a tie (see notes.md).': ['notes.md'],
      'shot ~/s/foo(1).png': ['~/s/foo'],
      'in "lib/main.dart", fix it': ['lib/main.dart'],
      'build/web/ is ready': ['build/web/'],
      '2024/11/ is a date': [],
    };
    cases.forEach((text, want) => test(text, () => expect(paths(text), want)));
  });

  group('URLs', () {
    test('a URL, its trailing punctuation off', () {
      expect(links('Docs: https://swarmbox.dev/docs.'), ['url:https://swarmbox.dev/docs']);
    });

    test('a URL in parentheses keeps its own', () {
      expect(links('(https://en.wikipedia.org/wiki/Foo_(bar))'), ['url:https://en.wikipedia.org/wiki/Foo_(bar))']);
      expect(links('see (http://a.io/x)'), ['url:http://a.io/x']);
    });

    test('a path inside a URL is not a path; one beside it is', () {
      expect(links('https://example.com/foo/bar.png and ~/a.md'), [
        'url:https://example.com/foo/bar.png',
        'path:~/a.md',
      ]);
    });

    test('a bare scheme is no link', () => expect(links('type https:// then'), isEmpty));
  });

  group('rows of a terminal', () {
    test('a URL wrapped at the width is one link, in a piece on each row', () {
      final rows = ['Open https://swarmbox.dev/a', 'very/long/path?q=1 next'];
      final found = findRowLinks(rows, width: 27);
      const url = TerminalLink(TerminalLinkKind.url, 'https://swarmbox.dev/avery/long/path?q=1');
      expect(found.map((l) => (l.row, l.start, l.end, l.link)).toList(), [(0, 5, 27, url), (1, 0, 18, url)]);
    });

    test('a URL that ends before the width does not take the next row', () {
      final found = findRowLinks(['https://a.io/x', 'docs/'], width: 40);
      expect(found.map((l) => l.link.toString()).toList(), ['url:https://a.io/x', 'path:docs/']);
    });

    test("a wrapped URL's trailing punctuation is cut from its last piece", () {
      final found = findRowLinks(['go https://a.io/', 'xyz).'], width: 16);
      expect(found.map((l) => (l.row, l.start, l.end)).toList(), [(0, 3, 16), (1, 0, 3)]);
      expect(found.first.link.text, 'https://a.io/xyz');
    });

    test('without a width, the longest row is full', () {
      final found = findRowLinks(['x https://a.io/ab', 'cd', 'short']);
      expect(found.map((l) => (l.row, l.link.text)).toList(), [(0, 'https://a.io/abcd'), (1, 'https://a.io/abcd')]);
    });
  });

  group('targets', () {
    test('a path loses its line, file:// its scheme, and a relative one finds its folder', () {
      expect(const TerminalLink(TerminalLinkKind.path, '/tmp/a.md:12:4').target(), '/tmp/a.md');
      expect(const TerminalLink(TerminalLinkKind.path, 'file:///tmp/my%20file.md#L2').target(), '/tmp/my file.md');
      expect(
        const TerminalLink(TerminalLinkKind.path, 'lib/a.dart').target(cwd: '~/work/app'),
        '~/work/app/lib/a.dart',
      );
      expect(const TerminalLink(TerminalLinkKind.path, '../b.md').target(cwd: '/home/x/app/'), '/home/x/b.md');
      expect(const TerminalLink(TerminalLinkKind.path, '~/c.md').target(cwd: '/tmp'), '~/c.md');
    });
  });
}
