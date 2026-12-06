/// Tab references in the sysop's words: every way a reply names a tab becomes the same chip (the tab's sprite and its
/// name). A port of the Studio's `public/tabrefs.js`. Pure Dart.
///
/// A model writes a tab as `` `shop-api` ``, shop-api, t3, @3, 1:shop-api or "shop-api (t3)". [parseTabRefs] finds them
/// all and resolves each to a tab, live or closed (the app remembers the tabs it has seen), so a screen can draw one chip
/// per reference, dimmed when the tab is gone. It also marks test results ("24 passed", "3 failed") for a quiet colour.
library;

/// A tab a reference may name: [address] (the agent id), [name] (what the app shows, the chip's words), [aliases]
/// (other names a reply may use), [sprite] (its kind's sprite), and whether the box still has it.
final class RefTab {
  const RefTab({
    required this.address,
    required this.name,
    this.aliases = const [],
    this.sprite = 'shell',
    this.live = true,
    this.unknown = false,
  });

  final String address;
  final String name;
  final List<String> aliases;
  final String sprite;
  final bool live;

  /// Named by a reply but never seen by this app (closed before it saw it): a chip by what the reply called it.
  final bool unknown;

  @override
  bool operator ==(Object other) =>
      other is RefTab &&
      other.address == address &&
      other.name == name &&
      other.sprite == sprite &&
      other.live == live &&
      other.unknown == unknown &&
      other.aliases.length == aliases.length &&
      other.aliases.indexed.every((e) => aliases[e.$1] == e.$2);

  @override
  int get hashCode => Object.hash(address, name, sprite, live, unknown, Object.hashAll(aliases));

  @override
  String toString() => 'RefTab($address, $name${live ? '' : ', closed'})';
}

/// A piece of a reply: words, a tab, `code`, **bold**, or a test result (good or bad news).
sealed class RefSeg {
  const RefSeg();
}

final class RefText extends RefSeg {
  RefText(this.v);

  /// Mutable while parsing: neighbouring words join, and [_dedupe] trims parentheses.
  String v;
}

final class RefTabSeg extends RefSeg {
  const RefTabSeg(this.tab, this.raw);

  final RefTab tab;

  /// How the reply wrote it.
  final String raw;
}

final class RefCode extends RefSeg {
  const RefCode(this.v);

  final String v;
}

final class RefBold extends RefSeg {
  const RefBold(this.v);

  final String v;
}

/// "24 passed", and "0 failed" (good news too).
final class RefOk extends RefSeg {
  const RefOk(this.v);

  final String v;
}

/// "3 failed", "2 errors".
final class RefBad extends RefSeg {
  const RefBad(this.v);

  final String v;
}

/// Names that are ordinary words of a reply: only a backticked, numbered (1:shell) or id reference turns them into a
/// tab. The names of the box's agents are such words too.
const _common = {
  'shell', 'bash', 'sh', 'zsh', 'fish', 'sysop', 'main', 'tab', 'aba', //
  'term', 'terminal', 'test', 'tests', 'home', 'work', 'app', 'api', 'web',
  'claude', 'codex', 'opencode', 'agy', 'antigravity', 'gemini',
};

const _ok = r'\b\d+\s+(?:(?:unit\s+)?tests?\s+|testes?\s+)?(?:passed|passing|pass|passaram|passou|ok)\b';
const _bad = r'\b\d+\s+(?:tests?\s+|testes?\s+)?(?:failed|failing|failures?|falharam|falhou|falhas?|errors?|erros?)\b';

final _idRe = RegExp(r'^[t@]\d[a-z0-9]{0,3}$', caseSensitive: false);
final _labelRe = RegExp(r'^\d{1,3}:([\w.-]{1,32})$');
final _letterRe = RegExp('[A-Za-z_]');

String _escape(String s) => s.replaceAllMapped(RegExp(r'[.*+?^${}()|[\]\\]'), (m) => '\\${m[0]}');

RefTab? Function(String token) _resolver(List<RefTab> tabs) {
  final list = tabs.where((t) => t.address.isNotEmpty).toList();
  RefTab? hit(bool Function(RefTab) pred) =>
      list.where((t) => t.live && pred(t)).firstOrNull ?? list.where(pred).firstOrNull;
  return (token) {
    var s = token.trim();
    if (s.isEmpty) return null;
    final byAddr = hit((t) => t.address == s);
    if (byAddr != null) return byAddr;
    s = s.replaceFirst(RegExp(r'^\d{1,3}:'), ''); // 1:shop-api, the numbered label of list_tabs
    final low = s.toLowerCase();
    return hit((t) => t.name == s) ??
        hit((t) => t.aliases.contains(s)) ??
        hit((t) => [t.name, ...t.aliases].any((n) => n.toLowerCase() == low));
  };
}

RegExp _master(List<RefTab> tabs) {
  final names = <String>[];
  final seen = <String>{};
  for (final t in tabs) {
    for (final n in [t.name, ...t.aliases]) {
      if (n.length >= 3 && !_common.contains(n.toLowerCase()) && !_idRe.hasMatch(n) && seen.add(n)) names.add(n);
    }
  }
  names.sort((a, b) => b.length.compareTo(a.length));
  // A numbered label has a letter in its name: 13:24 is a time, never a tab.
  final ref = [r'[t@]\d[a-z0-9]{0,3}', r'\d{1,3}:(?=[\w.-]*[A-Za-z_])[\w.-]{1,32}', ...names.map(_escape)].join('|');
  // A reference stands alone: not inside a path (~/swarmbox), a file name (swarmbox.py) or a longer word.
  return RegExp(
    '`([^`\\n]{1,80})`|\\*\\*([^*\\n]{1,120})\\*\\*|($_ok)|($_bad)|(^|[^\\w/~.@:-])($ref)(?![\\w/-])(?!\\.\\w)',
    caseSensitive: false,
  );
}

/// A reference to no tab this app knows (closed before it saw it): still a chip, dimmed, by what the reply called it.
RefTab? _unknownTab(String raw) {
  final id = _idRe.hasMatch(raw);
  final label = _labelRe.firstMatch(raw);
  if (!id && !(label != null && _letterRe.hasMatch(label[1]!))) return null;
  return RefTab(address: raw, name: label != null ? label[1]! : raw, live: false, unknown: true);
}

/// Bare names match case-sensitively ("SwarmBox" the product is not the tab "swarmbox"); ids and labels in any case.
bool _isNameCase(String raw, RefTab tab) =>
    _idRe.hasMatch(raw) || RegExp(r'^\d{1,3}:').hasMatch(raw) || raw == tab.name || tab.aliases.contains(raw);

/// The pieces of [text], its references to [tabs] resolved.
List<RefSeg> parseTabRefs(String text, List<RefTab> tabs) {
  final resolve = _resolver(tabs);
  final out = <RefSeg>[];
  void put(RefSeg seg) {
    if (seg is RefText) {
      if (seg.v.isEmpty) return;
      if (out.lastOrNull case final RefText prev) {
        prev.v += seg.v;
        return;
      }
    }
    out.add(seg);
  }

  var last = 0;
  for (final m in _master(tabs).allMatches(text)) {
    if (m[1] != null) {
      put(RefText(text.substring(last, m.start)));
      final tab = resolve(m[1]!) ?? _unknownTab(m[1]!.trim());
      put(tab != null ? RefTabSeg(tab, m[1]!) : RefCode(m[1]!));
      last = m.end;
    } else if (m[2] != null) {
      put(RefText(text.substring(last, m.start)));
      final inner = m[2]!.trim();
      final unwrapped = inner.startsWith('`') && inner.endsWith('`') && inner.length > 2
          ? inner.substring(1, inner.length - 1)
          : inner;
      final tab = resolve(unwrapped);
      final t2 = (tab != null && (inner != unwrapped || _isNameCase(unwrapped, tab))) ? tab : _unknownTab(unwrapped);
      put(t2 != null ? RefTabSeg(t2, unwrapped) : RefBold(m[2]!));
      last = m.end;
    } else if (m[3] != null || m[4] != null) {
      put(RefText(text.substring(last, m.start)));
      // "0 failed" is good news: green like a pass.
      put(m[3] != null || RegExp(r'^0\s').hasMatch(m[0]!) ? RefOk(m[0]!) : RefBad(m[0]!));
      last = m.end;
    } else {
      final at = m.start + m[5]!.length;
      final raw = m[6]!;
      var tab = resolve(raw);
      if (tab != null && !_isNameCase(raw, tab)) tab = null;
      tab ??= _unknownTab(raw);
      if (tab == null) continue;
      put(RefText(text.substring(last, at)));
      put(RefTabSeg(tab, raw));
      last = at + raw.length;
    }
  }
  put(RefText(text.substring(last)));
  return _dedupe(out);
}

/// "shop-api (t3)", "t3 (shop-api)", "`1:shell` (`t2`, active)": the second name of the same tab goes, what else the
/// parenthesis said stays.
List<RefSeg> _dedupe(List<RefSeg> segs) {
  final out = [...segs];
  for (var i = 0; i + 2 < out.length; i++) {
    final (a, open, b) = (out[i], out[i + 1], out[i + 2]);
    if (a is! RefTabSeg || open is! RefText || b is! RefTabSeg || a.tab.address != b.tab.address) continue;
    final om = RegExp(r'\s*\(\s*$').firstMatch(open.v);
    if (om == null) continue;
    final head = open.v.substring(0, om.start);
    final after = i + 3 < out.length ? out[i + 3] : null;
    if (after is RefText && RegExp(r'^\s*\)').hasMatch(after.v)) {
      open.v = head;
      after.v = after.v.replaceFirst(RegExp(r'^\s*\)'), '');
    } else if (after is RefText && RegExp(r'^\s*[,;·-]\s*').hasMatch(after.v)) {
      open.v = '$head (';
      after.v = after.v.replaceFirst(RegExp(r'^\s*[,;·-]\s*'), '');
    } else {
      continue;
    }
    out.removeAt(i + 2);
  }
  return out.where((s) => s is! RefText || s.v.isNotEmpty).toList();
}
