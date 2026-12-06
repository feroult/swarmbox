import 'dart:typed_data';

/// How the viewer shows a file: one renderer each.
enum FileViewKind {
  /// Markdown, drawn as native widgets.
  markdown,

  /// Code and plain text, highlighted, with line numbers.
  code,

  /// Comma- or tab-separated values: a table, each row a sheet.
  table,

  /// JSON: a tree to fold.
  json,

  /// A picture: full screen, as Photos shows one.
  image,

  /// A web page (`.html`): drawn as itself in the app's one sandboxed WebView, its source a toggle away.
  html,

  /// What the phone does not draw itself (PDF, video, audio, binary): a card with Open in….
  other,
}

/// What an [FileViewKind.other] file is, for its card's icon and words.
enum OtherKind { pdf, video, audio, html, binary }

/// A file of the box as the viewer shows it: plain values, no wire types.
final class FileDoc {
  const FileDoc({
    required this.path,
    required this.name,
    required this.dir,
    required this.kind,
    required this.mime,
    required this.size,
    required this.mtime,
    this.other = OtherKind.binary,
    this.language,
    this.line,
    this.endLine,
    this.text,
    this.truncated = false,
    this.bytes,
  });

  /// As the box gave it, the home as `~`.
  final String path;
  final String name;

  /// The folder the file is in.
  final String dir;
  final FileViewKind kind;
  final OtherKind other;
  final String mime;

  /// The whole file's bytes.
  final int size;
  final DateTime mtime;

  /// The highlighter's language for code (`python`, `dart`), null when none fits.
  final String? language;

  /// The lines the path pointed at (`:12`, `#L12-L30`), from 1.
  final int? line;
  final int? endLine;

  /// A text file's first bytes, as text ([truncated] when there is more).
  final String? text;
  final bool truncated;

  /// An image's bytes.
  final Uint8List? bytes;

  /// The separator of a [FileViewKind.table]: a tab for `.tsv`, else a comma.
  String get separator => name.toLowerCase().endsWith('.tsv') || mime.contains('tab-separated') ? '\t' : ',';
}

/// Why a file could not be shown, each worded for a person.
enum FileProblem { notFound, outsideRoot, restricted, tooLarge, folder, notText, unsupported, unreachable, other }

/// A file the viewer could not read, and why.
final class FileFailure implements Exception {
  const FileFailure(this.problem, [this.detail]);

  final FileProblem problem;
  final String? detail;

  /// The box's refusal code (04 §4.7) as a [FileProblem].
  factory FileFailure.fromCode(String code, [String? detail]) => FileFailure(switch (code) {
    'not_found' => FileProblem.notFound,
    'outside_root' => FileProblem.outsideRoot,
    'restricted_path' => FileProblem.restricted,
    'too_large' => FileProblem.tooLarge,
    'not_a_file' => FileProblem.folder,
    'not_text' => FileProblem.notText,
    'unsupported' => FileProblem.unsupported,
    'unreachable' || 'sign_in_needed' => FileProblem.unreachable,
    _ => FileProblem.other,
  }, detail);

  @override
  String toString() => 'FileFailure(${problem.name}: $detail)';
}

/// The highlighter's language for a file [name], by its extension or its whole name; null when none fits (plain text).
String? languageForName(String name) {
  final lower = name.toLowerCase();
  const byName = {'dockerfile': 'dockerfile', 'makefile': 'makefile', 'justfile': 'makefile', '.envrc': 'bash'};
  if (byName.containsKey(lower)) return byName[lower];
  final dot = lower.lastIndexOf('.');
  if (dot < 0) return null;
  return const {
    'py': 'python',
    'dart': 'dart',
    'js': 'javascript',
    'mjs': 'javascript',
    'cjs': 'javascript',
    'jsx': 'javascript',
    'ts': 'typescript',
    'tsx': 'typescript',
    'json': 'json',
    'yaml': 'yaml',
    'yml': 'yaml',
    'sh': 'bash',
    'bash': 'bash',
    'zsh': 'bash',
    'go': 'go',
    'rs': 'rust',
    'toml': 'ini',
    'ini': 'ini',
    'conf': 'ini',
    'cfg': 'ini',
    'html': 'xml',
    'xml': 'xml',
    'svg': 'xml',
    'css': 'css',
    'scss': 'css',
    'kt': 'kotlin',
    'kts': 'kotlin',
    'swift': 'swift',
    'java': 'java',
    'sql': 'sql',
    'diff': 'diff',
    'patch': 'diff',
    'c': 'c',
    'h': 'c',
    'cc': 'cpp',
    'cpp': 'cpp',
    'hpp': 'cpp',
    'rb': 'ruby',
    'md': 'markdown',
    'nix': 'bash',
  }[lower.substring(dot + 1)];
}

/// Whether [path] names a picture the viewer shows full screen (by its extension; an SVG is shown as its source).
bool looksLikeImage(String path) =>
    RegExp(r'\.(png|jpe?g|gif|webp|bmp|heic|avif)(#L\d+(-L?\d+)?|:\d+(:\d+)?)?$', caseSensitive: false).hasMatch(path);

/// Whether [name] holds separated values the viewer shows as a table.
bool isTableName(String name, String mime) {
  final lower = name.toLowerCase();
  return lower.endsWith('.csv') ||
      lower.endsWith('.tsv') ||
      mime.startsWith('text/csv') ||
      mime.contains('tab-separated');
}

/// A size as a person reads it: `812 B`, `12.4 KB`, `3.1 MB`.
String formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value < 10 ? value.toStringAsFixed(1) : value.round()} ${units[unit]}';
}
