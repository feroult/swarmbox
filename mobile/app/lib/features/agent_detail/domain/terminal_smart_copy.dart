import 'dart:math' as math;

// Pure Dart helpers for the terminal: the Studio's smart-copy rejoin (box/container/web/herdr/public/app/terminal.js),
// middle-truncation of paths for the one-line head, and safe paste token escaping for `swarmbox-tabs`.

final _ruleLine = RegExp(r'^[\s─━═╌┄┈╍┅┉\-_]{8,}$');
final _prompt = RegExp(r'^(?:[-*+•]\s|\d+[.)]\s|#{1,6}\s|>\s|\$\s|[❯#]\s|>>>\s)');
final _promptStart = RegExp(r'^(?:\$|[❯#])\s');
final _leftGutter = RegExp(r'^(\s*[│┃║▎▏]\s?)');
final _rightGutter = RegExp(r'(\s?[│┃║▕]\s*)$');
final _rightBorder = RegExp(r'[│┃║▕]');
final _endsHardBreak = RegExp(r'(?:\\|;|{|})$');
final _flagOrOp = RegExp(r'^(?:--?[A-Za-z0-9]|\||&&|\|\||;|>|>>|<)');
final _midPunct = RegExp(r'(?:/|:=|=|:|_|@)$');
final _nonSpaceHyphen = RegExp(r'(?<!\s)-$');
final _urlOrPath = RegExp(r'(?:https?://|/[^\s/]+/)');
final _contChar = RegExp(r'^[A-Za-z0-9._/~:?#&=+-]');
final _trailingWs = RegExp(r'\s+$');
final _leadingWs = RegExp(r'^\s');
final _firstToken = RegExp(r'^\S+');
final _lastToken = RegExp(r'\S+$');

/// Whether [curText] and [nextCore] look like one token split across a wrap edge (a URL, path, or long identifier),
/// matching the Studio's `looksLikeMidTokenWrap`.
bool looksLikeMidTokenWrap(String curText, String nextCore) {
  if (curText.isEmpty || nextCore.isEmpty) return false;
  if (_trailingWs.hasMatch(curText)) return false;
  if (_flagOrOp.hasMatch(nextCore)) return false;
  if (_midPunct.hasMatch(curText)) return true;
  if (_nonSpaceHyphen.hasMatch(curText)) return true;
  final lastTok = _lastToken.firstMatch(curText)?.group(0) ?? '';
  if ((_urlOrPath.hasMatch(lastTok) || lastTok.length >= 22) && _contChar.hasMatch(nextCore)) {
    return true;
  }
  return false;
}

int _countLeadSpaces(String s) {
  var n = 0;
  while (n < s.length && s.codeUnitAt(n) == 0x20) {
    n++;
  }
  return n;
}

int _detectVisualRight(String raw, int cols, int contentEnd) {
  for (var c = math.max(20, contentEnd - 1); c < raw.length; c++) {
    if (_rightBorder.hasMatch(raw[c])) return math.max(20, c - 1);
  }
  return cols;
}

int _detectNearbyWrapCol(List<String> trimmedLines, int cols) {
  final lens = <int>[];
  var maxLen = 0;
  for (final t in trimmedLines) {
    if (t.isEmpty || _ruleLine.hasMatch(t)) continue;
    lens.add(t.length);
    if (t.length > maxLen) maxLen = t.length;
  }
  if (maxLen >= 50 && maxLen < cols - 12) {
    final nearMax = lens.where((n) => n >= maxLen - 4).length;
    if (nearMax >= 3) return maxLen + 1;
  }
  return cols;
}

final class _Row {
  _Row({
    required this.x0,
    required this.raw,
    required this.trimmed,
    required this.contentEnd,
    required this.visualRight,
    required this.fullTrimLen,
    required this.indent,
  });

  int x0;
  String raw;
  String trimmed;
  int contentEnd;
  int visualRight;
  final int fullTrimLen;
  int indent;
}

/// Joins wrapped lines of a terminal screen back together, mirroring the Studio's `getSmartSelection`:
/// strips uniform Unicode box gutters (`│`/`┃`/`║`/`▎`/`▏`), rejoins full-width wraps at [cols], and rejoins
/// coding-agent TUI soft-wraps while preserving paragraphs, rules, prompts, bullets and hard breaks.
String smartCopyScreen(List<String> lines, int cols) {
  if (lines.isEmpty) return '';
  final effectiveCols = math.max(cols, 20);
  final rows = <_Row>[];
  final trimmedAll = <String>[];
  for (final raw in lines) {
    final trimmed = raw.replaceFirst(_trailingWs, '');
    trimmedAll.add(trimmed);
    final contentEnd = trimmed.length;
    rows.add(
      _Row(
        x0: 0,
        raw: raw,
        trimmed: trimmed,
        contentEnd: contentEnd,
        visualRight: _detectVisualRight(raw, effectiveCols, contentEnd),
        fullTrimLen: contentEnd,
        indent: _countLeadSpaces(raw),
      ),
    );
  }
  if (rows.length < 2) return rows.first.trimmed;

  // Strip a uniform Unicode box gutter when every non-empty row has one.
  final nonEmpty = [
    for (final r in rows)
      if (r.trimmed.isNotEmpty) r,
  ];
  if (nonEmpty.length >= 2 && nonEmpty.every((r) => _leftGutter.hasMatch(r.trimmed))) {
    final allRight = nonEmpty.every((r) => _rightGutter.hasMatch(r.trimmed));
    for (final r in rows) {
      final m = _leftGutter.firstMatch(r.raw);
      if (m != null) {
        final len = m.group(1)!.length;
        r.x0 += len;
        r.raw = r.raw.substring(len);
      }
      if (allRight) {
        r.raw = r.raw.replaceFirst(_rightGutter, '');
        r.visualRight = math.max(20, r.x0 + r.raw.length);
      }
      r.trimmed = r.raw.replaceFirst(_trailingWs, '');
      r.contentEnd = r.x0 + r.trimmed.length;
      r.indent = r.x0 + _countLeadSpaces(r.raw);
    }
  }

  final nearbyWrapCol = _detectNearbyWrapCol(trimmedAll, effectiveCols);
  var blockMaxEnd = 0;
  for (final r in rows) {
    if (r.contentEnd > blockMaxEnd) blockMaxEnd = r.contentEnd;
  }

  final out = <String>[];
  var current = rows.first.trimmed;
  var cur = rows.first;
  final minTuiContent = math.min(36, (effectiveCols * 0.65).floor());

  for (var i = 1; i < rows.length; i++) {
    final next = rows[i];
    final curText = cur.trimmed;
    final nextText = next.trimmed;
    final nextCore = nextText.trimLeft();

    // 1. Full-width terminal wrap (line reached cols or cols - 1).
    if (cur.fullTrimLen >= effectiveCols - 1 &&
        curText.isNotEmpty &&
        nextText.isNotEmpty &&
        !_ruleLine.hasMatch(curText) &&
        !_ruleLine.hasMatch(nextText)) {
      if (cur.fullTrimLen >= effectiveCols) {
        current += next.raw.replaceFirst(_trailingWs, '');
      } else {
        final nextStartsSpace = _leadingWs.hasMatch(next.raw);
        current += (nextStartsSpace ? '' : ' ') + next.raw.replaceFirst(_trailingWs, '');
      }
      cur = next;
      continue;
    }

    // 2. Coding-agent TUI soft-wrap (padded / bordered / shaded).
    final boxRight = math.min(cur.visualRight, nearbyWrapCol);
    final effectiveWrap = blockMaxEnd >= boxRight - 8 && blockMaxEnd < boxRight
        ? math.min(boxRight, math.max(blockMaxEnd + 1, boxRight - 6))
        : math.max(math.min(40, effectiveCols), boxRight - 2);

    final curStartsPrompt = _promptStart.hasMatch(curText.trimLeft());
    final sameIndent = (next.indent - cur.indent).abs() <= 2 || (curStartsPrompt && next.indent <= cur.indent + 4);
    final nextFirstToken = _firstToken.firstMatch(nextCore)?.group(0) ?? '';
    final hardBreak = _endsHardBreak.hasMatch(curText) && cur.contentEnd < effectiveWrap - 1;

    final tuiWrapped =
        curText.isNotEmpty &&
        nextCore.isNotEmpty &&
        !_ruleLine.hasMatch(curText) &&
        !_ruleLine.hasMatch(nextCore) &&
        sameIndent &&
        !_prompt.hasMatch(nextCore) &&
        !hardBreak &&
        cur.contentEnd >= minTuiContent &&
        (cur.contentEnd + 1 + nextFirstToken.length) > effectiveWrap;

    if (tuiWrapped) {
      final hitEdge = cur.contentEnd >= effectiveWrap - 1;
      final joiner = hitEdge && looksLikeMidTokenWrap(curText, nextCore) ? '' : ' ';
      current += joiner + nextCore;
      cur = next;
      continue;
    }

    out.add(current);
    current = next.trimmed;
    cur = next;
  }
  out.add(current);
  return out.join('\n');
}

/// Middle-truncates [text] to at most [maxChars] characters using `…`, keeping both the start (e.g. `~/shop-api/`)
/// and the end (e.g. `auth-fix`) visible.
String middleTruncate(String text, int maxChars) {
  if (maxChars <= 0) return '';
  if (text.length <= maxChars) return text;
  if (maxChars <= 3) return '…' * math.min(maxChars, 1);
  final keep = maxChars - 1;
  // Slightly favour the tail so the current folder / worktree name stays readable.
  final head = (keep * 0.45).floor();
  final tail = keep - head;
  return '${text.substring(0, head)}…${text.substring(text.length - tail)}';
}

/// Normalizes CRLF/CR line endings to LF.
String normalizePaste(String raw) => raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

/// Whether [raw] spans more than one line (ignoring a single trailing newline), and should ask for confirmation before
/// pasting into the terminal.
bool isMultiLinePaste(String raw) => normalizePaste(raw).trimRight().contains('\n');

/// Counts the lines in [raw] (for the multi-line paste confirmation sheet's title).
int pasteLineCount(String raw) {
  final norm = normalizePaste(raw);
  if (norm.isEmpty) return 0;
  final trimmed = norm.endsWith('\n') ? norm.substring(0, norm.length - 1) : norm;
  return trimmed.split('\n').length;
}

/// Escapes `{` and `}` so `swarmbox-tabs` sends them literally, and turns newlines into `{Enter}` for terminal input.
String encodePasteForBox(String raw) =>
    normalizePaste(raw).replaceAll('{', '{{').replaceAll('}', '}}').replaceAll('\n', '{Enter}');
