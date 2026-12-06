import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/c.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/diff.dart';
import 'package:re_highlight/languages/dockerfile.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/ini.dart';
import 'package:re_highlight/languages/java.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/kotlin.dart';
import 'package:re_highlight/languages/makefile.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/ruby.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/swift.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart';

import '../domain/code_lines.dart';

/// Past this many characters a file is shown plain: highlighting it would hold the screen.
const highlightLimit = 200 * 1024;

final Highlight _highlight = Highlight()
  ..registerLanguages({
    'bash': langBash,
    'c': langC,
    'cpp': langCpp,
    'css': langCss,
    'dart': langDart,
    'diff': langDiff,
    'dockerfile': langDockerfile,
    'go': langGo,
    'ini': langIni,
    'java': langJava,
    'javascript': langJavascript,
    'json': langJson,
    'kotlin': langKotlin,
    'makefile': langMakefile,
    'markdown': langMarkdown,
    'python': langPython,
    'ruby': langRuby,
    'rust': langRust,
    'sql': langSql,
    'swift': langSwift,
    'typescript': langTypescript,
    'xml': langXml,
    'yaml': langYaml,
  });

/// Short names a fenced block may use (` ```sh `, ` ```py `) for the languages above.
const _aliases = {
  'sh': 'bash',
  'shell': 'bash',
  'zsh': 'bash',
  'console': 'bash',
  'py': 'python',
  'js': 'javascript',
  'mjs': 'javascript',
  'jsx': 'javascript',
  'ts': 'typescript',
  'tsx': 'typescript',
  'yml': 'yaml',
  'toml': 'ini',
  'html': 'xml',
  'svg': 'xml',
  'kt': 'kotlin',
  'rs': 'rust',
  'rb': 'ruby',
  'c++': 'cpp',
  'patch': 'diff',
  'md': 'markdown',
};

/// [text] split into lines of highlighted runs, in [language] (a name or a fence's alias); plain lines when there is
/// no such language, the text is past [highlightLimit], or the highlighter gives up.
List<CodeLine> highlightLines(String text, String? language) {
  final lang = language == null ? null : (_aliases[language.toLowerCase()] ?? language.toLowerCase());
  if (lang == null || _highlight.getLanguage(lang) == null || text.length > highlightLimit) return plainLines(text);
  try {
    final renderer = _LineRenderer();
    _highlight.highlight(code: text, language: lang).render(renderer);
    final lines = renderer.lines;
    if (lines.length > 1 && lines.last.isEmpty) lines.removeLast();
    return lines;
  } on Object {
    return plainLines(text);
  }
}

/// Collects the highlighter's tokens as lines: a scope stack, each piece of text cut at its newlines.
final class _LineRenderer implements HighlightRenderer {
  final List<CodeLine> lines = [<CodeRun>[]];
  final List<String?> _scopes = [];

  @override
  void addText(String text) {
    final scope = _scopes.lastWhere((s) => s != null && !s.startsWith('language:'), orElse: () => null);
    final parts = text.split('\n');
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) lines.add(<CodeRun>[]);
      var part = parts[i];
      if (part.endsWith('\r')) part = part.substring(0, part.length - 1);
      if (part.isNotEmpty) lines.last.add(CodeRun(part, scope));
    }
  }

  @override
  void openNode(DataNode node) => _scopes.add(node.scope);

  @override
  void closeNode(DataNode node) {
    if (_scopes.isNotEmpty) _scopes.removeLast();
  }
}
