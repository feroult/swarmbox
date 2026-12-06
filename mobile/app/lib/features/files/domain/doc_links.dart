/// Where a link of a Markdown file goes: a web address, a file of the box (resolved against the file's folder), or a
/// place in the same page. Pure Dart.
library;

/// What a link of a document is.
enum DocLinkKind { web, file, anchor, other }

/// A link's destination: [target] a URL for [DocLinkKind.web], a box path for [DocLinkKind.file] (its `#L10-L20`
/// kept, the box reads it), the fragment for [DocLinkKind.anchor].
final class DocLink {
  const DocLink(this.kind, this.target);

  final DocLinkKind kind;
  final String target;

  @override
  bool operator ==(Object other) => other is DocLink && other.kind == kind && other.target == target;

  @override
  int get hashCode => Object.hash(kind, target);

  @override
  String toString() => '${kind.name}:$target';
}

final _scheme = RegExp(r'^[a-z][a-z0-9+.-]*:', caseSensitive: false);
final _lineRange = RegExp(r'^L\d+(?:-L?\d+)?$', caseSensitive: false);

/// [href] of a document in [dir] (a folder of the box, the home as `~`).
DocLink resolveDocLink(String href, {required String dir}) {
  final h = href.trim();
  if (h.isEmpty) return const DocLink(DocLinkKind.other, '');
  if (h.startsWith('#')) return DocLink(DocLinkKind.anchor, h.substring(1));
  final lower = h.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) return DocLink(DocLinkKind.web, h);
  if (lower.startsWith('file://')) return DocLink(DocLinkKind.file, _decode(h.substring(7)));
  if (_scheme.hasMatch(h)) return DocLink(DocLinkKind.other, h); // mailto:, tel:, data:…
  final hash = h.indexOf('#');
  var path = _decode(hash < 0 ? h : h.substring(0, hash));
  final fragment = hash < 0 ? '' : h.substring(hash + 1);
  final query = path.indexOf('?');
  if (query >= 0) path = path.substring(0, query);
  if (path.isEmpty) return DocLink(DocLinkKind.anchor, fragment);
  final resolved = joinBoxPath(dir, path);
  return DocLink(DocLinkKind.file, _lineRange.hasMatch(fragment) ? '$resolved#$fragment' : resolved);
}

/// [path] against [dir]: an absolute or `~/` path as it is, a relative one joined, `.` and `..` folded.
String joinBoxPath(String dir, String path) {
  if (path.startsWith('/') || path == '~' || path.startsWith('~/')) return path;
  final parts = dir.split('/');
  for (final seg in path.split('/')) {
    if (seg.isEmpty || seg == '.') continue;
    if (seg == '..') {
      if (parts.length > 1 && parts.last != '~') parts.removeLast();
    } else {
      parts.add(seg);
    }
  }
  final out = parts.join('/');
  return out.isEmpty ? '/' : out;
}

String _decode(String s) {
  try {
    return Uri.decodeFull(s);
  } on ArgumentError {
    return s;
  }
}
