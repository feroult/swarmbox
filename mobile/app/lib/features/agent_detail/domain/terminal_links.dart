/// The links in a terminal's text: web addresses and paths, found as the Studio finds them (`public/pathlinks.js`, a
/// port of its rules) plus http(s) URLs, which may wrap from one row of the terminal to the next. Pure Dart.
library;

/// What a link is: a web address, or a path on the box.
enum TerminalLinkKind { url, path }

/// A link: its kind and its text as printed (a URL whole even when the terminal wrapped it over rows).
final class TerminalLink {
  const TerminalLink(this.kind, this.text);

  final TerminalLinkKind kind;
  final String text;

  bool get isUrl => kind == TerminalLinkKind.url;

  /// A path's `:line[:col]` or `#Lx-Ly` dropped, and `file://` turned into the path it names (percent-decoded); a
  /// relative one resolved against [cwd] when it is given (`~/x` stays as it is). A URL as it is.
  String target({String? cwd}) {
    if (isUrl) return text;
    var s = text;
    if (RegExp('^file://', caseSensitive: false).hasMatch(s)) {
      s = s.substring(7);
      try {
        s = Uri.decodeFull(s);
      } on ArgumentError {
        // a stray % stays as it is
      }
    }
    s = s.replaceFirst(_lineRange, '').replaceFirst(_lineCol, '');
    if (s.startsWith('/') || s.startsWith('~/') || cwd == null || cwd.isEmpty) return s;
    var base = cwd.endsWith('/') ? cwd.substring(0, cwd.length - 1) : cwd;
    var rest = s;
    while (true) {
      if (rest.startsWith('./')) {
        rest = rest.substring(2);
      } else if (rest.startsWith('../')) {
        rest = rest.substring(3);
        final cut = base.lastIndexOf('/');
        if (cut > 0) base = base.substring(0, cut);
      } else {
        break;
      }
    }
    return '$base/$rest';
  }

  /// [target] with the `:line[:col]` or `#Lx-Ly` it was printed with, which the viewer scrolls to.
  String viewTarget({String? cwd}) {
    if (isUrl) return text;
    final line = _lineRange.firstMatch(text) ?? _lineCol.firstMatch(text);
    return target(cwd: cwd) + (line?.group(0) ?? '');
  }

  @override
  bool operator ==(Object other) => other is TerminalLink && other.kind == kind && other.text == text;

  @override
  int get hashCode => Object.hash(kind, text);

  @override
  String toString() => '${kind.name}:$text';
}

/// A link found in one text: where it is (UTF-16 offsets, [end] exclusive) and what it is.
final class LinkMatch {
  const LinkMatch(this.start, this.end, this.link);

  final int start;
  final int end;
  final TerminalLink link;

  @override
  String toString() => '$link@$start-$end';
}

/// A piece of a link on one row of a terminal (a wrapped URL has one piece per row): row, UTF-16 offsets in that row
/// ([end] exclusive), and the whole link.
final class RowLink {
  const RowLink(this.row, this.start, this.end, this.link);

  final int row;
  final int start;
  final int end;
  final TerminalLink link;

  @override
  String toString() => '$link@$row:$start-$end';
}

const _knownExt =
    r'md|markdown|mdx|html|htm|png|jpe?g|gif|webp|svg|bmp|ico|avif|pdf|json|jsonl|js|mjs|cjs|ts|tsx|jsx|py|sh|bash|zsh|'
    r'css|scss|less|ya?ml|toml|xml|sql|go|rs|rb|java|kt|c|h|cc|cpp|hpp|cs|php|txt|log|csv|tsv|ini|conf|cfg|diff|patch|'
    r'mp4|webm|mov|mp3|wav|ogg';
final _knownExtRe = RegExp('\\.(?:$_knownExt)\$', caseSensitive: false);

/// The Studio's candidates: file:///…, ~/…, ./…, ../…, /home|tmp|…/…, a/b/…, name.ext[:l[:c]|#Lx-Ly].
final _tokenRe = RegExp(
  r'''(?:file:///[^\s"'<>`()[\]{}]+|(?:~/|\.\.?/|/(?:home|tmp|var/tmp|root|users|workspace|work)/)[^\s"'<>`()[\]{}]+|(?:[A-Za-z0-9._-]+/)+[A-Za-z0-9._-]*|[A-Za-z0-9._-]+\.[A-Za-z0-9]{1,8}(?::\d+(?::\d+)?|#L\d+(?:-L?\d+)?)?)''',
  caseSensitive: false,
);

/// A web address: http(s), up to a space, a quote or an angle bracket.
final _urlRe = RegExp(r'''https?://[^\s"'<>`]+''', caseSensitive: false);

/// What a URL continues with on the next row.
final _urlCharsRe = RegExp(r'''^[^\s"'<>`]+''');

final _trailingPunct = RegExp(r'''[.,;:!?)'"\]}>]+$''');
final _lineRange = RegExp(r'#L\d+(?:-L?\d+)?$', caseSensitive: false);
final _lineCol = RegExp(r':\d+(?::\d+)?$');

/// Trailing punctuation off, as the Studio does: but a `)` stays while the text has a `(` (`foo(1).png`).
String _clean(String raw) {
  var s = raw;
  while (s.length > 1 && _trailingPunct.hasMatch(s)) {
    final ch = s[s.length - 1];
    if (ch == ')' && s.contains('(')) break;
    s = s.substring(0, s.length - 1);
  }
  return s;
}

/// The Studio's `isLikelyPath`: whether [cand], found at [at] of [text], reads as a path and not prose, a date, a
/// version, an e-mail or a piece of a URL.
bool _isLikelyPath(String cand, String text, int at) {
  if (cand.length < 2) return false;
  if (at > 0) {
    final before = text.substring(at - 12 < 0 ? 0 : at - 12, at);
    if (RegExp(r'(?:https?|wss?)://\S*$', caseSensitive: false).hasMatch(before)) return false;
    if (RegExp(r'[A-Za-z0-9._%+-]@$').hasMatch(before)) return false;
    if (RegExp(r'[A-Za-z0-9_~/-]$').hasMatch(before)) return false;
  }
  if (RegExp('^file://', caseSensitive: false).hasMatch(cand)) return true;
  if (cand.startsWith('~/') || cand.startsWith('./') || cand.startsWith('../')) return cand.length > 2;
  if (cand.startsWith('/')) return cand.split('/').where((s) => s.isNotEmpty).length >= 2;
  final base = cand.replaceFirst(_lineRange, '').replaceFirst(_lineCol, '');
  if (RegExp(r'^\d+(?:/\d+)+$').hasMatch(base)) return false; // 1/2, 25/11/2026, 24/7
  if (RegExp(r'^v?\d+(?:\.\d+)+$', caseSensitive: false).hasMatch(base)) return false; // v2.2.2, 1.0.0
  final segs = base.split('/').where((s) => s.isNotEmpty).toList();
  if (base.endsWith('/')) {
    // shots/, docs/img/
    return segs.isNotEmpty &&
        segs.every((s) => RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(s) && !RegExp(r'^\d+$').hasMatch(s));
  }
  if (base.contains('/')) {
    if (segs.length < 2) return false;
    // and/or, yes/no, read/write: prose, not a path
    if (segs.length == 2 && !_knownExtRe.hasMatch(base) && !segs[1].contains('.')) return false;
    return true;
  }
  return _knownExtRe.hasMatch(base); // PROPOSALS.md, server.mjs:712
}

/// The paths in [text] (the Studio's `extractPathMatches`), in order.
List<LinkMatch> extractPathMatches(String text) => [
  for (final m in _tokenRe.allMatches(text))
    if (_clean(m[0]!) case final c when c.isNotEmpty && _isLikelyPath(c, text, m.start))
      LinkMatch(m.start, m.start + c.length, TerminalLink(TerminalLinkKind.path, c)),
];

/// The http(s) URLs in [text], their trailing punctuation off.
List<LinkMatch> extractUrlMatches(String text) => [
  for (final m in _urlRe.allMatches(text))
    if (_clean(m[0]!) case final c when !c.endsWith('://'))
      LinkMatch(m.start, m.start + c.length, TerminalLink(TerminalLinkKind.url, c)),
];

/// Every link in [text], URLs and paths, in order; a path inside a URL is not one.
List<LinkMatch> extractLinks(String text) {
  final urls = extractUrlMatches(text);
  final paths = extractPathMatches(text).where((p) => !urls.any((u) => p.start < u.end && u.start < p.end));
  return [...urls, ...paths]..sort((a, b) => a.start.compareTo(b.start));
}

/// Every link in a terminal's [rows], as pieces on their rows. A URL that runs to the end of a full row (as long as
/// [width], or as the longest row when it is not given) and goes on at the start of the next is one URL, wrapped.
List<RowLink> findRowLinks(List<String> rows, {int? width}) {
  final full = width ?? rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
  final out = <RowLink>[];
  // How much of each row's start a wrapped URL took.
  final taken = List<int>.filled(rows.length, 0);
  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    for (final m in _urlRe.allMatches(row)) {
      if (m.start < taken[i]) continue;
      // The pieces of this URL: (row, start, end) before the trailing punctuation is cut.
      final pieces = <(int, int, int)>[(i, m.start, m.end)];
      var text = m[0]!;
      var r = i;
      while (pieces.last.$3 == rows[r].length && rows[r].length >= full && r + 1 < rows.length) {
        final more = _urlCharsRe.firstMatch(rows[r + 1]);
        if (more == null) break;
        r++;
        pieces.add((r, 0, more.end));
        text += more[0]!;
        taken[r] = more.end;
      }
      final link = TerminalLink(TerminalLinkKind.url, _clean(text));
      if (!link.text.contains('://') || link.text.endsWith('://')) continue;
      // The cut punctuation comes off the last pieces.
      var cut = text.length - link.text.length;
      for (var p = pieces.length - 1; p >= 0 && cut > 0; p--) {
        final (pr, ps, pe) = pieces[p];
        final off = cut > pe - ps ? pe - ps : cut;
        pieces[p] = (pr, ps, pe - off);
        cut -= off;
      }
      for (final (pr, ps, pe) in pieces) {
        if (pe > ps) out.add(RowLink(pr, ps, pe, link));
      }
    }
  }
  for (var i = 0; i < rows.length; i++) {
    final urls = out.where((l) => l.row == i).toList();
    for (final p in extractPathMatches(rows[i])) {
      if (p.start < taken[i] || urls.any((u) => p.start < u.end && u.start < p.end)) continue;
      out.add(RowLink(i, p.start, p.end, p.link));
    }
  }
  return out..sort((a, b) => a.row != b.row ? a.row.compareTo(b.row) : a.start.compareTo(b.start));
}
