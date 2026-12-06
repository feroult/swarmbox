import 'dart:convert';

/// What a JSON value is, for its row's colour and words.
enum JsonType { object, array, string, number, boolean, nul }

/// One row of a folded JSON tree: a value at [depth], under its [key] (a name, or `[3]` in an array).
final class JsonRow {
  const JsonRow({
    required this.id,
    required this.depth,
    required this.key,
    required this.type,
    this.value,
    this.count = 0,
    this.open = false,
  });

  /// Where the value is (the root `$`, then each key or `[i]`): what [JsonTree.toggle] takes.
  final String id;
  final int depth;

  /// Null for the root.
  final String? key;
  final JsonType type;

  /// A leaf's text as JSON writes it (`"shop-api"`, `3`, `true`, `null`).
  final String? value;

  /// An object's keys or an array's items.
  final int count;

  /// A container shown open.
  final bool open;

  bool get isContainer => type == JsonType.object || type == JsonType.array;
}

/// A JSON document as rows that fold: the root and its first level start open.
final class JsonTree {
  JsonTree._(this._root, this._open);

  /// [text] parsed; throws a [FormatException] when it is not JSON.
  factory JsonTree.parse(String text) {
    final root = jsonDecode(text);
    final open = <String>{r'$'};
    if (root is Map<String, Object?>) {
      for (final k in root.keys) {
        open.add(_child(r'$', k));
      }
    } else if (root is List<Object?>) {
      for (var i = 0; i < root.length; i++) {
        open.add('\$[$i]');
      }
    }
    return JsonTree._(root, open);
  }

  final Object? _root;
  final Set<String> _open;

  static String _child(String id, String key) => '$id\u0000$key'; // a key may hold dots and slashes

  /// Opens a closed container, closes an open one.
  void toggle(String id) => _open.contains(id) ? _open.remove(id) : _open.add(id);

  /// The rows on screen now, depth first.
  List<JsonRow> get rows {
    final out = <JsonRow>[];
    void walk(Object? value, String id, String? key, int depth) {
      final open = _open.contains(id);
      switch (value) {
        case Map<String, Object?>():
          out.add(JsonRow(id: id, depth: depth, key: key, type: JsonType.object, count: value.length, open: open));
          if (open) {
            for (final e in value.entries) {
              walk(e.value, _child(id, e.key), e.key, depth + 1);
            }
          }
        case List<Object?>():
          out.add(JsonRow(id: id, depth: depth, key: key, type: JsonType.array, count: value.length, open: open));
          if (open) {
            for (var i = 0; i < value.length; i++) {
              walk(value[i], '$id[$i]', '[$i]', depth + 1);
            }
          }
        default:
          out.add(
            JsonRow(
              id: id,
              depth: depth,
              key: key,
              type: switch (value) {
                String() => JsonType.string,
                num() => JsonType.number,
                bool() => JsonType.boolean,
                _ => JsonType.nul,
              },
              value: jsonEncode(value),
            ),
          );
      }
    }

    walk(_root, r'$', null, 0);
    return out;
  }
}
