// Port of the Web Studio's fuzzy search (`box/container/web/herdr/public/app/palette-match.js`).
//
// `fuzzyMatch('nwt', 'New worktree')` returns a [FuzzyMatch] with score and matched character indices: every character
// of the query appears in the text in order (case and accents ignored), and the score rewards characters that start a
// word, follow the one matched before, or start the text. Returns null when there is no match.
//
// `rankItems(items, 'sh api')` keeps the items whose words match every space-separated part of the query, best first;
// the title counts double, a subtitle or keyword word that the part starts counts 1.5×, and the highlighted character
// indices come from the title. An empty query keeps every item in its original order.

const double _wordStartBonus = 8;
const double _consecutiveBonus = 5;
const double _firstCharBonus = 4;
const double _gapPenalty = 0.15;
const double _prefixWeight = 1.5;

final _alnum = RegExp(r'[A-Za-z0-9]');
final _nonWord = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
final _whitespace = RegExp(r'\s+');

/// Result of matching a single query token against a target string.
final class FuzzyMatch {
  const FuzzyMatch({required this.score, required this.indices});

  final double score;

  /// Character indices in the original target string that matched the query.
  final List<int> indices;
}

/// An item ranked by [rankItems], with its aggregate score and matched title character indices.
final class RankedItem<T> {
  const RankedItem({required this.item, required this.score, required this.indices});

  final T item;
  final double score;
  final List<int> indices;
}

/// Lowercases [text] and folds Latin diacritics 1-to-1 per UTF-16 code unit so matched indices still point into the
/// original string: `"Configurações"` and `"configuracoes"` match alike, in pt-BR words as in names.
String foldAccents(String text) {
  final lower = text.toLowerCase();
  final buf = StringBuffer();
  for (var i = 0; i < lower.length; i++) {
    final ch = lower[i];
    buf.write(_diacriticMap[ch] ?? ch);
  }
  return buf.toString();
}

const _diacriticMap = <String, String>{
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'ă': 'a',
  'ą': 'a',
  'ç': 'c',
  'ć': 'c',
  'ĉ': 'c',
  'ċ': 'c',
  'č': 'c',
  'ď': 'd',
  'đ': 'd',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'ĕ': 'e',
  'ė': 'e',
  'ę': 'e',
  'ě': 'e',
  'ĝ': 'g',
  'ğ': 'g',
  'ġ': 'g',
  'ģ': 'g',
  'ĥ': 'h',
  'ħ': 'h',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ĩ': 'i',
  'ī': 'i',
  'ĭ': 'i',
  'į': 'i',
  'ı': 'i',
  'ĵ': 'j',
  'ķ': 'k',
  'ĺ': 'l',
  'ļ': 'l',
  'ľ': 'l',
  'ŀ': 'l',
  'ł': 'l',
  'ñ': 'n',
  'ń': 'n',
  'ņ': 'n',
  'ň': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'ō': 'o',
  'ŏ': 'o',
  'ő': 'o',
  'ŕ': 'r',
  'ŗ': 'r',
  'ř': 'r',
  'ś': 's',
  'ŝ': 's',
  'ş': 's',
  'š': 's',
  'ţ': 't',
  'ť': 't',
  'ŧ': 't',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ũ': 'u',
  'ū': 'u',
  'ŭ': 'u',
  'ů': 'u',
  'ű': 'u',
  'ų': 'u',
  'ŵ': 'w',
  'ý': 'y',
  'ÿ': 'y',
  'ŷ': 'y',
  'ź': 'z',
  'ż': 'z',
  'ž': 'z',
};

bool _isWordStart(String text, int i) {
  if (i == 0) return true;
  final prev = text[i - 1];
  final cur = text[i];
  if (!_alnum.hasMatch(prev)) return true;
  return prev == prev.toLowerCase() && cur != cur.toLowerCase(); // camelCase
}

/// The best of two passes: greedy from the left, and one that prefers word starts (so `"nw"` in `"New worktree"` takes
/// the `w` of `"worktree"`, not the `w` of `"New"`).
FuzzyMatch? fuzzyMatch(String query, String text) {
  final q = foldAccents(query);
  if (q.isEmpty) return const FuzzyMatch(score: 0, indices: []);
  final low = foldAccents(text);
  FuzzyMatch? best;

  for (final preferStarts in const [false, true]) {
    final indices = <int>[];
    var from = 0;
    for (var qi = 0; qi < q.length; qi++) {
      final ch = q[qi];
      var at = low.indexOf(ch, from);
      if (at < 0) {
        indices.clear();
        break;
      }
      if (preferStarts && !_isWordStart(text, at) && (indices.isEmpty || indices.last != at - 1)) {
        var k = at;
        while (k >= 0 && !_isWordStart(text, k)) {
          k = low.indexOf(ch, k + 1);
        }
        if (k >= 0) at = k;
      }
      indices.add(at);
      from = at + 1;
    }
    if (indices.length != q.length) continue;

    var score = 0.0;
    for (var n = 0; n < indices.length; n++) {
      final i = indices[n];
      score += 1;
      if (_isWordStart(text, i)) score += _wordStartBonus;
      if (n > 0 && indices[n - 1] == i - 1) score += _consecutiveBonus;
      if (n > 0) score -= _gapPenalty * (i - indices[n - 1] - 1);
    }
    if (indices.first == 0) score += _firstCharBonus;
    if (best == null || score > best.score) {
      best = FuzzyMatch(score: score, indices: indices);
    }
  }
  return best;
}

/// True when a word of [text] starts with [part] (`"cost"` in `"cost tokens"`, `"custo"` in `"Custo gasto"`).
bool _startsAWord(String part, String text) {
  final p = foldAccents(part);
  return foldAccents(text).split(_nonWord).any((w) => w.startsWith(p));
}

/// Ranks [items] against [query], keeping only items that match every space-separated token of [query].
/// An empty query returns every item in its original order with score 0 and empty indices.
List<RankedItem<T>> rankItems<T>(
  List<T> items,
  String query, {
  required String Function(T) title,
  String Function(T)? sub,
  String Function(T)? keywords,
}) {
  final parts = query.trim().split(_whitespace).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) {
    return [for (final item in items) RankedItem<T>(item: item, score: 0, indices: const [])];
  }

  final scored = <(T item, double score, List<int> indices, int order)>[];
  for (var order = 0; order < items.length; order++) {
    final item = items[order];
    final t = title(item);
    final s = sub?.call(item) ?? '';
    final kw = keywords?.call(item) ?? '';
    final rest = [if (s.isNotEmpty) s, if (kw.isNotEmpty) kw].join(' ');

    var score = 0.0;
    final indices = <int>{};
    var matchedAll = true;

    for (final part in parts) {
      final inTitle = fuzzyMatch(part, t);
      final inRest = rest.isNotEmpty ? fuzzyMatch(part, rest) : null;
      if (inTitle == null && inRest == null) {
        matchedAll = false;
        break;
      }
      // A sub or keyword word that starts with the part weighs more (still less than the title): "custo" finds Usage
      // before a title that only happens to hold c, u, s, t, o in order.
      final restScore = inRest != null ? inRest.score * (_startsAWord(part, rest) ? _prefixWeight : 1.0) : 0.0;
      if (inTitle != null && (inRest == null || inTitle.score * 2 >= restScore)) {
        score += inTitle.score * 2;
        indices.addAll(inTitle.indices);
      } else {
        score += restScore;
      }
    }

    if (matchedAll) {
      final sortedIndices = indices.toList()..sort();
      scored.add((item, score, sortedIndices, order));
    }
  }

  scored.sort((a, b) {
    final cmp = b.$2.compareTo(a.$2);
    return cmp != 0 ? cmp : a.$4.compareTo(b.$4);
  });

  return [for (final s in scored) RankedItem<T>(item: s.$1, score: s.$2, indices: s.$3)];
}
